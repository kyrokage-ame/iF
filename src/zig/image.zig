const abi = @import("abi.zig");
const c = abi.c;

const OK: c_int = abi.OK;
const ERR_OOM: c_int = abi.ERR_OOM;
const ERR_INVALID: c_int = abi.ERR_INVALID;
const ERR_PARSE: c_int = abi.ERR_PARSE;
const ERR_UNSUPPORTED: c_int = abi.ERR_UNSUPPORTED;

const MAX_DIM: usize = 32768;
const MAX_PIXELS: usize = 67108864;
const MAX_TOTAL_PIXELS: usize = 134217728;
const MAX_FRAMES: usize = 4096;
const MAX_INFLATE: usize = 268435456;

fn allocBytes(n: usize) ?[*]u8 {
    if (n > MAX_INFLATE * 4) return null;
    const p = c.malloc(if (n == 0) 1 else n) orelse return null;
    return @ptrCast(p);
}
fn allocZero(n: usize) ?[*]u8 {
    const p = allocBytes(n) orelse return null;
    _ = c.memset(p, 0, n);
    return p;
}
fn freePtr(p: ?*anyopaque) void {
    c.free(p);
}
fn mulOk(a: usize, b: usize) ?usize {
    if (a != 0 and b > (~@as(usize, 0)) / a) return null;
    return a * b;
}
fn clampI32(v: i32, lo: i32, hi: i32) i32 {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}
fn clampByte(v: i32) u8 {
    return @intCast(@min(@max(v, 0), 255));
}
fn absI32(v: i32) i32 {
    if (v == -2147483648) return 2147483647;
    return if (v < 0) -v else v;
}
fn minUsize(a: usize, b: usize) usize {
    return if (a < b) a else b;
}
fn maxUsize(a: usize, b: usize) usize {
    return if (a > b) a else b;
}
fn validDims(w: usize, h: usize) bool {
    if (w == 0 or h == 0 or w > MAX_DIM or h > MAX_DIM) return false;
    const px = mulOk(w, h) orelse return false;
    return px <= MAX_PIXELS;
}
fn rd16le(d: [*]const u8) u16 {
    return @as(u16, d[0]) | (@as(u16, d[1]) << 8);
}
fn rd32le(d: [*]const u8) u32 {
    return @as(u32, d[0]) | (@as(u32, d[1]) << 8) | (@as(u32, d[2]) << 16) | (@as(u32, d[3]) << 24);
}
fn rd16be(d: [*]const u8) u16 {
    return (@as(u16, d[0]) << 8) | @as(u16, d[1]);
}
fn rd32be(d: [*]const u8) u32 {
    return (@as(u32, d[0]) << 24) | (@as(u32, d[1]) << 16) | (@as(u32, d[2]) << 8) | @as(u32, d[3]);
}
fn wr32be(d: [*]u8, v: u32) void {
    d[0] = @intCast((v >> 24) & 0xff);
    d[1] = @intCast((v >> 16) & 0xff);
    d[2] = @intCast((v >> 8) & 0xff);
    d[3] = @intCast(v & 0xff);
}
fn memEq(a: [*]const u8, b: []const u8) bool {
    for (b, 0..) |ch, i| {
        if (a[i] != ch) return false;
    }
    return true;
}

const Buf = struct {
    ptr: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    fn deinit(self: *Buf) void {
        freePtr(self.ptr);
        self.ptr = null;
        self.len = 0;
        self.cap = 0;
    }
    fn reserve(self: *Buf, need: usize) bool {
        if (need > MAX_INFLATE * 4) return false;
        if (need <= self.cap) return true;
        var ncap = need;
        if (self.cap > 0 and need <= self.cap * 4) {
            ncap = self.cap + self.cap / 2;
            if (ncap < need) ncap = need;
            if (ncap > MAX_INFLATE * 4) ncap = need;
        } else if (self.cap == 0 and need < 256) {
            ncap = 256;
        }
        const np = c.realloc(self.ptr, ncap) orelse return false;
        self.ptr = @ptrCast(np);
        self.cap = ncap;
        return true;
    }
    fn append(self: *Buf, data: [*]const u8, n: usize) bool {
        if (n == 0) return true;
        if (n > MAX_INFLATE * 4 or self.len > MAX_INFLATE * 4 - n) return false;
        if (!self.reserve(self.len + n)) return false;
        _ = c.memcpy(self.ptr.? + self.len, data, n);
        self.len += n;
        return true;
    }
    fn appendByte(self: *Buf, v: u8) bool {
        if (!self.reserve(self.len + 1)) return false;
        self.ptr.?[self.len] = v;
        self.len += 1;
        return true;
    }
    fn appendRepeat(self: *Buf, v: u8, n: usize) bool {
        if (n > MAX_INFLATE * 4 or self.len > MAX_INFLATE * 4 - n) return false;
        if (!self.reserve(self.len + n)) return false;
        _ = c.memset(self.ptr.? + self.len, v, n);
        self.len += n;
        return true;
    }
};

const crc_tables: [8][256]u32 = blk: {
    @setEvalBranchQuota(100000);
    var t: [8][256]u32 = undefined;
    for (0..256) |i| {
        var v: u32 = @intCast(i);
        for (0..8) |_| {
            v = if ((v & 1) != 0) (v >> 1) ^ 0xedb88320 else v >> 1;
        }
        t[0][i] = v;
    }
    for (1..8) |k| {
        for (0..256) |i| {
            const v = t[k - 1][i];
            t[k][i] = (v >> 8) ^ t[0][v & 0xff];
        }
    }
    break :blk t;
};
fn crc32Update(crc_in: u32, data: [*]const u8, n: usize) u32 {
    var crc = crc_in ^ 0xffffffff;
    var i: usize = 0;
    while (i + 8 <= n) : (i += 8) {
        const x = crc ^ (@as(u32, data[i]) | (@as(u32, data[i + 1]) << 8) | (@as(u32, data[i + 2]) << 16) | (@as(u32, data[i + 3]) << 24));
        const y = @as(u32, data[i + 4]) | (@as(u32, data[i + 5]) << 8) | (@as(u32, data[i + 6]) << 16) | (@as(u32, data[i + 7]) << 24);
        crc = crc_tables[7][x & 0xff] ^ crc_tables[6][(x >> 8) & 0xff] ^ crc_tables[5][(x >> 16) & 0xff] ^ crc_tables[4][x >> 24] ^ crc_tables[3][y & 0xff] ^ crc_tables[2][(y >> 8) & 0xff] ^ crc_tables[1][(y >> 16) & 0xff] ^ crc_tables[0][y >> 24];
    }
    while (i < n) : (i += 1) {
        crc = crc_tables[0][(crc ^ data[i]) & 0xff] ^ (crc >> 8);
    }
    return crc ^ 0xffffffff;
}
fn adler32Calc(data: [*]const u8, n: usize) u32 {
    var a: u32 = 1;
    var b: u32 = 0;
    var i: usize = 0;
    while (i < n) {
        const chunk = minUsize(n - i, 5552);
        for (0..chunk) |j| {
            a += data[i + j];
            b += a;
        }
        a %= 65521;
        b %= 65521;
        i += chunk;
    }
    return (b << 16) | a;
}

export fn if_image_crc32(data: ?[*]const u8, len: usize) callconv(.c) u32 {
    const d = data orelse return 0;
    return crc32Update(0, d, len);
}
export fn if_image_adler32(data: ?[*]const u8, len: usize) callconv(.c) u32 {
    const d = data orelse return 1;
    return adler32Calc(d, len);
}
export fn if_image_buffer_free(ptr: ?*anyopaque) callconv(.c) void {
    freePtr(ptr);
}

const LsbReader = struct {
    data: [*]const u8,
    len: usize,
    pos: usize = 0,
    bitbuf: u32 = 0,
    bitcnt: u32 = 0,
    err: bool = false,
    fn fill(self: *LsbReader) void {
        while (self.bitcnt <= 24 and self.pos < self.len) {
            self.bitbuf |= @as(u32, self.data[self.pos]) << @intCast(self.bitcnt);
            self.pos += 1;
            self.bitcnt += 8;
        }
    }
    fn readBits(self: *LsbReader, n: u32) u32 {
        if (n == 0) return 0;
        self.fill();
        if (self.bitcnt < n) {
            self.err = true;
            const v = self.bitbuf;
            self.bitbuf = 0;
            self.bitcnt = 0;
            return v;
        }
        const mask: u32 = if (n >= 32) 0xffffffff else (@as(u32, 1) << @intCast(n)) - 1;
        const v = self.bitbuf & mask;
        self.bitbuf >>= @intCast(n);
        self.bitcnt -= n;
        return v;
    }
    fn readBit(self: *LsbReader) u32 {
        return self.readBits(1);
    }
    fn alignByte(self: *LsbReader) void {
        const drop = self.bitcnt % 8;
        self.bitbuf >>= @intCast(drop);
        self.bitcnt -= drop;
    }
    fn bytePos(self: *LsbReader) usize {
        return self.pos - self.bitcnt / 8;
    }
};

const Huff = struct {
    counts: [17]u16 = @splat(0),
    symbols: [1024]u16 = @splat(0),
    nsym: usize = 0,
    single: i32 = -1,
    empty: bool = true,
    lut_sym: [512]i16 = @splat(-1),
    lut_len: [512]u8 = @splat(0),
    fn buildLut(self: *Huff, reversed: bool) void {
        self.lut_sym = @splat(-1);
        self.lut_len = @splat(0);
        var code: u32 = 0;
        var idx: usize = 0;
        for (1..16) |l| {
            for (0..self.counts[l]) |_| {
                if (idx >= self.nsym) return;
                const sym = self.symbols[idx];
                idx += 1;
                if (l <= 9) {
                    const shift: u5 = @intCast(9 - l);
                    const base = code << shift;
                    const span: u32 = @as(u32, 1) << shift;
                    if (base + span > 512) continue;
                    for (0..span) |k| {
                        var key = base + @as(u32, @intCast(k));
                        if (reversed) {
                            var rev: u32 = 0;
                            for (0..9) |b| rev |= ((key >> @intCast(b)) & 1) << @intCast(8 - b);
                            key = rev;
                        }
                        self.lut_sym[key] = @intCast(sym);
                        self.lut_len[key] = @intCast(l);
                    }
                }
                code += 1;
            }
            code <<= 1;
        }
    }
    fn build(self: *Huff, lengths: [*]const u8, n: usize, allow_empty: bool) bool {
        return self.buildEx(lengths, n, allow_empty, false);
    }
    fn buildEx(self: *Huff, lengths: [*]const u8, n: usize, allow_empty: bool, allow_over: bool) bool {
        self.counts = @splat(0);
        self.nsym = 0;
        self.single = -1;
        self.empty = true;
        if (n > 1024) return false;
        for (0..n) |i| {
            const l = lengths[i];
            if (l > 15) return false;
            if (l != 0) {
                self.counts[l] += 1;
                self.nsym += 1;
            }
        }
        if (self.nsym == 0) return allow_empty;
        self.empty = false;
        if (self.nsym == 1) {
            for (0..n) |i| {
                if (lengths[i] != 0) {
                    if (lengths[i] == 0) return false;
                    self.single = @intCast(i);
                    self.symbols[0] = @intCast(i);
                    return true;
                }
            }
            return false;
        }
        var left: i32 = 1;
        for (1..16) |l| {
            left <<= 1;
            left -= self.counts[l];
            if (left < 0 and !allow_over) return false;
        }
        var offs: [17]u16 = @splat(0);
        for (1..15) |l| {
            offs[l + 1] = offs[l] + self.counts[l];
        }
        for (0..n) |i| {
            const l = lengths[i];
            if (l != 0) {
                self.symbols[offs[l]] = @intCast(i);
                offs[l] += 1;
            }
        }
        self.buildLut(true);
        return true;
    }
    fn buildFromCounts(self: *Huff, counts_in: [*]const u8, syms: [*]const u8, total: usize) bool {
        self.counts = @splat(0);
        self.nsym = total;
        self.single = -1;
        self.empty = total == 0;
        if (total > 1024) return false;
        var sum: usize = 0;
        for (1..17) |l| {
            self.counts[l] = counts_in[l - 1];
            sum += counts_in[l - 1];
        }
        if (sum != total) return false;
        if (total == 0) return false;
        var left: i32 = 1;
        for (1..17) |l| {
            left <<= 1;
            left -= self.counts[l];
            if (left < 0) return false;
        }
        for (0..total) |i| self.symbols[i] = syms[i];
        if (total == 1) self.single = syms[0];
        self.buildLut(false);
        return true;
    }
    fn decodeJpeg(self: *const Huff, r: *JpegReader) i32 {
        if (self.empty) return -1;
        if (self.single < 0) {
            r.fill();
            if (r.bitcnt >= 9) {
                const key: usize = @intCast((r.bitbuf >> @intCast(r.bitcnt - 9)) & 511);
                const l = self.lut_len[key];
                if (l != 0) {
                    _ = r.readBits(l);
                    return self.lut_sym[key];
                }
            }
        }
        return self.decode(r);
    }
    fn decode(self: *const Huff, r: anytype) i32 {
        if (self.empty) return -1;
        if (comptime @TypeOf(r) == *LsbReader) {
            if (self.single < 0) {
                r.fill();
                if (r.bitcnt >= 9) {
                    const key: usize = @intCast(r.bitbuf & 511);
                    const l = self.lut_len[key];
                    if (l != 0) {
                        _ = r.readBits(l);
                        return self.lut_sym[key];
                    }
                }
            }
        }
        if (self.single >= 0) {
            if (self.counts[0] == 1) return self.single;
            for (1..17) |l| {
                if (self.counts[l] != 0) {
                    _ = r.readBits(@intCast(l));
                    break;
                }
            }
            if (r.err) return -1;
            return self.single;
        }
        var code: i32 = 0;
        var first: i32 = 0;
        var index: i32 = 0;
        for (1..17) |l| {
            code |= @intCast(r.readBit());
            if (r.err) return -1;
            const cnt: i32 = self.counts[l];
            if (code - first < cnt) {
                return self.symbols[@intCast(index + (code - first))];
            }
            index += cnt;
            first = (first + cnt) << 1;
            code <<= 1;
        }
        return -1;
    }
};

const len_base = [29]u16{ 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 };
const len_extra = [29]u8{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 };
const dist_base = [30]u16{ 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 };
const dist_extra = [30]u8{ 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 };

fn inflateInto(data: [*]const u8, len: usize, expected: usize, out: *Buf, consumed: *usize) c_int {
    var r = LsbReader{ .data = data, .len = len };
    const cap_limit: usize = if (expected != 0) expected else MAX_INFLATE;
    if (expected != 0) {
        if (!out.reserve(expected)) return ERR_OOM;
    }
    while (true) {
        const bfinal = r.readBits(1);
        const btype = r.readBits(2);
        if (r.err) return ERR_PARSE;
        if (btype == 0) {
            r.alignByte();
            const p = r.bytePos();
            if (p + 4 > len) return ERR_PARSE;
            const slen = rd16le(data + p);
            const nlen = rd16le(data + p + 2);
            if (slen != ~nlen) return ERR_PARSE;
            if (out.len + slen > cap_limit) return ERR_PARSE;
            if (p + 4 + slen > len) {
                const avail = len - (p + 4);
                if (avail > 0 and !out.append(data + p + 4, avail)) return ERR_OOM;
                return ERR_PARSE;
            }
            if (!out.append(data + p + 4, slen)) return ERR_OOM;
            r.pos = p + 4 + slen;
            r.bitbuf = 0;
            r.bitcnt = 0;
        } else if (btype == 1 or btype == 2) {
            var lit = Huff{};
            var dst = Huff{};
            if (btype == 1) {
                var ll: [288]u8 = undefined;
                for (0..288) |i| {
                    ll[i] = if (i < 144) 8 else if (i < 256) 9 else if (i < 280) 7 else 8;
                }
                var dl: [32]u8 = @splat(5);
                if (!lit.build(&ll, 288, false)) return ERR_PARSE;
                if (!dst.build(&dl, 30, false)) return ERR_PARSE;
                _ = &dl;
            } else {
                const hlit: usize = @as(usize, r.readBits(5)) + 257;
                const hdist: usize = @as(usize, r.readBits(5)) + 1;
                const hclen: usize = @as(usize, r.readBits(4)) + 4;
                if (r.err or hlit > 288 or hdist > 32) return ERR_PARSE;
                const order = [19]u8{ 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 };
                var cl: [19]u8 = @splat(0);
                for (0..hclen) |i| {
                    cl[order[i]] = @intCast(r.readBits(3));
                }
                if (r.err) return ERR_PARSE;
                var ch = Huff{};
                if (!ch.build(&cl, 19, false)) return ERR_PARSE;
                var lengths: [320]u8 = @splat(0);
                var i: usize = 0;
                const total = hlit + hdist;
                while (i < total) {
                    const sym = ch.decode(&r);
                    if (sym < 0) return ERR_PARSE;
                    if (sym < 16) {
                        lengths[i] = @intCast(sym);
                        i += 1;
                    } else if (sym == 16) {
                        if (i == 0) return ERR_PARSE;
                        const prev = lengths[i - 1];
                        const rep: usize = @as(usize, r.readBits(2)) + 3;
                        if (r.err or i + rep > total) return ERR_PARSE;
                        for (0..rep) |_| {
                            lengths[i] = prev;
                            i += 1;
                        }
                    } else if (sym == 17) {
                        const rep: usize = @as(usize, r.readBits(3)) + 3;
                        if (r.err or i + rep > total) return ERR_PARSE;
                        i += rep;
                    } else if (sym == 18) {
                        const rep: usize = @as(usize, r.readBits(7)) + 11;
                        if (r.err or i + rep > total) return ERR_PARSE;
                        i += rep;
                    } else return ERR_PARSE;
                }
                if (lengths[256] == 0) return ERR_PARSE;
                if (!lit.build(&lengths, hlit, false)) return ERR_PARSE;
                if (!dst.build(lengths[hlit..].ptr, hdist, true)) return ERR_PARSE;
            }
            while (true) {
                const sym = lit.decode(&r);
                if (sym < 0) return ERR_PARSE;
                if (sym < 256) {
                    if (out.len + 1 > cap_limit) return ERR_PARSE;
                    if (!out.appendByte(@intCast(sym))) return ERR_OOM;
                } else if (sym == 256) {
                    break;
                } else {
                    const li: usize = @intCast(sym - 257);
                    if (li >= 29) return ERR_PARSE;
                    var length: usize = len_base[li];
                    if (len_extra[li] != 0) length += r.readBits(len_extra[li]);
                    const dsym = dst.decode(&r);
                    if (dsym < 0 or dsym >= 30) return ERR_PARSE;
                    var dist: usize = dist_base[@intCast(dsym)];
                    if (dist_extra[@intCast(dsym)] != 0) dist += r.readBits(dist_extra[@intCast(dsym)]);
                    if (r.err) return ERR_PARSE;
                    if (dist == 0 or dist > out.len) return ERR_PARSE;
                    if (out.len + length > cap_limit) return ERR_PARSE;
                    if (!out.reserve(out.len + length)) return ERR_OOM;
                    const start = out.len;
                    for (0..length) |k| {
                        out.ptr.?[start + k] = out.ptr.?[start + k - dist];
                    }
                    out.len += length;
                }
            }
        } else {
            return ERR_PARSE;
        }
        if (bfinal != 0) break;
    }
    r.alignByte();
    consumed.* = r.bytePos();
    if (expected != 0 and out.len != expected) return ERR_PARSE;
    return OK;
}

fn zlibDecompressInto(data: [*]const u8, len: usize, expected: usize, out: *Buf) c_int {
    if (len < 6) return ERR_PARSE;
    const cmf = data[0];
    const flg = data[1];
    if ((cmf & 0x0f) != 8) return ERR_PARSE;
    if ((cmf >> 4) > 7) return ERR_PARSE;
    if (((@as(u32, cmf) << 8) | flg) % 31 != 0) return ERR_PARSE;
    if ((flg & 0x20) != 0) return ERR_UNSUPPORTED;
    var consumed: usize = 0;
    const rc = inflateInto(data + 2, len - 2, expected, out, &consumed);
    if (rc != OK) return rc;
    if (2 + consumed + 4 > len) return ERR_PARSE;
    const want = rd32be(data + 2 + consumed);
    const got = adler32Calc(out.ptr orelse data, out.len);
    if (want != got) return ERR_PARSE;
    return OK;
}


const InflateSink = struct {
    ctx: *anyopaque,
    emit: *const fn (*anyopaque, [*]const u8, usize) bool,
};
const InflateStream = struct {
    sink: InflateSink,
    window: [*]u8,
    total: usize = 0,
    cap: usize,
    stage: [4096]u8 = undefined,
    stage_len: usize = 0,
    failed: bool = false,
    fn flushStage(self: *InflateStream) bool {
        if (self.stage_len == 0) return true;
        const n = self.stage_len;
        self.stage_len = 0;
        if (!self.sink.emit(self.sink.ctx, &self.stage, n)) {
            self.failed = true;
            return false;
        }
        return true;
    }
    fn genByte(self: *InflateStream, b: u8) bool {
        if (self.total >= self.cap) return false;
        self.window[self.total & 32767] = b;
        self.total += 1;
        self.stage[self.stage_len] = b;
        self.stage_len += 1;
        if (self.stage_len == self.stage.len) return self.flushStage();
        return true;
    }
    fn genBytes(self: *InflateStream, data: [*]const u8, n: usize) bool {
        if (n > self.cap - @min(self.total, self.cap)) return false;
        if (!self.flushStage()) return false;
        var off: usize = 0;
        while (off < n) {
            const wpos = self.total & 32767;
            const chunk = minUsize(n - off, 32768 - wpos);
            _ = c.memcpy(self.window + wpos, data + off, chunk);
            self.total += chunk;
            off += chunk;
        }
        if (n > 0 and !self.sink.emit(self.sink.ctx, data, n)) {
            self.failed = true;
            return false;
        }
        return true;
    }
    fn genCopy(self: *InflateStream, dist: usize, length: usize) bool {
        if (dist == 0 or dist > self.total) return false;
        if (length > self.cap - @min(self.total, self.cap)) return false;
        for (0..length) |_| {
            const b = self.window[(self.total - dist) & 32767];
            if (!self.genByte(b)) return false;
        }
        return true;
    }
};
fn inflateStreamInto(data: [*]const u8, len: usize, expected: usize, sink: InflateSink, consumed: *usize) c_int {
    const window = allocBytes(32768) orelse return ERR_OOM;
    defer freePtr(window);
    var st = InflateStream{ .sink = sink, .window = window, .cap = if (expected != 0) expected else MAX_INFLATE };
    var r = LsbReader{ .data = data, .len = len };
    while (true) {
        const bfinal = r.readBits(1);
        const btype = r.readBits(2);
        if (r.err) return ERR_PARSE;
        if (btype == 0) {
            r.alignByte();
            const p = r.bytePos();
            if (p + 4 > len) return ERR_PARSE;
            const slen = rd16le(data + p);
            const nlen = rd16le(data + p + 2);
            if (slen != ~nlen) return ERR_PARSE;
            if (p + 4 + slen > len) {
                const avail = len - (p + 4);
                if (avail > 0) _ = st.genBytes(data + p + 4, avail);
                _ = st.flushStage();
                return ERR_PARSE;
            }
            if (!st.genBytes(data + p + 4, slen)) return if (st.failed) ERR_OOM else ERR_PARSE;
            r.pos = p + 4 + slen;
            r.bitbuf = 0;
            r.bitcnt = 0;
        } else if (btype == 1 or btype == 2) {
            var lit = Huff{};
            var dst = Huff{};
            if (btype == 1) {
                var ll: [288]u8 = undefined;
                for (0..288) |i| {
                    ll[i] = if (i < 144) 8 else if (i < 256) 9 else if (i < 280) 7 else 8;
                }
                var dl: [32]u8 = @splat(5);
                if (!lit.build(&ll, 288, false)) return ERR_PARSE;
                if (!dst.build(&dl, 30, false)) return ERR_PARSE;
                _ = &dl;
            } else {
                const hlit: usize = @as(usize, r.readBits(5)) + 257;
                const hdist: usize = @as(usize, r.readBits(5)) + 1;
                const hclen: usize = @as(usize, r.readBits(4)) + 4;
                if (r.err or hlit > 288 or hdist > 32) return ERR_PARSE;
                const order = [19]u8{ 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 };
                var cl: [19]u8 = @splat(0);
                for (0..hclen) |i| {
                    cl[order[i]] = @intCast(r.readBits(3));
                }
                if (r.err) return ERR_PARSE;
                var ch = Huff{};
                if (!ch.build(&cl, 19, false)) return ERR_PARSE;
                var lengths: [320]u8 = @splat(0);
                var i: usize = 0;
                const total = hlit + hdist;
                while (i < total) {
                    const sym = ch.decode(&r);
                    if (sym < 0) return ERR_PARSE;
                    if (sym < 16) {
                        lengths[i] = @intCast(sym);
                        i += 1;
                    } else if (sym == 16) {
                        if (i == 0) return ERR_PARSE;
                        const prev = lengths[i - 1];
                        const rep: usize = @as(usize, r.readBits(2)) + 3;
                        if (r.err or i + rep > total) return ERR_PARSE;
                        for (0..rep) |_| {
                            lengths[i] = prev;
                            i += 1;
                        }
                    } else if (sym == 17) {
                        const rep: usize = @as(usize, r.readBits(3)) + 3;
                        if (r.err or i + rep > total) return ERR_PARSE;
                        i += rep;
                    } else if (sym == 18) {
                        const rep: usize = @as(usize, r.readBits(7)) + 11;
                        if (r.err or i + rep > total) return ERR_PARSE;
                        i += rep;
                    } else return ERR_PARSE;
                }
                if (lengths[256] == 0) return ERR_PARSE;
                if (!lit.build(&lengths, hlit, false)) return ERR_PARSE;
                if (!dst.build(lengths[hlit..].ptr, hdist, true)) return ERR_PARSE;
            }
            while (true) {
                const sym = lit.decode(&r);
                if (sym < 0) {
                    _ = st.flushStage();
                    return ERR_PARSE;
                }
                if (sym < 256) {
                    if (!st.genByte(@intCast(sym))) return if (st.failed) ERR_OOM else ERR_PARSE;
                } else if (sym == 256) {
                    break;
                } else {
                    const li: usize = @intCast(sym - 257);
                    if (li >= 29) return ERR_PARSE;
                    var length: usize = len_base[li];
                    if (len_extra[li] != 0) length += r.readBits(len_extra[li]);
                    const dsym = dst.decode(&r);
                    if (dsym < 0 or dsym >= 30) return ERR_PARSE;
                    var dist: usize = dist_base[@intCast(dsym)];
                    if (dist_extra[@intCast(dsym)] != 0) dist += r.readBits(dist_extra[@intCast(dsym)]);
                    if (r.err) return ERR_PARSE;
                    if (!st.genCopy(dist, length)) return if (st.failed) ERR_OOM else ERR_PARSE;
                }
            }
        } else {
            return ERR_PARSE;
        }
        if (bfinal != 0) break;
    }
    if (!st.flushStage()) return ERR_OOM;
    r.alignByte();
    consumed.* = r.bytePos();
    if (expected != 0 and st.total != expected) return ERR_PARSE;
    return OK;
}
const AdlerSink = struct {
    inner: InflateSink,
    a: u32 = 1,
    b: u32 = 0,
    fn emit(ctx: *anyopaque, data: [*]const u8, n: usize) bool {
        const self: *AdlerSink = @ptrCast(@alignCast(ctx));
        var i: usize = 0;
        while (i < n) {
            const chunk = minUsize(n - i, 5552);
            for (0..chunk) |j| {
                self.a += data[i + j];
                self.b += self.a;
            }
            self.a %= 65521;
            self.b %= 65521;
            i += chunk;
        }
        return self.inner.emit(self.inner.ctx, data, n);
    }
    fn value(self: *const AdlerSink) u32 {
        return (self.b << 16) | self.a;
    }
};
fn zlibStreamInto(data: [*]const u8, len: usize, expected: usize, sink: InflateSink) c_int {
    if (len < 6) return ERR_PARSE;
    const cmf = data[0];
    const flg = data[1];
    if ((cmf & 0x0f) != 8) return ERR_PARSE;
    if ((cmf >> 4) > 7) return ERR_PARSE;
    if (((@as(u32, cmf) << 8) | flg) % 31 != 0) return ERR_PARSE;
    if ((flg & 0x20) != 0) return ERR_UNSUPPORTED;
    var adler = AdlerSink{ .inner = sink };
    var consumed: usize = 0;
    const rc = inflateStreamInto(data + 2, len - 2, expected, .{ .ctx = &adler, .emit = AdlerSink.emit }, &consumed);
    if (rc != OK) return rc;
    if (2 + consumed + 4 > len) return ERR_PARSE;
    const want = rd32be(data + 2 + consumed);
    if (want != adler.value()) return ERR_PARSE;
    return OK;
}

const BitWriter = struct {
    out: *Buf,
    bitbuf: u32 = 0,
    bitcnt: u32 = 0,
    oom: bool = false,
    fn writeBits(self: *BitWriter, v: u32, n: u32) void {
        if (n == 0) return;
        self.bitbuf |= v << @intCast(self.bitcnt);
        self.bitcnt += n;
        while (self.bitcnt >= 8) {
            if (!self.out.appendByte(@intCast(self.bitbuf & 0xff))) self.oom = true;
            self.bitbuf >>= 8;
            self.bitcnt -= 8;
        }
    }
    fn writeCode(self: *BitWriter, code: u32, n: u32) void {
        var rev: u32 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            rev = (rev << 1) | ((code >> @intCast(i)) & 1);
        }
        self.writeBits(rev, n);
    }
    fn flush(self: *BitWriter) void {
        if (self.bitcnt > 0) {
            if (!self.out.appendByte(@intCast(self.bitbuf & 0xff))) self.oom = true;
            self.bitbuf = 0;
            self.bitcnt = 0;
        }
    }
};

fn canonicalCodes(lengths: [*]const u8, n: usize, codes: [*]u32) void {
    var bl_count: [16]u32 = @splat(0);
    for (0..n) |i| {
        if (lengths[i] != 0) bl_count[lengths[i]] += 1;
    }
    var next: [16]u32 = @splat(0);
    var code: u32 = 0;
    for (1..16) |l| {
        code = (code + bl_count[l - 1]) << 1;
        next[l] = code;
    }
    for (0..n) |i| {
        const l = lengths[i];
        if (l != 0) {
            codes[i] = next[l];
            next[l] += 1;
        } else {
            codes[i] = 0;
        }
    }
}

fn deflateInto(data: [*]const u8, len: usize, out: *Buf) c_int {
    var ll: [288]u8 = undefined;
    for (0..288) |i| {
        ll[i] = if (i < 144) 8 else if (i < 256) 9 else if (i < 280) 7 else 8;
    }
    var lit_codes: [288]u32 = undefined;
    canonicalCodes(&ll, 288, &lit_codes);
    var bw = BitWriter{ .out = out };
    bw.writeBits(1, 1);
    bw.writeBits(1, 2);
    if (len == 0) {
        bw.writeCode(lit_codes[256], ll[256]);
        bw.flush();
        return if (bw.oom) ERR_OOM else OK;
    }
    const head_raw = allocBytes(32768 * 4) orelse return ERR_OOM;
    defer freePtr(head_raw);
    const head: [*]i32 = @ptrCast(@alignCast(head_raw));
    for (0..32768) |i| head[i] = -1;
    const prev_raw = allocBytes(len * 4) orelse return ERR_OOM;
    defer freePtr(prev_raw);
    const prev: [*]i32 = @ptrCast(@alignCast(prev_raw));
    for (0..len) |i| prev[i] = -1;
    const hash3 = struct {
        fn f(d: [*]const u8, p: usize) usize {
            const v: u32 = (@as(u32, d[p]) << 16) ^ (@as(u32, d[p + 1]) << 8) ^ @as(u32, d[p + 2]);
            return @intCast((v *% 0x9e3779b1) >> 17);
        }
    }.f;
    const findMatch = struct {
        fn f(d: [*]const u8, n: usize, pos: usize, hd: [*]i32, pv: [*]i32, best_len: *usize, best_dist: *usize) void {
            best_len.* = 0;
            best_dist.* = 0;
            if (pos + 3 > n) return;
            var cand = hd[hash3(d, pos)];
            var chain: usize = 0;
            const max_len = minUsize(258, n - pos);
            while (cand >= 0 and chain < 64) : (chain += 1) {
                const cp: usize = @intCast(cand);
                if (pos - cp > 32768) break;
                var l: usize = 0;
                while (l < max_len and d[cp + l] == d[pos + l]) l += 1;
                if (l >= 3 and l > best_len.*) {
                    best_len.* = l;
                    best_dist.* = pos - cp;
                    if (l >= max_len) break;
                }
                cand = pv[cp];
            }
        }
    }.f;
    const insertPos = struct {
        fn f(d: [*]const u8, n: usize, pos: usize, hd: [*]i32, pv: [*]i32) void {
            if (pos + 3 > n) return;
            const h = hash3(d, pos);
            pv[pos] = hd[h];
            hd[h] = @intCast(pos);
        }
    }.f;
    var i: usize = 0;
    while (i < len) {
        var bl: usize = 0;
        var bd: usize = 0;
        findMatch(data, len, i, head, prev, &bl, &bd);
        if (bl >= 3 and bl < 258 and i + 1 < len) {
            insertPos(data, len, i, head, prev);
            var bl2: usize = 0;
            var bd2: usize = 0;
            findMatch(data, len, i + 1, head, prev, &bl2, &bd2);
            if (bl2 > bl + 1) {
                bw.writeCode(lit_codes[data[i]], ll[data[i]]);
                i += 1;
                continue;
            }
            i += 1;
            var inserted: usize = 1;
            while (inserted < bl and i + inserted - 1 < len) : (inserted += 1) {
                insertPos(data, len, i + inserted - 1, head, prev);
            }
            i -= 1;
        } else if (bl >= 3) {
            var k: usize = 0;
            while (k < bl) : (k += 1) insertPos(data, len, i + k, head, prev);
        }
        if (bl >= 3) {
            var li: usize = 28;
            while (li > 0 and len_base[li] > bl) li -= 1;
            const sym = 257 + li;
            bw.writeCode(lit_codes[sym], ll[sym]);
            if (len_extra[li] != 0) bw.writeBits(@intCast(bl - len_base[li]), len_extra[li]);
            var di: usize = 29;
            while (di > 0 and dist_base[di] > bd) di -= 1;
            bw.writeCode(@intCast(di), 5);
            if (dist_extra[di] != 0) bw.writeBits(@intCast(bd - dist_base[di]), dist_extra[di]);
            i += bl;
        } else {
            insertPos(data, len, i, head, prev);
            bw.writeCode(lit_codes[data[i]], ll[data[i]]);
            i += 1;
        }
        if (bw.oom) return ERR_OOM;
    }
    bw.writeCode(lit_codes[256], ll[256]);
    bw.flush();
    if (bw.oom) return ERR_OOM;
    if (out.len > len + len / 16 + 64 and len > 64) {
        out.len = 0;
        var p: usize = 0;
        while (true) {
            const chunk = minUsize(len - p, 65535);
            const last: u8 = if (p + chunk >= len) 1 else 0;
            if (!out.appendByte(last)) return ERR_OOM;
            var hdr: [4]u8 = undefined;
            hdr[0] = @intCast(chunk & 0xff);
            hdr[1] = @intCast((chunk >> 8) & 0xff);
            const nc = ~@as(u16, @intCast(chunk));
            hdr[2] = @intCast(nc & 0xff);
            hdr[3] = @intCast((nc >> 8) & 0xff);
            if (!out.append(&hdr, 4)) return ERR_OOM;
            if (!out.append(data + p, chunk)) return ERR_OOM;
            p += chunk;
            if (last != 0) break;
        }
    }
    return OK;
}

fn bufToOut(buf: *Buf, out_data: ?**u8, out_len: ?*usize) c_int {
    const od = out_data orelse return ERR_INVALID;
    const ol = out_len orelse return ERR_INVALID;
    if (buf.ptr == null) {
        const p = allocBytes(1) orelse return ERR_OOM;
        od.* = @ptrCast(p);
        ol.* = 0;
        return OK;
    }
    od.* = @ptrCast(buf.ptr.?);
    ol.* = buf.len;
    buf.ptr = null;
    buf.len = 0;
    buf.cap = 0;
    return OK;
}

export fn if_deflate_compress(data: ?[*]const u8, len: usize, out_data: ?**u8, out_len: ?*usize) callconv(.c) c_int {
    if (len > 0 and data == null) return ERR_INVALID;
    var buf = Buf{};
    const rc = deflateInto(data orelse @ptrCast(@constCast(&[_]u8{0})), len, &buf);
    if (rc != OK) {
        buf.deinit();
        return rc;
    }
    const rc2 = bufToOut(&buf, out_data, out_len);
    buf.deinit();
    return rc2;
}
export fn if_deflate_decompress(data: ?[*]const u8, len: usize, out_data: ?**u8, out_len: ?*usize) callconv(.c) c_int {
    const d = data orelse return ERR_INVALID;
    var buf = Buf{};
    var consumed: usize = 0;
    const rc = inflateInto(d, len, 0, &buf, &consumed);
    if (rc != OK) {
        buf.deinit();
        return rc;
    }
    const rc2 = bufToOut(&buf, out_data, out_len);
    buf.deinit();
    return rc2;
}
export fn if_zlib_compress(data: ?[*]const u8, len: usize, out_data: ?**u8, out_len: ?*usize) callconv(.c) c_int {
    if (len > 0 and data == null) return ERR_INVALID;
    const d = data orelse @as([*]const u8, @ptrCast(@constCast(&[_]u8{0})));
    var buf = Buf{};
    if (!buf.appendByte(0x78) or !buf.appendByte(0x9c)) {
        buf.deinit();
        return ERR_OOM;
    }
    const rc = deflateInto(d, len, &buf);
    if (rc != OK) {
        buf.deinit();
        return rc;
    }
    var tail: [4]u8 = undefined;
    wr32be(&tail, adler32Calc(d, len));
    if (!buf.append(&tail, 4)) {
        buf.deinit();
        return ERR_OOM;
    }
    const rc2 = bufToOut(&buf, out_data, out_len);
    buf.deinit();
    return rc2;
}
export fn if_zlib_decompress(data: ?[*]const u8, len: usize, out_data: ?**u8, out_len: ?*usize) callconv(.c) c_int {
    const d = data orelse return ERR_INVALID;
    var buf = Buf{};
    const rc = zlibDecompressInto(d, len, 0, &buf);
    if (rc != OK) {
        buf.deinit();
        return rc;
    }
    const rc2 = bufToOut(&buf, out_data, out_len);
    buf.deinit();
    return rc2;
}
export fn if_gzip_compress(data: ?[*]const u8, len: usize, out_data: ?**u8, out_len: ?*usize) callconv(.c) c_int {
    if (len > 0 and data == null) return ERR_INVALID;
    const d = data orelse @as([*]const u8, @ptrCast(@constCast(&[_]u8{0})));
    var buf = Buf{};
    const hdr = [10]u8{ 0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 3 };
    if (!buf.append(&hdr, 10)) {
        buf.deinit();
        return ERR_OOM;
    }
    const rc = deflateInto(d, len, &buf);
    if (rc != OK) {
        buf.deinit();
        return rc;
    }
    var tail: [8]u8 = undefined;
    const crc = crc32Update(0, d, len);
    tail[0] = @intCast(crc & 0xff);
    tail[1] = @intCast((crc >> 8) & 0xff);
    tail[2] = @intCast((crc >> 16) & 0xff);
    tail[3] = @intCast((crc >> 24) & 0xff);
    const sz: u32 = @intCast(len & 0xffffffff);
    tail[4] = @intCast(sz & 0xff);
    tail[5] = @intCast((sz >> 8) & 0xff);
    tail[6] = @intCast((sz >> 16) & 0xff);
    tail[7] = @intCast((sz >> 24) & 0xff);
    if (!buf.append(&tail, 8)) {
        buf.deinit();
        return ERR_OOM;
    }
    const rc2 = bufToOut(&buf, out_data, out_len);
    buf.deinit();
    return rc2;
}
export fn if_gzip_decompress(data: ?[*]const u8, len: usize, out_data: ?**u8, out_len: ?*usize) callconv(.c) c_int {
    const d = data orelse return ERR_INVALID;
    if (len < 18 or d[0] != 0x1f or d[1] != 0x8b or d[2] != 8) return ERR_PARSE;
    const flg = d[3];
    var p: usize = 10;
    if ((flg & 0x04) != 0) {
        if (p + 2 > len) return ERR_PARSE;
        const xlen = rd16le(d + p);
        p += 2 + xlen;
    }
    if ((flg & 0x08) != 0) {
        while (p < len and d[p] != 0) p += 1;
        p += 1;
    }
    if ((flg & 0x10) != 0) {
        while (p < len and d[p] != 0) p += 1;
        p += 1;
    }
    if ((flg & 0x02) != 0) p += 2;
    if (p >= len) return ERR_PARSE;
    var buf = Buf{};
    var consumed: usize = 0;
    const rc = inflateInto(d + p, len - p, 0, &buf, &consumed);
    if (rc != OK) {
        buf.deinit();
        return rc;
    }
    if (p + consumed + 8 > len) {
        buf.deinit();
        return ERR_PARSE;
    }
    const crc_want = rd32le(d + p + consumed);
    const gzip_isize = rd32le(d + p + consumed + 4);
    if (crc_want != crc32Update(0, buf.ptr orelse d, buf.len) or gzip_isize != @as(u32, @intCast(buf.len & 0xffffffff))) {
        buf.deinit();
        return ERR_PARSE;
    }
    const rc2 = bufToOut(&buf, out_data, out_len);
    buf.deinit();
    return rc2;
}

const Frame = extern struct {
    pixels: ?[*]u8,
    width: c_int,
    height: c_int,
    rect_x: c_int,
    rect_y: c_int,
    rect_width: c_int,
    rect_height: c_int,
    delay_ms: c_int,
    disposal: c_int,
};
const Image = extern struct {
    format: c_int,
    width: c_int,
    height: c_int,
    frame_count: c_int,
    loop_count: c_int,
    frames: ?[*]Frame,
};

fn imageInit(out: *Image, format: c_int, w: usize, h: usize, nframes: usize) c_int {
    out.format = format;
    out.width = @intCast(w);
    out.height = @intCast(h);
    out.frame_count = @intCast(nframes);
    out.loop_count = 1;
    out.frames = null;
    if (nframes == 0 or nframes > MAX_FRAMES) return ERR_INVALID;
    const raw = allocZero(nframes * @sizeOf(Frame)) orelse return ERR_OOM;
    out.frames = @ptrCast(@alignCast(raw));
    return OK;
}
fn imageAllocFrameRaw(out: *Image, idx: usize, w: usize, h: usize) ?[*]u8 {
    const bytes = mulOk(mulOk(w, h) orelse return null, 4) orelse return null;
    const p = allocBytes(bytes) orelse return null;
    const f = &out.frames.?[idx];
    f.pixels = p;
    f.width = @intCast(w);
    f.height = @intCast(h);
    f.rect_x = 0;
    f.rect_y = 0;
    f.rect_width = @intCast(w);
    f.rect_height = @intCast(h);
    f.delay_ms = 0;
    f.disposal = 0;
    return p;
}
fn imageFreeRaw(img: ?*Image) void {
    const im = img orelse return;
    if (im.frames) |frames| {
        if (im.frame_count > 0) {
            for (0..@intCast(im.frame_count)) |i| {
                freePtr(frames[i].pixels);
            }
        }
        freePtr(frames);
    }
    im.format = 0;
    im.width = 0;
    im.height = 0;
    im.frame_count = 0;
    im.loop_count = 0;
    im.frames = null;
}

fn imageStoreCanvas(out: *Image, idx: usize, w: usize, h: usize, canvas: [*]const u8) bool {
    const f = &out.frames.?[idx];
    if (f.pixels == null or f.width != @as(c_int, @intCast(w)) or f.height != @as(c_int, @intCast(h))) {
        freePtr(f.pixels);
        f.pixels = null;
        _ = imageAllocFrameRaw(out, idx, w, h) orelse return false;
    }
    _ = c.memcpy(f.pixels.?, canvas, w * h * 4);
    f.width = @intCast(w);
    f.height = @intCast(h);
    return true;
}
fn imageAllocFrame(out: *Image, idx: usize, w: usize, h: usize) ?[*]u8 {
    const p = imageAllocFrameRaw(out, idx, w, h) orelse return null;
    _ = c.memset(p, 0, w * h * 4);
    return p;
}
var live_image_bytes: usize = 0;
var anim_live_bytes: usize = 0;
var image_pixel_budget: usize = 0;
fn imageDecodedBytes(img: *const Image) usize {
    if (img.frames == null or img.frame_count <= 0) return 0;
    var total: usize = 0;
    for (0..@intCast(img.frame_count)) |i| {
        const f = &img.frames.?[i];
        if (f.pixels != null and f.width > 0 and f.height > 0) {
            total += @as(usize, @intCast(f.width)) * @as(usize, @intCast(f.height)) * 4;
        }
    }
    return total;
}
var anim_handles: ?*AnimHandle = null;
var live_frames_table: ?[*]?[*]Frame = null;
var live_frames_state: ?[*]u8 = null;
var live_frames_cap: usize = 0;
var live_frames_count: usize = 0;
var live_frames_tombs: usize = 0;
fn liveFramesSlot(frames: [*]Frame, cap: usize) usize {
    const shift: u6 = @intCast(@as(u32, 64) - @as(u32, @ctz(cap)));
    return @intCast(((@intFromPtr(frames) >> 4) *% 0x9E3779B97F4A7C15) >> shift);
}
fn liveFramesGrow() bool {
    if (live_frames_cap >= 131072) return false;
    const ncap: usize = if (live_frames_cap == 0) 1024 else live_frames_cap * 2;
    const traw = allocZero(ncap * @sizeOf(?[*]Frame)) orelse return false;
    const sraw = allocZero(ncap) orelse {
        freePtr(traw);
        return false;
    };
    const ntable: [*]?[*]Frame = @ptrCast(@alignCast(traw));
    const nstate: [*]u8 = sraw;
    if (live_frames_table) |otable| {
        const ostate = live_frames_state.?;
        for (0..live_frames_cap) |i| {
            if (ostate[i] != 1) continue;
            const frames = otable[i].?;
            var slot = liveFramesSlot(frames, ncap);
            while (nstate[slot] == 1) slot = (slot + 1) & (ncap - 1);
            ntable[slot] = frames;
            nstate[slot] = 1;
        }
        freePtr(@ptrCast(otable));
        freePtr(ostate);
    }
    live_frames_table = ntable;
    live_frames_state = nstate;
    live_frames_cap = ncap;
    live_frames_tombs = 0;
    return true;
}
fn liveContains(img: *const Image) bool {
    const frames = img.frames orelse return false;
    const table = live_frames_table orelse return false;
    const state = live_frames_state.?;
    var slot = liveFramesSlot(frames, live_frames_cap);
    for (0..live_frames_cap) |_| {
        if (state[slot] == 0) return false;
        if (state[slot] == 1 and table[slot] == frames) return true;
        slot = (slot + 1) & (live_frames_cap - 1);
    }
    return false;
}
fn liveRegister(img: *Image) bool {
    const frames = img.frames orelse return false;
    if (liveContains(img)) return true;
    if ((live_frames_count + live_frames_tombs + 1) * 10 > live_frames_cap * 7) {
        _ = liveFramesGrow();
    }
    const table = live_frames_table orelse return false;
    const state = live_frames_state.?;
    var slot = liveFramesSlot(frames, live_frames_cap);
    var tomb: ?usize = null;
    for (0..live_frames_cap) |_| {
        if (state[slot] == 2 and tomb == null) tomb = slot;
        if (state[slot] == 0) {
            const at = tomb orelse slot;
            if (tomb != null) live_frames_tombs -= 1;
            table[at] = frames;
            state[at] = 1;
            live_frames_count += 1;
            live_image_bytes = satAdd(live_image_bytes, imageDecodedBytes(img));
            return true;
        }
        slot = (slot + 1) & (live_frames_cap - 1);
    }
    if (tomb) |at| {
        live_frames_tombs -= 1;
        table[at] = frames;
        state[at] = 1;
        live_frames_count += 1;
        live_image_bytes = satAdd(live_image_bytes, imageDecodedBytes(img));
        return true;
    }
    return false;
}
fn liveUnregister(img: *const Image) bool {
    const frames = img.frames orelse return false;
    const table = live_frames_table orelse return false;
    const state = live_frames_state.?;
    var slot = liveFramesSlot(frames, live_frames_cap);
    for (0..live_frames_cap) |_| {
        if (state[slot] == 0) return false;
        if (state[slot] == 1 and table[slot] == frames) {
            table[slot] = null;
            state[slot] = 2;
            live_frames_count -= 1;
            live_frames_tombs += 1;
            live_image_bytes -= @min(live_image_bytes, imageDecodedBytes(img));
            return true;
        }
        slot = (slot + 1) & (live_frames_cap - 1);
    }
    return false;
}
fn imageIsAnimBorrow(im: *const Image) bool {
    const frames = im.frames orelse return false;
    var cur = anim_handles;
    while (cur) |hnd| {
        if (hnd.last.frames == frames) return true;
        cur = hnd.next;
    }
    return false;
}
export fn if_image_free(img: ?*Image) callconv(.c) void {
    const im = img orelse return;
    if (liveContains(im)) {
        _ = liveUnregister(im);
        imageFreeRaw(im);
        return;
    }
    if (imageIsCacheBorrow(im) or imageIsAnimBorrow(im)) {
        im.format = 0;
        im.width = 0;
        im.height = 0;
        im.frame_count = 0;
        im.loop_count = 0;
        im.frames = null;
        return;
    }
    imageFreeRaw(im);
}
export fn if_image_set_pixel_budget(bytes: usize) callconv(.c) void {
    image_pixel_budget = bytes;
    if (bytes > 0) {
        while (satAdd(satAdd(live_image_bytes, anim_live_bytes), image_cache_bytes) > bytes and imageCacheEvictOne()) {}
    }
}
fn satAdd(a: usize, b: usize) usize {
    return if (b > ~@as(usize, 0) - a) ~@as(usize, 0) else a + b;
}
fn satMul(a: usize, b: usize) usize {
    return mulOk(a, b) orelse ~@as(usize, 0);
}
fn imageBudgetAllows(data: [*]const u8, len: usize, max_w: usize, max_h: usize) bool {
    if (image_pixel_budget == 0) return true;
    var fmt: c_int = 0;
    var pw: c_int = 0;
    var ph: c_int = 0;
    var pf: c_int = 0;
    if (if_image_probe(data, len, &fmt, &pw, &ph, &pf) != OK) return true;
    const fit = fitDims(@intCast(@max(pw, 0)), @intCast(@max(ph, 0)), max_w, max_h);
    const w = fit[0];
    const h = fit[1];
    const frames: usize = @intCast(@max(pf, 1));
    const est = satMul(satMul(satMul(w, h), 4), frames);
    return imageBudgetMakeRoom(est);
}
fn imageRetainedBytes() usize {
    return satAdd(satAdd(live_image_bytes, anim_live_bytes), image_cache_bytes);
}
fn imageBudgetAcceptDecoded(img: *Image) bool {
    if (image_pixel_budget == 0) return true;
    const bytes = imageDecodedBytes(img);
    if (bytes == 0) return true;
    while (satAdd(imageRetainedBytes(), bytes) > image_pixel_budget and imageCacheEvictOne()) {}
    const retained = imageRetainedBytes();
    if (satAdd(retained, bytes) <= image_pixel_budget or retained == 0) return true;
    imageFreeRaw(img);
    return false;
}
fn imageBudgetMakeRoom(est: usize) bool {
    if (image_pixel_budget == 0) return true;
    while (satAdd(imageRetainedBytes(), est) > image_pixel_budget and imageCacheEvictOne()) {}
    const retained = imageRetainedBytes();
    return satAdd(retained, est) <= image_pixel_budget or retained == 0;
}
const ImageCacheEntry = struct {
    used: bool = false,
    hash: u64 = 0,
    hash2: u64 = 0,
    fp: [48]u8 = @splat(0),
    len: usize = 0,
    max_w: c_int = 0,
    max_h: c_int = 0,
    bytes: usize = 0,
    tick: u64 = 0,
    gen: u64 = 0,
    img: Image = .{ .format = 0, .width = 0, .height = 0, .frame_count = 0, .loop_count = 0, .frames = null },
};
var image_cache: [128]ImageCacheEntry = @splat(.{});
var image_cache_budget: usize = 32 * 1024 * 1024;
var image_cache_bytes: usize = 0;
var image_cache_tick: u64 = 0;
var image_cache_generation: u64 = 1;
var image_cache_entry_gen: u64 = 0;
const IMAGE_CACHE_ENTRY_GEN_TAG: u64 = @as(u64, 1) << 63;
fn imageCacheHashes(data: [*]const u8, len: usize, out_hash: *u64, out_hash2: *u64) void {
    var h: u64 = 1469598103934665603 ^ @as(u64, @intCast(len));
    var h2: u64 = 0x9E3779B97F4A7C15 ^ (@as(u64, @intCast(len)) *% 0xBF58476D1CE4E5B9);
    var i: usize = 0;
    while (i + 8 <= len) : (i += 8) {
        var v: u64 = 0;
        for (0..8) |k| v |= @as(u64, data[i + k]) << @intCast(k * 8);
        h = (h ^ v) *% 1099511628211;
        h ^= h >> 29;
        h2 ^= v +% 0x9E3779B97F4A7C15;
        h2 = (h2 ^ (h2 >> 30)) *% 0xBF58476D1CE4E5B9;
        h2 = (h2 ^ (h2 >> 27)) *% 0x94D049BB133111EB;
        h2 ^= h2 >> 31;
    }
    while (i < len) : (i += 1) {
        h = (h ^ data[i]) *% 1099511628211;
        h2 ^= @as(u64, data[i]) +% 0x100;
        h2 = (h2 ^ (h2 >> 29)) *% 0x94D049BB133111EB;
    }
    if (len > 0) h = (h ^ data[len - 1]) *% 1099511628211;
    out_hash.* = h | 1;
    out_hash2.* = h2 | 1;
}
fn imageCacheFingerprint(data: [*]const u8, len: usize, fp: *[48]u8) void {
    fp.* = @splat(0);
    if (len == 0) return;
    const head = minUsize(len, 16);
    for (0..head) |i| fp[i] = data[i];
    const mid_start = if (len > 16) len / 2 - 8 else 0;
    const mid = minUsize(len - mid_start, 16);
    for (0..mid) |i| fp[16 + i] = data[mid_start + i];
    const tail_start = if (len > 16) len - 16 else 0;
    const tail = minUsize(len - tail_start, 16);
    for (0..tail) |i| fp[32 + i] = data[tail_start + i];
}
fn imageCacheKeyMatch(e: *const ImageCacheEntry, hash: u64, hash2: u64, fp: *const [48]u8, len: usize, max_w: c_int, max_h: c_int) bool {
    if (!e.used or e.hash != hash or e.hash2 != hash2 or e.len != len or e.max_w != max_w or e.max_h != max_h) return false;
    for (0..48) |i| {
        if (e.fp[i] != fp[i]) return false;
    }
    return true;
}
fn imageCacheBumpGeneration() void {
    image_cache_generation += 1;
    if (image_cache_generation >= IMAGE_CACHE_ENTRY_GEN_TAG) image_cache_generation = 1;
}
fn imageIsCacheBorrow(im: *const Image) bool {
    const frames = im.frames orelse return false;
    for (0..image_cache.len) |i| {
        if (image_cache[i].used and image_cache[i].img.frames == frames) return true;
    }
    return false;
}
fn imageCacheEvictOne() bool {
    var victim: ?usize = null;
    var oldest: u64 = ~@as(u64, 0);
    for (0..image_cache.len) |i| {
        if (image_cache[i].used and image_cache[i].tick < oldest) {
            oldest = image_cache[i].tick;
            victim = i;
        }
    }
    const v = victim orelse return false;
    image_cache_bytes -= @min(image_cache_bytes, image_cache[v].bytes);
    imageFreeRaw(&image_cache[v].img);
    image_cache[v] = .{};
    imageCacheBumpGeneration();
    return true;
}
export fn if_image_cache_set_budget(bytes: usize) callconv(.c) void {
    image_cache_budget = bytes;
    while (image_cache_bytes > image_cache_budget and imageCacheEvictOne()) {}
}
export fn if_image_cache_clear() callconv(.c) void {
    var any = false;
    for (0..image_cache.len) |i| {
        if (image_cache[i].used) {
            imageFreeRaw(&image_cache[i].img);
            image_cache[i] = .{};
            any = true;
        }
    }
    image_cache_bytes = 0;
    if (any) imageCacheBumpGeneration();
}
export fn if_image_cache_get(data: ?[*]const u8, len: usize, max_width: c_int, max_height: c_int, out: ?*Image) callconv(.c) c_int {
    const d = data orelse return ERR_INVALID;
    const o = out orelse return ERR_INVALID;
    var hash: u64 = 0;
    var hash2: u64 = 0;
    imageCacheHashes(d, len, &hash, &hash2);
    var fp: [48]u8 = undefined;
    imageCacheFingerprint(d, len, &fp);
    for (0..image_cache.len) |i| {
        const e = &image_cache[i];
        if (imageCacheKeyMatch(e, hash, hash2, &fp, len, max_width, max_height)) {
            image_cache_tick += 1;
            e.tick = image_cache_tick;
            o.* = e.img;
            return OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_image_cache_put(data: ?[*]const u8, len: usize, max_width: c_int, max_height: c_int, img: ?*Image) callconv(.c) c_int {
    const d = data orelse return ERR_INVALID;
    const im = img orelse return ERR_INVALID;
    if (!liveContains(im) and (imageIsCacheBorrow(im) or imageIsAnimBorrow(im))) return ERR_INVALID;
    if (im.frames == null or im.frame_count <= 0) {
        _ = liveUnregister(im);
        imageFreeRaw(im);
        return ERR_INVALID;
    }
    const bytes = imageDecodedBytes(im);
    if (bytes == 0) {
        _ = liveUnregister(im);
        imageFreeRaw(im);
        return ERR_INVALID;
    }
    _ = liveUnregister(im);
    if (bytes > image_cache_budget) {
        imageFreeRaw(im);
        im.format = 0;
        im.width = 0;
        im.height = 0;
        im.frame_count = 0;
        im.loop_count = 0;
        im.frames = null;
        return ERR_OOM;
    }
    var hash: u64 = 0;
    var hash2: u64 = 0;
    imageCacheHashes(d, len, &hash, &hash2);
    var fp: [48]u8 = undefined;
    imageCacheFingerprint(d, len, &fp);
    for (0..image_cache.len) |i| {
        const e = &image_cache[i];
        if (imageCacheKeyMatch(e, hash, hash2, &fp, len, max_width, max_height)) {
            image_cache_bytes -= @min(image_cache_bytes, e.bytes);
            imageFreeRaw(&e.img);
            e.* = .{};
            imageCacheBumpGeneration();
        }
    }
    while (satAdd(image_cache_bytes, bytes) > image_cache_budget) {
        if (!imageCacheEvictOne()) break;
    }
    if (image_pixel_budget > 0) {
        while (satAdd(satAdd(satAdd(live_image_bytes, anim_live_bytes), image_cache_bytes), bytes) > image_pixel_budget) {
            if (!imageCacheEvictOne()) break;
        }
        if (satAdd(satAdd(satAdd(live_image_bytes, anim_live_bytes), image_cache_bytes), bytes) > image_pixel_budget and satAdd(satAdd(live_image_bytes, anim_live_bytes), image_cache_bytes) > 0) {
            imageFreeRaw(im);
            im.format = 0;
            im.width = 0;
            im.height = 0;
            im.frame_count = 0;
            im.loop_count = 0;
            im.frames = null;
            return ERR_OOM;
        }
    }
    var slot: ?usize = null;
    for (0..image_cache.len) |i| {
        if (!image_cache[i].used) {
            slot = i;
            break;
        }
    }
    if (slot == null) {
        if (!imageCacheEvictOne()) {
            imageFreeRaw(im);
            im.format = 0;
            im.width = 0;
            im.height = 0;
            im.frame_count = 0;
            im.loop_count = 0;
            im.frames = null;
            return ERR_OOM;
        }
        for (0..image_cache.len) |i| {
            if (!image_cache[i].used) {
                slot = i;
                break;
            }
        }
    }
    const idx = slot orelse {
        imageFreeRaw(im);
        im.format = 0;
        im.width = 0;
        im.height = 0;
        im.frame_count = 0;
        im.loop_count = 0;
        im.frames = null;
        return ERR_OOM;
    };
    image_cache_tick += 1;
    image_cache_entry_gen += 1;
    if (image_cache_entry_gen >= IMAGE_CACHE_ENTRY_GEN_TAG) image_cache_entry_gen = 1;
    image_cache[idx] = .{ .used = true, .hash = hash, .hash2 = hash2, .fp = fp, .len = len, .max_w = max_width, .max_h = max_height, .bytes = bytes, .tick = image_cache_tick, .gen = image_cache_entry_gen, .img = im.* };
    image_cache_bytes += bytes;
    im.format = 0;
    im.width = 0;
    im.height = 0;
    im.frame_count = 0;
    im.loop_count = 0;
    im.frames = null;
    return OK;
}
fn singleFrameImage(out: *Image, format: c_int, w: usize, h: usize) ?[*]u8 {
    if (imageInit(out, format, w, h, 1) != OK) return null;
    const p = imageAllocFrame(out, 0, w, h) orelse {
        imageFreeRaw(out);
        return null;
    };
    return p;
}


const DecodeOpts = struct {
    max_w: usize = 0,
    max_h: usize = 0,
    frame_limit: usize = 0,
    keep_last: bool = false,
    resume_frame: usize = 0,
    resume_canvas: ?[*]const u8 = null,
    resume_canvas_len: usize = 0,
    snapshot_after: i64 = -1,
    snapshot_out: ?*?[*]u8 = null,
    snapshot_len: ?*usize = null,
};
fn captureSnapshot(opts: DecodeOpts, frame_idx: usize, canvas: [*]const u8, bytes: usize) void {
    if (opts.snapshot_after < 0 or @as(i64, @intCast(frame_idx)) != opts.snapshot_after) return;
    const out = opts.snapshot_out orelse return;
    if (out.* != null) return;
    const copy = allocBytes(bytes) orelse return;
    _ = c.memcpy(copy, canvas, bytes);
    out.* = copy;
    if (opts.snapshot_len) |l| l.* = bytes;
}
fn resumeCanvasInit(opts: DecodeOpts, canvas: [*]u8, bytes: usize) bool {
    if (opts.resume_frame == 0) return false;
    const src = opts.resume_canvas orelse return false;
    if (opts.resume_canvas_len != bytes) return false;
    _ = c.memcpy(canvas, src, bytes);
    return true;
}
fn fitDims(w: usize, h: usize, max_w: usize, max_h: usize) [2]usize {
    if (w == 0 or h == 0) return .{ w, h };
    const limit_w = if (max_w == 0) w else max_w;
    const limit_h = if (max_h == 0) h else max_h;
    if (w <= limit_w and h <= limit_h) return .{ w, h };
    var nw = limit_w;
    var nh = (h * limit_w + w / 2) / w;
    if (nh > limit_h) {
        nh = limit_h;
        nw = (w * limit_h + h / 2) / h;
    }
    if (nw == 0) nw = 1;
    if (nh == 0) nh = 1;
    if (nw > w) nw = w;
    if (nh > h) nh = h;
    return .{ nw, nh };
}
fn scaledDims(w: usize, h: usize, opts: DecodeOpts) [2]usize {
    return fitDims(w, h, opts.max_w, opts.max_h);
}
fn scaledRectField(v: usize, src_dim: usize, dst_dim: usize) c_int {
    if (src_dim == 0) return 0;
    return @intCast(v * dst_dim / src_dim);
}
fn scaledRectSpan(v: usize, span: usize, src_dim: usize, dst_dim: usize) c_int {
    if (src_dim == 0 or span == 0) return 0;
    const a = v * dst_dim / src_dim;
    var b = (v + span) * dst_dim / src_dim;
    if (b <= a) b = a + 1;
    if (b > dst_dim) b = dst_dim;
    if (b <= a) return 1;
    return @intCast(b - a);
}

const BoxDown = struct {
    sw: usize,
    sh: usize,
    dw: usize,
    dh: usize,
    dst: [*]u8,
    storage: ?[*]u8 = null,
    acc_cur: ?[*]f64 = null,
    acc_next: ?[*]f64 = null,
    col_dx: ?[*]u32 = null,
    col_w0: ?[*]f32 = null,
    col_w1: ?[*]f32 = null,
    cur_dy: usize = 0,
    finished: bool = false,
    fn init(sw: usize, sh: usize, dw: usize, dh: usize, dst: [*]u8) ?BoxDown {
        if (sw == 0 or sh == 0 or dw == 0 or dh == 0 or dw > sw or dh > sh) return null;
        var self = BoxDown{ .sw = sw, .sh = sh, .dw = dw, .dh = dh, .dst = dst };
        const acc_bytes = dw * 4 * @sizeOf(f64);
        const col_bytes = sw * @sizeOf(u32);
        const storage = allocZero(acc_bytes * 2 + col_bytes * 3) orelse return null;
        self.storage = storage;
        self.acc_cur = @ptrCast(@alignCast(storage));
        self.acc_next = @ptrCast(@alignCast(storage + acc_bytes));
        self.col_dx = @ptrCast(@alignCast(storage + acc_bytes * 2));
        self.col_w0 = @ptrCast(@alignCast(storage + acc_bytes * 2 + col_bytes));
        self.col_w1 = @ptrCast(@alignCast(storage + acc_bytes * 2 + col_bytes * 2));
        const swf: f64 = @floatFromInt(sw);
        const dwf: f64 = @floatFromInt(dw);
        for (0..sw) |sx| {
            const dx = sx * dw / sw;
            self.col_dx.?[sx] = @intCast(dx);
            const x0 = @as(f64, @floatFromInt(dx)) * swf / dwf;
            const x1 = @as(f64, @floatFromInt(dx + 1)) * swf / dwf;
            const sxf: f64 = @floatFromInt(sx);
            self.col_w0.?[sx] = @floatCast(@max(0, @min(x1, sxf + 1) - @max(x0, sxf)));
            if (dx + 1 < dw) {
                const nx1 = @as(f64, @floatFromInt(dx + 2)) * swf / dwf;
                self.col_w1.?[sx] = @floatCast(@max(0, @min(nx1, sxf + 1) - @max(x1, sxf)));
            } else {
                self.col_w1.?[sx] = 0;
            }
        }
        return self;
    }
    fn deinit(self: *BoxDown) void {
        freePtr(self.storage);
        self.storage = null;
        self.acc_cur = null;
        self.acc_next = null;
        self.col_dx = null;
        self.col_w0 = null;
        self.col_w1 = null;
    }
    fn flushRow(self: *BoxDown, dy: usize, acc: [*]f64) void {
        if (dy >= self.dh) return;
        const area = (@as(f64, @floatFromInt(self.sw)) / @as(f64, @floatFromInt(self.dw))) *
            (@as(f64, @floatFromInt(self.sh)) / @as(f64, @floatFromInt(self.dh)));
        for (0..self.dw) |dx| {
            const a = acc[dx * 4 + 3];
            const dp = self.dst + (dy * self.dw + dx) * 4;
            if (a <= 0 or area <= 0) {
                dp[0] = 0;
                dp[1] = 0;
                dp[2] = 0;
                dp[3] = 0;
            } else {
                dp[0] = clampByteF(acc[dx * 4] / a);
                dp[1] = clampByteF(acc[dx * 4 + 1] / a);
                dp[2] = clampByteF(acc[dx * 4 + 2] / a);
                dp[3] = clampByteF(a / area);
            }
        }
    }
    fn shiftRows(self: *BoxDown) void {
        const tmp = self.acc_cur;
        self.acc_cur = self.acc_next;
        self.acc_next = tmp;
        _ = c.memset(self.acc_next.?, 0, self.dw * 4 * @sizeOf(f64));
        self.cur_dy += 1;
    }
    fn feedRow(self: *BoxDown, sy: usize, row: [*]const u8) void {
        if (sy >= self.sh or self.finished) return;
        while (self.cur_dy < self.dh and (self.cur_dy + 1) * self.sh <= sy * self.dh) {
            self.flushRow(self.cur_dy, self.acc_cur.?);
            self.shiftRows();
        }
        if (self.cur_dy >= self.dh) return;
        const shf: f64 = @floatFromInt(self.sh);
        const dhf: f64 = @floatFromInt(self.dh);
        const syf: f64 = @floatFromInt(sy);
        for ([2]usize{ self.cur_dy, self.cur_dy + 1 }) |dy| {
            if (dy >= self.dh) continue;
            const y0 = @as(f64, @floatFromInt(dy)) * shf / dhf;
            const y1 = @as(f64, @floatFromInt(dy + 1)) * shf / dhf;
            const wy = @min(y1, syf + 1) - @max(y0, syf);
            if (wy <= 0) continue;
            const acc = if (dy == self.cur_dy) self.acc_cur.? else self.acc_next.?;
            for (0..self.sw) |sx| {
                const sp = row + sx * 4;
                const alpha: f64 = @floatFromInt(sp[3]);
                if (alpha == 0) continue;
                const dx: usize = self.col_dx.?[sx];
                const w0 = @as(f64, self.col_w0.?[sx]) * wy;
                if (w0 > 0) {
                    acc[dx * 4] += @as(f64, @floatFromInt(sp[0])) * alpha * w0;
                    acc[dx * 4 + 1] += @as(f64, @floatFromInt(sp[1])) * alpha * w0;
                    acc[dx * 4 + 2] += @as(f64, @floatFromInt(sp[2])) * alpha * w0;
                    acc[dx * 4 + 3] += alpha * w0;
                }
                const w1 = @as(f64, self.col_w1.?[sx]) * wy;
                if (w1 > 0 and dx + 1 < self.dw) {
                    acc[(dx + 1) * 4] += @as(f64, @floatFromInt(sp[0])) * alpha * w1;
                    acc[(dx + 1) * 4 + 1] += @as(f64, @floatFromInt(sp[1])) * alpha * w1;
                    acc[(dx + 1) * 4 + 2] += @as(f64, @floatFromInt(sp[2])) * alpha * w1;
                    acc[(dx + 1) * 4 + 3] += alpha * w1;
                }
            }
        }
    }
    fn finish(self: *BoxDown) void {
        if (self.finished) return;
        self.finished = true;
        if (self.cur_dy < self.dh) {
            self.flushRow(self.cur_dy, self.acc_cur.?);
            self.cur_dy += 1;
        }
        if (self.cur_dy < self.dh) {
            self.flushRow(self.cur_dy, self.acc_next.?);
            self.cur_dy += 1;
        }
        while (self.cur_dy < self.dh) : (self.cur_dy += 1) {
            _ = c.memset(self.dst + self.cur_dy * self.dw * 4, 0, self.dw * 4);
        }
    }
};

const CanvasBlend = struct {
    sw: usize,
    sh: usize,
    dw: usize,
    dh: usize,
    canvas: [*]u8,
    acc_cur: ?[*]f64 = null,
    acc_next: ?[*]f64 = null,
    col_dx: ?[*]u32 = null,
    col_w0: ?[*]f32 = null,
    col_w1: ?[*]f32 = null,
    col_cap: usize = 0,
    fx: usize = 0,
    fy: usize = 0,
    fw: usize = 0,
    fh: usize = 0,
    src_fw: usize = 0,
    src_fh: usize = 0,
    mode: u8 = 1,
    cur_dy: usize = 0,
    dy0: usize = 0,
    dx0: usize = 0,
    dx1: usize = 0,
    dy1: usize = 0,
    sparse_y0: usize = 0,
    sparse_h: usize = 0,
    fn init(sw: usize, sh: usize, dw: usize, dh: usize, canvas: [*]u8) ?CanvasBlend {
        if (sw == 0 or sh == 0 or dw == 0 or dh == 0 or dw > sw or dh > sh) return null;
        var self = CanvasBlend{ .sw = sw, .sh = sh, .dw = dw, .dh = dh, .canvas = canvas };
        const acc_bytes = dw * 5 * @sizeOf(f64);
        const a1 = allocZero(acc_bytes) orelse return null;
        self.acc_cur = @ptrCast(@alignCast(a1));
        const a2 = allocZero(acc_bytes) orelse {
            self.deinit();
            return null;
        };
        self.acc_next = @ptrCast(@alignCast(a2));
        return self;
    }
    fn deinit(self: *CanvasBlend) void {
        freePtr(self.acc_cur);
        freePtr(self.acc_next);
        freePtr(self.col_dx);
        freePtr(self.col_w0);
        freePtr(self.col_w1);
        self.acc_cur = null;
        self.acc_next = null;
        self.col_dx = null;
        self.col_w0 = null;
        self.col_w1 = null;
        self.col_cap = 0;
    }
    fn beginFrame(self: *CanvasBlend, fx: usize, fy: usize, fw: usize, fh: usize, mode: u8) bool {
        return self.beginFrameSrc(fx, fy, fw, fh, fw, fh, mode);
    }
    fn beginFrameSrc(self: *CanvasBlend, fx: usize, fy: usize, fw_in: usize, fh_in: usize, src_fw: usize, src_fh: usize, mode: u8) bool {
        if (src_fw == 0 or src_fh == 0) return false;
        const fw = if (fx >= self.sw) 0 else minUsize(fw_in, self.sw - fx);
        const fh = if (fy >= self.sh) 0 else minUsize(fh_in, self.sh - fy);
        self.fx = fx;
        self.fy = fy;
        self.fw = fw;
        self.fh = fh;
        self.src_fw = src_fw;
        self.src_fh = src_fh;
        self.mode = mode;
        self.cur_dy = if (self.sh == 0) 0 else minUsize(fy, self.sh) * self.dh / self.sh;
        self.dy0 = self.cur_dy;
        self.dx0 = if (self.sw == 0) 0 else minUsize(fx, self.sw) * self.dw / self.sw;
        self.dx1 = if (self.sw == 0) 0 else minUsize(self.dw, ((fx + fw) * self.dw + self.sw - 1) / self.sw);
        self.dy1 = if (self.sh == 0) 0 else minUsize(self.dh, ((fy + fh) * self.dh + self.sh - 1) / self.sh);
        _ = c.memset(self.acc_cur.?, 0, self.dw * 5 * @sizeOf(f64));
        _ = c.memset(self.acc_next.?, 0, self.dw * 5 * @sizeOf(f64));
        if (src_fw > self.col_cap) {
            const ndx_raw = allocBytes(src_fw * @sizeOf(u32)) orelse return false;
            const nw0_raw = allocBytes(src_fw * @sizeOf(f32)) orelse {
                freePtr(ndx_raw);
                return false;
            };
            const nw1_raw = allocBytes(src_fw * @sizeOf(f32)) orelse {
                freePtr(ndx_raw);
                freePtr(nw0_raw);
                return false;
            };
            freePtr(self.col_dx);
            freePtr(self.col_w0);
            freePtr(self.col_w1);
            self.col_dx = @ptrCast(@alignCast(ndx_raw));
            self.col_w0 = @ptrCast(@alignCast(nw0_raw));
            self.col_w1 = @ptrCast(@alignCast(nw1_raw));
            self.col_cap = src_fw;
        }
        const swf: f64 = @floatFromInt(self.sw);
        const dwf: f64 = @floatFromInt(self.dw);
        const px_w = @as(f64, @floatFromInt(fw)) / @as(f64, @floatFromInt(src_fw));
        for (0..src_fw) |rx| {
            const sxf = @as(f64, @floatFromInt(minUsize(fx, self.sw))) + @as(f64, @floatFromInt(rx)) * px_w;
            const dx_raw = if (self.sw == 0) 0 else @floor(sxf * dwf / swf);
            const dx: usize = if (!(dx_raw > 0)) 0 else if (dx_raw >= dwf) self.dw - 1 else @intFromFloat(dx_raw);
            self.col_dx.?[rx] = @intCast(minUsize(dx, self.dw - 1));
            const x0 = @as(f64, @floatFromInt(dx)) * swf / dwf;
            const x1 = @as(f64, @floatFromInt(dx + 1)) * swf / dwf;
            self.col_w0.?[rx] = @floatCast(@max(0, @min(x1, sxf + px_w) - @max(x0, sxf)));
            if (dx + 1 < self.dw) {
                const nx1 = @as(f64, @floatFromInt(dx + 2)) * swf / dwf;
                self.col_w1.?[rx] = @floatCast(@max(0, @min(nx1, sxf + px_w) - @max(x1, sxf)));
            } else {
                self.col_w1.?[rx] = 0;
            }
        }
        return true;
    }
    fn flushRow(self: *CanvasBlend, dy: usize, acc: [*]f64) void {
        self.flushAccRow(dy, acc);
    }
    fn flushAccRow(self: *CanvasBlend, dy: usize, acc: [*]f64) void {
        if (dy >= self.dh or dy >= self.dy1) return;
        const area = (@as(f64, @floatFromInt(self.sw)) / @as(f64, @floatFromInt(self.dw))) *
            (@as(f64, @floatFromInt(self.sh)) / @as(f64, @floatFromInt(self.dh)));
        if (area <= 0) return;
        for (self.dx0..self.dx1) |dx| {
            const covered = acc[dx * 5 + 4];
            if (covered <= 0) continue;
            const dp = self.canvas + (dy * self.dw + dx) * 4;
            const old_a: f64 = @floatFromInt(dp[3]);
            const remain = if (self.mode == 0)
                @max(0, area - covered)
            else
                @max(0, area - acc[dx * 5 + 3] / 255.0);
            const out_a = acc[dx * 5 + 3] + old_a * remain;
            if (out_a <= 0) {
                dp[0] = 0;
                dp[1] = 0;
                dp[2] = 0;
                dp[3] = 0;
            } else {
                dp[0] = clampByteF((acc[dx * 5] + @as(f64, @floatFromInt(dp[0])) * old_a * remain) / out_a);
                dp[1] = clampByteF((acc[dx * 5 + 1] + @as(f64, @floatFromInt(dp[1])) * old_a * remain) / out_a);
                dp[2] = clampByteF((acc[dx * 5 + 2] + @as(f64, @floatFromInt(dp[2])) * old_a * remain) / out_a);
                dp[3] = clampByteF(out_a / area);
            }
        }
    }
    fn shiftRows(self: *CanvasBlend) void {
        const tmp = self.acc_cur;
        self.acc_cur = self.acc_next;
        self.acc_next = tmp;
        _ = c.memset(self.acc_next.?, 0, self.dw * 5 * @sizeOf(f64));
        self.cur_dy += 1;
    }
    fn feedRectRowGeneral(self: *CanvasBlend, ry: usize, row: [*]const u8) void {
        const px_w = @as(f64, @floatFromInt(self.fw)) / @as(f64, @floatFromInt(self.src_fw));
        const px_h = @as(f64, @floatFromInt(self.fh)) / @as(f64, @floatFromInt(self.src_fh));
        const syf = @as(f64, @floatFromInt(self.fy)) + @as(f64, @floatFromInt(ry)) * px_h;
        const shf: f64 = @floatFromInt(self.sh);
        const dhf: f64 = @floatFromInt(self.dh);
        const swf: f64 = @floatFromInt(self.sw);
        const dwf: f64 = @floatFromInt(self.dw);
        var dy: usize = @intFromFloat(@floor(syf * dhf / shf));
        const dy_end: usize = minUsize(self.dh, @as(usize, @intFromFloat(@ceil((syf + px_h) * dhf / shf))));
        while (dy < dy_end) : (dy += 1) {
            while (self.cur_dy < dy) {
                self.flushRow(self.cur_dy, self.acc_cur.?);
                self.shiftRows();
            }
            if (self.cur_dy != dy) continue;
            const y0 = @as(f64, @floatFromInt(dy)) * shf / dhf;
            const y1 = @as(f64, @floatFromInt(dy + 1)) * shf / dhf;
            const wy = @min(y1, syf + px_h) - @max(y0, syf);
            if (wy <= 0) continue;
            const acc = self.acc_cur.?;
            for (0..self.src_fw) |rx| {
                const sxf = @as(f64, @floatFromInt(self.fx)) + @as(f64, @floatFromInt(rx)) * px_w;
                if (sxf >= swf) break;
                const sp = row + rx * 4;
                const alpha: f64 = @floatFromInt(sp[3]);
                var dx: usize = @intFromFloat(@floor(sxf * dwf / swf));
                const dx_end: usize = minUsize(self.dw, @as(usize, @intFromFloat(@ceil((sxf + px_w) * dwf / swf))));
                while (dx < dx_end) : (dx += 1) {
                    const x0 = @as(f64, @floatFromInt(dx)) * swf / dwf;
                    const x1 = @as(f64, @floatFromInt(dx + 1)) * swf / dwf;
                    const wx = @min(x1, sxf + px_w) - @max(x0, sxf);
                    if (wx <= 0) continue;
                    const wgt = wx * wy;
                    acc[dx * 5] += @as(f64, @floatFromInt(sp[0])) * alpha * wgt;
                    acc[dx * 5 + 1] += @as(f64, @floatFromInt(sp[1])) * alpha * wgt;
                    acc[dx * 5 + 2] += @as(f64, @floatFromInt(sp[2])) * alpha * wgt;
                    acc[dx * 5 + 3] += alpha * wgt;
                    acc[dx * 5 + 4] += wgt;
                }
            }
            if (dy + 1 < dy_end) {
                self.flushRow(self.cur_dy, self.acc_cur.?);
                self.shiftRows();
            }
        }
    }
    fn feedRectRow(self: *CanvasBlend, ry: usize, row: [*]const u8) void {
        if (ry >= self.src_fh or self.src_fh == 0) return;
        if (self.fy >= self.sh or self.fw == 0 or self.fh == 0) return;
        const cell_w = @as(f64, @floatFromInt(self.sw)) / @as(f64, @floatFromInt(self.dw));
        const cell_h = @as(f64, @floatFromInt(self.sh)) / @as(f64, @floatFromInt(self.dh));
        if (@as(f64, @floatFromInt(self.fw)) / @as(f64, @floatFromInt(self.src_fw)) > cell_w or @as(f64, @floatFromInt(self.fh)) / @as(f64, @floatFromInt(self.src_fh)) > cell_h) {
            self.feedRectRowGeneral(ry, row);
            return;
        }
        const px_h = @as(f64, @floatFromInt(self.fh)) / @as(f64, @floatFromInt(self.src_fh));
        const syf = @as(f64, @floatFromInt(self.fy)) + @as(f64, @floatFromInt(ry)) * px_h;
        while (self.cur_dy < self.dh and @as(f64, @floatFromInt(self.cur_dy + 1)) * @as(f64, @floatFromInt(self.sh)) <= syf * @as(f64, @floatFromInt(self.dh))) {
            self.flushRow(self.cur_dy, self.acc_cur.?);
            self.shiftRows();
        }
        if (self.cur_dy >= self.dh) return;
        const shf: f64 = @floatFromInt(self.sh);
        const dhf: f64 = @floatFromInt(self.dh);
        for ([2]usize{ self.cur_dy, self.cur_dy + 1 }) |dy| {
            if (dy >= self.dh or dy >= self.dy1) continue;
            const y0 = @as(f64, @floatFromInt(dy)) * shf / dhf;
            const y1 = @as(f64, @floatFromInt(dy + 1)) * shf / dhf;
            const wy = @min(y1, syf + px_h) - @max(y0, syf);
            if (wy <= 0) continue;
            const acc = if (dy == self.cur_dy) self.acc_cur.? else self.acc_next.?;
            for (0..self.src_fw) |rx| {
                const sp = row + rx * 4;
                const alpha: f64 = @floatFromInt(sp[3]);
                const dx: usize = self.col_dx.?[rx];
                const w0 = @as(f64, self.col_w0.?[rx]) * wy;
                if (w0 > 0) {
                    acc[dx * 5] += @as(f64, @floatFromInt(sp[0])) * alpha * w0;
                    acc[dx * 5 + 1] += @as(f64, @floatFromInt(sp[1])) * alpha * w0;
                    acc[dx * 5 + 2] += @as(f64, @floatFromInt(sp[2])) * alpha * w0;
                    acc[dx * 5 + 3] += alpha * w0;
                    acc[dx * 5 + 4] += w0;
                }
                const w1 = @as(f64, self.col_w1.?[rx]) * wy;
                if (w1 > 0 and dx + 1 < self.dw) {
                    acc[(dx + 1) * 5] += @as(f64, @floatFromInt(sp[0])) * alpha * w1;
                    acc[(dx + 1) * 5 + 1] += @as(f64, @floatFromInt(sp[1])) * alpha * w1;
                    acc[(dx + 1) * 5 + 2] += @as(f64, @floatFromInt(sp[2])) * alpha * w1;
                    acc[(dx + 1) * 5 + 3] += alpha * w1;
                    acc[(dx + 1) * 5 + 4] += w1;
                }
            }
        }
    }
    fn finishFrame(self: *CanvasBlend) void {
        if (self.cur_dy < self.dh) {
            self.flushRow(self.cur_dy, self.acc_cur.?);
            self.cur_dy += 1;
        }
        if (self.cur_dy < self.dh) {
            self.flushRow(self.cur_dy, self.acc_next.?);
            self.cur_dy += 1;
        }
    }
    fn allocSparseAcc(self: *CanvasBlend) ?[*]f64 {
        if (self.dw * self.dh > 524288) return null;
        if (self.dw * self.dh * 5 * @sizeOf(f64) >= self.sw * self.sh * 4) return null;
        return self.allocSparseAccBand(0, self.dh);
    }
    fn allocSparseAccBand(self: *CanvasBlend, band_y0: usize, band_h: usize) ?[*]f64 {
        if (band_h == 0 or band_y0 >= self.dh) return null;
        const bh = minUsize(band_h, self.dh - band_y0);
        const raw = allocZero(self.dw * bh * 5 * @sizeOf(f64)) orelse return null;
        self.sparse_y0 = band_y0;
        self.sparse_h = bh;
        return @ptrCast(@alignCast(raw));
    }
    fn feedSparsePixel(self: *CanvasBlend, acc: [*]f64, sx: usize, sy: usize, rgba: [*]const u8) void {
        if (sx >= self.sw or sy >= self.sh) return;
        const dx = sx * self.dw / self.sw;
        const dy = sy * self.dh / self.sh;
        if (dy + 1 < self.sparse_y0 or dy >= self.sparse_y0 + self.sparse_h) return;
        const swf: f64 = @floatFromInt(self.sw);
        const shf: f64 = @floatFromInt(self.sh);
        const dwf: f64 = @floatFromInt(self.dw);
        const dhf: f64 = @floatFromInt(self.dh);
        const sxf: f64 = @floatFromInt(sx);
        const syf: f64 = @floatFromInt(sy);
        const alpha: f64 = @floatFromInt(rgba[3]);
        for ([2]usize{ dy, dy + 1 }) |cy| {
            if (cy >= self.dh or cy < self.sparse_y0 or cy >= self.sparse_y0 + self.sparse_h) continue;
            const y0 = @as(f64, @floatFromInt(cy)) * shf / dhf;
            const y1 = @as(f64, @floatFromInt(cy + 1)) * shf / dhf;
            const wy = @min(y1, syf + 1) - @max(y0, syf);
            if (wy <= 0) continue;
            for ([2]usize{ dx, dx + 1 }) |cx| {
                if (cx >= self.dw) continue;
                const x0 = @as(f64, @floatFromInt(cx)) * swf / dwf;
                const x1 = @as(f64, @floatFromInt(cx + 1)) * swf / dwf;
                const wx = @min(x1, sxf + 1) - @max(x0, sxf);
                if (wx <= 0) continue;
                const wgt = wx * wy;
                const cell = acc + ((cy - self.sparse_y0) * self.dw + cx) * 5;
                cell[0] += @as(f64, @floatFromInt(rgba[0])) * alpha * wgt;
                cell[1] += @as(f64, @floatFromInt(rgba[1])) * alpha * wgt;
                cell[2] += @as(f64, @floatFromInt(rgba[2])) * alpha * wgt;
                cell[3] += alpha * wgt;
                cell[4] += wgt;
            }
        }
    }
    fn flushSparseAcc(self: *CanvasBlend, acc: [*]f64) void {
        var dy = @max(self.dy0, self.sparse_y0);
        const end = minUsize(minUsize(self.dy1, self.dh), self.sparse_y0 + self.sparse_h);
        while (dy < end) : (dy += 1) {
            self.flushAccRow(dy, acc + (dy - self.sparse_y0) * self.dw * 5);
        }
        if (self.sparse_y0 + self.sparse_h >= self.dy1) self.cur_dy = self.dy1;
    }
    fn rectOverlap(self: *CanvasBlend, fx: usize, fy: usize, fw: usize, fh: usize, dx: usize, dy: usize) f64 {
        const swf: f64 = @floatFromInt(self.sw);
        const shf: f64 = @floatFromInt(self.sh);
        const x0 = @as(f64, @floatFromInt(dx)) * swf / @as(f64, @floatFromInt(self.dw));
        const x1 = @as(f64, @floatFromInt(dx + 1)) * swf / @as(f64, @floatFromInt(self.dw));
        const y0 = @as(f64, @floatFromInt(dy)) * shf / @as(f64, @floatFromInt(self.dh));
        const y1 = @as(f64, @floatFromInt(dy + 1)) * shf / @as(f64, @floatFromInt(self.dh));
        const wx = @min(x1, @as(f64, @floatFromInt(fx + fw))) - @max(x0, @as(f64, @floatFromInt(fx)));
        const wy = @min(y1, @as(f64, @floatFromInt(fy + fh))) - @max(y0, @as(f64, @floatFromInt(fy)));
        if (wx <= 0 or wy <= 0) return 0;
        return wx * wy;
    }
    fn clearRect(self: *CanvasBlend, fx: usize, fy: usize, fw_in: usize, fh_in: usize) void {
        if (fx >= self.sw or fy >= self.sh) return;
        const fw = minUsize(fw_in, self.sw - fx);
        const fh = minUsize(fh_in, self.sh - fy);
        const area = (@as(f64, @floatFromInt(self.sw)) / @as(f64, @floatFromInt(self.dw))) *
            (@as(f64, @floatFromInt(self.sh)) / @as(f64, @floatFromInt(self.dh)));
        if (area <= 0) return;
        const dx0 = fx * self.dw / self.sw;
        const dx1 = minUsize(self.dw, ((fx + fw) * self.dw + self.sw - 1) / self.sw);
        const dy0 = fy * self.dh / self.sh;
        const dy1 = minUsize(self.dh, ((fy + fh) * self.dh + self.sh - 1) / self.sh);
        for (dy0..dy1) |dy| {
            for (dx0..dx1) |dx| {
                const covered = self.rectOverlap(fx, fy, fw, fh, dx, dy);
                if (covered <= 0) continue;
                const dp = self.canvas + (dy * self.dw + dx) * 4;
                const factor = @max(0, (area - covered) / area);
                const na = @round(@as(f64, @floatFromInt(dp[3])) * factor);
                dp[3] = clampByteF(na);
                if (dp[3] == 0) {
                    dp[0] = 0;
                    dp[1] = 0;
                    dp[2] = 0;
                }
            }
        }
    }
    fn fillRect(self: *CanvasBlend, fx: usize, fy: usize, fw_in: usize, fh_in: usize, r: u8, g: u8, b: u8, a: u8) void {
        if (fx >= self.sw or fy >= self.sh) return;
        const fw = minUsize(fw_in, self.sw - fx);
        const fh = minUsize(fh_in, self.sh - fy);
        const area = (@as(f64, @floatFromInt(self.sw)) / @as(f64, @floatFromInt(self.dw))) *
            (@as(f64, @floatFromInt(self.sh)) / @as(f64, @floatFromInt(self.dh)));
        if (area <= 0) return;
        const dx0 = fx * self.dw / self.sw;
        const dx1 = minUsize(self.dw, ((fx + fw) * self.dw + self.sw - 1) / self.sw);
        const dy0 = fy * self.dh / self.sh;
        const dy1 = minUsize(self.dh, ((fy + fh) * self.dh + self.sh - 1) / self.sh);
        const bg_a: f64 = @floatFromInt(a);
        for (dy0..dy1) |dy| {
            for (dx0..dx1) |dx| {
                const covered = self.rectOverlap(fx, fy, fw, fh, dx, dy);
                if (covered <= 0) continue;
                const remain = @max(0, area - covered);
                const dp = self.canvas + (dy * self.dw + dx) * 4;
                const old_a: f64 = @floatFromInt(dp[3]);
                const out_a = bg_a * covered + old_a * remain;
                if (out_a <= 0) {
                    dp[0] = 0;
                    dp[1] = 0;
                    dp[2] = 0;
                    dp[3] = 0;
                } else {
                    dp[0] = clampByteF((@as(f64, @floatFromInt(r)) * bg_a * covered + @as(f64, @floatFromInt(dp[0])) * old_a * remain) / out_a);
                    dp[1] = clampByteF((@as(f64, @floatFromInt(g)) * bg_a * covered + @as(f64, @floatFromInt(dp[1])) * old_a * remain) / out_a);
                    dp[2] = clampByteF((@as(f64, @floatFromInt(b)) * bg_a * covered + @as(f64, @floatFromInt(dp[2])) * old_a * remain) / out_a);
                    dp[3] = clampByteF(out_a / area);
                }
            }
        }
    }
};
const SparseBox = struct {
    sw: usize,
    sh: usize,
    dw: usize,
    dh: usize,
    dst: [*]u8,
    acc: ?[*]f64 = null,
    band_y0: usize = 0,
    band_h: usize = 0,
    fn init(sw: usize, sh: usize, dw: usize, dh: usize, dst: [*]u8) ?SparseBox {
        if (sw == 0 or sh == 0 or dw == 0 or dh == 0 or dw > sw or dh > sh) return null;
        if (dw * dh > 1048576) return null;
        if (dw * dh * 4 * @sizeOf(f64) >= sw * sh * 4) return null;
        return initBand(sw, sh, dw, dh, dst, 0, dh);
    }
    fn initBand(sw: usize, sh: usize, dw: usize, dh: usize, dst: [*]u8, band_y0: usize, band_h_in: usize) ?SparseBox {
        if (sw == 0 or sh == 0 or dw == 0 or dh == 0 or dw > sw or dh > sh) return null;
        if (band_h_in == 0 or band_y0 >= dh) return null;
        const band_h = minUsize(band_h_in, dh - band_y0);
        var self = SparseBox{ .sw = sw, .sh = sh, .dw = dw, .dh = dh, .dst = dst, .band_y0 = band_y0, .band_h = band_h };
        const raw = allocZero(dw * band_h * 4 * @sizeOf(f64)) orelse return null;
        self.acc = @ptrCast(@alignCast(raw));
        return self;
    }
    fn deinit(self: *SparseBox) void {
        freePtr(self.acc);
        self.acc = null;
    }
    fn feedPixel(self: *SparseBox, sx: usize, sy: usize, rgba: [*]const u8) void {
        if (sx >= self.sw or sy >= self.sh) return;
        const alpha: f64 = @floatFromInt(rgba[3]);
        if (alpha == 0) return;
        const dx = sx * self.dw / self.sw;
        const dy = sy * self.dh / self.sh;
        if (dy + 1 < self.band_y0 or dy >= self.band_y0 + self.band_h) return;
        const swf: f64 = @floatFromInt(self.sw);
        const shf: f64 = @floatFromInt(self.sh);
        const dwf: f64 = @floatFromInt(self.dw);
        const dhf: f64 = @floatFromInt(self.dh);
        const sxf: f64 = @floatFromInt(sx);
        const syf: f64 = @floatFromInt(sy);
        for ([2]usize{ dy, dy + 1 }) |cy| {
            if (cy >= self.dh or cy < self.band_y0 or cy >= self.band_y0 + self.band_h) continue;
            const y0 = @as(f64, @floatFromInt(cy)) * shf / dhf;
            const y1 = @as(f64, @floatFromInt(cy + 1)) * shf / dhf;
            const wy = @min(y1, syf + 1) - @max(y0, syf);
            if (wy <= 0) continue;
            for ([2]usize{ dx, dx + 1 }) |cx| {
                if (cx >= self.dw) continue;
                const x0 = @as(f64, @floatFromInt(cx)) * swf / dwf;
                const x1 = @as(f64, @floatFromInt(cx + 1)) * swf / dwf;
                const wx = @min(x1, sxf + 1) - @max(x0, sxf);
                if (wx <= 0) continue;
                const wgt = wx * wy;
                const cell = self.acc.? + ((cy - self.band_y0) * self.dw + cx) * 4;
                cell[0] += @as(f64, @floatFromInt(rgba[0])) * alpha * wgt;
                cell[1] += @as(f64, @floatFromInt(rgba[1])) * alpha * wgt;
                cell[2] += @as(f64, @floatFromInt(rgba[2])) * alpha * wgt;
                cell[3] += alpha * wgt;
            }
        }
    }
    fn finish(self: *SparseBox) void {
        const area = (@as(f64, @floatFromInt(self.sw)) / @as(f64, @floatFromInt(self.dw))) *
            (@as(f64, @floatFromInt(self.sh)) / @as(f64, @floatFromInt(self.dh)));
        for (0..self.dw * self.band_h) |i| {
            const cell = self.acc.? + i * 4;
            const dp = self.dst + (self.band_y0 * self.dw + i) * 4;
            if (cell[3] <= 0 or area <= 0) {
                dp[0] = 0;
                dp[1] = 0;
                dp[2] = 0;
                dp[3] = 0;
            } else {
                dp[0] = clampByteF(cell[0] / cell[3]);
                dp[1] = clampByteF(cell[1] / cell[3]);
                dp[2] = clampByteF(cell[2] / cell[3]);
                dp[3] = clampByteF(cell[3] / area);
            }
        }
    }
};
fn sparseBandHeight(dw: usize, dh: usize, cell_bytes: usize) usize {
    const row_bytes = dw * cell_bytes;
    if (row_bytes == 0) return dh;
    var band_h = @max(1, (32 * 1024 * 1024) / row_bytes);
    if (band_h < dh and (dh + band_h - 1) / band_h > 32) {
        const capped = (dh + 31) / 32;
        if (capped > band_h and row_bytes * capped <= 64 * 1024 * 1024) band_h = capped;
    }
    return band_h;
}
fn downscaleFrameInPlace(f: *Frame, opts: DecodeOpts) bool {
    const pixels = f.pixels orelse return true;
    if (f.width <= 0 or f.height <= 0) return true;
    const sw: usize = @intCast(f.width);
    const sh: usize = @intCast(f.height);
    const dims = scaledDims(sw, sh, opts);
    const dw = dims[0];
    const dh = dims[1];
    if (dw >= sw and dh >= sh) return true;
    const dst = allocBytes(dw * dh * 4) orelse return false;
    var box = BoxDown.init(sw, sh, dw, dh, dst) orelse {
        freePtr(dst);
        return false;
    };
    defer box.deinit();
    for (0..sh) |yy| box.feedRow(yy, pixels + yy * sw * 4);
    box.finish();
    freePtr(pixels);
    f.pixels = dst;
    const rx: usize = @intCast(@max(f.rect_x, 0));
    const ry: usize = @intCast(@max(f.rect_y, 0));
    const rw: usize = @intCast(@max(f.rect_width, 0));
    const rh: usize = @intCast(@max(f.rect_height, 0));
    f.rect_x = scaledRectField(rx, sw, dw);
    f.rect_y = scaledRectField(ry, sh, dh);
    f.rect_width = scaledRectSpan(rx, rw, sw, dw);
    f.rect_height = scaledRectSpan(ry, rh, sh, dh);
    f.width = @intCast(dw);
    f.height = @intCast(dh);
    return true;
}
const RowSink = struct {
    box: ?*BoxDown = null,
    blend: ?*CanvasBlend = null,
    sparse_box: ?*SparseBox = null,
    blend_sparse_acc: ?[*]f64 = null,
    origin_x: usize = 0,
    origin_y: usize = 0,
    xf: ?*const ColorXform = null,
    fn feed(self: *RowSink, y: usize, row: [*]const u8) void {
        if (self.box) |b| b.feedRow(y, row);
        if (self.blend) |b| b.feedRectRow(y, row);
    }
    fn isSparse(self: *const RowSink) bool {
        return self.sparse_box != null or self.blend_sparse_acc != null;
    }
    fn wantsPixel(self: *const RowSink, x: usize, y: usize) bool {
        _ = x;
        if (self.sparse_box) |b| {
            if (b.sh == 0) return false;
            const dy = y * b.dh / b.sh;
            return dy + 1 >= b.band_y0 and dy < b.band_y0 + b.band_h;
        }
        if (self.blend_sparse_acc != null) {
            if (self.blend) |b| {
                if (b.sh == 0) return false;
                const dy = (self.origin_y + y) * b.dh / b.sh;
                return dy + 1 >= b.sparse_y0 and dy < b.sparse_y0 + b.sparse_h;
            }
        }
        return true;
    }
    fn feedPixel(self: *RowSink, x: usize, y: usize, rgba: [*]const u8) void {
        if (!self.wantsPixel(x, y)) return;
        var px = [4]u8{ rgba[0], rgba[1], rgba[2], rgba[3] };
        if (self.xf) |xf| applyColorXformRow(&px, 1, xf);
        if (self.sparse_box) |b| b.feedPixel(x, y, &px);
        if (self.blend_sparse_acc) |acc| {
            if (self.blend) |b| b.feedSparsePixel(acc, self.origin_x + x, self.origin_y + y, &px);
        }
    }
};

fn exifOrientation(data: [*]const u8, len: usize) usize {
    var d = data;
    var n = len;
    if (n >= 6 and memEq(d, "Exif\x00\x00")) {
        d += 6;
        n -= 6;
    }
    if (n < 8) return 1;
    const le = if (d[0] == 'I' and d[1] == 'I') true else if (d[0] == 'M' and d[1] == 'M') false else return 1;
    const rd16 = struct {
        fn f(b: [*]const u8, little: bool) u16 {
            return if (little) rd16le(b) else rd16be(b);
        }
    }.f;
    const rd32 = struct {
        fn f(b: [*]const u8, little: bool) u32 {
            return if (little) rd32le(b) else rd32be(b);
        }
    }.f;
    if (rd16(d + 2, le) != 42) return 1;
    const ifd_off: usize = rd32(d + 4, le);
    if (ifd_off + 2 > n) return 1;
    const count: usize = rd16(d + ifd_off, le);
    if (count > 512) return 1;
    for (0..count) |i| {
        const eoff = ifd_off + 2 + i * 12;
        if (eoff + 12 > n) return 1;
        if (rd16(d + eoff, le) != 0x0112) continue;
        if (rd16(d + eoff + 2, le) != 3 or rd32(d + eoff + 4, le) < 1) return 1;
        const v: usize = rd16(d + eoff + 8, le);
        return if (v >= 1 and v <= 8) v else 1;
    }
    return 1;
}

fn applyOrientationFrame(f: *Frame, orientation: usize) c_int {
    if (orientation < 2 or orientation > 8) return OK;
    const swap = orientation >= 5;
    const src = f.pixels orelse return OK;
    const w: usize = @intCast(f.width);
    const h: usize = @intCast(f.height);
    if (w == 0 or h == 0) return OK;
    const nw = if (swap) h else w;
    const nh = if (swap) w else h;
    const dst = allocBytes(nw * nh * 4) orelse return ERR_OOM;
    for (0..nh) |y| {
        for (0..nw) |x| {
            var sx: usize = x;
            var sy: usize = y;
            switch (orientation) {
                2 => sx = w - 1 - x,
                3 => {
                    sx = w - 1 - x;
                    sy = h - 1 - y;
                },
                4 => sy = h - 1 - y,
                5 => {
                    sx = y;
                    sy = x;
                },
                6 => {
                    sx = y;
                    sy = h - 1 - x;
                },
                7 => {
                    sx = w - 1 - y;
                    sy = h - 1 - x;
                },
                8 => {
                    sx = w - 1 - y;
                    sy = x;
                },
                else => {},
            }
            const sp = src + (sy * w + sx) * 4;
            const dp = dst + (y * nw + x) * 4;
            dp[0] = sp[0];
            dp[1] = sp[1];
            dp[2] = sp[2];
            dp[3] = sp[3];
        }
    }
    freePtr(src);
    f.pixels = dst;
    f.width = @intCast(nw);
    f.height = @intCast(nh);
    if (swap) {
        const rx = f.rect_x;
        const ry = f.rect_y;
        const rw = f.rect_width;
        const rh = f.rect_height;
        f.rect_x = ry;
        f.rect_y = rx;
        f.rect_width = rh;
        f.rect_height = rw;
    }
    return OK;
}
fn applyOrientation(out: *Image, orientation: usize) c_int {
    if (orientation < 2 or orientation > 8) return OK;
    const frames = out.frames orelse return OK;
    if (out.frame_count <= 0) return OK;
    for (0..@intCast(out.frame_count)) |fi| {
        const rc = applyOrientationFrame(&frames[fi], orientation);
        if (rc != OK) return rc;
    }
    if (orientation >= 5) {
        const t = out.width;
        out.width = out.height;
        out.height = t;
    }
    return OK;
}

extern "c" fn pow(x: f64, y: f64) f64;
extern "c" fn exp(x: f64) f64;
fn powF(x: f64, y: f64) f64 { return pow(x, y); }
fn expF(x: f64) f64 { return exp(x); }

const ColorXform = struct {
    active: bool = false,
    m: [9]f64 = .{ 1, 0, 0, 0, 1, 0, 0, 0, 1 },
    lut: [3][256]f32 = @splat(@splat(0)),
    hdr_scale: f64 = 1,
    tone_map: bool = false,
    hlg_ootf: bool = false,
    lut_tag: ?[*]const u8 = null,
    lut_len: usize = 0,
    lut_kind: u8 = 0,
    lut_in: usize = 0,
    lut_out: usize = 0,
    lut_grid: usize = 0,
    lut_in_entries: usize = 0,
    lut_out_entries: usize = 0,
    lut_in_off: usize = 0,
    lut_clut_off: usize = 0,
    lut_out_off: usize = 0,
    lut_pcs_lab: bool = false,
    hdr_peak_nits: f64 = 0,
    mab_b_off: usize = 0,
    mab_mat_off: usize = 0,
    mab_m_off: usize = 0,
    mab_a_off: usize = 0,
    mab_grid: [4]usize = @splat(0),
    mab_clut_prec: usize = 1,
    icc_abs_scale: [3]f64 = .{ 1, 1, 1 },
};
var icc_intent_setting: u32 = 1;
export fn if_image_set_icc_intent(intent: c_int) callconv(.c) void {
    icc_intent_setting = if (intent < 0) 1 else if (intent > 3) 1 else @intCast(intent);
}
export fn if_image_get_icc_intent() callconv(.c) c_int {
    return @intCast(icc_intent_setting);
}

fn srgbDecodeF(v: f64) f64 {
    if (v <= 0.04045) return v / 12.92;
    return powF( (v + 0.055) / 1.055, 2.4);
}
fn srgbEncodeF(v: f64) f64 {
    if (v <= 0.0031308) return v * 12.92;
    return 1.055 * powF( v, 1.0 / 2.4) - 0.055;
}
fn pqDecodeF(v: f64) f64 {
    const m1: f64 = 2610.0 / 16384.0;
    const m2: f64 = 2523.0 / 4096.0 * 128.0;
    const c1: f64 = 3424.0 / 4096.0;
    const c2: f64 = 2413.0 / 4096.0 * 32.0;
    const c3: f64 = 2392.0 / 4096.0 * 32.0;
    const vp = powF( @max(v, 0), 1.0 / m2);
    const num = @max(vp - c1, 0);
    const den = c2 - c3 * vp;
    if (den <= 0) return 1;
    return powF( num / den, 1.0 / m1);
}
fn hlgDecodeF(v: f64) f64 {
    const a: f64 = 0.17883277;
    const b: f64 = 0.28466892;
    const cc: f64 = 0.55991073;
    if (v <= 0.5) return v * v / 3.0;
    return (expF((v - cc) / a) + b) / 12.0;
}

const TrcKind = enum { srgb, gamma, linear, pq, hlg };
fn colorSetTrc(xf: *ColorXform, kind: TrcKind, gamma: f64) void {
    for (0..3) |ch| {
        for (0..256) |i| {
            const v: f64 = @as(f64, @floatFromInt(i)) / 255.0;
            const lin = switch (kind) {
                .srgb => srgbDecodeF(v),
                .gamma => powF( v, gamma),
                .linear => v,
                .pq => pqDecodeF(v),
                .hlg => hlgDecodeF(v),
            };
            xf.lut[ch][i] = @floatCast(lin);
        }
    }
}

fn matMul3(a: [9]f64, b: [9]f64) [9]f64 {
    var r: [9]f64 = @splat(0);
    for (0..3) |i| {
        for (0..3) |j| {
            var s: f64 = 0;
            for (0..3) |k| s += a[i * 3 + k] * b[k * 3 + j];
            r[i * 3 + j] = s;
        }
    }
    return r;
}
fn matInv3(a: [9]f64) ?[9]f64 {
    const det = a[0] * (a[4] * a[8] - a[5] * a[7]) - a[1] * (a[3] * a[8] - a[5] * a[6]) + a[2] * (a[3] * a[7] - a[4] * a[6]);
    if (@abs(det) < 1e-12) return null;
    const id = 1.0 / det;
    return .{
        (a[4] * a[8] - a[5] * a[7]) * id,
        (a[2] * a[7] - a[1] * a[8]) * id,
        (a[1] * a[5] - a[2] * a[4]) * id,
        (a[5] * a[6] - a[3] * a[8]) * id,
        (a[0] * a[8] - a[2] * a[6]) * id,
        (a[2] * a[3] - a[0] * a[5]) * id,
        (a[3] * a[7] - a[4] * a[6]) * id,
        (a[1] * a[6] - a[0] * a[7]) * id,
        (a[0] * a[4] - a[1] * a[3]) * id,
    };
}
fn xyzFromXy(x: f64, y: f64) [3]f64 {
    if (y == 0) return .{ 0, 0, 0 };
    return .{ x / y, 1, (1 - x - y) / y };
}
fn primariesMatrix(white: [2]f64, r: [2]f64, g: [2]f64, b: [2]f64) ?[9]f64 {
    const xr = xyzFromXy(r[0], r[1]);
    const xg = xyzFromXy(g[0], g[1]);
    const xb = xyzFromXy(b[0], b[1]);
    const xw = xyzFromXy(white[0], white[1]);
    const prim = [9]f64{ xr[0], xg[0], xb[0], xr[1], xg[1], xb[1], xr[2], xg[2], xb[2] };
    const inv = matInv3(prim) orelse return null;
    var s: [3]f64 = @splat(0);
    for (0..3) |i| s[i] = inv[i * 3] * xw[0] + inv[i * 3 + 1] * xw[1] + inv[i * 3 + 2] * xw[2];
    var m: [9]f64 = undefined;
    for (0..3) |row| {
        for (0..3) |col| m[row * 3 + col] = prim[row * 3 + col] * s[col];
    }
    return m;
}
fn bradfordAdapt(src_white: [3]f64, dst_white: [3]f64) [9]f64 {
    const ma = [9]f64{ 0.8951, 0.2664, -0.1614, -0.7502, 1.7135, 0.0367, 0.0389, -0.0685, 1.0296 };
    const ma_inv = [9]f64{ 0.9869929, -0.1470543, 0.1599627, 0.4323053, 0.5183603, 0.0492912, -0.0085287, 0.0400428, 0.9684867 };
    var cs: [3]f64 = @splat(0);
    var cd: [3]f64 = @splat(0);
    for (0..3) |i| {
        cs[i] = ma[i * 3] * src_white[0] + ma[i * 3 + 1] * src_white[1] + ma[i * 3 + 2] * src_white[2];
        cd[i] = ma[i * 3] * dst_white[0] + ma[i * 3 + 1] * dst_white[1] + ma[i * 3 + 2] * dst_white[2];
    }
    var diag: [9]f64 = @splat(0);
    for (0..3) |i| diag[i * 3 + i] = if (cs[i] != 0) cd[i] / cs[i] else 1;
    return matMul3(ma_inv, matMul3(diag, ma));
}
const d65_xyz = [3]f64{ 0.95047, 1.0, 1.08883 };
const d50_xyz = [3]f64{ 0.96422, 1.0, 0.82521 };
fn xyzD65ToSrgbLinear() [9]f64 {
    return .{ 3.2404542, -1.5371385, -0.4985314, -0.9692660, 1.8760108, 0.0415560, 0.0556434, -0.2040259, 1.0572252 };
}
fn colorFromPrimaries(xf: *ColorXform, white: [2]f64, r: [2]f64, g: [2]f64, b: [2]f64) bool {
    const m = primariesMatrix(white, r, g, b) orelse return false;
    const wxyz = xyzFromXy(white[0], white[1]);
    const adapt = bradfordAdapt(wxyz, d65_xyz);
    xf.m = matMul3(xyzD65ToSrgbLinear(), matMul3(adapt, m));
    return true;
}
fn colorFinalize(xf: *ColorXform) void {
    var max_dev: f64 = 0;
    for (0..9) |i| {
        const want: f64 = if (i % 4 == 0) 1 else 0;
        max_dev = @max(max_dev, @abs(xf.m[i] - want));
    }
    var lut_dev: f64 = 0;
    for (0..3) |ch| {
        for (0..256) |i| {
            const want = srgbDecodeF(@as(f64, @floatFromInt(i)) / 255.0);
            lut_dev = @max(lut_dev, @abs(@as(f64, xf.lut[ch][i]) - want));
        }
    }
    var abs_dev: f64 = 0;
    for (0..3) |i| abs_dev = @max(abs_dev, @abs(xf.icc_abs_scale[i] - 1));
    xf.active = max_dev > 0.004 or lut_dev > 0.004 or abs_dev > 0.004 or xf.tone_map or xf.lut_kind != 0;
}
fn pqEncodeF(v: f64) f64 {
    const m1: f64 = 2610.0 / 16384.0;
    const m2: f64 = 2523.0 / 4096.0 * 128.0;
    const c1: f64 = 3424.0 / 4096.0;
    const c2: f64 = 2413.0 / 4096.0 * 32.0;
    const c3: f64 = 2392.0 / 4096.0 * 32.0;
    const vp = powF(@max(v, 0), m1);
    return powF((c1 + c2 * vp) / (1.0 + c3 * vp), m2);
}
fn toneMapHdr(sr: *f64, sg: *f64, sb: *f64, scale: f64, peak_nits_in: f64) void {
    const peak_ref = scale * 203.0;
    const src_peak = if (peak_nits_in > 203) @min(peak_nits_in, 10000.0) else peak_ref;
    const y = 0.2126 * sr.* + 0.7152 * sg.* + 0.0722 * sb.*;
    sr.* *= scale;
    sg.* *= scale;
    sb.* *= scale;
    if (y <= 0 or src_peak <= 203) return;
    const e_nits = y * peak_ref;
    const pq_src = pqEncodeF(src_peak / 10000.0);
    if (pq_src <= 0) return;
    const x = pqEncodeF(e_nits / 10000.0) / pq_src;
    const dst = pqEncodeF(203.0 / 10000.0) / pq_src;
    const ks = 1.5 * dst - 0.5;
    var mapped = x;
    if (x > ks) {
        const t = @max(0, @min(1, (x - ks) / (1.0 - ks)));
        const t2 = t * t;
        const t3 = t2 * t;
        mapped = (2 * t3 - 3 * t2 + 1) * ks + (t3 - 2 * t2 + t) * (1.0 - ks) + (-2 * t3 + 3 * t2) * dst;
    }
    const out_nits = pqDecodeF(mapped * pq_src) * 10000.0;
    const y_out = out_nits / 203.0;
    const y_scaled = y * scale;
    if (y_scaled > 0) {
        const f = y_out / y_scaled;
        sr.* *= f;
        sg.* *= f;
        sb.* *= f;
    }
}
fn colorApplyHdrPeak(xf: *ColorXform, peak_nits: f64) void {
    if (!xf.tone_map or peak_nits <= 203) return;
    xf.hdr_peak_nits = @min(peak_nits, 10000.0);
}
fn applyColorXformRow(px: [*]u8, n: usize, xf: *const ColorXform) void {
    if (!xf.active) return;
    for (0..n) |i| {
        const p = px + i * 4;
        var sr: f64 = 0;
        var sg: f64 = 0;
        var sb: f64 = 0;
        if (xf.lut_kind != 0) {
            const lin = iccLutApply(xf, p[0], p[1], p[2]);
            sr = lin[0];
            sg = lin[1];
            sb = lin[2];
        } else {
            var lr: f64 = xf.lut[0][p[0]];
            var lg: f64 = xf.lut[1][p[1]];
            var lb: f64 = xf.lut[2][p[2]];
            if (xf.hlg_ootf) {
                const ys = 0.2627 * lr + 0.6780 * lg + 0.0593 * lb;
                const gain = if (ys > 0) powF(ys, 0.2) else 0;
                lr *= gain;
                lg *= gain;
                lb *= gain;
            }
            sr = xf.m[0] * lr + xf.m[1] * lg + xf.m[2] * lb;
            sg = xf.m[3] * lr + xf.m[4] * lg + xf.m[5] * lb;
            sb = xf.m[6] * lr + xf.m[7] * lg + xf.m[8] * lb;
            if (xf.tone_map) toneMapHdr(&sr, &sg, &sb, xf.hdr_scale, xf.hdr_peak_nits);
        }
        p[0] = clampByteF(srgbEncodeF(@max(sr, 0)) * 255.0);
        p[1] = clampByteF(srgbEncodeF(@max(sg, 0)) * 255.0);
        p[2] = clampByteF(srgbEncodeF(@max(sb, 0)) * 255.0);
    }
}
fn applyColorXform(out: *Image, xf: *const ColorXform) void {
    if (!xf.active) return;
    const frames = out.frames orelse return;
    if (out.frame_count <= 0) return;
    for (0..@intCast(out.frame_count)) |fi| {
        const f = &frames[fi];
        const px = f.pixels orelse continue;
        const n: usize = @intCast(f.width * f.height);
        applyColorXformRow(px, n, xf);
    }
}

fn iccS15(data: [*]const u8) f64 {
    const v: i32 = @bitCast(rd32be(data));
    return @as(f64, @floatFromInt(v)) / 65536.0;
}
fn iccFindTag(data: [*]const u8, len: usize, sig: []const u8) ?[2]usize {
    if (len < 132) return null;
    const count: usize = rd32be(data + 128);
    if (count > 256 or 132 + count * 12 > len) return null;
    for (0..count) |i| {
        const e = data + 132 + i * 12;
        if (memEq(e, sig)) {
            const off: usize = rd32be(e + 4);
            const size: usize = rd32be(e + 8);
            if (off + size > len or size < 8) return null;
            return .{ off, size };
        }
    }
    return null;
}
fn iccParseTrc(data: [*]const u8, len: usize, sig: []const u8, lut: *[256]f32) bool {
    const tag = iccFindTag(data, len, sig) orelse return false;
    const off = tag[0];
    const size = tag[1];
    const t = data + off;
    if (memEq(t, "curv")) {
        if (size < 12) return false;
        const count: usize = rd32be(t + 8);
        if (count == 0) {
            for (0..256) |i| lut[i] = @floatCast(@as(f64, @floatFromInt(i)) / 255.0);
            return true;
        }
        if (count == 1) {
            if (size < 14) return false;
            const gamma: f64 = @as(f64, @floatFromInt(rd16be(t + 12))) / 256.0;
            for (0..256) |i| lut[i] = @floatCast(powF( @as(f64, @floatFromInt(i)) / 255.0, gamma));
            return true;
        }
        if (count > size / 2 or size < 12 + count * 2) return false;
        for (0..256) |i| {
            const pos: f64 = @as(f64, @floatFromInt(i)) / 255.0 * @as(f64, @floatFromInt(count - 1));
            const idx0: usize = @intFromFloat(@floor(pos));
            const idx1 = minUsize(idx0 + 1, count - 1);
            const frac = pos - @floor(pos);
            const v0: f64 = @as(f64, @floatFromInt(rd16be(t + 12 + idx0 * 2))) / 65535.0;
            const v1: f64 = @as(f64, @floatFromInt(rd16be(t + 12 + idx1 * 2))) / 65535.0;
            lut[i] = @floatCast(v0 * (1 - frac) + v1 * frac);
        }
        return true;
    }
    if (memEq(t, "para")) {
        if (size < 12) return false;
        const ftype: usize = rd16be(t + 8);
        const nparams: usize = switch (ftype) {
            0 => 1,
            1 => 3,
            2 => 4,
            3 => 5,
            4 => 7,
            else => return false,
        };
        if (size < 12 + nparams * 4) return false;
        var par: [7]f64 = @splat(0);
        for (0..nparams) |i| par[i] = iccS15(t + 12 + i * 4);
        for (0..256) |i| {
            const x: f64 = @as(f64, @floatFromInt(i)) / 255.0;
            var y: f64 = x;
            switch (ftype) {
                0 => y = powF( x, par[0]),
                1 => y = if (par[1] != 0 and x >= -par[2] / par[1]) powF(@max(par[1] * x + par[2], 0), par[0]) else 0,
                2 => y = if (par[1] != 0 and x >= -par[2] / par[1]) powF(@max(par[1] * x + par[2], 0), par[0]) + par[3] else par[3],
                3 => y = if (x >= par[4]) powF(@max(par[1] * x + par[2], 0), par[0]) else par[3] * x,
                4 => y = if (x >= par[6]) powF(@max(par[1] * x + par[2], 0), par[0]) + par[5] else par[3] * x + par[4],
                else => {},
            }
            lut[i] = @floatCast(if (y > 0) @min(y, 16) else 0);
        }
        return true;
    }
    return false;
}
fn iccLutTableVal(t: [*]const u8, off: usize, entries: usize, kind: u8, x: f64) f64 {
    if (entries == 0) return x;
    if (entries == 1) {
        return if (kind == 1) @as(f64, @floatFromInt(t[off])) / 255.0 else @as(f64, @floatFromInt(rd16be(t + off))) / 65535.0;
    }
    const pos = (if (x > 0) @min(1, x) else 0) * @as(f64, @floatFromInt(entries - 1));
    const idx0: usize = @intFromFloat(@floor(pos));
    const idx1 = minUsize(idx0 + 1, entries - 1);
    const frac = pos - @floor(pos);
    var v0: f64 = 0;
    var v1: f64 = 0;
    if (kind == 1) {
        v0 = @as(f64, @floatFromInt(t[off + idx0])) / 255.0;
        v1 = @as(f64, @floatFromInt(t[off + idx1])) / 255.0;
    } else {
        v0 = @as(f64, @floatFromInt(rd16be(t + off + idx0 * 2))) / 65535.0;
        v1 = @as(f64, @floatFromInt(rd16be(t + off + idx1 * 2))) / 65535.0;
    }
    return v0 * (1 - frac) + v1 * frac;
}
fn iccCurveEval(t: [*]const u8, size: usize, off: usize, x_in: f64) f64 {
    if (off + 12 > size) return x_in;
    const cv = t + off;
    const x = if (x_in > 0) @min(1, x_in) else 0;
    if (memEq(cv, "curv")) {
        const count: usize = rd32be(cv + 8);
        if (count == 0) return x;
        if (count == 1) {
            if (off + 14 > size) return x;
            const gamma: f64 = @as(f64, @floatFromInt(rd16be(cv + 12))) / 256.0;
            return powF(x, gamma);
        }
        if (count > size / 2 or off > size or off + 12 + count * 2 > size) return x;
        const pos = x * @as(f64, @floatFromInt(count - 1));
        const idx0: usize = @intFromFloat(@floor(pos));
        const idx1 = minUsize(idx0 + 1, count - 1);
        const frac = pos - @floor(pos);
        const v0: f64 = @as(f64, @floatFromInt(rd16be(cv + 12 + idx0 * 2))) / 65535.0;
        const v1: f64 = @as(f64, @floatFromInt(rd16be(cv + 12 + idx1 * 2))) / 65535.0;
        return v0 * (1 - frac) + v1 * frac;
    }
    if (memEq(cv, "para")) {
        const ftype: usize = rd16be(cv + 8);
        const nparams: usize = switch (ftype) {
            0 => 1,
            1 => 3,
            2 => 4,
            3 => 5,
            4 => 7,
            else => return x,
        };
        if (off + 12 + nparams * 4 > size) return x;
        var par: [7]f64 = @splat(0);
        for (0..nparams) |i| par[i] = iccS15(cv + 12 + i * 4);
        var y: f64 = x;
        switch (ftype) {
            0 => y = powF(x, par[0]),
            1 => y = if (par[1] != 0 and x >= -par[2] / par[1]) powF(@max(par[1] * x + par[2], 0), par[0]) else 0,
            2 => y = if (par[1] != 0 and x >= -par[2] / par[1]) powF(@max(par[1] * x + par[2], 0), par[0]) + par[3] else par[3],
            3 => y = if (x >= par[4]) powF(@max(par[1] * x + par[2], 0), par[0]) else par[3] * x,
            4 => y = if (x >= par[6]) powF(@max(par[1] * x + par[2], 0), par[0]) + par[5] else par[3] * x + par[4],
            else => {},
        }
        return if (y > 0) @min(y, 16) else 0;
    }
    return x;
}
fn iccCurveSize(t: [*]const u8, size: usize, off: usize) usize {
    if (off + 12 > size) return 0;
    const cv = t + off;
    var n: usize = 0;
    if (memEq(cv, "curv")) {
        const count: usize = rd32be(cv + 8);
        if (count > size / 2) return 0;
        n = 12 + count * 2;
        if (count == 1) n = 14;
    } else if (memEq(cv, "para")) {
        const ftype: usize = rd16be(cv + 8);
        const nparams: usize = switch (ftype) {
            0 => 1,
            1 => 3,
            2 => 4,
            3 => 5,
            4 => 7,
            else => 0,
        };
        n = 12 + nparams * 4;
    } else return 0;
    return (n + 3) & ~@as(usize, 3);
}
fn iccMabApply(xf: *const ColorXform, r8: u8, g8: u8, b8: u8) [3]f64 {
    const t = xf.lut_tag orelse return .{ 0, 0, 0 };
    const size = xf.lut_len;
    var vals: [4]f64 = .{ @as(f64, @floatFromInt(r8)) / 255.0, @as(f64, @floatFromInt(g8)) / 255.0, @as(f64, @floatFromInt(b8)) / 255.0, 0 };
    if (xf.mab_a_off != 0) {
        var off = xf.mab_a_off;
        for (0..xf.lut_in) |ch| {
            vals[ch] = iccCurveEval(t, size, off, vals[ch]);
            off += iccCurveSize(t, size, off);
        }
    }
    var pcs: [3]f64 = @splat(0);
    if (xf.lut_clut_off != 0) {
        const nin = xf.lut_in;
        var base: [4]usize = @splat(0);
        var frac: [4]f64 = @splat(0);
        for (0..nin) |ch| {
            const grid = xf.mab_grid[ch];
            const coord = @max(0, @min(1, vals[ch])) * @as(f64, @floatFromInt(grid - 1));
            const fl = @floor(coord);
            base[ch] = @min(@as(usize, @intFromFloat(fl)), grid - 2);
            frac[ch] = @min(coord - @as(f64, @floatFromInt(base[ch])), 1);
        }
        const corners: usize = @as(usize, 1) << @intCast(nin);
        for (0..corners) |mask| {
            var weight: f64 = 1;
            var index: usize = 0;
            for (0..nin) |ch| {
                const bit = (mask >> @intCast(nin - 1 - ch)) & 1;
                weight *= if (bit == 1) frac[ch] else 1 - frac[ch];
                index = index * xf.mab_grid[ch] + base[ch] + bit;
            }
            if (weight == 0) continue;
            for (0..3) |ch| {
                const off = xf.lut_clut_off + (index * xf.lut_out + ch) * xf.mab_clut_prec;
                if (off + xf.mab_clut_prec > size) continue;
                const raw: f64 = if (xf.mab_clut_prec == 1) @as(f64, @floatFromInt(t[off])) / 255.0 else @as(f64, @floatFromInt(rd16be(t + off))) / 65535.0;
                pcs[ch] += weight * raw;
            }
        }
    } else {
        pcs = .{ vals[0], vals[1], vals[2] };
    }
    if (xf.mab_m_off != 0) {
        var off = xf.mab_m_off;
        for (0..3) |ch| {
            pcs[ch] = iccCurveEval(t, size, off, pcs[ch]);
            off += iccCurveSize(t, size, off);
        }
    }
    if (xf.mab_mat_off != 0 and xf.mab_mat_off + 48 <= size) {
        var out3: [3]f64 = undefined;
        for (0..3) |row| {
            var v = iccS15(t + xf.mab_mat_off + (9 + row) * 4);
            for (0..3) |col| v += iccS15(t + xf.mab_mat_off + (row * 3 + col) * 4) * pcs[col];
            out3[row] = v;
        }
        pcs = out3;
    }
    if (xf.mab_b_off != 0) {
        var off = xf.mab_b_off;
        for (0..3) |ch| {
            pcs[ch] = iccCurveEval(t, size, off, pcs[ch]);
            off += iccCurveSize(t, size, off);
        }
    }
    var xyz: [3]f64 = undefined;
    if (xf.lut_pcs_lab) {
        const lab = [3]f64{ pcs[0] * 100.0, pcs[1] * 255.0 - 128.0, pcs[2] * 255.0 - 128.0 };
        const fy = (lab[0] + 16.0) / 116.0;
        const fx = fy + lab[1] / 500.0;
        const fz = fy - lab[2] / 200.0;
        const delta: f64 = 6.0 / 29.0;
        const finv = struct {
            fn f(v: f64, d: f64) f64 {
                if (v > d) return v * v * v;
                return 3 * d * d * (v - 16.0 / 116.0);
            }
        }.f;
        xyz = .{ 0.9642 * finv(fx, delta), finv(fy, delta), 0.8249 * finv(fz, delta) };
    } else {
        xyz = .{ pcs[0] * 1.999969482421875, pcs[1] * 1.999969482421875, pcs[2] * 1.999969482421875 };
    }
    for (0..3) |ch| xyz[ch] *= xf.icc_abs_scale[ch];
    return .{
        xf.m[0] * xyz[0] + xf.m[1] * xyz[1] + xf.m[2] * xyz[2],
        xf.m[3] * xyz[0] + xf.m[4] * xyz[1] + xf.m[5] * xyz[2],
        xf.m[6] * xyz[0] + xf.m[7] * xyz[1] + xf.m[8] * xyz[2],
    };
}
fn iccLutApply(xf: *const ColorXform, r8: u8, g8: u8, b8: u8) [3]f64 {
    if (xf.lut_kind == 3) return iccMabApply(xf, r8, g8, b8);
    const t = xf.lut_tag orelse return .{ 0, 0, 0 };
    const inp = [3]f64{ @as(f64, @floatFromInt(r8)) / 255.0, @as(f64, @floatFromInt(g8)) / 255.0, @as(f64, @floatFromInt(b8)) / 255.0 };
    const nin = xf.lut_in;
    var coord: [3]f64 = @splat(0);
    const elem: usize = if (xf.lut_kind == 1) 1 else 2;
    for (0..nin) |ch| {
        const v = iccLutTableVal(t, xf.lut_in_off + ch * xf.lut_in_entries * elem, xf.lut_in_entries, xf.lut_kind, inp[ch]);
        coord[ch] = @max(0, @min(1, v)) * @as(f64, @floatFromInt(xf.lut_grid - 1));
    }
    var base: [3]usize = @splat(0);
    var frac: [3]f64 = @splat(0);
    for (0..nin) |ch| {
        const fl = @floor(coord[ch]);
        base[ch] = @min(@as(usize, @intFromFloat(fl)), xf.lut_grid - 2);
        frac[ch] = coord[ch] - @as(f64, @floatFromInt(base[ch]));
        if (frac[ch] > 1) frac[ch] = 1;
    }
    var pcs: [3]f64 = @splat(0);
    if (nin == 3) {
        const fx = frac[0];
        const fy = frac[1];
        const fz = frac[2];
        var corner_bits: [4][3]usize = undefined;
        var weights: [4]f64 = undefined;
        if (fx >= fy and fy >= fz) {
            corner_bits = .{ .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 1, 1, 0 }, .{ 1, 1, 1 } };
            weights = .{ 1 - fx, fx - fy, fy - fz, fz };
        } else if (fx >= fz and fz >= fy) {
            corner_bits = .{ .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 1, 0, 1 }, .{ 1, 1, 1 } };
            weights = .{ 1 - fx, fx - fz, fz - fy, fy };
        } else if (fz >= fx and fx >= fy) {
            corner_bits = .{ .{ 0, 0, 0 }, .{ 0, 0, 1 }, .{ 1, 0, 1 }, .{ 1, 1, 1 } };
            weights = .{ 1 - fz, fz - fx, fx - fy, fy };
        } else if (fy >= fx and fx >= fz) {
            corner_bits = .{ .{ 0, 0, 0 }, .{ 0, 1, 0 }, .{ 1, 1, 0 }, .{ 1, 1, 1 } };
            weights = .{ 1 - fy, fy - fx, fx - fz, fz };
        } else if (fy >= fz and fz >= fx) {
            corner_bits = .{ .{ 0, 0, 0 }, .{ 0, 1, 0 }, .{ 0, 1, 1 }, .{ 1, 1, 1 } };
            weights = .{ 1 - fy, fy - fz, fz - fx, fx };
        } else {
            corner_bits = .{ .{ 0, 0, 0 }, .{ 0, 0, 1 }, .{ 0, 1, 1 }, .{ 1, 1, 1 } };
            weights = .{ 1 - fz, fz - fy, fy - fx, fx };
        }
        for (0..4) |ci| {
            if (weights[ci] == 0) continue;
            var index: usize = 0;
            for (0..3) |ch| index = index * xf.lut_grid + base[ch] + corner_bits[ci][ch];
            for (0..3) |ch| {
                const off = xf.lut_clut_off + (index * xf.lut_out + ch) * elem;
                const raw: f64 = if (xf.lut_kind == 1) @as(f64, @floatFromInt(t[off])) / 255.0 else @as(f64, @floatFromInt(rd16be(t + off))) / 65535.0;
                pcs[ch] += weights[ci] * raw;
            }
        }
    } else {
        const corners: usize = @as(usize, 1) << @intCast(nin);
        for (0..corners) |mask| {
            var weight: f64 = 1;
            var index: usize = 0;
            for (0..nin) |ch| {
                const bit = (mask >> @intCast(nin - 1 - ch)) & 1;
                weight *= if (bit == 1) frac[ch] else 1 - frac[ch];
                index = index * xf.lut_grid + base[ch] + bit;
            }
            if (weight == 0) continue;
            for (0..3) |ch| {
                const off = xf.lut_clut_off + (index * xf.lut_out + ch) * elem;
                const raw: f64 = if (xf.lut_kind == 1) @as(f64, @floatFromInt(t[off])) / 255.0 else @as(f64, @floatFromInt(rd16be(t + off))) / 65535.0;
                pcs[ch] += weight * raw;
            }
        }
    }
    for (0..3) |ch| {
        pcs[ch] = iccLutTableVal(t, xf.lut_out_off + ch * xf.lut_out_entries * elem, xf.lut_out_entries, xf.lut_kind, pcs[ch]);
    }
    var xyz: [3]f64 = undefined;
    if (xf.lut_pcs_lab) {
        var lab: [3]f64 = undefined;
        if (xf.lut_kind == 1) {
            lab = .{ pcs[0] * 100.0, pcs[1] * 255.0 - 128.0, pcs[2] * 255.0 - 128.0 };
        } else {
            lab = .{ pcs[0] * 65535.0 / 652.8, pcs[1] * 65535.0 / 256.0 - 128.0, pcs[2] * 65535.0 / 256.0 - 128.0 };
        }
        const fy = (lab[0] + 16.0) / 116.0;
        const fx = fy + lab[1] / 500.0;
        const fz = fy - lab[2] / 200.0;
        const delta: f64 = 6.0 / 29.0;
        const finv = struct {
            fn f(v: f64, d: f64) f64 {
                if (v > d) return v * v * v;
                return 3 * d * d * (v - 16.0 / 116.0);
            }
        }.f;
        xyz = .{ 0.9642 * finv(fx, delta), finv(fy, delta), 0.8249 * finv(fz, delta) };
    } else {
        const scale: f64 = if (xf.lut_kind == 1) 255.0 / 128.0 else 65535.0 / 32768.0;
        xyz = .{ pcs[0] * scale, pcs[1] * scale, pcs[2] * scale };
    }
    for (0..3) |ch| xyz[ch] *= xf.icc_abs_scale[ch];
    return .{
        xf.m[0] * xyz[0] + xf.m[1] * xyz[1] + xf.m[2] * xyz[2],
        xf.m[3] * xyz[0] + xf.m[4] * xyz[1] + xf.m[5] * xyz[2],
        xf.m[6] * xyz[0] + xf.m[7] * xyz[1] + xf.m[8] * xyz[2],
    };
}
fn iccParseLutTag(xf: *ColorXform, data: [*]const u8, len: usize, sig: []const u8) bool {
    const tag = iccFindTag(data, len, sig) orelse return false;
    const t = data + tag[0];
    const size = tag[1];
    var kind: u8 = 0;
    if (memEq(t, "mft1")) {
        kind = 1;
    } else if (memEq(t, "mft2")) {
        kind = 2;
    } else if (memEq(t, "mAB ")) {
        if (size < 32) return false;
        const nin: usize = t[8];
        const nout: usize = t[9];
        if (nin < 1 or nin > 4 or nout != 3) return false;
        const b_off: usize = rd32be(t + 12);
        const mat_off: usize = rd32be(t + 16);
        const m_off: usize = rd32be(t + 20);
        const clut_off: usize = rd32be(t + 24);
        const a_off: usize = rd32be(t + 28);
        if (b_off >= size and b_off != 0) return false;
        if (mat_off >= size and mat_off != 0) return false;
        if (m_off >= size and m_off != 0) return false;
        if (a_off >= size and a_off != 0) return false;
        var grid: [4]usize = @splat(0);
        var clut_data_off: usize = 0;
        var clut_prec: usize = 1;
        if (clut_off != 0) {
            if (clut_off + 20 > size) return false;
            var clut_count: usize = 1;
            for (0..nin) |ch| {
                grid[ch] = t[clut_off + ch];
                if (grid[ch] < 2 or grid[ch] > 255) return false;
                clut_count *= grid[ch];
                if (clut_count > 16777216) return false;
            }
            clut_prec = t[clut_off + 16];
            if (clut_prec != 1 and clut_prec != 2) return false;
            clut_data_off = clut_off + 20;
            if (clut_data_off + clut_count * nout * clut_prec > size) return false;
        }
        xf.lut_tag = t;
        xf.lut_len = size;
        xf.lut_kind = 3;
        xf.lut_in = nin;
        xf.lut_out = nout;
        xf.lut_grid = if (nin > 0) grid[0] else 0;
        xf.lut_clut_off = clut_data_off;
        xf.lut_pcs_lab = memEq(data + 20, "Lab ");
        xf.mab_b_off = b_off;
        xf.mab_mat_off = mat_off;
        xf.mab_m_off = m_off;
        xf.mab_a_off = a_off;
        xf.mab_grid = grid;
        xf.mab_clut_prec = clut_prec;
        const adapt = bradfordAdapt(d50_xyz, d65_xyz);
        xf.m = matMul3(xyzD65ToSrgbLinear(), adapt);
        colorFinalize(xf);
        return true;
    } else return false;
    if (size < 48) return false;
    const nin: usize = t[8];
    const nout: usize = t[9];
    const grid: usize = t[10];
    if (nin < 1 or nin > 3 or nout != 3 or grid < 2 or grid > 64) return false;
    var in_entries: usize = 256;
    var out_entries: usize = 256;
    var in_off: usize = 48;
    if (kind == 2) {
        if (size < 52) return false;
        in_entries = rd16be(t + 48);
        out_entries = rd16be(t + 50);
        in_off = 52;
        if (in_entries == 0 or out_entries == 0 or in_entries > 4096 or out_entries > 4096) return false;
    }
    const elem: usize = if (kind == 1) 1 else 2;
    var clut_count: usize = 1;
    for (0..nin) |_| clut_count *= grid;
    const clut_off = in_off + nin * in_entries * elem;
    const out_off = clut_off + clut_count * nout * elem;
    const need = out_off + nout * out_entries * elem;
    if (need > size) return false;
    xf.lut_tag = t;
    xf.lut_len = size;
    xf.lut_kind = kind;
    xf.lut_in = nin;
    xf.lut_out = nout;
    xf.lut_grid = grid;
    xf.lut_in_entries = in_entries;
    xf.lut_out_entries = out_entries;
    xf.lut_in_off = in_off;
    xf.lut_clut_off = clut_off;
    xf.lut_out_off = out_off;
    xf.lut_pcs_lab = memEq(data + 20, "Lab ");
    const adapt = bradfordAdapt(d50_xyz, d65_xyz);
    xf.m = matMul3(xyzD65ToSrgbLinear(), adapt);
    colorFinalize(xf);
    return true;
}
fn colorFromIcc(xf: *ColorXform, data: [*]const u8, len: usize) bool {
    return colorFromIccIntent(xf, data, len, icc_intent_setting);
}
fn iccMediaWhiteScale(data: [*]const u8, len: usize) [3]f64 {
    const tag = iccFindTag(data, len, "wtpt") orelse return .{ 1, 1, 1 };
    if (tag[1] < 20) return .{ 1, 1, 1 };
    const t = data + tag[0];
    if (!memEq(t, "XYZ ")) return .{ 1, 1, 1 };
    var out: [3]f64 = .{ 1, 1, 1 };
    for (0..3) |ch| {
        const v = iccS15(t + 8 + ch * 4);
        if (v > 0.0001 and v < 4) out[ch] = v / d50_xyz[ch];
    }
    return out;
}
fn colorFromIccIntent(xf: *ColorXform, data: [*]const u8, len: usize, intent: u32) bool {
    if (len < 132) return false;
    xf.icc_abs_scale = if (intent == 3) iccMediaWhiteScale(data, len) else .{ 1, 1, 1 };
    if (memEq(data + 16, "RGB ") or memEq(data + 16, "GRAY")) {
        const order: [3][]const u8 = switch (intent) {
            0 => .{ "A2B0", "A2B1", "A2B2" },
            2 => .{ "A2B2", "A2B1", "A2B0" },
            else => .{ "A2B1", "A2B0", "A2B2" },
        };
        for (order) |tag_name| {
            if (iccParseLutTag(xf, data, len, tag_name)) return true;
        }
    }
    const rtag = iccFindTag(data, len, "rXYZ");
    const gtag = iccFindTag(data, len, "gXYZ");
    const btag = iccFindTag(data, len, "bXYZ");
    if (rtag == null or gtag == null or btag == null) {
        var lut: [256]f32 = undefined;
        if (iccParseTrc(data, len, "kTRC", &lut)) {
            const adapt = bradfordAdapt(d50_xyz, d65_xyz);
            var diag: [9]f64 = @splat(0);
            for (0..3) |ch| diag[ch * 3 + ch] = xf.icc_abs_scale[ch];
            xf.m = matMul3(xyzD65ToSrgbLinear(), matMul3(adapt, diag));
            for (0..3) |ch| xf.lut[ch] = lut;
            colorFinalize(xf);
            return true;
        }
        return false;
    }
    var cols: [3][3]f64 = undefined;
    const tags = [3][2]usize{ rtag.?, gtag.?, btag.? };
    for (0..3) |ci| {
        if (tags[ci][1] < 20) return false;
        const t = data + tags[ci][0];
        if (!memEq(t, "XYZ ")) return false;
        for (0..3) |row| cols[ci][row] = iccS15(t + 8 + row * 4);
    }
    const src = [9]f64{
        cols[0][0], cols[1][0], cols[2][0],
        cols[0][1], cols[1][1], cols[2][1],
        cols[0][2], cols[1][2], cols[2][2],
    };
    var scaled_src = src;
    for (0..3) |row| {
        for (0..3) |col| scaled_src[row * 3 + col] *= xf.icc_abs_scale[row];
    }
    const adapt = bradfordAdapt(d50_xyz, d65_xyz);
    xf.m = matMul3(xyzD65ToSrgbLinear(), matMul3(adapt, scaled_src));
    if (!iccParseTrc(data, len, "rTRC", &xf.lut[0])) colorSetTrc(xf, .gamma, 2.2);
    if (!iccParseTrc(data, len, "gTRC", &xf.lut[1])) xf.lut[1] = xf.lut[0];
    if (!iccParseTrc(data, len, "bTRC", &xf.lut[2])) xf.lut[2] = xf.lut[0];
    colorFinalize(xf);
    return true;
}
fn colorFromCicp(xf: *ColorXform, primaries: u8, transfer: u8, matrix_coeff: u8) bool {
    if (matrix_coeff != 0) return false;
    var white = [2]f64{ 0.3127, 0.3290 };
    var r = [2]f64{ 0.64, 0.33 };
    var g = [2]f64{ 0.30, 0.60 };
    var b = [2]f64{ 0.15, 0.06 };
    switch (primaries) {
        1 => {},
        9 => {
            r = .{ 0.708, 0.292 };
            g = .{ 0.170, 0.797 };
            b = .{ 0.131, 0.046 };
        },
        12 => {
            r = .{ 0.680, 0.320 };
            g = .{ 0.265, 0.690 };
            b = .{ 0.150, 0.060 };
        },
        11 => {
            white = .{ 0.314, 0.351 };
            r = .{ 0.680, 0.320 };
            g = .{ 0.265, 0.690 };
            b = .{ 0.150, 0.060 };
        },
        10 => {
            white = .{ 0.314, 0.351 };
            r = .{ 0.630, 0.340 };
            g = .{ 0.295, 0.605 };
            b = .{ 0.155, 0.077 };
        },
        22 => {
            r = .{ 0.630, 0.340 };
            g = .{ 0.310, 0.595 };
            b = .{ 0.155, 0.070 };
        },
        else => return false,
    }
    if (!colorFromPrimaries(xf, white, r, g, b)) return false;
    switch (transfer) {
        13 => colorSetTrc(xf, .srgb, 0),
        8 => colorSetTrc(xf, .linear, 0),
        16 => {
            colorSetTrc(xf, .pq, 0);
            xf.tone_map = true;
            xf.hdr_scale = 10000.0 / 203.0;
        },
        18 => {
            colorSetTrc(xf, .hlg, 0);
            xf.tone_map = true;
            xf.hlg_ootf = true;
            xf.hdr_scale = 1000.0 / 203.0;
        },
        4 => colorSetTrc(xf, .gamma, 2.2),
        5 => colorSetTrc(xf, .gamma, 2.8),
        6, 14, 15 => colorSetTrc(xf, .gamma, 1.0 / 0.45),
        7 => colorSetTrc(xf, .gamma, 1.0 / 0.45),
        else => return false,
    }
    colorFinalize(xf);
    return true;
}


fn resizeRgba(src: [*]const u8, w: usize, h: usize, nw: usize, nh: usize, mode: c_int, dst: [*]u8) void {
    if (mode == 1 and (nw < w or nh < h)) {
        for (0..nh) |y| {
            const y0 = @as(f64, @floatFromInt(y)) * @as(f64, @floatFromInt(h)) / @as(f64, @floatFromInt(nh));
            const y1 = @as(f64, @floatFromInt(y + 1)) * @as(f64, @floatFromInt(h)) / @as(f64, @floatFromInt(nh));
            for (0..nw) |x| {
                const x0 = @as(f64, @floatFromInt(x)) * @as(f64, @floatFromInt(w)) / @as(f64, @floatFromInt(nw));
                const x1 = @as(f64, @floatFromInt(x + 1)) * @as(f64, @floatFromInt(w)) / @as(f64, @floatFromInt(nw));
                var acc: [4]f64 = @splat(0);
                var wsum: f64 = 0;
                var sy: usize = @intFromFloat(y0);
                const sy_end: usize = @intFromFloat(@ceil(y1));
                while (sy < sy_end and sy < h) : (sy += 1) {
                    const wy = @min(y1, @as(f64, @floatFromInt(sy + 1))) - @max(y0, @as(f64, @floatFromInt(sy)));
                    if (wy <= 0) continue;
                    var sx: usize = @intFromFloat(x0);
                    const sx_end: usize = @intFromFloat(@ceil(x1));
                    while (sx < sx_end and sx < w) : (sx += 1) {
                        const wx = @min(x1, @as(f64, @floatFromInt(sx + 1))) - @max(x0, @as(f64, @floatFromInt(sx)));
                        if (wx <= 0) continue;
                        const weight = wx * wy;
                        const sp = src + (sy * w + sx) * 4;
                        const a: f64 = @floatFromInt(sp[3]);
                        acc[0] += @as(f64, @floatFromInt(sp[0])) * a * weight;
                        acc[1] += @as(f64, @floatFromInt(sp[1])) * a * weight;
                        acc[2] += @as(f64, @floatFromInt(sp[2])) * a * weight;
                        acc[3] += a * weight;
                        wsum += weight;
                    }
                }
                const dp = dst + (y * nw + x) * 4;
                if (wsum <= 0 or acc[3] <= 0) {
                    dp[0] = 0;
                    dp[1] = 0;
                    dp[2] = 0;
                    dp[3] = 0;
                } else {
                    dp[0] = clampByteF(acc[0] / acc[3]);
                    dp[1] = clampByteF(acc[1] / acc[3]);
                    dp[2] = clampByteF(acc[2] / acc[3]);
                    dp[3] = clampByteF(acc[3] / wsum);
                }
            }
        }
        return;
    }
    for (0..nh) |y| {
        var fy = (@as(f64, @floatFromInt(y)) + 0.5) * @as(f64, @floatFromInt(h)) / @as(f64, @floatFromInt(nh)) - 0.5;
        if (fy < 0) fy = 0;
        if (fy > @as(f64, @floatFromInt(h - 1))) fy = @floatFromInt(h - 1);
        const y0: usize = @intFromFloat(@floor(fy));
        const y1: usize = minUsize(y0 + 1, h - 1);
        const ty = fy - @as(f64, @floatFromInt(y0));
        for (0..nw) |x| {
            var fx = (@as(f64, @floatFromInt(x)) + 0.5) * @as(f64, @floatFromInt(w)) / @as(f64, @floatFromInt(nw)) - 0.5;
            if (fx < 0) fx = 0;
            if (fx > @as(f64, @floatFromInt(w - 1))) fx = @floatFromInt(w - 1);
            const x0: usize = @intFromFloat(@floor(fx));
            const x1: usize = minUsize(x0 + 1, w - 1);
            const tx = fx - @as(f64, @floatFromInt(x0));
            const dp = dst + (y * nw + x) * 4;
            const idxs = [4]usize{ (y0 * w + x0) * 4, (y0 * w + x1) * 4, (y1 * w + x0) * 4, (y1 * w + x1) * 4 };
            const weights = [4]f64{ (1 - tx) * (1 - ty), tx * (1 - ty), (1 - tx) * ty, tx * ty };
            var acc: [4]f64 = @splat(0);
            for (0..4) |k| {
                const sp = src + idxs[k];
                const a: f64 = @floatFromInt(sp[3]);
                acc[0] += @as(f64, @floatFromInt(sp[0])) * a * weights[k];
                acc[1] += @as(f64, @floatFromInt(sp[1])) * a * weights[k];
                acc[2] += @as(f64, @floatFromInt(sp[2])) * a * weights[k];
                acc[3] += a * weights[k];
            }
            if (acc[3] <= 0) {
                dp[0] = 0;
                dp[1] = 0;
                dp[2] = 0;
                dp[3] = 0;
            } else {
                dp[0] = clampByteF(acc[0] / acc[3]);
                dp[1] = clampByteF(acc[1] / acc[3]);
                dp[2] = clampByteF(acc[2] / acc[3]);
                dp[3] = clampByteF(acc[3]);
            }
        }
    }
}

export fn if_image_resize(rgba: ?[*]const u8, width: c_int, height: c_int, new_width: c_int, new_height: c_int, mode: c_int, out_rgba: ?**u8) callconv(.c) c_int {
    const src = rgba orelse return ERR_INVALID;
    const od = out_rgba orelse return ERR_INVALID;
    if (width <= 0 or height <= 0 or new_width <= 0 or new_height <= 0) return ERR_INVALID;
    if (!validDims(@intCast(width), @intCast(height))) return ERR_INVALID;
    if (!validDims(@intCast(new_width), @intCast(new_height))) return ERR_INVALID;
    const bytes = @as(usize, @intCast(new_width)) * @as(usize, @intCast(new_height)) * 4;
    const dst = allocBytes(bytes) orelse return ERR_OOM;
    resizeRgba(src, @intCast(width), @intCast(height), @intCast(new_width), @intCast(new_height), mode, dst);
    od.* = @ptrCast(dst);
    return OK;
}

fn paeth(a: i32, b: i32, cc: i32) i32 {
    const p = a + b - cc;
    const pa = absI32(p - a);
    const pb = absI32(p - b);
    const pc = absI32(p - cc);
    if (pa <= pb and pa <= pc) return a;
    if (pb <= pc) return b;
    return cc;
}

const PngInfo = struct {
    w: usize = 0,
    h: usize = 0,
    bit_depth: u8 = 0,
    color_type: u8 = 0,
    interlace: u8 = 0,
    palette: [256][3]u8 = @splat(@splat(0)),
    palette_len: usize = 0,
    trns_alpha: [256]u8 = @splat(255),
    trns_len: usize = 0,
    trns_gray: u16 = 0,
    trns_r: u16 = 0,
    trns_g: u16 = 0,
    trns_b: u16 = 0,
    has_trns: bool = false,
};

fn pngChannels(color_type: u8) usize {
    return switch (color_type) {
        0 => 1,
        2 => 3,
        3 => 1,
        4 => 2,
        6 => 4,
        else => 0,
    };
}
fn pngBitDepthOk(color_type: u8, bd: u8) bool {
    return switch (color_type) {
        0 => bd == 1 or bd == 2 or bd == 4 or bd == 8 or bd == 16,
        2, 4, 6 => bd == 8 or bd == 16,
        3 => bd == 1 or bd == 2 or bd == 4 or bd == 8,
        else => false,
    };
}
fn pngRowBytes(w: usize, channels: usize, bd: u8) usize {
    return (w * channels * bd + 7) / 8;
}

const CompAcc = struct {
    buf: Buf = .{},
    single: ?[*]const u8 = null,
    single_len: usize = 0,
    chunks: usize = 0,
    fn deinit(self: *CompAcc) void {
        self.buf.deinit();
        self.single = null;
        self.single_len = 0;
        self.chunks = 0;
    }
    fn append(self: *CompAcc, data: [*]const u8, n: usize) bool {
        if (self.chunks == 0) {
            self.single = data;
            self.single_len = n;
            self.chunks = 1;
            return true;
        }
        if (self.chunks == 1) {
            if (self.single_len > 0 and !self.buf.append(self.single.?, self.single_len)) return false;
            self.single = null;
            self.single_len = 0;
        }
        self.chunks += 1;
        if (n == 0) return true;
        return self.buf.append(data, n);
    }
    fn ptr(self: *const CompAcc) ?[*]const u8 {
        if (self.chunks > 1) return self.buf.ptr;
        return self.single;
    }
    fn len(self: *const CompAcc) usize {
        if (self.chunks > 1) return self.buf.len;
        return self.single_len;
    }
};
const PngFrameInfo = struct {
    w: usize = 0,
    h: usize = 0,
    x: usize = 0,
    y: usize = 0,
    delay_ms: c_int = 0,
    dispose: u8 = 0,
    blend: u8 = 0,
    comp: CompAcc = .{},
};
fn pngConvertRow(info: *const PngInfo, cur_row: [*]const u8, pw: usize, y: usize, fw: usize, x_start: usize, x_step: usize, pixels: ?[*]u8, sink: ?*RowSink, row_buf: ?[*]u8) c_int {
    const channels = pngChannels(info.color_type);
    for (0..pw) |px| {
        const x = if (info.interlace == 1) x_start + px * x_step else px;
        var samples: [4]u32 = @splat(0);
        for (0..channels) |ch| {
            const bit_pos = (px * channels + ch) * info.bit_depth;
            const byte_pos = bit_pos / 8;
            if (info.bit_depth == 16) {
                samples[ch] = (@as(u32, cur_row[byte_pos]) << 8) | cur_row[byte_pos + 1];
            } else if (info.bit_depth == 8) {
                samples[ch] = cur_row[byte_pos];
            } else {
                const shift: u3 = @intCast(8 - info.bit_depth - (bit_pos % 8));
                const mask: u32 = (@as(u32, 1) << @intCast(info.bit_depth)) - 1;
                samples[ch] = (cur_row[byte_pos] >> shift) & mask;
            }
        }
        const dp = if (sink != null) row_buf.? + x * 4 else pixels.? + (y * fw + x) * 4;
        const max_val: u32 = (@as(u32, 1) << @intCast(info.bit_depth)) - 1;
        switch (info.color_type) {
            0 => {
                const g: u8 = if (info.bit_depth == 16) @intCast(samples[0] >> 8) else if (info.bit_depth == 8) @intCast(samples[0]) else @intCast(samples[0] * 255 / max_val);
                dp[0] = g;
                dp[1] = g;
                dp[2] = g;
                dp[3] = if (info.has_trns and samples[0] == info.trns_gray) 0 else 255;
            },
            2 => {
                if (info.bit_depth == 16) {
                    dp[0] = @intCast(samples[0] >> 8);
                    dp[1] = @intCast(samples[1] >> 8);
                    dp[2] = @intCast(samples[2] >> 8);
                } else {
                    dp[0] = @intCast(samples[0]);
                    dp[1] = @intCast(samples[1]);
                    dp[2] = @intCast(samples[2]);
                }
                dp[3] = if (info.has_trns and samples[0] == info.trns_r and samples[1] == info.trns_g and samples[2] == info.trns_b) 0 else 255;
            },
            3 => {
                const idx: usize = samples[0];
                if (idx >= info.palette_len) {
                    dp[0] = 0;
                    dp[1] = 0;
                    dp[2] = 0;
                    dp[3] = 0;
                } else {
                    dp[0] = info.palette[idx][0];
                    dp[1] = info.palette[idx][1];
                    dp[2] = info.palette[idx][2];
                    dp[3] = if (idx < info.trns_len) info.trns_alpha[idx] else 255;
                }
            },
            4 => {
                if (info.bit_depth == 16) {
                    dp[0] = @intCast(samples[0] >> 8);
                    dp[1] = dp[0];
                    dp[2] = dp[0];
                    dp[3] = @intCast(samples[1] >> 8);
                } else {
                    dp[0] = @intCast(samples[0]);
                    dp[1] = dp[0];
                    dp[2] = dp[0];
                    dp[3] = @intCast(samples[1]);
                }
            },
            6 => {
                if (info.bit_depth == 16) {
                    dp[0] = @intCast(samples[0] >> 8);
                    dp[1] = @intCast(samples[1] >> 8);
                    dp[2] = @intCast(samples[2] >> 8);
                    dp[3] = @intCast(samples[3] >> 8);
                } else {
                    dp[0] = @intCast(samples[0]);
                    dp[1] = @intCast(samples[1]);
                    dp[2] = @intCast(samples[2]);
                    dp[3] = @intCast(samples[3]);
                }
            },
            else => return ERR_PARSE,
        }
    }
    if (sink) |sk| {
        if (sk.isSparse()) {
            for (0..pw) |px| {
                const x = if (info.interlace == 1) x_start + px * x_step else px;
                sk.feedPixel(x, y, row_buf.? + x * 4);
            }
        }
    }
    return OK;
}

const PngRowAsm = struct {
    info: *const PngInfo,
    fw: usize,
    fh: usize,
    pixels: ?[*]u8,
    sink: ?*RowSink,
    row_buf: ?[*]u8,
    max_row: usize,
    bpp: usize,
    pass: usize = 0,
    py: usize = 0,
    pw: usize = 0,
    ph: usize = 0,
    rb: usize = 0,
    fill: usize = 0,
    raw_row: [*]u8,
    prev: [*]u8,
    cur: [*]u8,
    rows_done: usize = 0,
    failed: bool = false,
    fn passDims(self: *PngRowAsm) void {
        const x_start = [7]usize{ 0, 4, 0, 2, 0, 1, 0 };
        const y_start = [7]usize{ 0, 0, 4, 0, 2, 0, 1 };
        const x_step = [7]usize{ 8, 8, 4, 4, 2, 2, 1 };
        const y_step = [7]usize{ 8, 8, 8, 4, 4, 2, 2 };
        const passes: usize = if (self.info.interlace == 1) 7 else 1;
        while (self.pass < passes) {
            const pp = self.pass;
            self.pw = if (self.info.interlace == 1) (if (self.fw > x_start[pp]) (self.fw - x_start[pp] + x_step[pp] - 1) / x_step[pp] else 0) else self.fw;
            self.ph = if (self.info.interlace == 1) (if (self.fh > y_start[pp]) (self.fh - y_start[pp] + y_step[pp] - 1) / y_step[pp] else 0) else self.fh;
            if (self.pw > 0 and self.ph > 0) break;
            self.pass += 1;
        }
        if (self.pass >= passes) {
            self.pw = 0;
            self.ph = 0;
            self.rb = 0;
            return;
        }
        self.rb = pngRowBytes(self.pw, pngChannels(self.info.color_type), self.info.bit_depth);
    }
    fn processRow(self: *PngRowAsm) bool {
        const x_start = [7]usize{ 0, 4, 0, 2, 0, 1, 0 };
        const y_start = [7]usize{ 0, 0, 4, 0, 2, 0, 1 };
        const x_step = [7]usize{ 8, 8, 4, 4, 2, 2, 1 };
        const y_step = [7]usize{ 8, 8, 8, 4, 4, 2, 2 };
        const filter = self.raw_row[0];
        const src_row = self.raw_row + 1;
        const filter_ok = if (filter > 4) 0 else filter;
        for (0..self.rb) |i| {
            const left: i32 = if (i >= self.bpp) self.cur[i - self.bpp] else 0;
            const up: i32 = self.prev[i];
            const up_left: i32 = if (i >= self.bpp) self.prev[i - self.bpp] else 0;
            var pred: i32 = 0;
            switch (filter_ok) {
                1 => pred = left,
                2 => pred = up,
                3 => pred = @divFloor(left + up, 2),
                4 => pred = paeth(left, up, up_left),
                else => pred = 0,
            }
            self.cur[i] = @intCast((@as(i32, src_row[i]) + pred) & 0xff);
        }
        const pp = self.pass;
        const y = if (self.info.interlace == 1) y_start[pp] + self.py * y_step[pp] else self.py;
        const rc = pngConvertRow(self.info, self.cur, self.pw, y, self.fw, x_start[pp], x_step[pp], self.pixels, self.sink, self.row_buf);
        if (rc != OK) return false;
        if (self.sink) |sk| {
            if (self.info.interlace == 0 and !sk.isSparse()) {
                if (sk.xf) |xf| applyColorXformRow(self.row_buf.?, self.fw, xf);
                sk.feed(self.py, self.row_buf.?);
            }
        }
        const tmp = self.prev;
        self.prev = self.cur;
        self.cur = tmp;
        self.rows_done += 1;
        self.py += 1;
        if (self.py >= self.ph) {
            self.pass += 1;
            self.py = 0;
            self.passDims();
            _ = c.memset(self.prev, 0, self.max_row);
        }
        return true;
    }
    fn emit(ctx: *anyopaque, data: [*]const u8, n: usize) bool {
        const self: *PngRowAsm = @ptrCast(@alignCast(ctx));
        var off: usize = 0;
        while (off < n) {
            if (self.rb == 0) return true;
            const want = 1 + self.rb;
            const take = minUsize(n - off, want - self.fill);
            _ = c.memcpy(self.raw_row + self.fill, data + off, take);
            self.fill += take;
            off += take;
            if (self.fill == want) {
                self.fill = 0;
                if (!self.processRow()) {
                    self.failed = true;
                    return false;
                }
            }
        }
        return true;
    }
};
fn pngDecodeRect(info: *const PngInfo, comp_ptr: ?[*]const u8, comp_len: usize, fw: usize, fh: usize, pixels: ?[*]u8, sink: ?*RowSink) c_int {
    const channels = pngChannels(info.color_type);
    if (channels == 0 or fw == 0 or fh == 0) return ERR_PARSE;
    const passes: usize = if (info.interlace == 1) 7 else 1;
    const x_start = [7]usize{ 0, 4, 0, 2, 0, 1, 0 };
    const y_start = [7]usize{ 0, 0, 4, 0, 2, 0, 1 };
    const x_step = [7]usize{ 8, 8, 4, 4, 2, 2, 1 };
    const y_step = [7]usize{ 8, 8, 8, 4, 4, 2, 2 };
    var raw_expected: usize = 0;
    for (0..passes) |pp| {
        const pw = if (info.interlace == 1) (if (fw > x_start[pp]) (fw - x_start[pp] + x_step[pp] - 1) / x_step[pp] else 0) else fw;
        const ph = if (info.interlace == 1) (if (fh > y_start[pp]) (fh - y_start[pp] + y_step[pp] - 1) / y_step[pp] else 0) else fh;
        if (pw == 0 or ph == 0) continue;
        raw_expected += ph * (1 + pngRowBytes(pw, channels, info.bit_depth));
    }
    if (raw_expected > MAX_INFLATE) return ERR_INVALID;
    const comp_src = comp_ptr orelse return ERR_PARSE;
    if (comp_len == 0) return ERR_PARSE;
    var row_buf: ?[*]u8 = null;
    defer freePtr(row_buf);
    if (sink != null) {
        row_buf = allocBytes(fw * 4) orelse return ERR_OOM;
    }
    const max_row = pngRowBytes(fw, channels, info.bit_depth);
    const raw_row = allocBytes(1 + max_row) orelse return ERR_OOM;
    defer freePtr(raw_row);
    const row_a = allocZero(max_row) orelse return ERR_OOM;
    defer freePtr(row_a);
    const row_b = allocBytes(max_row) orelse return ERR_OOM;
    defer freePtr(row_b);
    var asm_state = PngRowAsm{
        .info = info,
        .fw = fw,
        .fh = fh,
        .pixels = pixels,
        .sink = sink,
        .row_buf = row_buf,
        .max_row = max_row,
        .bpp = maxUsize(1, (channels * info.bit_depth + 7) / 8),
        .raw_row = raw_row,
        .prev = row_a,
        .cur = row_b,
    };
    asm_state.passDims();
    const rc = zlibStreamInto(comp_src, comp_len, raw_expected, .{ .ctx = &asm_state, .emit = PngRowAsm.emit });
    if (rc != OK and asm_state.rows_done == 0) return rc;
    return OK;
}

fn pngColorXform(gamma: f64, chrm: ?[8]f64, srgb: bool, cicp: ?[4]u8, icc: *const Buf, peak_nits: f64) ColorXform {
    var xf = ColorXform{};
    if (cicp) |cp| {
        if (colorFromCicp(&xf, cp[0], cp[1], cp[2])) {
            colorApplyHdrPeak(&xf, peak_nits);
            return xf;
        }
        xf = ColorXform{};
    }
    if (icc.len > 0 and icc.ptr != null) {
        if (colorFromIcc(&xf, icc.ptr.?, icc.len)) return xf;
        xf = ColorXform{};
    }
    if (srgb) return xf;
    if (chrm) |vals| {
        if (colorFromPrimaries(&xf, .{ vals[0], vals[1] }, .{ vals[2], vals[3] }, .{ vals[4], vals[5] }, .{ vals[6], vals[7] })) {
            if (gamma > 0.01 and gamma < 10) {
                colorSetTrc(&xf, .gamma, 1.0 / gamma);
            } else {
                colorSetTrc(&xf, .srgb, 0);
            }
            colorFinalize(&xf);
            return xf;
        }
        xf = ColorXform{};
    }
    if (gamma > 0.01 and gamma < 10 and @abs(gamma - 0.45455) > 0.02) {
        colorSetTrc(&xf, .gamma, 1.0 / gamma);
        colorFinalize(&xf);
    }
    return xf;
}
fn decodePng(data: [*]const u8, len: usize, out: *Image, opts: DecodeOpts) c_int {
    const sig = [8]u8{ 137, 80, 78, 71, 13, 10, 26, 10 };
    if (len < 8 or !memEq(data, &sig)) return ERR_PARSE;
    var info = PngInfo{};
    var idat = CompAcc{};
    defer idat.deinit();
    var frames_buf: ?[*]PngFrameInfo = null;
    var nframes: usize = 0;
    var frames_cap: usize = 0;
    defer {
        if (frames_buf) |fb| {
            for (0..nframes) |i| fb[i].comp.deinit();
            freePtr(fb);
        }
    }
    var is_apng = false;
    var orientation: usize = 1;
    var png_gamma: f64 = 0;
    var png_chrm: ?[8]f64 = null;
    var png_srgb = false;
    var png_cicp: ?[4]u8 = null;
    var png_icc = Buf{};
    defer png_icc.deinit();
    var png_peak_nits: f64 = 0;
    var num_plays: usize = 0;
    var pos: usize = 8;
    var seen_ihdr = false;
    var seen_iend = false;
    var seen_idat = false;
    var idat_is_frame = false;
    while (pos + 12 <= len) {
        const clen: usize = rd32be(data + pos);
        if (clen > len or pos + 12 + clen > len) {
            if (!seen_ihdr) return ERR_PARSE;
            if ((memEq(data + pos + 4, "IDAT") or memEq(data + pos + 4, "fdAT")) and pos + 8 < len) {
                const avail = len - (pos + 8);
                if (memEq(data + pos + 4, "IDAT")) {
                    seen_idat = true;
                    if (idat_is_frame and nframes > 0) {
                        if (!frames_buf.?[0].comp.append(data + pos + 8, avail)) return ERR_OOM;
                    } else {
                        if (!idat.append(data + pos + 8, avail)) return ERR_OOM;
                    }
                } else if (nframes > 0 and avail > 4) {
                    if (!frames_buf.?[nframes - 1].comp.append(data + pos + 12, avail - 4)) return ERR_OOM;
                }
            }
            break;
        }
        const ctype = data + pos + 4;
        const cdata = data + pos + 8;
        const crc_want = rd32be(data + pos + 8 + clen);
        var crc = crc32Update(0, ctype, 4);
        crc = crc32Update(crc, cdata, clen);
        if (crc != crc_want and !memEq(ctype, "IDAT") and !memEq(ctype, "fdAT")) {
            const structural = memEq(ctype, "tRNS") or memEq(ctype, "acTL") or memEq(ctype, "fcTL");
            if ((ctype[0] & 0x20) == 0 or structural) return ERR_PARSE;
            pos += 12 + clen;
            continue;
        }
        if (memEq(ctype, "IHDR")) {
            if (seen_ihdr or clen != 13) return ERR_PARSE;
            seen_ihdr = true;
            info.w = rd32be(cdata);
            info.h = rd32be(cdata + 4);
            info.bit_depth = cdata[8];
            info.color_type = cdata[9];
            if (cdata[10] != 0 or cdata[11] != 0) return ERR_UNSUPPORTED;
            info.interlace = cdata[12];
            if (info.interlace > 1) return ERR_PARSE;
            if (!validDims(info.w, info.h)) return ERR_INVALID;
            if (!pngBitDepthOk(info.color_type, info.bit_depth)) return ERR_PARSE;
        } else if (memEq(ctype, "PLTE")) {
            if (clen % 3 != 0 or clen / 3 > 256) return ERR_PARSE;
            info.palette_len = clen / 3;
            for (0..info.palette_len) |i| {
                info.palette[i] = .{ cdata[i * 3], cdata[i * 3 + 1], cdata[i * 3 + 2] };
            }
        } else if (memEq(ctype, "tRNS")) {
            info.has_trns = true;
            if (info.color_type == 3) {
                if (clen > 256) return ERR_PARSE;
                info.trns_len = clen;
                for (0..clen) |i| info.trns_alpha[i] = cdata[i];
            } else if (info.color_type == 0) {
                if (clen != 2) return ERR_PARSE;
                info.trns_gray = rd16be(cdata);
            } else if (info.color_type == 2) {
                if (clen != 6) return ERR_PARSE;
                info.trns_r = rd16be(cdata);
                info.trns_g = rd16be(cdata + 2);
                info.trns_b = rd16be(cdata + 4);
            }
        } else if (memEq(ctype, "gAMA")) {
            if (clen == 4) png_gamma = @as(f64, @floatFromInt(rd32be(cdata))) / 100000.0;
        } else if (memEq(ctype, "cHRM")) {
            if (clen == 32) {
                var vals: [8]f64 = undefined;
                for (0..8) |i| vals[i] = @as(f64, @floatFromInt(rd32be(cdata + i * 4))) / 100000.0;
                png_chrm = vals;
            }
        } else if (memEq(ctype, "sRGB")) {
            if (clen >= 1) png_srgb = true;
        } else if (memEq(ctype, "cICP")) {
            if (clen == 4) png_cicp = .{ cdata[0], cdata[1], cdata[2], cdata[3] };
        } else if (memEq(ctype, "iCCP")) {
            var nul: usize = 0;
            while (nul < clen and cdata[nul] != 0) nul += 1;
            if (nul + 1 < clen and cdata[nul + 1] == 0 and png_icc.len == 0) {
                var raw = Buf{};
                defer raw.deinit();
                if (zlibDecompressInto(cdata + nul + 2, clen - nul - 2, 0, &raw) == OK and raw.len <= 16777216) {
                    if (!png_icc.append(raw.ptr.?, raw.len)) return ERR_OOM;
                }
            }
        } else if (memEq(ctype, "cLLi")) {
            if (clen == 8) {
                const max_cll: f64 = @as(f64, @floatFromInt(rd32be(cdata))) / 10000.0;
                if (max_cll > png_peak_nits) png_peak_nits = max_cll;
            }
        } else if (memEq(ctype, "mDCv")) {
            if (clen == 24) {
                const max_lum: f64 = @as(f64, @floatFromInt(rd32be(cdata + 16))) / 10000.0;
                if (png_peak_nits == 0 and max_lum > 0) png_peak_nits = max_lum;
            }
        } else if (memEq(ctype, "eXIf")) {
            orientation = exifOrientation(cdata, clen);
        } else if (memEq(ctype, "acTL")) {
            if (clen != 8 or seen_idat) return ERR_PARSE;
            is_apng = true;
            num_plays = rd32be(cdata + 4);
        } else if (memEq(ctype, "fcTL")) {
            if (clen != 26 or !is_apng) return ERR_PARSE;
            if (nframes >= MAX_FRAMES) return ERR_INVALID;
            if (nframes == frames_cap) {
                const ncap = if (frames_cap == 0) 8 else frames_cap * 2;
                const raw = allocZero(ncap * @sizeOf(PngFrameInfo)) orelse return ERR_OOM;
                const nfb: [*]PngFrameInfo = @ptrCast(@alignCast(raw));
                for (0..ncap) |i| nfb[i] = .{};
                if (frames_buf) |fb| {
                    for (0..nframes) |i| nfb[i] = fb[i];
                    freePtr(fb);
                }
                frames_buf = nfb;
                frames_cap = ncap;
            }
            const fr = &frames_buf.?[nframes];
            fr.w = rd32be(cdata + 4);
            fr.h = rd32be(cdata + 8);
            fr.x = rd32be(cdata + 12);
            fr.y = rd32be(cdata + 16);
            const delay_num: usize = rd16be(cdata + 20);
            var delay_den: usize = rd16be(cdata + 22);
            if (delay_den == 0) delay_den = 100;
            fr.delay_ms = @intCast(delay_num * 1000 / delay_den);
            fr.dispose = cdata[24];
            fr.blend = cdata[25];
            if (fr.w == 0 or fr.h == 0 or fr.x + fr.w > info.w or fr.y + fr.h > info.h) return ERR_PARSE;
            if (fr.dispose > 2 or fr.blend > 1) return ERR_PARSE;
            if (nframes == 0 and !seen_idat) idat_is_frame = true;
            nframes += 1;
        } else if (memEq(ctype, "IDAT")) {
            seen_idat = true;
            if (idat_is_frame and nframes > 0) {
                if (!frames_buf.?[0].comp.append(cdata, clen)) return ERR_OOM;
            } else {
                if (!idat.append(cdata, clen)) return ERR_OOM;
            }
        } else if (memEq(ctype, "fdAT")) {
            if (clen < 4 or nframes == 0) return ERR_PARSE;
            if (!frames_buf.?[nframes - 1].comp.append(cdata + 4, clen - 4)) return ERR_OOM;
        } else if (memEq(ctype, "IEND")) {
            seen_iend = true;
            break;
        }
        pos += 12 + clen;
    }
    if (!seen_ihdr or !seen_iend) return ERR_PARSE;
    if (info.color_type == 3 and info.palette_len == 0) return ERR_PARSE;
    if (!is_apng or nframes == 0) {
        if (!seen_idat) return ERR_PARSE;
        const dims = scaledDims(info.w, info.h, opts);
        const dw = dims[0];
        const dh = dims[1];
        if (dw < info.w or dh < info.h) {
            const xf = pngColorXform(png_gamma, png_chrm, png_srgb, png_cicp, &png_icc, png_peak_nits);
            const pixels = singleFrameImage(out, 1, dw, dh) orelse return ERR_OOM;
            if (info.interlace == 0) {
                var box = BoxDown.init(info.w, info.h, dw, dh, pixels) orelse {
                    imageFreeRaw(out);
                    return ERR_OOM;
                };
                defer box.deinit();
                var sink = RowSink{ .box = &box, .xf = &xf };
                const rc = pngDecodeRect(&info, idat.ptr(), idat.len(), info.w, info.h, null, &sink);
                box.finish();
                if (rc != OK) {
                    imageFreeRaw(out);
                    return rc;
                }
            } else if (SparseBox.init(info.w, info.h, dw, dh, pixels)) |sparse_val| {
                var sparse = sparse_val;
                defer sparse.deinit();
                var sink = RowSink{ .sparse_box = &sparse, .xf = &xf };
                const rc = pngDecodeRect(&info, idat.ptr(), idat.len(), info.w, info.h, null, &sink);
                sparse.finish();
                if (rc != OK) {
                    imageFreeRaw(out);
                    return rc;
                }
            } else if (dw * 4 * @sizeOf(f64) <= 32 * 1024 * 1024) {
                const band_h = sparseBandHeight(dw, dh, 4 * @sizeOf(f64));
                var band_y0: usize = 0;
                while (band_y0 < dh) : (band_y0 += band_h) {
                    var sparse = SparseBox.initBand(info.w, info.h, dw, dh, pixels, band_y0, band_h) orelse {
                        imageFreeRaw(out);
                        return ERR_OOM;
                    };
                    var sink = RowSink{ .sparse_box = &sparse, .xf = &xf };
                    const rc = pngDecodeRect(&info, idat.ptr(), idat.len(), info.w, info.h, null, &sink);
                    sparse.finish();
                    sparse.deinit();
                    if (rc != OK) {
                        imageFreeRaw(out);
                        return rc;
                    }
                }
            } else {
                imageFreeRaw(out);
                const full = singleFrameImage(out, 1, info.w, info.h) orelse return ERR_OOM;
                const rc = pngDecodeRect(&info, idat.ptr(), idat.len(), info.w, info.h, full, null);
                if (rc != OK) {
                    imageFreeRaw(out);
                    return rc;
                }
                applyColorXform(out, &xf);
                if (!downscaleFrameInPlace(&out.frames.?[0], opts)) {
                    imageFreeRaw(out);
                    return ERR_OOM;
                }
                out.width = out.frames.?[0].width;
                out.height = out.frames.?[0].height;
                const orc2 = applyOrientation(out, orientation);
                if (orc2 != OK) {
                    imageFreeRaw(out);
                    return orc2;
                }
                return OK;
            }
            const orc = applyOrientation(out, orientation);
            if (orc != OK) {
                imageFreeRaw(out);
                return orc;
            }
            return OK;
        }
        const pixels = singleFrameImage(out, 1, info.w, info.h) orelse return ERR_OOM;
        const rc = pngDecodeRect(&info, idat.ptr(), idat.len(), info.w, info.h, pixels, null);
        if (rc != OK) {
            imageFreeRaw(out);
            return rc;
        }
        const orc = applyOrientation(out, orientation);
        if (orc != OK) {
            imageFreeRaw(out);
            return orc;
        }
        const xf = pngColorXform(png_gamma, png_chrm, png_srgb, png_cicp, &png_icc, png_peak_nits);
        applyColorXform(out, &xf);
        return OK;
    }
    const dims = scaledDims(info.w, info.h, opts);
    const dw = dims[0];
    const dh = dims[1];
    const scaled = dw < info.w or dh < info.h;
    const decode_count = if (opts.frame_limit > 0) minUsize(nframes, opts.frame_limit) else nframes;
    const stored_count = if (opts.keep_last) @as(usize, 1) else decode_count;
    if (dw * dh > MAX_INFLATE / 4 or stored_count > MAX_INFLATE / (dw * dh)) return ERR_INVALID;
    if (imageInit(out, 1, dw, dh, stored_count) != OK) return ERR_OOM;
    out.loop_count = @intCast(num_plays);
    const canvas = allocZero(dw * dh * 4) orelse {
        imageFreeRaw(out);
        return ERR_OOM;
    };
    defer freePtr(canvas);
    const apng_xf = pngColorXform(png_gamma, png_chrm, png_srgb, png_cicp, &png_icc, png_peak_nits);
    const resume_from: usize = if (resumeCanvasInit(opts, canvas, dw * dh * 4)) opts.resume_frame else 0;
    var prev_canvas: ?[*]u8 = null;
    defer freePtr(prev_canvas);
    var blend_opt: ?CanvasBlend = null;
    defer if (blend_opt) |*b| b.deinit();
    if (scaled) {
        blend_opt = CanvasBlend.init(info.w, info.h, dw, dh, canvas) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
    }
    for (0..decode_count) |fi| {
        if (fi < resume_from) continue;
        const fr = &frames_buf.?[fi];
        if (fr.dispose == 2) {
            if (prev_canvas == null) {
                prev_canvas = allocBytes(dw * dh * 4) orelse {
                    imageFreeRaw(out);
                    return ERR_OOM;
                };
            }
            _ = c.memcpy(prev_canvas.?, canvas, dw * dh * 4);
        }
        if (scaled) {
            const blend = &blend_opt.?;
            if (!blend.beginFrame(fr.x, fr.y, fr.w, fr.h, fr.blend)) {
                imageFreeRaw(out);
                return ERR_OOM;
            }
            if (info.interlace == 0) {
                var sink = RowSink{ .blend = blend, .xf = &apng_xf };
                const rc = pngDecodeRect(&info, fr.comp.ptr(), fr.comp.len(), fr.w, fr.h, null, &sink);
                blend.finishFrame();
                if (rc != OK) {
                    imageFreeRaw(out);
                    return rc;
                }
            } else if (blend.allocSparseAcc()) |acc| {
                var sink = RowSink{ .blend = blend, .blend_sparse_acc = acc, .origin_x = fr.x, .origin_y = fr.y, .xf = &apng_xf };
                const rc = pngDecodeRect(&info, fr.comp.ptr(), fr.comp.len(), fr.w, fr.h, null, &sink);
                blend.flushSparseAcc(acc);
                freePtr(acc);
                if (rc != OK) {
                    imageFreeRaw(out);
                    return rc;
                }
            } else if (dw * 5 * @sizeOf(f64) <= 32 * 1024 * 1024) {
                const band_h = sparseBandHeight(dw, dh, 5 * @sizeOf(f64));
                var band_y0: usize = 0;
                while (band_y0 < dh) : (band_y0 += band_h) {
                    const acc = blend.allocSparseAccBand(band_y0, band_h) orelse {
                        imageFreeRaw(out);
                        return ERR_OOM;
                    };
                    var sink = RowSink{ .blend = blend, .blend_sparse_acc = acc, .origin_x = fr.x, .origin_y = fr.y, .xf = &apng_xf };
                    const rc = pngDecodeRect(&info, fr.comp.ptr(), fr.comp.len(), fr.w, fr.h, null, &sink);
                    blend.flushSparseAcc(acc);
                    freePtr(acc);
                    if (rc != OK) {
                        imageFreeRaw(out);
                        return rc;
                    }
                }
            } else {
                const rect = allocBytes(fr.w * fr.h * 4) orelse {
                    imageFreeRaw(out);
                    return ERR_OOM;
                };
                const rc = pngDecodeRect(&info, fr.comp.ptr(), fr.comp.len(), fr.w, fr.h, rect, null);
                if (rc != OK) {
                    freePtr(rect);
                    imageFreeRaw(out);
                    return rc;
                }
                applyColorXformRow(rect, fr.w * fr.h, &apng_xf);
                for (0..fr.h) |yy| blend.feedRectRow(yy, rect + yy * fr.w * 4);
                blend.finishFrame();
                freePtr(rect);
            }
        } else {
            const rect = allocBytes(fr.w * fr.h * 4) orelse {
                imageFreeRaw(out);
                return ERR_OOM;
            };
            const rc = pngDecodeRect(&info, fr.comp.ptr(), fr.comp.len(), fr.w, fr.h, rect, null);
            if (rc != OK) {
                freePtr(rect);
                imageFreeRaw(out);
                return rc;
            }
            applyColorXformRow(rect, fr.w * fr.h, &apng_xf);
            for (0..fr.h) |yy| {
                for (0..fr.w) |xx| {
                    const sp = rect + (yy * fr.w + xx) * 4;
                    const dp = canvas + ((fr.y + yy) * info.w + fr.x + xx) * 4;
                    if (fr.blend == 0) {
                        dp[0] = sp[0];
                        dp[1] = sp[1];
                        dp[2] = sp[2];
                        dp[3] = sp[3];
                    } else {
                        const sa: usize = sp[3];
                        const da: usize = dp[3];
                        const out_a = sa + da * (255 - sa) / 255;
                        if (out_a == 0) {
                            dp[0] = 0;
                            dp[1] = 0;
                            dp[2] = 0;
                            dp[3] = 0;
                        } else {
                            for (0..3) |ch| {
                                dp[ch] = @intCast((@as(usize, sp[ch]) * sa + @as(usize, dp[ch]) * da * (255 - sa) / 255) / out_a);
                            }
                            dp[3] = @intCast(out_a);
                        }
                    }
                }
            }
            freePtr(rect);
        }
        const store_idx = if (opts.keep_last) @as(usize, 0) else fi;
        if (!imageStoreCanvas(out, store_idx, dw, dh, canvas)) {
            imageFreeRaw(out);
            return ERR_OOM;
        }
        out.frames.?[store_idx].rect_x = scaledRectField(fr.x, info.w, dw);
        out.frames.?[store_idx].rect_y = scaledRectField(fr.y, info.h, dh);
        out.frames.?[store_idx].rect_width = scaledRectSpan(fr.x, fr.w, info.w, dw);
        out.frames.?[store_idx].rect_height = scaledRectSpan(fr.y, fr.h, info.h, dh);
        out.frames.?[store_idx].delay_ms = fr.delay_ms;
        out.frames.?[store_idx].disposal = fr.dispose;
        if (fr.dispose == 1) {
            if (scaled) {
                blend_opt.?.clearRect(fr.x, fr.y, fr.w, fr.h);
            } else {
                for (0..fr.h) |yy| {
                    _ = c.memset(canvas + ((fr.y + yy) * info.w + fr.x) * 4, 0, fr.w * 4);
                }
            }
        } else if (fr.dispose == 2) {
            if (prev_canvas) |pc| _ = c.memcpy(canvas, pc, dw * dh * 4);
        }
        captureSnapshot(opts, fi, canvas, dw * dh * 4);
    }
    const orc = applyOrientation(out, orientation);
    if (orc != OK) {
        imageFreeRaw(out);
        return orc;
    }
    return OK;
}

fn pngWriteChunk(out: *Buf, ctype: []const u8, data: [*]const u8, n: usize) bool {
    var hdr: [4]u8 = undefined;
    wr32be(&hdr, @intCast(n));
    if (!out.append(&hdr, 4)) return false;
    if (!out.append(ctype.ptr, 4)) return false;
    if (n > 0 and !out.append(data, n)) return false;
    var crc = crc32Update(0, ctype.ptr, 4);
    if (n > 0) crc = crc32Update(crc, data, n);
    wr32be(&hdr, crc);
    return out.append(&hdr, 4);
}

export fn if_png_encode(rgba: ?[*]const u8, width: c_int, height: c_int, out_data: ?**u8, out_len: ?*usize) callconv(.c) c_int {
    const src = rgba orelse return ERR_INVALID;
    if (width <= 0 or height <= 0) return ERR_INVALID;
    const w: usize = @intCast(width);
    const h: usize = @intCast(height);
    if (!validDims(w, h)) return ERR_INVALID;
    var raw = Buf{};
    defer raw.deinit();
    if (!raw.reserve(h * (1 + w * 4))) return ERR_OOM;
    const row_bytes = w * 4;
    const filt = allocBytes(row_bytes) orelse return ERR_OOM;
    defer freePtr(filt);
    for (0..h) |y| {
        const row = src + y * row_bytes;
        const prev: ?[*]const u8 = if (y == 0) null else src + (y - 1) * row_bytes;
        var best_filter: u8 = 0;
        var best_score: u64 = ~@as(u64, 0);
        const best = allocBytes(row_bytes) orelse return ERR_OOM;
        for (0..5) |f| {
            var score: u64 = 0;
            for (0..row_bytes) |i| {
                const left: i32 = if (i >= 4) row[i - 4] else 0;
                const up: i32 = if (prev) |pr| pr[i] else 0;
                const up_left: i32 = if (prev != null and i >= 4) prev.?[i - 4] else 0;
                var pred: i32 = 0;
                switch (f) {
                    0 => pred = 0,
                    1 => pred = left,
                    2 => pred = up,
                    3 => pred = @divFloor(left + up, 2),
                    4 => pred = paeth(left, up, up_left),
                    else => pred = 0,
                }
                const v: u8 = @intCast((@as(i32, row[i]) - pred) & 0xff);
                filt[i] = v;
                const sv: i32 = if (v < 128) v else @as(i32, v) - 256;
                score += @intCast(absI32(sv));
            }
            if (score < best_score) {
                best_score = score;
                best_filter = @intCast(f);
                _ = c.memcpy(best, filt, row_bytes);
            }
        }
        if (!raw.appendByte(best_filter)) return ERR_OOM;
        if (!raw.append(best, row_bytes)) return ERR_OOM;
        freePtr(best);
    }
    var comp = Buf{};
    defer comp.deinit();
    if (!comp.appendByte(0x78) or !comp.appendByte(0x9c)) return ERR_OOM;
    const rc = deflateInto(raw.ptr.?, raw.len, &comp);
    if (rc != OK) return rc;
    var tail: [4]u8 = undefined;
    wr32be(&tail, adler32Calc(raw.ptr.?, raw.len));
    if (!comp.append(&tail, 4)) return ERR_OOM;
    var out = Buf{};
    defer out.deinit();
    const sig = [8]u8{ 137, 80, 78, 71, 13, 10, 26, 10 };
    if (!out.append(&sig, 8)) return ERR_OOM;
    var ihdr: [13]u8 = @splat(0);
    wr32be(&ihdr, @intCast(w));
    wr32be(ihdr[4..].ptr, @intCast(h));
    ihdr[8] = 8;
    ihdr[9] = 6;
    if (!pngWriteChunk(&out, "IHDR", &ihdr, 13)) return ERR_OOM;
    if (!pngWriteChunk(&out, "IDAT", comp.ptr.?, comp.len)) return ERR_OOM;
    if (!pngWriteChunk(&out, "IEND", &ihdr, 0)) return ERR_OOM;
    const rc2 = bufToOut(&out, out_data, out_len);
    return rc2;
}

fn gifSkipSubBlocks(data: [*]const u8, len: usize, pos: *usize) bool {
    while (true) {
        if (pos.* >= len) return false;
        const n = data[pos.*];
        pos.* += 1;
        if (n == 0) return true;
        if (pos.* + n > len) return false;
        pos.* += n;
    }
}

fn gifLzwDecode(data: [*]const u8, len: usize, pos: *usize, min_code: u8, out_idx: [*]u8, expected: usize) bool {
    if (min_code < 2 or min_code > 8) return false;
    const clear_code: u32 = @as(u32, 1) << @intCast(min_code);
    const eoi_code: u32 = clear_code + 1;
    var prefix: [4096]i32 = undefined;
    var suffix: [4096]u8 = undefined;
    var stack: [4096]u8 = undefined;
    var next_code: u32 = eoi_code + 1;
    var code_size: u32 = @as(u32, min_code) + 1;
    var prev_code: i32 = -1;
    var prev_first: u8 = 0;
    var out_len: usize = 0;
    var bitbuf: u32 = 0;
    var bitcnt: u32 = 0;
    var block_left: usize = 0;
    var done = false;
    while (!done) {
        while (bitcnt < code_size) {
            if (block_left == 0) {
                if (pos.* >= len) return false;
                block_left = data[pos.*];
                pos.* += 1;
                if (block_left == 0) {
                    done = true;
                    break;
                }
                if (pos.* + block_left > len) return false;
            }
            bitbuf |= @as(u32, data[pos.*]) << @intCast(bitcnt);
            pos.* += 1;
            block_left -= 1;
            bitcnt += 8;
        }
        if (done) break;
        if (bitcnt < code_size) return false;
        const mask: u32 = (@as(u32, 1) << @intCast(code_size)) - 1;
        const code = bitbuf & mask;
        bitbuf >>= @intCast(code_size);
        bitcnt -= code_size;
        if (code == clear_code) {
            next_code = eoi_code + 1;
            code_size = @as(u32, min_code) + 1;
            prev_code = -1;
            continue;
        }
        if (code == eoi_code) break;
        var stack_len: usize = 0;
        var cur_first: u8 = 0;
        if (code < next_code) {
            var cur: i32 = @intCast(code);
            while (cur >= 0) {
                if (stack_len >= 4096) return false;
                if (cur < @as(i32, @intCast(clear_code))) {
                    stack[stack_len] = @intCast(cur);
                    stack_len += 1;
                    cur_first = @intCast(cur);
                    break;
                }
                stack[stack_len] = suffix[@intCast(cur)];
                stack_len += 1;
                cur = prefix[@intCast(cur)];
            }
        } else if (code == next_code and prev_code >= 0) {
            stack[stack_len] = prev_first;
            stack_len += 1;
            var cur: i32 = prev_code;
            while (cur >= 0) {
                if (stack_len >= 4096) return false;
                if (cur < @as(i32, @intCast(clear_code))) {
                    stack[stack_len] = @intCast(cur);
                    stack_len += 1;
                    cur_first = @intCast(cur);
                    break;
                }
                stack[stack_len] = suffix[@intCast(cur)];
                stack_len += 1;
                cur = prefix[@intCast(cur)];
            }
        } else {
            return false;
        }
        if (out_len + stack_len > expected) return false;
        var si = stack_len;
        while (si > 0) {
            si -= 1;
            out_idx[out_len] = stack[si];
            out_len += 1;
        }
        if (prev_code >= 0 and next_code < 4096) {
            prefix[next_code] = prev_code;
            suffix[next_code] = cur_first;
            next_code += 1;
            if (next_code >= (@as(u32, 1) << @intCast(code_size)) and code_size < 12) {
                code_size += 1;
            }
        }
        prev_code = @intCast(code);
        prev_first = cur_first;
    }
    if (block_left > 0) {
        pos.* += block_left;
        block_left = 0;
    }
    if (!done) {
        if (!gifSkipSubBlocks(data, len, pos)) return false;
    }
    return out_len == expected;
}

fn decodeGif(data: [*]const u8, len: usize, out: *Image, opts: DecodeOpts) c_int {
    if (len < 13) return ERR_PARSE;
    if (!memEq(data, "GIF87a") and !memEq(data, "GIF89a")) return ERR_PARSE;
    const w: usize = rd16le(data + 6);
    const h: usize = rd16le(data + 8);
    if (!validDims(w, h)) return ERR_INVALID;
    const dims = scaledDims(w, h, opts);
    const dw = dims[0];
    const dh = dims[1];
    const scaled = dw < w or dh < h;
    const packed_flags = data[10];
    var pos: usize = 13;
    var gct: [256][3]u8 = @splat(@splat(0));
    var gct_len: usize = 0;
    if ((packed_flags & 0x80) != 0) {
        gct_len = @as(usize, 1) << @intCast((packed_flags & 0x07) + 1);
        if (pos + gct_len * 3 > len) return ERR_PARSE;
        for (0..gct_len) |i| {
            gct[i] = .{ data[pos + i * 3], data[pos + i * 3 + 1], data[pos + i * 3 + 2] };
        }
        pos += gct_len * 3;
    }
    var frame_cap: usize = 0;
    var frames_ptr: ?[*]Frame = null;
    var frame_count: usize = 0;
    var decoded_count: usize = 0;
    var total_pixels: usize = 0;
    const canvas = allocZero(dw * dh * 4) orelse return ERR_OOM;
    defer freePtr(canvas);
    const resume_from: usize = if (resumeCanvasInit(opts, canvas, dw * dh * 4)) opts.resume_frame else 0;
    var saved: ?[*]u8 = null;
    defer freePtr(saved);
    var idx_scratch: ?[*]u8 = null;
    var idx_scratch_cap: usize = 0;
    defer freePtr(idx_scratch);
    var row_scratch: ?[*]u8 = null;
    var row_scratch_cap: usize = 0;
    defer freePtr(row_scratch);
    var row_map: ?[*]u32 = null;
    var row_map_cap: usize = 0;
    defer freePtr(row_map);
    var blend_opt: ?CanvasBlend = null;
    defer if (blend_opt) |*b| b.deinit();
    if (scaled) {
        blend_opt = CanvasBlend.init(w, h, dw, dh, canvas) orelse return ERR_OOM;
    }
    var loop_count: c_int = 1;
    var gif_xf = ColorXform{};
    var gif_icc = Buf{};
    defer gif_icc.deinit();
    var gce_delay: c_int = 0;
    var gce_disposal: c_int = 0;
    var gce_trans: i32 = -1;
    var have_gce = false;
    var result: c_int = ERR_PARSE;
    while (pos < len) {
        const marker = data[pos];
        pos += 1;
        if (marker == 0x3b) {
            result = OK;
            break;
        } else if (marker == 0x21) {
            if (pos >= len) break;
            const label = data[pos];
            pos += 1;
            if (label == 0xf9) {
                if (pos >= len) break;
                const sz = data[pos];
                if (sz != 4 or pos + 1 + sz > len) break;
                const gp = data[pos + 1];
                gce_disposal = @intCast((gp >> 2) & 0x07);
                gce_delay = @as(c_int, rd16le(data + pos + 2)) * 10;
                gce_trans = if ((gp & 1) != 0) data[pos + 4] else -1;
                have_gce = true;
                pos += 1 + sz;
                if (pos < len and data[pos] == 0) pos += 1;
            } else if (label == 0xff) {
                if (pos >= len) break;
                const sz = data[pos];
                if (pos + 1 + sz > len) break;
                const is_netscape = sz == 11 and memEq(data + pos + 1, "NETSCAPE2.0");
                const is_icc = sz == 11 and memEq(data + pos + 1, "ICCRGBG1012");
                pos += 1 + sz;
                if (is_netscape) {
                    if (pos < len and data[pos] == 3 and pos + 3 < len and data[pos + 1] == 1) {
                        loop_count = rd16le(data + pos + 2);
                    }
                    if (!gifSkipSubBlocks(data, len, &pos)) break;
                } else if (is_icc and !gif_xf.active) {
                    gif_icc.len = 0;
                    var icc_ok = true;
                    while (pos < len) {
                        const bs = data[pos];
                        pos += 1;
                        if (bs == 0) break;
                        if (pos + bs > len) {
                            icc_ok = false;
                            pos = len;
                            break;
                        }
                        if (gif_icc.len + bs > 4 * 1024 * 1024 or !gif_icc.append(data + pos, bs)) icc_ok = false;
                        pos += bs;
                    }
                    if (icc_ok and gif_icc.len >= 132) {
                        if (colorFromIcc(&gif_xf, gif_icc.ptr.?, gif_icc.len)) {
                            if (frames_ptr) |fp| {
                                for (0..frame_count) |fi| {
                                    if (fp[fi].pixels) |px| applyColorXformRow(px, dw * dh, &gif_xf);
                                }
                            }
                            if (gif_xf.lut_kind == 0) {
                                gif_icc.deinit();
                            }
                        }
                    }
                } else {
                    if (!gifSkipSubBlocks(data, len, &pos)) break;
                }
            } else {
                if (!gifSkipSubBlocks(data, len, &pos)) break;
            }
        } else if (marker == 0x2c) {
            if (pos + 9 > len) break;
            const fx: usize = rd16le(data + pos);
            const fy: usize = rd16le(data + pos + 2);
            const fw: usize = rd16le(data + pos + 4);
            const fh: usize = rd16le(data + pos + 6);
            const ipacked_flags = data[pos + 8];
            pos += 9;
            if (fw == 0 or fh == 0 or fx + fw > w or fy + fh > h) break;
            if (decoded_count >= MAX_FRAMES) {
                result = ERR_INVALID;
                break;
            }
            if (!opts.keep_last) {
                total_pixels += dw * dh;
                if (total_pixels > MAX_TOTAL_PIXELS) {
                    result = ERR_INVALID;
                    break;
                }
            }
            var palette = gct;
            var palette_len = gct_len;
            if ((ipacked_flags & 0x80) != 0) {
                palette_len = @as(usize, 1) << @intCast((ipacked_flags & 0x07) + 1);
                if (pos + palette_len * 3 > len) break;
                for (0..palette_len) |i| {
                    palette[i] = .{ data[pos + i * 3], data[pos + i * 3 + 1], data[pos + i * 3 + 2] };
                }
                pos += palette_len * 3;
            }
            if (decoded_count < resume_from) {
                if (pos >= len) break;
                pos += 1;
                if (!gifSkipSubBlocks(data, len, &pos)) break;
                decoded_count += 1;
                have_gce = false;
                gce_delay = 0;
                gce_disposal = 0;
                gce_trans = -1;
                result = OK;
                if (opts.frame_limit > 0 and decoded_count >= opts.frame_limit) break;
                continue;
            }
            if (palette_len == 0) break;
            if (pos >= len) break;
            const min_code = data[pos];
            pos += 1;
            if (fw * fh > idx_scratch_cap) {
                const ncap = maxUsize(fw * fh, idx_scratch_cap + idx_scratch_cap / 2);
                const grown = c.realloc(idx_scratch, ncap) orelse {
                    result = ERR_OOM;
                    break;
                };
                idx_scratch = @ptrCast(grown);
                idx_scratch_cap = ncap;
            }
            const idx_buf = idx_scratch.?;
            const ok = gifLzwDecode(data, len, &pos, min_code, idx_buf, fw * fh);
            if (!ok) break;
            if (gce_disposal == 3) {
                if (saved == null) {
                    saved = allocBytes(dw * dh * 4);
                    if (saved == null) {
                        result = ERR_OOM;
                        break;
                    }
                }
                _ = c.memcpy(saved.?, canvas, dw * dh * 4);
            }
            const interlaced = (ipacked_flags & 0x40) != 0;
            if (scaled) {
                const blend = &blend_opt.?;
                if (!blend.beginFrame(fx, fy, fw, fh, 1)) {
                    result = ERR_OOM;
                    break;
                }
                if (fw * 4 > row_scratch_cap) {
                    const ncap = maxUsize(fw * 4, row_scratch_cap + row_scratch_cap / 2);
                    const grown = c.realloc(row_scratch, ncap) orelse {
                        result = ERR_OOM;
                        break;
                    };
                    row_scratch = @ptrCast(grown);
                    row_scratch_cap = ncap;
                }
                if (fh > row_map_cap) {
                    const ncap = maxUsize(fh, row_map_cap + row_map_cap / 2);
                    const grown = c.realloc(row_map, ncap * @sizeOf(u32)) orelse {
                        result = ERR_OOM;
                        break;
                    };
                    row_map = @ptrCast(@alignCast(grown));
                    row_map_cap = ncap;
                }
                {
                    var src_y: usize = 0;
                    const starts = [4]usize{ 0, 4, 2, 1 };
                    const steps = [4]usize{ 8, 8, 4, 2 };
                    const passes: usize = if (interlaced) 4 else 1;
                    for (0..passes) |pass| {
                        var yy: usize = if (interlaced) starts[pass] else 0;
                        const step: usize = if (interlaced) steps[pass] else 1;
                        while (yy < fh) : (yy += step) {
                            row_map.?[yy] = @intCast(src_y);
                            src_y += 1;
                        }
                    }
                }
                const row_buf = row_scratch.?;
                for (0..fh) |yy| {
                    const src_row = idx_buf + @as(usize, row_map.?[yy]) * fw;
                    for (0..fw) |xx| {
                        const idx = src_row[xx];
                        const dp = row_buf + xx * 4;
                        if ((gce_trans >= 0 and idx == @as(u8, @intCast(gce_trans))) or idx >= palette_len) {
                            dp[0] = 0;
                            dp[1] = 0;
                            dp[2] = 0;
                            dp[3] = 0;
                        } else {
                            dp[0] = palette[idx][0];
                            dp[1] = palette[idx][1];
                            dp[2] = palette[idx][2];
                            dp[3] = 255;
                        }
                    }
                    blend.feedRectRow(yy, row_buf);
                }
                blend.finishFrame();
            } else {
                const row_order_start = [4]usize{ 0, 4, 2, 1 };
                const row_order_step = [4]usize{ 8, 8, 4, 2 };
                var src_y: usize = 0;
                var pass: usize = 0;
                while (pass < (if (interlaced) @as(usize, 4) else 1)) : (pass += 1) {
                    var yy: usize = if (interlaced) row_order_start[pass] else 0;
                    const step: usize = if (interlaced) row_order_step[pass] else 1;
                    while (yy < fh) : (yy += step) {
                        for (0..fw) |xx| {
                            const idx = idx_buf[src_y * fw + xx];
                            if (gce_trans >= 0 and idx == @as(u8, @intCast(gce_trans))) continue;
                            if (idx >= palette_len) continue;
                            const dp = canvas + ((fy + yy) * w + (fx + xx)) * 4;
                            dp[0] = palette[idx][0];
                            dp[1] = palette[idx][1];
                            dp[2] = palette[idx][2];
                            dp[3] = 255;
                        }
                        src_y += 1;
                    }
                }
            }
            const store_idx = if (opts.keep_last) @as(usize, 0) else frame_count;
            if (store_idx >= frame_cap) {
                const ncap: usize = if (frame_cap == 0) 8 else frame_cap * 2;
                const raw = c.realloc(frames_ptr, ncap * @sizeOf(Frame)) orelse {
                    result = ERR_OOM;
                    break;
                };
                frames_ptr = @ptrCast(@alignCast(raw));
                for (frame_cap..ncap) |fi| frames_ptr.?[fi] = .{ .pixels = null, .width = 0, .height = 0, .rect_x = 0, .rect_y = 0, .rect_width = 0, .rect_height = 0, .delay_ms = 0, .disposal = 0 };
                frame_cap = ncap;
            }
            var fpix = frames_ptr.?[store_idx].pixels;
            if (fpix == null or frames_ptr.?[store_idx].width != @as(c_int, @intCast(dw)) or frames_ptr.?[store_idx].height != @as(c_int, @intCast(dh))) {
                freePtr(fpix);
                fpix = allocBytes(dw * dh * 4) orelse {
                    frames_ptr.?[store_idx].pixels = null;
                    result = ERR_OOM;
                    break;
                };
            }
            _ = c.memcpy(fpix.?, canvas, dw * dh * 4);
            if (gif_xf.active) applyColorXformRow(fpix.?, dw * dh, &gif_xf);
            frames_ptr.?[store_idx] = Frame{
                .pixels = fpix,
                .width = @intCast(dw),
                .height = @intCast(dh),
                .rect_x = scaledRectField(fx, w, dw),
                .rect_y = scaledRectField(fy, h, dh),
                .rect_width = scaledRectSpan(fx, fw, w, dw),
                .rect_height = scaledRectSpan(fy, fh, h, dh),
                .delay_ms = if (have_gce) gce_delay else 0,
                .disposal = if (have_gce) gce_disposal else 0,
            };
            if (frame_count <= store_idx) frame_count = store_idx + 1;
            decoded_count += 1;
            if (have_gce and gce_disposal == 2) {
                if (scaled) {
                    blend_opt.?.clearRect(fx, fy, fw, fh);
                } else {
                    for (0..fh) |yy| {
                        _ = c.memset(canvas + ((fy + yy) * w + fx) * 4, 0, fw * 4);
                    }
                }
            } else if (have_gce and gce_disposal == 3 and saved != null) {
                _ = c.memcpy(canvas, saved.?, dw * dh * 4);
            }
            captureSnapshot(opts, decoded_count - 1, canvas, dw * dh * 4);
            have_gce = false;
            gce_delay = 0;
            gce_disposal = 0;
            gce_trans = -1;
            result = OK;
            if (opts.frame_limit > 0 and decoded_count >= opts.frame_limit) break;
        } else {
            break;
        }
    }
    if (frame_count == 0) {
        if (frames_ptr) |fp| freePtr(fp);
        return if (result == ERR_OOM or result == ERR_INVALID) result else ERR_PARSE;
    }
    if (result != OK and result != ERR_OOM and result != ERR_INVALID) {
        result = OK;
    }
    if (result != OK) {
        for (0..frame_count) |i| freePtr(frames_ptr.?[i].pixels);
        freePtr(frames_ptr);
        return result;
    }
    out.format = 3;
    out.width = @intCast(dw);
    out.height = @intCast(dh);
    out.frame_count = @intCast(frame_count);
    out.loop_count = loop_count;
    out.frames = frames_ptr;
    return OK;
}

fn bmpMaskShift(mask: u32) u5 {
    var s: u5 = 0;
    var m = mask;
    while (m != 0 and (m & 1) == 0) {
        m >>= 1;
        s += 1;
    }
    return s;
}
fn bmpMaskBits(mask: u32) u32 {
    var n: u32 = 0;
    var m = mask;
    while (m != 0) {
        n += m & 1;
        m >>= 1;
    }
    return n;
}
fn bmpScaleMask(v: u32, mask: u32) u8 {
    if (mask == 0) return 0;
    const bits = bmpMaskBits(mask);
    const raw = (v & mask) >> bmpMaskShift(mask);
    if (bits >= 8) return @intCast(raw >> @intCast(bits - 8));
    const maxv: u32 = (@as(u32, 1) << @intCast(bits)) - 1;
    if (maxv == 0) return 0;
    return @intCast((raw * 255 + maxv / 2) / maxv);
}

const TiffTag = struct { tag: u16, typ: u16, count: u32, val_off: usize };
fn tiffRd16(data: [*]const u8, off: usize, le: bool) u16 {
    return if (le) rd16le(data + off) else rd16be(data + off);
}
fn tiffRd32(data: [*]const u8, off: usize, le: bool) u32 {
    return if (le) rd32le(data + off) else rd32be(data + off);
}
fn tiffTypeSize(typ: u16) usize {
    return switch (typ) {
        1, 2, 6, 7 => 1,
        3, 8 => 2,
        4, 9, 11 => 4,
        5, 10, 12 => 8,
        else => 0,
    };
}
fn tiffTagValues(data: [*]const u8, len: usize, le: bool, t: TiffTag, out: [*]u32, cap: usize) usize {
    const ts = tiffTypeSize(t.typ);
    if (ts == 0) return 0;
    const total = ts * t.count;
    var base: usize = t.val_off;
    if (total > 4) {
        base = tiffRd32(data, t.val_off, le);
        if (base + total > len) return 0;
    }
    const n = @min(@as(usize, t.count), cap);
    for (0..n) |i| {
        const off = base + i * ts;
        out[i] = switch (t.typ) {
            1, 2, 6, 7 => data[off],
            3, 8 => tiffRd16(data, off, le),
            4, 9, 11 => tiffRd32(data, off, le),
            else => 0,
        };
    }
    return n;
}
fn tiffPackBits(data: [*]const u8, len: usize, expected: usize, out: *Buf) bool {
    var i: usize = 0;
    const start = out.len;
    while (i < len and out.len - start < expected) {
        const n: i32 = @as(i8, @bitCast(data[i]));
        i += 1;
        if (n >= 0) {
            const cnt: usize = @intCast(n + 1);
            if (i + cnt > len) return false;
            if (!out.append(data + i, cnt)) return false;
            i += cnt;
        } else if (n != -128) {
            const cnt: usize = @intCast(1 - n);
            if (i >= len) return false;
            const v = data[i];
            i += 1;
            if (!out.appendRepeat(v, cnt)) return false;
        }
    }
    return out.len - start >= expected;
}
fn tiffLzw(data: [*]const u8, len: usize, expected: usize, out: *Buf) bool {
    var prefix: [4096]i32 = undefined;
    var suffix: [4096]u8 = undefined;
    var stack: [4096]u8 = undefined;
    var bit_pos: usize = 0;
    var code_width: u32 = 9;
    var next_code: u32 = 258;
    var prev: i32 = -1;
    const start = out.len;
    while (out.len - start < expected) {
        if (bit_pos + code_width > len * 8) return false;
        var code: u32 = 0;
        for (0..code_width) |_| {
            const byte = data[bit_pos / 8];
            const bit = (byte >> @intCast(7 - (bit_pos % 8))) & 1;
            code = (code << 1) | bit;
            bit_pos += 1;
        }
        if (code == 256) {
            code_width = 9;
            next_code = 258;
            prev = -1;
            continue;
        }
        if (code == 257) break;
        var sp: usize = 0;
        var cur: i32 = @intCast(code);
        var first_char: u8 = 0;
        if (code >= next_code) {
            if (prev < 0 or code != next_code) return false;
            first_char = blk: {
                var c2 = prev;
                while (c2 >= 256) c2 = prefix[@intCast(c2)];
                break :blk @intCast(c2);
            };
            stack[sp] = first_char;
            sp += 1;
            cur = prev;
        }
        while (cur >= 256) {
            if (sp >= stack.len) return false;
            stack[sp] = suffix[@intCast(cur)];
            sp += 1;
            cur = prefix[@intCast(cur)];
            if (cur < 0) return false;
        }
        first_char = @intCast(cur);
        stack[sp] = first_char;
        sp += 1;
        while (sp > 0) {
            sp -= 1;
            if (!out.appendByte(stack[sp])) return false;
        }
        if (prev >= 0 and next_code < 4096) {
            prefix[next_code] = prev;
            suffix[next_code] = first_char;
            next_code += 1;
            if (next_code == (@as(u32, 1) << @intCast(code_width)) - 1 and code_width < 12) {
                code_width += 1;
            }
        }
        prev = @intCast(code);
    }
    return out.len - start >= expected;
}
fn tiffDecompress(data: [*]const u8, len: usize, compression: u32, expected: usize, out: *Buf) c_int {
    switch (compression) {
        1 => {
            if (len < expected) return ERR_PARSE;
            if (!out.append(data, expected)) return ERR_OOM;
            return OK;
        },
        32773 => return if (tiffPackBits(data, len, expected, out)) OK else ERR_PARSE,
        5 => return if (tiffLzw(data, len, expected, out)) OK else ERR_PARSE,
        8, 32946 => {
            const start = out.len;
            var consumed: usize = 0;
            var rc = zlibDecompressInto(data, len, expected, out);
            if (rc != OK) {
                out.len = start;
                rc = inflateInto(data, len, expected, out, &consumed);
            }
            if (rc != OK) return rc;
            return if (out.len - start >= expected) OK else ERR_PARSE;
        },
        else => return ERR_UNSUPPORTED,
    }
}
fn tiffPackBitsSink(data: [*]const u8, len: usize, expected: usize, sink: InflateSink) bool {
    var i: usize = 0;
    var produced: usize = 0;
    var rep_buf: [128]u8 = undefined;
    while (i < len and produced < expected) {
        const n: i32 = @as(i8, @bitCast(data[i]));
        i += 1;
        if (n >= 0) {
            const cnt: usize = @intCast(n + 1);
            if (i + cnt > len) return false;
            const take = minUsize(cnt, expected - produced);
            if (!sink.emit(sink.ctx, data + i, take)) return false;
            produced += take;
            i += cnt;
        } else if (n != -128) {
            const cnt: usize = @intCast(1 - n);
            if (i >= len) return false;
            for (0..cnt) |k| rep_buf[k] = data[i];
            i += 1;
            const take = minUsize(cnt, expected - produced);
            if (!sink.emit(sink.ctx, &rep_buf, take)) return false;
            produced += take;
        }
    }
    return produced >= expected;
}
fn tiffLzwSink(data: [*]const u8, len: usize, expected: usize, sink: InflateSink) bool {
    var prefix: [4096]i32 = undefined;
    var suffix: [4096]u8 = undefined;
    var stack: [4096]u8 = undefined;
    var bit_pos: usize = 0;
    var code_width: u32 = 9;
    var next_code: u32 = 258;
    var prev: i32 = -1;
    var produced: usize = 0;
    var out_buf: [4096]u8 = undefined;
    while (produced < expected) {
        if (bit_pos + code_width > len * 8) return false;
        var code: u32 = 0;
        for (0..code_width) |_| {
            const byte = data[bit_pos / 8];
            const bit = (byte >> @intCast(7 - (bit_pos % 8))) & 1;
            code = (code << 1) | bit;
            bit_pos += 1;
        }
        if (code == 256) {
            code_width = 9;
            next_code = 258;
            prev = -1;
            continue;
        }
        if (code == 257) break;
        var sp: usize = 0;
        var cur: i32 = @intCast(code);
        var first_char: u8 = 0;
        if (code >= next_code) {
            if (prev < 0 or code != next_code) return false;
            first_char = blk: {
                var c2 = prev;
                while (c2 >= 256) c2 = prefix[@intCast(c2)];
                break :blk @intCast(c2);
            };
            stack[sp] = first_char;
            sp += 1;
            cur = prev;
        }
        while (cur >= 256) {
            if (sp >= stack.len) return false;
            stack[sp] = suffix[@intCast(cur)];
            sp += 1;
            cur = prefix[@intCast(cur)];
            if (cur < 0) return false;
        }
        first_char = @intCast(cur);
        stack[sp] = first_char;
        sp += 1;
        var ob: usize = 0;
        while (sp > 0) {
            sp -= 1;
            out_buf[ob] = stack[sp];
            ob += 1;
        }
        const take = minUsize(ob, expected - produced);
        if (!sink.emit(sink.ctx, &out_buf, take)) return false;
        produced += take;
        if (prev >= 0 and next_code < 4096) {
            prefix[next_code] = prev;
            suffix[next_code] = first_char;
            next_code += 1;
            if (next_code == (@as(u32, 1) << @intCast(code_width)) - 1 and code_width < 12) {
                code_width += 1;
            }
        }
        prev = @intCast(code);
    }
    return produced >= expected;
}
const TiffRowAsm = struct {
    row_buf: [*]u8,
    row_len: usize = 0,
    row_bytes: usize,
    width: usize,
    spp: usize,
    bps_bytes: usize,
    le: bool,
    photometric: u32,
    colormap: [*]const u32,
    ncolormap: usize,
    extra_kind: i32,
    predictor: u32,
    stream: bool,
    tiff_row: ?[*]u8,
    pixels: [*]u8,
    y0: usize,
    y: usize = 0,
    rows: usize,
    box: ?*BoxDown,
    xf: *const ColorXform,
    fn processRow(self: *TiffRowAsm) void {
        if (self.y >= self.rows) return;
        if (self.predictor == 2) tiffApplyPredictor(self.row_buf, self.width, 1, self.spp, self.bps_bytes, self.le);
        const dst_row = if (self.stream) self.tiff_row.? else self.pixels + (self.y0 + self.y) * self.width * 4;
        if (self.stream) _ = c.memset(dst_row, 0, self.width * 4);
        for (0..self.width) |x| {
            const src = self.row_buf + x * self.spp * self.bps_bytes;
            tiffWritePixel(dst_row + x * 4, src, self.spp, self.spp, 0, self.bps_bytes, self.le, self.photometric, self.colormap, self.ncolormap, self.extra_kind);
        }
        if (self.stream) {
            applyColorXformRow(dst_row, self.width, self.xf);
            self.box.?.feedRow(self.y0 + self.y, dst_row);
        }
        self.y += 1;
        self.row_len = 0;
    }
    fn emit(ctx: *anyopaque, data: [*]const u8, n: usize) bool {
        const self: *TiffRowAsm = @ptrCast(@alignCast(ctx));
        var off: usize = 0;
        while (off < n) {
            const take = minUsize(n - off, self.row_bytes - self.row_len);
            _ = c.memcpy(self.row_buf + self.row_len, data + off, take);
            self.row_len += take;
            off += take;
            if (self.row_len == self.row_bytes) self.processRow();
        }
        return true;
    }
};
const TiffYcbcrAsm = struct {
    row_buf: [*]u8,
    row_len: usize = 0,
    group_row_bytes: usize,
    width: usize,
    rows: usize,
    hsub: usize,
    vsub: usize,
    stream: bool,
    tiff_row: ?[*]u8,
    pixels: [*]u8,
    y0: usize,
    gy: usize = 0,
    box: ?*BoxDown,
    xf: *const ColorXform,
    fn processGroupRow(self: *TiffYcbcrAsm) void {
        const chunk_rows = @min(self.vsub, self.rows - self.gy * self.vsub);
        if (self.stream) {
            var sub_y: usize = 0;
            while (sub_y < chunk_rows) : (sub_y += 64) {
                const sub_rows = @min(@as(usize, 64), chunk_rows - sub_y);
                tiffYcbcrRowsToRgba(self.row_buf, self.width, chunk_rows, self.hsub, self.vsub, self.tiff_row.?, sub_y, sub_rows);
                for (0..sub_rows) |y| {
                    applyColorXformRow(self.tiff_row.? + y * self.width * 4, self.width, self.xf);
                    self.box.?.feedRow(self.y0 + self.gy * self.vsub + sub_y + y, self.tiff_row.? + y * self.width * 4);
                }
            }
        } else {
            tiffYcbcrToRgba(self.row_buf, self.width, chunk_rows, self.hsub, self.vsub, self.pixels, self.width, self.y0 + self.gy * self.vsub);
        }
        self.gy += 1;
        self.row_len = 0;
    }
    fn emit(ctx: *anyopaque, data: [*]const u8, n: usize) bool {
        const self: *TiffYcbcrAsm = @ptrCast(@alignCast(ctx));
        var off: usize = 0;
        while (off < n) {
            const take = minUsize(n - off, self.group_row_bytes - self.row_len);
            _ = c.memcpy(self.row_buf + self.row_len, data + off, take);
            self.row_len += take;
            off += take;
            if (self.row_len == self.group_row_bytes) self.processGroupRow();
        }
        return true;
    }
};


const TiffPlaneBandAsm = struct {
    row_buf: [*]u8,
    row_len: usize = 0,
    row_bytes: usize,
    width: usize,
    spp: usize,
    plane: usize,
    bps_bytes: usize,
    le: bool,
    photometric: u32,
    colormap: [*]const u32,
    ncolormap: usize,
    extra_kind: i32,
    predictor: u32,
    band: [*]u8,
    band_y0: usize,
    band_rows: usize,
    y: usize = 0,
    rows: usize,
    fn processRow(self: *TiffPlaneBandAsm) void {
        if (self.y < self.rows and self.y >= self.band_y0 and self.y < self.band_y0 + self.band_rows) {
            if (self.predictor == 2) tiffApplyPredictor(self.row_buf, self.width, 1, 1, self.bps_bytes, self.le);
            const dst_row = self.band + (self.y - self.band_y0) * self.width * 4;
            for (0..self.width) |x| {
                const src = self.row_buf + x * self.bps_bytes;
                tiffWritePixel(dst_row + x * 4, src, self.spp, 1, self.plane, self.bps_bytes, self.le, self.photometric, self.colormap, self.ncolormap, self.extra_kind);
            }
        }
        self.y += 1;
        self.row_len = 0;
    }
    fn emit(ctx: *anyopaque, data: [*]const u8, n: usize) bool {
        const self: *TiffPlaneBandAsm = @ptrCast(@alignCast(ctx));
        var off: usize = 0;
        while (off < n) {
            if (self.y >= self.band_y0 + self.band_rows) return true;
            const take = minUsize(n - off, self.row_bytes - self.row_len);
            _ = c.memcpy(self.row_buf + self.row_len, data + off, take);
            self.row_len += take;
            off += take;
            if (self.row_len == self.row_bytes) self.processRow();
        }
        return true;
    }
};
fn tiffDecompressSink(data: [*]const u8, len: usize, compression: u32, expected: usize, sink: InflateSink) c_int {
    switch (compression) {
        1 => {
            if (len < expected) return ERR_PARSE;
            return if (sink.emit(sink.ctx, data, expected)) OK else ERR_OOM;
        },
        32773 => return if (tiffPackBitsSink(data, len, expected, sink)) OK else ERR_PARSE,
        5 => return if (tiffLzwSink(data, len, expected, sink)) OK else ERR_PARSE,
        8, 32946 => {
            const zlib_header = len >= 2 and (data[0] & 0x0f) == 8 and (data[0] >> 4) <= 7 and (((@as(u32, data[0]) << 8) | data[1]) % 31) == 0 and (data[1] & 0x20) == 0;
            if (zlib_header) return zlibStreamInto(data, len, expected, sink);
            var consumed: usize = 0;
            return inflateStreamInto(data, len, expected, sink, &consumed);
        },
        else => return ERR_UNSUPPORTED,
    }
}
fn decodeTiffPageInner(data: [*]const u8, len: usize, le: bool, ifd_off: usize, out_pixels: *?[*]u8, out_w: *usize, out_h: *usize, out_orient: *usize, out_next: *usize, out_icc_off: *usize, out_icc_len: *usize, opts: DecodeOpts) c_int {
    if (ifd_off + 2 > len) return ERR_PARSE;
    const ntags: usize = tiffRd16(data, ifd_off, le);
    if (ntags > 512 or ifd_off + 2 + ntags * 12 + 4 > len) return ERR_PARSE;
    out_next.* = tiffRd32(data, ifd_off + 2 + ntags * 12, le);
    var width: usize = 0;
    var height: usize = 0;
    var compression: u32 = 1;
    var photometric: u32 = 1;
    var spp: usize = 1;
    var planar: u32 = 1;
    var predictor: u32 = 1;
    var extra_kind: i32 = -1;
    var ycbcr_hsub: usize = 2;
    var ycbcr_vsub: usize = 2;
    var rows_per_strip: usize = 0;
    var tile_w: usize = 0;
    var tile_h: usize = 0;
    var orientation: usize = 1;
    var bps: [8]u32 = @splat(8);
    var bps_count: usize = 0;
    var cap_strip_offs: usize = 0;
    var cap_strip_counts: usize = 0;
    var cap_tile_offs: usize = 0;
    var cap_tile_counts: usize = 0;
    for (0..ntags) |i| {
        const off = ifd_off + 2 + i * 12;
        const tag = tiffRd16(data, off, le);
        const cnt = @min(@as(usize, tiffRd32(data, off + 4, le)), 8192);
        switch (tag) {
            273 => cap_strip_offs = @max(cap_strip_offs, cnt),
            279 => cap_strip_counts = @max(cap_strip_counts, cnt),
            324 => cap_tile_offs = @max(cap_tile_offs, cnt),
            325 => cap_tile_counts = @max(cap_tile_counts, cnt),
            else => {},
        }
    }
    const tiff_arrays_raw = allocBytes(@max(cap_strip_offs + cap_strip_counts + cap_tile_offs + cap_tile_counts, 1) * @sizeOf(u32)) orelse return ERR_OOM;
    defer freePtr(tiff_arrays_raw);
    const strip_offs: [*]u32 = @ptrCast(@alignCast(tiff_arrays_raw));
    const strip_counts: [*]u32 = strip_offs + cap_strip_offs;
    const tile_offs: [*]u32 = strip_counts + cap_strip_counts;
    const tile_counts: [*]u32 = tile_offs + cap_tile_offs;
    var nstrips: usize = 0;
    var nstrip_counts: usize = 0;
    var ntiles: usize = 0;
    var ntile_counts: usize = 0;
    var colormap: [768]u32 = undefined;
    var ncolormap: usize = 0;
    for (0..ntags) |i| {
        const off = ifd_off + 2 + i * 12;
        const t = TiffTag{ .tag = tiffRd16(data, off, le), .typ = tiffRd16(data, off + 2, le), .count = tiffRd32(data, off + 4, le), .val_off = off + 8 };
        var vals: [4]u32 = undefined;
        switch (t.tag) {
            256 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                width = vals[0];
            },
            257 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                height = vals[0];
            },
            258 => bps_count = tiffTagValues(data, len, le, t, &bps, 8),
            259 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                compression = vals[0];
            },
            262 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                photometric = vals[0];
            },
            274 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1 and vals[0] >= 1 and vals[0] <= 8) {
                orientation = vals[0];
            },
            273 => nstrips = tiffTagValues(data, len, le, t, strip_offs, cap_strip_offs),
            277 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                spp = vals[0];
            },
            278 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                rows_per_strip = vals[0];
            },
            279 => nstrip_counts = tiffTagValues(data, len, le, t, strip_counts, cap_strip_counts),
            284 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                planar = vals[0];
            },
            317 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                predictor = vals[0];
            },
            338 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                extra_kind = @intCast(@min(vals[0], 2));
            },
            530 => {
                var sub: [2]u32 = .{ 2, 2 };
                if (tiffTagValues(data, len, le, t, &sub, 2) == 2) {
                    ycbcr_hsub = @max(1, sub[0]);
                    ycbcr_vsub = @max(1, sub[1]);
                }
            },
            320 => ncolormap = tiffTagValues(data, len, le, t, &colormap, colormap.len),
            322 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                tile_w = vals[0];
            },
            323 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                tile_h = vals[0];
            },
            324 => ntiles = tiffTagValues(data, len, le, t, tile_offs, cap_tile_offs),
            325 => ntile_counts = tiffTagValues(data, len, le, t, tile_counts, cap_tile_counts),
            34675 => {
                if (t.count > 0 and t.count <= 16777216) {
                    if (t.count <= 4) {
                        out_icc_off.* = t.val_off;
                        out_icc_len.* = t.count;
                    } else {
                        const icc_data_off: usize = tiffRd32(data, t.val_off, le);
                        if (icc_data_off + t.count <= len) {
                            out_icc_off.* = icc_data_off;
                            out_icc_len.* = t.count;
                        }
                    }
                }
            },
            else => {},
        }
    }
    if (!validDims(width, height)) return ERR_INVALID;
    if (spp < 1 or spp > 8) return ERR_UNSUPPORTED;
    if (bps[0] != 8 and bps[0] != 16) return ERR_UNSUPPORTED;
    if (bps_count > 1 and bps_count < spp) return ERR_UNSUPPORTED;
    for (0..@min(spp, @max(bps_count, 1))) |i| {
        if (bps[i] != bps[0]) return ERR_UNSUPPORTED;
    }
    const bytes_per_sample: usize = bps[0] / 8;
    if (photometric == 6 and (ycbcr_hsub > 1024 or ycbcr_vsub > 1024)) return ERR_UNSUPPORTED;
    if (predictor != 1 and predictor != 2) return ERR_UNSUPPORTED;
    if (predictor == 2 and photometric == 6) return ERR_UNSUPPORTED;
    if (photometric == 6 and planar == 2) return ERR_UNSUPPORTED;
    if (photometric == 5 and spp < 4) return ERR_UNSUPPORTED;
    if ((photometric == 8 or photometric == 9 or photometric == 10) and spp < 3) return ERR_UNSUPPORTED;
    const dims = scaledDims(width, height, opts);
    const dw = dims[0];
    const dh = dims[1];
    const spp_tile_pre: usize = if (planar == 2) 1 else spp;
    const tile_stream_ok = ntiles == 0 or (tile_h > 0 and tile_h < height and (width * tile_h * 4 <= 64 * 1024 * 1024 or tile_w * tile_h * spp_tile_pre * bytes_per_sample <= 64 * 1024 * 1024 or (compression == 1 and predictor != 2)));
    const eff_rps = if (rows_per_strip == 0) height else @min(rows_per_strip, height);
    _ = eff_rps;
    const planar_strip_ok = true;
    const planar_stream_ok = (planar == 1 or (planar == 2 and photometric != 6)) and planar_strip_ok;
    const stream = (dw < width or dh < height) and planar_stream_ok and tile_stream_ok;
    var tiff_xf = ColorXform{};
    if (stream and out_icc_len.* > 0 and out_icc_off.* + out_icc_len.* <= len) {
        _ = colorFromIcc(&tiff_xf, data + out_icc_off.*, out_icc_len.*);
        out_icc_off.* = 0;
        out_icc_len.* = 0;
    }
    const pixels = allocZero(if (stream) dw * dh * 4 else width * height * 4) orelse return ERR_OOM;
    out_pixels.* = pixels;
    out_w.* = if (stream) dw else width;
    out_h.* = if (stream) dh else height;
    out_orient.* = orientation;
    if (!stream) {
        for (0..width * height) |i| pixels[i * 4 + 3] = 255;
    }
    var tiff_box: ?BoxDown = null;
    defer if (tiff_box) |*b| b.deinit();
    var tiff_row: ?[*]u8 = null;
    defer freePtr(tiff_row);
    if (stream) {
        tiff_box = BoxDown.init(width, height, dw, dh, pixels) orelse return ERR_OOM;
        tiff_row = allocBytes(width * 4 * @max(1, if (photometric == 6) @min(ycbcr_vsub, 64) else 1)) orelse return ERR_OOM;
    }
    var raw = Buf{};
    defer raw.deinit();
    const planes: usize = if (planar == 2) spp else 1;
    if (ntiles > 0 and tile_w > 0 and tile_h > 0) {
        const tiles_x = (width + tile_w - 1) / tile_w;
        const tiles_y = (height + tile_h - 1) / tile_h;
        if (ntiles < tiles_x * tiles_y * planes or ntile_counts < tiles_x * tiles_y * planes) return ERR_PARSE;
        const spp_tile: usize = if (planar == 2) 1 else spp;
        if (stream) {
            var band_h_cap = @min(tile_h, @max(@as(usize, 1), (32 * 1024 * 1024) / @max(width * 4, 1)));
            if (compression != 1 and band_h_cap < tile_h) {
                const tile_bytes_pre = if (photometric == 6) tiffYcbcrBytes(tile_w, tile_h, ycbcr_hsub, ycbcr_vsub) else tile_w * tile_h * spp_tile * bytes_per_sample;
                if (tile_bytes_pre * tiles_x * planes > 32 * 1024 * 1024 and width * tile_h * 4 <= 256 * 1024 * 1024) band_h_cap = tile_h;
            }
            const band = allocBytes(width * band_h_cap * 4) orelse return ERR_OOM;
            defer freePtr(band);
            const tile_bytes_s = if (photometric == 6) tiffYcbcrBytes(tile_w, tile_h, ycbcr_hsub, ycbcr_vsub) else tile_w * tile_h * spp_tile * bytes_per_sample;
            const tile_cache_total = tile_bytes_s * tiles_x * planes;
            const use_tile_cache = compression != 1 and band_h_cap < tile_h and tile_cache_total > 0 and tile_cache_total <= 32 * 1024 * 1024;
            var tile_cache: ?[*]u8 = null;
            defer freePtr(tile_cache);
            if (use_tile_cache) tile_cache = allocBytes(tile_cache_total) orelse return ERR_OOM;
            for (0..tiles_y) |ty| {
                if (use_tile_cache) {
                    for (0..planes) |plane| {
                        for (0..tiles_x) |tx| {
                            const ti_c = plane * tiles_x * tiles_y + ty * tiles_x + tx;
                            const off_c: usize = tile_offs[ti_c];
                            const cnt_c: usize = tile_counts[ti_c];
                            if (off_c + cnt_c > len) return ERR_PARSE;
                            raw.len = 0;
                            const rc_c = tiffDecompress(data + off_c, cnt_c, compression, tile_bytes_s, &raw);
                            if (rc_c != OK) return rc_c;
                            if (predictor == 2 and photometric != 6) tiffApplyPredictor(raw.ptr.?, tile_w, tile_h, spp_tile, bytes_per_sample, le);
                            _ = c.memcpy(tile_cache.? + (plane * tiles_x + tx) * tile_bytes_s, raw.ptr.?, tile_bytes_s);
                        }
                    }
                }
                var sub_y0: usize = 0;
                while (sub_y0 < tile_h) : (sub_y0 += band_h_cap) {
                    const sub_h = @min(band_h_cap, tile_h - sub_y0);
                    _ = c.memset(band, 0, width * sub_h * 4);
                    for (0..planes) |plane| {
                        for (0..tiles_x) |tx| {
                            const ti_s = plane * tiles_x * tiles_y + ty * tiles_x + tx;
                            raw.len = 0;
                            const off: usize = tile_offs[ti_s];
                            const cnt: usize = tile_counts[ti_s];
                            if (off + cnt > len) return ERR_PARSE;
                            const direct = compression == 1 and predictor != 2;
                            if (direct and cnt < tile_bytes_s) return ERR_PARSE;
                            if (!direct and !use_tile_cache) {
                                const rc = tiffDecompress(data + off, cnt, compression, tile_bytes_s, &raw);
                                if (rc != OK) return rc;
                                if (predictor == 2 and photometric != 6) tiffApplyPredictor(raw.ptr.?, tile_w, tile_h, spp_tile, bytes_per_sample, le);
                            }
                            const tile_src = if (use_tile_cache) tile_cache.? + (plane * tiles_x + tx) * tile_bytes_s else if (direct) data + off else raw.ptr.?;
                            if (photometric == 6) {
                                tiffYcbcrTileToRgba(tile_src, tile_w, tile_h, ycbcr_hsub, ycbcr_vsub, band, width, tx * tile_w, 0, sub_y0, @min(width, (tx + 1) * tile_w), sub_y0 + sub_h, ty * tile_h + sub_y0, height);
                                continue;
                            }
                            for (0..sub_h) |sy| {
                                const y = sub_y0 + sy;
                                const gy = ty * tile_h + y;
                                if (gy >= height) break;
                                for (0..tile_w) |x| {
                                    const gx = tx * tile_w + x;
                                    if (gx >= width) break;
                                    const src = tile_src + (y * tile_w + x) * spp_tile * bytes_per_sample;
                                    tiffWritePixel(band + (sy * width + gx) * 4, src, spp, spp_tile, plane, bytes_per_sample, le, photometric, &colormap, ncolormap, extra_kind);
                                }
                            }
                        }
                    }
                    for (0..sub_h) |sy| {
                        const gy = ty * tile_h + sub_y0 + sy;
                        if (gy >= height) break;
                        applyColorXformRow(band + sy * width * 4, width, &tiff_xf);
                        tiff_box.?.feedRow(gy, band + sy * width * 4);
                    }
                }
            }
            tiff_box.?.finish();
            return OK;
        }
        const tile_bytes = if (photometric == 6) tiffYcbcrBytes(tile_w, tile_h, ycbcr_hsub, ycbcr_vsub) else tile_w * tile_h * spp_tile * bytes_per_sample;
        var ti: usize = 0;
        for (0..planes) |plane| {
            for (0..tiles_y) |ty| {
                for (0..tiles_x) |tx| {
                    raw.len = 0;
                    const off: usize = tile_offs[ti];
                    const cnt: usize = tile_counts[ti];
                    ti += 1;
                    if (off + cnt > len) return ERR_PARSE;
                    const direct = compression == 1 and predictor != 2;
                    if (direct and cnt < tile_bytes) return ERR_PARSE;
                    if (!direct) {
                        const rc = tiffDecompress(data + off, cnt, compression, tile_bytes, &raw);
                        if (rc != OK) return rc;
                        if (predictor == 2 and photometric != 6) tiffApplyPredictor(raw.ptr.?, tile_w, tile_h, spp_tile, bytes_per_sample, le);
                    }
                    const tile_src = if (direct) data + off else raw.ptr.?;
                    if (photometric == 6) {
                        tiffYcbcrTileToRgba(tile_src, tile_w, tile_h, ycbcr_hsub, ycbcr_vsub, pixels, width, tx * tile_w, ty * tile_h, 0, @min(width, (tx + 1) * tile_w), tile_h, ty * tile_h, height);
                        continue;
                    }
                    for (0..tile_h) |y| {
                        const gy = ty * tile_h + y;
                        if (gy >= height) break;
                        for (0..tile_w) |x| {
                            const gx = tx * tile_w + x;
                            if (gx >= width) break;
                            const src = tile_src + (y * tile_w + x) * spp_tile * bytes_per_sample;
                            tiffWritePixel(pixels + (gy * width + gx) * 4, src, spp, spp_tile, plane, bytes_per_sample, le, photometric, &colormap, ncolormap, extra_kind);
                        }
                    }
                }
            }
        }
        return OK;
    }
    if (nstrips == 0 or nstrip_counts == 0) return ERR_PARSE;
    if (rows_per_strip == 0) rows_per_strip = height;
    const strips_per_plane = (height + rows_per_strip - 1) / rows_per_strip;
    if (nstrips < strips_per_plane * planes or nstrip_counts < strips_per_plane * planes) return ERR_PARSE;
    const spp_strip: usize = if (planar == 2) 1 else spp;
    if (stream and planar == 2 and spp > 1 and compression == 1) {
        var plane_row_buf: ?[*]u8 = null;
        defer freePtr(plane_row_buf);
        if (predictor == 2) {
            plane_row_buf = allocBytes(width * bytes_per_sample) orelse return ERR_OOM;
        }
        for (0..strips_per_plane) |strip| {
            const y0 = strip * rows_per_strip;
            const rows = @min(rows_per_strip, height - y0);
            const expected = width * rows * bytes_per_sample;
            var plane_offs: [8]usize = @splat(0);
            for (0..planes) |plane| {
                const idx = plane * strips_per_plane + strip;
                const off: usize = strip_offs[idx];
                const cnt: usize = strip_counts[idx];
                if (cnt < expected or off + expected > len) return ERR_PARSE;
                plane_offs[plane] = off;
            }
            for (0..rows) |y| {
                _ = c.memset(tiff_row.?, 0, width * 4);
                for (0..planes) |plane| {
                    const row_src = data + plane_offs[plane] + y * width * bytes_per_sample;
                    const src_row = if (plane_row_buf) |rb| blk: {
                        _ = c.memcpy(rb, row_src, width * bytes_per_sample);
                        tiffApplyPredictor(rb, width, 1, 1, bytes_per_sample, le);
                        break :blk rb;
                    } else row_src;
                    for (0..width) |x| {
                        const src = src_row + x * bytes_per_sample;
                        tiffWritePixel(tiff_row.? + x * 4, src, spp, 1, plane, bytes_per_sample, le, photometric, &colormap, ncolormap, extra_kind);
                    }
                }
                applyColorXformRow(tiff_row.?, width, &tiff_xf);
                tiff_box.?.feedRow(y0 + y, tiff_row.?);
            }
        }
        tiff_box.?.finish();
        return OK;
    }
    if (stream and planar == 2 and spp > 1) {
        var plane_bufs: [8]Buf = @splat(.{});
        defer for (0..8) |pi| plane_bufs[pi].deinit();
        const block_rows_cap = @max(@as(usize, 1), (64 * 1024 * 1024) / @max(width * 4, 1));
        var band: ?[*]u8 = null;
        var band_cap_rows: usize = 0;
        defer freePtr(band);
        for (0..strips_per_plane) |strip| {
            const y0 = strip * rows_per_strip;
            const rows = @min(rows_per_strip, height - y0);
            const expected = width * rows * bytes_per_sample;
            if (expected * planes <= 32 * 1024 * 1024) {
                for (0..planes) |plane| {
                    const idx = plane * strips_per_plane + strip;
                    plane_bufs[plane].len = 0;
                    const off: usize = strip_offs[idx];
                    const cnt: usize = strip_counts[idx];
                    if (off + cnt > len) return ERR_PARSE;
                    const rc = tiffDecompress(data + off, cnt, compression, expected, &plane_bufs[plane]);
                    if (rc != OK) return rc;
                    if (predictor == 2) tiffApplyPredictor(plane_bufs[plane].ptr.?, width, rows, 1, bytes_per_sample, le);
                }
                for (0..rows) |y| {
                    _ = c.memset(tiff_row.?, 0, width * 4);
                    for (0..planes) |plane| {
                        for (0..width) |x| {
                            const src = plane_bufs[plane].ptr.? + (y * width + x) * bytes_per_sample;
                            tiffWritePixel(tiff_row.? + x * 4, src, spp, 1, plane, bytes_per_sample, le, photometric, &colormap, ncolormap, extra_kind);
                        }
                    }
                    applyColorXformRow(tiff_row.?, width, &tiff_xf);
                    tiff_box.?.feedRow(y0 + y, tiff_row.?);
                }
                continue;
            }
            const block_rows = if (width * rows * 4 <= 64 * 1024 * 1024) rows else @min(rows, block_rows_cap);
            if (band == null or band_cap_rows < block_rows) {
                freePtr(band);
                band = allocBytes(width * block_rows * 4) orelse return ERR_OOM;
                band_cap_rows = block_rows;
            }
            const plane_row_bytes = width * bytes_per_sample;
            const plane_row_buf = allocBytes(plane_row_bytes) orelse return ERR_OOM;
            defer freePtr(plane_row_buf);
            var by: usize = 0;
            while (by < rows) : (by += block_rows) {
                const brows = @min(block_rows, rows - by);
                _ = c.memset(band.?, 0, width * brows * 4);
                for (0..planes) |plane| {
                    const idx = plane * strips_per_plane + strip;
                    const off: usize = strip_offs[idx];
                    const cnt: usize = strip_counts[idx];
                    if (off + cnt > len) return ERR_PARSE;
                    var asm_state = TiffPlaneBandAsm{
                        .row_buf = plane_row_buf,
                        .row_bytes = plane_row_bytes,
                        .width = width,
                        .spp = spp,
                        .plane = plane,
                        .bps_bytes = bytes_per_sample,
                        .le = le,
                        .photometric = photometric,
                        .colormap = &colormap,
                        .ncolormap = ncolormap,
                        .extra_kind = extra_kind,
                        .predictor = predictor,
                        .band = band.?,
                        .band_y0 = by,
                        .band_rows = brows,
                        .rows = rows,
                    };
                    const rc = tiffDecompressSink(data + off, cnt, compression, expected, .{ .ctx = &asm_state, .emit = TiffPlaneBandAsm.emit });
                    if (rc != OK) return rc;
                    if (asm_state.y < @min(rows, by + brows)) return ERR_PARSE;
                }
                for (0..brows) |y| {
                    applyColorXformRow(band.? + y * width * 4, width, &tiff_xf);
                    tiff_box.?.feedRow(y0 + by + y, band.? + y * width * 4);
                }
            }
        }
        tiff_box.?.finish();
        return OK;
    }
    var si: usize = 0;
    for (0..planes) |plane| {
        for (0..strips_per_plane) |strip| {
            const y0 = strip * rows_per_strip;
            const rows = @min(rows_per_strip, height - y0);
            const expected = if (photometric == 6) tiffYcbcrBytes(width, rows, ycbcr_hsub, ycbcr_vsub) else width * rows * spp_strip * bytes_per_sample;
            raw.len = 0;
            const off: usize = strip_offs[si];
            const cnt: usize = strip_counts[si];
            si += 1;
            if (off + cnt > len) return ERR_PARSE;
            const direct = compression == 1 and predictor != 2;
            if (direct and cnt < expected) return ERR_PARSE;
            if (planes == 1 and photometric == 6 and compression != 1 and expected > 16 * 1024 * 1024) {
                const groups_x = (width + ycbcr_hsub - 1) / ycbcr_hsub;
                const group_row_bytes = groups_x * (ycbcr_hsub * ycbcr_vsub + 2);
                const row_buf = allocBytes(group_row_bytes) orelse return ERR_OOM;
                defer freePtr(row_buf);
                var asm_state = TiffYcbcrAsm{
                    .row_buf = row_buf,
                    .group_row_bytes = group_row_bytes,
                    .width = width,
                    .rows = rows,
                    .hsub = ycbcr_hsub,
                    .vsub = ycbcr_vsub,
                    .stream = stream,
                    .tiff_row = tiff_row,
                    .pixels = pixels,
                    .y0 = y0,
                    .box = if (tiff_box) |*b| b else null,
                    .xf = &tiff_xf,
                };
                const rc = tiffDecompressSink(data + off, cnt, compression, expected, .{ .ctx = &asm_state, .emit = TiffYcbcrAsm.emit });
                if (rc != OK) return rc;
                if (asm_state.gy != (rows + ycbcr_vsub - 1) / ycbcr_vsub) return ERR_PARSE;
                continue;
            }
            if (planes == 1 and photometric != 6 and compression != 1 and expected > 16 * 1024 * 1024) {
                const row_bytes = width * spp_strip * bytes_per_sample;
                const row_buf = allocBytes(row_bytes) orelse return ERR_OOM;
                defer freePtr(row_buf);
                var asm_state = TiffRowAsm{
                    .row_buf = row_buf,
                    .row_bytes = row_bytes,
                    .width = width,
                    .spp = spp_strip,
                    .bps_bytes = bytes_per_sample,
                    .le = le,
                    .photometric = photometric,
                    .colormap = &colormap,
                    .ncolormap = ncolormap,
                    .extra_kind = extra_kind,
                    .predictor = predictor,
                    .stream = stream,
                    .tiff_row = tiff_row,
                    .pixels = pixels,
                    .y0 = y0,
                    .rows = rows,
                    .box = if (tiff_box) |*b| b else null,
                    .xf = &tiff_xf,
                };
                const rc = tiffDecompressSink(data + off, cnt, compression, expected, .{ .ctx = &asm_state, .emit = TiffRowAsm.emit });
                if (rc != OK) return rc;
                if (asm_state.y != rows) return ERR_PARSE;
                continue;
            }
            if (!direct) {
                const rc = tiffDecompress(data + off, cnt, compression, expected, &raw);
                if (rc != OK) return rc;
            }
            const strip_src = if (direct) data + off else raw.ptr.?;
            if (photometric == 6) {
                if (stream) {
                    const groups_x = (width + ycbcr_hsub - 1) / ycbcr_hsub;
                    const group_bytes = ycbcr_hsub * ycbcr_vsub + 2;
                    var gy: usize = 0;
                    while (gy * ycbcr_vsub < rows) : (gy += 1) {
                        const chunk_rows = @min(ycbcr_vsub, rows - gy * ycbcr_vsub);
                        var sub_y: usize = 0;
                        while (sub_y < chunk_rows) : (sub_y += 64) {
                            const sub_rows = @min(@as(usize, 64), chunk_rows - sub_y);
                            tiffYcbcrRowsToRgba(strip_src + gy * groups_x * group_bytes, width, chunk_rows, ycbcr_hsub, ycbcr_vsub, tiff_row.?, sub_y, sub_rows);
                            for (0..sub_rows) |y| {
                                applyColorXformRow(tiff_row.? + y * width * 4, width, &tiff_xf);
                                tiff_box.?.feedRow(y0 + gy * ycbcr_vsub + sub_y + y, tiff_row.? + y * width * 4);
                            }
                        }
                    }
                } else {
                    tiffYcbcrToRgba(strip_src, width, rows, ycbcr_hsub, ycbcr_vsub, pixels, width, y0);
                }
                continue;
            }
            if (predictor == 2) tiffApplyPredictor(raw.ptr.?, width, rows, spp_strip, bytes_per_sample, le);
            for (0..rows) |y| {
                for (0..width) |x| {
                    const src = strip_src + (y * width + x) * spp_strip * bytes_per_sample;
                    const dst = if (stream) tiff_row.? + x * 4 else pixels + ((y0 + y) * width + x) * 4;
                    tiffWritePixel(dst, src, spp, spp_strip, plane, bytes_per_sample, le, photometric, &colormap, ncolormap, extra_kind);
                }
                if (stream) {
                    applyColorXformRow(tiff_row.?, width, &tiff_xf);
                    tiff_box.?.feedRow(y0 + y, tiff_row.?);
                }
            }
        }
    }
    if (stream) tiff_box.?.finish();
    return OK;
}

fn decodeTiffPage(data: [*]const u8, len: usize, le: bool, ifd_off: usize, out_pixels: *?[*]u8, out_w: *usize, out_h: *usize, out_orient: *usize, out_next: *usize, out_icc_off: *usize, out_icc_len: *usize, opts: DecodeOpts) c_int {
    out_pixels.* = null;
    out_w.* = 0;
    out_h.* = 0;
    out_orient.* = 1;
    out_next.* = 0;
    out_icc_off.* = 0;
    out_icc_len.* = 0;
    const rc = decodeTiffPageInner(data, len, le, ifd_off, out_pixels, out_w, out_h, out_orient, out_next, out_icc_off, out_icc_len, opts);
    if (rc != OK) {
        freePtr(out_pixels.*);
        out_pixels.* = null;
    }
    return rc;
}
fn tiffHeader(data: [*]const u8, len: usize, le_out: *bool, ifd_out: *usize) c_int {
    if (len < 8) return ERR_PARSE;
    const le = data[0] == 'I' and data[1] == 'I';
    const be = data[0] == 'M' and data[1] == 'M';
    if (!le and !be) return ERR_PARSE;
    if (tiffRd16(data, 2, le) != 42) return ERR_UNSUPPORTED;
    le_out.* = le;
    ifd_out.* = tiffRd32(data, 4, le);
    return OK;
}
fn decodeTiff(data: [*]const u8, len: usize, out: *Image, opts: DecodeOpts) c_int {
    var le = false;
    var ifd_off: usize = 0;
    const hrc = tiffHeader(data, len, &le, &ifd_off);
    if (hrc != OK) return hrc;
    var offsets: [4096]usize = undefined;
    var seen_hash: [8192]u32 = @splat(0);
    var npages: usize = 0;
    var cur = ifd_off;
    while (cur != 0) {
        if (npages >= MAX_FRAMES) return ERR_INVALID;
        {
            var slot = (cur *% 2654435761) >> 19 & 8191;
            while (seen_hash[slot] != 0) {
                if (seen_hash[slot] == @as(u32, @truncate(cur + 1))) return ERR_PARSE;
                slot = (slot + 1) & 8191;
            }
            seen_hash[slot] = @truncate(cur + 1);
        }
        if (cur + 2 > len) return ERR_PARSE;
        const ntags: usize = tiffRd16(data, cur, le);
        if (ntags > 512 or cur + 2 + ntags * 12 + 4 > len) return ERR_PARSE;
        offsets[npages] = cur;
        npages += 1;
        cur = tiffRd32(data, cur + 2 + ntags * 12, le);
    }
    if (npages == 0) return ERR_PARSE;
    if (imageInit(out, 10, 0, 0, npages) != OK) return ERR_OOM;
    var total_pixels: usize = 0;
    for (0..npages) |pi| {
        var pixels: ?[*]u8 = null;
        var pw: usize = 0;
        var ph: usize = 0;
        var orient: usize = 1;
        var next: usize = 0;
        var page_icc_off: usize = 0;
        var page_icc_len: usize = 0;
        const rc = decodeTiffPage(data, len, le, offsets[pi], &pixels, &pw, &ph, &orient, &next, &page_icc_off, &page_icc_len, opts);
        if (rc != OK) {
            imageFreeRaw(out);
            return rc;
        }
        const f = &out.frames.?[pi];
        f.pixels = pixels;
        f.width = @intCast(pw);
        f.height = @intCast(ph);
        f.rect_x = 0;
        f.rect_y = 0;
        f.rect_width = @intCast(pw);
        f.rect_height = @intCast(ph);
        f.delay_ms = 0;
        f.disposal = 0;
        if (page_icc_len > 0 and pixels != null) {
            var xf = ColorXform{};
            if (colorFromIcc(&xf, data + page_icc_off, page_icc_len)) applyColorXformRow(pixels.?, pw * ph, &xf);
        }
        if (!downscaleFrameInPlace(f, opts)) {
            imageFreeRaw(out);
            return ERR_OOM;
        }
        total_pixels += @as(usize, @intCast(f.width)) * @as(usize, @intCast(f.height));
        if (total_pixels > MAX_TOTAL_PIXELS) {
            imageFreeRaw(out);
            return ERR_INVALID;
        }
        const orc = applyOrientationFrame(f, orient);
        if (orc != OK) {
            imageFreeRaw(out);
            return orc;
        }
        if (pi == 0) {
            out.width = f.width;
            out.height = f.height;
        }
    }
    return OK;
}
fn tiffProbe(data: [*]const u8, len: usize, out_w: *usize, out_h: *usize, out_frames: *usize, out_orient: *usize) c_int {
    var le = false;
    var cur: usize = 0;
    const hrc = tiffHeader(data, len, &le, &cur);
    if (hrc != OK) return hrc;
    var frames: usize = 0;
    var seen_hash: [8192]u32 = @splat(0);
    while (cur != 0) {
        if (frames >= MAX_FRAMES) return ERR_INVALID;
        {
            var slot = (cur *% 2654435761) >> 19 & 8191;
            while (seen_hash[slot] != 0) {
                if (seen_hash[slot] == @as(u32, @truncate(cur + 1))) return ERR_PARSE;
                slot = (slot + 1) & 8191;
            }
            seen_hash[slot] = @truncate(cur + 1);
        }
        if (cur + 2 > len) return ERR_PARSE;
        const ntags: usize = tiffRd16(data, cur, le);
        if (ntags > 512 or cur + 2 + ntags * 12 + 4 > len) return ERR_PARSE;
        if (frames == 0) {
            for (0..ntags) |i| {
                const off = cur + 2 + i * 12;
                const t = TiffTag{ .tag = tiffRd16(data, off, le), .typ = tiffRd16(data, off + 2, le), .count = tiffRd32(data, off + 4, le), .val_off = off + 8 };
                var vals: [1]u32 = undefined;
                switch (t.tag) {
                    256 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                        out_w.* = vals[0];
                    },
                    257 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1) {
                        out_h.* = vals[0];
                    },
                    274 => if (tiffTagValues(data, len, le, t, &vals, 1) == 1 and vals[0] >= 1 and vals[0] <= 8) {
                        out_orient.* = vals[0];
                    },
                    else => {},
                }
            }
        }
        frames += 1;
        cur = tiffRd32(data, cur + 2 + ntags * 12, le);
    }
    if (frames == 0) return ERR_PARSE;
    out_frames.* = frames;
    return OK;
}
fn tiffYcbcrBytes(w: usize, h: usize, hsub: usize, vsub: usize) usize {
    const groups_x = (w + hsub - 1) / hsub;
    const groups_y = (h + vsub - 1) / vsub;
    return groups_x * groups_y * (hsub * vsub + 2);
}
fn tiffYcbcrToRgba(src: [*]const u8, w: usize, h: usize, hsub: usize, vsub: usize, pixels: [*]u8, full_w: usize, y0: usize) void {
    const groups_x = (w + hsub - 1) / hsub;
    const groups_y = (h + vsub - 1) / vsub;
    const group_bytes = hsub * vsub + 2;
    for (0..groups_y) |gy| {
        for (0..groups_x) |gx| {
            const g = src + (gy * groups_x + gx) * group_bytes;
            const cb: f64 = (@as(f64, @floatFromInt(g[hsub * vsub])) - 128.0) * 255.0 / 224.0;
            const cr: f64 = (@as(f64, @floatFromInt(g[hsub * vsub + 1])) - 128.0) * 255.0 / 224.0;
            for (0..vsub) |dy| {
                const y = gy * vsub + dy;
                if (y >= h) break;
                for (0..hsub) |dx| {
                    const x = gx * hsub + dx;
                    if (x >= w) break;
                    const yy: f64 = (@as(f64, @floatFromInt(g[dy * hsub + dx])) - 16.0) * 255.0 / 219.0;
                    const dst = pixels + ((y0 + y) * full_w + x) * 4;
                    dst[0] = clampByteF(yy + 1.402 * cr);
                    dst[1] = clampByteF(yy - 0.344136 * cb - 0.714136 * cr);
                    dst[2] = clampByteF(yy + 1.772 * cb);
                    dst[3] = 255;
                }
            }
        }
    }
}
fn tiffYcbcrRowsToRgba(src: [*]const u8, w: usize, total_rows: usize, hsub: usize, vsub: usize, dst: [*]u8, y_start: usize, y_count: usize) void {
    const groups_x = (w + hsub - 1) / hsub;
    const group_bytes = hsub * vsub + 2;
    const y_end = @min(total_rows, y_start + y_count);
    var y = y_start;
    while (y < y_end) : (y += 1) {
        const gy = y / vsub;
        const dy = y % vsub;
        for (0..groups_x) |gx| {
            const g = src + (gy * groups_x + gx) * group_bytes;
            const cb: f64 = (@as(f64, @floatFromInt(g[hsub * vsub])) - 128.0) * 255.0 / 224.0;
            const cr: f64 = (@as(f64, @floatFromInt(g[hsub * vsub + 1])) - 128.0) * 255.0 / 224.0;
            for (0..hsub) |dx| {
                const x = gx * hsub + dx;
                if (x >= w) break;
                const yy: f64 = (@as(f64, @floatFromInt(g[dy * hsub + dx])) - 16.0) * 255.0 / 219.0;
                const dp = dst + ((y - y_start) * w + x) * 4;
                dp[0] = clampByteF(yy + 1.402 * cr);
                dp[1] = clampByteF(yy - 0.344136 * cb - 0.714136 * cr);
                dp[2] = clampByteF(yy + 1.772 * cb);
                dp[3] = 255;
            }
        }
    }
}
fn tiffYcbcrTileToRgba(src: [*]const u8, tile_w: usize, tile_h: usize, hsub: usize, vsub: usize, dst: [*]u8, dst_stride: usize, dst_x: usize, dst_y_base: usize, tile_y0: usize, clip_x1: usize, tile_y1: usize, global_y0: usize, height: usize) void {
    const groups_x = (tile_w + hsub - 1) / hsub;
    const group_bytes = hsub * vsub + 2;
    var y = tile_y0;
    while (y < @min(tile_y1, tile_h)) : (y += 1) {
        if (global_y0 + (y - tile_y0) >= height) break;
        const gy = y / vsub;
        const dy = y % vsub;
        for (0..groups_x) |gx| {
            const g = src + (gy * groups_x + gx) * group_bytes;
            const cb: f64 = (@as(f64, @floatFromInt(g[hsub * vsub])) - 128.0) * 255.0 / 224.0;
            const cr: f64 = (@as(f64, @floatFromInt(g[hsub * vsub + 1])) - 128.0) * 255.0 / 224.0;
            for (0..hsub) |dx| {
                const x = gx * hsub + dx;
                if (x >= tile_w or dst_x + x >= clip_x1) break;
                const yy: f64 = (@as(f64, @floatFromInt(g[dy * hsub + dx])) - 16.0) * 255.0 / 219.0;
                const dp = dst + ((dst_y_base + (y - tile_y0)) * dst_stride + dst_x + x) * 4;
                dp[0] = clampByteF(yy + 1.402 * cr);
                dp[1] = clampByteF(yy - 0.344136 * cb - 0.714136 * cr);
                dp[2] = clampByteF(yy + 1.772 * cb);
                dp[3] = 255;
            }
        }
    }
}
fn clampByteF(v: f64) u8 {
    if (!(v > 0)) return 0;
    if (v >= 255) return 255;
    return @intFromFloat(v + 0.5);
}
fn tiffSample(src: [*]const u8, idx: usize, bps_bytes: usize, le: bool) u8 {
    if (bps_bytes == 1) return src[idx];
    const v = if (le) rd16le(src + idx * 2) else rd16be(src + idx * 2);
    return @truncate(v >> 8);
}
fn tiffUnpremultiply(dst: [*]u8) void {
    const a: u32 = dst[3];
    if (a == 0) {
        dst[0] = 0;
        dst[1] = 0;
        dst[2] = 0;
        return;
    }
    if (a == 255) return;
    for (0..3) |ch| {
        const v = (@as(u32, dst[ch]) * 255 + a / 2) / a;
        dst[ch] = if (v > 255) 255 else @intCast(v);
    }
}
fn tiffCmykToRgb(dst: [*]u8, cv: u8, mv: u8, yv: u8, kv: u8) void {
    dst[0] = @intCast((@as(u32, cv) * @as(u32, kv) + 127) / 255);
    dst[1] = @intCast((@as(u32, mv) * @as(u32, kv) + 127) / 255);
    dst[2] = @intCast((@as(u32, yv) * @as(u32, kv) + 127) / 255);
}
fn tiffLabToRgb(dst: [*]u8, l8: u8, a8: u8, b8: u8, signed_ab: bool) void {
    const lstar = @as(f64, @floatFromInt(l8)) * 100.0 / 255.0;
    const astar = @as(f64, @floatFromInt(if (signed_ab) @as(i32, @as(i8, @bitCast(a8))) else @as(i32, a8) - 128));
    const bstar = @as(f64, @floatFromInt(if (signed_ab) @as(i32, @as(i8, @bitCast(b8))) else @as(i32, b8) - 128));
    const fy = (lstar + 16.0) / 116.0;
    const fx = fy + astar / 500.0;
    const fz = fy - bstar / 200.0;
    const inv = struct {
        fn f(t: f64) f64 {
            const d: f64 = 6.0 / 29.0;
            return if (t > d) t * t * t else 3 * d * d * (t - 16.0 / 116.0);
        }
    }.f;
    const xyz = [3]f64{ d50_xyz[0] * inv(fx), d50_xyz[1] * inv(fy), d50_xyz[2] * inv(fz) };
    const m = matMul3(xyzD65ToSrgbLinear(), bradfordAdapt(d50_xyz, d65_xyz));
    for (0..3) |ch| {
        const lin = m[ch * 3] * xyz[0] + m[ch * 3 + 1] * xyz[1] + m[ch * 3 + 2] * xyz[2];
        dst[ch] = clampByteF(srgbEncodeF(@max(lin, 0)) * 255.0);
    }
}
fn tiffColorSamples(photometric: u32, spp: usize) usize {
    return switch (photometric) {
        0, 1, 3, 4 => 1,
        2, 6, 8, 9, 10 => 3,
        5 => 4,
        else => spp,
    };
}
fn tiffWritePixel(dst: [*]u8, src: [*]const u8, spp: usize, spp_src: usize, plane: usize, bps_bytes: usize, le: bool, photometric: u32, colormap: [*]const u32, ncolormap: usize, extra_kind: i32) void {
    const color_n = tiffColorSamples(photometric, spp);
    if (spp_src == 1 and plane > 0) {
        const v = tiffSample(src, 0, bps_bytes, le);
        if (plane < color_n) {
            if (photometric == 5 and plane == 3) {
                tiffCmykToRgb(dst, dst[0], dst[1], dst[2], v);
            } else if ((photometric == 8 or photometric == 9 or photometric == 10) and plane == 2) {
                tiffLabToRgb(dst, dst[0], dst[1], v, photometric != 9);
            } else if (plane < 3) {
                dst[plane] = v;
            }
            return;
        }
        if (plane == color_n) {
            if (extra_kind == 0) {
                dst[3] = 255;
            } else {
                dst[3] = v;
                if (extra_kind == 1) tiffUnpremultiply(dst);
            }
        }
        return;
    }
    if (photometric == 3 and ncolormap >= 3) {
        const idx: usize = tiffSample(src, 0, bps_bytes, le);
        const n = ncolormap / 3;
        if (idx < n) {
            dst[0] = @truncate(colormap[idx] >> 8);
            dst[1] = @truncate(colormap[n + idx] >> 8);
            dst[2] = @truncate(colormap[2 * n + idx] >> 8);
        } else {
            dst[0] = 0;
            dst[1] = 0;
            dst[2] = 0;
        }
        dst[3] = if (spp > 1 and spp_src > 1 and extra_kind != 0) tiffSample(src, 1, bps_bytes, le) else 255;
        if (extra_kind == 1 and spp > 1 and spp_src > 1) tiffUnpremultiply(dst);
        return;
    }
    if (photometric == 5 and spp_src >= 4) {
        tiffCmykToRgb(dst, tiffSample(src, 0, bps_bytes, le), tiffSample(src, 1, bps_bytes, le), tiffSample(src, 2, bps_bytes, le), tiffSample(src, 3, bps_bytes, le));
        dst[3] = if (spp > 4 and spp_src > 4 and extra_kind != 0) tiffSample(src, 4, bps_bytes, le) else 255;
        if (extra_kind == 1 and spp > 4 and spp_src > 4) tiffUnpremultiply(dst);
        return;
    }
    if ((photometric == 8 or photometric == 9 or photometric == 10) and spp_src >= 3) {
        tiffLabToRgb(dst, tiffSample(src, 0, bps_bytes, le), tiffSample(src, 1, bps_bytes, le), tiffSample(src, 2, bps_bytes, le), photometric != 9);
        dst[3] = if (spp > 3 and spp_src > 3 and extra_kind != 0) tiffSample(src, 3, bps_bytes, le) else 255;
        if (extra_kind == 1 and spp > 3 and spp_src > 3) tiffUnpremultiply(dst);
        return;
    }
    if (color_n == 1) {
        var v = tiffSample(src, 0, bps_bytes, le);
        if (photometric == 0) v = 255 - v;
        dst[0] = v;
        dst[1] = v;
        dst[2] = v;
        dst[3] = if (spp > 1 and spp_src > 1 and extra_kind != 0) tiffSample(src, 1, bps_bytes, le) else 255;
        if (extra_kind == 1 and spp > 1 and spp_src > 1) tiffUnpremultiply(dst);
        return;
    }
    dst[0] = tiffSample(src, 0, bps_bytes, le);
    dst[1] = if (spp_src > 1) tiffSample(src, 1, bps_bytes, le) else dst[0];
    dst[2] = if (spp_src > 2) tiffSample(src, 2, bps_bytes, le) else dst[0];
    dst[3] = if (spp > 3 and spp_src > 3 and extra_kind != 0) tiffSample(src, 3, bps_bytes, le) else 255;
    if (extra_kind == 1 and spp > 3 and spp_src > 3) tiffUnpremultiply(dst);
}
fn tiffApplyPredictor(buf: [*]u8, w: usize, h: usize, spp_src: usize, bps_bytes: usize, le: bool) void {
    const row_samples = w * spp_src;
    for (0..h) |y| {
        const row = buf + y * row_samples * bps_bytes;
        var i: usize = spp_src;
        while (i < row_samples) : (i += 1) {
            if (bps_bytes == 1) {
                row[i] +%= row[i - spp_src];
            } else {
                const cur = if (le) rd16le(row + i * 2) else rd16be(row + i * 2);
                const prev = if (le) rd16le(row + (i - spp_src) * 2) else rd16be(row + (i - spp_src) * 2);
                const v = cur +% prev;
                if (le) {
                    row[i * 2] = @truncate(v);
                    row[i * 2 + 1] = @truncate(v >> 8);
                } else {
                    row[i * 2] = @truncate(v >> 8);
                    row[i * 2 + 1] = @truncate(v);
                }
            }
        }
    }
}

fn decodeIco(data: [*]const u8, len: usize, out: *Image, opts: DecodeOpts) c_int {
    if (len < 6 or rd16le(data) != 0) return ERR_PARSE;
    const kind = rd16le(data + 2);
    if (kind != 1 and kind != 2) return ERR_PARSE;
    const count: usize = rd16le(data + 4);
    if (count == 0 or count > 256 or 6 + count * 16 > len) return ERR_PARSE;
    var best: usize = 0;
    var best_score: i64 = -1;
    for (0..count) |i| {
        const e = data + 6 + i * 16;
        const ew: usize = if (e[0] == 0) 256 else e[0];
        const eh: usize = if (e[1] == 0) 256 else e[1];
        const bpp: usize = rd16le(e + 6);
        const area: i64 = @intCast(ew * eh * 64 + bpp);
        const adequate = (opts.max_w == 0 or ew >= opts.max_w) and (opts.max_h == 0 or eh >= opts.max_h);
        const score: i64 = if ((opts.max_w > 0 or opts.max_h > 0) and adequate) 1000000000 - area else area;
        if (score > best_score) {
            best_score = score;
            best = i;
        }
    }
    const e = data + 6 + best * 16;
    const img_len: usize = rd32le(e + 8);
    const img_off: usize = rd32le(e + 12);
    if (img_off >= len or img_len == 0 or img_off + img_len > len) return ERR_PARSE;
    const img = data + img_off;
    if (img_len >= 8 and img[0] == 137 and img[1] == 80 and img[2] == 78 and img[3] == 71) {
        const rc = decodePng(img, img_len, out, opts);
        if (rc == OK) out.format = 9;
        return rc;
    }
    if (img_len < 40) return ERR_PARSE;
    const dib_size: usize = rd32le(img);
    if (dib_size < 40 or dib_size > img_len) return ERR_UNSUPPORTED;
    const w_i: i32 = @bitCast(rd32le(img + 4));
    const h2_i: i32 = @bitCast(rd32le(img + 8));
    const bpp: u16 = rd16le(img + 14);
    const colors_used: u32 = rd32le(img + 32);
    if (w_i <= 0 or h2_i <= 0 or @mod(h2_i, 2) != 0) return ERR_PARSE;
    const w: usize = @intCast(w_i);
    const h: usize = @intCast(@divTrunc(h2_i, 2));
    if (!validDims(w, h)) return ERR_INVALID;
    var palette_len: usize = 0;
    if (bpp <= 8) palette_len = if (colors_used != 0) colors_used else @as(usize, 1) << @intCast(bpp);
    const xor_off = dib_size + palette_len * 4;
    const xor_stride = ((w * bpp + 31) / 32) * 4;
    const and_off = xor_off + xor_stride * h;
    const and_stride = ((w + 31) / 32) * 4;
    if (and_off > img_len) return ERR_PARSE;
    const mask: ?[*]const u8 = if (and_off + and_stride * h <= img_len) img + and_off else null;
    const rc = decodeBmpCore(img, img_len, out, opts, 0, xor_off, h, mask, and_stride);
    if (rc != OK) return rc;
    out.format = 9;
    out.width = out.frames.?[0].width;
    out.height = out.frames.?[0].height;
    return OK;
}
fn bmpLinkProfile(xf: *ColorXform, name: [*]const u8, name_len: usize) void {
    var start: usize = 0;
    var end: usize = 0;
    while (end < name_len and name[end] != 0) : (end += 1) {
        if (name[end] == '\\' or name[end] == '/') start = end + 1;
    }
    const matchName = struct {
        fn f(nm: [*]const u8, lo: usize, hi: usize, needle: []const u8) bool {
            if (needle.len == 0 or hi - lo < needle.len) return false;
            var i = lo;
            while (i + needle.len <= hi) : (i += 1) {
                if (i > lo) {
                    const prev = nm[i - 1];
                    if ((prev >= 'a' and prev <= 'z') or (prev >= '0' and prev <= '9')) continue;
                    if (prev >= 'A' and prev <= 'Z') {
                        const first = nm[i];
                        if (first >= 'a' and first <= 'z') continue;
                    }
                }
                var j: usize = 0;
                while (j < needle.len) : (j += 1) {
                    var ch = nm[i + j];
                    if (ch >= 'A' and ch <= 'Z') ch += 32;
                    if (ch != needle[j]) break;
                }
                if (j != needle.len) continue;
                if (i + needle.len < hi) {
                    const next = nm[i + needle.len];
                    const last = needle[needle.len - 1];
                    if (next >= 'a' and next <= 'z' and ((last >= 'a' and last <= 'z') or (last >= '0' and last <= '9'))) continue;
                    if (next >= '0' and next <= '9' and last >= '0' and last <= '9') continue;
                }
                return true;
            }
            return false;
        }
    }.f;
    const H = struct {
        nm: [*]const u8,
        lo: usize,
        hi: usize,
        fn has(self: @This(), needle: []const u8) bool {
            return matchName(self.nm, self.lo, self.hi, needle);
        }
    }{ .nm = name, .lo = start, .hi = end };
    var gamma: f64 = 0;
    var ok = false;
    if (H.has("adobe")) {
        ok = colorFromPrimaries(xf, .{ 0.3127, 0.3290 }, .{ 0.6400, 0.3300 }, .{ 0.2100, 0.7100 }, .{ 0.1500, 0.0600 });
        gamma = 2.2;
    } else if (H.has("prophoto") or H.has("romm")) {
        ok = colorFromPrimaries(xf, .{ 0.3457, 0.3585 }, .{ 0.7347, 0.2653 }, .{ 0.1596, 0.8404 }, .{ 0.0366, 0.0001 });
        gamma = 1.8;
    } else if (H.has("aces")) {
        ok = colorFromPrimaries(xf, .{ 0.32168, 0.33767 }, .{ 0.7347, 0.2653 }, .{ 0.0, 1.0 }, .{ 0.0001, -0.077 });
        gamma = 1.0;
    } else if (H.has("rec2020") or H.has("bt2020") or H.has("rec.2020") or H.has("bt.2020")) {
        ok = colorFromPrimaries(xf, .{ 0.3127, 0.3290 }, .{ 0.708, 0.292 }, .{ 0.170, 0.797 }, .{ 0.131, 0.046 });
        gamma = 2.2;
    } else if (H.has("display p3") or H.has("display-p3") or H.has("displayp3") or H.has("dci-p3") or H.has("dci p3")) {
        ok = colorFromPrimaries(xf, .{ 0.3127, 0.3290 }, .{ 0.680, 0.320 }, .{ 0.265, 0.690 }, .{ 0.150, 0.060 });
    } else if (H.has("ecirgb") or H.has("lstar")) {
        ok = colorFromPrimaries(xf, .{ 0.3457, 0.3585 }, .{ 0.670, 0.330 }, .{ 0.210, 0.710 }, .{ 0.140, 0.080 });
        gamma = 1.0 / 0.42;
    } else if (H.has("colormatch")) {
        ok = colorFromPrimaries(xf, .{ 0.3457, 0.3585 }, .{ 0.630, 0.340 }, .{ 0.295, 0.605 }, .{ 0.150, 0.075 });
        gamma = 1.8;
    } else if (H.has("apple") or H.has("generic rgb")) {
        ok = colorFromPrimaries(xf, .{ 0.3127, 0.3290 }, .{ 0.625, 0.340 }, .{ 0.280, 0.595 }, .{ 0.155, 0.070 });
        gamma = 1.8;
    } else if (H.has("widegamut") or (H.has("wide") and H.has("gamut"))) {
        ok = colorFromPrimaries(xf, .{ 0.3457, 0.3585 }, .{ 0.735, 0.265 }, .{ 0.115, 0.826 }, .{ 0.157, 0.018 });
        gamma = 2.2;
    } else if (H.has("ntsc") or H.has("smpte-c") or H.has("smpte c")) {
        ok = colorFromPrimaries(xf, .{ 0.310, 0.316 }, .{ 0.630, 0.340 }, .{ 0.310, 0.595 }, .{ 0.155, 0.070 });
        gamma = 2.2;
    } else if (H.has("pal/secam") or H.has("pal ") or H.has("ebu") or H.has("secam")) {
        ok = colorFromPrimaries(xf, .{ 0.3127, 0.3290 }, .{ 0.640, 0.330 }, .{ 0.290, 0.600 }, .{ 0.150, 0.060 });
        gamma = 2.2;
    } else if (H.has("rec709") or H.has("bt709") or H.has("rec.709") or H.has("bt.709")) {
        ok = colorFromPrimaries(xf, .{ 0.3127, 0.3290 }, .{ 0.640, 0.330 }, .{ 0.300, 0.600 }, .{ 0.150, 0.060 });
        gamma = 2.2;
    } else if (H.has("srgb")) {
        return;
    }
    if (!ok) {
        xf.* = ColorXform{};
        return;
    }
    for (0..3) |ch| {
        for (0..256) |i| {
            const v = @as(f64, @floatFromInt(i)) / 255.0;
            xf.lut[ch][i] = @floatCast(if (gamma > 0) powF(v, gamma) else srgbDecodeF(v));
        }
    }
    colorFinalize(xf);
}

fn decodeBmp(data: [*]const u8, len: usize, out: *Image, opts: DecodeOpts) c_int {
    if (len < 26 or data[0] != 'B' or data[1] != 'M') return ERR_PARSE;
    return decodeBmpCore(data, len, out, opts, 14, 0, 0, null, 0);
}
fn decodeBmpCore(data: [*]const u8, len: usize, out: *Image, opts: DecodeOpts, base: usize, data_off_in: usize, height_override: usize, and_mask: ?[*]const u8, and_stride: usize) c_int {
    if (len < base + 12) return ERR_PARSE;
    const data_off: usize = if (data_off_in != 0) data_off_in else rd32le(data + 10);
    const dib_size: usize = rd32le(data + base);
    var w_i: i32 = 0;
    var h_i: i32 = 0;
    var planes: u16 = 1;
    var bpp: u16 = 0;
    var compression: u32 = 0;
    var colors_used: u32 = 0;
    var masks: [4]u32 = @splat(0);
    var palette_entry: usize = 4;
    if (dib_size == 12) {
        w_i = rd16le(data + base + 4);
        h_i = rd16le(data + base + 6);
        planes = rd16le(data + base + 8);
        bpp = rd16le(data + base + 10);
        palette_entry = 3;
    } else if (dib_size >= 40) {
        if (base + dib_size > len) return ERR_PARSE;
        w_i = @bitCast(rd32le(data + base + 4));
        h_i = @bitCast(rd32le(data + base + 8));
        planes = rd16le(data + base + 12);
        bpp = rd16le(data + base + 14);
        compression = rd32le(data + base + 16);
        colors_used = rd32le(data + base + 32);
        if (dib_size >= 56) {
            masks[0] = rd32le(data + base + 40);
            masks[1] = rd32le(data + base + 44);
            masks[2] = rd32le(data + base + 48);
            if (dib_size >= 108) masks[3] = rd32le(data + base + 52);
        }
    } else {
        return ERR_UNSUPPORTED;
    }
    if (planes != 1 or w_i <= 0 or h_i == 0) return ERR_PARSE;
    const top_down = height_override == 0 and h_i < 0;
    const w: usize = @intCast(w_i);
    const h: usize = if (height_override != 0) height_override else if (h_i < 0) @as(usize, 0) -% @as(usize, @intCast(@as(u32, @bitCast(h_i)))) else @intCast(h_i);
    if (!validDims(w, h)) return ERR_INVALID;
    if (compression != 0 and compression != 3) return ERR_UNSUPPORTED;
    if (bpp != 1 and bpp != 4 and bpp != 8 and bpp != 16 and bpp != 24 and bpp != 32) return ERR_UNSUPPORTED;
    if (compression == 3 and bpp != 16 and bpp != 32) return ERR_UNSUPPORTED;
    if (masks[0] == 0 and (bpp == 16 or bpp == 32)) {
        if (compression == 3 and base + 40 + 12 <= len) {
            masks[0] = rd32le(data + base + 40);
            masks[1] = rd32le(data + base + 44);
            masks[2] = rd32le(data + base + 48);
        } else if (bpp == 16) {
            masks = .{ 0x7c00, 0x03e0, 0x001f, 0 };
        } else {
            masks = .{ 0x00ff0000, 0x0000ff00, 0x000000ff, 0xff000000 };
        }
    }
    var palette: [256][4]u8 = @splat(@splat(0));
    var palette_len: usize = 0;
    if (bpp <= 8) {
        palette_len = if (colors_used != 0) colors_used else @as(usize, 1) << @intCast(bpp);
        if (palette_len > 256) return ERR_PARSE;
        const pal_off = base + dib_size;
        if (pal_off + palette_len * palette_entry > len) return ERR_PARSE;
        for (0..palette_len) |i| {
            const p = data + pal_off + i * palette_entry;
            palette[i] = .{ p[2], p[1], p[0], if (palette_entry == 4) p[3] else 255 };
            if (palette[i][3] == 0) palette[i][3] = 255;
        }
    }
    const row_stride = ((w * bpp + 31) / 32) * 4;
    if (data_off > len or data_off + row_stride * h > len) return ERR_PARSE;
    var bmp_xf = ColorXform{};
    if (dib_size >= 124 and (memEq(data + base + 56, "MBED") or memEq(data + base + 56, "LINK"))) {
        const prof_off: usize = rd32le(data + base + 112);
        const prof_len: usize = rd32le(data + base + 116);
        const bmp_intent: u32 = switch (rd32le(data + base + 108)) {
            1 => 2,
            2 => 1,
            4 => 0,
            8 => 3,
            else => icc_intent_setting,
        };
        if (prof_len > 0 and prof_len <= 16777216 and base + prof_off + prof_len <= len) {
            if (memEq(data + base + 56, "MBED")) {
                _ = colorFromIccIntent(&bmp_xf, data + base + prof_off, prof_len, bmp_intent);
            } else {
                bmpLinkProfile(&bmp_xf, data + base + prof_off, prof_len);
            }
        }
    } else if (dib_size >= 108 and rd32le(data + base + 56) == 0) {
        var xyz: [9]f64 = @splat(0);
        var endpoints_ok = true;
        for (0..9) |i| {
            const v: i32 = @bitCast(rd32le(data + base + 60 + i * 4));
            xyz[i] = @as(f64, @floatFromInt(v)) / 1073741824.0;
            if (xyz[i] < 0 or xyz[i] > 4) endpoints_ok = false;
        }
        if (endpoints_ok) {
            var xy: [3][2]f64 = @splat(@splat(0));
            for (0..3) |ch| {
                const sum = xyz[ch * 3] + xyz[ch * 3 + 1] + xyz[ch * 3 + 2];
                if (sum <= 0) endpoints_ok = false else {
                    xy[ch][0] = xyz[ch * 3] / sum;
                    xy[ch][1] = xyz[ch * 3 + 1] / sum;
                }
            }
            if (endpoints_ok and colorFromPrimaries(&bmp_xf, .{ 0.3127, 0.3290 }, xy[0], xy[1], xy[2])) {
                for (0..3) |ch| {
                    const gamma = @as(f64, @floatFromInt(rd32le(data + base + 96 + ch * 4))) / 65536.0;
                    if (gamma > 0.1 and gamma < 10) {
                        for (0..256) |i| bmp_xf.lut[ch][i] = @floatCast(powF(@as(f64, @floatFromInt(i)) / 255.0, gamma));
                    } else {
                        for (0..256) |i| bmp_xf.lut[ch][i] = @floatCast(srgbDecodeF(@as(f64, @floatFromInt(i)) / 255.0));
                    }
                }
                colorFinalize(&bmp_xf);
            } else {
                bmp_xf = ColorXform{};
            }
        }
    }
    var any_alpha = false;
    var all_alpha_zero = false;
    if (and_mask != null) {
        if (bpp <= 8) {
            var used: [256]bool = @splat(false);
            for (0..h) |yy| {
                const row_a = data + data_off + yy * row_stride;
                for (0..w) |xx| {
                    var idx: usize = 0;
                    if (bpp == 8) {
                        idx = row_a[xx];
                    } else if (bpp == 4) {
                        const byte = row_a[xx / 2];
                        idx = if ((xx % 2) == 0) byte >> 4 else byte & 0x0f;
                    } else {
                        idx = (row_a[xx / 8] >> @intCast(7 - (xx % 8))) & 1;
                    }
                    if (idx < palette_len) used[idx] = true;
                }
            }
            for (0..palette_len) |i| {
                if (used[i] and palette[i][3] != 0 and palette[i][3] != 255) any_alpha = true;
            }
        } else if ((bpp == 16 or bpp == 32) and masks[3] != 0) {
            all_alpha_zero = true;
            outer: for (0..h) |yy| {
                const row_a = data + data_off + yy * row_stride;
                for (0..w) |xx| {
                    const v: u32 = if (bpp == 16) rd16le(row_a + xx * 2) else rd32le(row_a + xx * 4);
                    const a = bmpScaleMask(v, masks[3]);
                    if (a != 0) all_alpha_zero = false;
                    if (a != 0 and a != 255) {
                        any_alpha = true;
                        break :outer;
                    }
                }
            }
            if (any_alpha) all_alpha_zero = false;
        }
    }
    const dims = scaledDims(w, h, opts);
    const pixels = singleFrameImage(out, 4, dims[0], dims[1]) orelse return ERR_OOM;
    const bmp_scaled = dims[0] < w or dims[1] < h;
    var bmp_box: ?BoxDown = null;
    defer if (bmp_box) |*b| b.deinit();
    var bmp_row: ?[*]u8 = null;
    defer freePtr(bmp_row);
    if (bmp_scaled) {
        bmp_box = BoxDown.init(w, h, dims[0], dims[1], pixels) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
        bmp_row = allocBytes(w * 4) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
    }
    for (0..h) |y| {
        const src_y = if (top_down) y else h - 1 - y;
        const row = data + data_off + src_y * row_stride;
        for (0..w) |x| {
            const dp = if (bmp_scaled) bmp_row.? + x * 4 else pixels + (y * w + x) * 4;
            switch (bpp) {
                1, 4, 8 => {
                    var idx: usize = 0;
                    if (bpp == 8) {
                        idx = row[x];
                    } else if (bpp == 4) {
                        const byte = row[x / 2];
                        idx = if ((x % 2) == 0) byte >> 4 else byte & 0x0f;
                    } else {
                        const byte = row[x / 8];
                        idx = (byte >> @intCast(7 - (x % 8))) & 1;
                    }
                    if (idx >= palette_len) {
                        dp[0] = 0;
                        dp[1] = 0;
                        dp[2] = 0;
                        dp[3] = 255;
                    } else {
                        dp[0] = palette[idx][0];
                        dp[1] = palette[idx][1];
                        dp[2] = palette[idx][2];
                        dp[3] = palette[idx][3];
                    }
                },
                16 => {
                    const v: u32 = rd16le(row + x * 2);
                    dp[0] = bmpScaleMask(v, masks[0]);
                    dp[1] = bmpScaleMask(v, masks[1]);
                    dp[2] = bmpScaleMask(v, masks[2]);
                    dp[3] = if (masks[3] != 0) bmpScaleMask(v, masks[3]) else 255;
                },
                24 => {
                    dp[0] = row[x * 3 + 2];
                    dp[1] = row[x * 3 + 1];
                    dp[2] = row[x * 3];
                    dp[3] = 255;
                },
                32 => {
                    const v: u32 = rd32le(row + x * 4);
                    dp[0] = bmpScaleMask(v, masks[0]);
                    dp[1] = bmpScaleMask(v, masks[1]);
                    dp[2] = bmpScaleMask(v, masks[2]);
                    dp[3] = if (masks[3] != 0) bmpScaleMask(v, masks[3]) else 255;
                },
                else => {
                    dp[0] = 0;
                    dp[1] = 0;
                    dp[2] = 0;
                    dp[3] = 255;
                },
            }
        }
        if (and_mask != null and !any_alpha) {
            const mrow = and_mask.? + src_y * and_stride;
            for (0..w) |x| {
                const bit = (mrow[x / 8] >> @intCast(7 - (x % 8))) & 1;
                if (bit == 1) {
                    if (bmp_scaled) bmp_row.?[x * 4 + 3] = 0 else pixels[(y * w + x) * 4 + 3] = 0;
                } else if (all_alpha_zero) {
                    if (bmp_scaled) bmp_row.?[x * 4 + 3] = 255 else pixels[(y * w + x) * 4 + 3] = 255;
                }
            }
        }
        if (bmp_scaled) {
            applyColorXformRow(bmp_row.?, w, &bmp_xf);
            bmp_box.?.feedRow(y, bmp_row.?);
        } else {
            applyColorXformRow(pixels + y * w * 4, w, &bmp_xf);
        }
    }
    if (bmp_scaled) bmp_box.?.finish();
    return OK;
}

const PnmScanner = struct {
    data: [*]const u8,
    len: usize,
    pos: usize,
    fn skipWs(self: *PnmScanner) void {
        while (self.pos < self.len) {
            const ch = self.data[self.pos];
            if (ch == '#') {
                while (self.pos < self.len and self.data[self.pos] != '\n') self.pos += 1;
            } else if (ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == 0x0b or ch == 0x0c) {
                self.pos += 1;
            } else break;
        }
    }
    fn readUint(self: *PnmScanner) ?usize {
        self.skipWs();
        if (self.pos >= self.len or self.data[self.pos] < '0' or self.data[self.pos] > '9') return null;
        var v: usize = 0;
        while (self.pos < self.len and self.data[self.pos] >= '0' and self.data[self.pos] <= '9') {
            v = v * 10 + (self.data[self.pos] - '0');
            if (v > 100000000) return null;
            self.pos += 1;
        }
        return v;
    }
};

fn decodePnm(data: [*]const u8, len: usize, out: *Image, opts: DecodeOpts) c_int {
    if (len < 2 or data[0] != 'P') return ERR_PARSE;
    const kind = data[1];
    if (kind == '7') {
        var w: usize = 0;
        var h: usize = 0;
        var depth: usize = 0;
        var maxval: usize = 0;
        var tupl_depth: usize = 0;
        var tupl_bw = false;
        var pos: usize = 2;
        var found_end = false;
        while (pos < len) {
            var line_end = pos;
            while (line_end < len and data[line_end] != '\n') line_end += 1;
            const line = data + pos;
            const line_len = line_end - pos;
            if (line_len >= 6 and memEq(line, "ENDHDR")) {
                pos = if (line_end < len) line_end + 1 else line_end;
                found_end = true;
                break;
            }
            var sc = PnmScanner{ .data = line, .len = line_len, .pos = 0 };
            var word_end: usize = 0;
            while (word_end < line_len and line[word_end] != ' ' and line[word_end] != '\t') word_end += 1;
            sc.pos = word_end;
            const val = sc.readUint() orelse 0;
            if (word_end == 5 and memEq(line, "WIDTH")) w = val;
            if (word_end == 6 and memEq(line, "HEIGHT")) h = val;
            if (word_end == 5 and memEq(line, "DEPTH")) depth = val;
            if (word_end == 6 and memEq(line, "MAXVAL")) maxval = val;
            if (word_end == 8 and memEq(line, "TUPLTYPE")) {
                var vstart = word_end;
                while (vstart < line_len and (line[vstart] == ' ' or line[vstart] == '\t')) vstart += 1;
                var vend = vstart;
                while (vend < line_len and line[vend] != ' ' and line[vend] != '\t' and line[vend] != '\r') vend += 1;
                const tv = line + vstart;
                const tl = vend - vstart;
                if (tl == 14 and memEq(tv, "BLACKANDWHITE")) {
                    tupl_depth = 1;
                    tupl_bw = true;
                } else if (tl == 9 and memEq(tv, "GRAYSCALE")) {
                    tupl_depth = 1;
                } else if (tl == 15 and memEq(tv, "GRAYSCALE_ALPHA")) {
                    tupl_depth = 2;
                } else if (tl == 3 and memEq(tv, "RGB")) {
                    tupl_depth = 3;
                } else if (tl == 9 and memEq(tv, "RGB_ALPHA")) {
                    tupl_depth = 4;
                }
            }
            pos = if (line_end < len) line_end + 1 else line_end;
        }
        if (!found_end or !validDims(w, h) or depth == 0 or depth > 4 or maxval == 0 or maxval > 65535) return ERR_PARSE;
        if (tupl_depth != 0 and tupl_depth != depth) return ERR_PARSE;
        if (tupl_bw and maxval != 1) return ERR_PARSE;
        const bytes_per: usize = if (maxval > 255) 2 else 1;
        if (pos + w * h * depth * bytes_per > len) return ERR_PARSE;
        const dims = scaledDims(w, h, opts);
        const pixels = singleFrameImage(out, 8, dims[0], dims[1]) orelse return ERR_OOM;
        const pam_scaled = dims[0] < w or dims[1] < h;
        var pam_box: ?BoxDown = null;
        defer if (pam_box) |*b| b.deinit();
        var pam_row: ?[*]u8 = null;
        defer freePtr(pam_row);
        if (pam_scaled) {
            pam_box = BoxDown.init(w, h, dims[0], dims[1], pixels) orelse {
                imageFreeRaw(out);
                return ERR_OOM;
            };
            pam_row = allocBytes(w * 4) orelse {
                imageFreeRaw(out);
                return ERR_OOM;
            };
        }
        for (0..w * h) |i| {
            var vals: [4]usize = @splat(0);
            for (0..depth) |ch| {
                const off = pos + (i * depth + ch) * bytes_per;
                const raw: usize = if (bytes_per == 2) rd16be(data + off) else data[off];
                vals[ch] = (raw * 255 + maxval / 2) / maxval;
            }
            const dp = if (pam_scaled) pam_row.? + (i % w) * 4 else pixels + i * 4;
            if (depth == 1) {
                dp[0] = if (tupl_bw) (if (vals[0] == 0) @as(u8, 255) else @as(u8, 0)) else @intCast(vals[0]);
                dp[1] = dp[0];
                dp[2] = dp[0];
                dp[3] = 255;
            } else if (depth == 2) {
                dp[0] = @intCast(vals[0]);
                dp[1] = dp[0];
                dp[2] = dp[0];
                dp[3] = @intCast(vals[1]);
            } else {
                dp[0] = @intCast(vals[0]);
                dp[1] = @intCast(vals[1]);
                dp[2] = @intCast(vals[2]);
                dp[3] = if (depth == 4) @intCast(vals[3]) else 255;
            }
            if (pam_scaled and (i + 1) % w == 0) pam_box.?.feedRow(i / w, pam_row.?);
        }
        if (pam_scaled) pam_box.?.finish();
        return OK;
    }
    if (kind != '1' and kind != '2' and kind != '3' and kind != '4' and kind != '5' and kind != '6') return ERR_UNSUPPORTED;
    const pbm = kind == '1' or kind == '4';
    var sc = PnmScanner{ .data = data, .len = len, .pos = 2 };
    const w = sc.readUint() orelse return ERR_PARSE;
    const h = sc.readUint() orelse return ERR_PARSE;
    const maxval: usize = if (pbm) 1 else sc.readUint() orelse return ERR_PARSE;
    if (!validDims(w, h) or maxval == 0 or maxval > 65535) return ERR_PARSE;
    const channels: usize = if (kind == '3' or kind == '6') 3 else 1;
    const format: c_int = if (channels == 3) 5 else 6;
    const dims = scaledDims(w, h, opts);
    const pixels = singleFrameImage(out, format, dims[0], dims[1]) orelse return ERR_OOM;
    const pnm_scaled = dims[0] < w or dims[1] < h;
    var pnm_box: ?BoxDown = null;
    defer if (pnm_box) |*b| b.deinit();
    var pnm_row: ?[*]u8 = null;
    defer freePtr(pnm_row);
    if (pnm_scaled) {
        pnm_box = BoxDown.init(w, h, dims[0], dims[1], pixels) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
        pnm_row = allocBytes(w * 4) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
    }
    if (kind == '4') {
        if (sc.pos < len and (data[sc.pos] == ' ' or data[sc.pos] == '\t' or data[sc.pos] == '\n' or data[sc.pos] == '\r')) {
            if (data[sc.pos] == '\r' and sc.pos + 1 < len and data[sc.pos + 1] == '\n') {
                sc.pos += 2;
            } else {
                sc.pos += 1;
            }
        }
        const row_bytes = (w + 7) / 8;
        if (sc.pos + row_bytes * h > len) {
            imageFreeRaw(out);
            return ERR_PARSE;
        }
        for (0..h) |yy| {
            for (0..w) |xx| {
                const bit = (data[sc.pos + yy * row_bytes + xx / 8] >> @intCast(7 - (xx % 8))) & 1;
                const dp = if (pnm_scaled) pnm_row.? + xx * 4 else pixels + (yy * w + xx) * 4;
                const v: u8 = if (bit == 1) 0 else 255;
                dp[0] = v;
                dp[1] = v;
                dp[2] = v;
                dp[3] = 255;
            }
            if (pnm_scaled) pnm_box.?.feedRow(yy, pnm_row.?);
        }
    } else if (kind == '5' or kind == '6') {
        if (sc.pos < len and (data[sc.pos] == ' ' or data[sc.pos] == '\t' or data[sc.pos] == '\n' or data[sc.pos] == '\r')) {
            if (data[sc.pos] == '\r' and sc.pos + 1 < len and data[sc.pos + 1] == '\n') {
                sc.pos += 2;
            } else {
                sc.pos += 1;
            }
        }
        const bytes_per: usize = if (maxval > 255) 2 else 1;
        if (sc.pos + w * h * channels * bytes_per > len) {
            imageFreeRaw(out);
            return ERR_PARSE;
        }
        for (0..w * h) |i| {
            const dp = if (pnm_scaled) pnm_row.? + (i % w) * 4 else pixels + i * 4;
            for (0..channels) |ch| {
                const off = sc.pos + (i * channels + ch) * bytes_per;
                const raw: usize = if (bytes_per == 2) rd16be(data + off) else data[off];
                dp[ch] = @intCast((raw * 255 + maxval / 2) / maxval);
            }
            if (channels == 1) {
                dp[1] = dp[0];
                dp[2] = dp[0];
            }
            dp[3] = 255;
            if (pnm_scaled and (i + 1) % w == 0) pnm_box.?.feedRow(i / w, pnm_row.?);
        }
    } else {
        for (0..w * h) |i| {
            const dp = if (pnm_scaled) pnm_row.? + (i % w) * 4 else pixels + i * 4;
            for (0..channels) |ch| {
                const raw = sc.readUint() orelse {
                    imageFreeRaw(out);
                    return ERR_PARSE;
                };
                if (raw > maxval) {
                    imageFreeRaw(out);
                    return ERR_PARSE;
                }
                dp[ch] = if (pbm) (if (raw == 1) @as(u8, 0) else @as(u8, 255)) else @intCast((raw * 255 + maxval / 2) / maxval);
            }
            if (channels == 1) {
                dp[1] = dp[0];
                dp[2] = dp[0];
            }
            dp[3] = 255;
            if (pnm_scaled and (i + 1) % w == 0) pnm_box.?.feedRow(i / w, pnm_row.?);
        }
    }
    if (pnm_scaled) pnm_box.?.finish();
    return OK;
}

const zigzag = [64]u8{ 0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63 };
const cos16 = [17]f32{ 1.0, 0.9807852804, 0.9238795325, 0.8314696123, 0.7071067812, 0.5555702330, 0.3826834324, 0.1950903220, 0.0, -0.1950903220, -0.3826834324, -0.5555702330, -0.7071067812, -0.8314696123, -0.9238795325, -0.9807852804, -1.0 };

fn idctCos(x: usize, u: usize, n: usize) f32 {
    const m = ((2 * x + 1) * u * 8 / n) % 32;
    return cos16[if (m <= 16) m else 32 - m];
}

const JpegReader = struct {
    data: [*]const u8,
    len: usize,
    pos: usize,
    bitbuf: u32 = 0,
    bitcnt: u32 = 0,
    err: bool = false,
    fn fill(self: *JpegReader) void {
        while (self.bitcnt <= 24 and self.pos < self.len) {
            const byte = self.data[self.pos];
            if (byte == 0xff) {
                if (self.pos + 1 >= self.len) break;
                const nxt = self.data[self.pos + 1];
                if (nxt == 0x00) {
                    self.bitbuf = (self.bitbuf << 8) | 0xff;
                    self.bitcnt += 8;
                    self.pos += 2;
                } else if (nxt == 0xff) {
                    self.pos += 1;
                } else {
                    break;
                }
            } else {
                self.bitbuf = (self.bitbuf << 8) | byte;
                self.bitcnt += 8;
                self.pos += 1;
            }
        }
    }
    fn readBits(self: *JpegReader, n: u32) u32 {
        if (n == 0) return 0;
        self.fill();
        if (self.bitcnt < n) {
            self.err = true;
            return 0;
        }
        const shift: u5 = @intCast(self.bitcnt - n);
        const mask: u32 = if (n >= 32) 0xffffffff else (@as(u32, 1) << @intCast(n)) - 1;
        const v = (self.bitbuf >> shift) & mask;
        self.bitcnt -= n;
        if (self.bitcnt == 0) {
            self.bitbuf = 0;
        } else {
            self.bitbuf &= (@as(u32, 1) << @intCast(self.bitcnt)) - 1;
        }
        return v;
    }
    fn readBit(self: *JpegReader) u32 {
        return self.readBits(1);
    }
    fn alignToMarker(self: *JpegReader) bool {
        const drop = self.bitcnt % 8;
        self.bitcnt -= drop;
        if (self.bitcnt != 0) {
            self.bitbuf &= (@as(u32, 1) << @intCast(self.bitcnt)) - 1;
            return self.bitbuf == 0 or true;
        }
        self.bitbuf = 0;
        return true;
    }
    fn consumeRestart(self: *JpegReader, expect: u8) bool {
        _ = self.alignToMarker();
        self.bitcnt = 0;
        self.bitbuf = 0;
        if (self.pos + 1 >= self.len) return false;
        if (self.data[self.pos] != 0xff) return false;
        var p = self.pos;
        while (p + 1 < self.len and self.data[p] == 0xff and self.data[p + 1] == 0xff) p += 1;
        if (p + 1 >= self.len or self.data[p] != 0xff) return false;
        if (self.data[p + 1] != 0xd0 + expect) return false;
        self.pos = p + 2;
        return true;
    }
};

const JpegComp = struct {
    id: u8 = 0,
    h: usize = 1,
    v: usize = 1,
    tq: usize = 0,
    dc_table: usize = 0,
    ac_table: usize = 0,
    sample_w: usize = 0,
    sample_h: usize = 0,
    blocks_x: usize = 0,
    blocks_y: usize = 0,
    coeff_blocks_x: usize = 0,
    coeff_blocks_y: usize = 0,
    plane: ?[*]u8 = null,
    lplane: ?[*]i32 = null,
    lring: usize = 2,
    plane_w: usize = 0,
    plane_h: usize = 0,
    coeff: ?[*]i16 = null,
    coeff_mask: ?[*]u64 = null,
    coeff_sparse_vals: ?[*]i16 = null,
    coeff_sparse_off: ?[*]u32 = null,
    coeff_sparse_mask: ?[*]u64 = null,
    coeff_stride: usize = 64,
    dc_pred: i32 = 0,
    ring_rows: usize = 0,
};

const JpegState = struct {
    w: usize = 0,
    h: usize = 0,
    ncomp: usize = 0,
    progressive: bool = false,
    have_sof: bool = false,
    restart_interval: usize = 0,
    adobe_transform: i32 = -1,
    orientation: usize = 1,
    precision: usize = 8,
    lossless: bool = false,
    icc: Buf = .{},
    icc_parts: [255]bool = @splat(false),
    icc_part_off: [255]usize = @splat(0),
    icc_part_len: [255]usize = @splat(0),
    icc_total: usize = 0,
    icc_seen: usize = 0,
    icc_ordered: bool = true,
    icc_invalid: bool = false,
    ring_mode: bool = false,
    stream_ctx: ?*anyopaque = null,
    stream_hook: ?*const fn (*anyopaque, usize) void = null,
    scale: usize = 1,
    quant: [4][64]u16 = @splat(@splat(0)),
    quant_set: [4]bool = @splat(false),
    dc_huff: [4]Huff = @splat(.{}),
    ac_huff: [4]Huff = @splat(.{}),
    dc_set: [4]bool = @splat(false),
    ac_set: [4]bool = @splat(false),
    comp: [4]JpegComp = @splat(.{}),
    hmax: usize = 1,
    vmax: usize = 1,
    got_scan: bool = false,
    scanned_mask: u8 = 0,
    fn deinit(self: *JpegState) void {
        self.icc.deinit();
        for (0..4) |i| {
            freePtr(self.comp[i].plane);
            freePtr(self.comp[i].lplane);
            freePtr(self.comp[i].coeff);
            freePtr(self.comp[i].coeff_mask);
            freePtr(self.comp[i].coeff_sparse_vals);
            freePtr(self.comp[i].coeff_sparse_off);
            freePtr(self.comp[i].coeff_sparse_mask);
            self.comp[i].plane = null;
            self.comp[i].lplane = null;
            self.comp[i].coeff = null;
            self.comp[i].coeff_mask = null;
            self.comp[i].coeff_sparse_vals = null;
            self.comp[i].coeff_sparse_off = null;
            self.comp[i].coeff_sparse_mask = null;
        }
    }
};

fn jpegReceiveExtend(r: *JpegReader, n: u32) i32 {
    if (n == 0) return 0;
    const v: i32 = @intCast(r.readBits(n));
    if (r.err) return 0;
    const threshold: i32 = @as(i32, 1) << @intCast(n - 1);
    if (v < threshold) {
        return v - ((@as(i32, 1) << @intCast(n)) - 1);
    }
    return v;
}

fn jpegIdctRow(f: *const [8]i32, out: *[8]i32) void {
    const g0 = f[0];
    const g1 = f[2];
    const g2 = f[4];
    const g3 = f[6];
    const e0 = 5793 * g0 + 7568 * g1 + 5793 * g2 + 3135 * g3;
    const e1 = 5793 * g0 + 3135 * g1 - 5793 * g2 - 7568 * g3;
    const e2 = 5793 * g0 - 3135 * g1 - 5793 * g2 + 7568 * g3;
    const e3 = 5793 * g0 - 7568 * g1 + 5793 * g2 - 3135 * g3;
    const o0 = 8035 * f[1] + 6811 * f[3] + 4551 * f[5] + 1598 * f[7];
    const o1 = 6811 * f[1] - 1598 * f[3] - 8035 * f[5] - 4551 * f[7];
    const o2 = 4551 * f[1] - 8035 * f[3] + 1598 * f[5] + 6811 * f[7];
    const o3 = 1598 * f[1] - 4551 * f[3] + 6811 * f[5] - 8035 * f[7];
    out[0] = e0 + o0;
    out[1] = e1 + o1;
    out[2] = e2 + o2;
    out[3] = e3 + o3;
    out[4] = e3 - o3;
    out[5] = e2 - o2;
    out[6] = e1 - o1;
    out[7] = e0 - o0;
}
fn jpegIdctToPlane(st: *JpegState, ci: usize, coeff_zz: [*]const i32, bx: usize, by: usize) void {
    const comp = &st.comp[ci];
    if (st.scale == 1 and st.precision == 8) {
        const plane = comp.plane orelse return;
        var f: [64]i32 = undefined;
        for (0..64) |k| f[zigzag[k]] = coeff_zz[k] * @as(i32, st.quant[comp.tq][k]);
        var tmp: [64]i32 = undefined;
        for (0..8) |y| {
            var row: [8]i32 = undefined;
            for (0..8) |x| row[x] = f[y * 8 + x];
            var orow: [8]i32 = undefined;
            jpegIdctRow(&row, &orow);
            for (0..8) |x| tmp[y * 8 + x] = orow[x];
        }
        for (0..8) |x| {
            var col: [8]i32 = undefined;
            for (0..8) |y| col[y] = tmp[y * 8 + x];
            const g0: i64 = col[0];
            const g1: i64 = col[2];
            const g2: i64 = col[4];
            const g3: i64 = col[6];
            const e = [4]i64{
                5793 * g0 + 7568 * g1 + 5793 * g2 + 3135 * g3,
                5793 * g0 + 3135 * g1 - 5793 * g2 - 7568 * g3,
                5793 * g0 - 3135 * g1 - 5793 * g2 + 7568 * g3,
                5793 * g0 - 7568 * g1 + 5793 * g2 - 3135 * g3,
            };
            const o = [4]i64{
                8035 * @as(i64, col[1]) + 6811 * @as(i64, col[3]) + 4551 * @as(i64, col[5]) + 1598 * @as(i64, col[7]),
                6811 * @as(i64, col[1]) - 1598 * @as(i64, col[3]) - 8035 * @as(i64, col[5]) - 4551 * @as(i64, col[7]),
                4551 * @as(i64, col[1]) - 8035 * @as(i64, col[3]) + 1598 * @as(i64, col[5]) + 6811 * @as(i64, col[7]),
                1598 * @as(i64, col[1]) - 4551 * @as(i64, col[3]) + 6811 * @as(i64, col[5]) - 8035 * @as(i64, col[7]),
            };
            const vals = [8]i64{ e[0] + o[0], e[1] + o[1], e[2] + o[2], e[3] + o[3], e[3] - o[3], e[2] - o[2], e[1] - o[1], e[0] - o[0] };
            const px = bx * 8 + x;
            if (px >= comp.plane_w) continue;
            for (0..8) |y| {
                const py = by * 8 + y;
                if (py >= comp.plane_h) continue;
                const v = ((vals[y] + (1 << 27)) >> 28) + 128;
                const ry = if (comp.ring_rows > 0) py % comp.ring_rows else py;
                plane[ry * comp.plane_w + px] = if (v <= 0) 0 else if (v >= 255) 255 else @intCast(v);
            }
        }
        return;
    }
    const n: usize = 8 / st.scale;
    var tmp: [64]f32 = @splat(0);
    var f: [64]f32 = @splat(0);
    for (0..64) |k| {
        f[zigzag[k]] = @floatFromInt(coeff_zz[k] * @as(i32, st.quant[comp.tq][k]));
    }
    for (0..n) |y| {
        for (0..n) |x| {
            var sum: f32 = 0;
            for (0..n) |u| {
                const cu: f32 = if (u == 0) 0.7071067812 else 1.0;
                sum += cu * f[y * 8 + u] * idctCos(x, u, n);
            }
            tmp[y * 8 + x] = sum * 0.5;
        }
    }
    const plane = comp.plane orelse return;
    for (0..n) |y| {
        const py = by * n + y;
        if (py >= comp.plane_h) continue;
        for (0..n) |x| {
            const px = bx * n + x;
            if (px >= comp.plane_w) continue;
            var sum: f32 = 0;
            for (0..n) |u| {
                const cu: f32 = if (u == 0) 0.7071067812 else 1.0;
                sum += cu * tmp[u * 8 + x] * idctCos(y, u, n);
            }
            const level: f32 = @floatFromInt(@as(i32, 1) << @intCast(st.precision - 1));
            const maxv: f32 = @floatFromInt((@as(i32, 1) << @intCast(st.precision)) - 1);
            var val = sum * 0.5 + level;
            if (val < 0) val = 0;
            if (val > maxv) val = maxv;
            const iv: i32 = @intFromFloat(@round(val));
            const ry = if (comp.ring_rows > 0) py % comp.ring_rows else py;
            plane[ry * comp.plane_w + px] = jpegScaleSample(iv, st.precision);
        }
    }
}

fn jpegDecodeBlockBaseline(st: *JpegState, ci: usize, r: *JpegReader, bx: usize, by: usize) bool {
    const comp = &st.comp[ci];
    if (!st.dc_set[comp.dc_table] or !st.ac_set[comp.ac_table]) return false;
    if (!st.quant_set[comp.tq]) return false;
    var coeff: [64]i32 = @splat(0);
    const cat = st.dc_huff[comp.dc_table].decodeJpeg(r);
    if (cat < 0 or cat > 15) return false;
    comp.dc_pred += jpegReceiveExtend(r, @intCast(cat));
    if (r.err) return false;
    coeff[0] = comp.dc_pred;
    var k: usize = 1;
    while (k < 64) {
        const rs = st.ac_huff[comp.ac_table].decodeJpeg(r);
        if (rs < 0) return false;
        const run: usize = @intCast(rs >> 4);
        const size: u32 = @intCast(rs & 15);
        if (size == 0) {
            if (run == 15) {
                k += 16;
                continue;
            }
            break;
        }
        k += run;
        if (k >= 64) return false;
        coeff[k] = jpegReceiveExtend(r, size);
        if (r.err) return false;
        k += 1;
    }
    jpegIdctToPlane(st, ci, &coeff, bx, by);
    return true;
}

fn jpegEnsurePlanes(st: *JpegState) bool {
    return jpegEnsurePlanesEx(st, !st.progressive);
}
fn jpegEnsurePlanesEx(st: *JpegState, alloc_planes: bool) bool {
    for (0..st.ncomp) |i| {
        const comp = &st.comp[i];
        comp.sample_w = (st.w * comp.h + st.hmax - 1) / st.hmax;
        comp.sample_h = (st.h * comp.v + st.vmax - 1) / st.vmax;
        comp.blocks_x = (comp.sample_w + 7) / 8;
        comp.blocks_y = (comp.sample_h + 7) / 8;
        const n: usize = 8 / st.scale;
        comp.plane_w = comp.blocks_x * n;
        comp.plane_h = comp.blocks_y * n;
        if (alloc_planes and comp.plane == null) {
            const alloc_h = if (st.ring_mode and comp.ring_rows > 0) comp.ring_rows else comp.plane_h;
            comp.plane = (if (st.lossless) allocZero(comp.plane_w * alloc_h) else allocBytes(comp.plane_w * alloc_h)) orelse return false;
        }
        if (st.lossless) {
            const ring = comp.v + 1;
            if (comp.lplane != null and comp.lring != ring) {
                freePtr(comp.lplane);
                comp.lplane = null;
            }
            if (comp.lplane == null) {
                const raw = allocZero(comp.plane_w * ring * 4) orelse return false;
                comp.lplane = @ptrCast(@alignCast(raw));
                comp.lring = ring;
            }
        }
        comp.coeff_blocks_x = comp.blocks_x;
        comp.coeff_blocks_y = comp.blocks_y;
        if (st.progressive) {
            const cn: usize = 8 / st.scale;
            comp.coeff_stride = cn * cn;
        }
    }
    return true;
}

const ScanInfo = struct {
    nscan: usize = 0,
    comp_idx: [4]usize = @splat(0),
    ss: usize = 0,
    se: usize = 63,
    ah: u32 = 0,
    al: u32 = 0,
};

fn jpegEnsureCoeff(st: *JpegState, ci: usize) bool {
    const comp = &st.comp[ci];
    if (comp.coeff != null) return true;
    if (comp.coeff_sparse_vals != null) return jpegCoeffUnpackSparse(st, ci);
    const blocks = mulOk(comp.coeff_blocks_x, comp.coeff_blocks_y) orelse return false;
    const cnt = mulOk(blocks, comp.coeff_stride) orelse return false;
    const bytes = mulOk(cnt, 2) orelse return false;
    const raw = allocZero(bytes) orelse return false;
    comp.coeff = @ptrCast(@alignCast(raw));
    return true;
}
fn jpegDecodeScan(st: *JpegState, data: [*]const u8, len: usize, start_pos: usize, scan: *ScanInfo, end_pos: *usize) c_int {
    if (!jpegEnsurePlanes(st)) return ERR_OOM;
    if (st.progressive) {
        for (0..st.ncomp) |ci| {
            var in_scan = false;
            for (0..scan.nscan) |si| {
                if (scan.comp_idx[si] == ci) in_scan = true;
            }
            if (!in_scan) jpegCoeffRepackSparseComp(st, ci, false);
        }
        for (0..scan.nscan) |si| {
            if (!jpegEnsureCoeff(st, scan.comp_idx[si])) return ERR_OOM;
        }
    }
    var r = JpegReader{ .data = data, .len = len, .pos = start_pos };
    for (0..st.ncomp) |i| st.comp[i].dc_pred = 0;
    var eobrun: usize = 0;
    var restart_left: usize = st.restart_interval;
    var restart_expect: u8 = 0;
    const mcus_x = (st.w + st.hmax * 8 - 1) / (st.hmax * 8);
    const mcus_y = (st.h + st.vmax * 8 - 1) / (st.vmax * 8);
    const interleaved = scan.nscan > 1;
    var total_units: usize = 0;
    if (interleaved) {
        total_units = mcus_x * mcus_y;
    } else {
        const comp = &st.comp[scan.comp_idx[0]];
        total_units = comp.blocks_x * comp.blocks_y;
    }
    var unit: usize = 0;
    while (unit < total_units) : (unit += 1) {
        if (st.restart_interval != 0 and unit != 0 and restart_left == 0) {
            if (!r.consumeRestart(restart_expect)) return ERR_PARSE;
            restart_expect = (restart_expect + 1) % 8;
            restart_left = st.restart_interval;
            for (0..st.ncomp) |i| st.comp[i].dc_pred = 0;
            eobrun = 0;
        }
        if (!st.progressive) {
            if (interleaved) {
                const mx = unit % mcus_x;
                const my = unit / mcus_x;
                for (0..scan.nscan) |si| {
                    const ci = scan.comp_idx[si];
                    const comp = &st.comp[ci];
                    for (0..comp.v) |vy| {
                        for (0..comp.h) |hx| {
                            const bx = mx * comp.h + hx;
                            const by = my * comp.v + vy;
                            if (!jpegDecodeBlockBaseline(st, ci, &r, bx, by)) return ERR_PARSE;
                        }
                    }
                }
                if (mx + 1 == mcus_x) {
                    if (st.stream_hook) |hook| hook(st.stream_ctx.?, my);
                }
            } else {
                const ci = scan.comp_idx[0];
                const comp = &st.comp[ci];
                const bx = unit % comp.blocks_x;
                const by = unit / comp.blocks_x;
                if (!jpegDecodeBlockBaseline(st, ci, &r, bx, by)) return ERR_PARSE;
                if (bx + 1 == comp.blocks_x and ((by + 1) % comp.v == 0 or by + 1 == comp.blocks_y)) {
                    if (st.stream_hook) |hook| hook(st.stream_ctx.?, (by + comp.v) / comp.v - 1);
                }
            }
        } else {
            if (scan.ss == 0) {
                if (interleaved) {
                    const mx = unit % mcus_x;
                    const my = unit / mcus_x;
                    for (0..scan.nscan) |si| {
                        const ci = scan.comp_idx[si];
                        const comp = &st.comp[ci];
                        for (0..comp.v) |vy| {
                            for (0..comp.h) |hx| {
                                const bx = mx * comp.h + hx;
                                const by = my * comp.v + vy;
                                if (!jpegDecodeDcProg(st, ci, &r, bx, by, scan)) return ERR_PARSE;
                            }
                        }
                    }
                } else {
                    const ci = scan.comp_idx[0];
                    const comp = &st.comp[ci];
                    const bx = unit % comp.blocks_x;
                    const by = unit / comp.blocks_x;
                    if (!jpegDecodeDcProg(st, ci, &r, bx, by, scan)) return ERR_PARSE;
                }
            } else {
                if (scan.nscan != 1) return ERR_PARSE;
                const ci = scan.comp_idx[0];
                const comp = &st.comp[ci];
                const bx = unit % comp.blocks_x;
                const by = unit / comp.blocks_x;
                if (!jpegDecodeAcProg(st, ci, &r, bx, by, scan, &eobrun)) return ERR_PARSE;
            }
        }
        if (st.restart_interval != 0 and restart_left > 0) restart_left -= 1;
    }
    _ = r.alignToMarker();
    end_pos.* = r.pos;
    st.got_scan = true;
    return OK;
}

fn jpegCoeffIndex(st: *const JpegState, k: usize) ?usize {
    const n: usize = 8 / st.scale;
    if (n == 8) return k;
    const pos = zigzag[k];
    const row = pos / 8;
    const col = pos % 8;
    if (row >= n or col >= n) return null;
    return row * n + col;
}
fn jpegCoeffNonzero(st: *const JpegState, comp: *const JpegComp, block_idx: usize, k: usize) bool {
    if (jpegCoeffIndex(st, k)) |idx| {
        return comp.coeff.?[block_idx * comp.coeff_stride + idx] != 0;
    }
    if (comp.coeff_mask) |mask| {
        return (mask[block_idx] >> @intCast(k)) & 1 != 0;
    }
    return false;
}
fn jpegCoeffSet(st: *const JpegState, comp: *JpegComp, block_idx: usize, k: usize, val: i16) bool {
    if (jpegCoeffIndex(st, k)) |idx| {
        comp.coeff.?[block_idx * comp.coeff_stride + idx] = val;
        return true;
    }
    if (val == 0) return true;
    if (comp.coeff_mask == null) {
        const blocks = mulOk(comp.coeff_blocks_x, comp.coeff_blocks_y) orelse return false;
        const mbytes = mulOk(blocks, 8) orelse return false;
        const mraw = allocZero(mbytes) orelse return false;
        comp.coeff_mask = @ptrCast(@alignCast(mraw));
    }
    comp.coeff_mask.?[block_idx] |= @as(u64, 1) << @intCast(k);
    return true;
}
fn jpegClampI16(v: i32) i16 {
    return if (v > 32767) 32767 else if (v < -32768) -32768 else @intCast(v);
}
fn jpegDecodeDcProg(st: *JpegState, ci: usize, r: *JpegReader, bx: usize, by: usize, scan: *ScanInfo) bool {
    const comp = &st.comp[ci];
    const coeff = comp.coeff orelse return false;
    const in_range = bx < comp.blocks_x and by < comp.blocks_y;
    const base = (by * comp.coeff_blocks_x + bx) * comp.coeff_stride;
    if (scan.ah == 0) {
        if (!st.dc_set[comp.dc_table]) return false;
        const cat = st.dc_huff[comp.dc_table].decodeJpeg(r);
        if (cat < 0 or cat > 15) return false;
        comp.dc_pred += jpegReceiveExtend(r, @intCast(cat));
        if (r.err) return false;
        if (in_range) {
            coeff[base] = jpegClampI16(comp.dc_pred << @intCast(scan.al));
        }
    } else {
        const bit: i32 = @intCast(r.readBit());
        if (r.err) return false;
        if (in_range) {
            coeff[base] |= jpegClampI16(bit << @intCast(scan.al));
        }
    }
    return true;
}

fn jpegRefineCoeffAt(st: *const JpegState, comp: *JpegComp, block_idx: usize, k: usize, r: *JpegReader, al: u32) bool {
    if (jpegCoeffIndex(st, k)) |idx| {
        return jpegRefineCoeff(comp.coeff.?, block_idx * comp.coeff_stride + idx, r, al);
    }
    _ = r.readBit();
    return !r.err;
}
fn jpegRefineCoeff(coeff: [*]i16, idx: usize, r: *JpegReader, al: u32) bool {
    const bit = r.readBit();
    if (r.err) return false;
    if (bit != 0) {
        const p1: i32 = @as(i32, 1) << @intCast(al);
        const cur: i32 = coeff[idx];
        if ((absI32(cur) & p1) == 0) {
            coeff[idx] = jpegClampI16(cur + (if (cur > 0) p1 else -p1));
        }
    }
    return true;
}

fn jpegDecodeAcProg(st: *JpegState, ci: usize, r: *JpegReader, bx: usize, by: usize, scan: *ScanInfo, eobrun: *usize) bool {
    const comp = &st.comp[ci];
    if (!st.ac_set[comp.ac_table]) return false;
    const coeff = comp.coeff orelse return false;
    _ = coeff;
    const block_idx = by * comp.coeff_blocks_x + bx;
    const ss = scan.ss;
    const se = scan.se;
    if (ss == 0 or se > 63 or ss > se) return false;
    if (scan.ah == 0) {
        if (eobrun.* > 0) {
            eobrun.* -= 1;
            return true;
        }
        var k = ss;
        while (k <= se) {
            const rs = st.ac_huff[comp.ac_table].decodeJpeg(r);
            if (rs < 0) return false;
            const run: usize = @intCast(rs >> 4);
            const size: u32 = @intCast(rs & 15);
            if (size == 0) {
                if (run == 15) {
                    k += 16;
                    continue;
                }
                var run_len: usize = @as(usize, 1) << @intCast(run);
                if (run > 0) run_len += r.readBits(@intCast(run));
                if (r.err) return false;
                eobrun.* = run_len - 1;
                break;
            }
            k += run;
            if (k > se) return false;
            const val: i32 = jpegReceiveExtend(r, size) << @intCast(scan.al);
            if (r.err) return false;
            if (!jpegCoeffSet(st, comp, block_idx, k, jpegClampI16(val))) return false;
            k += 1;
        }
        return true;
    }
    var k = ss;
    if (eobrun.* == 0) {
        while (k <= se) {
            const rs = st.ac_huff[comp.ac_table].decodeJpeg(r);
            if (rs < 0) return false;
            const run: usize = @intCast(rs >> 4);
            const size: u32 = @intCast(rs & 15);
            if (size == 0) {
                if (run < 15) {
                    var run_len: usize = @as(usize, 1) << @intCast(run);
                    if (run > 0) run_len += r.readBits(@intCast(run));
                    if (r.err) return false;
                    eobrun.* = run_len;
                    break;
                }
                var remaining: usize = 16;
                while (remaining > 0 and k <= se) {
                    if (jpegCoeffNonzero(st, comp, block_idx, k)) {
                        if (!jpegRefineCoeffAt(st, comp, block_idx, k, r, scan.al)) return false;
                    } else {
                        remaining -= 1;
                    }
                    k += 1;
                }
                continue;
            }
            if (size != 1) return false;
            const sign = r.readBit();
            if (r.err) return false;
            const new_val: i16 = @intCast(if (sign != 0) (@as(i32, 1) << @intCast(scan.al)) else -(@as(i32, 1) << @intCast(scan.al)));
            var remaining: usize = run;
            var placed = false;
            while (k <= se) {
                if (jpegCoeffNonzero(st, comp, block_idx, k)) {
                    if (!jpegRefineCoeffAt(st, comp, block_idx, k, r, scan.al)) return false;
                } else if (remaining == 0) {
                    if (!jpegCoeffSet(st, comp, block_idx, k, new_val)) return false;
                    k += 1;
                    placed = true;
                    break;
                } else {
                    remaining -= 1;
                }
                k += 1;
            }
            if (!placed) return false;
        }
    }
    if (eobrun.* > 0) {
        while (k <= se) {
            if (jpegCoeffNonzero(st, comp, block_idx, k)) {
                if (!jpegRefineCoeffAt(st, comp, block_idx, k, r, scan.al)) return false;
            }
            k += 1;
        }
        eobrun.* -= 1;
    }
    return true;
}

fn jpegSampleComp(st: *JpegState, ci: usize, x: usize, y: usize, out_w: usize, out_h: usize) f32 {
    const comp = &st.comp[ci];
    if (comp.plane_w == 0 or comp.plane_h == 0 or comp.h == 0 or comp.v == 0 or st.hmax == 0 or st.vmax == 0 or st.scale == 0) return 0;
    const plane = comp.plane orelse return 0;
    _ = out_w;
    _ = out_h;
    const extent_w = @as(f32, @floatFromInt(comp.sample_w)) / @as(f32, @floatFromInt(st.scale));
    const extent_h = @as(f32, @floatFromInt(comp.sample_h)) / @as(f32, @floatFromInt(st.scale));
    var fx = (@as(f32, @floatFromInt(x)) + 0.5) * @as(f32, @floatFromInt(comp.h)) / @as(f32, @floatFromInt(st.hmax)) - 0.5;
    var fy = (@as(f32, @floatFromInt(y)) + 0.5) * @as(f32, @floatFromInt(comp.v)) / @as(f32, @floatFromInt(st.vmax)) - 0.5;
    const max_x = extent_w - 1.0;
    const max_y = extent_h - 1.0;
    if (fx < 0) fx = 0;
    if (fy < 0) fy = 0;
    if (fx > max_x) fx = @max(max_x, 0);
    if (fy > max_y) fy = @max(max_y, 0);
    const x0: usize = @intFromFloat(@floor(fx));
    const y0: usize = @intFromFloat(@floor(fy));
    const x1: usize = minUsize(x0 + 1, comp.plane_w - 1);
    const y1: usize = minUsize(y0 + 1, comp.plane_h - 1);
    const tx = fx - @as(f32, @floatFromInt(x0));
    const ty = fy - @as(f32, @floatFromInt(y0));
    const v00: f32 = @floatFromInt(plane[y0 * comp.plane_w + x0]);
    const v10: f32 = @floatFromInt(plane[y0 * comp.plane_w + x1]);
    const v01: f32 = @floatFromInt(plane[y1 * comp.plane_w + x0]);
    const v11: f32 = @floatFromInt(plane[y1 * comp.plane_w + x1]);
    return (v00 * (1 - tx) + v10 * tx) * (1 - ty) + (v01 * (1 - tx) + v11 * tx) * ty;
}

fn jpegScaleSample(v: i32, precision: usize) u8 {
    if (precision == 8) return clampByte(v);
    if (precision > 8) {
        const shift: u5 = @intCast(precision - 8);
        const rounded = (v + (@as(i32, 1) << @intCast(shift - 1))) >> shift;
        return clampByte(rounded);
    }
    const shift: u5 = @intCast(8 - precision);
    return clampByte(v << shift);
}
fn jpegLosslessSample(st: *JpegState, ci: usize, r: *JpegReader, x: usize, y: usize, predictor: usize, al: u32, first_after_restart: bool) bool {
    const comp = &st.comp[ci];
    const plane = comp.plane orelse return false;
    if (!st.dc_set[comp.dc_table]) return false;
    const cat = st.dc_huff[comp.dc_table].decodeJpeg(r);
    if (cat < 0 or cat > 16) return false;
    const diff = jpegReceiveExtend(r, @intCast(cat)) << @intCast(al);
    if (r.err) return false;
    const pw = comp.plane_w;
    const lplane = comp.lplane orelse return false;
    const ring = if (comp.lring == 0) 2 else comp.lring;
    const ra_full: i32 = if (x > 0 and x - 1 < pw and y < comp.plane_h) lplane[(y % ring) * pw + x - 1] else 0;
    const rb_full: i32 = if (y > 0 and x < pw) lplane[((y - 1) % ring) * pw + x] else 0;
    const rc_full: i32 = if (x > 0 and y > 0 and x - 1 < pw) lplane[((y - 1) % ring) * pw + x - 1] else 0;
    var pred: i32 = 0;
    if (first_after_restart or (x == 0 and y == 0)) {
        pred = @as(i32, 1) << @intCast(st.precision - 1);
    } else if (y == 0) {
        pred = ra_full;
    } else if (x == 0) {
        pred = rb_full;
    } else {
        pred = switch (predictor) {
            1 => ra_full,
            2 => rb_full,
            3 => rc_full,
            4 => ra_full + rb_full - rc_full,
            5 => ra_full + @divFloor(rb_full - rc_full, 2),
            6 => rb_full + @divFloor(ra_full - rc_full, 2),
            7 => @divFloor(ra_full + rb_full, 2),
            else => ra_full,
        };
    }
    const mask: i32 = (@as(i32, 1) << @intCast(st.precision)) - 1;
    const sample = (pred + diff) & mask;
    if (x < pw and y < comp.plane_h) {
        lplane[(y % ring) * pw + x] = sample;
        plane[y * pw + x] = jpegScaleSample(sample, st.precision);
    }
    return true;
}
fn jpegDecodeScanLossless(st: *JpegState, data: [*]const u8, len: usize, start_pos: usize, scan: *ScanInfo, end_pos: *usize) c_int {
    if (!jpegEnsurePlanes(st)) return ERR_OOM;
    var r = JpegReader{ .data = data, .len = len, .pos = start_pos };
    const predictor = scan.ss;
    if (predictor < 1 or predictor > 7) return ERR_PARSE;
    const interleaved = scan.nscan > 1;
    const mcus_x = (st.w + st.hmax - 1) / st.hmax;
    const mcus_y = (st.h + st.vmax - 1) / st.vmax;
    var total_units: usize = 0;
    if (interleaved) {
        total_units = mcus_x * mcus_y;
    } else {
        const comp = &st.comp[scan.comp_idx[0]];
        total_units = comp.sample_w * comp.sample_h;
    }
    var restart_left: usize = st.restart_interval;
    var restart_expect: u8 = 0;
    var first_flags: [4]bool = @splat(true);
    var unit: usize = 0;
    while (unit < total_units) : (unit += 1) {
        if (st.restart_interval != 0 and unit != 0 and restart_left == 0) {
            if (!r.consumeRestart(restart_expect)) return ERR_PARSE;
            restart_expect = (restart_expect + 1) % 8;
            restart_left = st.restart_interval;
            first_flags = @splat(true);
        }
        if (interleaved) {
            const mx = unit % mcus_x;
            const my = unit / mcus_x;
            for (0..scan.nscan) |si| {
                const ci = scan.comp_idx[si];
                const comp = &st.comp[ci];
                for (0..comp.v) |vy| {
                    for (0..comp.h) |hx| {
                        const x = mx * comp.h + hx;
                        const y = my * comp.v + vy;
                        if (!jpegLosslessSample(st, ci, &r, x, y, predictor, scan.al, first_flags[ci])) return ERR_PARSE;
                        first_flags[ci] = false;
                    }
                }
            }
        } else {
            const ci = scan.comp_idx[0];
            const comp = &st.comp[ci];
            const x = unit % comp.sample_w;
            const y = unit / comp.sample_w;
            if (!jpegLosslessSample(st, ci, &r, x, y, predictor, scan.al, first_flags[ci])) return ERR_PARSE;
            first_flags[ci] = false;
        }
        if (st.restart_interval != 0 and restart_left > 0) restart_left -= 1;
    }
    _ = r.alignToMarker();
    end_pos.* = r.pos;
    st.got_scan = true;
    return OK;
}
fn jpegIccRebuild(st: *JpegState) void {
    if (st.icc_invalid or (st.icc_total > 0 and st.icc_seen < st.icc_total)) {
        st.icc.len = 0;
        return;
    }
    if (st.icc_ordered or st.icc_total <= 1) return;
    var rebuilt = Buf{};
    for (0..st.icc_total) |i| {
        if (!rebuilt.append(st.icc.ptr.? + st.icc_part_off[i], st.icc_part_len[i])) {
            rebuilt.deinit();
            st.icc.len = 0;
            return;
        }
    }
    st.icc.deinit();
    st.icc = rebuilt;
    st.icc_ordered = true;
}
fn jpegStreamSegmentsOk(data: [*]const u8, len: usize) bool {
    var pos: usize = 2;
    var sos_count: usize = 0;
    while (pos + 1 < len) {
        if (data[pos] != 0xff) return false;
        var mp = pos;
        while (mp + 1 < len and data[mp + 1] == 0xff) mp += 1;
        if (mp + 1 >= len) return sos_count == 1;
        const marker = data[mp + 1];
        pos = mp + 2;
        if (marker == 0xd9) return sos_count == 1;
        if (marker == 0x01 or (marker >= 0xd0 and marker <= 0xd8)) continue;
        if (pos + 2 > len) return false;
        const seg_len: usize = rd16be(data + pos);
        if (seg_len < 2 or pos + seg_len > len) return false;
        if (marker == 0xda) {
            sos_count += 1;
            if (sos_count > 1) return false;
            var i = pos + seg_len;
            var found = false;
            while (i + 1 < len) {
                if (data[i] != 0xff) {
                    i += 1;
                    continue;
                }
                const nxt = data[i + 1];
                if (nxt == 0x00 or (nxt >= 0xd0 and nxt <= 0xd7)) {
                    i += 2;
                } else if (nxt == 0xff) {
                    i += 1;
                } else {
                    found = true;
                    break;
                }
            }
            if (!found) return true;
            pos = i;
            continue;
        }
        if (sos_count > 0 and (marker == 0xe1 or marker == 0xe2 or marker == 0xee)) return false;
        pos += seg_len;
    }
    return sos_count == 1;
}
const JpegStreamConv = struct {
    st: *JpegState,
    xf: ColorXform,
    pixels: [*]u8,
    box: ?BoxDown = null,
    row: ?[*]u8 = null,
    cx_raw: ?[*]u8 = null,
    out_w: usize,
    out_h: usize,
    scaled: bool,
    next_y: usize = 0,
    rh: i32,
    rv: i32,
    fn deinit(self: *JpegStreamConv) void {
        if (self.box) |*b| b.deinit();
        freePtr(self.row);
        freePtr(self.cx_raw);
    }
    fn hook(ctx: *anyopaque, my: usize) void {
        const self: *JpegStreamConv = @ptrCast(@alignCast(ctx));
        self.convertUpTo(my + 1);
    }
    fn convertUpTo(self: *JpegStreamConv, avail_mcu_rows_in: usize) void {
        const st = self.st;
        const avail_mcu_rows = @min(avail_mcu_rows_in, self.out_h + 2);
        const avail_y = minUsize(self.out_h, avail_mcu_rows * st.vmax * 8);
        const chroma_avail = avail_mcu_rows * st.comp[1].v * 8;
        const yp = st.comp[0].plane.?;
        const ypw = st.comp[0].plane_w;
        const yring = st.comp[0].ring_rows;
        const cbp = st.comp[1].plane.?;
        const crp = st.comp[2].plane.?;
        const cpw: i32 = @intCast(st.comp[1].plane_w);
        const cph: i32 = @intCast(st.comp[1].plane_h);
        const cring = st.comp[1].ring_rows;
        const cx0: [*]i32 = @ptrCast(@alignCast(self.cx_raw.?));
        const ctx_arr: [*]i32 = cx0 + self.out_w;
        while (self.next_y < avail_y) {
            const y = self.next_y;
            const numy: i32 = (2 * @as(i32, @intCast(y)) + 1) - self.rv;
            const deny: i32 = 2 * self.rv;
            var qy = @divFloor(numy, deny);
            const remy = numy - qy * deny;
            var ty: i32 = @divTrunc(remy * 256, deny);
            if (qy < 0) {
                qy = 0;
                ty = 0;
            }
            if (qy >= cph - 1) {
                qy = cph - 1;
                ty = 0;
            }
            if (qy + 1 < cph and @as(usize, @intCast(qy + 1)) >= chroma_avail and y + 1 < self.out_h) break;
            const crow0: usize = (@as(usize, @intCast(qy)) % cring) * @as(usize, @intCast(cpw));
            const crow1: usize = (@as(usize, @intCast(@min(qy + 1, cph - 1))) % cring) * @as(usize, @intCast(cpw));
            const wy0 = 256 - ty;
            const yrow = (y % yring) * ypw;
            for (0..self.out_w) |x| {
                const yv: i32 = yp[yrow + x];
                const qx: usize = @intCast(cx0[x]);
                const qx1: usize = @intCast(@min(cx0[x] + 1, cpw - 1));
                const tx = ctx_arr[x];
                const wx0 = 256 - tx;
                const cb = ((@as(i32, cbp[crow0 + qx]) * wx0 + @as(i32, cbp[crow0 + qx1]) * tx) * wy0 + (@as(i32, cbp[crow1 + qx]) * wx0 + @as(i32, cbp[crow1 + qx1]) * tx) * ty + 32768) >> 16;
                const cr = ((@as(i32, crp[crow0 + qx]) * wx0 + @as(i32, crp[crow0 + qx1]) * tx) * wy0 + (@as(i32, crp[crow1 + qx]) * wx0 + @as(i32, crp[crow1 + qx1]) * tx) * ty + 32768) >> 16;
                const cbd = cb - 128;
                const crd = cr - 128;
                const dp = if (self.scaled) self.row.? + x * 4 else self.pixels + (y * self.out_w + x) * 4;
                dp[0] = clampByte(yv + ((22970 * crd + 8192) >> 14));
                dp[1] = clampByte(yv + ((-5638 * cbd - 11700 * crd + 8192) >> 14));
                dp[2] = clampByte(yv + ((29032 * cbd + 8192) >> 14));
                dp[3] = 255;
            }
            if (self.scaled) {
                applyColorXformRow(self.row.?, self.out_w, &self.xf);
                self.box.?.feedRow(y, self.row.?);
            } else {
                applyColorXformRow(self.pixels + y * self.out_w * 4, self.out_w, &self.xf);
            }
            self.next_y += 1;
        }
    }
};
const JpegRowConv = struct {
    st: *JpegState,
    xf: ColorXform,
    pixels: [*]u8,
    box: ?BoxDown = null,
    row: ?[*]u8 = null,
    out_w: usize,
    out_h: usize,
    scaled: bool,
    next_y: usize = 0,
    fn deinit(self: *JpegRowConv) void {
        if (self.box) |*b| b.deinit();
        freePtr(self.row);
    }
    fn hook(ctx: *anyopaque, my: usize) void {
        const self: *JpegRowConv = @ptrCast(@alignCast(ctx));
        self.convertUpTo(my + 1);
    }
    fn sampleComp(self: *JpegRowConv, ci: usize, x: usize, y0: usize, y1: usize, ty: f32) f32 {
        const st = self.st;
        const comp = &st.comp[ci];
        if (comp.plane_w == 0 or comp.plane_h == 0 or comp.ring_rows == 0 or comp.h == 0 or st.hmax == 0 or st.scale == 0) return 0;
        const plane = comp.plane orelse return 0;
        const extent_w = @as(f32, @floatFromInt(comp.sample_w)) / @as(f32, @floatFromInt(st.scale));
        var fx = (@as(f32, @floatFromInt(x)) + 0.5) * @as(f32, @floatFromInt(comp.h)) / @as(f32, @floatFromInt(st.hmax)) - 0.5;
        const max_x = extent_w - 1.0;
        if (fx < 0) fx = 0;
        if (fx > max_x) fx = @max(max_x, 0);
        const x0: usize = @intFromFloat(@floor(fx));
        const x1: usize = minUsize(x0 + 1, comp.plane_w - 1);
        const tx = fx - @as(f32, @floatFromInt(x0));
        const r0 = (y0 % comp.ring_rows) * comp.plane_w;
        const r1 = (y1 % comp.ring_rows) * comp.plane_w;
        const v00: f32 = @floatFromInt(plane[r0 + x0]);
        const v10: f32 = @floatFromInt(plane[r0 + x1]);
        const v01: f32 = @floatFromInt(plane[r1 + x0]);
        const v11: f32 = @floatFromInt(plane[r1 + x1]);
        return (v00 * (1 - tx) + v10 * tx) * (1 - ty) + (v01 * (1 - tx) + v11 * tx) * ty;
    }
    fn convertUpTo(self: *JpegRowConv, avail_mcu_rows_in: usize) void {
        const st = self.st;
        const avail_mcu_rows = @min(avail_mcu_rows_in, self.out_h + 2);
        const n: usize = 8 / st.scale;
        const avail_y = minUsize(self.out_h, avail_mcu_rows * st.vmax * n);
    const is_rgb_ids = st.ncomp == 3 and st.comp[0].id == 'R' and st.comp[1].id == 'G' and st.comp[2].id == 'B';
        while (self.next_y < avail_y) {
            const y = self.next_y;
            var row_y0: [4]usize = @splat(0);
            var row_y1: [4]usize = @splat(0);
            var row_ty: [4]f32 = @splat(0);
            var ready = true;
            for (0..st.ncomp) |ci| {
                const comp = &st.comp[ci];
                const extent_h = @as(f32, @floatFromInt(comp.sample_h)) / @as(f32, @floatFromInt(st.scale));
                var fy = (@as(f32, @floatFromInt(y)) + 0.5) * @as(f32, @floatFromInt(comp.v)) / @as(f32, @floatFromInt(st.vmax)) - 0.5;
                const max_y = extent_h - 1.0;
                if (fy < 0) fy = 0;
                if (fy > max_y) fy = @max(max_y, 0);
                const y0: usize = @intFromFloat(@floor(fy));
                const y1: usize = minUsize(y0 + 1, comp.plane_h - 1);
                row_y0[ci] = y0;
                row_y1[ci] = y1;
                row_ty[ci] = fy - @as(f32, @floatFromInt(y0));
                const avail_rows = avail_mcu_rows * comp.v * n;
                if (y1 >= avail_rows and avail_rows < comp.plane_h) ready = false;
            }
            if (!ready) break;
            for (0..self.out_w) |x| {
                const dp = if (self.scaled) self.row.? + x * 4 else self.pixels + (y * self.out_w + x) * 4;
                if (st.ncomp == 1) {
                    const g = clampByteF(self.sampleComp(0, x, row_y0[0], row_y1[0], row_ty[0]));
                    dp[0] = g;
                    dp[1] = g;
                    dp[2] = g;
                    dp[3] = 255;
                } else if (st.ncomp == 3) {
                    const s0 = self.sampleComp(0, x, row_y0[0], row_y1[0], row_ty[0]);
                    const s1 = self.sampleComp(1, x, row_y0[1], row_y1[1], row_ty[1]);
                    const s2 = self.sampleComp(2, x, row_y0[2], row_y1[2], row_ty[2]);
                    if (is_rgb_ids or st.adobe_transform == 0) {
                        dp[0] = clampByteF(s0);
                        dp[1] = clampByteF(s1);
                        dp[2] = clampByteF(s2);
                    } else {
                        const cb = s1 - 128.0;
                        const cr = s2 - 128.0;
                        dp[0] = clampByteF(s0 + 1.402 * cr);
                        dp[1] = clampByteF(s0 - 0.344136286 * cb - 0.714136286 * cr);
                        dp[2] = clampByteF(s0 + 1.772 * cb);
                    }
                    dp[3] = 255;
                } else {
                    const s0 = self.sampleComp(0, x, row_y0[0], row_y1[0], row_ty[0]);
                    const s1 = self.sampleComp(1, x, row_y0[1], row_y1[1], row_ty[1]);
                    const s2 = self.sampleComp(2, x, row_y0[2], row_y1[2], row_ty[2]);
                    const s3 = self.sampleComp(3, x, row_y0[3], row_y1[3], row_ty[3]);
                    var cc: f32 = 0;
                    var mm: f32 = 0;
                    var yy: f32 = 0;
                    if (st.adobe_transform == 2) {
                        const cb = s1 - 128.0;
                        const cr = s2 - 128.0;
                        cc = 255.0 - (s0 + 1.402 * cr);
                        mm = 255.0 - (s0 - 0.344136286 * cb - 0.714136286 * cr);
                        yy = 255.0 - (s0 + 1.772 * cb);
                    } else {
                        cc = 255.0 - s0;
                        mm = 255.0 - s1;
                        yy = 255.0 - s2;
                    }
                    const kk = 255.0 - s3;
                    dp[0] = clampByteF((255.0 - cc) * (255.0 - kk) / 255.0);
                    dp[1] = clampByteF((255.0 - mm) * (255.0 - kk) / 255.0);
                    dp[2] = clampByteF((255.0 - yy) * (255.0 - kk) / 255.0);
                    dp[3] = 255;
                }
            }
            if (self.scaled) {
                applyColorXformRow(self.row.?, self.out_w, &self.xf);
                self.box.?.feedRow(y, self.row.?);
            } else {
                applyColorXformRow(self.pixels + y * self.out_w * 4, self.out_w, &self.xf);
            }
            self.next_y += 1;
        }
    }
};
fn jpegFastStreamEligible(st: *const JpegState) bool {
    return st.scale == 1 and st.precision == 8 and st.ncomp == 3 and !(st.comp[0].id == 'R' and st.comp[1].id == 'G' and st.comp[2].id == 'B') and st.adobe_transform != 0 and st.comp[0].h == st.hmax and st.comp[0].v == st.vmax and st.comp[1].h == st.comp[2].h and st.comp[1].v == st.comp[2].v and st.hmax % st.comp[1].h == 0 and st.vmax % st.comp[1].v == 0 and (st.hmax / st.comp[1].h == 1 or st.hmax / st.comp[1].h == 2 or st.hmax / st.comp[1].h == 4) and (st.vmax / st.comp[1].v == 1 or st.vmax / st.comp[1].v == 2 or st.vmax / st.comp[1].v == 4);
}
fn jpegMakeFastConv(st: *JpegState, xf: ColorXform, pixels: [*]u8, out_w: usize, out_h: usize, fit_w: usize, fit_h: usize) ?JpegStreamConv {
    var conv = JpegStreamConv{
        .st = st,
        .xf = xf,
        .pixels = pixels,
        .out_w = out_w,
        .out_h = out_h,
        .scaled = fit_w < out_w or fit_h < out_h,
        .rh = @intCast(st.hmax / st.comp[1].h),
        .rv = @intCast(st.vmax / st.comp[1].v),
    };
    if (conv.scaled) {
        conv.box = BoxDown.init(out_w, out_h, fit_w, fit_h, pixels) orelse return null;
        conv.row = allocBytes(out_w * 4) orelse {
            conv.deinit();
            return null;
        };
    }
    conv.cx_raw = allocBytes(out_w * 8) orelse {
        conv.deinit();
        return null;
    };
    const cx0: [*]i32 = @ptrCast(@alignCast(conv.cx_raw.?));
    const ctx_arr: [*]i32 = cx0 + out_w;
    const cpw_s: i32 = @intCast((st.w * st.comp[1].h + st.hmax - 1) / st.hmax);
    const plane_w_c: i32 = @intCast(((cpw_s + 7) >> 3) << 3);
    for (0..out_w) |x| {
        const num: i32 = (2 * @as(i32, @intCast(x)) + 1) - conv.rh;
        const den: i32 = 2 * conv.rh;
        var q = @divFloor(num, den);
        const rem = num - q * den;
        var t: i32 = @divTrunc(rem * 256, den);
        if (q < 0) {
            q = 0;
            t = 0;
        }
        if (q >= plane_w_c - 1) {
            q = plane_w_c - 1;
            t = 0;
        }
        cx0[x] = q;
        ctx_arr[x] = t;
    }
    return conv;
}

fn jpegCoeffRepackSparse(st: *JpegState) void {
    if (!st.progressive) return;
    for (0..st.ncomp) |ci| jpegCoeffRepackSparseComp(st, ci, true);
}
fn jpegCoeffRepackSparseComp(st: *JpegState, ci: usize, final: bool) void {
    if (!st.progressive) return;
    {
        const comp = &st.comp[ci];
        if (st.scale > 2) {
            if (final) {
                freePtr(comp.coeff_mask);
                comp.coeff_mask = null;
            }
            return;
        }
        const coeff = comp.coeff orelse return;
        if (comp.coeff_sparse_vals != null or comp.coeff_stride == 0 or comp.coeff_stride > 64) return;
        const blocks = comp.coeff_blocks_x * comp.coeff_blocks_y;
        if (blocks == 0 or blocks > 67108863) return;
        var nnz: usize = 0;
        for (0..blocks * comp.coeff_stride) |i| {
            if (coeff[i] != 0) nnz += 1;
        }
        const dense_bytes = blocks * (comp.coeff_stride * 2 + if (comp.coeff_mask != null) @as(usize, 8) else 0);
        const sparse_bytes = blocks * (12 + if (comp.coeff_mask != null) @as(usize, 8) else 0) + nnz * 2;
        if (sparse_bytes * 3 >= dense_bytes * 2) {
            if (final) {
                freePtr(comp.coeff_mask);
                comp.coeff_mask = null;
            }
            return;
        }
        const mask_raw = allocZero(blocks * 8) orelse {
            if (final) {
                freePtr(comp.coeff_mask);
                comp.coeff_mask = null;
            }
            return;
        };
        const off_raw = allocBytes((blocks + 1) * 4) orelse {
            freePtr(mask_raw);
            if (final) {
                freePtr(comp.coeff_mask);
                comp.coeff_mask = null;
            }
            return;
        };
        const vals_raw = allocBytes(@max(nnz, 1) * 2) orelse {
            freePtr(mask_raw);
            freePtr(off_raw);
            if (final) {
                freePtr(comp.coeff_mask);
                comp.coeff_mask = null;
            }
            return;
        };
        const mask: [*]u64 = @ptrCast(@alignCast(mask_raw));
        const offs: [*]u32 = @ptrCast(@alignCast(off_raw));
        const vals: [*]i16 = @ptrCast(@alignCast(vals_raw));
        var wpos: usize = 0;
        for (0..blocks) |b| {
            offs[b] = @intCast(wpos);
            var m: u64 = 0;
            for (0..64) |k| {
                const idx = jpegCoeffIndex(st, k) orelse continue;
                const v = coeff[b * comp.coeff_stride + idx];
                if (v != 0) {
                    m |= @as(u64, 1) << @intCast(k);
                    vals[wpos] = v;
                    wpos += 1;
                }
            }
            mask[b] = m;
        }
        offs[blocks] = @intCast(wpos);
        freePtr(comp.coeff);
        comp.coeff = null;
        comp.coeff_sparse_mask = mask;
        comp.coeff_sparse_vals = vals;
        comp.coeff_sparse_off = offs;
    }
}
fn jpegCoeffUnpackSparse(st: *JpegState, ci: usize) bool {
    const comp = &st.comp[ci];
    if (comp.coeff != null) return true;
    const vals = comp.coeff_sparse_vals orelse return false;
    const blocks = mulOk(comp.coeff_blocks_x, comp.coeff_blocks_y) orelse return false;
    const cnt = mulOk(blocks, comp.coeff_stride) orelse return false;
    const bytes = mulOk(cnt, 2) orelse return false;
    const raw = allocZero(bytes) orelse return false;
    const coeff: [*]i16 = @ptrCast(@alignCast(raw));
    for (0..blocks) |b| {
        var m = comp.coeff_sparse_mask.?[b];
        var vi: usize = comp.coeff_sparse_off.?[b];
        while (m != 0) {
            const k: usize = @ctz(m);
            m &= m - 1;
            if (jpegCoeffIndex(st, k)) |idx| coeff[b * comp.coeff_stride + idx] = vals[vi];
            vi += 1;
        }
    }
    freePtr(comp.coeff_sparse_vals);
    freePtr(comp.coeff_sparse_off);
    freePtr(comp.coeff_sparse_mask);
    comp.coeff_sparse_vals = null;
    comp.coeff_sparse_off = null;
    comp.coeff_sparse_mask = null;
    comp.coeff = coeff;
    return true;
}
fn jpegProgressiveBands(st: *JpegState, conv: anytype) c_int {
    if (!jpegEnsurePlanesEx(st, false)) return ERR_OOM;
    const n: usize = 8 / st.scale;
    for (0..st.ncomp) |ci| {
        const comp = &st.comp[ci];
        if (comp.coeff == null and comp.coeff_sparse_vals == null) return ERR_PARSE;
        comp.ring_rows = 3 * comp.v * n;
        if (comp.plane == null) {
            comp.plane = allocBytes(comp.plane_w * comp.ring_rows) orelse return ERR_OOM;
        }
    }
    st.ring_mode = true;
    const mcus_y = (st.h + st.vmax * 8 - 1) / (st.vmax * 8);
    for (0..mcus_y) |band| {
        for (0..st.ncomp) |ci| {
            const comp = &st.comp[ci];
            const by_end = @min((band + 1) * comp.v, comp.blocks_y);
            var by = band * comp.v;
            while (by < by_end) : (by += 1) {
                for (0..comp.blocks_x) |bx| {
                    var block: [64]i32 = @splat(0);
                    const block_idx = by * comp.coeff_blocks_x + bx;
                    if (comp.coeff_sparse_vals) |vals| {
                        var m = comp.coeff_sparse_mask.?[block_idx];
                        var vi: usize = comp.coeff_sparse_off.?[block_idx];
                        while (m != 0) {
                            const k: usize = @ctz(m);
                            m &= m - 1;
                            block[k] = vals[vi];
                            vi += 1;
                        }
                    } else {
                        const coeff = comp.coeff.?;
                        for (0..64) |k| {
                            if (jpegCoeffIndex(st, k)) |idx| block[k] = coeff[block_idx * comp.coeff_stride + idx];
                        }
                    }
                    jpegIdctToPlane(st, ci, &block, bx, by);
                }
            }
        }
        conv.convertUpTo(band + 1);
    }
    conv.convertUpTo(1 << 30);
    for (0..st.ncomp) |ci| {
        freePtr(st.comp[ci].coeff);
        st.comp[ci].coeff = null;
        freePtr(st.comp[ci].coeff_mask);
        st.comp[ci].coeff_mask = null;
        freePtr(st.comp[ci].coeff_sparse_vals);
        st.comp[ci].coeff_sparse_vals = null;
        freePtr(st.comp[ci].coeff_sparse_off);
        st.comp[ci].coeff_sparse_off = null;
        freePtr(st.comp[ci].coeff_sparse_mask);
        st.comp[ci].coeff_sparse_mask = null;
    }
    return OK;
}

fn decodeJpegScaled(data: [*]const u8, len: usize, out: *Image, max_w: usize, max_h: usize) c_int {
    if (len < 2 or data[0] != 0xff or data[1] != 0xd8) return ERR_PARSE;
    const st_raw = allocZero(@sizeOf(JpegState)) orelse return ERR_OOM;
    const st: *JpegState = @ptrCast(@alignCast(st_raw));
    st.* = JpegState{};
    defer {
        st.deinit();
        freePtr(st_raw);
    }
    var pos: usize = 2;
    var scale_chosen = false;
    const stream_segments_ok = jpegStreamSegmentsOk(data, len);
    while (pos + 1 < len) {
        if (data[pos] != 0xff) return ERR_PARSE;
        var marker_pos = pos;
        while (marker_pos + 1 < len and data[marker_pos + 1] == 0xff) marker_pos += 1;
        if (marker_pos + 1 >= len) break;
        const marker = data[marker_pos + 1];
        pos = marker_pos + 2;
        if (marker == 0xd9) break;
        if (marker == 0x01 or (marker >= 0xd0 and marker <= 0xd8)) continue;
        if (pos + 2 > len) return ERR_PARSE;
        const seg_len: usize = rd16be(data + pos);
        if (seg_len < 2 or pos + seg_len > len) return ERR_PARSE;
        const seg = data + pos + 2;
        const seg_data_len = seg_len - 2;
        switch (marker) {
            0xc0, 0xc1, 0xc2, 0xc3 => {
                if (st.have_sof) return ERR_PARSE;
                if (seg_data_len < 6) return ERR_PARSE;
                const precision = seg[0];
                st.lossless = marker == 0xc3;
                if (st.lossless) {
                    if (precision < 2 or precision > 16) return ERR_UNSUPPORTED;
                } else if (precision < 8 or precision > 12) return ERR_UNSUPPORTED;
                st.precision = precision;
                st.h = rd16be(seg + 1);
                st.w = rd16be(seg + 3);
                st.ncomp = seg[5];
                st.progressive = marker == 0xc2;
                if (st.lossless) st.scale = 1;
                if (!validDims(st.w, st.h)) return ERR_INVALID;
                if (st.ncomp < 1 or st.ncomp > 4) return ERR_UNSUPPORTED;
                if (seg_data_len < 6 + st.ncomp * 3) return ERR_PARSE;
                st.hmax = 1;
                st.vmax = 1;
                for (0..st.ncomp) |i| {
                    const cs = seg + 6 + i * 3;
                    st.comp[i].id = cs[0];
                    st.comp[i].h = cs[1] >> 4;
                    st.comp[i].v = cs[1] & 15;
                    st.comp[i].tq = cs[2];
                    if (st.comp[i].h == 0 or st.comp[i].h > 4 or st.comp[i].v == 0 or st.comp[i].v > 4) return ERR_PARSE;
                    if (st.comp[i].tq > 3) return ERR_PARSE;
                    st.hmax = maxUsize(st.hmax, st.comp[i].h);
                    st.vmax = maxUsize(st.vmax, st.comp[i].v);
                }
                for (0..st.ncomp) |i| {
                    for (i + 1..st.ncomp) |j| {
                        if (st.comp[i].id == st.comp[j].id) return ERR_PARSE;
                    }
                }
                st.have_sof = true;
                if (!scale_chosen) {
                    scale_chosen = true;
                    st.scale = 1;
                    if (max_w != 0 or max_h != 0) {
                        const fit = fitDims(st.w, st.h, max_w, max_h);
                        var s: usize = 1;
                        while (s < 8) {
                            const ns = s * 2;
                            const sw = (st.w + ns - 1) / ns;
                            const sh = (st.h + ns - 1) / ns;
                            if (sw >= fit[0] and sh >= fit[1]) {
                                s = ns;
                            } else break;
                        }
                        st.scale = s;
                    }
                }
            },
            0xc4 => {
                var p: usize = 0;
                while (p < seg_data_len) {
                    if (p + 17 > seg_data_len) return ERR_PARSE;
                    const tc = seg[p] >> 4;
                    const th = seg[p] & 15;
                    if (th > 3 or tc > 1) return ERR_PARSE;
                    var total: usize = 0;
                    for (0..16) |i| total += seg[p + 1 + i];
                    if (total > 256 or p + 17 + total > seg_data_len) return ERR_PARSE;
                    const ok = if (tc == 0) st.dc_huff[th].buildFromCounts(seg + p + 1, seg + p + 17, total) else st.ac_huff[th].buildFromCounts(seg + p + 1, seg + p + 17, total);
                    if (!ok) return ERR_PARSE;
                    if (tc == 0) st.dc_set[th] = true else st.ac_set[th] = true;
                    p += 17 + total;
                }
            },
            0xdb => {
                var p: usize = 0;
                while (p < seg_data_len) {
                    const pq = seg[p] >> 4;
                    const tq = seg[p] & 15;
                    if (tq > 3 or pq > 1) return ERR_PARSE;
                    const need: usize = if (pq == 0) 65 else 129;
                    if (p + need > seg_data_len) return ERR_PARSE;
                    for (0..64) |i| {
                        st.quant[tq][i] = if (pq == 0) seg[p + 1 + i] else rd16be(seg + p + 1 + i * 2);
                    }
                    st.quant_set[tq] = true;
                    p += need;
                }
            },
            0xdd => {
                if (seg_data_len < 2) return ERR_PARSE;
                st.restart_interval = rd16be(seg);
            },
            0xe1 => {
                if (seg_data_len >= 6 and memEq(seg, "Exif\x00\x00")) {
                    st.orientation = exifOrientation(seg, seg_data_len);
                }
            },
            0xe2 => {
                if (seg_data_len > 14 and memEq(seg, "ICC_PROFILE\x00")) {
                    const seq = seg[12];
                    const total = seg[13];
                    if (seq >= 1 and total >= 1 and seq <= total and !st.icc_parts[seq - 1]) {
                        if (st.icc_total != 0 and st.icc_total != total) st.icc_invalid = true;
                        st.icc_total = total;
                        st.icc_parts[seq - 1] = true;
                        if (seq != st.icc_seen + 1) st.icc_ordered = false;
                        st.icc_seen += 1;
                        st.icc_part_off[seq - 1] = st.icc.len;
                        st.icc_part_len[seq - 1] = seg_data_len - 14;
                        if (st.icc.len + (seg_data_len - 14) > 16777216 or !st.icc.append(seg + 14, seg_data_len - 14)) {
                            st.icc_invalid = true;
                        }
                    }
                }
            },
            0xee => {
                if (seg_data_len >= 12 and memEq(seg, "Adobe")) {
                    st.adobe_transform = seg[11];
                }
            },
            0xda => {
                if (!st.have_sof) return ERR_PARSE;
                if (seg_data_len < 1) return ERR_PARSE;
                var scan = ScanInfo{};
                scan.nscan = seg[0];
                if (scan.nscan < 1 or scan.nscan > 4) return ERR_PARSE;
                if (seg_data_len < 1 + scan.nscan * 2 + 3) return ERR_PARSE;
                for (0..scan.nscan) |i| {
                    const cid = seg[1 + i * 2];
                    const tables = seg[2 + i * 2];
                    var found: ?usize = null;
                    for (0..st.ncomp) |ci| {
                        if (st.comp[ci].id == cid) found = ci;
                    }
                    const ci = found orelse return ERR_PARSE;
                    scan.comp_idx[i] = ci;
                    st.comp[ci].dc_table = tables >> 4;
                    st.comp[ci].ac_table = tables & 15;
                    if (st.comp[ci].dc_table > 3 or st.comp[ci].ac_table > 3) return ERR_PARSE;
                }
                const tail = seg + 1 + scan.nscan * 2;
                scan.ss = tail[0];
                scan.se = tail[1];
                scan.ah = tail[2] >> 4;
                scan.al = tail[2] & 15;
                if (!st.progressive and !st.lossless) {
                    scan.ss = 0;
                    scan.se = 63;
                    scan.ah = 0;
                    scan.al = 0;
                }
                var end_pos: usize = 0;
                var scan_mask: u8 = 0;
                for (0..scan.nscan) |si| scan_mask |= @as(u8, 1) << @intCast(scan.comp_idx[si]);
                if (@popCount(scan_mask) != scan.nscan) return ERR_PARSE;
                const scan_covers_all = scan.nscan == st.ncomp and scan_mask == (@as(u8, 1) << @intCast(st.ncomp)) - 1;
                const stream_eligible = stream_segments_ok and !st.progressive and !st.lossless and scan_covers_all;
                if (stream_eligible) {
                    const out_w_s = (st.w + st.scale - 1) / st.scale;
                    const out_h_s = (st.h + st.scale - 1) / st.scale;
                    const fit_s = fitDims(out_w_s, out_h_s, max_w, max_h);
                    jpegIccRebuild(st);
                    var stream_xf = ColorXform{};
                    if (st.icc.len > 0 and st.icc.ptr != null) {
                        _ = colorFromIcc(&stream_xf, st.icc.ptr.?, st.icc.len);
                    }
                    const stream_pixels = singleFrameImage(out, 2, fit_s[0], fit_s[1]) orelse return ERR_OOM;
                    const nn: usize = 8 / st.scale;
                    for (0..st.ncomp) |ci| st.comp[ci].ring_rows = 3 * st.comp[ci].v * nn;
                    st.ring_mode = true;
                    var rc_s: c_int = ERR_OOM;
                    if (jpegFastStreamEligible(st)) {
                        if (jpegMakeFastConv(st, stream_xf, stream_pixels, out_w_s, out_h_s, fit_s[0], fit_s[1])) |conv_val| {
                            var conv = conv_val;
                            st.stream_ctx = &conv;
                            st.stream_hook = JpegStreamConv.hook;
                            rc_s = jpegDecodeScan(st, data, len, pos + seg_len, &scan, &end_pos);
                            st.stream_hook = null;
                            st.stream_ctx = null;
                            if (rc_s == OK) {
                                conv.convertUpTo(1 << 30);
                                if (conv.scaled) conv.box.?.finish();
                            }
                            conv.deinit();
                        }
                    } else {
                        var conv = JpegRowConv{
                            .st = st,
                            .xf = stream_xf,
                            .pixels = stream_pixels,
                            .out_w = out_w_s,
                            .out_h = out_h_s,
                            .scaled = fit_s[0] < out_w_s or fit_s[1] < out_h_s,
                        };
                        var conv_ok = true;
                        if (conv.scaled) {
                            conv.box = BoxDown.init(out_w_s, out_h_s, fit_s[0], fit_s[1], stream_pixels);
                            if (conv.box == null) conv_ok = false;
                            if (conv_ok) {
                                conv.row = allocBytes(out_w_s * 4);
                                if (conv.row == null) conv_ok = false;
                            }
                        }
                        if (conv_ok) {
                            st.stream_ctx = &conv;
                            st.stream_hook = JpegRowConv.hook;
                            rc_s = jpegDecodeScan(st, data, len, pos + seg_len, &scan, &end_pos);
                            st.stream_hook = null;
                            st.stream_ctx = null;
                            if (rc_s == OK) {
                                conv.convertUpTo(1 << 30);
                                if (conv.scaled) conv.box.?.finish();
                            }
                        }
                        conv.deinit();
                    }
                    if (rc_s != OK) {
                        imageFreeRaw(out);
                        return rc_s;
                    }
                    const orc_s = applyOrientation(out, st.orientation);
                    if (orc_s != OK) {
                        imageFreeRaw(out);
                        return orc_s;
                    }
                    return OK;
                }
                const rc = if (st.lossless) jpegDecodeScanLossless(st, data, len, pos + seg_len, &scan, &end_pos) else jpegDecodeScan(st, data, len, pos + seg_len, &scan, &end_pos);
                if (rc != OK) return rc;
                st.scanned_mask |= scan_mask;
                pos = end_pos;
                continue;
            },
            0xc5, 0xc6, 0xc7, 0xc9, 0xca, 0xcb, 0xcd, 0xce, 0xcf => {
                return ERR_UNSUPPORTED;
            },
            else => {},
        }
        pos += seg_len;
    }
    if (!st.have_sof or !st.got_scan) return ERR_PARSE;
    if (st.scanned_mask != (@as(u8, 1) << @intCast(st.ncomp)) - 1) return ERR_PARSE;
    if (!st.lossless) {
        for (0..st.ncomp) |ci| {
            if (!st.quant_set[st.comp[ci].tq]) return ERR_PARSE;
        }
    }
    const out_w = (st.w + st.scale - 1) / st.scale;
    const out_h = (st.h + st.scale - 1) / st.scale;
    const fit = fitDims(out_w, out_h, max_w, max_h);
    var jpg_xf = ColorXform{};
    jpegIccRebuild(st);
    if (st.icc.len > 0 and st.icc.ptr != null) {
        _ = colorFromIcc(&jpg_xf, st.icc.ptr.?, st.icc.len);
    }
    if (jpg_xf.lut_kind == 0) st.icc.deinit();
    jpegCoeffRepackSparse(st);
    const pixels = singleFrameImage(out, 2, fit[0], fit[1]) orelse return ERR_OOM;
    const jpg_scaled = fit[0] < out_w or fit[1] < out_h;
    var jpg_box: ?BoxDown = null;
    defer if (jpg_box) |*b| b.deinit();
    var jpg_row: ?[*]u8 = null;
    defer freePtr(jpg_row);
    if (jpg_scaled) {
        jpg_box = BoxDown.init(out_w, out_h, fit[0], fit[1], pixels) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
        jpg_row = allocBytes(out_w * 4) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
    }
    if (st.progressive) {
        var rc_p: c_int = ERR_OOM;
        if (jpg_box) |*b| b.deinit();
        jpg_box = null;
        freePtr(jpg_row);
        jpg_row = null;
        if (jpegFastStreamEligible(st)) {
            if (jpegMakeFastConv(st, jpg_xf, pixels, out_w, out_h, fit[0], fit[1])) |conv_val| {
                var conv = conv_val;
                rc_p = jpegProgressiveBands(st, &conv);
                if (rc_p == OK and conv.scaled) conv.box.?.finish();
                conv.deinit();
            }
        } else {
            var conv = JpegRowConv{
                .st = st,
                .xf = jpg_xf,
                .pixels = pixels,
                .out_w = out_w,
                .out_h = out_h,
                .scaled = jpg_scaled,
            };
            var conv_ok = true;
            if (conv.scaled) {
                conv.box = BoxDown.init(out_w, out_h, fit[0], fit[1], pixels);
                if (conv.box == null) conv_ok = false;
                if (conv_ok) {
                    conv.row = allocBytes(out_w * 4);
                    if (conv.row == null) conv_ok = false;
                }
            }
            if (conv_ok) {
                rc_p = jpegProgressiveBands(st, &conv);
                if (rc_p == OK and conv.scaled) conv.box.?.finish();
            }
            conv.deinit();
        }
        if (rc_p != OK) {
            imageFreeRaw(out);
            return rc_p;
        }
        const orc_p = applyOrientation(out, st.orientation);
        if (orc_p != OK) {
            imageFreeRaw(out);
            return orc_p;
        }
        return OK;
    }
    const is_rgb_ids = st.ncomp == 3 and st.comp[0].id == 'R' and st.comp[1].id == 'G' and st.comp[2].id == 'B';
    if (st.scale == 1 and st.precision == 8 and st.ncomp == 3 and !is_rgb_ids and st.adobe_transform != 0 and st.comp[0].h == st.hmax and st.comp[0].v == st.vmax and st.comp[1].h == st.comp[2].h and st.comp[1].v == st.comp[2].v and st.hmax % st.comp[1].h == 0 and st.vmax % st.comp[1].v == 0) {
        const rh: i32 = @intCast(st.hmax / st.comp[1].h);
        const rv: i32 = @intCast(st.vmax / st.comp[1].v);
        if ((rh == 1 or rh == 2 or rh == 4) and (rv == 1 or rv == 2 or rv == 4)) {
            const yp = st.comp[0].plane.?;
            const ypw = st.comp[0].plane_w;
            const cbp = st.comp[1].plane.?;
            const crp = st.comp[2].plane.?;
            const cpw: i32 = @intCast(st.comp[1].plane_w);
            const cph: i32 = @intCast(st.comp[1].plane_h);
            const cx_raw = allocBytes(out_w * 8) orelse {
                imageFreeRaw(out);
                return ERR_OOM;
            };
            defer freePtr(cx_raw);
            const cx0: [*]i32 = @ptrCast(@alignCast(cx_raw));
            const ctx: [*]i32 = cx0 + out_w;
            for (0..out_w) |x| {
                const num: i32 = (2 * @as(i32, @intCast(x)) + 1) - rh;
                const den: i32 = 2 * rh;
                var q = @divFloor(num, den);
                const rem = num - q * den;
                var t: i32 = @divTrunc(rem * 256, den);
                if (q < 0) {
                    q = 0;
                    t = 0;
                }
                if (q >= cpw - 1) {
                    q = cpw - 1;
                    t = 0;
                }
                cx0[x] = q;
                ctx[x] = t;
            }
            for (0..out_h) |y| {
                const numy: i32 = (2 * @as(i32, @intCast(y)) + 1) - rv;
                const deny: i32 = 2 * rv;
                var qy = @divFloor(numy, deny);
                const remy = numy - qy * deny;
                var ty: i32 = @divTrunc(remy * 256, deny);
                if (qy < 0) {
                    qy = 0;
                    ty = 0;
                }
                if (qy >= cph - 1) {
                    qy = cph - 1;
                    ty = 0;
                }
                const crow0: usize = @intCast(qy * cpw);
                const crow1: usize = @intCast(@min(qy + 1, cph - 1) * cpw);
                const wy0 = 256 - ty;
                for (0..out_w) |x| {
                    const yv: i32 = yp[y * ypw + x];
                    const qx: usize = @intCast(cx0[x]);
                    const qx1: usize = @intCast(@min(cx0[x] + 1, cpw - 1));
                    const tx = ctx[x];
                    const wx0 = 256 - tx;
                    const cb = ((@as(i32, cbp[crow0 + qx]) * wx0 + @as(i32, cbp[crow0 + qx1]) * tx) * wy0 + (@as(i32, cbp[crow1 + qx]) * wx0 + @as(i32, cbp[crow1 + qx1]) * tx) * ty + 32768) >> 16;
                    const cr = ((@as(i32, crp[crow0 + qx]) * wx0 + @as(i32, crp[crow0 + qx1]) * tx) * wy0 + (@as(i32, crp[crow1 + qx]) * wx0 + @as(i32, crp[crow1 + qx1]) * tx) * ty + 32768) >> 16;
                    const cbd = cb - 128;
                    const crd = cr - 128;
                    const dp = if (jpg_scaled) jpg_row.? + x * 4 else pixels + (y * out_w + x) * 4;
                    dp[0] = clampByte(yv + ((22970 * crd + 8192) >> 14));
                    dp[1] = clampByte(yv + ((-5638 * cbd - 11700 * crd + 8192) >> 14));
                    dp[2] = clampByte(yv + ((29032 * cbd + 8192) >> 14));
                    dp[3] = 255;
                }
                if (jpg_scaled) {
                    applyColorXformRow(jpg_row.?, out_w, &jpg_xf);
                    jpg_box.?.feedRow(y, jpg_row.?);
                } else {
                    applyColorXformRow(pixels + y * out_w * 4, out_w, &jpg_xf);
                }
            }
            if (jpg_scaled) jpg_box.?.finish();
            const orc2 = applyOrientation(out, st.orientation);
            if (orc2 != OK) {
                imageFreeRaw(out);
                return orc2;
            }
            return OK;
        }
    }
    for (0..out_h) |y| {
        for (0..out_w) |x| {
            const dp = if (jpg_scaled) jpg_row.? + x * 4 else pixels + (y * out_w + x) * 4;
            if (st.ncomp == 1) {
                const g = clampByteF(jpegSampleComp(st, 0, x, y, out_w, out_h));
                dp[0] = g;
                dp[1] = g;
                dp[2] = g;
                dp[3] = 255;
            } else if (st.ncomp == 3) {
                const s0 = jpegSampleComp(st, 0, x, y, out_w, out_h);
                const s1 = jpegSampleComp(st, 1, x, y, out_w, out_h);
                const s2 = jpegSampleComp(st, 2, x, y, out_w, out_h);
                if (is_rgb_ids or st.adobe_transform == 0) {
                    dp[0] = clampByteF(s0);
                    dp[1] = clampByteF(s1);
                    dp[2] = clampByteF(s2);
                } else {
                    const cb = s1 - 128.0;
                    const cr = s2 - 128.0;
                    dp[0] = clampByteF(s0 + 1.402 * cr);
                    dp[1] = clampByteF(s0 - 0.344136286 * cb - 0.714136286 * cr);
                    dp[2] = clampByteF(s0 + 1.772 * cb);
                }
                dp[3] = 255;
            } else {
                const s0 = jpegSampleComp(st, 0, x, y, out_w, out_h);
                const s1 = jpegSampleComp(st, 1, x, y, out_w, out_h);
                const s2 = jpegSampleComp(st, 2, x, y, out_w, out_h);
                const s3 = jpegSampleComp(st, 3, x, y, out_w, out_h);
                var cc: f32 = 0;
                var mm: f32 = 0;
                var yy: f32 = 0;
                if (st.adobe_transform == 2) {
                    const cb = s1 - 128.0;
                    const cr = s2 - 128.0;
                    cc = 255.0 - (s0 + 1.402 * cr);
                    mm = 255.0 - (s0 - 0.344136286 * cb - 0.714136286 * cr);
                    yy = 255.0 - (s0 + 1.772 * cb);
                } else {
                    cc = 255.0 - s0;
                    mm = 255.0 - s1;
                    yy = 255.0 - s2;
                }
                const kk = 255.0 - s3;
                dp[0] = clampByteF((255.0 - cc) * (255.0 - kk) / 255.0);
                dp[1] = clampByteF((255.0 - mm) * (255.0 - kk) / 255.0);
                dp[2] = clampByteF((255.0 - yy) * (255.0 - kk) / 255.0);
                dp[3] = 255;
            }
        }
        if (jpg_scaled) {
            applyColorXformRow(jpg_row.?, out_w, &jpg_xf);
            jpg_box.?.feedRow(y, jpg_row.?);
        } else {
            applyColorXformRow(pixels + y * out_w * 4, out_w, &jpg_xf);
        }
    }
    if (jpg_scaled) jpg_box.?.finish();
    const orc = applyOrientation(out, st.orientation);
    if (orc != OK) {
        imageFreeRaw(out);
        return orc;
    }
    return OK;
}

const WebpGroup = struct {
    h: [5]Huff = @splat(.{}),
};

fn webpReadHuff(r: *LsbReader, alphabet: usize, out_h: *Huff) bool {
    out_h.* = Huff{};
    const simple = r.readBits(1);
    if (r.err) return false;
    if (simple != 0) {
        const num_symbols: usize = @as(usize, r.readBits(1)) + 1;
        const is_8bits = r.readBits(1);
        const sym0: u32 = if (is_8bits != 0) r.readBits(8) else r.readBits(1);
        if (r.err) return false;
        if (sym0 >= alphabet) return false;
        if (num_symbols == 1) {
            out_h.empty = false;
            out_h.single = @intCast(sym0);
            out_h.counts[0] = 1;
            out_h.symbols[0] = @intCast(sym0);
            out_h.nsym = 1;
            return true;
        }
        const sym1 = r.readBits(8);
        if (r.err or sym1 >= alphabet) return false;
        var lengths: [1024]u8 = @splat(0);
        lengths[sym0] = 1;
        lengths[sym1] = 1;
        return out_h.build(&lengths, alphabet, false);
    }
    const num_cl: usize = @as(usize, r.readBits(4)) + 4;
    const order = [19]u8{ 17, 18, 0, 1, 2, 3, 4, 5, 16, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 };
    var cl_lengths: [19]u8 = @splat(0);
    for (0..num_cl) |i| {
        cl_lengths[order[i]] = @intCast(r.readBits(3));
    }
    if (r.err) return false;
    var cl_huff = Huff{};
    if (!cl_huff.buildEx(&cl_lengths, 19, false, false)) return false;
    if (cl_huff.nsym == 1) {
        cl_huff.counts = @splat(0);
        cl_huff.counts[0] = 1;
    }
    var max_symbol: usize = alphabet;
    if (r.readBits(1) != 0) {
        const length_nbits: u32 = 2 + 2 * r.readBits(3);
        max_symbol = 2 + @as(usize, r.readBits(length_nbits));
    }
    if (r.err) return false;
    var lengths: [1024]u8 = @splat(0);
    if (alphabet > 1024) return false;
    var i: usize = 0;
    var prev_len: u8 = 8;
    var remaining: usize = max_symbol;
    while (i < alphabet and remaining > 0) {
        const sym = cl_huff.decode(r);
        if (sym < 0) return false;
        remaining -= 1;
        if (sym < 16) {
            lengths[i] = @intCast(sym);
            if (sym != 0) prev_len = @intCast(sym);
            i += 1;
        } else if (sym == 16) {
            var rep: usize = @as(usize, r.readBits(2)) + 3;
            if (r.err) return false;
            if (i + rep > alphabet) rep = alphabet - i;
            for (0..rep) |_| {
                lengths[i] = prev_len;
                i += 1;
            }
        } else if (sym == 17) {
            var rep: usize = @as(usize, r.readBits(3)) + 3;
            if (r.err) return false;
            if (i + rep > alphabet) rep = alphabet - i;
            i += rep;
        } else if (sym == 18) {
            var rep: usize = @as(usize, r.readBits(7)) + 11;
            if (r.err) return false;
            if (i + rep > alphabet) rep = alphabet - i;
            i += rep;
        } else return false;
    }
    if (!out_h.buildEx(&lengths, alphabet, true, false)) return false;
    if (out_h.nsym == 1) {
        out_h.counts = @splat(0);
        out_h.counts[0] = 1;
    }
    return true;
}

fn webpPlaneDist(code: usize, width: usize) ?usize {
    if (code > 120) return code - 120;
    if (code == 0) return null;
    const map = [120][2]i32{ .{ 0, 1 }, .{ 1, 0 }, .{ 1, 1 }, .{ -1, 1 }, .{ 0, 2 }, .{ 2, 0 }, .{ 1, 2 }, .{ -1, 2 }, .{ 2, 1 }, .{ -2, 1 }, .{ 2, 2 }, .{ -2, 2 }, .{ 0, 3 }, .{ 3, 0 }, .{ 1, 3 }, .{ -1, 3 }, .{ 3, 1 }, .{ -3, 1 }, .{ 2, 3 }, .{ -2, 3 }, .{ 3, 2 }, .{ -3, 2 }, .{ 0, 4 }, .{ 4, 0 }, .{ 1, 4 }, .{ -1, 4 }, .{ 4, 1 }, .{ -4, 1 }, .{ 3, 3 }, .{ -3, 3 }, .{ 2, 4 }, .{ -2, 4 }, .{ 4, 2 }, .{ -4, 2 }, .{ 0, 5 }, .{ 3, 4 }, .{ -3, 4 }, .{ 4, 3 }, .{ -4, 3 }, .{ 5, 0 }, .{ 1, 5 }, .{ -1, 5 }, .{ 5, 1 }, .{ -5, 1 }, .{ 2, 5 }, .{ -2, 5 }, .{ 5, 2 }, .{ -5, 2 }, .{ 4, 4 }, .{ -4, 4 }, .{ 3, 5 }, .{ -3, 5 }, .{ 5, 3 }, .{ -5, 3 }, .{ 0, 6 }, .{ 6, 0 }, .{ 1, 6 }, .{ -1, 6 }, .{ 6, 1 }, .{ -6, 1 }, .{ 2, 6 }, .{ -2, 6 }, .{ 6, 2 }, .{ -6, 2 }, .{ 4, 5 }, .{ -4, 5 }, .{ 5, 4 }, .{ -5, 4 }, .{ 3, 6 }, .{ -3, 6 }, .{ 6, 3 }, .{ -6, 3 }, .{ 0, 7 }, .{ 7, 0 }, .{ 1, 7 }, .{ -1, 7 }, .{ 5, 5 }, .{ -5, 5 }, .{ 7, 1 }, .{ -7, 1 }, .{ 4, 6 }, .{ -4, 6 }, .{ 6, 4 }, .{ -6, 4 }, .{ 2, 7 }, .{ -2, 7 }, .{ 7, 2 }, .{ -7, 2 }, .{ 3, 7 }, .{ -3, 7 }, .{ 7, 3 }, .{ -7, 3 }, .{ 5, 6 }, .{ -5, 6 }, .{ 6, 5 }, .{ -6, 5 }, .{ 8, 0 }, .{ 4, 7 }, .{ -4, 7 }, .{ 7, 4 }, .{ -7, 4 }, .{ 8, 1 }, .{ 8, 2 }, .{ 6, 6 }, .{ -6, 6 }, .{ 8, 3 }, .{ 5, 7 }, .{ -5, 7 }, .{ 7, 5 }, .{ -7, 5 }, .{ 8, 4 }, .{ 6, 7 }, .{ -6, 7 }, .{ 7, 6 }, .{ -7, 6 }, .{ 8, 5 }, .{ 7, 7 }, .{ -7, 7 }, .{ 8, 6 }, .{ 8, 7 } };
    const pr = map[code - 1];
    const dist: i64 = @as(i64, pr[1]) * @as(i64, @intCast(width)) + pr[0];
    if (dist < 1) return 1;
    return @intCast(dist);
}

const webp_len_base = [24]u16{ 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073 };
const webp_len_extra = [24]u8{ 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10 };
const webp_dist_base = [40]u32{ 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577, 32769, 49153, 65537, 98305, 131073, 196609, 262145, 393217, 524289, 786433 };
const webp_dist_extra = [40]u8{ 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, 14, 14, 15, 15, 16, 16, 17, 17, 18, 18 };

fn webpDecodePixels(r: *LsbReader, w: usize, h: usize, level0: bool, out_pixels: *?[*]u32) c_int {
    out_pixels.* = null;
    var transforms: [4]struct {
        kind: u8 = 0,
        size_bits: u32 = 0,
        tile_w: usize = 0,
        tile_h: usize = 0,
        tile: ?[*]u32 = null,
        palette: ?[*]u32 = null,
        palette_len: usize = 0,
        before_w: usize = 0,
        before_h: usize = 0,
    } = @splat(.{});
    var ntransforms: usize = 0;
    defer {
        for (0..ntransforms) |i| {
            freePtr(transforms[i].tile);
            freePtr(transforms[i].palette);
        }
    }
    var cur_w = w;
    const cur_h = h;
    if (level0) {
        while (r.readBits(1) != 0) {
            if (r.err or ntransforms >= 4) return ERR_PARSE;
            const kind: u8 = @intCast(r.readBits(2));
            for (0..ntransforms) |i| {
                if (transforms[i].kind == kind) return ERR_PARSE;
            }
            var tr = &transforms[ntransforms];
            tr.kind = kind;
            tr.before_w = cur_w;
            tr.before_h = cur_h;
            if (kind == 0 or kind == 1) {
                tr.size_bits = r.readBits(3) + 2;
                if (r.err) return ERR_PARSE;
                tr.tile_w = (cur_w + (@as(usize, 1) << @intCast(tr.size_bits)) - 1) >> @intCast(tr.size_bits);
                tr.tile_h = (cur_h + (@as(usize, 1) << @intCast(tr.size_bits)) - 1) >> @intCast(tr.size_bits);
                var tile: ?[*]u32 = null;
                const rc = webpDecodePixels(r, tr.tile_w, tr.tile_h, false, &tile);
                if (rc != OK) return rc;
                tr.tile = tile;
            } else if (kind == 3) {
                const num_colors: usize = @as(usize, r.readBits(8)) + 1;
                if (r.err or num_colors > 256) return ERR_PARSE;
                var pal: ?[*]u32 = null;
                const rc = webpDecodePixels(r, num_colors, 1, false, &pal);
                if (rc != OK) return rc;
                tr.palette = pal;
                tr.palette_len = num_colors;
                var i: usize = 1;
                while (i < num_colors) : (i += 1) {
                    const prev = pal.?[i - 1];
                    const cur = pal.?[i];
                    var sum: u32 = 0;
                    for (0..4) |ch| {
                        const sh: u5 = @intCast(ch * 8);
                        const v: u32 = (((prev >> sh) & 0xff) + ((cur >> sh) & 0xff)) & 0xff;
                        sum |= v << sh;
                    }
                    pal.?[i] = sum;
                }
                if (num_colors <= 16) {
                    const bits: usize = if (num_colors <= 2) 1 else if (num_colors <= 4) 2 else 4;
                    const per_byte = 8 / bits;
                    cur_w = (cur_w + per_byte - 1) / per_byte;
                }
            }
            ntransforms += 1;
        }
        if (r.err) return ERR_PARSE;
    }
    var cache_bits: u32 = 0;
    if (r.readBits(1) != 0) {
        cache_bits = r.readBits(4);
        if (r.err or cache_bits == 0 or cache_bits > 11) return ERR_PARSE;
    }
    const cache_size: usize = if (cache_bits == 0) 0 else @as(usize, 1) << @intCast(cache_bits);
    var meta: ?[*]u32 = null;
    defer if (meta != null) freePtr(meta);
    var meta_bits: u32 = 0;
    var meta_w: usize = 0;
    var num_groups: usize = 1;
    if (level0 and r.readBits(1) != 0) {
        meta_bits = r.readBits(3) + 2;
        if (r.err) return ERR_PARSE;
        meta_w = (cur_w + (@as(usize, 1) << @intCast(meta_bits)) - 1) >> @intCast(meta_bits);
        const meta_h = (cur_h + (@as(usize, 1) << @intCast(meta_bits)) - 1) >> @intCast(meta_bits);
        const rc = webpDecodePixels(r, meta_w, meta_h, false, &meta);
        if (rc != OK) return rc;
        var max_group: usize = 0;
        for (0..meta_w * meta_h) |i| {
            const g: usize = (meta.?[i] >> 8) & 0xffff;
            if (g > max_group) max_group = g;
        }
        num_groups = max_group + 1;
        if (num_groups > 4096) return ERR_PARSE;
    }
    if (r.err) return ERR_PARSE;
    var group_remap: ?[*]i32 = null;
    defer freePtr(group_remap);
    var used_groups: usize = num_groups;
    if (meta) |mp| {
        const remap_raw = allocBytes(num_groups * @sizeOf(i32)) orelse return ERR_OOM;
        group_remap = @ptrCast(@alignCast(remap_raw));
        for (0..num_groups) |g| group_remap.?[g] = -1;
        used_groups = 0;
        for (0..meta_w * ((cur_h + (@as(usize, 1) << @intCast(meta_bits)) - 1) >> @intCast(meta_bits))) |i| {
            const g: usize = (mp[i] >> 8) & 0xffff;
            if (g < num_groups and group_remap.?[g] < 0) {
                group_remap.?[g] = @intCast(used_groups);
                used_groups += 1;
            }
        }
    }
    var groups_raw: ?[*]u8 = allocZero((used_groups + 1) * @sizeOf(WebpGroup)) orelse return ERR_OOM;
    defer freePtr(groups_raw);
    const groups: [*]WebpGroup = @ptrCast(@alignCast(groups_raw.?));
    for (0..num_groups) |g| {
        const target: *WebpGroup = if (group_remap) |rm| (if (rm[g] >= 0) &groups[@intCast(rm[g])] else &groups[used_groups]) else &groups[g];
        target.* = WebpGroup{};
        const alphabets = [5]usize{ 256 + 24 + cache_size, 256, 256, 256, 40 };
        for (0..5) |ci| {
            if (!webpReadHuff(r, alphabets[ci], &target.h[ci])) return ERR_PARSE;
        }
    }
    const total = mulOk(cur_w, cur_h) orelse return ERR_INVALID;
    if (total > MAX_PIXELS) return ERR_INVALID;
    const pix_cap = @max(total, w * h);
    const pix_raw = allocBytes(pix_cap * 4) orelse return ERR_OOM;
    const pix: [*]u32 = @ptrCast(@alignCast(pix_raw));
    var cache: [2048]u32 = @splat(0);
    var pos: usize = 0;
    var pos_x: usize = 0;
    var pos_y: usize = 0;
    while (pos < total) {
        const x = pos_x;
        const y = pos_y;
        var gidx: usize = 0;
        if (meta) |mp| {
            gidx = (mp[(y >> @intCast(meta_bits)) * meta_w + (x >> @intCast(meta_bits))] >> 8) & 0xffff;
            if (gidx >= num_groups) {
                freePtr(pix);
                return ERR_PARSE;
            }
            if (group_remap) |rm| gidx = @intCast(rm[gidx]);
        }
        const grp = &groups[gidx];
        const code0 = grp.h[0].decode(r);
        if (code0 < 0) {
            freePtr(pix);
            return ERR_PARSE;
        }
        if (code0 < 256) {
            const red = grp.h[1].decode(r);
            const blue = grp.h[2].decode(r);
            const alpha = grp.h[3].decode(r);
            if (red < 0 or blue < 0 or alpha < 0 or red > 255 or blue > 255 or alpha > 255) {
                freePtr(pix);
                return ERR_PARSE;
            }
            const argb: u32 = (@as(u32, @intCast(alpha)) << 24) | (@as(u32, @intCast(red)) << 16) | (@as(u32, @intCast(code0)) << 8) | @as(u32, @intCast(blue));
            pix[pos] = argb;
            pos += 1;
            pos_x += 1;
            if (pos_x >= cur_w) {
                pos_x = 0;
                pos_y += 1;
            }
            if (cache_size != 0) {
                const hidx: usize = @intCast((0x1e35a7bd *% argb) >> @intCast(32 - cache_bits));
                cache[hidx] = argb;
            }
        } else if (code0 < 256 + 24) {
            const li: usize = @intCast(code0 - 256);
            var length: usize = webp_len_base[li];
            if (webp_len_extra[li] != 0) length += r.readBits(webp_len_extra[li]);
            const dcode = grp.h[4].decode(r);
            if (dcode < 0 or dcode >= 40 or r.err) {
                freePtr(pix);
                return ERR_PARSE;
            }
            var dist_code: usize = webp_dist_base[@intCast(dcode)];
            if (webp_dist_extra[@intCast(dcode)] != 0) dist_code += r.readBits(webp_dist_extra[@intCast(dcode)]);
            if (r.err) {
                freePtr(pix);
                return ERR_PARSE;
            }
            const dist = webpPlaneDist(dist_code, cur_w) orelse {
                freePtr(pix);
                return ERR_PARSE;
            };
            if (dist == 0 or dist > pos or pos + length > total) {
                freePtr(pix);
                return ERR_PARSE;
            }
            if (cache_size != 0) {
                for (0..@min(length, dist)) |k| {
                    const argb = pix[pos - dist + k];
                    const hidx: usize = @intCast((0x1e35a7bd *% argb) >> @intCast(32 - cache_bits));
                    cache[hidx] = argb;
                }
            }
            if (dist >= length) {
                _ = c.memcpy(pix + pos, pix + pos - dist, length * 4);
            } else {
                var filled: usize = 0;
                while (filled < length) {
                    const chunk = @min(dist, length - filled);
                    _ = c.memcpy(pix + pos + filled, pix + pos - dist, chunk * 4);
                    filled += chunk;
                }
            }
            pos += length;
            if (cur_w > 0) {
                pos_y = pos / cur_w;
                pos_x = pos % cur_w;
            }
        } else {
            const cidx: usize = @intCast(code0 - 256 - 24);
            if (cidx >= cache_size) {
                freePtr(pix);
                return ERR_PARSE;
            }
            const argb = cache[cidx];
            pix[pos] = argb;
            pos += 1;
            pos_x += 1;
            if (pos_x >= cur_w) {
                pos_x = 0;
                pos_y += 1;
            }
            if (cache_size != 0) {
                const hidx: usize = @intCast((0x1e35a7bd *% argb) >> @intCast(32 - cache_bits));
                cache[hidx] = argb;
            }
        }
    }
    freePtr(groups_raw);
    groups_raw = null;
    freePtr(meta);
    meta = null;
    var cur_pix = pix;
    var work_w = cur_w;
    var work_h = cur_h;
    var ti = ntransforms;
    while (ti > 0) {
        ti -= 1;
        const tr = &transforms[ti];
        if (tr.kind == 2) {
            for (0..work_w * work_h) |i| {
                const argb = cur_pix[i];
                const g = (argb >> 8) & 0xff;
                const rr = (((argb >> 16) & 0xff) + g) & 0xff;
                const bb = ((argb & 0xff) + g) & 0xff;
                cur_pix[i] = (argb & 0xff00ff00) | (rr << 16) | bb;
            }
        } else if (tr.kind == 3) {
            const pal = tr.palette orelse {
                freePtr(cur_pix);
                return ERR_PARSE;
            };
            const new_w = tr.before_w;
            const new_h = tr.before_h;
            if (tr.palette_len <= 16) {
                const bits: usize = if (tr.palette_len <= 2) 1 else if (tr.palette_len <= 4) 2 else 4;
                const per_byte = 8 / bits;
                const mask: u32 = (@as(u32, 1) << @intCast(bits)) - 1;
                var yy = new_h;
                while (yy > 0) {
                    yy -= 1;
                    var xx = new_w;
                    while (xx > 0) {
                        xx -= 1;
                        const packed_flags = cur_pix[yy * work_w + xx / per_byte];
                        const green = (packed_flags >> 8) & 0xff;
                        const slot = xx % per_byte;
                        const shift: u5 = @intCast(bits * slot);
                        const idx: usize = (green >> shift) & mask;
                        cur_pix[yy * new_w + xx] = if (idx < tr.palette_len) pal[idx] else 0;
                    }
                }
            } else {
                for (0..new_w * new_h) |i| {
                    const idx: usize = (cur_pix[i] >> 8) & 0xff;
                    cur_pix[i] = if (idx < tr.palette_len) pal[idx] else 0;
                }
            }
            work_w = new_w;
            work_h = new_h;
        } else if (tr.kind == 0) {
            const tile = tr.tile orelse {
                freePtr(cur_pix);
                return ERR_PARSE;
            };
            for (0..work_h) |y| {
                for (0..work_w) |x| {
                    const idx = y * work_w + x;
                    const mode: usize = (tile[(y >> @intCast(tr.size_bits)) * tr.tile_w + (x >> @intCast(tr.size_bits))] >> 8) & 0xff;
                    if (mode > 13) {
                        freePtr(cur_pix);
                        return ERR_PARSE;
                    }
                    var pred: u32 = 0xff000000;
                    if (x == 0 and y == 0) {
                        pred = 0xff000000;
                    } else if (y == 0) {
                        pred = cur_pix[idx - 1];
                    } else if (x == 0) {
                        pred = cur_pix[idx - work_w];
                    } else {
                        const l = cur_pix[idx - 1];
                        const t = cur_pix[idx - work_w];
                        const tl = cur_pix[idx - work_w - 1];
                        const trr = if (x + 1 < work_w) cur_pix[idx - work_w + 1] else cur_pix[y * work_w];
                        pred = webpPredict(mode, l, t, tl, trr);
                    }
                    const residual = cur_pix[idx];
                    var sum: u32 = 0;
                    for (0..4) |ch| {
                        const sh: u5 = @intCast(ch * 8);
                        const v: u32 = (((pred >> sh) & 0xff) + ((residual >> sh) & 0xff)) & 0xff;
                        sum |= v << sh;
                    }
                    cur_pix[idx] = sum;
                }
            }
        } else if (tr.kind == 1) {
            const tile = tr.tile orelse {
                freePtr(cur_pix);
                return ERR_PARSE;
            };
            for (0..work_h) |y| {
                for (0..work_w) |x| {
                    const idx = y * work_w + x;
                    const code = tile[(y >> @intCast(tr.size_bits)) * tr.tile_w + (x >> @intCast(tr.size_bits))];
                    const g2r: i32 = @as(i8, @bitCast(@as(u8, @intCast(code & 0xff))));
                    const g2b: i32 = @as(i8, @bitCast(@as(u8, @intCast((code >> 8) & 0xff))));
                    const r2b: i32 = @as(i8, @bitCast(@as(u8, @intCast((code >> 16) & 0xff))));
                    const argb = cur_pix[idx];
                    const green_s: i32 = @as(i8, @bitCast(@as(u8, @intCast((argb >> 8) & 0xff))));
                    const new_red: u32 = @intCast((@as(i32, @intCast((argb >> 16) & 0xff)) + ((g2r * green_s) >> 5)) & 0xff);
                    const red_s: i32 = @as(i8, @bitCast(@as(u8, @intCast(new_red))));
                    const new_blue: u32 = @intCast((@as(i32, @intCast(argb & 0xff)) + ((g2b * green_s) >> 5) + ((r2b * red_s) >> 5)) & 0xff);
                    cur_pix[idx] = (argb & 0xff00ff00) | (new_red << 16) | new_blue;
                }
            }
        }
        freePtr(tr.tile);
        tr.tile = null;
        freePtr(tr.palette);
        tr.palette = null;
    }
    if (work_w != w or work_h != h) {
        freePtr(cur_pix);
        return ERR_PARSE;
    }
    out_pixels.* = cur_pix;
    return OK;
}

const Vp8lSink = struct {
    ctx: *anyopaque,
    emit: *const fn (*anyopaque, usize, [*]const u32, usize) bool,
};
const Vp8lStage = struct {
    kind: u8 = 0,
    size_bits: u32 = 0,
    tile_w: usize = 0,
    tile: ?[*]u32 = null,
    palette: ?[*]u32 = null,
    palette_len: usize = 0,
    before_w: usize = 0,
    in_w: usize = 0,
    out_w: usize = 0,
    out_row: ?[*]u32 = null,
    prev_row: ?[*]u32 = null,
};
fn vp8lStageRow(st: *Vp8lStage, y: usize, input: [*]const u32) bool {
    const out_row = st.out_row.?;
    switch (st.kind) {
        2 => {
            for (0..st.in_w) |x| {
                const argb = input[x];
                const g = (argb >> 8) & 0xff;
                const rr = (((argb >> 16) & 0xff) + g) & 0xff;
                const bb = ((argb & 0xff) + g) & 0xff;
                out_row[x] = (argb & 0xff00ff00) | (rr << 16) | bb;
            }
        },
        3 => {
            const pal = st.palette orelse return false;
            if (st.palette_len <= 16) {
                const bits: usize = if (st.palette_len <= 2) 1 else if (st.palette_len <= 4) 2 else 4;
                const per_byte = 8 / bits;
                const mask: u32 = (@as(u32, 1) << @intCast(bits)) - 1;
                for (0..st.out_w) |x| {
                    const packed_flags = input[x / per_byte];
                    const green = (packed_flags >> 8) & 0xff;
                    const shift: u5 = @intCast(bits * (x % per_byte));
                    const idx: usize = (green >> shift) & mask;
                    out_row[x] = if (idx < st.palette_len) pal[idx] else 0;
                }
            } else {
                for (0..st.out_w) |x| {
                    const idx: usize = (input[x] >> 8) & 0xff;
                    out_row[x] = if (idx < st.palette_len) pal[idx] else 0;
                }
            }
        },
        0 => {
            const tile = st.tile orelse return false;
            const prev = st.prev_row.?;
            for (0..st.in_w) |x| {
                const mode: usize = (tile[(y >> @intCast(st.size_bits)) * st.tile_w + (x >> @intCast(st.size_bits))] >> 8) & 0xff;
                if (mode > 13) return false;
                var pred: u32 = 0xff000000;
                if (x == 0 and y == 0) {
                    pred = 0xff000000;
                } else if (y == 0) {
                    pred = out_row[x - 1];
                } else if (x == 0) {
                    pred = prev[x];
                } else {
                    const l = out_row[x - 1];
                    const t = prev[x];
                    const tl = prev[x - 1];
                    const trr = if (x + 1 < st.in_w) prev[x + 1] else out_row[0];
                    pred = webpPredict(mode, l, t, tl, trr);
                }
                const residual = input[x];
                var sum: u32 = 0;
                for (0..4) |ch| {
                    const sh: u5 = @intCast(ch * 8);
                    const v: u32 = (((pred >> sh) & 0xff) + ((residual >> sh) & 0xff)) & 0xff;
                    sum |= v << sh;
                }
                out_row[x] = sum;
            }
            _ = c.memcpy(prev, out_row, st.in_w * 4);
        },
        1 => {
            const tile = st.tile orelse return false;
            for (0..st.in_w) |x| {
                const code = tile[(y >> @intCast(st.size_bits)) * st.tile_w + (x >> @intCast(st.size_bits))];
                const g2r: i32 = @as(i8, @bitCast(@as(u8, @intCast(code & 0xff))));
                const g2b: i32 = @as(i8, @bitCast(@as(u8, @intCast((code >> 8) & 0xff))));
                const r2b: i32 = @as(i8, @bitCast(@as(u8, @intCast((code >> 16) & 0xff))));
                const argb = input[x];
                const green_s: i32 = @as(i8, @bitCast(@as(u8, @intCast((argb >> 8) & 0xff))));
                const new_red: u32 = @intCast((@as(i32, @intCast((argb >> 16) & 0xff)) + ((g2r * green_s) >> 5)) & 0xff);
                const red_s: i32 = @as(i8, @bitCast(@as(u8, @intCast(new_red))));
                const new_blue: u32 = @intCast((@as(i32, @intCast(argb & 0xff)) + ((g2b * green_s) >> 5) + ((r2b * red_s) >> 5)) & 0xff);
                out_row[x] = (argb & 0xff00ff00) | (new_red << 16) | new_blue;
            }
        },
        else => return false,
    }
    return true;
}
const Vp8lStream = struct {
    r: LsbReader = .{ .data = undefined, .len = 0 },
    w: usize = 0,
    h: usize = 0,
    cur_w: usize = 0,
    sink: Vp8lSink = undefined,
    stages: [4]Vp8lStage = @splat(.{}),
    ntransforms: usize = 0,
    cache_bits: u32 = 0,
    cache_size: usize = 0,
    meta: ?[*]u32 = null,
    meta_bits: u32 = 0,
    meta_w: usize = 0,
    num_groups: usize = 1,
    group_remap: ?[*]i32 = null,
    groups_raw: ?[*]u8 = null,
    total: usize = 0,
    ring_cap: usize = 0,
    ring_raw: ?[*]u8 = null,
    row_raw: ?[*]u8 = null,
    cache: [2048]u32 = @splat(0),
    pos: usize = 0,
    row_fill: usize = 0,
    row_y: usize = 0,
    run_left: usize = 0,
    run_dist: usize = 0,
    run_single: u32 = 0,
    run_cache_left: usize = 0,
    ring_pos: usize = 0,
    fn deinit(self: *Vp8lStream) void {
        for (0..4) |i| {
            freePtr(self.stages[i].tile);
            freePtr(self.stages[i].palette);
            freePtr(self.stages[i].out_row);
            freePtr(self.stages[i].prev_row);
            self.stages[i].tile = null;
            self.stages[i].palette = null;
            self.stages[i].out_row = null;
            self.stages[i].prev_row = null;
        }
        freePtr(self.meta);
        self.meta = null;
        freePtr(self.group_remap);
        self.group_remap = null;
        freePtr(self.groups_raw);
        self.groups_raw = null;
        freePtr(self.ring_raw);
        self.ring_raw = null;
        freePtr(self.row_raw);
        self.row_raw = null;
    }
    fn init(self: *Vp8lStream, r_in: *LsbReader, w: usize, h: usize, sink: Vp8lSink) c_int {
        self.r = r_in.*;
        self.w = w;
        self.h = h;
        self.sink = sink;
        const r = &self.r;
        var cur_w = w;
        while (r.readBits(1) != 0) {
            if (r.err or self.ntransforms >= 4) return ERR_PARSE;
            const kind: u8 = @intCast(r.readBits(2));
            for (0..self.ntransforms) |i| {
                if (self.stages[i].kind == kind) return ERR_PARSE;
            }
            var tr = &self.stages[self.ntransforms];
            tr.kind = kind;
            tr.before_w = cur_w;
            if (kind == 0 or kind == 1) {
                tr.size_bits = r.readBits(3) + 2;
                if (r.err) return ERR_PARSE;
                tr.tile_w = (cur_w + (@as(usize, 1) << @intCast(tr.size_bits)) - 1) >> @intCast(tr.size_bits);
                const tile_h = (h + (@as(usize, 1) << @intCast(tr.size_bits)) - 1) >> @intCast(tr.size_bits);
                var tile: ?[*]u32 = null;
                const rc = webpDecodePixels(r, tr.tile_w, tile_h, false, &tile);
                if (rc != OK) return rc;
                tr.tile = tile;
            } else if (kind == 3) {
                const num_colors: usize = @as(usize, r.readBits(8)) + 1;
                if (r.err or num_colors > 256) return ERR_PARSE;
                var pal: ?[*]u32 = null;
                const rc = webpDecodePixels(r, num_colors, 1, false, &pal);
                if (rc != OK) return rc;
                tr.palette = pal;
                tr.palette_len = num_colors;
                var i: usize = 1;
                while (i < num_colors) : (i += 1) {
                    const prev = pal.?[i - 1];
                    const cur = pal.?[i];
                    var sum: u32 = 0;
                    for (0..4) |ch| {
                        const sh: u5 = @intCast(ch * 8);
                        const v: u32 = (((prev >> sh) & 0xff) + ((cur >> sh) & 0xff)) & 0xff;
                        sum |= v << sh;
                    }
                    pal.?[i] = sum;
                }
                if (num_colors <= 16) {
                    const bits: usize = if (num_colors <= 2) 1 else if (num_colors <= 4) 2 else 4;
                    const per_byte = 8 / bits;
                    cur_w = (cur_w + per_byte - 1) / per_byte;
                }
            }
            self.ntransforms += 1;
        }
        if (r.err) return ERR_PARSE;
        {
            var stage_w = cur_w;
            var ti = self.ntransforms;
            while (ti > 0) {
                ti -= 1;
                const tr = &self.stages[ti];
                tr.in_w = stage_w;
                tr.out_w = if (tr.kind == 3) tr.before_w else stage_w;
                stage_w = tr.out_w;
                const raw = allocBytes(tr.out_w * 4) orelse return ERR_OOM;
                tr.out_row = @ptrCast(@alignCast(raw));
                if (tr.kind == 0) {
                    const praw = allocZero(tr.in_w * 4) orelse return ERR_OOM;
                    tr.prev_row = @ptrCast(@alignCast(praw));
                }
            }
            if (stage_w != w) return ERR_PARSE;
        }
        self.cur_w = cur_w;
        if (r.readBits(1) != 0) {
            self.cache_bits = r.readBits(4);
            if (r.err or self.cache_bits == 0 or self.cache_bits > 11) return ERR_PARSE;
        }
        self.cache_size = if (self.cache_bits == 0) 0 else @as(usize, 1) << @intCast(self.cache_bits);
        if (r.readBits(1) != 0) {
            self.meta_bits = r.readBits(3) + 2;
            if (r.err) return ERR_PARSE;
            self.meta_w = (cur_w + (@as(usize, 1) << @intCast(self.meta_bits)) - 1) >> @intCast(self.meta_bits);
            const meta_h = (h + (@as(usize, 1) << @intCast(self.meta_bits)) - 1) >> @intCast(self.meta_bits);
            const rc = webpDecodePixels(r, self.meta_w, meta_h, false, &self.meta);
            if (rc != OK) return rc;
            var max_group: usize = 0;
            for (0..self.meta_w * meta_h) |i| {
                const g: usize = (self.meta.?[i] >> 8) & 0xffff;
                if (g > max_group) max_group = g;
            }
            self.num_groups = max_group + 1;
            if (self.num_groups > 4096) return ERR_PARSE;
        }
        if (r.err) return ERR_PARSE;
        var used_groups: usize = self.num_groups;
        if (self.meta) |mp| {
            const remap_raw = allocBytes(self.num_groups * @sizeOf(i32)) orelse return ERR_OOM;
            self.group_remap = @ptrCast(@alignCast(remap_raw));
            for (0..self.num_groups) |g| self.group_remap.?[g] = -1;
            used_groups = 0;
            const meta_h2 = (h + (@as(usize, 1) << @intCast(self.meta_bits)) - 1) >> @intCast(self.meta_bits);
            for (0..self.meta_w * meta_h2) |i| {
                const g: usize = (mp[i] >> 8) & 0xffff;
                if (g < self.num_groups and self.group_remap.?[g] < 0) {
                    self.group_remap.?[g] = @intCast(used_groups);
                    used_groups += 1;
                }
            }
        }
        self.groups_raw = allocZero((used_groups + 1) * @sizeOf(WebpGroup)) orelse return ERR_OOM;
        const groups: [*]WebpGroup = @ptrCast(@alignCast(self.groups_raw.?));
        for (0..self.num_groups) |g| {
            const target: *WebpGroup = if (self.group_remap) |rm| (if (rm[g] >= 0) &groups[@intCast(rm[g])] else &groups[used_groups]) else &groups[g];
            target.* = WebpGroup{};
            const alphabets = [5]usize{ 256 + 24 + self.cache_size, 256, 256, 256, 40 };
            for (0..5) |ci| {
                if (!webpReadHuff(r, alphabets[ci], &target.h[ci])) return ERR_PARSE;
            }
        }
        self.total = mulOk(cur_w, h) orelse return ERR_INVALID;
        if (self.total > MAX_PIXELS) return ERR_INVALID;
        self.ring_cap = @min(self.total, @max(@as(usize, 1048456), cur_w * 7 + 8));
        self.ring_raw = allocBytes(@max(self.ring_cap, 1) * 4) orelse return ERR_OOM;
        self.row_raw = allocBytes(cur_w * 4) orelse return ERR_OOM;
        return OK;
    }
    fn runUntilRow(self: *Vp8lStream, limit_y: usize) c_int {
        const r = &self.r;
        const groups: [*]WebpGroup = @ptrCast(@alignCast(self.groups_raw.?));
        const ring: [*]u32 = @ptrCast(@alignCast(self.ring_raw.?));
        const row_buf: [*]u32 = @ptrCast(@alignCast(self.row_raw.?));
        while (self.pos < self.total and self.row_y < limit_y) {
            if (self.run_left == 0) {
                var gidx: usize = 0;
                if (self.meta) |mp| {
                    const x = self.row_fill;
                    const y = self.row_y;
                    gidx = (mp[(y >> @intCast(self.meta_bits)) * self.meta_w + (x >> @intCast(self.meta_bits))] >> 8) & 0xffff;
                    if (gidx >= self.num_groups) return ERR_PARSE;
                    if (self.group_remap) |rm| gidx = @intCast(rm[gidx]);
                }
                const grp = &groups[gidx];
                const code0 = grp.h[0].decode(r);
                if (code0 < 0) return ERR_PARSE;
                self.run_left = 1;
                self.run_dist = 0;
                self.run_single = 0;
                if (code0 < 256) {
                    const red = grp.h[1].decode(r);
                    const blue = grp.h[2].decode(r);
                    const alpha = grp.h[3].decode(r);
                    if (red < 0 or blue < 0 or alpha < 0 or red > 255 or blue > 255 or alpha > 255) return ERR_PARSE;
                    self.run_single = (@as(u32, @intCast(alpha)) << 24) | (@as(u32, @intCast(red)) << 16) | (@as(u32, @intCast(code0)) << 8) | @as(u32, @intCast(blue));
                } else if (code0 < 256 + 24) {
                    const li: usize = @intCast(code0 - 256);
                    self.run_left = webp_len_base[li];
                    if (webp_len_extra[li] != 0) self.run_left += r.readBits(webp_len_extra[li]);
                    const dcode = grp.h[4].decode(r);
                    if (dcode < 0 or dcode >= 40 or r.err) return ERR_PARSE;
                    var dist_code: usize = webp_dist_base[@intCast(dcode)];
                    if (webp_dist_extra[@intCast(dcode)] != 0) dist_code += r.readBits(webp_dist_extra[@intCast(dcode)]);
                    if (r.err) return ERR_PARSE;
                    self.run_dist = webpPlaneDist(dist_code, self.cur_w) orelse return ERR_PARSE;
                    if (self.run_dist == 0 or self.run_dist > self.pos or self.pos + self.run_left > self.total) return ERR_PARSE;
                } else {
                    const cidx: usize = @intCast(code0 - 256 - 24);
                    if (cidx >= self.cache_size) return ERR_PARSE;
                    self.run_single = self.cache[cidx];
                }
                self.run_cache_left = if (self.run_dist != 0) @min(self.run_left, self.run_dist) else 1;
            }
            const take = @min(self.run_left, self.cur_w - self.row_fill);
            var done_take: usize = 0;
            while (done_take < take) {
                const remain = take - done_take;
                if (self.run_dist == 0 or self.run_dist == 1) {
                    const argb = if (self.run_dist == 0) self.run_single else ring[if (self.ring_pos >= 1) self.ring_pos - 1 else self.ring_cap - 1];
                    if (self.cache_size != 0 and self.run_cache_left > 0) {
                        self.run_cache_left = 0;
                        const hidx: usize = @intCast((0x1e35a7bd *% argb) >> @intCast(32 - self.cache_bits));
                        self.cache[hidx] = argb;
                    }
                    const seg = @min(remain, self.ring_cap - self.ring_pos);
                    @memset(ring[self.ring_pos .. self.ring_pos + seg], argb);
                    @memset(row_buf[self.row_fill .. self.row_fill + seg], argb);
                    self.ring_pos += seg;
                    if (self.ring_pos == self.ring_cap) self.ring_pos = 0;
                    self.row_fill += seg;
                    done_take += seg;
                } else {
                    const src_pos = if (self.ring_pos >= self.run_dist) self.ring_pos - self.run_dist else self.ring_pos + self.ring_cap - self.run_dist;
                    const seg = @min(@min(remain, self.run_dist), @min(self.ring_cap - self.ring_pos, self.ring_cap - src_pos));
                    if (self.cache_size != 0 and self.run_cache_left > 0) {
                        const cn = @min(seg, self.run_cache_left);
                        for (0..cn) |k| {
                            const argb = ring[src_pos + k];
                            const hidx: usize = @intCast((0x1e35a7bd *% argb) >> @intCast(32 - self.cache_bits));
                            self.cache[hidx] = argb;
                        }
                        self.run_cache_left -= cn;
                    }
                    _ = c.memcpy(ring + self.ring_pos, ring + src_pos, seg * 4);
                    _ = c.memcpy(row_buf + self.row_fill, ring + self.ring_pos, seg * 4);
                    self.ring_pos += seg;
                    if (self.ring_pos == self.ring_cap) self.ring_pos = 0;
                    self.row_fill += seg;
                    done_take += seg;
                }
            }
            self.pos += take;
            self.run_left -= take;
            if (self.row_fill == self.cur_w) {
                var input: [*]const u32 = row_buf;
                var ti = self.ntransforms;
                while (ti > 0) {
                    ti -= 1;
                    if (!vp8lStageRow(&self.stages[ti], self.row_y, input)) return ERR_PARSE;
                    input = self.stages[ti].out_row.?;
                }
                if (!self.sink.emit(self.sink.ctx, self.row_y, input, self.w)) return ERR_OOM;
                self.row_fill = 0;
                self.row_y += 1;
            }
        }
        return OK;
    }
};
fn webpDecodePixelsStream(r: *LsbReader, w: usize, h: usize, sink: Vp8lSink) c_int {
    var stream = Vp8lStream{};
    defer stream.deinit();
    const rc = stream.init(r, w, h, sink);
    if (rc != OK) return rc;
    const rc2 = stream.runUntilRow(h);
    if (rc2 != OK) return rc2;
    if (stream.pos != stream.total) return ERR_PARSE;
    return OK;
}

fn webpAvg(a: u32, b: u32) u32 {
    var out_v: u32 = 0;
    for (0..4) |ch| {
        const sh: u5 = @intCast(ch * 8);
        const v: u32 = (((a >> sh) & 0xff) + ((b >> sh) & 0xff)) / 2;
        out_v |= v << sh;
    }
    return out_v;
}
fn webpClampAddSub(a: u32, b: u32, cc: u32, half: bool) u32 {
    var out_v: u32 = 0;
    for (0..4) |ch| {
        const sh: u5 = @intCast(ch * 8);
        const av: i32 = @intCast((a >> sh) & 0xff);
        const bv: i32 = @intCast((b >> sh) & 0xff);
        const cv: i32 = @intCast((cc >> sh) & 0xff);
        var v: i32 = 0;
        if (half) {
            const avg = @divFloor(av + bv, 2);
            v = avg + @divTrunc(avg - cv, 2);
        } else {
            v = av + bv - cv;
        }
        out_v |= @as(u32, clampByte(v)) << sh;
    }
    return out_v;
}
fn webpPredict(mode: usize, l: u32, t: u32, tl: u32, trr: u32) u32 {
    return switch (mode) {
        0 => 0xff000000,
        1 => l,
        2 => t,
        3 => trr,
        4 => tl,
        5 => webpAvg(webpAvg(l, trr), t),
        6 => webpAvg(l, tl),
        7 => webpAvg(l, t),
        8 => webpAvg(tl, t),
        9 => webpAvg(t, trr),
        10 => webpAvg(webpAvg(l, tl), webpAvg(t, trr)),
        11 => blk: {
            var dl: i32 = 0;
            var dt: i32 = 0;
            for (0..4) |ch| {
                const sh: u5 = @intCast(ch * 8);
                const lv: i32 = @intCast((l >> sh) & 0xff);
                const tv: i32 = @intCast((t >> sh) & 0xff);
                const tlv: i32 = @intCast((tl >> sh) & 0xff);
                const est = lv + tv - tlv;
                dl += absI32(est - lv);
                dt += absI32(est - tv);
            }
            break :blk if (dl < dt) l else t;
        },
        12 => webpClampAddSub(l, t, tl, false),
        13 => webpClampAddSub(l, t, tl, true),
        else => 0xff000000,
    };
}

const Vp8lRowCtx = struct {
    pixels: [*]u8,
    w: usize,
    scaled: bool,
    box: ?*BoxDown,
    row_rgba: ?[*]u8,
    xf: ?*const ColorXform,
    fn emit(ctx: *anyopaque, y: usize, argb_row: [*]const u32, w: usize) bool {
        const self: *Vp8lRowCtx = @ptrCast(@alignCast(ctx));
        const dst = if (self.scaled) self.row_rgba.? else self.pixels + y * w * 4;
        for (0..w) |x| {
            const argb = argb_row[x];
            dst[x * 4] = @intCast((argb >> 16) & 0xff);
            dst[x * 4 + 1] = @intCast((argb >> 8) & 0xff);
            dst[x * 4 + 2] = @intCast(argb & 0xff);
            dst[x * 4 + 3] = @intCast((argb >> 24) & 0xff);
        }
        if (self.xf) |xf| applyColorXformRow(dst, w, xf);
        if (self.scaled) self.box.?.feedRow(y, dst);
        return true;
    }
};
fn decodeVp8l(data: [*]const u8, len: usize, out: *Image, opts: DecodeOpts, xf: ?*const ColorXform) c_int {
    if (len < 5 or data[0] != 0x2f) return ERR_PARSE;
    var r = LsbReader{ .data = data, .len = len };
    _ = r.readBits(8);
    const w: usize = @as(usize, r.readBits(14)) + 1;
    const h: usize = @as(usize, r.readBits(14)) + 1;
    _ = r.readBits(1);
    const version = r.readBits(3);
    if (r.err or version != 0) return ERR_PARSE;
    if (!validDims(w, h)) return ERR_INVALID;
    const dims = scaledDims(w, h, opts);
    const dw = dims[0];
    const dh = dims[1];
    const scaled = dw < w or dh < h;
    const pixels = singleFrameImage(out, 7, dw, dh) orelse return ERR_OOM;
    var box_opt: ?BoxDown = null;
    defer if (box_opt) |*b| b.deinit();
    var row_rgba: ?[*]u8 = null;
    defer freePtr(row_rgba);
    if (scaled) {
        box_opt = BoxDown.init(w, h, dw, dh, pixels) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
        row_rgba = allocBytes(w * 4) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
    }
    var ctx = Vp8lRowCtx{
        .pixels = pixels,
        .w = w,
        .scaled = scaled,
        .box = if (box_opt) |*b| b else null,
        .row_rgba = row_rgba,
        .xf = xf,
    };
    const rc = webpDecodePixelsStream(&r, w, h, .{ .ctx = &ctx, .emit = Vp8lRowCtx.emit });
    if (rc != OK) {
        imageFreeRaw(out);
        return rc;
    }
    if (scaled) box_opt.?.finish();
    return OK;
}

const vp8_coeff_update_probs = [1056]u8{
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 176, 246, 255, 255, 255, 255, 255, 255, 255, 255, 255, 223, 241, 252, 255, 255, 255, 255, 255, 255, 255, 255, 249, 253, 253, 255, 255, 255, 255, 255, 255, 255, 255, 255, 244, 252, 255, 255, 255, 255, 255, 255, 255, 255, 234, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 253, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 246, 254, 255, 255, 255, 255, 255, 255, 255, 255, 239, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 248, 254, 255, 255, 255, 255, 255, 255, 255, 255, 251, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 251, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 253, 255, 254, 255, 255, 255, 255, 255, 255, 250, 255, 254, 255, 254, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 217, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 225, 252, 241, 253, 255, 255, 254, 255, 255, 255, 255, 234, 250, 241, 250, 253, 255, 253, 254, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 223, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 238, 253, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 248, 254, 255, 255, 255, 255, 255, 255, 255, 255, 249, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 253, 255, 255, 255, 255, 255, 255, 255, 255, 255, 247, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 252, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 253, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 253, 255, 255, 255, 255, 255, 255, 255, 255, 250, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 186, 251, 250, 255, 255, 255, 255, 255, 255, 255, 255, 234, 251, 244, 254, 255, 255, 255, 255, 255, 255, 255, 251, 251, 243, 253, 254, 255, 254, 255, 255, 255, 255, 255, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 236, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 251, 253, 253, 254, 254, 255, 255, 255, 255, 255, 255, 255, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 254, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 248, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 250, 254, 252, 254, 255, 255, 255, 255, 255, 255, 255, 248, 254, 249, 253, 255, 255, 255, 255, 255, 255, 255, 255, 253, 253, 255, 255, 255, 255, 255, 255, 255, 255, 246, 253, 253, 255, 255, 255, 255, 255, 255, 255, 255, 252, 254, 251, 254, 254, 255, 255, 255, 255, 255, 255, 255, 254, 252, 255, 255, 255, 255, 255, 255, 255, 255, 248, 254, 253, 255, 255, 255, 255, 255, 255, 255, 255, 253, 255, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 251, 254, 255, 255, 255, 255, 255, 255, 255, 255, 245, 251, 254, 255, 255, 255, 255, 255, 255, 255, 255, 253, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 251, 253, 255, 255, 255, 255, 255, 255, 255, 255, 252, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 252, 255, 255, 255, 255, 255, 255, 255, 255, 255, 249, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 253, 255, 255, 255, 255, 255, 255, 255, 255, 250, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
};
const vp8_default_coeff_probs = [1056]u8{
    128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 253, 136, 254, 255, 228, 219, 128, 128, 128, 128, 128, 189, 129, 242, 255, 227, 213, 255, 219, 128, 128, 128, 106, 126, 227, 252, 214, 209, 255, 255, 128, 128, 128, 1, 98, 248, 255, 236, 226, 255, 255, 128, 128, 128, 181, 133, 238, 254, 221, 234, 255, 154, 128, 128, 128, 78, 134, 202, 247, 198, 180, 255, 219, 128, 128, 128, 1, 185, 249, 255, 243, 255, 128, 128, 128, 128, 128, 184, 150, 247, 255, 236, 224, 128, 128, 128, 128, 128, 77, 110, 216, 255, 236, 230, 128, 128, 128, 128, 128, 1, 101, 251, 255, 241, 255, 128, 128, 128, 128, 128, 170, 139, 241, 252, 236, 209, 255, 255, 128, 128, 128, 37, 116, 196, 243, 228, 255, 255, 255, 128, 128, 128, 1, 204, 254, 255, 245, 255, 128, 128, 128, 128, 128, 207, 160, 250, 255, 238, 128, 128, 128, 128, 128, 128, 102, 103, 231, 255, 211, 171, 128, 128, 128, 128, 128, 1, 152, 252, 255, 240, 255, 128, 128, 128, 128, 128, 177, 135, 243, 255, 234, 225, 128, 128, 128, 128, 128, 80, 129, 211, 255, 194, 224, 128, 128, 128, 128, 128, 1, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128, 246, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128, 255, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 198, 35, 237, 223, 193, 187, 162, 160, 145, 155, 62, 131, 45, 198, 221, 172, 176, 220, 157, 252, 221, 1, 68, 47, 146, 208, 149, 167, 221, 162, 255, 223, 128, 1, 149, 241, 255, 221, 224, 255, 255, 128, 128, 128, 184, 141, 234, 253, 222, 220, 255, 199, 128, 128, 128, 81, 99, 181, 242, 176, 190, 249, 202, 255, 255, 128, 1, 129, 232, 253, 214, 197, 242, 196, 255, 255, 128, 99, 121, 210, 250, 201, 198, 255, 202, 128, 128, 128, 23, 91, 163, 242, 170, 187, 247, 210, 255, 255, 128, 1, 200, 246, 255, 234, 255, 128, 128, 128, 128, 128, 109, 178, 241, 255, 231, 245, 255, 255, 128, 128, 128, 44, 130, 201, 253, 205, 192, 255, 255, 128, 128, 128, 1, 132, 239, 251, 219, 209, 255, 165, 128, 128, 128, 94, 136, 225, 251, 218, 190, 255, 255, 128, 128, 128, 22, 100, 174, 245, 186, 161, 255, 199, 128, 128, 128, 1, 182, 249, 255, 232, 235, 128, 128, 128, 128, 128, 124, 143, 241, 255, 227, 234, 128, 128, 128, 128, 128, 35, 77, 181, 251, 193, 211, 255, 205, 128, 128, 128, 1, 157, 247, 255, 236, 231, 255, 255, 128, 128, 128, 121, 141, 235, 255, 225, 227, 255, 255, 128, 128, 128, 45, 99, 188, 251, 195, 217, 255, 224, 128, 128, 128, 1, 1, 251, 255, 213, 255, 128, 128, 128, 128, 128, 203, 1, 248, 255, 255, 128, 128, 128, 128, 128, 128, 137, 1, 177, 255, 224, 255, 128, 128, 128, 128, 128, 253, 9, 248, 251, 207, 208, 255, 192, 128, 128, 128, 175, 13, 224, 243, 193, 185, 249, 198, 255, 255, 128, 73, 17, 171, 221, 161, 179, 236, 167, 255, 234, 128, 1, 95, 247, 253, 212, 183, 255, 255, 128, 128, 128, 239, 90, 244, 250, 211, 209, 255, 255, 128, 128, 128, 155, 77, 195, 248, 188, 195, 255, 255, 128, 128, 128, 1, 24, 239, 251, 218, 219, 255, 205, 128, 128, 128, 201, 51, 219, 255, 196, 186, 128, 128, 128, 128, 128, 69, 46, 190, 239, 201, 218, 255, 228, 128, 128, 128, 1, 191, 251, 255, 255, 128, 128, 128, 128, 128, 128, 223, 165, 249, 255, 213, 255, 128, 128, 128, 128, 128, 141, 124, 248, 255, 255, 128, 128, 128, 128, 128, 128, 1, 16, 248, 255, 255, 128, 128, 128, 128, 128, 128, 190, 36, 230, 255, 236, 255, 128, 128, 128, 128, 128, 149, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128, 1, 226, 255, 128, 128, 128, 128, 128, 128, 128, 128, 247, 192, 255, 128, 128, 128, 128, 128, 128, 128, 128, 240, 128, 255, 128, 128, 128, 128, 128, 128, 128, 128, 1, 134, 252, 255, 255, 128, 128, 128, 128, 128, 128, 213, 62, 250, 255, 255, 128, 128, 128, 128, 128, 128, 55, 93, 255, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 202, 24, 213, 235, 186, 191, 220, 160, 240, 175, 255, 126, 38, 182, 232, 169, 184, 228, 174, 255, 187, 128, 61, 46, 138, 219, 151, 178, 240, 170, 255, 216, 128, 1, 112, 230, 250, 199, 191, 247, 159, 255, 255, 128, 166, 109, 228, 252, 211, 215, 255, 174, 128, 128, 128, 39, 77, 162, 232, 172, 180, 245, 178, 255, 255, 128, 1, 52, 220, 246, 198, 199, 249, 220, 255, 255, 128, 124, 74, 191, 243, 183, 193, 250, 221, 255, 255, 128, 24, 71, 130, 219, 154, 170, 243, 182, 255, 255, 128, 1, 182, 225, 249, 219, 240, 255, 224, 128, 128, 128, 149, 150, 226, 252, 216, 205, 255, 171, 128, 128, 128, 28, 108, 170, 242, 183, 194, 254, 223, 255, 255, 128, 1, 81, 230, 252, 204, 203, 255, 192, 128, 128, 128, 123, 102, 209, 247, 188, 196, 255, 233, 128, 128, 128, 20, 95, 153, 243, 164, 173, 255, 203, 128, 128, 128, 1, 222, 248, 255, 216, 213, 128, 128, 128, 128, 128, 168, 175, 246, 252, 235, 205, 255, 255, 128, 128, 128, 47, 116, 215, 255, 211, 212, 255, 255, 128, 128, 128, 1, 121, 236, 253, 212, 214, 255, 255, 128, 128, 128, 141, 84, 213, 252, 201, 202, 255, 219, 128, 128, 128, 42, 80, 160, 240, 162, 185, 255, 205, 128, 128, 128, 1, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128, 244, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128, 238, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128,
};
const vp8_kf_bmode_prob = [900]u8{
    231, 120, 48,  89,  115, 113, 120, 152, 112, 152, 179, 64,  126, 170, 118, 46,  70,  95,  175, 69,  143, 80,  85,  82,  72,  155, 103, 56, 58, 10, 171, 218, 189, 17, 13, 152, 144, 71, 10, 38, 171, 213, 144, 34,  26, 114, 26, 17, 163, 44,  195, 21, 10,  173, 121, 24, 80,  195, 26, 62,  44, 64,  85,  170, 46, 55,  19,  136, 160, 33,  206, 71,  63, 20, 8,  114, 114, 208, 12, 9,   226, 81,  40, 11, 96,  182, 84,  29, 16,  36,
    134, 183, 89,  137, 98,  101, 106, 165, 148, 72,  187, 100, 130, 157, 111, 32,  75,  80,  66,  102, 167, 99,  74,  62,  40,  234, 128, 41, 53, 9,  178, 241, 141, 26, 8,  107, 104, 79, 12, 27, 217, 255, 87,  17,  7,  74,  43, 26, 146, 73,  166, 49, 23,  157, 65,  38, 105, 160, 51, 52,  31, 115, 128, 87,  68, 71,  44,  114, 51,  15,  186, 23,  47, 41, 14, 110, 182, 183, 21, 17,  194, 66,  45, 25, 102, 197, 189, 23, 18,  22,
    88,  88,  147, 150, 42,  46,  45,  196, 205, 43,  97,  183, 117, 85,  38,  35,  179, 61,  39,  53,  200, 87,  26,  21,  43,  232, 171, 56, 34, 51, 104, 114, 102, 29, 93, 77,  107, 54, 32, 26, 51,  1,   81,  43,  31, 39,  28, 85, 171, 58,  165, 90, 98,  64,  34,  22, 116, 206, 23, 34,  43, 166, 73,  68,  25, 106, 22,  64,  171, 36,  225, 114, 34, 19, 21, 102, 132, 188, 16, 76,  124, 62,  18, 78, 95,  85,  57,  50, 48,  51,
    193, 101, 35,  159, 215, 111, 89,  46,  111, 60,  148, 31,  172, 219, 228, 21,  18,  111, 112, 113, 77,  85,  179, 255, 38,  120, 114, 40, 42, 1,  196, 245, 209, 10, 25, 109, 100, 80, 8,  43, 154, 1,   51,  26,  71, 88,  43, 29, 140, 166, 213, 37, 43,  154, 61,  63, 30,  155, 67, 45,  68, 1,   209, 142, 78, 78,  16,  255, 128, 34,  197, 171, 41, 40, 5,  102, 211, 183, 4,  1,   221, 51,  50, 17, 168, 209, 192, 23, 25,  82,
    125, 98,  42,  88,  104, 85,  117, 175, 82,  95,  84,  53,  89,  128, 100, 113, 101, 45,  75,  79,  123, 47,  51,  128, 81,  171, 1,   57, 17, 5,  71,  102, 57,  53, 41, 49,  115, 21, 2,  10, 102, 255, 166, 23,  6,  38,  33, 13, 121, 57,  73,  26, 1,   85,  41,  10, 67,  138, 77, 110, 90, 47,  114, 101, 29, 16,  10,  85,  128, 101, 196, 26,  57, 18, 10, 102, 102, 213, 34, 20,  43,  117, 20, 15, 36,  163, 128, 68, 1,   26,
    138, 31,  36,  171, 27,  166, 38,  44,  229, 67,  87,  58,  169, 82,  115, 26,  59,  179, 63,  59,  90,  180, 59,  166, 93,  73,  154, 40, 40, 21, 116, 143, 209, 34, 39, 175, 57,  46, 22, 24, 128, 1,   54,  17,  37, 47,  15, 16, 183, 34,  223, 49, 45,  183, 46,  17, 33,  183, 6,  98,  15, 32,  183, 65,  32, 73,  115, 28,  128, 23,  128, 205, 40, 3,  9,  115, 51,  192, 18, 6,   223, 87,  37, 9,  115, 59,  77,  64, 21,  47,
    104, 55,  44,  218, 9,   54,  53,  130, 226, 64,  90,  70,  205, 40,  41,  23,  26,  57,  54,  57,  112, 184, 5,   41,  38,  166, 213, 30, 34, 26, 133, 152, 116, 10, 32, 134, 75,  32, 12, 51, 192, 255, 160, 43,  51, 39,  19, 53, 221, 26,  114, 32, 73,  255, 31,  9,  65,  234, 2,  15,  1,  118, 73,  88,  31, 35,  67,  102, 85,  55,  186, 85,  56, 21, 23, 111, 59,  205, 45, 37,  192, 55,  38, 70, 124, 73,  102, 1,  34,  98,
    102, 61,  71,  37,  34,  53,  31,  243, 192, 69,  60,  71,  38,  73,  119, 28,  222, 37,  68,  45,  128, 34,  1,   47,  11,  245, 171, 62, 17, 19, 70,  146, 85,  55, 62, 70,  75,  15, 9,  9,  64,  255, 184, 119, 16, 37,  43, 37, 154, 100, 163, 85, 160, 1,   63,  9,  92,  136, 28, 64,  32, 201, 85,  86,  6,  28,  5,   64,  255, 25,  248, 1,   56, 8,  17, 132, 137, 255, 55, 116, 128, 58,  15, 20, 82,  135, 57,  26, 121, 40,
    164, 50,  31,  137, 154, 133, 25,  35,  218, 51,  103, 44,  131, 131, 123, 31,  6,   158, 86,  40,  64,  135, 148, 224, 45,  183, 128, 22, 26, 17, 131, 240, 154, 14, 1,  209, 83,  12, 13, 54, 192, 255, 68,  47,  28, 45,  16, 21, 91,  64,  222, 7,  1,   197, 56,  21, 39,  155, 60, 138, 23, 102, 213, 85,  26, 85,  85,  128, 128, 32,  146, 171, 18, 11, 7,  63,  144, 171, 4,  4,   246, 35,  27, 10, 146, 174, 171, 12, 26,  128,
    190, 80,  35,  99,  180, 80,  126, 54,  45,  85,  126, 47,  87,  176, 51,  41,  20,  32,  101, 75,  128, 139, 118, 146, 116, 128, 85,  56, 41, 15, 176, 236, 85,  37, 9,  62,  146, 36, 19, 30, 171, 255, 97,  27,  20, 71,  30, 17, 119, 118, 255, 17, 18,  138, 101, 38, 60,  138, 55, 70,  43, 26,  142, 138, 45, 61,  62,  219, 1,   81,  188, 64,  32, 41, 20, 117, 151, 142, 20, 21,  163, 112, 19, 12, 61,  195, 128, 48, 4,   24,
};
const vp8_dc_table = [128]u16{ 4, 5, 6, 7, 8, 9, 10, 10, 11, 12, 13, 14, 15, 16, 17, 17, 18, 19, 20, 20, 21, 21, 22, 22, 23, 23, 24, 25, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 93, 95, 96, 98, 100, 101, 102, 104, 106, 108, 110, 112, 114, 116, 118, 122, 124, 126, 128, 130, 132, 134, 136, 138, 140, 143, 145, 148, 151, 154, 157 };
const vp8_ac_table = [128]u16{ 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 60, 62, 64, 66, 68, 70, 72, 74, 76, 78, 80, 82, 84, 86, 88, 90, 92, 94, 96, 98, 100, 102, 104, 106, 108, 110, 112, 114, 116, 119, 122, 125, 128, 131, 134, 137, 140, 143, 146, 149, 152, 155, 158, 161, 164, 167, 170, 173, 177, 181, 185, 189, 193, 197, 201, 205, 209, 213, 217, 221, 225, 229, 234, 239, 245, 249, 254, 259, 264, 269, 274, 279, 284 };
const Vp8Bool = struct {
    data: [*]const u8,
    len: usize,
    pos: usize = 0,
    range: u32 = 255,
    value: u64 = 0,
    bits: u32 = 0,
    fn loadMore(self: *Vp8Bool) void {
        if (self.pos + 4 <= self.len) {
            const raw: u32 = @bitCast(self.data[self.pos..][0..4].*);
            const be: u64 = @byteSwap(raw);
            self.value |= be << @intCast(32 - self.bits);
            self.pos += 4;
            self.bits += 32;
        } else {
            while (self.bits <= 56) {
                const nb: u64 = if (self.pos < self.len) self.data[self.pos] else 0;
                self.pos += 1;
                self.value |= nb << @intCast(56 - self.bits);
                self.bits += 8;
            }
        }
    }
    fn init(data: [*]const u8, len: usize) Vp8Bool {
        var b = Vp8Bool{ .data = data, .len = len };
        b.loadMore();
        if (b.bits <= 32) b.loadMore();
        return b;
    }
    inline fn read(self: *Vp8Bool, prob: u32) u32 {
        const split: u32 = 1 + (((self.range - 1) * prob) >> 8);
        const split64: u64 = @as(u64, split) << 56;
        const bit: u32 = @intFromBool(self.value >= split64);
        self.range = if (bit != 0) self.range - split else split;
        self.value -= @as(u64, bit) * split64;
        const shift: u6 = @intCast(@clz(self.range) - 24);
        self.value <<= shift;
        self.range <<= @intCast(shift);
        self.bits -= shift;
        if (self.bits <= 32) self.loadMore();
        return bit;
    }
    inline fn read128(self: *Vp8Bool) u32 {
        const split: u32 = 1 + ((self.range - 1) >> 1);
        const split64: u64 = @as(u64, split) << 56;
        const bit: u32 = @intFromBool(self.value >= split64);
        self.range = if (bit != 0) self.range - split else split;
        self.value -= @as(u64, bit) * split64;
        const shift: u6 = @intCast(@clz(self.range) - 24);
        self.value <<= shift;
        self.range <<= @intCast(shift);
        self.bits -= shift;
        if (self.bits <= 32) self.loadMore();
        return bit;
    }
    inline fn literal(self: *Vp8Bool, n: u32) u32 {
        var v: u32 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) v = (v << 1) | self.read128();
        return v;
    }
    fn signed(self: *Vp8Bool, n: u32) i32 {
        const v: i32 = @intCast(self.literal(n));
        return if (self.literal(1) != 0) -v else v;
    }
    fn tree(self: *Vp8Bool, tree_arr: []const i32, probs: []const u8) i32 {
        return self.treeFrom(tree_arr, probs, 0);
    }
    inline fn treeFrom(self: *Vp8Bool, tree_arr: []const i32, probs: []const u8, start: i32) i32 {
        var node = start;
        while (true) {
            const prob = probs[@intCast(node >> 1)];
            const bit = self.read(prob);
            node = tree_arr[@intCast(node + @as(i32, @intCast(bit)))];
            if (node <= 0) return -node;
        }
    }
};
const vp8_zigzag = [16]usize{ 0, 1, 4, 8, 5, 2, 3, 6, 9, 12, 13, 10, 7, 11, 14, 15 };
const vp8_band = [16]usize{ 0, 1, 2, 3, 6, 4, 5, 6, 6, 6, 6, 6, 6, 6, 6, 7 };
const vp8_token_tree = [22]i32{ 0, 2, -1, 4, -2, 6, 8, 12, -3, 10, -4, -5, 14, 16, -6, -7, 18, 20, -8, -9, -10, -11 };
const vp8_cat_base = [6]i32{ 5, 7, 11, 19, 35, 67 };
const vp8_cat_probs = [6][11]u8{
    .{ 159, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 165, 145, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 173, 148, 140, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 176, 155, 140, 135, 0, 0, 0, 0, 0, 0, 0 },
    .{ 180, 157, 141, 134, 130, 0, 0, 0, 0, 0, 0 },
    .{ 254, 254, 243, 230, 196, 177, 153, 140, 133, 130, 129 },
};
const vp8_cat_bits = [6]usize{ 1, 2, 3, 4, 5, 11 };
fn vp8ClampQ(q: i32) usize {
    return @intCast(clampI32(q, 0, 127));
}
inline fn vp8Token(bd: *Vp8Bool, e: [*]const u8, skip_eob: bool) i32 {
    if (!skip_eob and bd.read(e[0]) == 0) return 0;
    if (bd.read(e[1]) == 0) return 1;
    if (bd.read(e[2]) == 0) return 2;
    if (bd.read(e[3]) == 0) {
        if (bd.read(e[4]) == 0) return 3;
        return if (bd.read(e[5]) == 0) 4 else 5;
    }
    if (bd.read(e[6]) == 0) {
        return if (bd.read(e[7]) == 0) 6 else 7;
    }
    if (bd.read(e[8]) == 0) {
        return if (bd.read(e[9]) == 0) 8 else 9;
    }
    return if (bd.read(e[10]) == 0) 10 else 11;
}
const vp8_band_off = blk: {
    var table: [16]u16 = undefined;
    for (0..16) |i| table[i] = @intCast(vp8_band[i] * 33);
    break :blk table;
};
inline fn vp8CatValue(bd: *Vp8Bool, cat: usize) i32 {
    const probs = &vp8_cat_probs[cat];
    var extra: i32 = 0;
    switch (cat) {
        0 => extra = @intCast(bd.read(probs[0])),
        1 => {
            extra = @intCast(bd.read(probs[0]));
            extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[1])));
        },
        2 => {
            extra = @intCast(bd.read(probs[0]));
            extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[1])));
            extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[2])));
        },
        3 => {
            extra = @intCast(bd.read(probs[0]));
            extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[1])));
            extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[2])));
            extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[3])));
        },
        4 => {
            extra = @intCast(bd.read(probs[0]));
            extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[1])));
            extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[2])));
            extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[3])));
            extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[4])));
        },
        else => {
            for (0..11) |bi| extra = (extra << 1) | @as(i32, @intCast(bd.read(probs[bi])));
        },
    }
    return vp8_cat_base[cat] + extra;
}
fn vp8DecodeBlock(bd: *Vp8Bool, probs: *const [1056]u8, type_base: usize, first: usize, ctx_in: usize, dc_factor: i32, ac_factor: i32, out: *[16]i32) bool {
    @memset(out, 0);
    var local = bd.*;
    const lb = &local;
    const base: [*]const u8 = @as([*]const u8, @ptrCast(probs)) + type_base;
    var ctx = ctx_in;
    var nonzero = false;
    var skip_eob = false;
    var idx = first;
    while (idx < 16) : (idx += 1) {
        const entry: [*]const u8 = base + ctx * 11 + vp8_band_off[idx];
        const token = vp8Token(lb, entry, skip_eob);
        if (token == 0) break;
        if (token == 1) {
            ctx = 0;
            skip_eob = true;
            continue;
        }
        var value: i32 = if (token <= 5) token - 1 else vp8CatValue(lb, @intCast(token - 6));
        nonzero = true;
        if (lb.read128() != 0) value = -value;
        const factor = if (idx == 0) dc_factor else ac_factor;
        const prod: i16 = @truncate(value * factor);
        out[vp8_zigzag[idx]] = prod;
        ctx = if (value == 1 or value == -1) 1 else 2;
        skip_eob = false;
    }
    bd.* = local;
    return nonzero;
}
fn vp8Mul1(x: i32) i32 {
    return ((x * 20091) >> 16) + x;
}
fn vp8Mul2(x: i32) i32 {
    return (x * 35468) >> 16;
}
fn vp8IdctAdd(coeff: *const [16]i32, plane: [*]u8, stride: usize, x: usize, y: usize) void {
    var ac_or: i32 = 0;
    for (1..16) |i| ac_or |= coeff[i];
    if (ac_or == 0) {
        const dc = (coeff[0] + 4) >> 3;
        if (dc != 0) {
            for (0..4) |j| {
                const row = plane + (y + j) * stride + x;
                for (0..4) |i| row[i] = clampByte(@as(i32, row[i]) + dc);
            }
        }
        return;
    }
    var t: [16]i32 = undefined;
    for (0..4) |i| {
        const a = coeff[i] + coeff[8 + i];
        const b = coeff[i] - coeff[8 + i];
        if (coeff[4 + i] == 0 and coeff[12 + i] == 0) {
            t[4 * i] = a;
            t[4 * i + 1] = b;
            t[4 * i + 2] = b;
            t[4 * i + 3] = a;
        } else {
            const cc = vp8Mul2(coeff[4 + i]) - vp8Mul1(coeff[12 + i]);
            const d = vp8Mul1(coeff[4 + i]) + vp8Mul2(coeff[12 + i]);
            t[4 * i] = a + d;
            t[4 * i + 1] = b + cc;
            t[4 * i + 2] = b - cc;
            t[4 * i + 3] = a - d;
        }
    }
    for (0..4) |i| {
        const dc = t[i] + 4;
        const a = dc + t[8 + i];
        const b = dc - t[8 + i];
        var row: [4]i32 = undefined;
        if (t[4 + i] == 0 and t[12 + i] == 0) {
            row = .{ a >> 3, b >> 3, b >> 3, a >> 3 };
        } else {
            const cc = vp8Mul2(t[4 + i]) - vp8Mul1(t[12 + i]);
            const d = vp8Mul1(t[4 + i]) + vp8Mul2(t[12 + i]);
            row = .{ (a + d) >> 3, (b + cc) >> 3, (b - cc) >> 3, (a - d) >> 3 };
        }
        const prow = plane + (y + i) * stride + x;
        prow[0] = clampByte(@as(i32, prow[0]) + row[0]);
        prow[1] = clampByte(@as(i32, prow[1]) + row[1]);
        prow[2] = clampByte(@as(i32, prow[2]) + row[2]);
        prow[3] = clampByte(@as(i32, prow[3]) + row[3]);
    }
}
fn vp8Wht(coeff: *const [16]i32, out: *[16]i32) void {
    var t: [16]i32 = undefined;
    for (0..4) |i| {
        const a0 = coeff[i] + coeff[12 + i];
        const a1 = coeff[4 + i] + coeff[8 + i];
        const a2 = coeff[4 + i] - coeff[8 + i];
        const a3 = coeff[i] - coeff[12 + i];
        t[i] = a0 + a1;
        t[8 + i] = a0 - a1;
        t[4 + i] = a3 + a2;
        t[12 + i] = a3 - a2;
    }
    for (0..4) |i| {
        const dc = t[4 * i] + 3;
        const a0 = dc + t[4 * i + 3];
        const a1 = t[4 * i + 1] + t[4 * i + 2];
        const a2 = t[4 * i + 1] - t[4 * i + 2];
        const a3 = dc - t[4 * i + 3];
        out[4 * i] = (a0 + a1) >> 3;
        out[4 * i + 1] = (a3 + a2) >> 3;
        out[4 * i + 2] = (a0 - a1) >> 3;
        out[4 * i + 3] = (a3 - a2) >> 3;
    }
}
fn vp8PredictBlock(plane: [*]u8, stride: usize, x: usize, y: usize, size: usize, mode: i32) void {
    var above: [16]u8 = undefined;
    var left: [16]u8 = undefined;
    for (0..size) |i| {
        above[i] = if (y == 0) 127 else plane[(y - 1) * stride + x + i];
        left[i] = if (x == 0) 129 else plane[(y + i) * stride + x - 1];
    }
    const above_left: i32 = if (x > 0 and y > 0) plane[(y - 1) * stride + x - 1] else if (y == 0) 127 else 129;
    var dc_val: i32 = 128;
    if (mode == 0) {
        var sum: i32 = 0;
        if (y > 0) {
            for (0..size) |i| sum += above[i];
        }
        if (x > 0) {
            for (0..size) |i| sum += left[i];
        }
        if (y > 0 and x > 0) {
            dc_val = if (size == 16) (sum + 16) >> 5 else (sum + 8) >> 4;
        } else if (y > 0 or x > 0) {
            dc_val = if (size == 16) (sum + 8) >> 4 else (sum + 4) >> 3;
        }
    }
    for (0..size) |j| {
        const row = plane + (y + j) * stride + x;
        if (mode == 1) {
            @memcpy(row[0..size], above[0..size]);
        } else if (mode == 2) {
            @memset(row[0..size], left[j]);
        } else if (mode == 3) {
            for (0..size) |i| row[i] = clampByte(@as(i32, left[j]) + @as(i32, above[i]) - above_left);
        } else {
            @memset(row[0..size], @intCast(dc_val));
        }
    }
}
fn vp8Avg2(a: i32, b: i32) i32 {
    return (a + b + 1) >> 1;
}
fn vp8Avg3(a: i32, b: i32, cc: i32) i32 {
    return (a + 2 * b + cc + 2) >> 2;
}
fn vp8PredictSub(plane: [*]u8, stride: usize, plane_w: usize, mbx: usize, mby: usize, sx: usize, sy: usize, mode: i32) void {
    var ah: [8]i32 = undefined;
    var il: [4]i32 = undefined;
    const x = mbx * 16 + sx * 4;
    const y = mby * 16 + sy * 4;
    for (0..4) |i| {
        ah[i] = if (y == 0) 127 else plane[(y - 1) * stride + x + i];
        il[i] = if (x == 0) 129 else plane[(y + i) * stride + x - 1];
    }
    if (sy == 0) {
        for (0..4) |i| {
            const cx = x + 4 + i;
            ah[4 + i] = if (y == 0) 127 else plane[(y - 1) * stride + minUsize(cx, plane_w - 1)];
        }
    } else if (sx == 3) {
        for (0..4) |i| {
            const cx = mbx * 16 + 16 + i;
            ah[4 + i] = if (mby == 0) 127 else plane[(mby * 16 - 1) * stride + minUsize(cx, plane_w - 1)];
        }
    } else {
        for (0..4) |i| ah[4 + i] = plane[(y - 1) * stride + x + 4 + i];
    }
    const xx: i32 = if (x > 0 and y > 0) plane[(y - 1) * stride + x - 1] else if (y == 0) 127 else 129;
    const a = ah[0];
    const b = ah[1];
    const cc = ah[2];
    const d = ah[3];
    const e = ah[4];
    const f = ah[5];
    const g = ah[6];
    const h = ah[7];
    const ii = il[0];
    const jj = il[1];
    const k = il[2];
    const l = il[3];
    var p: [16]i32 = undefined;
    switch (mode) {
        0 => {
            const v = (a + b + cc + d + ii + jj + k + l + 4) >> 3;
            for (0..16) |i| p[i] = v;
        },
        1 => {
            const leftv = [4]i32{ ii, jj, k, l };
            for (0..4) |j| {
                for (0..4) |i| p[j * 4 + i] = clampI32(leftv[j] + ah[i] - xx, 0, 255);
            }
        },
        2 => {
            const row = [4]i32{ vp8Avg3(xx, a, b), vp8Avg3(a, b, cc), vp8Avg3(b, cc, d), vp8Avg3(cc, d, e) };
            for (0..4) |j| {
                for (0..4) |i| p[j * 4 + i] = row[i];
            }
        },
        3 => {
            const col = [4]i32{ vp8Avg3(xx, ii, jj), vp8Avg3(ii, jj, k), vp8Avg3(jj, k, l), vp8Avg3(k, l, l) };
            for (0..4) |j| {
                for (0..4) |i| p[j * 4 + i] = col[j];
            }
        },
        4 => {
            const diag = [7]i32{ vp8Avg3(a, b, cc), vp8Avg3(b, cc, d), vp8Avg3(cc, d, e), vp8Avg3(d, e, f), vp8Avg3(e, f, g), vp8Avg3(f, g, h), vp8Avg3(g, h, h) };
            for (0..4) |j| {
                for (0..4) |i| p[j * 4 + i] = diag[i + j];
            }
        },
        5 => {
            const diag = [7]i32{ vp8Avg3(jj, k, l), vp8Avg3(ii, jj, k), vp8Avg3(xx, ii, jj), vp8Avg3(a, xx, ii), vp8Avg3(b, a, xx), vp8Avg3(cc, b, a), vp8Avg3(d, cc, b) };
            for (0..4) |j| {
                for (0..4) |i| p[j * 4 + i] = diag[@intCast(@as(i32, @intCast(i)) - @as(i32, @intCast(j)) + 3)];
            }
        },
        6 => {
            p = .{ vp8Avg2(xx, a), vp8Avg2(a, b), vp8Avg2(b, cc), vp8Avg2(cc, d), vp8Avg3(ii, xx, a), vp8Avg3(xx, a, b), vp8Avg3(a, b, cc), vp8Avg3(b, cc, d), vp8Avg3(jj, ii, xx), vp8Avg2(xx, a), vp8Avg2(a, b), vp8Avg2(b, cc), vp8Avg3(k, jj, ii), vp8Avg3(ii, xx, a), vp8Avg3(xx, a, b), vp8Avg3(a, b, cc) };
        },
        7 => {
            p = .{ vp8Avg2(a, b), vp8Avg2(b, cc), vp8Avg2(cc, d), vp8Avg2(d, e), vp8Avg3(a, b, cc), vp8Avg3(b, cc, d), vp8Avg3(cc, d, e), vp8Avg3(d, e, f), vp8Avg2(b, cc), vp8Avg2(cc, d), vp8Avg2(d, e), vp8Avg3(e, f, g), vp8Avg3(b, cc, d), vp8Avg3(cc, d, e), vp8Avg3(d, e, f), vp8Avg3(f, g, h) };
        },
        8 => {
            p = .{ vp8Avg2(ii, xx), vp8Avg3(ii, xx, a), vp8Avg3(xx, a, b), vp8Avg3(a, b, cc), vp8Avg2(jj, ii), vp8Avg3(jj, ii, xx), vp8Avg2(ii, xx), vp8Avg3(ii, xx, a), vp8Avg2(k, jj), vp8Avg3(k, jj, ii), vp8Avg2(jj, ii), vp8Avg3(jj, ii, xx), vp8Avg2(l, k), vp8Avg3(l, k, jj), vp8Avg2(k, jj), vp8Avg3(k, jj, ii) };
        },
        else => {
            p = .{ vp8Avg2(ii, jj), vp8Avg3(ii, jj, k), vp8Avg2(jj, k), vp8Avg3(jj, k, l), vp8Avg2(jj, k), vp8Avg3(jj, k, l), vp8Avg2(k, l), vp8Avg3(k, l, l), vp8Avg2(k, l), vp8Avg3(k, l, l), l, l, l, l, l, l };
        },
    }
    for (0..4) |j| {
        const prow = plane + (y + j) * stride + x;
        if (mode == 1) {
            prow[0] = clampByte(p[j * 4]);
            prow[1] = clampByte(p[j * 4 + 1]);
            prow[2] = clampByte(p[j * 4 + 2]);
            prow[3] = clampByte(p[j * 4 + 3]);
        } else {
            const packed_row: u32 = @as(u32, @intCast(p[j * 4])) | (@as(u32, @intCast(p[j * 4 + 1])) << 8) | (@as(u32, @intCast(p[j * 4 + 2])) << 16) | (@as(u32, @intCast(p[j * 4 + 3])) << 24);
            const dst: *u32 = @ptrCast(@alignCast(prow));
            dst.* = packed_row;
        }
    }
}
fn vp8Clamp128(v: i32) i32 {
    return clampI32(v, -128, 127);
}
fn vp8FilterEdgeVec(comptime n: usize, comptime vertical: bool, plane: [*]u8, stride: usize, ex: usize, ey: usize, mb_edge: bool, simple: bool, limit: i32, interior: i32, hev: i32) void {
    const V = @Vector(n, i32);
    const load = struct {
        fn f(plane_: [*]u8, stride_: usize, ex_: usize, ey_: usize, d: i32) V {
            if (vertical) {
                const col: usize = @intCast(@as(i32, @intCast(ex_)) + d);
                var arr: [n]i32 = undefined;
                for (0..n) |i| arr[i] = plane_[(ey_ + i) * stride_ + col];
                return arr;
            }
            const off: usize = @intCast(@as(i32, @intCast(ey_ * stride_ + ex_)) + d * @as(i32, @intCast(stride_)));
            const bytes: @Vector(n, u8) = plane_[off..][0..n].*;
            return @intCast(bytes);
        }
    }.f;
    const p1 = load(plane, stride, ex, ey, -2);
    const p0 = load(plane, stride, ex, ey, -1);
    const q0 = load(plane, stride, ex, ey, 0);
    const q1 = load(plane, stride, ex, ey, 1);
    const absv = struct {
        fn f(v: V) V {
            return @max(v, -v);
        }
    }.f;
    const clamp128 = struct {
        fn f(v: V) V {
            return @min(@max(v, @as(V, @splat(-128))), @as(V, @splat(127)));
        }
    }.f;
    const diff = @as(V, @splat(4)) * absv(p0 - q0) + absv(p1 - q1);
    var apply = diff <= @as(V, @splat(2 * limit + 1));
    var pp2: V = @splat(0);
    var pp1: V = @splat(0);
    var qq2: V = @splat(0);
    var qq3: V = @splat(0);
    if (!simple) {
        pp2 = load(plane, stride, ex, ey, -4);
        pp1 = load(plane, stride, ex, ey, -3);
        qq2 = load(plane, stride, ex, ey, 2);
        qq3 = load(plane, stride, ex, ey, 3);
        const lim: V = @splat(interior);
        apply = apply & (absv(pp2 - pp1) <= lim) & (absv(pp1 - p1) <= lim) & (absv(p1 - p0) <= lim) & (absv(q0 - q1) <= lim) & (absv(q1 - qq2) <= lim) & (absv(qq2 - qq3) <= lim);
    }
    const hev_v: V = @splat(hev);
    const high_var = (absv(p1 - p0) > hev_v) | (absv(q1 - q0) > hev_v);
    const use_simple = if (simple) @as(@Vector(n, bool), @splat(true)) else high_var;
    const three: V = @splat(3);
    const a_simple = three * (q0 - p0) + clamp128(p1 - q1);
    const a1_simple = clamp128(a_simple + @as(V, @splat(4))) >> @as(V, @splat(3));
    const a2_simple = clamp128(a_simple + @as(V, @splat(3))) >> @as(V, @splat(3));
    var new_pp1 = pp1;
    var new_p1 = p1;
    var new_p0 = p0 + a2_simple;
    var new_q0 = q0 - a1_simple;
    var new_q1 = q1;
    var new_qq2 = qq2;
    if (mb_edge) {
        const a = clamp128(a_simple);
        const a1 = (@as(V, @splat(27)) * a + @as(V, @splat(63))) >> @as(V, @splat(7));
        const a2 = (@as(V, @splat(18)) * a + @as(V, @splat(63))) >> @as(V, @splat(7));
        const a3 = (@as(V, @splat(9)) * a + @as(V, @splat(63))) >> @as(V, @splat(7));
        new_pp1 = @select(i32, use_simple, pp1, pp1 + a3);
        new_p1 = @select(i32, use_simple, p1, p1 + a2);
        new_p0 = @select(i32, use_simple, new_p0, p0 + a1);
        new_q0 = @select(i32, use_simple, new_q0, q0 - a1);
        new_q1 = @select(i32, use_simple, q1, q1 - a2);
        new_qq2 = @select(i32, use_simple, qq2, qq2 - a3);
    } else {
        const a = three * (q0 - p0);
        const a1 = clamp128(a + @as(V, @splat(4))) >> @as(V, @splat(3));
        const a2 = clamp128(a + @as(V, @splat(3))) >> @as(V, @splat(3));
        const a3 = (a1 + @as(V, @splat(1))) >> @as(V, @splat(1));
        new_p1 = @select(i32, use_simple, p1, p1 + a3);
        new_p0 = @select(i32, use_simple, new_p0, p0 + a2);
        new_q0 = @select(i32, use_simple, new_q0, q0 - a1);
        new_q1 = @select(i32, use_simple, q1, q1 - a3);
    }
    const store = struct {
        fn f(plane_: [*]u8, stride_: usize, ex_: usize, ey_: usize, d: i32, orig: V, updated: V, mask: @Vector(n, bool)) void {
            const chosen = @select(i32, mask, updated, orig);
            const clamped = @min(@max(chosen, @as(V, @splat(0))), @as(V, @splat(255)));
            if (vertical) {
                const col: usize = @intCast(@as(i32, @intCast(ex_)) + d);
                const arr: [n]i32 = clamped;
                const marr: [n]bool = mask;
                for (0..n) |i| {
                    if (marr[i]) plane_[(ey_ + i) * stride_ + col] = @intCast(arr[i]);
                }
                return;
            }
            const off: usize = @intCast(@as(i32, @intCast(ey_ * stride_ + ex_)) + d * @as(i32, @intCast(stride_)));
            const bytes: @Vector(n, u8) = @intCast(clamped);
            plane_[off..][0..n].* = bytes;
        }
    }.f;
    if (!simple and mb_edge) store(plane, stride, ex, ey, -3, pp1, new_pp1, apply);
    if (!simple) store(plane, stride, ex, ey, -2, p1, new_p1, apply);
    store(plane, stride, ex, ey, -1, p0, new_p0, apply);
    store(plane, stride, ex, ey, 0, q0, new_q0, apply);
    if (!simple) store(plane, stride, ex, ey, 1, q1, new_q1, apply);
    if (!simple and mb_edge) store(plane, stride, ex, ey, 2, qq2, new_qq2, apply);
}
fn vp8FilterEdge(plane: [*]u8, stride: usize, ex: usize, ey: usize, vertical: bool, count: usize, mb_edge: bool, simple: bool, limit: i32, interior: i32, hev: i32) void {
    if (count == 16) {
        if (vertical) {
            vp8FilterEdgeVec(16, true, plane, stride, ex, ey, mb_edge, simple, limit, interior, hev);
        } else {
            vp8FilterEdgeVec(16, false, plane, stride, ex, ey, mb_edge, simple, limit, interior, hev);
        }
        return;
    }
    if (count == 8) {
        if (vertical) {
            vp8FilterEdgeVec(8, true, plane, stride, ex, ey, mb_edge, simple, limit, interior, hev);
        } else {
            vp8FilterEdgeVec(8, false, plane, stride, ex, ey, mb_edge, simple, limit, interior, hev);
        }
        return;
    }
    const step: usize = if (vertical) 1 else stride;
    const base0: usize = ey * stride + ex;
    for (0..count) |n| {
        const center: usize = if (vertical) base0 + n * stride else base0 + n;
        const p1: i32 = plane[center - 2 * step];
        const p0: i32 = plane[center - step];
        const q0: i32 = plane[center];
        const q1: i32 = plane[center + step];
        const diff = 4 * absI32(p0 - q0) + absI32(p1 - q1);
        if (diff > 2 * limit + 1) continue;
        var p: [8]i32 = undefined;
        p[2] = p1;
        p[3] = p0;
        p[4] = q0;
        p[5] = q1;
        if (!simple) {
            p[0] = plane[center - 4 * step];
            p[1] = plane[center - 3 * step];
            p[6] = plane[center + 2 * step];
            p[7] = plane[center + 3 * step];
        }
        if (!simple) {
            if (absI32(p[0] - p[1]) > interior or absI32(p[1] - p[2]) > interior or absI32(p[2] - p[3]) > interior or absI32(p[4] - p[5]) > interior or absI32(p[5] - p[6]) > interior or absI32(p[6] - p[7]) > interior) continue;
        }
        const high_var = absI32(p1 - p0) > hev or absI32(q1 - q0) > hev;
        if (simple or high_var) {
            const a = 3 * (q0 - p0) + vp8Clamp128(p1 - q1);
            const a1 = vp8Clamp128(a + 4) >> 3;
            const a2 = vp8Clamp128(a + 3) >> 3;
            plane[center - step] = clampByte(p0 + a2);
            plane[center] = clampByte(q0 - a1);
        } else if (mb_edge) {
            const a = vp8Clamp128(3 * (q0 - p0) + vp8Clamp128(p1 - q1));
            const a1 = (27 * a + 63) >> 7;
            const a2 = (18 * a + 63) >> 7;
            const a3 = (9 * a + 63) >> 7;
            plane[center - 3 * step] = clampByte(p[1] + a3);
            plane[center - 2 * step] = clampByte(p1 + a2);
            plane[center - step] = clampByte(p0 + a1);
            plane[center] = clampByte(q0 - a1);
            plane[center + step] = clampByte(q1 - a2);
            plane[center + 2 * step] = clampByte(p[6] - a3);
        } else {
            const a = 3 * (q0 - p0);
            const a1 = vp8Clamp128(a + 4) >> 3;
            const a2 = vp8Clamp128(a + 3) >> 3;
            const a3 = (a1 + 1) >> 1;
            plane[center - 2 * step] = clampByte(p1 + a3);
            plane[center - step] = clampByte(p0 + a2);
            plane[center] = clampByte(q0 - a1);
            plane[center + step] = clampByte(q1 - a3);
        }
    }
}
const Vp8Mb = struct {
    segment: u8 = 0,
    skip: bool = false,
    y_mode: i8 = 0,
    uv_mode: i8 = 0,
    b_modes: [16]i8 = @splat(0),
    has_coeff: bool = false,
    lf_level: i8 = 0,
};
fn vp8SubModeFor(row_mbs: [*]Vp8Mb, mbx: usize, sx: i32, sy: i32) i32 {
    const mb = &row_mbs[mbx];
    if (mb.y_mode == 4) {
        return mb.b_modes[@intCast(sy * 4 + sx)];
    }
    return switch (mb.y_mode) {
        1 => 2,
        2 => 3,
        3 => 1,
        else => 0,
    };
}
fn vp8FilterMbRow(y_plane: [*]u8, u_plane: [*]u8, v_plane: [*]u8, pw: usize, cw: usize, mbw: usize, mby: usize, mbs_row: [*]Vp8Mb, sharpness: i32, filter_type: u32) void {
            for (0..mbw) |mbx| {
                const mb = &mbs_row[mbx];
                const level: i32 = mb.lf_level;
                if (level <= 0) continue;
                var interior = level;
                if (sharpness > 0) {
                    interior >>= if (sharpness > 4) 2 else 1;
                    if (interior > 9 - sharpness) interior = 9 - sharpness;
                }
                if (interior < 1) interior = 1;
                const limit_mb = (level + 2) * 2 + interior;
                const limit_inner = level * 2 + interior;
                const hev: i32 = if (level >= 40) 2 else if (level >= 15) 1 else 0;
                const simple = filter_type != 0;
                const inner_ok = mb.y_mode == 4 or mb.has_coeff;
                const ex = mbx * 16;
                const ey = mby * 16;
                if (mbx > 0) vp8FilterEdge(y_plane, pw, ex, ey, true, 16, true, simple, limit_mb, interior, hev);
                if (inner_ok) {
                    for (1..4) |i| vp8FilterEdge(y_plane, pw, ex + i * 4, ey, true, 16, false, simple, limit_inner, interior, hev);
                }
                if (!simple) {
                    if (mbx > 0) {
                        vp8FilterEdge(u_plane, cw, mbx * 8, mby * 8, true, 8, true, false, limit_mb, interior, hev);
                        vp8FilterEdge(v_plane, cw, mbx * 8, mby * 8, true, 8, true, false, limit_mb, interior, hev);
                    }
                    if (inner_ok) {
                        vp8FilterEdge(u_plane, cw, mbx * 8 + 4, mby * 8, true, 8, false, false, limit_inner, interior, hev);
                        vp8FilterEdge(v_plane, cw, mbx * 8 + 4, mby * 8, true, 8, false, false, limit_inner, interior, hev);
                    }
                }
                if (mby > 0) vp8FilterEdge(y_plane, pw, ex, ey, false, 16, true, simple, limit_mb, interior, hev);
                if (inner_ok) {
                    for (1..4) |i| vp8FilterEdge(y_plane, pw, ex, ey + i * 4, false, 16, false, simple, limit_inner, interior, hev);
                }
                if (!simple) {
                    if (mby > 0) {
                        vp8FilterEdge(u_plane, cw, mbx * 8, mby * 8, false, 8, true, false, limit_mb, interior, hev);
                        vp8FilterEdge(v_plane, cw, mbx * 8, mby * 8, false, 8, true, false, limit_mb, interior, hev);
                    }
                    if (inner_ok) {
                        vp8FilterEdge(u_plane, cw, mbx * 8, mby * 8 + 4, false, 8, false, false, limit_inner, interior, hev);
                        vp8FilterEdge(v_plane, cw, mbx * 8, mby * 8 + 4, false, 8, false, false, limit_inner, interior, hev);
                    }
                }
            }
}

const AlphaRows = struct {
    w: usize = 0,
    h: usize = 0,
    ring: ?[*]u8 = null,
    ring_rows: usize = 2,
    filled: usize = 0,
    mode: u8 = 0,
    filter: u8 = 0,
    src: ?[*]const u8 = null,
    stream: Vp8lStream = .{},
    err: c_int = OK,
    fn emit(ctx: *anyopaque, y: usize, argb_row: [*]const u32, w_: usize) bool {
        const self: *AlphaRows = @ptrCast(@alignCast(ctx));
        if (y >= self.h or w_ != self.w or y != self.filled) {
            self.err = ERR_PARSE;
            return false;
        }
        const dst = self.ring.? + (y % self.ring_rows) * self.w;
        for (0..w_) |x| dst[x] = @intCast((argb_row[x] >> 8) & 0xff);
        self.filled = y + 1;
        return true;
    }
    fn ensure(self: *AlphaRows, y: usize) bool {
        if (self.err != OK) return false;
        while (self.filled <= y and self.filled < self.h) {
            const row_y = self.filled;
            if (self.mode == 0) {
                const src = self.src.? + row_y * self.w;
                const dst = self.ring.? + (row_y % self.ring_rows) * self.w;
                const up_row: ?[*]u8 = if (row_y > 0) self.ring.? + ((row_y - 1) % self.ring_rows) * self.w else null;
                for (0..self.w) |x| {
                    const left: i32 = if (x > 0) dst[x - 1] else 0;
                    const up: i32 = if (up_row) |ur| ur[x] else 0;
                    const up_left: i32 = if (x > 0 and up_row != null) up_row.?[x - 1] else 0;
                    var pred: i32 = 0;
                    if (self.filter == 1) pred = left else if (self.filter == 2) pred = up else if (self.filter == 3) pred = clampI32(left + up - up_left, 0, 255);
                    dst[x] = @intCast((@as(i32, src[x]) + pred) & 0xff);
                }
                self.filled = row_y + 1;
            } else {
                const rc = self.stream.runUntilRow(row_y + 1);
                if (rc != OK) {
                    self.err = rc;
                    return false;
                }
                if (self.filled <= row_y) {
                    self.err = ERR_PARSE;
                    return false;
                }
            }
        }
        return y < self.h and self.filled > y;
    }
    fn row(self: *AlphaRows, y: usize) ?[*]const u8 {
        if (y >= self.h) {
            self.err = ERR_PARSE;
            return null;
        }
        if (self.filled > y + self.ring_rows) {
            self.err = ERR_PARSE;
            return null;
        }
        if (!self.ensure(y)) return null;
        return self.ring.? + (y % self.ring_rows) * self.w;
    }
};
fn alphaRowsCreate(data: [*]const u8, len: usize, w: usize, h: usize, out: *?*AlphaRows) c_int {
    out.* = null;
    if (len < 1 or w == 0 or h == 0) return ERR_PARSE;
    const compression = data[0] & 3;
    const filter = (data[0] >> 2) & 3;
    if (compression == 0) {
        if (len - 1 < w * h) return ERR_PARSE;
    } else if (compression != 1) return ERR_UNSUPPORTED;
    const raw = allocZero(@sizeOf(AlphaRows)) orelse return ERR_OOM;
    const self: *AlphaRows = @ptrCast(@alignCast(raw));
    self.* = .{};
    self.w = w;
    self.h = h;
    self.mode = compression;
    self.filter = filter;
    self.ring_rows = @min(@as(usize, 2), h);
    self.ring = allocBytes(w * self.ring_rows) orelse {
        freePtr(raw);
        return ERR_OOM;
    };
    if (compression == 0) {
        self.src = data + 1;
    } else {
        var r = LsbReader{ .data = data + 1, .len = len - 1 };
        const rc = self.stream.init(&r, w, h, .{ .ctx = self, .emit = AlphaRows.emit });
        if (rc != OK) {
            alphaRowsDestroy(self);
            return rc;
        }
    }
    out.* = self;
    return OK;
}
fn alphaRowsDestroy(self: ?*AlphaRows) void {
    const ap = self orelse return;
    ap.stream.deinit();
    freePtr(ap.ring);
    freePtr(ap);
}
fn vp8ConvertRow(yy: usize, local_y: usize, base_mb: usize, w: usize, valid_cw: usize, valid_ch: usize, y_plane: [*]u8, u_plane: [*]u8, v_plane: [*]u8, pw: usize, cw: usize, out_row: [*]u8, alpha_plane: ?*AlphaRows, xf: ?*const ColorXform) void {
    const y_lut = comptime blk: {
        @setEvalBranchQuota(10000);
        var table: [256]i32 = undefined;
        for (0..256) |i| table[i] = (@as(i32, @intCast(i)) * 19077) >> 8;
        break :blk table;
    };
    const cr_r_lut = comptime blk: {
        @setEvalBranchQuota(10000);
        var table: [256]i32 = undefined;
        for (0..256) |i| table[i] = (@as(i32, @intCast(i)) * 26149) >> 8;
        break :blk table;
    };
    const cb_g_lut = comptime blk: {
        @setEvalBranchQuota(10000);
        var table: [256]i32 = undefined;
        for (0..256) |i| table[i] = (@as(i32, @intCast(i)) * 6419) >> 8;
        break :blk table;
    };
    const cr_g_lut = comptime blk: {
        @setEvalBranchQuota(10000);
        var table: [256]i32 = undefined;
        for (0..256) |i| table[i] = (@as(i32, @intCast(i)) * 13320) >> 8;
        break :blk table;
    };
    const cb_b_lut = comptime blk: {
        @setEvalBranchQuota(10000);
        var table: [256]i32 = undefined;
        for (0..256) |i| table[i] = (@as(i32, @intCast(i)) * 33050) >> 8;
        break :blk table;
    };
        const ci_y = yy / 2 - base_mb * 8;
        const dy: i32 = if (yy % 2 == 0) -1 else 1;
        const ny: usize = @as(usize, @intCast(clampI32(@as(i32, @intCast(yy / 2)) + dy, 0, @as(i32, @intCast(valid_ch)) - 1))) - base_mb * 8;
        const y_row = y_plane + local_y * pw;
        const u_row = u_plane + ci_y * cw;
        const v_row = v_plane + ci_y * cw;
        const u_nrow = u_plane + ny * cw;
        const v_nrow = v_plane + ny * cw;
        var cx: usize = 0;
        while (cx + 5 <= valid_cw and cx * 2 + 8 <= w) : (cx += 4) {
            const V4 = @Vector(4, i32);
            const V8 = @Vector(8, i32);
            const load4 = struct {
                fn f(row: [*]u8, off: usize) V4 {
                    const bytes: @Vector(4, u8) = row[off..][0..4].*;
                    return @intCast(bytes);
                }
            }.f;
            const u_mid = load4(u_row, cx);
            const u_right = load4(u_row, cx + 1);
            const un_mid = load4(u_nrow, cx);
            const un_right = load4(u_nrow, cx + 1);
            const v_mid = load4(v_row, cx);
            const v_right = load4(v_row, cx + 1);
            const vn_mid = load4(v_nrow, cx);
            const vn_right = load4(v_nrow, cx + 1);
            const u_left = if (cx == 0) @shuffle(i32, u_mid, u_mid, [4]i32{ 0, 0, 1, 2 }) else load4(u_row, cx - 1);
            const un_left = if (cx == 0) @shuffle(i32, un_mid, un_mid, [4]i32{ 0, 0, 1, 2 }) else load4(u_nrow, cx - 1);
            const v_left = if (cx == 0) @shuffle(i32, v_mid, v_mid, [4]i32{ 0, 0, 1, 2 }) else load4(v_row, cx - 1);
            const vn_left = if (cx == 0) @shuffle(i32, vn_mid, vn_mid, [4]i32{ 0, 0, 1, 2 }) else load4(v_nrow, cx - 1);
            const nine: V4 = @splat(9);
            const three4: V4 = @splat(3);
            const eight4: V4 = @splat(8);
            const sh4: V4 = @splat(4);
            const u_base = nine * u_mid + three4 * un_mid + eight4;
            const v_base = nine * v_mid + three4 * vn_mid + eight4;
            const cb_even = (u_base + three4 * u_left + un_left) >> sh4;
            const cb_odd = (u_base + three4 * u_right + un_right) >> sh4;
            const cr_even = (v_base + three4 * v_left + vn_left) >> sh4;
            const cr_odd = (v_base + three4 * v_right + vn_right) >> sh4;
            const cb: V8 = @shuffle(i32, cb_even, cb_odd, [8]i32{ 0, -1, 1, -2, 2, -3, 3, -4 });
            const cr: V8 = @shuffle(i32, cr_even, cr_odd, [8]i32{ 0, -1, 1, -2, 2, -3, 3, -4 });
            const y_bytes: @Vector(8, u8) = y_row[cx * 2 ..][0..8].*;
            const yv: V8 = @intCast(y_bytes);
            const ybase = (yv * @as(V8, @splat(19077))) >> @as(V8, @splat(8));
            const rr = (ybase + ((cr * @as(V8, @splat(26149))) >> @as(V8, @splat(8))) - @as(V8, @splat(14234))) >> @as(V8, @splat(6));
            const gg = (ybase - ((cb * @as(V8, @splat(6419))) >> @as(V8, @splat(8))) - ((cr * @as(V8, @splat(13320))) >> @as(V8, @splat(8))) + @as(V8, @splat(8708))) >> @as(V8, @splat(6));
            const bb = (ybase + ((cb * @as(V8, @splat(33050))) >> @as(V8, @splat(8))) - @as(V8, @splat(17685))) >> @as(V8, @splat(6));
            const clamp8 = struct {
                fn f(v: V8) @Vector(8, u8) {
                    const clamped = @min(@max(v, @as(V8, @splat(0))), @as(V8, @splat(255)));
                    return @intCast(clamped);
                }
            }.f;
            const r8 = clamp8(rr);
            const g8 = clamp8(gg);
            const b8 = clamp8(bb);
            const a8: @Vector(8, u8) = @splat(255);
            const rg: @Vector(16, u8) = @shuffle(u8, r8, g8, [16]i32{ 0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6, -7, 7, -8 });
            const ba: @Vector(16, u8) = @shuffle(u8, b8, a8, [16]i32{ 0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6, -7, 7, -8 });
            const rgba_vec: @Vector(32, u8) = @shuffle(u8, rg, ba, [32]i32{ 0, 1, -1, -2, 2, 3, -3, -4, 4, 5, -5, -6, 6, 7, -7, -8, 8, 9, -9, -10, 10, 11, -11, -12, 12, 13, -13, -14, 14, 15, -15, -16 });
            out_row[cx * 8 ..][0..32].* = rgba_vec;
        }
        while (cx * 2 < w) : (cx += 1) {
            const left = if (cx > 0) cx - 1 else 0;
            const right = @min(cx + 1, valid_cw - 1);
            const u_base: i32 = 9 * @as(i32, u_row[cx]) + 3 * @as(i32, u_nrow[cx]) + 8;
            const v_base: i32 = 9 * @as(i32, v_row[cx]) + 3 * @as(i32, v_nrow[cx]) + 8;
            const cb_pair = [2]usize{
                @intCast((u_base + 3 * @as(i32, u_row[left]) + @as(i32, u_nrow[left])) >> 4),
                @intCast((u_base + 3 * @as(i32, u_row[right]) + @as(i32, u_nrow[right])) >> 4),
            };
            const cr_pair = [2]usize{
                @intCast((v_base + 3 * @as(i32, v_row[left]) + @as(i32, v_nrow[left])) >> 4),
                @intCast((v_base + 3 * @as(i32, v_row[right]) + @as(i32, v_nrow[right])) >> 4),
            };
            for (0..2) |half| {
                const xx = cx * 2 + half;
                if (xx >= w) break;
                const cb = cb_pair[half];
                const cr = cr_pair[half];
                const ybase = y_lut[y_row[xx]];
                const dp: *u32 = @ptrCast(@alignCast(out_row + xx * 4));
                const rr: u32 = clampByte((ybase + cr_r_lut[cr] - 14234) >> 6);
                const gg: u32 = clampByte((ybase - cb_g_lut[cb] - cr_g_lut[cr] + 8708) >> 6);
                const bb: u32 = clampByte((ybase + cb_b_lut[cb] - 17685) >> 6);
                dp.* = rr | (gg << 8) | (bb << 16) | 0xFF000000;
            }
        }
        if (alpha_plane) |ap| {
            if (ap.row(yy)) |arow| {
                for (0..w) |xx| out_row[xx * 4 + 3] = arow[xx];
            }
        }
        if (xf) |x| applyColorXformRow(out_row, w, x);

}
fn vp8ConvertMbRow(c_mb: usize, local_mb: usize, base_mb: usize, w: usize, h: usize, pw: usize, cw: usize, y_plane: [*]u8, u_plane: [*]u8, v_plane: [*]u8, scaled: bool, row_buf: ?[*]u8, rgba: [*]u8, box_opt: ?*BoxDown, alpha_plane: ?*AlphaRows, xf: ?*const ColorXform) void {
    const valid_cw = (w + 1) / 2;
    const valid_ch = (h + 1) / 2;
    const y_end = minUsize(h, (c_mb + 1) * 16);
    var yy = c_mb * 16;
    while (yy < y_end) : (yy += 1) {
        const local_y = local_mb * 16 + (yy - c_mb * 16);
        const out_row = if (scaled) row_buf.? else rgba + yy * w * 4;
        vp8ConvertRow(yy, local_y, base_mb, w, valid_cw, valid_ch, y_plane, u_plane, v_plane, pw, cw, out_row, alpha_plane, xf);
        if (scaled) box_opt.?.feedRow(yy, out_row);
    }
}
fn decodeVp8Frame(data: [*]const u8, len: usize, out_rgba: *?[*]u8, out_w: *usize, out_h: *usize, opts: DecodeOpts, alpha_plane: ?*AlphaRows, xf: ?*const ColorXform) c_int {
    out_rgba.* = null;
    if (len < 10) return ERR_PARSE;
    const tag: u32 = @as(u32, data[0]) | (@as(u32, data[1]) << 8) | (@as(u32, data[2]) << 16);
    if ((tag & 1) != 0) return ERR_UNSUPPORTED;
    const first_part_size: usize = tag >> 5;
    if (data[3] != 0x9d or data[4] != 0x01 or data[5] != 0x2a) return ERR_PARSE;
    const w: usize = rd16le(data + 6) & 0x3fff;
    const h: usize = rd16le(data + 8) & 0x3fff;
    if (!validDims(w, h)) return ERR_INVALID;
    out_w.* = w;
    out_h.* = h;
    const mbw = (w + 15) / 16;
    const mbh = (h + 15) / 16;
    const pw = mbw * 16;
    const ph = mbh * 16;
    const cw = mbw * 8;
    const chh = mbh * 8;
    if (first_part_size == 0 or 10 + first_part_size > len) return ERR_PARSE;
    const first_len = first_part_size;
    var bd = Vp8Bool.init(data + 10, first_len);
    _ = bd.literal(1);
    _ = bd.literal(1);
    var seg_enabled = false;
    var seg_update_map = false;
    var seg_abs = false;
    var seg_quant: [4]i32 = @splat(0);
    var seg_lf: [4]i32 = @splat(0);
    var seg_prob: [3]u8 = .{ 255, 255, 255 };
    if (bd.literal(1) != 0) {
        seg_enabled = true;
        seg_update_map = bd.literal(1) != 0;
        if (bd.literal(1) != 0) {
            seg_abs = bd.literal(1) != 0;
            for (0..4) |i| {
                if (bd.literal(1) != 0) {
                    seg_quant[i] = bd.signed(7);
                }
            }
            for (0..4) |i| {
                if (bd.literal(1) != 0) {
                    seg_lf[i] = bd.signed(6);
                }
            }
        }
        if (seg_update_map) {
            for (0..3) |i| {
                if (bd.literal(1) != 0) seg_prob[i] = @intCast(bd.literal(8));
            }
        }
    }
    const filter_type = bd.literal(1);
    const lf_level: i32 = @intCast(bd.literal(6));
    const sharpness: i32 = @intCast(bd.literal(3));
    var lf_adj_enable = false;
    var ref_delta: [4]i32 = @splat(0);
    var mode_delta: [4]i32 = @splat(0);
    if (bd.literal(1) != 0) {
        lf_adj_enable = true;
        if (bd.literal(1) != 0) {
            for (0..4) |i| {
                if (bd.literal(1) != 0) ref_delta[i] = bd.signed(6);
            }
            for (0..4) |i| {
                if (bd.literal(1) != 0) mode_delta[i] = bd.signed(6);
            }
        }
    }
    const nparts: usize = @as(usize, 1) << @intCast(bd.literal(2));
    const y_ac_qi: i32 = @intCast(bd.literal(7));
    var deltas: [5]i32 = @splat(0);
    for (0..5) |i| {
        if (bd.literal(1) != 0) deltas[i] = bd.signed(4);
    }
    _ = bd.literal(1);
    var probs: [1056]u8 = vp8_default_coeff_probs;
    for (0..1056) |i| {
        if (bd.read(vp8_coeff_update_probs[i]) != 0) {
            probs[i] = @intCast(bd.literal(8));
        }
    }
    const mb_no_skip = bd.literal(1) != 0;
    var prob_skip_false: u32 = 128;
    if (mb_no_skip) prob_skip_false = bd.literal(8);
    const token_start = 10 + first_part_size;
    if (token_start > len) return ERR_PARSE;
    var part_off: [8]usize = @splat(0);
    var part_len: [8]usize = @splat(0);
    {
        var p = token_start;
        if (nparts > 1) {
            const sizes_bytes = 3 * (nparts - 1);
            if (p + sizes_bytes > len) return ERR_PARSE;
            var sizes: [7]usize = @splat(0);
            for (0..nparts - 1) |i| {
                sizes[i] = @as(usize, data[p + i * 3]) | (@as(usize, data[p + i * 3 + 1]) << 8) | (@as(usize, data[p + i * 3 + 2]) << 16);
            }
            p += sizes_bytes;
            for (0..nparts) |i| {
                part_off[i] = p;
                if (i + 1 < nparts) {
                    part_len[i] = minUsize(sizes[i], if (p < len) len - p else 0);
                    p += sizes[i];
                    if (p > len) p = len;
                } else {
                    part_len[i] = if (p < len) len - p else 0;
                }
            }
        } else {
            part_off[0] = p;
            part_len[0] = if (p < len) len - p else 0;
        }
    }
    var token_bds: [8]Vp8Bool = undefined;
    for (0..nparts) |i| token_bds[i] = Vp8Bool.init(data + part_off[i], part_len[i]);
    _ = ph;
    _ = chh;
    const plane_storage = allocBytes(pw * 48 + cw * 24 * 2) orelse return ERR_OOM;
    defer freePtr(plane_storage);
    const y_plane = plane_storage;
    const u_plane = plane_storage + pw * 48;
    const v_plane = u_plane + cw * 24;
    var mbs_raw: ?[*]u8 = allocZero(2 * mbw * @sizeOf(Vp8Mb)) orelse return ERR_OOM;
    defer freePtr(mbs_raw);
    const mbs: [*]Vp8Mb = @ptrCast(@alignCast(mbs_raw.?));
    var above_storage: ?[*]u8 = allocZero(mbw * 9) orelse return ERR_OOM;
    defer freePtr(above_storage);
    const above_y = above_storage.?;
    const above_u = above_y + mbw * 4;
    const above_v = above_u + mbw * 2;
    const above_y2 = above_v + mbw * 2;
    const y_mode_tree = [8]i32{ -4, 2, 4, 6, 0, -1, -2, -3 };
    const y_mode_probs = [4]u8{ 145, 156, 163, 128 };
    const uv_mode_tree = [6]i32{ 0, 2, -1, 4, -2, -3 };
    const uv_mode_probs = [3]u8{ 142, 114, 183 };
    const b_mode_tree = [18]i32{ 0, 2, -1, 4, -2, 6, 8, 12, -3, 10, -5, -6, -4, 14, -7, 16, -8, -9 };
    const seg_tree = [6]i32{ 2, 4, 0, -1, -2, -3 };
    var cached_q: i32 = -1;
    var c_y_dc: i32 = 0;
    var c_y_ac: i32 = 0;
    var c_y2_dc: i32 = 0;
    var c_y2_ac: i32 = 0;
    var c_uv_dc: i32 = 0;
    var c_uv_ac: i32 = 0;
    const dims = scaledDims(w, h, opts);
    const dw = dims[0];
    const dh = dims[1];
    const scaled = dw < w or dh < h;
    const rgba = allocBytes(dw * dh * 4) orelse return ERR_OOM;
    var rgba_owned = true;
    defer if (rgba_owned) freePtr(rgba);
    var box_opt: ?BoxDown = null;
    defer if (box_opt) |*b| b.deinit();
    var row_buf: ?[*]u8 = null;
    defer freePtr(row_buf);
    if (scaled) {
        box_opt = BoxDown.init(w, h, dw, dh, rgba) orelse return ERR_OOM;
        row_buf = allocBytes(w * 4) orelse return ERR_OOM;
    }
    for (0..mbh) |mby| {
        const lmby = minUsize(mby, 2);
        var left_y: [4]u8 = @splat(0);
        var left_u: [2]u8 = @splat(0);
        var left_v: [2]u8 = @splat(0);
        var left_y2: u8 = 0;
        for (0..mbw) |mbx| {
            const mb = &mbs[(mby % 2) * mbw + mbx];
            mb.* = .{};
            if (seg_enabled and seg_update_map) {
                mb.segment = @intCast(bd.tree(&seg_tree, &seg_prob));
            }
            if (mb_no_skip) mb.skip = bd.read(prob_skip_false) != 0;
            mb.y_mode = @intCast(bd.tree(&y_mode_tree, &y_mode_probs));
            if (mb.y_mode == 4) {
                for (0..16) |bi| {
                    const sx: i32 = @intCast(bi % 4);
                    const sy: i32 = @intCast(bi / 4);
                    const above_mode: i32 = if (sy > 0) mb.b_modes[@intCast((sy - 1) * 4 + sx)] else if (mby == 0) 0 else vp8SubModeFor(mbs + ((mby - 1) % 2) * mbw, mbx, sx, 3);
                    const left_mode: i32 = if (sx > 0) mb.b_modes[@intCast(sy * 4 + sx - 1)] else if (mbx == 0) 0 else vp8SubModeFor(mbs + (mby % 2) * mbw, mbx - 1, 3, sy);
                    const pbase = (@as(usize, @intCast(above_mode)) * 10 + @as(usize, @intCast(left_mode))) * 9;
                    mb.b_modes[bi] = @intCast(bd.tree(&b_mode_tree, vp8_kf_bmode_prob[pbase .. pbase + 9]));
                }
            }
            mb.uv_mode = @intCast(bd.tree(&uv_mode_tree, &uv_mode_probs));
            var q = y_ac_qi;
            if (seg_enabled) {
                q = if (seg_abs) seg_quant[mb.segment] else y_ac_qi + seg_quant[mb.segment];
            }
            q = clampI32(q, 0, 127);
            if (q != cached_q) {
                cached_q = q;
                c_y_dc = vp8_dc_table[vp8ClampQ(q + deltas[0])];
                c_y_ac = vp8_ac_table[vp8ClampQ(q)];
                c_y2_dc = @as(i32, vp8_dc_table[vp8ClampQ(q + deltas[1])]) * 2;
                c_y2_ac = @divTrunc(@as(i32, vp8_ac_table[vp8ClampQ(q + deltas[2])]) * 155, 100);
                if (c_y2_ac < 8) c_y2_ac = 8;
                c_uv_dc = vp8_dc_table[vp8ClampQ(q + deltas[3])];
                if (c_uv_dc > 132) c_uv_dc = 132;
                c_uv_ac = vp8_ac_table[vp8ClampQ(q + deltas[4])];
            }
            const y_dc = c_y_dc;
            const y_ac = c_y_ac;
            const y2_dc = c_y2_dc;
            const y2_ac = c_y2_ac;
            const uv_dc = c_uv_dc;
            const uv_ac = c_uv_ac;
            var level = lf_level;
            if (seg_enabled) {
                level = if (seg_abs) seg_lf[mb.segment] else lf_level + seg_lf[mb.segment];
            }
            if (lf_adj_enable) {
                level += ref_delta[0];
                if (mb.y_mode == 4) level += mode_delta[0];
            }
            mb.lf_level = @intCast(clampI32(level, 0, 63));
            const tbd = &token_bds[mby % nparts];
            var y_coeffs: [16][16]i32 = undefined;
            var u_coeffs: [4][16]i32 = undefined;
            var v_coeffs: [4][16]i32 = undefined;
            var nz_y: [4][4]u8 = @splat(@splat(0));
            var nz_u: [2][2]u8 = @splat(@splat(0));
            var nz_v: [2][2]u8 = @splat(@splat(0));
            if (mb.skip) {
                y_coeffs = @splat(@splat(0));
                u_coeffs = @splat(@splat(0));
                v_coeffs = @splat(@splat(0));
                for (0..4) |i| {
                    above_y[mbx * 4 + i] = 0;
                    left_y[i] = 0;
                }
                for (0..2) |i| {
                    above_u[mbx * 2 + i] = 0;
                    above_v[mbx * 2 + i] = 0;
                    left_u[i] = 0;
                    left_v[i] = 0;
                }
                if (mb.y_mode != 4) {
                    above_y2[mbx] = 0;
                    left_y2 = 0;
                }
            } else {
                if (mb.y_mode != 4) {
                    var y2_coeff: [16]i32 = undefined;
                    const ctx_y2: usize = above_y2[mbx] + left_y2;
                    const nz = vp8DecodeBlock(tbd, &probs, 264, 0, ctx_y2, y2_dc, y2_ac, &y2_coeff);
                    above_y2[mbx] = if (nz) 1 else 0;
                    left_y2 = above_y2[mbx];
                    if (nz) mb.has_coeff = true;
                    var dcs: [16]i32 = undefined;
                    vp8Wht(&y2_coeff, &dcs);
                    for (0..16) |i| y_coeffs[i][0] = dcs[i];
                }
                const y_type: usize = if (mb.y_mode == 4) 3 else 0;
                const y_first: usize = if (mb.y_mode == 4) 0 else 1;
                for (0..16) |bi| {
                    const bx = bi % 4;
                    const by = bi / 4;
                    const above_nz: usize = if (by > 0) nz_y[by - 1][bx] else above_y[mbx * 4 + bx];
                    const left_nz: usize = if (bx > 0) nz_y[by][bx - 1] else left_y[by];
                    const dc_save: i32 = if (mb.y_mode != 4) y_coeffs[bi][0] else 0;
                    const nz = vp8DecodeBlock(tbd, &probs, y_type * 264, y_first, above_nz + left_nz, y_dc, y_ac, &y_coeffs[bi]);
                    nz_y[by][bx] = if (nz) 1 else 0;
                    if (nz) mb.has_coeff = true;
                    if (mb.y_mode != 4) y_coeffs[bi][0] = dc_save;
                }
                for (0..4) |i| {
                    above_y[mbx * 4 + i] = nz_y[3][i];
                    left_y[i] = nz_y[i][3];
                }
                for (0..4) |bi| {
                    const bx = bi % 2;
                    const by = bi / 2;
                    const above_nz: usize = if (by > 0) nz_u[by - 1][bx] else above_u[mbx * 2 + bx];
                    const left_nz: usize = if (bx > 0) nz_u[by][bx - 1] else left_u[by];
                    const nz = vp8DecodeBlock(tbd, &probs, 528, 0, above_nz + left_nz, uv_dc, uv_ac, &u_coeffs[bi]);
                    nz_u[by][bx] = if (nz) 1 else 0;
                    if (nz) mb.has_coeff = true;
                }
                for (0..4) |bi| {
                    const bx = bi % 2;
                    const by = bi / 2;
                    const above_nz: usize = if (by > 0) nz_v[by - 1][bx] else above_v[mbx * 2 + bx];
                    const left_nz: usize = if (bx > 0) nz_v[by][bx - 1] else left_v[by];
                    const nz = vp8DecodeBlock(tbd, &probs, 528, 0, above_nz + left_nz, uv_dc, uv_ac, &v_coeffs[bi]);
                    nz_v[by][bx] = if (nz) 1 else 0;
                    if (nz) mb.has_coeff = true;
                }
                for (0..2) |i| {
                    above_u[mbx * 2 + i] = nz_u[1][i];
                    above_v[mbx * 2 + i] = nz_v[1][i];
                    left_u[i] = nz_u[i][1];
                    left_v[i] = nz_v[i][1];
                }
            }
            if (mb.y_mode == 4) {
                for (0..16) |bi| {
                    const sx = bi % 4;
                    const sy = bi / 4;
                    vp8PredictSub(y_plane, pw, pw, mbx, lmby, sx, sy, mb.b_modes[bi]);
                    vp8IdctAdd(&y_coeffs[bi], y_plane, pw, mbx * 16 + sx * 4, lmby * 16 + sy * 4);
                }
            } else {
                vp8PredictBlock(y_plane, pw, mbx * 16, lmby * 16, 16, mb.y_mode);
                for (0..16) |bi| {
                    vp8IdctAdd(&y_coeffs[bi], y_plane, pw, mbx * 16 + (bi % 4) * 4, lmby * 16 + (bi / 4) * 4);
                }
            }
            vp8PredictBlock(u_plane, cw, mbx * 8, lmby * 8, 8, mb.uv_mode);
            vp8PredictBlock(v_plane, cw, mbx * 8, lmby * 8, 8, mb.uv_mode);
            for (0..4) |bi| {
                vp8IdctAdd(&u_coeffs[bi], u_plane, cw, mbx * 8 + (bi % 2) * 4, lmby * 8 + (bi / 2) * 4);
                vp8IdctAdd(&v_coeffs[bi], v_plane, cw, mbx * 8 + (bi % 2) * 4, lmby * 8 + (bi / 2) * 4);
            }
        }
        if (mby >= 1) {
            vp8FilterMbRow(y_plane, u_plane, v_plane, pw, cw, mbw, if (mby - 1 == 0) 0 else 1, mbs + ((mby - 1) % 2) * mbw, sharpness, filter_type);
        }
        if (mby >= 2) {
            vp8ConvertMbRow(mby - 2, 0, mby - 2, w, h, pw, cw, y_plane, u_plane, v_plane, scaled, row_buf, rgba, if (box_opt) |*b| b else null, alpha_plane, xf);
            _ = c.memmove(y_plane, y_plane + 16 * pw, 32 * pw);
            _ = c.memmove(u_plane, u_plane + 8 * cw, 16 * cw);
            _ = c.memmove(v_plane, v_plane + 8 * cw, 16 * cw);
        }
    }
    if (mbh > 0) {
        vp8FilterMbRow(y_plane, u_plane, v_plane, pw, cw, mbw, if (mbh == 1) 0 else 1, mbs + ((mbh - 1) % 2) * mbw, sharpness, filter_type);
        const base_mb: usize = if (mbh >= 2) mbh - 2 else 0;
        if (mbh >= 2) {
            vp8ConvertMbRow(mbh - 2, 0, base_mb, w, h, pw, cw, y_plane, u_plane, v_plane, scaled, row_buf, rgba, if (box_opt) |*b| b else null, alpha_plane, xf);
        }
        vp8ConvertMbRow(mbh - 1, if (mbh == 1) 0 else 1, base_mb, w, h, pw, cw, y_plane, u_plane, v_plane, scaled, row_buf, rgba, if (box_opt) |*b| b else null, alpha_plane, xf);
    }
    freePtr(mbs_raw);
    mbs_raw = null;
    freePtr(above_storage);
    above_storage = null;
    if (alpha_plane) |ap| {
        if (ap.err != OK) return ap.err;
        if (ap.filled < h and !ap.ensure(h - 1)) return if (ap.err != OK) ap.err else ERR_PARSE;
    }
    if (scaled) box_opt.?.finish();
    out_w.* = dw;
    out_h.* = dh;
    out_rgba.* = rgba;
    rgba_owned = false;
    return OK;
}

fn decodeWebpAlpha(data: [*]const u8, len: usize, w: usize, h: usize, rgba: [*]u8) c_int {
    return decodeWebpAlphaDst(data, len, w, h, rgba, w * 4, 3);
}
fn decodeWebpAlphaDst(data: [*]const u8, len: usize, w: usize, h: usize, rgba: [*]u8, stride: usize, offset: usize) c_int {
    if (len < 1) return ERR_PARSE;
    const header = data[0];
    const compression = header & 3;
    const filter = (header >> 2) & 3;
    if (compression == 0) {
        if (len - 1 < w * h) return ERR_PARSE;
        const src = data + 1;
        for (0..h) |y| {
            for (0..w) |x| {
                const step = stride / w;
                const left: i32 = if (x > 0) rgba[y * stride + (x - 1) * step + offset] else 0;
                const up: i32 = if (y > 0) rgba[(y - 1) * stride + x * step + offset] else 0;
                const up_left: i32 = if (x > 0 and y > 0) rgba[(y - 1) * stride + (x - 1) * step + offset] else 0;
                var pred: i32 = 0;
                if (filter == 1) pred = left else if (filter == 2) pred = up else if (filter == 3) pred = clampI32(left + up - up_left, 0, 255);
                rgba[y * stride + x * step + offset] = @intCast((@as(i32, src[y * w + x]) + pred) & 0xff);
            }
        }
        return OK;
    }
    if (compression != 1) return ERR_UNSUPPORTED;
    if (w == 0 or h == 0 or stride == 0) return ERR_INVALID;
    var r = LsbReader{ .data = data + 1, .len = len - 1 };
    const AlphaCtx = struct {
        rgba: [*]u8,
        stride: usize,
        step: usize,
        offset: usize,
        fn emit(ctx: *anyopaque, y: usize, argb_row: [*]const u32, w_: usize) bool {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            for (0..w_) |x| self.rgba[y * self.stride + x * self.step + self.offset] = @intCast((argb_row[x] >> 8) & 0xff);
            return true;
        }
    };
    var actx = AlphaCtx{ .rgba = rgba, .stride = stride, .step = stride / w, .offset = offset };
    return webpDecodePixelsStream(&r, w, h, .{ .ctx = &actx, .emit = AlphaCtx.emit });
}
fn decodeWebpStill(data: [*]const u8, len: usize, alph: ?[*]const u8, alph_len: usize, out_rgba: *?[*]u8, out_w: *usize, out_h: *usize, opts: DecodeOpts, xf: ?*const ColorXform) c_int {
    out_rgba.* = null;
    var pos: usize = 0;
    var vp8_off: ?usize = null;
    var vp8_len: usize = 0;
    var vp8l_off: ?usize = null;
    var vp8l_len: usize = 0;
    var alph_off: ?usize = null;
    var alph_chunk_len: usize = 0;
    if (alph != null) {
        alph_off = 0;
        alph_chunk_len = alph_len;
    }
    while (pos + 8 <= len) {
        const chunk_size: usize = rd32le(data + pos + 4);
        if (pos + 8 + chunk_size > len) return ERR_PARSE;
        if (memEq(data + pos, "VP8 ")) {
            vp8_off = pos + 8;
            vp8_len = chunk_size;
        } else if (memEq(data + pos, "VP8L")) {
            vp8l_off = pos + 8;
            vp8l_len = chunk_size;
        } else if (memEq(data + pos, "ALPH")) {
            alph_off = pos + 8;
            alph_chunk_len = chunk_size;
        }
        pos += 8 + chunk_size + (chunk_size & 1);
    }
    if (vp8l_off) |off| {
        var img = Image{ .format = 0, .width = 0, .height = 0, .frame_count = 0, .loop_count = 0, .frames = null };
        const rc = decodeVp8l(data + off, vp8l_len, &img, opts, xf);
        if (rc != OK) return rc;
        out_w.* = @intCast(img.width);
        out_h.* = @intCast(img.height);
        out_rgba.* = img.frames.?[0].pixels;
        img.frames.?[0].pixels = null;
        imageFreeRaw(&img);
        return OK;
    }
    if (vp8_off) |off| {
        var alpha_plane: ?*AlphaRows = null;
        defer alphaRowsDestroy(alpha_plane);
        if (alph_off != null and vp8_len >= 10 and data[off + 3] == 0x9d and data[off + 4] == 0x01 and data[off + 5] == 0x2a) {
            const sw: usize = rd16le(data + off + 6) & 0x3fff;
            const sh: usize = rd16le(data + off + 8) & 0x3fff;
            const dims = scaledDims(sw, sh, opts);
            if (validDims(sw, sh) and (dims[0] < sw or dims[1] < sh)) {
                const aoff = alph_off.?;
                const adata = if (alph != null and aoff == 0) alph.? else data + aoff;
                const arc = alphaRowsCreate(adata, alph_chunk_len, sw, sh, &alpha_plane);
                if (arc != OK) return arc;
            }
        }
        const rc = decodeVp8Frame(data + off, vp8_len, out_rgba, out_w, out_h, opts, alpha_plane, xf);
        if (rc != OK) return rc;
        if (alph_off != null and alpha_plane == null) {
            const aoff = alph_off.?;
            const adata = if (alph != null and aoff == 0) alph.? else data + aoff;
            const arc = decodeWebpAlpha(adata, alph_chunk_len, out_w.*, out_h.*, out_rgba.*.?);
            if (arc != OK) {
                freePtr(out_rgba.*);
                out_rgba.* = null;
                return arc;
            }
        }
        return OK;
    }
    return ERR_PARSE;
}
fn decodeWebp(data: [*]const u8, len: usize, out: *Image, opts: DecodeOpts) c_int {
    if (len < 20 or !memEq(data, "RIFF") or !memEq(data + 8, "WEBP")) return ERR_PARSE;
    var canvas_w: usize = 0;
    var canvas_h: usize = 0;
    var has_anim = false;
    var loop_count: c_int = 0;
    var bg_color: u32 = 0;
    var frame_count: usize = 0;
    var orientation: usize = 1;
    var icc_off: ?usize = null;
    var icc_len: usize = 0;
    var pos: usize = 12;
    while (pos + 8 <= len) {
        const chunk_size: usize = rd32le(data + pos + 4);
        if (pos + 8 + chunk_size > len) return ERR_PARSE;
        if (memEq(data + pos, "VP8X") and chunk_size >= 10) {
            canvas_w = (@as(usize, data[pos + 12]) | (@as(usize, data[pos + 13]) << 8) | (@as(usize, data[pos + 14]) << 16)) + 1;
            canvas_h = (@as(usize, data[pos + 15]) | (@as(usize, data[pos + 16]) << 8) | (@as(usize, data[pos + 17]) << 16)) + 1;
        } else if (memEq(data + pos, "ANIM") and chunk_size >= 6) {
            has_anim = true;
            bg_color = rd32le(data + pos + 8);
            loop_count = rd16le(data + pos + 12);
        } else if (memEq(data + pos, "ANMF")) {
            frame_count += 1;
        } else if (memEq(data + pos, "EXIF")) {
            orientation = exifOrientation(data + pos + 8, chunk_size);
        } else if (memEq(data + pos, "ICCP")) {
            icc_off = pos + 8;
            icc_len = chunk_size;
        }
        pos += 8 + chunk_size + (chunk_size & 1);
    }
    var webp_xf = ColorXform{};
    if (icc_off) |ioff| {
        _ = colorFromIcc(&webp_xf, data + ioff, icc_len);
    }
    if (!has_anim or frame_count == 0) {
        var rgba: ?[*]u8 = null;
        var w: usize = 0;
        var h: usize = 0;
        const rc = decodeWebpStill(data + 12, len - 12, null, 0, &rgba, &w, &h, opts, &webp_xf);
        if (rc != OK) return rc;
        if (imageInit(out, 7, w, h, 1) != OK) {
            freePtr(rgba);
            return ERR_OOM;
        }
        const f = &out.frames.?[0];
        f.pixels = rgba;
        f.width = @intCast(w);
        f.height = @intCast(h);
        f.rect_width = @intCast(w);
        f.rect_height = @intCast(h);
        const orc = applyOrientation(out, orientation);
        if (orc != OK) {
            imageFreeRaw(out);
            return orc;
        }
        return OK;
    }
    if (!validDims(canvas_w, canvas_h) or frame_count > MAX_FRAMES) return ERR_INVALID;
    const dims = scaledDims(canvas_w, canvas_h, opts);
    const dw = dims[0];
    const dh = dims[1];
    const scaled = dw < canvas_w or dh < canvas_h;
    const decode_count = if (opts.frame_limit > 0) minUsize(frame_count, opts.frame_limit) else frame_count;
    const stored_count = if (opts.keep_last) @as(usize, 1) else decode_count;
    if (dw * dh * stored_count > MAX_TOTAL_PIXELS) return ERR_INVALID;
    if (imageInit(out, 7, dw, dh, stored_count) != OK) return ERR_OOM;
    out.loop_count = loop_count;
    const canvas = allocZero(dw * dh * 4) orelse {
        imageFreeRaw(out);
        return ERR_OOM;
    };
    defer freePtr(canvas);
    const bg_b: u8 = @intCast(bg_color & 0xff);
    const bg_g: u8 = @intCast((bg_color >> 8) & 0xff);
    const bg_r: u8 = @intCast((bg_color >> 16) & 0xff);
    const bg_a: u8 = @intCast((bg_color >> 24) & 0xff);
    for (0..dw * dh) |i| {
        canvas[i * 4] = bg_r;
        canvas[i * 4 + 1] = bg_g;
        canvas[i * 4 + 2] = bg_b;
        canvas[i * 4 + 3] = bg_a;
    }
    const resume_from: usize = if (resumeCanvasInit(opts, canvas, dw * dh * 4)) opts.resume_frame else 0;
    var blend_opt: ?CanvasBlend = null;
    defer if (blend_opt) |*b| b.deinit();
    if (scaled) {
        blend_opt = CanvasBlend.init(canvas_w, canvas_h, dw, dh, canvas) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
    }
    var frame_idx: usize = 0;
    pos = 12;
    while (pos + 8 <= len) {
        const chunk_size: usize = rd32le(data + pos + 4);
        if (pos + 8 + chunk_size > len) {
            imageFreeRaw(out);
            return ERR_PARSE;
        }
        if (memEq(data + pos, "ANMF") and chunk_size >= 16) {
            if (frame_idx >= decode_count) break;
            const fd = data + pos + 8;
            const fx: usize = (@as(usize, fd[0]) | (@as(usize, fd[1]) << 8) | (@as(usize, fd[2]) << 16)) * 2;
            const fy: usize = (@as(usize, fd[3]) | (@as(usize, fd[4]) << 8) | (@as(usize, fd[5]) << 16)) * 2;
            const fw: usize = (@as(usize, fd[6]) | (@as(usize, fd[7]) << 8) | (@as(usize, fd[8]) << 16)) + 1;
            const fh: usize = (@as(usize, fd[9]) | (@as(usize, fd[10]) << 8) | (@as(usize, fd[11]) << 16)) + 1;
            const duration: usize = @as(usize, fd[12]) | (@as(usize, fd[13]) << 8) | (@as(usize, fd[14]) << 16);
            const flags = fd[15];
            const dispose_bg = (flags & 1) != 0;
            const no_blend = (flags & 2) != 0;
            if (frame_idx < resume_from) {
                frame_idx += 1;
                pos += 8 + chunk_size + (chunk_size & 1);
                continue;
            }
            var rgba: ?[*]u8 = null;
            var w: usize = 0;
            var h: usize = 0;
            const rect_opts = if (scaled) DecodeOpts{
                .max_w = @max(1, (fw * dw + canvas_w - 1) / canvas_w),
                .max_h = @max(1, (fh * dh + canvas_h - 1) / canvas_h),
            } else DecodeOpts{};
            const rc = decodeWebpStill(fd + 16, chunk_size - 16, null, 0, &rgba, &w, &h, rect_opts, &webp_xf);
            if (rc != OK) {
                imageFreeRaw(out);
                return rc;
            }
            defer freePtr(rgba);
            const src = rgba.?;
            if (scaled) {
                const blend = &blend_opt.?;
                if (w == 0 or h == 0 or !blend.beginFrameSrc(fx, fy, fw, fh, w, h, if (no_blend) @as(u8, 0) else @as(u8, 1))) {
                    imageFreeRaw(out);
                    return ERR_OOM;
                }
                for (0..h) |yy| {
                    blend.feedRectRow(yy, src + yy * w * 4);
                }
                blend.finishFrame();
            } else {
                for (0..fh) |yy| {
                    if (fy + yy >= canvas_h or yy >= h) break;
                    for (0..fw) |xx| {
                        if (fx + xx >= canvas_w or xx >= w) break;
                        const sp = src + (yy * w + xx) * 4;
                        const dp = canvas + ((fy + yy) * canvas_w + fx + xx) * 4;
                        if (no_blend or sp[3] == 255) {
                            dp[0] = sp[0];
                            dp[1] = sp[1];
                            dp[2] = sp[2];
                            dp[3] = sp[3];
                        } else if (sp[3] != 0) {
                            const sa: u32 = sp[3];
                            const da: u32 = dp[3];
                            const out_a = sa + da * (255 - sa) / 255;
                            if (out_a == 0) {
                                dp[0] = 0;
                                dp[1] = 0;
                                dp[2] = 0;
                                dp[3] = 0;
                            } else {
                                for (0..3) |ch| {
                                    const v = (@as(u32, sp[ch]) * sa + @as(u32, dp[ch]) * da * (255 - sa) / 255) / out_a;
                                    dp[ch] = @intCast(minUsize(v, 255));
                                }
                                dp[3] = @intCast(out_a);
                            }
                        }
                    }
                }
            }
            const store_idx = if (opts.keep_last) @as(usize, 0) else frame_idx;
            if (!imageStoreCanvas(out, store_idx, dw, dh, canvas)) {
                imageFreeRaw(out);
                return ERR_OOM;
            }
            const fr = &out.frames.?[store_idx];
            fr.rect_x = scaledRectField(fx, canvas_w, dw);
            fr.rect_y = scaledRectField(fy, canvas_h, dh);
            fr.rect_width = scaledRectSpan(fx, fw, canvas_w, dw);
            fr.rect_height = scaledRectSpan(fy, fh, canvas_h, dh);
            fr.delay_ms = @intCast(duration);
            fr.disposal = if (dispose_bg) 2 else 0;
            frame_idx += 1;
            if (dispose_bg) {
                if (scaled) {
                    blend_opt.?.fillRect(fx, fy, fw, fh, bg_r, bg_g, bg_b, bg_a);
                } else {
                    for (0..fh) |yy| {
                        if (fy + yy >= canvas_h) break;
                        for (0..fw) |xx| {
                            if (fx + xx >= canvas_w) break;
                            const dp = canvas + ((fy + yy) * canvas_w + fx + xx) * 4;
                            dp[0] = bg_r;
                            dp[1] = bg_g;
                            dp[2] = bg_b;
                            dp[3] = bg_a;
                        }
                    }
                }
            }
            captureSnapshot(opts, frame_idx - 1, canvas, dw * dh * 4);
            if (frame_idx >= decode_count) break;
        }
        pos += 8 + chunk_size + (chunk_size & 1);
    }
    if (frame_idx == 0) {
        imageFreeRaw(out);
        return ERR_PARSE;
    }
    if (!opts.keep_last and frame_idx < stored_count) {
        out.frame_count = @intCast(frame_idx);
    }
    const orc = applyOrientation(out, orientation);
    if (orc != OK) {
        imageFreeRaw(out);
        return orc;
    }
    return OK;
}


const SvgMat = struct {
    a: f64 = 1,
    b: f64 = 0,
    cc: f64 = 0,
    d: f64 = 1,
    e: f64 = 0,
    f: f64 = 0,
    fn mul(self: SvgMat, o: SvgMat) SvgMat {
        return .{
            .a = self.a * o.a + self.cc * o.b,
            .b = self.b * o.a + self.d * o.b,
            .cc = self.a * o.cc + self.cc * o.d,
            .d = self.b * o.cc + self.d * o.d,
            .e = self.a * o.e + self.cc * o.f + self.e,
            .f = self.b * o.e + self.d * o.f + self.f,
        };
    }
    fn apply(self: SvgMat, x: f64, y: f64) [2]f64 {
        return .{ self.a * x + self.cc * y + self.e, self.b * x + self.d * y + self.f };
    }
    fn scaleFactor(self: SvgMat) f64 {
        const det = @abs(self.a * self.d - self.b * self.cc);
        return if (det > 0) @sqrt(det) else 1;
    }
    fn inverse(self: SvgMat) ?SvgMat {
        const det = self.a * self.d - self.b * self.cc;
        if (@abs(det) < 1e-18) return null;
        const id = 1.0 / det;
        return .{
            .a = self.d * id,
            .b = -self.b * id,
            .cc = -self.cc * id,
            .d = self.a * id,
            .e = (self.cc * self.f - self.d * self.e) * id,
            .f = (self.b * self.e - self.a * self.f) * id,
        };
    }
};
fn svgVec(comptime T: type) type {
    return struct {
        ptr: ?[*]T = null,
        len: usize = 0,
        cap: usize = 0,
        fn deinit(self: *@This()) void {
            freePtr(self.ptr);
            self.ptr = null;
            self.len = 0;
            self.cap = 0;
        }
        fn append(self: *@This(), v: T) bool {
            if (self.len >= self.cap) {
                const limit = (256 * 1024 * 1024) / @sizeOf(T);
                if (self.cap >= limit) return false;
                var ncap: usize = if (self.cap == 0) 64 else self.cap + self.cap / 2;
                if (ncap > limit) ncap = limit;
                const raw = c.realloc(self.ptr, ncap * @sizeOf(T)) orelse return false;
                self.ptr = @ptrCast(@alignCast(raw));
                self.cap = ncap;
            }
            self.ptr.?[self.len] = v;
            self.len += 1;
            return true;
        }
    };
}
const SvgPt = struct { x: f64 = 0, y: f64 = 0 };
const SvgPaint = struct {
    kind: u8 = 0,
    color: [4]f32 = .{ 0, 0, 0, 1 },
    grad: i32 = -1,
    pat: i32 = -1,
};
const SvgRef = struct {
    ptr: [*]const u8 = undefined,
    len: usize = 0,
    has: bool = false,
};
const SvgPattern = struct {
    id_ptr: [*]const u8 = undefined,
    id_len: usize = 0,
    x: f64 = 0,
    y: f64 = 0,
    w: f64 = 0,
    h: f64 = 0,
    bbox_units: bool = true,
    mat: SvgMat = .{},
    has_vb: bool = false,
    vb: [4]f64 = @splat(0),
    content_start: usize = 0,
    content_end: usize = 0,
};
const SvgStop = struct { off: f64 = 0, color: [4]f32 = .{ 0, 0, 0, 1 } };
const SvgGradient = struct {
    id_ptr: [*]const u8 = undefined,
    id_len: usize = 0,
    radial: bool = false,
    bbox_units: bool = true,
    x1: f64 = 0,
    y1: f64 = 0,
    x2: f64 = 1,
    y2: f64 = 0,
    r: f64 = 0.5,
    spread: u8 = 0,
    mat: SvgMat = .{},
    stops: svgVec(SvgStop) = .{},
};
const SvgState = struct {
    mat: SvgMat = .{},
    fill: SvgPaint = .{ .kind = 1 },
    stroke: SvgPaint = .{},
    stroke_width: f64 = 1,
    opacity: f64 = 1,
    fill_opacity: f64 = 1,
    stroke_opacity: f64 = 1,
    fill_rule_evenodd: bool = false,
    color: [4]f32 = .{ 0, 0, 0, 1 },
    hidden: bool = false,
    dash: [64]f64 = @splat(0),
    ndash: usize = 0,
    dash_offset: f64 = 0,
    font_size: f64 = 16,
    font_family: SvgRef = .{},
    font_weight: u16 = 400,
    font_style: u8 = 0,
    text_anchor: u8 = 0,
    direction: u8 = 0,
    unicode_bidi: u8 = 0,
    letter_spacing: f64 = 0,
    clip_ref: SvgRef = .{},
    mask_ref: SvgRef = .{},
    filter_ref: SvgRef = .{},
    marker_refs: [3]SvgRef = @splat(.{}),
    clip_rule_evenodd: bool = false,
};
const SvgAttr = struct { name: [*]const u8, nlen: usize, val: [*]const u8, vlen: usize };
threadlocal var svg_attr_oom: bool = false;
const SvgAttrs = struct {
    inline_buf: [48]SvgAttr = undefined,
    heap: svgVec(SvgAttr) = .{},
    n: usize = 0,
    fn deinit(self: *SvgAttrs) void {
        self.heap.deinit();
        self.n = 0;
    }
    fn slice(self: *SvgAttrs) []SvgAttr {
        if (self.heap.len > 0) return self.heap.ptr.?[0..self.heap.len];
        return self.inline_buf[0..self.n];
    }
    fn append(self: *SvgAttrs, v: SvgAttr) bool {
        if (self.heap.len > 0) return self.heap.append(v);
        if (self.n < 48) {
            self.inline_buf[self.n] = v;
            self.n += 1;
            return true;
        }
        for (0..48) |i| {
            if (!self.heap.append(self.inline_buf[i])) return false;
        }
        return self.heap.append(v);
    }
};
const SvgIdSpan = struct { id_ptr: [*]const u8, id_len: usize, start: usize, end: usize };
const SvgCssRule = struct { kind: u8, name: [*]const u8, nlen: usize, decl: [*]const u8, dlen: usize };
const SvgMatchCacheEntry = struct { tag_start: usize = 0, end: usize = 0, m0: usize = 0, m1: usize = 0, valid: bool = false };
const SvgCtx = struct {
    data: [*]const u8,
    len: usize,
    w: usize,
    h: usize,
    ss: usize,
    buf: [*]f32,
    grads: svgVec(SvgGradient) = .{},
    patterns: svgVec(SvgPattern) = .{},
    clip_mode: bool = false,
    layer_depth: usize = 0,
    ids: svgVec(SvgIdSpan) = .{},
    rules: svgVec(SvgCssRule) = .{},
    grad_index: ?[*]i32 = null,
    grad_index_mask: usize = 0,
    pat_index: ?[*]i32 = null,
    pat_index_mask: usize = 0,
    id_index: ?[*]i32 = null,
    id_index_mask: usize = 0,
    oom: bool = false,
    match_cache: [64]SvgMatchCacheEntry = @splat(.{}),
};

fn svgSliceEq(a: [*]const u8, alen: usize, b: []const u8) bool {
    if (alen != b.len) return false;
    for (0..alen) |i| {
        if (a[i] != b[i]) return false;
    }
    return true;
}
fn svgSliceEqCi(a: [*]const u8, alen: usize, b: []const u8) bool {
    if (alen != b.len) return false;
    for (0..alen) |i| {
        var ca = a[i];
        var cb = b[i];
        if (ca >= 'A' and ca <= 'Z') ca += 32;
        if (cb >= 'A' and cb <= 'Z') cb += 32;
        if (ca != cb) return false;
    }
    return true;
}
fn svgTrim(s: [*]const u8, n: usize) [2]usize {
    var a: usize = 0;
    var b: usize = n;
    while (a < b and (s[a] == ' ' or s[a] == '\t' or s[a] == '\n' or s[a] == '\r')) a += 1;
    while (b > a and (s[b - 1] == ' ' or s[b - 1] == '\t' or s[b - 1] == '\n' or s[b - 1] == '\r')) b -= 1;
    return .{ a, b };
}
fn svgClampI64(v: f64, lo: i64, hi: i64) i64 {
    if (!(v == v)) return 0;
    if (v <= @as(f64, @floatFromInt(lo))) return lo;
    if (v >= @as(f64, @floatFromInt(hi))) return hi;
    return @intFromFloat(v);
}
fn svgParseNum(s: [*]const u8, n: usize, pos: *usize) ?f64 {
    var i = pos.*;
    while (i < n and (s[i] == ' ' or s[i] == '\t' or s[i] == '\n' or s[i] == '\r' or s[i] == ',')) i += 1;
    if (i >= n) return null;
    const start = i;
    if (s[i] == '+' or s[i] == '-') i += 1;
    var digits: usize = 0;
    while (i < n and s[i] >= '0' and s[i] <= '9') {
        i += 1;
        digits += 1;
    }
    if (i < n and s[i] == '.') {
        i += 1;
        while (i < n and s[i] >= '0' and s[i] <= '9') {
            i += 1;
            digits += 1;
        }
    }
    if (digits == 0) return null;
    if (i < n and (s[i] == 'e' or s[i] == 'E')) {
        var j = i + 1;
        if (j < n and (s[j] == '+' or s[j] == '-')) j += 1;
        var ed: usize = 0;
        while (j < n and s[j] >= '0' and s[j] <= '9') {
            j += 1;
            ed += 1;
        }
        if (ed > 0) i = j;
    }
    var tmp: [64]u8 = undefined;
    const tl = minUsize(i - start, 63);
    for (0..tl) |k| tmp[k] = s[start + k];
    tmp[tl] = 0;
    pos.* = i;
    return c.strtod(@ptrCast(&tmp), null);
}
fn svgNumAttr(attrs: []const SvgAttr, name: []const u8, default: f64) f64 {
    const v = svgGetAttr(attrs, name) orelse return default;
    var pos: usize = 0;
    const num = svgParseNum(v.val, v.vlen, &pos) orelse return default;
    var unit_scale: f64 = 1;
    if (pos + 1 < v.vlen) {
        const uc0 = v.val[pos];
        const uc1 = v.val[pos + 1];
        if (uc0 == 'p' and uc1 == 't') unit_scale = 96.0 / 72.0 else if (uc0 == 'p' and uc1 == 'c') unit_scale = 16 else if (uc0 == 'm' and uc1 == 'm') unit_scale = 96.0 / 25.4 else if (uc0 == 'c' and uc1 == 'm') unit_scale = 96.0 / 2.54 else if (uc0 == 'i' and uc1 == 'n') unit_scale = 96 else if (uc0 == 'e' and uc1 == 'm') unit_scale = 16;
    }
    return num * unit_scale;
}
fn svgGetAttr(attrs: []const SvgAttr, name: []const u8) ?SvgAttr {
    for (attrs) |at| {
        if (svgSliceEq(at.name, at.nlen, name)) return at;
    }
    return null;
}
fn svgParseAttrs(tag: [*]const u8, tag_len: usize, out: *SvgAttrs) usize {
    var n: usize = 0;
    var i: usize = 0;
    while (i < tag_len and tag[i] != ' ' and tag[i] != '\t' and tag[i] != '\n' and tag[i] != '\r' and tag[i] != '/' and tag[i] != '>') i += 1;
    while (i < tag_len) {
        while (i < tag_len and (tag[i] == ' ' or tag[i] == '\t' or tag[i] == '\n' or tag[i] == '\r' or tag[i] == '/')) i += 1;
        if (i >= tag_len or tag[i] == '>') break;
        const name_start = i;
        while (i < tag_len and tag[i] != '=' and tag[i] != ' ' and tag[i] != '\t' and tag[i] != '\n' and tag[i] != '\r' and tag[i] != '/' and tag[i] != '>') i += 1;
        const name_len = i - name_start;
        while (i < tag_len and (tag[i] == ' ' or tag[i] == '\t')) i += 1;
        var val_ptr = tag + i;
        var val_len: usize = 0;
        if (i < tag_len and tag[i] == '=') {
            i += 1;
            while (i < tag_len and (tag[i] == ' ' or tag[i] == '\t')) i += 1;
            if (i < tag_len and (tag[i] == '"' or tag[i] == '\'')) {
                const q = tag[i];
                i += 1;
                val_ptr = tag + i;
                while (i < tag_len and tag[i] != q) i += 1;
                val_len = (tag + i) - val_ptr;
                if (i < tag_len) i += 1;
            } else {
                val_ptr = tag + i;
                while (i < tag_len and tag[i] != ' ' and tag[i] != '\t' and tag[i] != '\n' and tag[i] != '\r' and tag[i] != '>' and tag[i] != '/') i += 1;
                val_len = (tag + i) - val_ptr;
            }
        }
        if (name_len > 0) {
            if (!out.append(.{ .name = tag + name_start, .nlen = name_len, .val = val_ptr, .vlen = val_len })) {
                svg_attr_oom = true;
                break;
            }
            n += 1;
        }
    }
    return n;
}

const svg_named_colors = [_]struct { name: []const u8, rgb: [3]u8 }{
    .{ .name = "black", .rgb = .{ 0, 0, 0 } },
    .{ .name = "white", .rgb = .{ 255, 255, 255 } },
    .{ .name = "red", .rgb = .{ 255, 0, 0 } },
    .{ .name = "green", .rgb = .{ 0, 128, 0 } },
    .{ .name = "lime", .rgb = .{ 0, 255, 0 } },
    .{ .name = "blue", .rgb = .{ 0, 0, 255 } },
    .{ .name = "yellow", .rgb = .{ 255, 255, 0 } },
    .{ .name = "cyan", .rgb = .{ 0, 255, 255 } },
    .{ .name = "aqua", .rgb = .{ 0, 255, 255 } },
    .{ .name = "magenta", .rgb = .{ 255, 0, 255 } },
    .{ .name = "fuchsia", .rgb = .{ 255, 0, 255 } },
    .{ .name = "gray", .rgb = .{ 128, 128, 128 } },
    .{ .name = "grey", .rgb = .{ 128, 128, 128 } },
    .{ .name = "silver", .rgb = .{ 192, 192, 192 } },
    .{ .name = "maroon", .rgb = .{ 128, 0, 0 } },
    .{ .name = "olive", .rgb = .{ 128, 128, 0 } },
    .{ .name = "purple", .rgb = .{ 128, 0, 128 } },
    .{ .name = "teal", .rgb = .{ 0, 128, 128 } },
    .{ .name = "navy", .rgb = .{ 0, 0, 128 } },
    .{ .name = "orange", .rgb = .{ 255, 165, 0 } },
    .{ .name = "pink", .rgb = .{ 255, 192, 203 } },
    .{ .name = "brown", .rgb = .{ 165, 42, 42 } },
    .{ .name = "gold", .rgb = .{ 255, 215, 0 } },
    .{ .name = "violet", .rgb = .{ 238, 130, 238 } },
    .{ .name = "indigo", .rgb = .{ 75, 0, 130 } },
    .{ .name = "coral", .rgb = .{ 255, 127, 80 } },
    .{ .name = "salmon", .rgb = .{ 250, 128, 114 } },
    .{ .name = "khaki", .rgb = .{ 240, 230, 140 } },
    .{ .name = "beige", .rgb = .{ 245, 245, 220 } },
    .{ .name = "ivory", .rgb = .{ 255, 255, 240 } },
    .{ .name = "turquoise", .rgb = .{ 64, 224, 208 } },
    .{ .name = "tan", .rgb = .{ 210, 180, 140 } },
    .{ .name = "skyblue", .rgb = .{ 135, 206, 235 } },
    .{ .name = "lightblue", .rgb = .{ 173, 216, 230 } },
    .{ .name = "lightgreen", .rgb = .{ 144, 238, 144 } },
    .{ .name = "lightgray", .rgb = .{ 211, 211, 211 } },
    .{ .name = "lightgrey", .rgb = .{ 211, 211, 211 } },
    .{ .name = "darkblue", .rgb = .{ 0, 0, 139 } },
    .{ .name = "darkgreen", .rgb = .{ 0, 100, 0 } },
    .{ .name = "darkgray", .rgb = .{ 169, 169, 169 } },
    .{ .name = "darkgrey", .rgb = .{ 169, 169, 169 } },
    .{ .name = "crimson", .rgb = .{ 220, 20, 60 } },
    .{ .name = "tomato", .rgb = .{ 255, 99, 71 } },
    .{ .name = "royalblue", .rgb = .{ 65, 105, 225 } },
    .{ .name = "steelblue", .rgb = .{ 70, 130, 180 } },
    .{ .name = "seagreen", .rgb = .{ 46, 139, 87 } },
    .{ .name = "forestgreen", .rgb = .{ 34, 139, 34 } },
    .{ .name = "slategray", .rgb = .{ 112, 128, 144 } },
    .{ .name = "dimgray", .rgb = .{ 105, 105, 105 } },
    .{ .name = "whitesmoke", .rgb = .{ 245, 245, 245 } },
    .{ .name = "rebeccapurple", .rgb = .{ 102, 51, 153 } },
};
fn svgHexVal(ch: u8) ?u8 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}
fn svgParseColor(s_in: [*]const u8, n_in: usize, current: [4]f32) ?[4]f32 {
    const tr = svgTrim(s_in, n_in);
    const s = s_in + tr[0];
    const n = tr[1] - tr[0];
    if (n == 0) return null;
    if (svgSliceEqCi(s, n, "none")) return null;
    if (svgSliceEqCi(s, n, "transparent")) return .{ 0, 0, 0, 0 };
    if (svgSliceEqCi(s, n, "currentcolor")) return current;
    if (s[0] == '#') {
        var vals: [8]u8 = @splat(0);
        const hn = n - 1;
        if (hn != 3 and hn != 4 and hn != 6 and hn != 8) return null;
        for (0..hn) |i| vals[i] = svgHexVal(s[1 + i]) orelse return null;
        if (hn <= 4) {
            const a: f32 = if (hn == 4) @as(f32, @floatFromInt(vals[3] * 17)) / 255.0 else 1;
            return .{ @as(f32, @floatFromInt(vals[0] * 17)) / 255.0, @as(f32, @floatFromInt(vals[1] * 17)) / 255.0, @as(f32, @floatFromInt(vals[2] * 17)) / 255.0, a };
        }
        const a: f32 = if (hn == 8) @as(f32, @floatFromInt(vals[6] * 16 + vals[7])) / 255.0 else 1;
        return .{ @as(f32, @floatFromInt(vals[0] * 16 + vals[1])) / 255.0, @as(f32, @floatFromInt(vals[2] * 16 + vals[3])) / 255.0, @as(f32, @floatFromInt(vals[4] * 16 + vals[5])) / 255.0, a };
    }
    if (n > 4 and svgSliceEqCi(s, 3, "rgb")) {
        var pos: usize = 3;
        if (pos < n and (s[pos] == 'a' or s[pos] == 'A')) pos += 1;
        while (pos < n and (s[pos] == ' ' or s[pos] == '(')) pos += 1;
        var comps: [4]f64 = .{ 0, 0, 0, 1 };
        var got: usize = 0;
        while (pos < n and got < 4) {
            const v = svgParseNum(s, n, &pos) orelse break;
            var val = v;
            var is_pct = false;
            if (pos < n and s[pos] == '%') {
                is_pct = true;
                pos += 1;
            }
            if (got < 3) {
                val = if (is_pct) v / 100.0 else v / 255.0;
            } else {
                val = if (is_pct) v / 100.0 else v;
            }
            comps[got] = val;
            got += 1;
            while (pos < n and (s[pos] == ' ' or s[pos] == ',' or s[pos] == '/')) pos += 1;
        }
        if (got < 3) return null;
        return .{ @floatCast(@max(0, @min(1, comps[0]))), @floatCast(@max(0, @min(1, comps[1]))), @floatCast(@max(0, @min(1, comps[2]))), @floatCast(@max(0, @min(1, comps[3]))) };
    }
    for (svg_named_colors) |nc| {
        if (svgSliceEqCi(s, n, nc.name)) {
            return .{ @as(f32, @floatFromInt(nc.rgb[0])) / 255.0, @as(f32, @floatFromInt(nc.rgb[1])) / 255.0, @as(f32, @floatFromInt(nc.rgb[2])) / 255.0, 1 };
        }
    }
    return null;
}
fn svgIdHash(id: [*]const u8, id_len: usize) usize {
    var h: u64 = 1469598103934665603;
    for (0..id_len) |i| h = (h ^ id[i]) *% 1099511628211;
    return @intCast(h >> 32);
}
fn svgBuildIndex(count: usize, id_at: *const fn (*const SvgCtx, usize) [2]usize, ctx: *const SvgCtx) ?[*]i32 {
    if (count == 0 or count > 0x3FFFFFFF) return null;
    var slots: usize = 16;
    while (slots < count * 2) slots *= 2;
    const raw = allocZero(slots * 4) orelse return null;
    const table: [*]i32 = @ptrCast(@alignCast(raw));
    for (0..slots) |i| table[i] = -1;
    const mask = slots - 1;
    for (0..count) |i| {
        const idp = id_at(ctx, i);
        const id_ptr: [*]const u8 = @ptrFromInt(idp[0]);
        var slot = svgIdHash(id_ptr, idp[1]) & mask;
        while (table[slot] >= 0) {
            const other = id_at(ctx, @intCast(table[slot]));
            if (other[1] == idp[1] and svgSliceEq(@ptrFromInt(other[0]), other[1], id_ptr[0..idp[1]])) break;
            slot = (slot + 1) & mask;
        }
        if (table[slot] < 0) table[slot] = @intCast(i);
    }
    return table;
}
fn svgLookupIndex(table: [*]const i32, mask: usize, id: [*]const u8, id_len: usize, id_at: *const fn (*const SvgCtx, usize) [2]usize, ctx: *const SvgCtx) i32 {
    var slot = svgIdHash(id, id_len) & mask;
    while (true) {
        const v = table[slot];
        if (v < 0) return -1;
        const other = id_at(ctx, @intCast(v));
        if (other[1] == id_len and svgSliceEq(@ptrFromInt(other[0]), other[1], id[0..id_len])) return v;
        slot = (slot + 1) & mask;
    }
}
fn svgGradIdAt(ctx: *const SvgCtx, i: usize) [2]usize {
    const g = &ctx.grads.ptr.?[i];
    return .{ @intFromPtr(g.id_ptr), g.id_len };
}
fn svgPatIdAt(ctx: *const SvgCtx, i: usize) [2]usize {
    const p = &ctx.patterns.ptr.?[i];
    return .{ @intFromPtr(p.id_ptr), p.id_len };
}
fn svgSpanIdAt(ctx: *const SvgCtx, i: usize) [2]usize {
    const s = &ctx.ids.ptr.?[i];
    return .{ @intFromPtr(s.id_ptr), s.id_len };
}
fn svgBuildIndexes(ctx: *SvgCtx) void {
    if (svgBuildIndex(ctx.grads.len, svgGradIdAt, ctx)) |t| {
        ctx.grad_index = t;
        var slots: usize = 16;
        while (slots < ctx.grads.len * 2) slots *= 2;
        ctx.grad_index_mask = slots - 1;
    }
    if (svgBuildIndex(ctx.patterns.len, svgPatIdAt, ctx)) |t| {
        ctx.pat_index = t;
        var slots: usize = 16;
        while (slots < ctx.patterns.len * 2) slots *= 2;
        ctx.pat_index_mask = slots - 1;
    }
    if (svgBuildIndex(ctx.ids.len, svgSpanIdAt, ctx)) |t| {
        ctx.id_index = t;
        var slots: usize = 16;
        while (slots < ctx.ids.len * 2) slots *= 2;
        ctx.id_index_mask = slots - 1;
    }
}
fn svgFindGradient(ctx: *const SvgCtx, id: [*]const u8, id_len: usize) i32 {
    if (ctx.grads.len > 0x7FFFFFFF) return -1;
    if (ctx.grad_index) |t| return svgLookupIndex(t, ctx.grad_index_mask, id, id_len, svgGradIdAt, ctx);
    for (0..ctx.grads.len) |i| {
        const g = &ctx.grads.ptr.?[i];
        if (g.id_len == id_len and svgSliceEq(g.id_ptr, id_len, id[0..id_len])) return @intCast(i);
    }
    return -1;
}
fn svgParseUrlRef(s_in: [*]const u8, n_in: usize) SvgRef {
    const tr = svgTrim(s_in, n_in);
    const s = s_in + tr[0];
    const n = tr[1] - tr[0];
    if (n > 5 and svgSliceEqCi(s, 4, "url(")) {
        var i: usize = 4;
        while (i < n and (s[i] == ' ' or s[i] == '"' or s[i] == '\'')) i += 1;
        if (i < n and s[i] == '#') {
            i += 1;
            const id_start = i;
            while (i < n and s[i] != ')' and s[i] != ' ' and s[i] != '"' and s[i] != '\'') i += 1;
            if (i > id_start) return .{ .ptr = s + id_start, .len = i - id_start, .has = true };
        }
    }
    return .{};
}
fn svgFindPattern(ctx: *const SvgCtx, id: [*]const u8, id_len: usize) i32 {
    if (ctx.patterns.len > 0x7FFFFFFF) return -1;
    if (ctx.pat_index) |t| return svgLookupIndex(t, ctx.pat_index_mask, id, id_len, svgPatIdAt, ctx);
    for (0..ctx.patterns.len) |i| {
        const p = &ctx.patterns.ptr.?[i];
        if (p.id_len == id_len and svgSliceEq(p.id_ptr, id_len, id[0..id_len])) return @intCast(i);
    }
    return -1;
}
fn svgParsePaint(ctx: *const SvgCtx, s_in: [*]const u8, n_in: usize, current: [4]f32) ?SvgPaint {
    const tr = svgTrim(s_in, n_in);
    const s = s_in + tr[0];
    const n = tr[1] - tr[0];
    if (svgSliceEqCi(s, n, "none")) return SvgPaint{ .kind = 0 };
    if (n > 5 and svgSliceEqCi(s, 4, "url(")) {
        var i: usize = 4;
        while (i < n and (s[i] == ' ' or s[i] == '"' or s[i] == '\'')) i += 1;
        if (i < n and s[i] == '#') {
            i += 1;
            const id_start = i;
            while (i < n and s[i] != ')' and s[i] != ' ' and s[i] != '"' and s[i] != '\'') i += 1;
            const gi = svgFindGradient(ctx, s + id_start, i - id_start);
            if (gi >= 0) return SvgPaint{ .kind = 2, .grad = gi };
            const pi = svgFindPattern(ctx, s + id_start, i - id_start);
            if (pi >= 0) return SvgPaint{ .kind = 3, .pat = pi };
            while (i < n and s[i] != ')') i += 1;
            if (i + 1 < n) {
                if (svgParseColor(s + i + 1, n - i - 1, current)) |col| return SvgPaint{ .kind = 1, .color = col };
            }
            return SvgPaint{ .kind = 0 };
        }
        return SvgPaint{ .kind = 0 };
    }
    if (svgParseColor(s, n, current)) |col| return SvgPaint{ .kind = 1, .color = col };
    return null;
}
fn svgParseTransform(s: [*]const u8, n: usize) SvgMat {
    var result = SvgMat{};
    var i: usize = 0;
    while (i < n) {
        while (i < n and !(s[i] >= 'a' and s[i] <= 'z') and !(s[i] >= 'A' and s[i] <= 'Z')) i += 1;
        if (i >= n) break;
        const name_start = i;
        while (i < n and ((s[i] >= 'a' and s[i] <= 'z') or (s[i] >= 'A' and s[i] <= 'Z'))) i += 1;
        const name = s + name_start;
        const nlen = i - name_start;
        while (i < n and s[i] != '(') i += 1;
        if (i >= n) break;
        i += 1;
        var args: [6]f64 = @splat(0);
        var nargs: usize = 0;
        var pos = i;
        while (pos < n and s[pos] != ')' and nargs < 6) {
            const v = svgParseNum(s, n, &pos) orelse break;
            args[nargs] = v;
            nargs += 1;
        }
        while (i < n and s[i] != ')') i += 1;
        if (i < n) i += 1;
        var m = SvgMat{};
        if (svgSliceEq(name, nlen, "matrix") and nargs >= 6) {
            m = .{ .a = args[0], .b = args[1], .cc = args[2], .d = args[3], .e = args[4], .f = args[5] };
        } else if (svgSliceEq(name, nlen, "translate")) {
            m.e = args[0];
            m.f = if (nargs > 1) args[1] else 0;
        } else if (svgSliceEq(name, nlen, "scale")) {
            m.a = args[0];
            m.d = if (nargs > 1) args[1] else args[0];
        } else if (svgSliceEq(name, nlen, "rotate")) {
            const rad = args[0] * 3.141592653589793 / 180.0;
            const cs = @cos(rad);
            const sn = @sin(rad);
            m = .{ .a = cs, .b = sn, .cc = -sn, .d = cs };
            if (nargs >= 3) {
                const cx = args[1];
                const cy = args[2];
                m.e = cx - cs * cx + sn * cy;
                m.f = cy - sn * cx - cs * cy;
            }
        } else if (svgSliceEq(name, nlen, "skewX")) {
            m.cc = @tan(args[0] * 3.141592653589793 / 180.0);
        } else if (svgSliceEq(name, nlen, "skewY")) {
            m.b = @tan(args[0] * 3.141592653589793 / 180.0);
        } else {
            continue;
        }
        result = result.mul(m);
    }
    return result;
}

const SvgPath = struct {
    pts: svgVec(SvgPt) = .{},
    starts: svgVec(usize) = .{},
    closed: svgVec(bool) = .{},
    vertex: svgVec(bool) = .{},
    fn deinit(self: *SvgPath) void {
        self.pts.deinit();
        self.starts.deinit();
        self.closed.deinit();
        self.vertex.deinit();
    }
    fn begin(self: *SvgPath, x: f64, y: f64) bool {
        if (!self.starts.append(self.pts.len)) return false;
        if (!self.closed.append(false)) return false;
        if (!self.vertex.append(true)) return false;
        return self.pts.append(.{ .x = x, .y = y });
    }
    fn line(self: *SvgPath, x: f64, y: f64) bool {
        return self.lineVertex(x, y, true);
    }
    fn lineVertex(self: *SvgPath, x: f64, y: f64, is_vertex: bool) bool {
        if (self.starts.len == 0) return self.begin(x, y);
        if (!self.vertex.append(is_vertex)) return false;
        return self.pts.append(.{ .x = x, .y = y });
    }
    fn isVertex(self: *const SvgPath, i: usize) bool {
        if (i >= self.vertex.len) return true;
        return self.vertex.ptr.?[i];
    }
    fn close(self: *SvgPath) void {
        if (self.closed.len > 0) self.closed.ptr.?[self.closed.len - 1] = true;
    }
};
fn svgCubic(path: *SvgPath, x0: f64, y0: f64, x1: f64, y1: f64, x2: f64, y2: f64, x3: f64, y3: f64) bool {
    const steps: usize = 24;
    for (1..steps + 1) |i| {
        const t: f64 = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(steps));
        const mt = 1 - t;
        const x = mt * mt * mt * x0 + 3 * mt * mt * t * x1 + 3 * mt * t * t * x2 + t * t * t * x3;
        const y = mt * mt * mt * y0 + 3 * mt * mt * t * y1 + 3 * mt * t * t * y2 + t * t * t * y3;
        if (!path.lineVertex(x, y, i == steps)) return false;
    }
    return true;
}
fn svgQuad(path: *SvgPath, x0: f64, y0: f64, x1: f64, y1: f64, x2: f64, y2: f64) bool {
    const steps: usize = 18;
    for (1..steps + 1) |i| {
        const t: f64 = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(steps));
        const mt = 1 - t;
        const x = mt * mt * x0 + 2 * mt * t * x1 + t * t * x2;
        const y = mt * mt * y0 + 2 * mt * t * y1 + t * t * y2;
        if (!path.lineVertex(x, y, i == steps)) return false;
    }
    return true;
}
fn svgArc(path: *SvgPath, x0: f64, y0: f64, rx_in: f64, ry_in: f64, rot_deg: f64, large_arc: bool, sweep: bool, x1: f64, y1: f64) bool {
    var rx = @abs(rx_in);
    var ry = @abs(ry_in);
    if (rx == 0 or ry == 0 or (x0 == x1 and y0 == y1)) return path.line(x1, y1);
    const phi = rot_deg * 3.141592653589793 / 180.0;
    const cos_phi = @cos(phi);
    const sin_phi = @sin(phi);
    const dx = (x0 - x1) / 2;
    const dy = (y0 - y1) / 2;
    const xp = cos_phi * dx + sin_phi * dy;
    const yp = -sin_phi * dx + cos_phi * dy;
    const lam = (xp * xp) / (rx * rx) + (yp * yp) / (ry * ry);
    if (lam > 1) {
        const sc = @sqrt(lam);
        rx *= sc;
        ry *= sc;
    }
    const num = rx * rx * ry * ry - rx * rx * yp * yp - ry * ry * xp * xp;
    const den = rx * rx * yp * yp + ry * ry * xp * xp;
    var co: f64 = 0;
    if (den > 0) co = @sqrt(@max(0, num / den));
    if (large_arc == sweep) co = -co;
    const cxp = co * rx * yp / ry;
    const cyp = -co * ry * xp / rx;
    const cx = cos_phi * cxp - sin_phi * cyp + (x0 + x1) / 2;
    const cy = sin_phi * cxp + cos_phi * cyp + (y0 + y1) / 2;
    const ang = struct {
        fn f(ux: f64, uy: f64, vx: f64, vy: f64) f64 {
            const dot = ux * vx + uy * vy;
            const len = @sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy));
            var a: f64 = 0;
            if (len > 0) a = acosF(@max(-1, @min(1, dot / len)));
            if (ux * vy - uy * vx < 0) a = -a;
            return a;
        }
    }.f;
    const theta1 = ang(1, 0, (xp - cxp) / rx, (yp - cyp) / ry);
    var dtheta = ang((xp - cxp) / rx, (yp - cyp) / ry, (-xp - cxp) / rx, (-yp - cyp) / ry);
    const two_pi: f64 = 6.283185307179586;
    if (!sweep and dtheta > 0) dtheta -= two_pi;
    if (sweep and dtheta < 0) dtheta += two_pi;
    const steps: usize = @max(4, @min(64, @as(usize, @intFromFloat(@ceil(@abs(dtheta) / 0.15)))));
    for (1..steps + 1) |i| {
        const t = theta1 + dtheta * @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(steps));
        const ex = rx * @cos(t);
        const ey = ry * @sin(t);
        const x = cos_phi * ex - sin_phi * ey + cx;
        const y = sin_phi * ex + cos_phi * ey + cy;
        if (!path.lineVertex(x, y, i == steps)) return false;
    }
    return true;
}
extern "c" fn acos(x: f64) f64;
extern "c" fn atan2(y: f64, x: f64) f64;
fn svgAtan2(y: f64, x: f64) f64 { return atan2(y, x); }
fn acosF(x: f64) f64 {
    return acos(x);
}
fn svgParseFlag(s: [*]const u8, n: usize, pos: *usize) ?f64 {
    var i = pos.*;
    while (i < n and (s[i] == ' ' or s[i] == '\t' or s[i] == '\n' or s[i] == '\r' or s[i] == ',')) i += 1;
    if (i >= n or (s[i] != '0' and s[i] != '1')) return null;
    pos.* = i + 1;
    return if (s[i] == '1') 1 else 0;
}
fn svgParsePathData(path: *SvgPath, s: [*]const u8, n: usize) bool {
    var pos: usize = 0;
    var cmd: u8 = 0;
    var cx: f64 = 0;
    var cy: f64 = 0;
    var start_x: f64 = 0;
    var start_y: f64 = 0;
    var prev_cx: f64 = 0;
    var prev_cy: f64 = 0;
    var prev_cmd: u8 = 0;
    var have_point = false;
    while (pos < n) {
        while (pos < n and (s[pos] == ' ' or s[pos] == '\t' or s[pos] == '\n' or s[pos] == '\r' or s[pos] == ',')) pos += 1;
        if (pos >= n) break;
        const ch = s[pos];
        if ((ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z')) {
            cmd = ch;
            pos += 1;
            if (cmd == 'Z' or cmd == 'z') {
                path.close();
                cx = start_x;
                cy = start_y;
                prev_cmd = cmd;
                continue;
            }
        } else if (cmd == 0) {
            break;
        }
        const rel = cmd >= 'a' and cmd <= 'z';
        const up: u8 = if (rel) cmd - 32 else cmd;
        const ox: f64 = if (rel) cx else 0;
        const oy: f64 = if (rel) cy else 0;
        switch (up) {
            'M' => {
                const x = svgParseNum(s, n, &pos) orelse return false;
                const y = svgParseNum(s, n, &pos) orelse return false;
                cx = x + ox;
                cy = y + oy;
                start_x = cx;
                start_y = cy;
                if (!path.begin(cx, cy)) return false;
                have_point = true;
                cmd = if (rel) 'l' else 'L';
            },
            'L' => {
                const x = svgParseNum(s, n, &pos) orelse return false;
                const y = svgParseNum(s, n, &pos) orelse return false;
                cx = x + ox;
                cy = y + oy;
                if (!have_point) {
                    if (!path.begin(cx, cy)) return false;
                    start_x = cx;
                    start_y = cy;
                    have_point = true;
                } else if (!path.line(cx, cy)) return false;
            },
            'H' => {
                const x = svgParseNum(s, n, &pos) orelse return false;
                cx = x + ox;
                if (!path.line(cx, cy)) return false;
            },
            'V' => {
                const y = svgParseNum(s, n, &pos) orelse return false;
                cy = y + oy;
                if (!path.line(cx, cy)) return false;
            },
            'C' => {
                const x1 = (svgParseNum(s, n, &pos) orelse return false) + ox;
                const y1 = (svgParseNum(s, n, &pos) orelse return false) + oy;
                const x2 = (svgParseNum(s, n, &pos) orelse return false) + ox;
                const y2 = (svgParseNum(s, n, &pos) orelse return false) + oy;
                const x3 = (svgParseNum(s, n, &pos) orelse return false) + ox;
                const y3 = (svgParseNum(s, n, &pos) orelse return false) + oy;
                if (!svgCubic(path, cx, cy, x1, y1, x2, y2, x3, y3)) return false;
                prev_cx = x2;
                prev_cy = y2;
                cx = x3;
                cy = y3;
            },
            'S' => {
                const x2 = (svgParseNum(s, n, &pos) orelse return false) + ox;
                const y2 = (svgParseNum(s, n, &pos) orelse return false) + oy;
                const x3 = (svgParseNum(s, n, &pos) orelse return false) + ox;
                const y3 = (svgParseNum(s, n, &pos) orelse return false) + oy;
                var x1 = cx;
                var y1 = cy;
                if (prev_cmd == 'C' or prev_cmd == 'c' or prev_cmd == 'S' or prev_cmd == 's') {
                    x1 = 2 * cx - prev_cx;
                    y1 = 2 * cy - prev_cy;
                }
                if (!svgCubic(path, cx, cy, x1, y1, x2, y2, x3, y3)) return false;
                prev_cx = x2;
                prev_cy = y2;
                cx = x3;
                cy = y3;
            },
            'Q' => {
                const x1 = (svgParseNum(s, n, &pos) orelse return false) + ox;
                const y1 = (svgParseNum(s, n, &pos) orelse return false) + oy;
                const x2 = (svgParseNum(s, n, &pos) orelse return false) + ox;
                const y2 = (svgParseNum(s, n, &pos) orelse return false) + oy;
                if (!svgQuad(path, cx, cy, x1, y1, x2, y2)) return false;
                prev_cx = x1;
                prev_cy = y1;
                cx = x2;
                cy = y2;
            },
            'T' => {
                const x2 = (svgParseNum(s, n, &pos) orelse return false) + ox;
                const y2 = (svgParseNum(s, n, &pos) orelse return false) + oy;
                var x1 = cx;
                var y1 = cy;
                if (prev_cmd == 'Q' or prev_cmd == 'q' or prev_cmd == 'T' or prev_cmd == 't') {
                    x1 = 2 * cx - prev_cx;
                    y1 = 2 * cy - prev_cy;
                }
                if (!svgQuad(path, cx, cy, x1, y1, x2, y2)) return false;
                prev_cx = x1;
                prev_cy = y1;
                cx = x2;
                cy = y2;
            },
            'A' => {
                const rx = svgParseNum(s, n, &pos) orelse return false;
                const ry = svgParseNum(s, n, &pos) orelse return false;
                const rot = svgParseNum(s, n, &pos) orelse return false;
                const large = svgParseFlag(s, n, &pos) orelse return false;
                const sweep = svgParseFlag(s, n, &pos) orelse return false;
                const x = (svgParseNum(s, n, &pos) orelse return false) + ox;
                const y = (svgParseNum(s, n, &pos) orelse return false) + oy;
                if (!svgArc(path, cx, cy, rx, ry, rot, large != 0, sweep != 0, x, y)) return false;
                cx = x;
                cy = y;
            },
            else => return false,
        }
        prev_cmd = cmd;
    }
    return true;
}

fn svgGradientColor(grad: *const SvgGradient, t_in: f64) [4]f32 {
    const nstops = grad.stops.len;
    if (nstops == 0) return .{ 0, 0, 0, 1 };
    const stops = grad.stops.ptr.?;
    var t = t_in;
    switch (grad.spread) {
        1 => {
            t = t - @floor(t);
        },
        2 => {
            const m = t - 2 * @floor(t / 2);
            t = if (m > 1) 2 - m else m;
        },
        else => {
            t = @max(0, @min(1, t));
        },
    }
    if (t <= stops[0].off) return stops[0].color;
    var lo: usize = 1;
    var hi: usize = nstops;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (t <= stops[mid].off) hi = mid else lo = mid + 1;
    }
    if (lo < nstops) {
        const o0 = stops[lo - 1].off;
        const o1 = stops[lo].off;
        const f: f32 = if (o1 > o0) @floatCast((t - o0) / (o1 - o0)) else 1;
        var col: [4]f32 = undefined;
        for (0..4) |ch| col[ch] = stops[lo - 1].color[ch] * (1 - f) + stops[lo].color[ch] * f;
        return col;
    }
    return stops[nstops - 1].color;
}
const SvgPaintEval = struct {
    paint: SvgPaint,
    grad: ?*const SvgGradient = null,
    gx1: f64 = 0,
    gy1: f64 = 0,
    gx2: f64 = 1,
    gy2: f64 = 0,
    gr: f64 = 1,
    alpha_mul: f64 = 1,
    tile: ?[*]f32 = null,
    tile_w: usize = 0,
    tile_h: usize = 0,
    period_x: f64 = 1,
    period_y: f64 = 1,
    origin_x: f64 = 0,
    origin_y: f64 = 0,
    pat_inv: SvgMat = .{},
    pat_inv_ok: bool = false,
    fn at(self: *const SvgPaintEval, x: f64, y: f64) [4]f32 {
        var col: [4]f32 = self.paint.color;
        if (self.paint.kind == 3) {
            if (self.tile) |tile| {
                var u = (x - self.origin_x) / self.period_x;
                var v = (y - self.origin_y) / self.period_y;
                if (self.pat_inv_ok) {
                    const q = self.pat_inv.apply(x, y);
                    u = q[0];
                    v = q[1];
                }
                u -= @floor(u);
                v -= @floor(v);
                if (!(u >= 0 and u < 1) or !(v >= 0 and v < 1) or self.tile_w == 0 or self.tile_h == 0) {
                    col = .{ 0, 0, 0, 0 };
                    col[3] = @floatCast(@as(f64, col[3]) * self.alpha_mul);
                    return col;
                }
                const tx: usize = @min(self.tile_w - 1, @as(usize, @intFromFloat(u * @as(f64, @floatFromInt(self.tile_w)))));
                const ty: usize = @min(self.tile_h - 1, @as(usize, @intFromFloat(v * @as(f64, @floatFromInt(self.tile_h)))));
                const idx = (ty * self.tile_w + tx) * 4;
                const a = tile[idx + 3];
                if (a > 0) {
                    col = .{ tile[idx] / a, tile[idx + 1] / a, tile[idx + 2] / a, a };
                } else {
                    col = .{ 0, 0, 0, 0 };
                }
            } else {
                col = .{ 0, 0, 0, 0 };
            }
        }
        if (self.paint.kind == 2) {
            if (self.grad) |grad| {
                var t: f64 = 0;
                if (grad.radial) {
                    const dx = x - self.gx1;
                    const dy = y - self.gy1;
                    t = if (self.gr > 0) @sqrt(dx * dx + dy * dy) / self.gr else 1;
                } else {
                    const dx = self.gx2 - self.gx1;
                    const dy = self.gy2 - self.gy1;
                    const len2 = dx * dx + dy * dy;
                    t = if (len2 > 0) ((x - self.gx1) * dx + (y - self.gy1) * dy) / len2 else 0;
                }
                col = svgGradientColor(grad, t);
            }
        }
        col[3] = @floatCast(@as(f64, col[3]) * self.alpha_mul);
        return col;
    }
};
fn svgMakePaintEval(ctx: *SvgCtx, paint: SvgPaint, state: *const SvgState, user_bbox: [4]f64, alpha_mul: f64) SvgPaintEval {
    var ev = SvgPaintEval{ .paint = paint, .alpha_mul = alpha_mul };
    if (paint.kind == 2 and paint.grad >= 0 and @as(usize, @intCast(paint.grad)) < ctx.grads.len) {
        const grad = &ctx.grads.ptr.?[@intCast(paint.grad)];
        ev.grad = grad;
        var ux1 = grad.x1;
        var uy1 = grad.y1;
        var ux2 = grad.x2;
        var uy2 = grad.y2;
        var ur = grad.r;
        if (grad.bbox_units) {
            const bw = user_bbox[2] - user_bbox[0];
            const bh = user_bbox[3] - user_bbox[1];
            ux1 = user_bbox[0] + grad.x1 * bw;
            uy1 = user_bbox[1] + grad.y1 * bh;
            ux2 = user_bbox[0] + grad.x2 * bw;
            uy2 = user_bbox[1] + grad.y2 * bh;
            ur = grad.r * @sqrt(bw * bw + bh * bh) / 1.4142135623730951;
            if (grad.radial) {
                ux2 = ux1;
                uy2 = uy1;
            }
        }
        const p1 = grad.mat.apply(ux1, uy1);
        const p2 = grad.mat.apply(ux2, uy2);
        const d1 = state.mat.apply(p1[0], p1[1]);
        const d2 = state.mat.apply(p2[0], p2[1]);
        ev.gx1 = d1[0];
        ev.gy1 = d1[1];
        ev.gx2 = d2[0];
        ev.gy2 = d2[1];
        ev.gr = ur * grad.mat.scaleFactor() * state.mat.scaleFactor();
    }
    if (paint.kind == 3 and paint.pat >= 0 and @as(usize, @intCast(paint.pat)) < ctx.patterns.len and ctx.layer_depth < 24) {
        const pat = ctx.patterns.ptr.?[@intCast(paint.pat)];
        var rx = pat.x;
        var ry = pat.y;
        var rw = pat.w;
        var rh = pat.h;
        if (pat.bbox_units) {
            const bw = user_bbox[2] - user_bbox[0];
            const bh = user_bbox[3] - user_bbox[1];
            rx = user_bbox[0] + pat.x * bw;
            ry = user_bbox[1] + pat.y * bh;
            rw = pat.w * bw;
            rh = pat.h * bh;
        }
        if (rw > 0 and rh > 0) {
            const scale = state.mat.scaleFactor() * pat.mat.scaleFactor();
            const period_x = rw * scale;
            const period_y = rh * scale;
            var tile_w: usize = if (period_x > 0 and period_x < 1e18) @intFromFloat(@max(1, @min(4096, @ceil(period_x * @as(f64, @floatFromInt(ctx.ss)))))) else 0;
            var tile_h: usize = if (period_y > 0 and period_y < 1e18) @intFromFloat(@max(1, @min(4096, @ceil(period_y * @as(f64, @floatFromInt(ctx.ss)))))) else 0;
            while (tile_w > 1 and tile_h > 1 and tile_w * tile_h > 4194304) {
                if (tile_w >= tile_h) tile_w = (tile_w + 1) / 2 else tile_h = (tile_h + 1) / 2;
            }
            const alloc_w = ((tile_w + ctx.ss - 1) / ctx.ss) * ctx.ss;
            const alloc_h = ((tile_h + ctx.ss - 1) / ctx.ss) * ctx.ss;
            if (tile_w > 0 and tile_h > 0) {
            if (allocZero(alloc_w * alloc_h * 4 * 4)) |raw| {
                const tile: [*]f32 = @ptrCast(@alignCast(raw));
                var sub = ctx.*;
                sub.w = @max(1, (tile_w + ctx.ss - 1) / ctx.ss);
                sub.h = @max(1, (tile_h + ctx.ss - 1) / ctx.ss);
                sub.buf = tile;
                sub.layer_depth = ctx.layer_depth + 1;
                sub.clip_mode = false;
                var tile_state = SvgState{};
                tile_state.color = state.color;
                tile_state.font_size = state.font_size;
                const tile_fx = @min(1, @as(f64, @floatFromInt(tile_w)) / (period_x * @as(f64, @floatFromInt(ctx.ss))));
                const tile_fy = @min(1, @as(f64, @floatFromInt(tile_h)) / (period_y * @as(f64, @floatFromInt(ctx.ss))));
                if (pat.has_vb and pat.vb[2] > 0 and pat.vb[3] > 0) {
                    const sx = period_x / pat.vb[2] * tile_fx;
                    const sy = period_y / pat.vb[3] * tile_fy;
                    tile_state.mat = .{ .a = sx, .d = sy, .e = -pat.vb[0] * sx, .f = -pat.vb[1] * sy };
                } else {
                    tile_state.mat = .{ .a = scale * tile_fx, .d = scale * tile_fy, .e = -rx * scale * tile_fx, .f = -ry * scale * tile_fy };
                }
                const saved_w = sub.w;
                const saved_h = sub.h;
                _ = saved_w;
                _ = saved_h;
                svgWalk(&sub, pat.content_start, pat.content_end, tile_state, 0);
                if (sub.oom) ctx.oom = true;
                ev.tile = tile;
                ev.tile_w = sub.w * ctx.ss;
                ev.tile_h = sub.h * ctx.ss;
                ev.period_x = period_x;
                ev.period_y = period_y;
                const origin = state.mat.apply(rx, ry);
                ev.origin_x = origin[0];
                ev.origin_y = origin[1];
                const forward = state.mat.mul(pat.mat).mul(.{ .a = rw, .d = rh, .e = rx, .f = ry });
                if (forward.inverse()) |inv| {
                    ev.pat_inv = inv;
                    ev.pat_inv_ok = true;
                }
            } else {
                ctx.oom = true;
            }
            }
        }
    }
    return ev;
}
fn svgComposite(ctx: *SvgCtx, sx: usize, sy: usize, col: [4]f32) void {
    const sw = ctx.w * ctx.ss;
    const idx = (sy * sw + sx) * 4;
    const a: f32 = @max(0, @min(1, col[3]));
    if (a <= 0) return;
    const inv = 1 - a;
    ctx.buf[idx] = col[0] * a + ctx.buf[idx] * inv;
    ctx.buf[idx + 1] = col[1] * a + ctx.buf[idx + 1] * inv;
    ctx.buf[idx + 2] = col[2] * a + ctx.buf[idx + 2] * inv;
    ctx.buf[idx + 3] = a + ctx.buf[idx + 3] * inv;
}
const SvgEdge = struct { x1: f64, y1: f64, x2: f64, y2: f64 };
const SvgHit = struct { x: f64, d: i32 };
fn svgFillPath(ctx: *SvgCtx, dev: *const SvgPath, ev: *const SvgPaintEval, evenodd: bool) void {
    if (dev.pts.len == 0 or dev.starts.len == 0) return;
    var edges = svgVec(SvgEdge){};
    defer edges.deinit();
    var min_y: f64 = 1e30;
    var max_y: f64 = -1e30;
    for (0..dev.starts.len) |si| {
        const start = dev.starts.ptr.?[si];
        const end = if (si + 1 < dev.starts.len) dev.starts.ptr.?[si + 1] else dev.pts.len;
        if (end - start < 2) continue;
        for (start..end) |i| {
            const p1 = dev.pts.ptr.?[i];
            const p2 = dev.pts.ptr.?[if (i + 1 < end) i + 1 else start];
            if (p1.y == p2.y) continue;
            if (!(p1.y == p1.y) or !(p2.y == p2.y) or !(p1.x == p1.x) or !(p2.x == p2.x)) continue;
            if (!edges.append(.{ .x1 = p1.x, .y1 = p1.y, .x2 = p2.x, .y2 = p2.y })) {
                ctx.oom = true;
                return;
            }
            min_y = @min(min_y, @min(p1.y, p2.y));
            max_y = @max(max_y, @max(p1.y, p2.y));
        }
    }
    if (edges.len == 0) return;
    const ssf: f64 = @floatFromInt(ctx.ss);
    const sh: i64 = @intCast(ctx.h * ctx.ss);
    const sw: i64 = @intCast(ctx.w * ctx.ss);
    const shf: f64 = @floatFromInt(sh);
    const swf: f64 = @floatFromInt(sw);
    const row0: i64 = @intFromFloat(@max(0, @min(shf, @floor(min_y * ssf))));
    const row1: i64 = @intFromFloat(@max(0, @min(shf, @ceil(max_y * ssf))));
    if (row1 <= row0) return;
    var order = svgVec(usize){};
    defer order.deinit();
    var order_tmp = svgVec(usize){};
    defer order_tmp.deinit();
    var active = svgVec(usize){};
    defer active.deinit();
    var hits = svgVec(SvgHit){};
    defer hits.deinit();
    var hits_tmp = svgVec(SvgHit){};
    defer hits_tmp.deinit();
    for (0..edges.len) |i| {
        if (!order.append(i) or !order_tmp.append(0)) {
            ctx.oom = true;
            return;
        }
    }
    {
        var width: usize = 1;
        while (width < edges.len) : (width *= 2) {
            var start: usize = 0;
            while (start < edges.len) : (start += 2 * width) {
                const mid = @min(start + width, edges.len);
                const end = @min(start + 2 * width, edges.len);
                var li = start;
                var ri = mid;
                var wi = start;
                while (li < mid and ri < end) {
                    const le = edges.ptr.?[order.ptr.?[li]];
                    const re = edges.ptr.?[order.ptr.?[ri]];
                    if (@min(le.y1, le.y2) <= @min(re.y1, re.y2)) {
                        order_tmp.ptr.?[wi] = order.ptr.?[li];
                        li += 1;
                    } else {
                        order_tmp.ptr.?[wi] = order.ptr.?[ri];
                        ri += 1;
                    }
                    wi += 1;
                }
                while (li < mid) : (li += 1) {
                    order_tmp.ptr.?[wi] = order.ptr.?[li];
                    wi += 1;
                }
                while (ri < end) : (ri += 1) {
                    order_tmp.ptr.?[wi] = order.ptr.?[ri];
                    wi += 1;
                }
            }
            for (0..edges.len) |i| order.ptr.?[i] = order_tmp.ptr.?[i];
        }
    }
    var next_edge: usize = 0;
    var row = row0;
    while (row < row1) : (row += 1) {
        const yc = (@as(f64, @floatFromInt(row)) + 0.5) / ssf;
        while (next_edge < edges.len) {
            const e = edges.ptr.?[order.ptr.?[next_edge]];
            if (@min(e.y1, e.y2) > yc) break;
            if (!active.append(order.ptr.?[next_edge])) {
                ctx.oom = true;
                return;
            }
            next_edge += 1;
        }
        hits.len = 0;
        var keep: usize = 0;
        for (0..active.len) |ai| {
            const e = edges.ptr.?[active.ptr.?[ai]];
            if (yc >= @max(e.y1, e.y2)) continue;
            active.ptr.?[keep] = active.ptr.?[ai];
            keep += 1;
            const t = (yc - e.y1) / (e.y2 - e.y1);
            if (!hits.append(.{ .x = e.x1 + t * (e.x2 - e.x1), .d = if (e.y2 > e.y1) 1 else -1 })) {
                ctx.oom = true;
                return;
            }
        }
        active.len = keep;
        if (hits.len < 2) continue;
        while (hits_tmp.len < hits.len) {
            if (!hits_tmp.append(.{ .x = 0, .d = 0 })) {
                ctx.oom = true;
                return;
            }
        }
        {
            var width: usize = 1;
            while (width < hits.len) : (width *= 2) {
                var start: usize = 0;
                while (start < hits.len) : (start += 2 * width) {
                    const mid = @min(start + width, hits.len);
                    const end = @min(start + 2 * width, hits.len);
                    var li = start;
                    var ri = mid;
                    var wi = start;
                    while (li < mid and ri < end) {
                        if (hits.ptr.?[li].x <= hits.ptr.?[ri].x) {
                            hits_tmp.ptr.?[wi] = hits.ptr.?[li];
                            li += 1;
                        } else {
                            hits_tmp.ptr.?[wi] = hits.ptr.?[ri];
                            ri += 1;
                        }
                        wi += 1;
                    }
                    while (li < mid) : (li += 1) {
                        hits_tmp.ptr.?[wi] = hits.ptr.?[li];
                        wi += 1;
                    }
                    while (ri < end) : (ri += 1) {
                        hits_tmp.ptr.?[wi] = hits.ptr.?[ri];
                        wi += 1;
                    }
                }
                for (0..hits.len) |i| hits.ptr.?[i] = hits_tmp.ptr.?[i];
            }
        }
        var winding: i32 = 0;
        var crossings: usize = 0;
        for (0..hits.len - 1) |i| {
            winding += hits.ptr.?[i].d;
            crossings += 1;
            const inside = if (evenodd) (crossings % 2 == 1) else (winding != 0);
            if (!inside) continue;
            const col0: i64 = @intFromFloat(@max(0, @min(swf, @ceil(hits.ptr.?[i].x * ssf - 0.5))));
            const col1: i64 = @intFromFloat(@max(0, @min(swf, @ceil(hits.ptr.?[i + 1].x * ssf - 0.5))));
            var col = col0;
            while (col < col1) : (col += 1) {
                const px = (@as(f64, @floatFromInt(col)) + 0.5) / ssf;
                svgComposite(ctx, @intCast(col), @intCast(row), ev.at(px, yc));
            }
        }
    }
}
fn svgStrokePath(ctx: *SvgCtx, dev: *const SvgPath, ev: *const SvgPaintEval, width: f64, state: *const SvgState) void {
    if (!(width > 0) or dev.pts.len == 0) return;
    const half = width / 2;
    const ssf: f64 = @floatFromInt(ctx.ss);
    const sh: i64 = @intCast(ctx.h * ctx.ss);
    const sw: i64 = @intCast(ctx.w * ctx.ss);
    var dash_prefix: [65]f64 = @splat(0);
    for (0..state.ndash) |i| dash_prefix[i + 1] = dash_prefix[i] + state.dash[i];
    const dash_total = dash_prefix[state.ndash];
    for (0..dev.starts.len) |si| {
        const start = dev.starts.ptr.?[si];
        const end = if (si + 1 < dev.starts.len) dev.starts.ptr.?[si + 1] else dev.pts.len;
        if (end - start < 1) continue;
        const seg_count = if (dev.closed.ptr.?[si]) end - start else if (end - start >= 2) end - start - 1 else 1;
        var cum_len: f64 = 0;
        for (0..seg_count) |sgi| {
            const p1 = dev.pts.ptr.?[start + sgi];
            const p2 = dev.pts.ptr.?[start + (sgi + 1) % (end - start)];
            const dx = p2.x - p1.x;
            const dy = p2.y - p1.y;
            const seg_len = @sqrt(dx * dx + dy * dy);
            if (!(seg_len >= 0) or !(p1.x > -1e18 and p1.x < 1e18) or !(p1.y > -1e18 and p1.y < 1e18) or !(p2.x > -1e18 and p2.x < 1e18) or !(p2.y > -1e18 and p2.y < 1e18)) {
                cum_len += if (seg_len >= 0) seg_len else 0;
                continue;
            }
            const swf: f64 = @floatFromInt(sw);
            const shf: f64 = @floatFromInt(sh);
            const col0: i64 = @intFromFloat(@max(0, @min(swf, @floor((@min(p1.x, p2.x) - half) * ssf))));
            const col1: i64 = @intFromFloat(@max(0, @min(swf, @ceil((@max(p1.x, p2.x) + half) * ssf))));
            const row0: i64 = @intFromFloat(@max(0, @min(shf, @floor((@min(p1.y, p2.y) - half) * ssf))));
            const row1: i64 = @intFromFloat(@max(0, @min(shf, @ceil((@max(p1.y, p2.y) + half) * ssf))));
            const seg_scale = @max(@abs(dx), @abs(dy));
            const ux: f64 = if (seg_scale > 0) (dx / seg_scale) / @sqrt((dx / seg_scale) * (dx / seg_scale) + (dy / seg_scale) * (dy / seg_scale)) else 0;
            const uy: f64 = if (seg_scale > 0) (dy / seg_scale) / @sqrt((dx / seg_scale) * (dx / seg_scale) + (dy / seg_scale) * (dy / seg_scale)) else 0;
            var row = row0;
            while (row < row1) : (row += 1) {
                const py = (@as(f64, @floatFromInt(row)) + 0.5) / ssf;
                var lo_x: f64 = 1e30;
                var hi_x: f64 = -1e30;
                for ([2]SvgPt{ p1, p2 }) |ep| {
                    const edy = py - ep.y;
                    if (@abs(edy) <= half) {
                        const exr = @sqrt(@max(0, half * half - edy * edy));
                        lo_x = @min(lo_x, ep.x - exr);
                        hi_x = @max(hi_x, ep.x + exr);
                    }
                }
                if (seg_len > 0) {
                    var strip_lo: f64 = -1e30;
                    var strip_hi: f64 = 1e30;
                    var strip_ok = true;
                    const proj_c = (py - p1.y) * uy;
                    if (ux > 0) {
                        strip_lo = @max(strip_lo, p1.x + (0 - proj_c) / ux);
                        strip_hi = @min(strip_hi, p1.x + (seg_len - proj_c) / ux);
                    } else if (ux < 0) {
                        strip_lo = @max(strip_lo, p1.x + (seg_len - proj_c) / ux);
                        strip_hi = @min(strip_hi, p1.x + (0 - proj_c) / ux);
                    } else if (proj_c < 0 or proj_c > seg_len) {
                        strip_ok = false;
                    }
                    const perp_c = (py - p1.y) * ux;
                    if (uy > 0) {
                        strip_lo = @max(strip_lo, p1.x + (perp_c - half) / uy);
                        strip_hi = @min(strip_hi, p1.x + (perp_c + half) / uy);
                    } else if (uy < 0) {
                        strip_lo = @max(strip_lo, p1.x + (perp_c + half) / uy);
                        strip_hi = @min(strip_hi, p1.x + (perp_c - half) / uy);
                    } else if (@abs(perp_c) > half) {
                        strip_ok = false;
                    }
                    if (strip_ok and strip_lo <= strip_hi) {
                        lo_x = @min(lo_x, strip_lo);
                        hi_x = @max(hi_x, strip_hi);
                    }
                }
                if (!(lo_x <= hi_x)) continue;
                const widen = 1.0 / ssf + @abs(lo_x) * 1e-12 + @abs(hi_x) * 1e-12;
                var col: i64 = @intFromFloat(@max(@as(f64, @floatFromInt(col0)), @min(@as(f64, @floatFromInt(col1)), @ceil((lo_x - widen) * ssf - 0.5))));
                const col_end: i64 = @intFromFloat(@max(@as(f64, @floatFromInt(col0)), @min(@as(f64, @floatFromInt(col1)), @floor((hi_x + widen) * ssf - 0.5) + 1)));
                while (col < col_end) : (col += 1) {
                    const px = (@as(f64, @floatFromInt(col)) + 0.5) / ssf;
                    const proj = @max(0, @min(seg_len, (px - p1.x) * ux + (py - p1.y) * uy));
                    const qx = p1.x + proj * ux;
                    const qy = p1.y + proj * uy;
                    const ddx = px - qx;
                    const ddy = py - qy;
                    if (ddx * ddx + ddy * ddy > half * half) continue;
                    if (state.ndash > 0 and dash_total > 0) {
                        const period = if (state.ndash % 2 == 1) dash_total * 2 else dash_total;
                        var dp = cum_len + proj + state.dash_offset;
                        dp = dp - period * @floor(dp / period);
                        const flipped = dp >= dash_total;
                        if (flipped) dp -= dash_total;
                        var lo: usize = 0;
                        var hi: usize = state.ndash;
                        while (lo < hi) {
                            const mid = lo + (hi - lo) / 2;
                            if (dp < dash_prefix[mid + 1]) {
                                hi = mid;
                            } else {
                                lo = mid + 1;
                            }
                        }
                        if (lo < state.ndash and (lo % 2 != 0) != flipped) continue;
                    }
                    svgComposite(ctx, @intCast(col), @intCast(row), ev.at(px, py));
                }
            }
            cum_len += seg_len;
        }
    }
}
fn svgRenderShape(ctx: *SvgCtx, user: *const SvgPath, state: *const SvgState, depth: usize) void {
    if (state.hidden or user.pts.len == 0) return;
    var bbox = [4]f64{ 1e30, 1e30, -1e30, -1e30 };
    for (0..user.pts.len) |i| {
        const p = user.pts.ptr.?[i];
        bbox[0] = @min(bbox[0], p.x);
        bbox[1] = @min(bbox[1], p.y);
        bbox[2] = @max(bbox[2], p.x);
        bbox[3] = @max(bbox[3], p.y);
    }
    var dev = SvgPath{};
    defer dev.deinit();
    for (0..user.starts.len) |si| {
        const start = user.starts.ptr.?[si];
        const end = if (si + 1 < user.starts.len) user.starts.ptr.?[si + 1] else user.pts.len;
        for (start..end) |i| {
            const p = user.pts.ptr.?[i];
            const d = state.mat.apply(p.x, p.y);
            const ok = if (i == start) dev.begin(d[0], d[1]) else dev.line(d[0], d[1]);
            if (!ok) {
                ctx.oom = true;
                return;
            }
        }
        if (user.closed.ptr.?[si]) dev.close();
    }
    if (ctx.clip_mode) {
        const ev = SvgPaintEval{ .paint = .{ .kind = 1, .color = .{ 1, 1, 1, 1 } }, .alpha_mul = 1 };
        svgFillPath(ctx, &dev, &ev, state.clip_rule_evenodd or state.fill_rule_evenodd);
        return;
    }
    if (state.fill.kind != 0) {
        const ev = svgMakePaintEval(ctx, state.fill, state, bbox, state.opacity * state.fill_opacity);
        svgFillPath(ctx, &dev, &ev, state.fill_rule_evenodd);
        if (ev.tile) |tile| freePtr(tile);
    }
    if (state.stroke.kind != 0 and state.stroke_width > 0) {
        const ev = svgMakePaintEval(ctx, state.stroke, state, bbox, state.opacity * state.stroke_opacity);
        svgStrokePath(ctx, &dev, &ev, state.stroke_width * state.mat.scaleFactor(), state);
        if (ev.tile) |tile| freePtr(tile);
    }
    if (state.marker_refs[0].has or state.marker_refs[1].has or state.marker_refs[2].has) {
        svgRenderMarkers(ctx, user, state, depth);
    }
}

const SvgTag = struct {
    name: [*]const u8,
    nlen: usize,
    tag_start: usize,
    content_start: usize,
    self_closing: bool,
    is_close: bool,
};
fn svgNextTag(data: [*]const u8, len: usize, pos_in: usize, end: usize) ?SvgTag {
    _ = len;
    var pos = pos_in;
    while (pos < end) {
        if (data[pos] != '<') {
            pos += 1;
            continue;
        }
        if (pos + 3 < end and data[pos + 1] == '!' and data[pos + 2] == '-' and data[pos + 3] == '-') {
            pos += 4;
            while (pos + 2 < end and !(data[pos] == '-' and data[pos + 1] == '-' and data[pos + 2] == '>')) pos += 1;
            pos = minUsize(pos + 3, end);
            continue;
        }
        if (pos + 1 < end and (data[pos + 1] == '?' or data[pos + 1] == '!')) {
            while (pos < end and data[pos] != '>') pos += 1;
            if (pos < end) pos += 1;
            continue;
        }
        const tag_start = pos;
        pos += 1;
        var is_close = false;
        if (pos < end and data[pos] == '/') {
            is_close = true;
            pos += 1;
        }
        const name_start = pos;
        while (pos < end and ((data[pos] >= 'a' and data[pos] <= 'z') or (data[pos] >= 'A' and data[pos] <= 'Z') or (data[pos] >= '0' and data[pos] <= '9') or data[pos] == '-' or data[pos] == '_' or data[pos] == ':' or data[pos] == '.')) pos += 1;
        const nlen = pos - name_start;
        if (nlen == 0) continue;
        var quote: u8 = 0;
        var scan = pos;
        while (scan < end) {
            const ch = data[scan];
            if (quote != 0) {
                if (ch == quote) quote = 0;
            } else if (ch == '"' or ch == '\'') {
                quote = ch;
            } else if (ch == '>') {
                break;
            }
            scan += 1;
        }
        if (scan >= end) return null;
        const self_closing = scan > tag_start and data[scan - 1] == '/';
        return SvgTag{ .name = data + name_start, .nlen = nlen, .tag_start = tag_start, .content_start = scan + 1, .self_closing = self_closing, .is_close = is_close };
    }
    return null;
}
fn svgFindMatching(data: [*]const u8, len: usize, tag: SvgTag, end: usize) [2]usize {
    if (tag.self_closing) return .{ tag.content_start, tag.content_start };
    var depth: usize = 1;
    var pos = tag.content_start;
    while (svgNextTag(data, len, pos, end)) |t| {
        if (svgSliceEq(t.name, t.nlen, tag.name[0..tag.nlen])) {
            if (t.is_close) {
                depth -= 1;
                if (depth == 0) return .{ t.tag_start, t.content_start };
            } else if (!t.self_closing) {
                depth += 1;
            }
        }
        pos = t.content_start;
    }
    return .{ end, end };
}
fn svgFindMatchingCtx(ctx: *SvgCtx, tag: SvgTag, end: usize) [2]usize {
    const slot = (tag.tag_start *% 2654435761) >> 26 & 63;
    const entry = &ctx.match_cache[slot];
    if (entry.valid and entry.tag_start == tag.tag_start and entry.end == end) return .{ entry.m0, entry.m1 };
    const result = svgFindMatching(ctx.data, ctx.len, tag, end);
    entry.* = .{ .tag_start = tag.tag_start, .end = end, .m0 = result[0], .m1 = result[1], .valid = true };
    return result;
}
fn svgApplyDecl(ctx: *const SvgCtx, state: *SvgState, prop: [*]const u8, plen: usize, val: [*]const u8, vlen: usize, transform_out: *?SvgAttr) void {
    const tr = svgTrim(val, vlen);
    const v = val + tr[0];
    const n = tr[1] - tr[0];
    if (svgSliceEqCi(prop, plen, "fill")) {
        if (svgSliceEqCi(v, n, "context-stroke")) {
            state.fill = state.stroke;
        } else if (svgSliceEqCi(v, n, "context-fill")) {
            state.fill = state.fill;
        } else if (svgParsePaint(ctx, v, n, state.color)) |paint| state.fill = paint;
    } else if (svgSliceEqCi(prop, plen, "stroke")) {
        if (svgSliceEqCi(v, n, "context-fill")) {
            state.stroke = state.fill;
        } else if (svgSliceEqCi(v, n, "context-stroke")) {
            state.stroke = state.stroke;
        } else if (svgParsePaint(ctx, v, n, state.color)) |paint| state.stroke = paint;
    } else if (svgSliceEqCi(prop, plen, "color")) {
        if (svgParseColor(v, n, state.color)) |col| state.color = col;
    } else if (svgSliceEqCi(prop, plen, "stroke-width")) {
        var pos: usize = 0;
        if (svgParseNum(v, n, &pos)) |num| state.stroke_width = num;
    } else if (svgSliceEqCi(prop, plen, "opacity")) {
        var pos: usize = 0;
        if (svgParseNum(v, n, &pos)) |num| {
            var oval = num;
            if (pos < n and v[pos] == '%') oval = num / 100.0;
            state.opacity = @max(0, @min(1, oval));
        }
    } else if (svgSliceEqCi(prop, plen, "fill-opacity")) {
        var pos: usize = 0;
        if (svgParseNum(v, n, &pos)) |num| state.fill_opacity = @max(0, @min(1, num));
    } else if (svgSliceEqCi(prop, plen, "stroke-opacity")) {
        var pos: usize = 0;
        if (svgParseNum(v, n, &pos)) |num| state.stroke_opacity = @max(0, @min(1, num));
    } else if (svgSliceEqCi(prop, plen, "fill-rule")) {
        state.fill_rule_evenodd = svgSliceEqCi(v, n, "evenodd");
    } else if (svgSliceEqCi(prop, plen, "display")) {
        if (svgSliceEqCi(v, n, "none")) state.hidden = true;
    } else if (svgSliceEqCi(prop, plen, "visibility")) {
        if (svgSliceEqCi(v, n, "hidden") or svgSliceEqCi(v, n, "collapse")) state.hidden = true;
    } else if (svgSliceEqCi(prop, plen, "stroke-dasharray")) {
        if (svgSliceEqCi(v, n, "none")) {
            state.ndash = 0;
        } else {
            var pos: usize = 0;
            var cnt: usize = 0;
            var valid = true;
            while (true) {
                const num = svgParseNum(v, n, &pos) orelse break;
                if (!(num >= 0)) valid = false;
                if (cnt >= state.dash.len) {
                    valid = false;
                    break;
                }
                state.dash[cnt] = num;
                cnt += 1;
            }
            state.ndash = if (valid) cnt else 0;
        }
    } else if (svgSliceEqCi(prop, plen, "stroke-dashoffset")) {
        var pos: usize = 0;
        if (svgParseNum(v, n, &pos)) |num| state.dash_offset = num;
    } else if (svgSliceEqCi(prop, plen, "transform")) {
        transform_out.* = SvgAttr{ .name = prop, .nlen = plen, .val = v, .vlen = n };
    } else if (svgSliceEqCi(prop, plen, "font-size")) {
        var pos: usize = 0;
        if (svgParseNum(v, n, &pos)) |num| {
            if (pos < n and v[pos] == '%') {
                state.font_size = state.font_size * num / 100.0;
            } else if (pos + 1 < n and v[pos] == 'e' and v[pos + 1] == 'm') {
                state.font_size = state.font_size * num;
            } else if (pos + 1 < n and v[pos] == 'p' and v[pos + 1] == 't') {
                state.font_size = num * 96.0 / 72.0;
            } else {
                state.font_size = num;
            }
        } else if (svgSliceEqCi(v, n, "xx-small")) {
            state.font_size = 9;
        } else if (svgSliceEqCi(v, n, "x-small")) {
            state.font_size = 10;
        } else if (svgSliceEqCi(v, n, "small")) {
            state.font_size = 13;
        } else if (svgSliceEqCi(v, n, "medium")) {
            state.font_size = 16;
        } else if (svgSliceEqCi(v, n, "large")) {
            state.font_size = 18;
        } else if (svgSliceEqCi(v, n, "x-large")) {
            state.font_size = 24;
        } else if (svgSliceEqCi(v, n, "xx-large")) {
            state.font_size = 32;
        }
        if (state.font_size < 0) state.font_size = 0;
    } else if (svgSliceEqCi(prop, plen, "font-family")) {
        var end = n;
        for (0..n) |i| {
            if (v[i] == ',') {
                end = i;
                break;
            }
        }
        const tr2 = svgTrim(v, end);
        var fv = v + tr2[0];
        var fn_len = tr2[1] - tr2[0];
        if (fn_len >= 2 and (fv[0] == '"' or fv[0] == 39) and fv[fn_len - 1] == fv[0]) {
            fv += 1;
            fn_len -= 2;
        }
        state.font_family = .{ .ptr = fv, .len = fn_len, .has = fn_len > 0 };
    } else if (svgSliceEqCi(prop, plen, "font-weight")) {
        if (svgSliceEqCi(v, n, "bold") or svgSliceEqCi(v, n, "bolder")) {
            state.font_weight = 700;
        } else if (svgSliceEqCi(v, n, "normal")) {
            state.font_weight = 400;
        } else if (svgSliceEqCi(v, n, "lighter")) {
            state.font_weight = 300;
        } else {
            var pos: usize = 0;
            if (svgParseNum(v, n, &pos)) |num| state.font_weight = @intFromFloat(@max(100, @min(900, num)));
        }
    } else if (svgSliceEqCi(prop, plen, "font-style")) {
        state.font_style = if (svgSliceEqCi(v, n, "italic")) 1 else if (svgSliceEqCi(v, n, "oblique")) 2 else 0;
    } else if (svgSliceEqCi(prop, plen, "text-anchor")) {
        if (svgSliceEqCi(v, n, "middle")) {
            state.text_anchor = 1;
        } else if (svgSliceEqCi(v, n, "end")) {
            state.text_anchor = 2;
        } else {
            state.text_anchor = 0;
        }
    } else if (svgSliceEqCi(prop, plen, "direction")) {
        state.direction = if (svgSliceEqCi(v, n, "rtl")) 1 else 0;
    } else if (svgSliceEqCi(prop, plen, "unicode-bidi")) {
        state.unicode_bidi = if (svgSliceEqCi(v, n, "embed")) 1 else if (svgSliceEqCi(v, n, "isolate")) 2 else if (svgSliceEqCi(v, n, "bidi-override")) 3 else if (svgSliceEqCi(v, n, "isolate-override")) 4 else if (svgSliceEqCi(v, n, "plaintext")) 5 else 0;
    } else if (svgSliceEqCi(prop, plen, "letter-spacing")) {
        var pos: usize = 0;
        if (svgParseNum(v, n, &pos)) |num| state.letter_spacing = num else state.letter_spacing = 0;
    } else if (svgSliceEqCi(prop, plen, "clip-path")) {
        state.clip_ref = svgParseUrlRef(v, n);
    } else if (svgSliceEqCi(prop, plen, "mask")) {
        state.mask_ref = svgParseUrlRef(v, n);
    } else if (svgSliceEqCi(prop, plen, "filter")) {
        state.filter_ref = svgParseUrlRef(v, n);
    } else if (svgSliceEqCi(prop, plen, "marker")) {
        const ref = svgParseUrlRef(v, n);
        state.marker_refs = .{ ref, ref, ref };
    } else if (svgSliceEqCi(prop, plen, "marker-start")) {
        state.marker_refs[0] = svgParseUrlRef(v, n);
    } else if (svgSliceEqCi(prop, plen, "marker-mid")) {
        state.marker_refs[1] = svgParseUrlRef(v, n);
    } else if (svgSliceEqCi(prop, plen, "marker-end")) {
        state.marker_refs[2] = svgParseUrlRef(v, n);
    } else if (svgSliceEqCi(prop, plen, "clip-rule")) {
        state.clip_rule_evenodd = svgSliceEqCi(v, n, "evenodd");
    }
}
fn svgApplyStyleText(ctx: *const SvgCtx, state: *SvgState, text: [*]const u8, n: usize, transform_out: *?SvgAttr) void {
    var i: usize = 0;
    while (i < n) {
        var j = i;
        while (j < n and text[j] != ';') j += 1;
        var colon: ?usize = null;
        for (i..j) |k| {
            if (text[k] == ':') {
                colon = k;
                break;
            }
        }
        if (colon) |ci| {
            const ptr = svgTrim(text + i, ci - i);
            svgApplyDecl(ctx, state, text + i + ptr[0], ptr[1] - ptr[0], text + ci + 1, j - ci - 1, transform_out);
        }
        i = j + 1;
    }
}
fn svgApplyState(ctx: *const SvgCtx, parent: SvgState, tag_name: [*]const u8, tag_nlen: usize, attrs: []const SvgAttr) SvgState {
    var state = parent;
    state.opacity = 1;
    state.clip_ref = .{};
    state.mask_ref = .{};
    state.filter_ref = .{};
    var transform_attr: ?SvgAttr = null;
    for (attrs) |at| {
        svgApplyDecl(ctx, &state, at.name, at.nlen, at.val, at.vlen, &transform_attr);
    }
    const class_attr = svgGetAttr(attrs, "class");
    const id_attr = svgGetAttr(attrs, "id");
    for (0..ctx.rules.len) |ri| {
        const rule = ctx.rules.ptr.?[ri];
        var matches = false;
        if (rule.kind == 0) {
            matches = svgSliceEqCi(tag_name, tag_nlen, rule.name[0..rule.nlen]);
        } else if (rule.kind == 1) {
            if (id_attr) |ia| matches = svgSliceEq(ia.val, ia.vlen, rule.name[0..rule.nlen]);
        } else if (rule.kind == 2) {
            if (class_attr) |ca| {
                var pos: usize = 0;
                while (pos < ca.vlen) {
                    while (pos < ca.vlen and (ca.val[pos] == ' ' or ca.val[pos] == '\t')) pos += 1;
                    const cs = pos;
                    while (pos < ca.vlen and ca.val[pos] != ' ' and ca.val[pos] != '\t') pos += 1;
                    if (pos > cs and svgSliceEq(ca.val + cs, pos - cs, rule.name[0..rule.nlen])) matches = true;
                }
            }
        }
        if (matches) svgApplyStyleText(ctx, &state, rule.decl, rule.dlen, &transform_attr);
    }
    if (svgGetAttr(attrs, "style")) |style_attr| {
        svgApplyStyleText(ctx, &state, style_attr.val, style_attr.vlen, &transform_attr);
    }
    if (transform_attr) |ta| {
        state.mat = state.mat.mul(svgParseTransform(ta.val, ta.vlen));
    }
    return state;
}
fn svgEllipsePath(path: *SvgPath, cx: f64, cy: f64, rx: f64, ry: f64) bool {
    const steps: usize = 72;
    for (0..steps) |i| {
        const t = @as(f64, @floatFromInt(i)) * 6.283185307179586 / @as(f64, @floatFromInt(steps));
        const x = cx + rx * @cos(t);
        const y = cy + ry * @sin(t);
        const ok = if (i == 0) path.begin(x, y) else path.lineVertex(x, y, false);
        if (!ok) return false;
    }
    path.close();
    return true;
}
fn svgRectPath(path: *SvgPath, x: f64, y: f64, w: f64, h: f64, rx_in: f64, ry_in: f64) bool {
    var rx = @min(rx_in, w / 2);
    var ry = @min(ry_in, h / 2);
    if (rx < 0) rx = 0;
    if (ry < 0) ry = 0;
    if (rx == 0 or ry == 0) {
        if (!path.begin(x, y)) return false;
        if (!path.line(x + w, y)) return false;
        if (!path.line(x + w, y + h)) return false;
        if (!path.line(x, y + h)) return false;
        path.close();
        return true;
    }
    if (!path.begin(x + rx, y)) return false;
    if (!path.line(x + w - rx, y)) return false;
    if (!svgArc(path, x + w - rx, y, rx, ry, 0, false, true, x + w, y + ry)) return false;
    if (!path.line(x + w, y + h - ry)) return false;
    if (!svgArc(path, x + w, y + h - ry, rx, ry, 0, false, true, x + w - rx, y + h)) return false;
    if (!path.line(x + rx, y + h)) return false;
    if (!svgArc(path, x + rx, y + h, rx, ry, 0, false, true, x, y + h - ry)) return false;
    if (!path.line(x, y + ry)) return false;
    if (!svgArc(path, x, y + ry, rx, ry, 0, false, true, x + rx, y)) return false;
    path.close();
    return true;
}

fn svgFindId(ctx: *const SvgCtx, ref: SvgRef) ?SvgIdSpan {
    if (!ref.has) return null;
    if (ctx.id_index) |t| {
        const v = svgLookupIndex(t, ctx.id_index_mask, ref.ptr, ref.len, svgSpanIdAt, ctx);
        if (v >= 0) return ctx.ids.ptr.?[@intCast(v)];
        return null;
    }
    for (0..ctx.ids.len) |i| {
        const span = ctx.ids.ptr.?[i];
        if (span.id_len == ref.len and svgSliceEq(span.id_ptr, span.id_len, ref.ptr[0..ref.len])) return span;
    }
    return null;
}
fn svgAllocLayer(ctx: *SvgCtx) ?[*]f32 {
    const raw = allocZero(ctx.w * ctx.ss * ctx.h * ctx.ss * 4 * 4) orelse {
        ctx.oom = true;
        return null;
    };
    return @ptrCast(@alignCast(raw));
}
fn svgBlurBuf(buf: [*]f32, w: usize, h: usize, sigma_x: f64, sigma_y: f64, wrap: bool) bool {
    if (!(sigma_x > 0.01) and !(sigma_y > 0.01)) return true;
    const raw = allocZero(w * h * 4 * 4) orelse return false;
    const tmp: [*]f32 = @ptrCast(@alignCast(raw));
    defer freePtr(tmp);
    const passes = [2]f64{ sigma_x, sigma_y };
    for (0..2) |pass| {
        const sigma = passes[pass];
        if (!(sigma > 0.01)) continue;
        var weights: [256]f64 = @splat(0);
        const r_usize: usize = if (sigma >= 43) 127 else @intCast(@as(i64, @intFromFloat(@ceil(sigma * 3))));
        var wsum: f64 = 0;
        for (0..2 * r_usize + 1) |i| {
            const d: f64 = @as(f64, @floatFromInt(@as(i64, @intCast(i)) - @as(i64, @intCast(r_usize))));
            weights[i] = expF(-d * d / (2 * sigma * sigma));
            wsum += weights[i];
        }
        const src = if (pass == 0) buf else tmp;
        const dst = if (pass == 0) tmp else buf;
        if (pass == 1 and !(sigma_x > 0.01)) {
            _ = c.memcpy(tmp, buf, w * h * 4 * 4);
        }
        for (0..h) |y| {
            for (0..w) |x| {
                var acc: [4]f64 = @splat(0);
                for (0..2 * r_usize + 1) |i| {
                    const d: i64 = @as(i64, @intCast(i)) - @as(i64, @intCast(r_usize));
                    var sx: i64 = @intCast(x);
                    var sy: i64 = @intCast(y);
                    if (pass == 0) sx += d else sy += d;
                    if (wrap) {
                        sx = @mod(sx, @as(i64, @intCast(w)));
                        sy = @mod(sy, @as(i64, @intCast(h)));
                    } else {
                        sx = clampI32(@intCast(sx), 0, @intCast(w - 1));
                        sy = clampI32(@intCast(sy), 0, @intCast(h - 1));
                    }
                    const idx = (@as(usize, @intCast(sy)) * w + @as(usize, @intCast(sx))) * 4;
                    for (0..4) |ch| acc[ch] += weights[i] * src[idx + ch];
                }
                const didx = (y * w + x) * 4;
                for (0..4) |ch| dst[didx + ch] = @floatCast(acc[ch] / wsum);
            }
        }
        if (pass == 0 and !(sigma_y > 0.01)) {
            _ = c.memcpy(buf, tmp, w * h * 4 * 4);
        }
    }
    return true;
}
fn svgCompositeOver(dst: [*]f32, src: [*]const f32, n: usize) void {
    for (0..n) |i| {
        const idx = i * 4;
        const sa = @max(0, @min(1, src[idx + 3]));
        const inv = 1 - sa;
        dst[idx] = src[idx] + dst[idx] * inv;
        dst[idx + 1] = src[idx + 1] + dst[idx + 1] * inv;
        dst[idx + 2] = src[idx + 2] + dst[idx + 2] * inv;
        dst[idx + 3] = sa + dst[idx + 3] * inv;
    }
}
const SvgFilterBufs = struct {
    names: [12]SvgRef = @splat(.{}),
    bufs: [12]?[*]f32 = @splat(null),
    rects: [12][4]f64 = @splat(.{ 0, 0, 0, 0 }),
    count: usize = 0,
    prev: ?[*]f32 = null,
    prev_rect: [4]f64 = .{ 0, 0, 0, 0 },
    spill: ?[*]f32 = null,
    alpha_spill: ?[*]f32 = null,
    fn inTable(self: *SvgFilterBufs, buf: [*]f32) bool {
        for (0..self.count) |i| {
            if (self.bufs[i] != null and self.bufs[i].? == buf) return true;
        }
        return false;
    }
    fn resolve(self: *SvgFilterBufs, ctx: *SvgCtx, source: [*]f32, name: ?SvgAttr) ?[*]f32 {
        if (name == null) {
            if (self.prev) |p| return p;
            return source;
        }
        const at = name.?;
        const tr = svgTrim(at.val, at.vlen);
        const v = at.val + tr[0];
        const n = tr[1] - tr[0];
        if (svgSliceEq(v, n, "SourceGraphic")) return source;
        if (svgSliceEq(v, n, "SourceAlpha")) {
            if (self.alpha_spill) |buf| return buf;
            const buf = svgAllocLayer(ctx) orelse return null;
            const total = ctx.w * ctx.ss * ctx.h * ctx.ss;
            for (0..total) |i| buf[i * 4 + 3] = source[i * 4 + 3];
            self.alpha_spill = buf;
            return buf;
        }
        for (0..self.count) |i| {
            if (self.names[i].has and self.names[i].len == n and svgSliceEq(self.names[i].ptr, n, v[0..n])) return self.bufs[i];
        }
        return source;
    }
    fn rectOf(self: *SvgFilterBufs, name: ?SvgAttr, fallback: [4]f64) [4]f64 {
        if (name == null) {
            if (self.prev != null) return self.prev_rect;
            return fallback;
        }
        const at = name.?;
        const tr = svgTrim(at.val, at.vlen);
        const v = at.val + tr[0];
        const n = tr[1] - tr[0];
        for (0..self.count) |i| {
            if (self.names[i].has and self.names[i].len == n and svgSliceEq(self.names[i].ptr, n, v[0..n])) return self.rects[i];
        }
        return fallback;
    }
    fn store(self: *SvgFilterBufs, result: ?SvgAttr, buf: [*]f32) void {
        self.storeRect(result, buf, self.prev_rect);
    }
    fn storeRect(self: *SvgFilterBufs, result: ?SvgAttr, buf: [*]f32, rect: [4]f64) void {
        if (self.spill) |old| {
            if (old != buf and !self.inTable(old)) freePtr(old);
            self.spill = null;
        }
        self.prev = buf;
        self.prev_rect = rect;
        if (result) |at| {
            const tr = svgTrim(at.val, at.vlen);
            if (tr[1] > tr[0]) {
                const rname = at.val + tr[0];
                const rnlen = tr[1] - tr[0];
                for (0..self.count) |i| {
                    if (self.names[i].has and self.names[i].len == rnlen and svgSliceEq(self.names[i].ptr, rnlen, rname[0..rnlen])) {
                        if (self.bufs[i]) |old| {
                            if (old != buf) freePtr(old);
                        }
                        self.bufs[i] = buf;
                        self.rects[i] = rect;
                        return;
                    }
                }
                if (self.count < 12) {
                    self.names[self.count] = .{ .ptr = rname, .len = rnlen, .has = true };
                    self.bufs[self.count] = buf;
                    self.rects[self.count] = rect;
                    self.count += 1;
                    return;
                }
                self.spill = buf;
                return;
            }
        }
        self.spill = buf;
    }
    fn deinit(self: *SvgFilterBufs) void {
        for (0..self.count) |i| {
            if (self.bufs[i]) |b| freePtr(b);
        }
        if (self.spill) |b| {
            if (!self.inTable(b)) freePtr(b);
        }
        if (self.alpha_spill) |b| {
            if (!self.inTable(b)) freePtr(b);
        }
    }
};
fn svgFilterCopy(ctx: *SvgCtx, src: [*]const f32) ?[*]f32 {
    const buf = svgAllocLayer(ctx) orelse return null;
    _ = c.memcpy(buf, src, ctx.w * ctx.ss * ctx.h * ctx.ss * 4 * 4);
    return buf;
}

fn svgLayerBbox(ctx: *SvgCtx, layer: [*]const f32) [4]f64 {
    const sw = ctx.w * ctx.ss;
    const sh = ctx.h * ctx.ss;
    const ssf: f64 = @floatFromInt(ctx.ss);
    var min_x: usize = sw;
    var min_y: usize = sh;
    var max_x: usize = 0;
    var max_y: usize = 0;
    var found = false;
    for (0..sh) |y| {
        for (0..sw) |x| {
            if (layer[(y * sw + x) * 4 + 3] > 0.001) {
                found = true;
                if (x < min_x) min_x = x;
                if (y < min_y) min_y = y;
                if (x > max_x) max_x = x;
                if (y > max_y) max_y = y;
            }
        }
    }
    if (!found) return .{ 0, 0, @floatFromInt(ctx.w), @floatFromInt(ctx.h) };
    return .{ @as(f64, @floatFromInt(min_x)) / ssf, @as(f64, @floatFromInt(min_y)) / ssf, @as(f64, @floatFromInt(max_x + 1)) / ssf, @as(f64, @floatFromInt(max_y + 1)) / ssf };
}
fn svgAttrFrac(attrs: []const SvgAttr, name: []const u8, default: f64) f64 {
    const v = svgGetAttr(attrs, name) orelse return default;
    var pos: usize = 0;
    const num = svgParseNum(v.val, v.vlen, &pos) orelse return default;
    if (pos < v.vlen and v.val[pos] == '%') return num / 100.0;
    return num;
}
fn svgOboxRect(bbox: [4]f64, attrs: []const SvgAttr, dx: f64, dy: f64, dw: f64, dh: f64) [4]f64 {
    const bw = bbox[2] - bbox[0];
    const bh = bbox[3] - bbox[1];
    const x = bbox[0] + svgAttrFrac(attrs, "x", dx) * bw;
    const y = bbox[1] + svgAttrFrac(attrs, "y", dy) * bh;
    const w = svgAttrFrac(attrs, "width", dw) * bw;
    const h = svgAttrFrac(attrs, "height", dh) * bh;
    return .{ x, y, x + w, y + h };
}
fn svgUserRect(state: SvgState, bbox: [4]f64, attrs: []const SvgAttr, dx: f64, dy: f64, dw: f64, dh: f64) [4]f64 {
    const fx = svgAttrFrac(attrs, "x", dx);
    const fy = svgAttrFrac(attrs, "y", dy);
    const fw = svgAttrFrac(attrs, "width", dw);
    const fh = svgAttrFrac(attrs, "height", dh);
    const x_is_frac = blk: {
        const v = svgGetAttr(attrs, "x") orelse break :blk true;
        break :blk v.vlen > 0 and v.val[v.vlen - 1] == '%';
    };
    const w_is_frac = blk: {
        const v = svgGetAttr(attrs, "width") orelse break :blk true;
        break :blk v.vlen > 0 and v.val[v.vlen - 1] == '%';
    };
    if (x_is_frac and w_is_frac) return svgOboxRect(bbox, attrs, dx, dy, dw, dh);
    const ux = if (x_is_frac) 0 else svgNumAttr(attrs, "x", 0);
    const uy = svgNumAttr(attrs, "y", 0);
    const uw = if (w_is_frac) 0 else svgNumAttr(attrs, "width", 0);
    const uh = svgNumAttr(attrs, "height", 0);
    _ = fx;
    _ = fy;
    _ = fw;
    _ = fh;
    const corners = [4][2]f64{ state.mat.apply(ux, uy), state.mat.apply(ux + uw, uy), state.mat.apply(ux, uy + uh), state.mat.apply(ux + uw, uy + uh) };
    var r = [4]f64{ 1e30, 1e30, -1e30, -1e30 };
    for (corners) |corner| {
        r[0] = @min(r[0], corner[0]);
        r[1] = @min(r[1], corner[1]);
        r[2] = @max(r[2], corner[0]);
        r[3] = @max(r[3], corner[1]);
    }
    return r;
}
fn svgClipBufToRect(ctx: *SvgCtx, buf: [*]f32, rect: [4]f64) void {
    const sw = ctx.w * ctx.ss;
    const sh = ctx.h * ctx.ss;
    const ssf: f64 = @floatFromInt(ctx.ss);
    for (0..sh) |y| {
        const py = (@as(f64, @floatFromInt(y)) + 0.5) / ssf;
        for (0..sw) |x| {
            const px = (@as(f64, @floatFromInt(x)) + 0.5) / ssf;
            if (px < rect[0] or px >= rect[2] or py < rect[1] or py >= rect[3]) {
                const idx = (y * sw + x) * 4;
                buf[idx] = 0;
                buf[idx + 1] = 0;
                buf[idx + 2] = 0;
                buf[idx + 3] = 0;
            }
        }
    }
}
fn svgClipBufToQuad(ctx: *SvgCtx, buf: [*]f32, mat: SvgMat, rx: f64, ry: f64, rw: f64, rh: f64) void {
    const sw = ctx.w * ctx.ss;
    const sh = ctx.h * ctx.ss;
    const ssf: f64 = @floatFromInt(ctx.ss);
    const inv = mat.inverse();
    for (0..sh) |y| {
        const py = (@as(f64, @floatFromInt(y)) + 0.5) / ssf;
        for (0..sw) |x| {
            const px = (@as(f64, @floatFromInt(x)) + 0.5) / ssf;
            var inside = false;
            if (inv) |im| {
                const u = im.apply(px, py);
                inside = u[0] >= rx and u[0] < rx + rw and u[1] >= ry and u[1] < ry + rh;
            }
            if (!inside) {
                const idx = (y * sw + x) * 4;
                buf[idx] = 0;
                buf[idx + 1] = 0;
                buf[idx + 2] = 0;
                buf[idx + 3] = 0;
            }
        }
    }
}
fn svgSampleBilinear(buf: [*]const f32, sw: usize, sh: usize, x: f64, y: f64) [4]f32 {
    if (sw == 0 or sh == 0) return @splat(0);
    const fx = x - 0.5;
    const fy = y - 0.5;
    if (!(fx > -1 and fx < @as(f64, @floatFromInt(sw))) or !(fy > -1 and fy < @as(f64, @floatFromInt(sh)))) return @splat(0);
    const x0 = @floor(fx);
    const y0 = @floor(fy);
    const tx: f32 = @floatCast(fx - x0);
    const ty: f32 = @floatCast(fy - y0);
    var out: [4]f32 = @splat(0);
    for (0..2) |j| {
        for (0..2) |i| {
            const ix: i64 = @as(i64, @intFromFloat(x0)) + @as(i64, @intCast(i));
            const iy: i64 = @as(i64, @intFromFloat(y0)) + @as(i64, @intCast(j));
            if (ix < 0 or iy < 0 or ix >= @as(i64, @intCast(sw)) or iy >= @as(i64, @intCast(sh))) continue;
            const wgt = (if (i == 0) 1 - tx else tx) * (if (j == 0) 1 - ty else ty);
            const idx = (@as(usize, @intCast(iy)) * sw + @as(usize, @intCast(ix))) * 4;
            for (0..4) |ch| out[ch] += buf[idx + ch] * wgt;
        }
    }
    return out;
}

fn svgTurbRandom(seed: *i64) i64 {
    var result: i64 = 16807 * @mod(seed.*, 127773) - 2836 * @divTrunc(seed.*, 127773);
    if (result <= 0) result += 2147483647;
    seed.* = result;
    return result;
}
fn svgTurbNoise(selector: *const [256]u8, grads: *const [4][256][2]f64, ch: usize, x: f64, y: f64, stitch: [4]i64, use_stitch: bool) f64 {
    if (!(x > -1e300 and x < 1e300) or !(y > -1e300 and y < 1e300)) return 0;
    const xf = x - @floor(x);
    const yf = y - @floor(y);
    var gx: [2]i64 = .{ svgClampI64(@floor(x), -2147483648, 2147483647), svgClampI64(@floor(x), -2147483648, 2147483646) + 1 };
    var gy: [2]i64 = .{ svgClampI64(@floor(y), -2147483648, 2147483647), svgClampI64(@floor(y), -2147483648, 2147483646) + 1 };
    if (use_stitch) {
        for (0..2) |i| {
            if (stitch[0] > 0) gx[i] = stitch[2] - stitch[0] + @mod(gx[i] - (stitch[2] - stitch[0]), stitch[0]);
            if (stitch[1] > 0) gy[i] = stitch[3] - stitch[1] + @mod(gy[i] - (stitch[3] - stitch[1]), stitch[1]);
        }
    }
    const sx = xf * xf * (3 - 2 * xf);
    const sy = yf * yf * (3 - 2 * yf);
    var corners: [4]f64 = undefined;
    for (0..4) |ci| {
        const dx: usize = ci % 2;
        const dy: usize = ci / 2;
        const sel_x: i64 = selector[@intCast(@mod(gx[dx], 256))];
        const gi: usize = selector[@intCast(@mod(sel_x + gy[dy], 256))];
        const g = grads[ch][gi];
        corners[ci] = g[0] * (xf - @as(f64, @floatFromInt(dx))) + g[1] * (yf - @as(f64, @floatFromInt(dy)));
    }
    const top = corners[0] * (1 - sx) + corners[1] * sx;
    const bottom = corners[2] * (1 - sx) + corners[3] * sx;
    return top * (1 - sy) + bottom * sy;
}
fn svgBase64Val(ch: u8) ?u8 {
    if (ch >= 'A' and ch <= 'Z') return ch - 'A';
    if (ch >= 'a' and ch <= 'z') return ch - 'a' + 26;
    if (ch >= '0' and ch <= '9') return ch - '0' + 52;
    if (ch == '+') return 62;
    if (ch == '/') return 63;
    return null;
}
const SvgExternalLoader = *const fn (?*anyopaque, [*]const u8, usize, *?[*]u8, *usize) callconv(.c) c_int;
var svg_external_loader: ?SvgExternalLoader = null;
var svg_external_loader_ctx: ?*anyopaque = null;
export fn if_image_set_external_loader(loader: ?SvgExternalLoader, loader_ctx: ?*anyopaque) callconv(.c) void {
    svg_external_loader = loader;
    svg_external_loader_ctx = loader_ctx;
}
fn svgFeImageData(ctx: *SvgCtx, ob: [*]f32, hv: [*]const u8, hn: usize, pattrs: []const SvgAttr, state: SvgState, filter_region: [4]f64, prim_obox: bool, bbox: [4]f64) void {
    var comma: usize = 0;
    while (comma < hn and hv[comma] != ',') comma += 1;
    if (comma >= hn or !(hn > 5 and svgSliceEqCi(hv, 5, "data:"))) {
        const loader = svg_external_loader orelse return;
        var ext_data: ?[*]u8 = null;
        var ext_len: usize = 0;
        if (loader(svg_external_loader_ctx, hv, hn, &ext_data, &ext_len) != OK) return;
        const data_ptr = ext_data orelse return;
        defer if_image_buffer_free(data_ptr);
        if (ext_len == 0) return;
        var ext_img = Image{ .format = 0, .width = 0, .height = 0, .frame_count = 0, .loop_count = 0, .frames = null };
        const tw: c_int = @intCast(@max(1, @min(8192, ctx.w * 2)));
        const th: c_int = @intCast(@max(1, @min(8192, ctx.h * 2)));
        if (imageDecodeScaledRaw(data_ptr, ext_len, tw, th, &ext_img) != OK) return;
        defer imageFreeRaw(&ext_img);
        svgBlitImageToLayer(ctx, ob, &ext_img, pattrs, state, filter_region, prim_obox, bbox);
        return;
    }
    const is_b64 = blk: {
        if (comma < 7) break :blk false;
        break :blk svgSliceEqCi(hv + comma - 7, 7, ";base64");
    };
    var raw = Buf{};
    defer raw.deinit();
    if (is_b64) {
        var acc: u32 = 0;
        var nbits: u32 = 0;
        for (comma + 1..hn) |i| {
            const ch = hv[i];
            if (ch == '=') break;
            const val = svgBase64Val(ch) orelse continue;
            acc = (acc << 6) | val;
            nbits += 6;
            if (nbits >= 8) {
                nbits -= 8;
                const byte_arr = [1]u8{@intCast((acc >> @intCast(nbits)) & 0xff)};
                if (!raw.append(&byte_arr, 1)) return;
            }
        }
    } else {
        var i = comma + 1;
        while (i < hn) {
            var byte = hv[i];
            if (byte == '%' and i + 2 < hn) {
                if (svgHexVal(hv[i + 1])) |h1| {
                    if (svgHexVal(hv[i + 2])) |h2| {
                        byte = h1 * 16 + h2;
                        i += 2;
                    }
                }
            }
            const byte_arr = [1]u8{byte};
            if (!raw.append(&byte_arr, 1)) return;
            i += 1;
        }
    }
    if (raw.len == 0 or raw.ptr == null) return;
    var img = Image{ .format = 0, .width = 0, .height = 0, .frame_count = 0, .loop_count = 0, .frames = null };
    const tw: c_int = @intCast(@max(1, @min(8192, ctx.w * 2)));
    const th: c_int = @intCast(@max(1, @min(8192, ctx.h * 2)));
    if (imageDecodeScaledRaw(raw.ptr.?, raw.len, tw, th, &img) != OK) return;
    defer imageFreeRaw(&img);
    svgBlitImageToLayer(ctx, ob, &img, pattrs, state, filter_region, prim_obox, bbox);
}
fn svgBlitImageToLayer(ctx: *SvgCtx, ob: [*]f32, img: *Image, pattrs: []const SvgAttr, state: SvgState, filter_region: [4]f64, prim_obox: bool, bbox: [4]f64) void {
    if (img.frame_count <= 0 or img.frames == null) return;
    const frame = img.frames.?[0];
    const pixels = frame.pixels orelse return;
    const iw: f64 = @floatFromInt(frame.width);
    const ih: f64 = @floatFromInt(frame.height);
    if (iw <= 0 or ih <= 0) return;
    var rect = filter_region;
    if (svgGetAttr(pattrs, "x") != null or svgGetAttr(pattrs, "y") != null or svgGetAttr(pattrs, "width") != null or svgGetAttr(pattrs, "height") != null) {
        rect = if (prim_obox) svgOboxRect(bbox, pattrs, 0, 0, 1, 1) else svgUserRect(state, bbox, pattrs, 0, 0, 1, 1);
    }
    const rw = rect[2] - rect[0];
    const rh = rect[3] - rect[1];
    if (rw <= 0 or rh <= 0) return;
    var draw_w = rw;
    var draw_h = rh;
    var draw_x = rect[0];
    var draw_y = rect[1];
    const par_none = if (svgGetAttr(pattrs, "preserveAspectRatio")) |par| svgSliceEq(par.val, par.vlen, "none") else false;
    if (!par_none) {
        const sc = @min(rw / iw, rh / ih);
        draw_w = iw * sc;
        draw_h = ih * sc;
        draw_x = rect[0] + (rw - draw_w) / 2;
        draw_y = rect[1] + (rh - draw_h) / 2;
    }
    const sw = ctx.w * ctx.ss;
    const sh = ctx.h * ctx.ss;
    const ssf: f64 = @floatFromInt(ctx.ss);
    for (0..sh) |y| {
        const py = (@as(f64, @floatFromInt(y)) + 0.5) / ssf;
        if (py < draw_y or py >= draw_y + draw_h) continue;
        const fy = (py - draw_y) / draw_h * ih;
        for (0..sw) |x| {
            const px = (@as(f64, @floatFromInt(x)) + 0.5) / ssf;
            if (px < draw_x or px >= draw_x + draw_w) continue;
            const fx = (px - draw_x) / draw_w * iw;
            const ix: usize = @min(@as(usize, @intCast(frame.width - 1)), @as(usize, @intFromFloat(@max(fx, 0))));
            const iy: usize = @min(@as(usize, @intCast(frame.height - 1)), @as(usize, @intFromFloat(@max(fy, 0))));
            const sidx = (iy * @as(usize, @intCast(frame.width)) + ix) * 4;
            const a: f32 = @as(f32, @floatFromInt(pixels[sidx + 3])) / 255.0;
            const didx = (y * sw + x) * 4;
            ob[didx] = @as(f32, @floatFromInt(pixels[sidx])) / 255.0 * a;
            ob[didx + 1] = @as(f32, @floatFromInt(pixels[sidx + 1])) / 255.0 * a;
            ob[didx + 2] = @as(f32, @floatFromInt(pixels[sidx + 2])) / 255.0 * a;
            ob[didx + 3] = a;
        }
    }
}
fn svgApplyFilter(ctx: *SvgCtx, layer: [*]f32, ref: SvgRef, state: SvgState, bbox: [4]f64) void {
    const span = svgFindId(ctx, ref) orelse return;
    const tag = svgNextTag(ctx.data, ctx.len, span.start, span.end) orelse return;
    if (!svgSliceEq(tag.name, tag.nlen, "filter")) return;
    var attr_buf = SvgAttrs{};
    defer attr_buf.deinit();
    _ = svgParseAttrs(ctx.data + tag.tag_start, tag.content_start - tag.tag_start, &attr_buf);
    const fattrs = attr_buf.slice();
    const matching = svgFindMatchingCtx(ctx, tag, span.end);
    const sw = ctx.w * ctx.ss;
    const sh = ctx.h * ctx.ss;
    const total = sw * sh;
    const scale = state.mat.scaleFactor() * @as(f64, @floatFromInt(ctx.ss));
    const filter_obox = if (svgGetAttr(fattrs, "filterUnits")) |fu| !svgSliceEq(fu.val, fu.vlen, "userSpaceOnUse") else true;
    const filter_region = if (filter_obox) svgOboxRect(bbox, fattrs, -0.1, -0.1, 1.2, 1.2) else svgUserRect(state, bbox, fattrs, -0.1, -0.1, 1.2, 1.2);
    const prim_obox = if (svgGetAttr(fattrs, "filterPrimitiveUnits")) |fu| svgSliceEq(fu.val, fu.vlen, "objectBoundingBox") else false;
    var bufs = SvgFilterBufs{};
    bufs.prev_rect = filter_region;
    defer bufs.deinit();
    var pos = tag.content_start;
    var any = false;
    while (svgNextTag(ctx.data, ctx.len, pos, matching[0])) |ptag| {
        pos = ptag.content_start;
        if (ptag.is_close) continue;
        const pmatch = svgFindMatchingCtx(ctx, ptag, matching[0]);
        pos = pmatch[1];
        var pattr_buf = SvgAttrs{};
        defer pattr_buf.deinit();
        _ = svgParseAttrs(ctx.data + ptag.tag_start, ptag.content_start - ptag.tag_start, &pattr_buf);
        const pattrs = pattr_buf.slice();
        const pname = ptag.name;
        const pnlen = ptag.nlen;
        const in_buf = bufs.resolve(ctx, layer, svgGetAttr(pattrs, "in")) orelse return;
        var out_buf: ?[*]f32 = null;
        if (svgSliceEq(pname, pnlen, "feGaussianBlur")) {
            out_buf = svgFilterCopy(ctx, in_buf);
            if (out_buf) |ob| {
                var sx: f64 = 0;
                var sy: f64 = 0;
                if (svgGetAttr(pattrs, "stdDeviation")) |sd| {
                    var p: usize = 0;
                    sx = svgParseNum(sd.val, sd.vlen, &p) orelse 0;
                    sy = svgParseNum(sd.val, sd.vlen, &p) orelse sx;
                }
                const wrap = if (svgGetAttr(pattrs, "edgeMode")) |em| svgSliceEq(em.val, em.vlen, "wrap") else false;
                if (!svgBlurBuf(ob, sw, sh, sx * scale, sy * scale, wrap)) ctx.oom = true;
            }
        } else if (svgSliceEq(pname, pnlen, "feOffset")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                const dx: i64 = svgClampI64(@round(svgNumAttr(pattrs, "dx", 0) * scale), -1000000000, 1000000000);
                const dy: i64 = svgClampI64(@round(svgNumAttr(pattrs, "dy", 0) * scale), -1000000000, 1000000000);
                for (0..sh) |y| {
                    for (0..sw) |x| {
                        const sx2: i64 = @as(i64, @intCast(x)) - dx;
                        const sy2: i64 = @as(i64, @intCast(y)) - dy;
                        if (sx2 < 0 or sy2 < 0 or sx2 >= @as(i64, @intCast(sw)) or sy2 >= @as(i64, @intCast(sh))) continue;
                        const sidx = (@as(usize, @intCast(sy2)) * sw + @as(usize, @intCast(sx2))) * 4;
                        const didx = (y * sw + x) * 4;
                        for (0..4) |ch| ob[didx + ch] = in_buf[sidx + ch];
                    }
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feFlood")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                var col: [4]f32 = .{ 0, 0, 0, 1 };
                if (svgGetAttr(pattrs, "flood-color")) |fc| {
                    if (svgParseColor(fc.val, fc.vlen, col)) |parsed| col = parsed;
                }
                const fo = svgNumAttr(pattrs, "flood-opacity", 1);
                const a: f32 = @floatCast(@as(f64, col[3]) * @max(0, @min(1, fo)));
                for (0..total) |i| {
                    ob[i * 4] = col[0] * a;
                    ob[i * 4 + 1] = col[1] * a;
                    ob[i * 4 + 2] = col[2] * a;
                    ob[i * 4 + 3] = a;
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feColorMatrix")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                var m: [20]f64 = .{ 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0 };
                var lum_alpha = false;
                const type_attr = svgGetAttr(pattrs, "type");
                const values_attr = svgGetAttr(pattrs, "values");
                if (type_attr) |ta| {
                    if (svgSliceEq(ta.val, ta.vlen, "saturate")) {
                        var s: f64 = 1;
                        if (values_attr) |va| {
                            var p: usize = 0;
                            s = svgParseNum(va.val, va.vlen, &p) orelse 1;
                        }
                        m = .{
                            0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0, 0,
                            0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0, 0,
                            0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s, 0, 0,
                            0, 0, 0, 1, 0,
                        };
                    } else if (svgSliceEq(ta.val, ta.vlen, "hueRotate")) {
                        var deg: f64 = 0;
                        if (values_attr) |va| {
                            var p: usize = 0;
                            deg = svgParseNum(va.val, va.vlen, &p) orelse 0;
                        }
                        const rad = deg * 3.141592653589793 / 180.0;
                        const cs = @cos(rad);
                        const sn = @sin(rad);
                        m = .{
                            0.213 + cs * 0.787 - sn * 0.213, 0.715 - cs * 0.715 - sn * 0.715, 0.072 - cs * 0.072 + sn * 0.928, 0, 0,
                            0.213 - cs * 0.213 + sn * 0.143, 0.715 + cs * 0.285 + sn * 0.140, 0.072 - cs * 0.072 - sn * 0.283, 0, 0,
                            0.213 - cs * 0.213 - sn * 0.787, 0.715 - cs * 0.715 + sn * 0.715, 0.072 + cs * 0.928 + sn * 0.072, 0, 0,
                            0, 0, 0, 1, 0,
                        };
                    } else if (svgSliceEq(ta.val, ta.vlen, "luminanceToAlpha")) {
                        lum_alpha = true;
                    } else if (values_attr) |va| {
                        var p: usize = 0;
                        for (0..20) |i| {
                            m[i] = svgParseNum(va.val, va.vlen, &p) orelse break;
                        }
                    }
                } else if (values_attr) |va| {
                    var p: usize = 0;
                    for (0..20) |i| {
                        m[i] = svgParseNum(va.val, va.vlen, &p) orelse break;
                    }
                }
                for (0..total) |i| {
                    const idx = i * 4;
                    if (lum_alpha) {
                        ob[idx + 3] = 0.2126 * in_buf[idx] + 0.7152 * in_buf[idx + 1] + 0.0722 * in_buf[idx + 2];
                    } else {
                        const src = [4]f64{ in_buf[idx], in_buf[idx + 1], in_buf[idx + 2], in_buf[idx + 3] };
                        for (0..4) |row| {
                            var v = m[row * 5 + 4];
                            for (0..4) |col| v += m[row * 5 + col] * src[col];
                            ob[idx + row] = @floatCast(@max(0, @min(1, v)));
                        }
                    }
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feComposite")) {
            const in2 = bufs.resolve(ctx, layer, svgGetAttr(pattrs, "in2")) orelse return;
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                var op: u8 = 0;
                if (svgGetAttr(pattrs, "operator")) |oa| {
                    if (svgSliceEq(oa.val, oa.vlen, "in")) op = 1 else if (svgSliceEq(oa.val, oa.vlen, "out")) op = 2 else if (svgSliceEq(oa.val, oa.vlen, "atop")) op = 3 else if (svgSliceEq(oa.val, oa.vlen, "xor")) op = 4 else if (svgSliceEq(oa.val, oa.vlen, "arithmetic")) op = 5 else if (svgSliceEq(oa.val, oa.vlen, "lighter")) op = 6;
                }
                const k1 = svgNumAttr(pattrs, "k1", 0);
                const k2 = svgNumAttr(pattrs, "k2", 0);
                const k3 = svgNumAttr(pattrs, "k3", 0);
                const k4 = svgNumAttr(pattrs, "k4", 0);
                for (0..total) |i| {
                    const idx = i * 4;
                    const sa = @max(0, @min(1, in_buf[idx + 3]));
                    const da = @max(0, @min(1, in2[idx + 3]));
                    for (0..4) |ch| {
                        const cs: f64 = in_buf[idx + ch];
                        const cb: f64 = in2[idx + ch];
                        var v: f64 = 0;
                        switch (op) {
                            0 => v = cs + cb * (1 - sa),
                            1 => v = cs * da,
                            2 => v = cs * (1 - da),
                            3 => v = cs * da + cb * (1 - sa),
                            4 => v = cs * (1 - da) + cb * (1 - sa),
                            5 => v = k1 * cs * cb + k2 * cs + k3 * cb + k4,
                            6 => v = cs + cb,
                            else => {},
                        }
                        ob[idx + ch] = @floatCast(@max(0, @min(1, v)));
                    }
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feBlend")) {
            const in2 = bufs.resolve(ctx, layer, svgGetAttr(pattrs, "in2")) orelse return;
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                var mode: u8 = 0;
                if (svgGetAttr(pattrs, "mode")) |ma| {
                    if (svgSliceEq(ma.val, ma.vlen, "multiply")) mode = 1 else if (svgSliceEq(ma.val, ma.vlen, "screen")) mode = 2 else if (svgSliceEq(ma.val, ma.vlen, "darken")) mode = 3 else if (svgSliceEq(ma.val, ma.vlen, "lighten")) mode = 4;
                }
                for (0..total) |i| {
                    const idx = i * 4;
                    const sa = @max(0, @min(1, in_buf[idx + 3]));
                    const da = @max(0, @min(1, in2[idx + 3]));
                    for (0..3) |ch| {
                        const cs: f64 = if (sa > 0) in_buf[idx + ch] / sa else 0;
                        const cb: f64 = if (da > 0) in2[idx + ch] / da else 0;
                        var blended: f64 = cs;
                        switch (mode) {
                            1 => blended = cb * cs,
                            2 => blended = cb + cs - cb * cs,
                            3 => blended = @min(cb, cs),
                            4 => blended = @max(cb, cs),
                            else => {},
                        }
                        const v = (1 - da) * in_buf[idx + ch] + (1 - sa) * in2[idx + ch] + sa * da * blended;
                        ob[idx + ch] = @floatCast(@max(0, @min(1, v)));
                    }
                    ob[idx + 3] = sa + da * (1 - sa);
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feMerge")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                var mpos = ptag.content_start;
                while (svgNextTag(ctx.data, ctx.len, mpos, pmatch[0])) |mtag| {
                    mpos = mtag.content_start;
                    if (mtag.is_close) continue;
                    var mattr_buf = SvgAttrs{};
                    defer mattr_buf.deinit();
                    _ = svgParseAttrs(ctx.data + mtag.tag_start, mtag.content_start - mtag.tag_start, &mattr_buf);
                    const mattrs = mattr_buf.slice();
                    if (bufs.resolve(ctx, layer, svgGetAttr(mattrs, "in"))) |src| {
                        svgCompositeOver(ob, src, total);
                    }
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feDropShadow")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                var col: [4]f32 = .{ 0, 0, 0, 1 };
                if (svgGetAttr(pattrs, "flood-color")) |fc| {
                    if (svgParseColor(fc.val, fc.vlen, col)) |parsed| col = parsed;
                }
                const fo: f32 = @floatCast(@max(0, @min(1, svgNumAttr(pattrs, "flood-opacity", 1))));
                for (0..total) |i| {
                    const a = in_buf[i * 4 + 3] * col[3] * fo;
                    ob[i * 4] = col[0] * a;
                    ob[i * 4 + 1] = col[1] * a;
                    ob[i * 4 + 2] = col[2] * a;
                    ob[i * 4 + 3] = a;
                }
                var sd: f64 = 0;
                if (svgGetAttr(pattrs, "stdDeviation")) |sda| {
                    var p: usize = 0;
                    sd = svgParseNum(sda.val, sda.vlen, &p) orelse 0;
                }
                if (!svgBlurBuf(ob, sw, sh, sd * scale, sd * scale, false)) ctx.oom = true;
                const dx: i64 = svgClampI64(@round(svgNumAttr(pattrs, "dx", 0) * scale), -1000000000, 1000000000);
                const dy: i64 = svgClampI64(@round(svgNumAttr(pattrs, "dy", 0) * scale), -1000000000, 1000000000);
                if (dx != 0 or dy != 0) {
                    if (svgAllocLayer(ctx)) |shifted| {
                        for (0..sh) |y| {
                            for (0..sw) |x| {
                                const sx2: i64 = @as(i64, @intCast(x)) - dx;
                                const sy2: i64 = @as(i64, @intCast(y)) - dy;
                                if (sx2 < 0 or sy2 < 0 or sx2 >= @as(i64, @intCast(sw)) or sy2 >= @as(i64, @intCast(sh))) continue;
                                const sidx = (@as(usize, @intCast(sy2)) * sw + @as(usize, @intCast(sx2))) * 4;
                                const didx = (y * sw + x) * 4;
                                for (0..4) |ch| shifted[didx + ch] = ob[sidx + ch];
                            }
                        }
                        _ = c.memcpy(ob, shifted, total * 4 * 4);
                        freePtr(shifted);
                    }
                }
                svgCompositeOver(ob, in_buf, total);
            }
        } else if (svgSliceEq(pname, pnlen, "feMorphology")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                var rx: f64 = 0;
                var ry: f64 = 0;
                if (svgGetAttr(pattrs, "radius")) |ra| {
                    var p2: usize = 0;
                    rx = svgParseNum(ra.val, ra.vlen, &p2) orelse 0;
                    ry = svgParseNum(ra.val, ra.vlen, &p2) orelse rx;
                }
                const dilate = if (svgGetAttr(pattrs, "operator")) |oa| svgSliceEq(oa.val, oa.vlen, "dilate") else false;
                const irx: i64 = @min(@as(i64, @intCast(sw)), @max(0, svgClampI64(@round(rx * scale), 0, 1000000000)));
                const iry: i64 = @min(@as(i64, @intCast(sh)), @max(0, svgClampI64(@round(ry * scale), 0, 1000000000)));
                if (svgAllocLayer(ctx)) |tmp| {
                    defer freePtr(tmp);
                    for (0..sh) |y| {
                        for (0..sw) |x| {
                            var best: [4]f32 = if (dilate) @splat(0) else @splat(1);
                            var xx: i64 = @as(i64, @intCast(x)) - irx;
                            while (xx <= @as(i64, @intCast(x)) + irx) : (xx += 1) {
                                if (xx < 0 or xx >= @as(i64, @intCast(sw))) {
                                    if (!dilate) best = @splat(0);
                                    continue;
                                }
                                const sidx = (y * sw + @as(usize, @intCast(xx))) * 4;
                                for (0..4) |ch| {
                                    if (dilate) {
                                        best[ch] = @max(best[ch], in_buf[sidx + ch]);
                                    } else {
                                        best[ch] = @min(best[ch], in_buf[sidx + ch]);
                                    }
                                }
                            }
                            const didx = (y * sw + x) * 4;
                            for (0..4) |ch| tmp[didx + ch] = best[ch];
                        }
                    }
                    for (0..sh) |y| {
                        for (0..sw) |x| {
                            var best: [4]f32 = if (dilate) @splat(0) else @splat(1);
                            var yy: i64 = @as(i64, @intCast(y)) - iry;
                            while (yy <= @as(i64, @intCast(y)) + iry) : (yy += 1) {
                                if (yy < 0 or yy >= @as(i64, @intCast(sh))) {
                                    if (!dilate) best = @splat(0);
                                    continue;
                                }
                                const sidx = (@as(usize, @intCast(yy)) * sw + x) * 4;
                                for (0..4) |ch| {
                                    if (dilate) {
                                        best[ch] = @max(best[ch], tmp[sidx + ch]);
                                    } else {
                                        best[ch] = @min(best[ch], tmp[sidx + ch]);
                                    }
                                }
                            }
                            const didx = (y * sw + x) * 4;
                            for (0..4) |ch| ob[didx + ch] = best[ch];
                        }
                    }
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feComponentTransfer")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                const Func = struct { kind: u8 = 0, a: f64 = 1, b: f64 = 0, tn: usize = 0, table: svgVec(f64) = .{}, gamma_exp: f64 = 1 };
                var funcs: [4]Func = @splat(.{});
                defer for (0..4) |fci| funcs[fci].table.deinit();
                var fpos = ptag.content_start;
                while (svgNextTag(ctx.data, ctx.len, fpos, pmatch[0])) |ftag| {
                    fpos = ftag.content_start;
                    if (ftag.is_close) continue;
                    const ch_opt: ?usize = if (svgSliceEq(ftag.name, ftag.nlen, "feFuncR")) 0 else if (svgSliceEq(ftag.name, ftag.nlen, "feFuncG")) 1 else if (svgSliceEq(ftag.name, ftag.nlen, "feFuncB")) 2 else if (svgSliceEq(ftag.name, ftag.nlen, "feFuncA")) 3 else null;
                    const ch = ch_opt orelse continue;
                    var fattr_buf = SvgAttrs{};
                    defer fattr_buf.deinit();
                    _ = svgParseAttrs(ctx.data + ftag.tag_start, ftag.content_start - ftag.tag_start, &fattr_buf);
                    const fattrs2 = fattr_buf.slice();
                    const type_attr = svgGetAttr(fattrs2, "type") orelse continue;
                    if (svgSliceEq(type_attr.val, type_attr.vlen, "linear")) {
                        funcs[ch].table.deinit();
                        funcs[ch] = .{ .kind = 1, .a = svgNumAttr(fattrs2, "slope", 1), .b = svgNumAttr(fattrs2, "intercept", 0) };
                    } else if (svgSliceEq(type_attr.val, type_attr.vlen, "gamma")) {
                        funcs[ch].table.deinit();
                        funcs[ch] = .{ .kind = 2, .a = svgNumAttr(fattrs2, "amplitude", 1), .b = svgNumAttr(fattrs2, "offset", 0), .gamma_exp = svgNumAttr(fattrs2, "exponent", 1) };
                    } else if (svgSliceEq(type_attr.val, type_attr.vlen, "table") or svgSliceEq(type_attr.val, type_attr.vlen, "discrete")) {
                        var fnc = Func{ .kind = if (svgSliceEq(type_attr.val, type_attr.vlen, "discrete")) 4 else 3 };
                        if (svgGetAttr(fattrs2, "tableValues")) |tv| {
                            var pp: usize = 0;
                            while (fnc.tn < 1048576) {
                                const tvv = svgParseNum(tv.val, tv.vlen, &pp) orelse break;
                                if (!fnc.table.append(tvv)) {
                                    ctx.oom = true;
                                    break;
                                }
                                fnc.tn += 1;
                            }
                        }
                        funcs[ch].table.deinit();
                        funcs[ch] = fnc;
                    }
                }
                for (0..total) |i| {
                    const idx = i * 4;
                    const a_in = in_buf[idx + 3];
                    var vals: [4]f64 = undefined;
                    for (0..3) |ch| vals[ch] = if (a_in > 0) in_buf[idx + ch] / a_in else 0;
                    vals[3] = a_in;
                    for (0..4) |ch| {
                        const fnc = &funcs[ch];
                        if (fnc.kind != 0) {
                            const x = if (vals[ch] > 0) @min(1, vals[ch]) else 0;
                            switch (fnc.kind) {
                                1 => vals[ch] = fnc.a * x + fnc.b,
                                2 => vals[ch] = fnc.a * powF(x, fnc.gamma_exp) + fnc.b,
                                3 => {
                                    if (fnc.tn >= 2) {
                                        const tpos = x * @as(f64, @floatFromInt(fnc.tn - 1));
                                        const ti: usize = @min(fnc.tn - 1, @as(usize, @intFromFloat(@floor(tpos))));
                                        const tj = minUsize(ti + 1, fnc.tn - 1);
                                        const frac = tpos - @floor(tpos);
                                        vals[ch] = fnc.table.ptr.?[ti] * (1 - frac) + fnc.table.ptr.?[tj] * frac;
                                    }
                                },
                                4 => {
                                    if (fnc.tn >= 2) {
                                        const ti: usize = @min(fnc.tn - 1, @as(usize, @intFromFloat(x * @as(f64, @floatFromInt(fnc.tn)))));
                                        vals[ch] = fnc.table.ptr.?[ti];
                                    }
                                },
                                else => {},
                            }
                        }
                        vals[ch] = if (vals[ch] > 0) @min(1, vals[ch]) else 0;
                    }
                    ob[idx] = @floatCast(vals[0] * vals[3]);
                    ob[idx + 1] = @floatCast(vals[1] * vals[3]);
                    ob[idx + 2] = @floatCast(vals[2] * vals[3]);
                    ob[idx + 3] = @floatCast(vals[3]);
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feConvolveMatrix")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                var order_x: usize = 3;
                var order_y: usize = 3;
                if (svgGetAttr(pattrs, "order")) |oa| {
                    var p: usize = 0;
                    if (svgParseNum(oa.val, oa.vlen, &p)) |v| order_x = @intFromFloat(@max(1, @min(16, v)));
                    order_y = order_x;
                    if (svgParseNum(oa.val, oa.vlen, &p)) |v| order_y = @intFromFloat(@max(1, @min(16, v)));
                }
                var kernel: [256]f64 = @splat(0);
                var ksum: f64 = 0;
                if (svgGetAttr(pattrs, "kernelMatrix")) |km| {
                    var p: usize = 0;
                    for (0..order_x * order_y) |i| {
                        kernel[i] = svgParseNum(km.val, km.vlen, &p) orelse break;
                        ksum += kernel[i];
                    }
                }
                var divisor = svgNumAttr(pattrs, "divisor", 0);
                if (divisor == 0) divisor = if (ksum != 0) ksum else 1;
                const bias = svgNumAttr(pattrs, "bias", 0);
                const target_x: i64 = svgClampI64(svgNumAttr(pattrs, "targetX", @floatFromInt(order_x / 2)), 0, 15);
                const target_y: i64 = svgClampI64(svgNumAttr(pattrs, "targetY", @floatFromInt(order_y / 2)), 0, 15);
                var edge_mode: u8 = 0;
                if (svgGetAttr(pattrs, "edgeMode")) |em| {
                    if (svgSliceEq(em.val, em.vlen, "wrap")) edge_mode = 1 else if (svgSliceEq(em.val, em.vlen, "none")) edge_mode = 2;
                }
                const preserve_alpha = if (svgGetAttr(pattrs, "preserveAlpha")) |pa| svgSliceEq(pa.val, pa.vlen, "true") else false;
                for (0..sh) |y| {
                    for (0..sw) |x| {
                        var acc: [4]f64 = @splat(0);
                        for (0..order_y) |ky| {
                            for (0..order_x) |kx| {
                                var sx2: i64 = @as(i64, @intCast(x)) + @as(i64, @intCast(kx)) - target_x;
                                var sy2: i64 = @as(i64, @intCast(y)) + @as(i64, @intCast(ky)) - target_y;
                                if (edge_mode == 1) {
                                    sx2 = @mod(sx2, @as(i64, @intCast(sw)));
                                    sy2 = @mod(sy2, @as(i64, @intCast(sh)));
                                } else if (edge_mode == 2) {
                                    if (sx2 < 0 or sy2 < 0 or sx2 >= @as(i64, @intCast(sw)) or sy2 >= @as(i64, @intCast(sh))) continue;
                                } else {
                                    sx2 = clampI32(@intCast(sx2), 0, @intCast(sw - 1));
                                    sy2 = clampI32(@intCast(sy2), 0, @intCast(sh - 1));
                                }
                                const kval = kernel[ky * order_x + kx];
                                const sidx = (@as(usize, @intCast(sy2)) * sw + @as(usize, @intCast(sx2))) * 4;
                                for (0..4) |ch| acc[ch] += kval * in_buf[sidx + ch];
                            }
                        }
                        const didx = (y * sw + x) * 4;
                        for (0..4) |ch| {
                            var v = acc[ch] / divisor + bias;
                            if (ch == 3 and preserve_alpha) v = in_buf[didx + 3];
                            ob[didx + ch] = @floatCast(@max(0, @min(1, v)));
                        }
                    }
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feDisplacementMap")) {
            const in2 = bufs.resolve(ctx, layer, svgGetAttr(pattrs, "in2")) orelse return;
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                const disp_scale = svgNumAttr(pattrs, "scale", 0) * scale;
                const chan_of = struct {
                    fn f(attrs: []const SvgAttr, name: []const u8) usize {
                        const v = svgGetAttr(attrs, name) orelse return 3;
                        if (v.vlen > 0) {
                            return switch (v.val[0]) {
                                'R' => 0,
                                'G' => 1,
                                'B' => 2,
                                else => 3,
                            };
                        }
                        return 3;
                    }
                }.f;
                const xchan = chan_of(pattrs, "xChannelSelector");
                const ychan = chan_of(pattrs, "yChannelSelector");
                for (0..sh) |y| {
                    for (0..sw) |x| {
                        const idx = (y * sw + x) * 4;
                        const a_in = in2[idx + 3];
                        var xc: f64 = 0;
                        var yc: f64 = 0;
                        if (xchan == 3) {
                            xc = a_in;
                        } else if (a_in > 0) {
                            xc = in2[idx + xchan] / a_in;
                        }
                        if (ychan == 3) {
                            yc = a_in;
                        } else if (a_in > 0) {
                            yc = in2[idx + ychan] / a_in;
                        }
                        const sx2 = @as(f64, @floatFromInt(x)) + 0.5 + disp_scale * (xc - 0.5);
                        const sy2 = @as(f64, @floatFromInt(y)) + 0.5 + disp_scale * (yc - 0.5);
                        const sampled = svgSampleBilinear(in_buf, sw, sh, sx2, sy2);
                        for (0..4) |ch| ob[idx + ch] = sampled[ch];
                    }
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feTurbulence")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                var bfx: f64 = 0;
                var bfy: f64 = 0;
                if (svgGetAttr(pattrs, "baseFrequency")) |bf| {
                    var p: usize = 0;
                    bfx = svgParseNum(bf.val, bf.vlen, &p) orelse 0;
                    bfy = svgParseNum(bf.val, bf.vlen, &p) orelse bfx;
                }
                const octaves: usize = @intFromFloat(@max(1, @min(10, svgNumAttr(pattrs, "numOctaves", 1))));
                bfx = @max(0, bfx);
                bfy = @max(0, bfy);
                const seed_f = svgNumAttr(pattrs, "seed", 0);
                var seed: i64 = 1;
                if (seed_f > 2147483646) {
                    seed = 2147483646;
                } else if (seed_f <= 0) {
                    const seed_i: i64 = @intFromFloat(@max(-4.0e18, @min(0, @trunc(seed_f))));
                    seed = -@rem(seed_i, 2147483646) + 1;
                } else {
                    seed = @intFromFloat(@trunc(seed_f));
                }
                const fractal = if (svgGetAttr(pattrs, "type")) |ta| blk: {
                    const tr = svgTrim(ta.val, ta.vlen);
                    break :blk svgSliceEq(ta.val + tr[0], tr[1] - tr[0], "fractalNoise");
                } else false;
                const stitch = if (svgGetAttr(pattrs, "stitchTiles")) |sta| blk: {
                    const tr = svgTrim(sta.val, sta.vlen);
                    break :blk svgSliceEq(sta.val + tr[0], tr[1] - tr[0], "stitch");
                } else false;
                var selector: [256]u8 = undefined;
                var grads: [4][256][2]f64 = undefined;
                for (0..4) |ch| {
                    for (0..256) |i| {
                        var a: f64 = 0;
                        var b: f64 = 0;
                        while (a == 0 and b == 0) {
                            a = @as(f64, @floatFromInt(@mod(svgTurbRandom(&seed), 512) - 256)) / 256;
                            b = @as(f64, @floatFromInt(@mod(svgTurbRandom(&seed), 512) - 256)) / 256;
                        }
                        const len = @sqrt(a * a + b * b);
                        grads[ch][i] = .{ a / len, b / len };
                    }
                }
                for (0..256) |i| selector[i] = @intCast(i);
                var ii: usize = 255;
                while (ii > 0) : (ii -= 1) {
                    const j: usize = @intCast(@mod(svgTurbRandom(&seed), 256));
                    const tmp = selector[ii];
                    selector[ii] = selector[j];
                    selector[j] = tmp;
                }
                const inv_mat = state.mat.inverse() orelse SvgMat{};
                const ssf2: f64 = @floatFromInt(ctx.ss);
                var tile_x: f64 = 0;
                var tile_y: f64 = 0;
                var tile_w: f64 = 0;
                var tile_h: f64 = 0;
                if (prim_obox) {
                    tile_x = (filter_region[0] - bbox[0]) / @max(0.0001, bbox[2] - bbox[0]);
                    tile_y = (filter_region[1] - bbox[1]) / @max(0.0001, bbox[3] - bbox[1]);
                    tile_w = (filter_region[2] - filter_region[0]) / @max(0.0001, bbox[2] - bbox[0]);
                    tile_h = (filter_region[3] - filter_region[1]) / @max(0.0001, bbox[3] - bbox[1]);
                } else {
                    const origin = inv_mat.apply(filter_region[0], filter_region[1]);
                    tile_x = origin[0];
                    tile_y = origin[1];
                    tile_w = (filter_region[2] - filter_region[0]) / @max(0.0001, state.mat.scaleFactor());
                    tile_h = (filter_region[3] - filter_region[1]) / @max(0.0001, state.mat.scaleFactor());
                }
                if (stitch) {
                    const adjust = struct {
                        fn f(freq: f64, length: f64) f64 {
                            if (freq <= 0 or length <= 0) return freq;
                            const low = @floor(length * freq) / length;
                            const high = @ceil(length * freq) / length;
                            if (low <= 0) return high;
                            return if (freq / low < high / freq) low else high;
                        }
                    }.f;
                    bfx = adjust(bfx, tile_w);
                    bfy = adjust(bfy, tile_h);
                }
                const stitch0 = [4]i64{
                    svgClampI64(@floor(tile_w * bfx + 0.5), 0, 1000000000),
                    svgClampI64(@floor(tile_h * bfy + 0.5), 0, 1000000000),
                    svgClampI64(@trunc(tile_x * bfx), -1000000000, 1000000000) + svgClampI64(@floor(tile_w * bfx + 0.5), 0, 1000000000),
                    svgClampI64(@trunc(tile_y * bfy), -1000000000, 1000000000) + svgClampI64(@floor(tile_h * bfy + 0.5), 0, 1000000000),
                };
                for (0..sh) |y| {
                    for (0..sw) |x| {
                        const dev_x = (@as(f64, @floatFromInt(x)) + 0.5) / ssf2;
                        const dev_y = (@as(f64, @floatFromInt(y)) + 0.5) / ssf2;
                        var ux: f64 = 0;
                        var uy: f64 = 0;
                        if (prim_obox) {
                            ux = (dev_x - bbox[0]) / @max(0.0001, bbox[2] - bbox[0]);
                            uy = (dev_y - bbox[1]) / @max(0.0001, bbox[3] - bbox[1]);
                        } else {
                            const up = inv_mat.apply(dev_x, dev_y);
                            ux = up[0];
                            uy = up[1];
                        }
                        const idx = (y * sw + x) * 4;
                        var turb_vals: [4]f64 = @splat(0);
                        for (0..4) |ch| {
                            var vec_x = ux * bfx;
                            var vec_y = uy * bfy;
                            var ratio: f64 = 1;
                            var sum: f64 = 0;
                            var stitch_info = stitch0;
                            for (0..octaves) |_| {
                                var noise = svgTurbNoise(&selector, &grads, ch, vec_x, vec_y, stitch_info, stitch);
                                if (!fractal) noise = @abs(noise);
                                sum += noise / ratio;
                                vec_x *= 2;
                                vec_y *= 2;
                                ratio *= 2;
                                stitch_info[0] *= 2;
                                stitch_info[1] *= 2;
                                stitch_info[2] *= 2;
                                stitch_info[3] *= 2;
                            }
                            if (fractal) sum = (sum + 1) / 2;
                            turb_vals[ch] = @max(0, @min(1, sum));
                        }
                        for (0..3) |ch| ob[idx + ch] = @floatCast(turb_vals[ch] * turb_vals[3]);
                        ob[idx + 3] = @floatCast(turb_vals[3]);
                    }
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feTile")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                const in_rect = bufs.rectOf(svgGetAttr(pattrs, "in"), filter_region);
                const ssf2: f64 = @floatFromInt(ctx.ss);
                const rw = in_rect[2] - in_rect[0];
                const rh = in_rect[3] - in_rect[1];
                if (rw > 0 and rh > 0) {
                    for (0..sh) |y| {
                        const py = (@as(f64, @floatFromInt(y)) + 0.5) / ssf2;
                        var ty = py - in_rect[1];
                        ty -= rh * @floor(ty / rh);
                        for (0..sw) |x| {
                            const px = (@as(f64, @floatFromInt(x)) + 0.5) / ssf2;
                            var tx = px - in_rect[0];
                            tx -= rw * @floor(tx / rw);
                            const sx2 = (in_rect[0] + tx) * ssf2;
                            const sy2 = (in_rect[1] + ty) * ssf2;
                            const sampled = svgSampleBilinear(in_buf, sw, sh, sx2, sy2);
                            const idx = (y * sw + x) * 4;
                            for (0..4) |ch| ob[idx + ch] = sampled[ch];
                        }
                    }
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feDiffuseLighting") or svgSliceEq(pname, pnlen, "feSpecularLighting")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                const specular = svgSliceEq(pname, pnlen, "feSpecularLighting");
                const surface_scale = svgNumAttr(pattrs, "surfaceScale", 1);
                const diffuse_k = svgNumAttr(pattrs, "diffuseConstant", 1);
                const specular_k = svgNumAttr(pattrs, "specularConstant", 1);
                const specular_exp = svgNumAttr(pattrs, "specularExponent", 1);
                var light_col: [4]f32 = .{ 1, 1, 1, 1 };
                if (svgGetAttr(pattrs, "lighting-color")) |lc| {
                    if (svgParseColor(lc.val, lc.vlen, light_col)) |parsed| light_col = parsed;
                }
                var light_kind: u8 = 0;
                var azimuth: f64 = 0;
                var elevation: f64 = 0;
                var lx: f64 = 0;
                var ly: f64 = 0;
                var lz: f64 = 0;
                var px_at: f64 = 0;
                var py_at: f64 = 0;
                var pz_at: f64 = 0;
                var cone_deg: f64 = 0;
                var cone_exp: f64 = 1;
                var lpos = ptag.content_start;
                while (svgNextTag(ctx.data, ctx.len, lpos, pmatch[0])) |ltag| {
                    lpos = ltag.content_start;
                    if (ltag.is_close) continue;
                    var lattr_buf = SvgAttrs{};
                    defer lattr_buf.deinit();
                    _ = svgParseAttrs(ctx.data + ltag.tag_start, ltag.content_start - ltag.tag_start, &lattr_buf);
                    const lattrs = lattr_buf.slice();
                    if (svgSliceEq(ltag.name, ltag.nlen, "feDistantLight")) {
                        light_kind = 1;
                        azimuth = svgNumAttr(lattrs, "azimuth", 0);
                        elevation = svgNumAttr(lattrs, "elevation", 0);
                    } else if (svgSliceEq(ltag.name, ltag.nlen, "fePointLight")) {
                        light_kind = 2;
                        lx = svgNumAttr(lattrs, "x", 0);
                        ly = svgNumAttr(lattrs, "y", 0);
                        lz = svgNumAttr(lattrs, "z", 0);
                    } else if (svgSliceEq(ltag.name, ltag.nlen, "feSpotLight")) {
                        light_kind = 3;
                        lx = svgNumAttr(lattrs, "x", 0);
                        ly = svgNumAttr(lattrs, "y", 0);
                        lz = svgNumAttr(lattrs, "z", 0);
                        px_at = svgNumAttr(lattrs, "pointsAtX", 0);
                        py_at = svgNumAttr(lattrs, "pointsAtY", 0);
                        pz_at = svgNumAttr(lattrs, "pointsAtZ", 0);
                        cone_deg = svgNumAttr(lattrs, "limitingConeAngle", 0);
                        cone_exp = svgNumAttr(lattrs, "specularExponent", 1);
                    }
                }
                const inv_mat = state.mat.inverse() orelse SvgMat{};
                const ssf2: f64 = @floatFromInt(ctx.ss);
                const height_at = struct {
                    fn f(buf: [*]const f32, w: usize, h: usize, x: i64, y: i64) f64 {
                        const cx2 = clampI32(@intCast(x), 0, @intCast(w - 1));
                        const cy2 = clampI32(@intCast(y), 0, @intCast(h - 1));
                        return buf[(@as(usize, @intCast(cy2)) * w + @as(usize, @intCast(cx2))) * 4 + 3];
                    }
                }.f;
                for (0..sh) |y| {
                    for (0..sw) |x| {
                        const xi: i64 = @intCast(x);
                        const yi: i64 = @intCast(y);
                        const dzdx = surface_scale * (height_at(in_buf, sw, sh, xi + 1, yi) - height_at(in_buf, sw, sh, xi - 1, yi)) / 2;
                        const dzdy = surface_scale * (height_at(in_buf, sw, sh, xi, yi + 1) - height_at(in_buf, sw, sh, xi, yi - 1)) / 2;
                        var nx = -dzdx;
                        var ny = -dzdy;
                        var nz: f64 = 1;
                        const nlen = @sqrt(nx * nx + ny * ny + nz * nz);
                        nx /= nlen;
                        ny /= nlen;
                        nz /= nlen;
                        const dev_x = (@as(f64, @floatFromInt(x)) + 0.5) / ssf2;
                        const dev_y = (@as(f64, @floatFromInt(y)) + 0.5) / ssf2;
                        const up = inv_mat.apply(dev_x, dev_y);
                        var lvx: f64 = 0;
                        var lvy: f64 = 0;
                        var lvz: f64 = 1;
                        var atten: f64 = 1;
                        if (light_kind == 1) {
                            const az = azimuth * 3.141592653589793 / 180.0;
                            const el = elevation * 3.141592653589793 / 180.0;
                            lvx = @cos(az) * @cos(el);
                            lvy = @sin(az) * @cos(el);
                            lvz = @sin(el);
                        } else if (light_kind == 2 or light_kind == 3) {
                            lvx = lx - up[0];
                            lvy = ly - up[1];
                            lvz = lz;
                            const llen = @sqrt(lvx * lvx + lvy * lvy + lvz * lvz);
                            if (llen > 0) {
                                lvx /= llen;
                                lvy /= llen;
                                lvz /= llen;
                            }
                            if (light_kind == 3) {
                                var sxv = px_at - lx;
                                var syv = py_at - ly;
                                var szv = pz_at - lz;
                                const slen = @sqrt(sxv * sxv + syv * syv + szv * szv);
                                if (slen > 0) {
                                    sxv /= slen;
                                    syv /= slen;
                                    szv /= slen;
                                }
                                const cosang = -(lvx * sxv + lvy * syv + lvz * szv);
                                if (cone_deg > 0 and cosang < @cos(cone_deg * 3.141592653589793 / 180.0)) {
                                    atten = 0;
                                } else {
                                    atten = powF(@max(cosang, 0), cone_exp);
                                }
                            }
                        }
                        var intensity: f64 = 0;
                        if (specular) {
                            var hx = lvx;
                            var hy = lvy;
                            var hz = lvz + 1;
                            const hlen = @sqrt(hx * hx + hy * hy + hz * hz);
                            if (hlen > 0) {
                                hx /= hlen;
                                hy /= hlen;
                                hz /= hlen;
                            }
                            const ndh = @max(nx * hx + ny * hy + nz * hz, 0);
                            intensity = specular_k * powF(ndh, specular_exp) * atten;
                        } else {
                            intensity = diffuse_k * @max(nx * lvx + ny * lvy + nz * lvz, 0) * atten;
                        }
                        const idx = (y * sw + x) * 4;
                        var max_ch: f64 = 0;
                        for (0..3) |ch| {
                            const v = @max(0, @min(1, @as(f64, light_col[ch]) * intensity));
                            ob[idx + ch] = @floatCast(v);
                            max_ch = @max(max_ch, v);
                        }
                        ob[idx + 3] = @floatCast(if (specular) max_ch else 1);
                    }
                }
            }
        } else if (svgSliceEq(pname, pnlen, "feImage")) {
            out_buf = svgAllocLayer(ctx);
            if (out_buf) |ob| {
                const href = svgGetAttr(pattrs, "href") orelse svgGetAttr(pattrs, "xlink:href");
                if (href) |hr| {
                    const tr = svgTrim(hr.val, hr.vlen);
                    const hv = hr.val + tr[0];
                    const hn = tr[1] - tr[0];
                    if (hn > 1 and hv[0] == '#') {
                        const img_ref = SvgRef{ .ptr = hv + 1, .len = hn - 1, .has = true };
                        if (svgFindId(ctx, img_ref)) |img_span| {
                            if (ctx.layer_depth < 16) {
                                const saved_buf = ctx.buf;
                                ctx.buf = ob;
                                ctx.layer_depth += 1;
                                var img_state = SvgState{};
                                img_state.mat = state.mat;
                                img_state.color = state.color;
                                img_state.font_size = state.font_size;
                                svgWalk(ctx, img_span.start, img_span.end, img_state, 0);
                                ctx.layer_depth -= 1;
                                ctx.buf = saved_buf;
                            }
                        }
                    } else {
                        svgFeImageData(ctx, ob, hv, hn, pattrs, state, filter_region, prim_obox, bbox);
                    }
                }
            }
        } else {
            out_buf = null;
        }
        if (out_buf) |ob| {
            any = true;
            var sub_rect = filter_region;
            if (svgGetAttr(pattrs, "x") != null or svgGetAttr(pattrs, "y") != null or svgGetAttr(pattrs, "width") != null or svgGetAttr(pattrs, "height") != null) {
                sub_rect = if (prim_obox) svgOboxRect(bbox, pattrs, 0, 0, 1, 1) else svgUserRect(state, bbox, pattrs, 0, 0, 1, 1);
            }
            svgClipBufToRect(ctx, ob, sub_rect);
            bufs.storeRect(svgGetAttr(pattrs, "result"), ob, sub_rect);
        }
    }
    if (!any) return;
    if (bufs.prev) |result| {
        _ = c.memcpy(layer, result, total * 4 * 4);
    }
    {
        {
            const fw = filter_region[2] - filter_region[0];
            const fh = filter_region[3] - filter_region[1];
            if (fw > 0 and fh > 0) {
                const min_x = filter_region[0];
                const min_y = filter_region[1];
                const max_x = filter_region[2];
                const max_y = filter_region[3];
                const ssf: f64 = @floatFromInt(ctx.ss);
                for (0..sh) |y| {
                    const py = (@as(f64, @floatFromInt(y)) + 0.5) / ssf;
                    for (0..sw) |x| {
                        const px = (@as(f64, @floatFromInt(x)) + 0.5) / ssf;
                        if (px < min_x or px >= max_x or py < min_y or py >= max_y) {
                            const idx = (y * sw + x) * 4;
                            layer[idx] = 0;
                            layer[idx + 1] = 0;
                            layer[idx + 2] = 0;
                            layer[idx + 3] = 0;
                        }
                    }
                }
            }
        }
    }
}
fn svgRenderLayer(ctx: *SvgCtx, tag: SvgTag, content_end: usize, attrs: []const SvgAttr, state: SvgState, depth: usize) void {
    const layer = svgAllocLayer(ctx) orelse return;
    defer freePtr(layer);
    const saved_buf = ctx.buf;
    ctx.buf = layer;
    ctx.layer_depth += 1;
    var inner = state;
    inner.opacity = 1;
    inner.clip_ref = .{};
    inner.mask_ref = .{};
    inner.filter_ref = .{};
    svgWalkElement(ctx, tag, content_end, attrs, inner, depth);
    ctx.layer_depth -= 1;
    ctx.buf = saved_buf;
    const elem_bbox = svgLayerBbox(ctx, layer);
    if (state.filter_ref.has) svgApplyFilter(ctx, layer, state.filter_ref, state, elem_bbox);
    var clip_buf: ?[*]f32 = null;
    defer if (clip_buf) |b| freePtr(b);
    if (state.clip_ref.has) {
        if (svgFindId(ctx, state.clip_ref)) |span| {
            if (svgNextTag(ctx.data, ctx.len, span.start, span.end)) |ctag| {
                if (svgSliceEq(ctag.name, ctag.nlen, "clipPath")) {
                    var cattr_buf = SvgAttrs{};
                    defer cattr_buf.deinit();
                    _ = svgParseAttrs(ctx.data + ctag.tag_start, ctag.content_start - ctag.tag_start, &cattr_buf);
                    const cattrs = cattr_buf.slice();
                    const cmatch = svgFindMatchingCtx(ctx, ctag, span.end);
                    clip_buf = svgAllocLayer(ctx);
                    if (clip_buf) |cb| {
                        var clip_state = SvgState{};
                        clip_state.mat = state.mat;
                        if (svgGetAttr(cattrs, "clipPathUnits")) |cu| {
                            if (svgSliceEq(cu.val, cu.vlen, "objectBoundingBox")) {
                                clip_state.mat = .{ .a = elem_bbox[2] - elem_bbox[0], .d = elem_bbox[3] - elem_bbox[1], .e = elem_bbox[0], .f = elem_bbox[1] };
                            }
                        }
                        if (svgGetAttr(cattrs, "transform")) |ct| {
                            clip_state.mat = clip_state.mat.mul(svgParseTransform(ct.val, ct.vlen));
                        }
                        ctx.buf = cb;
                        ctx.clip_mode = true;
                        ctx.layer_depth += 1;
                        svgWalk(ctx, ctag.content_start, cmatch[0], clip_state, depth + 1);
                        ctx.layer_depth -= 1;
                        ctx.clip_mode = false;
                        ctx.buf = saved_buf;
                    }
                }
            }
        }
    }
    var mask_buf: ?[*]f32 = null;
    defer if (mask_buf) |b| freePtr(b);
    var mask_alpha_only = false;
    var mask_region: ?[4]f64 = null;
    if (state.mask_ref.has) {
        if (svgFindId(ctx, state.mask_ref)) |span| {
            if (svgNextTag(ctx.data, ctx.len, span.start, span.end)) |mtag| {
                if (svgSliceEq(mtag.name, mtag.nlen, "mask")) {
                    var mattr_buf = SvgAttrs{};
                    defer mattr_buf.deinit();
                    _ = svgParseAttrs(ctx.data + mtag.tag_start, mtag.content_start - mtag.tag_start, &mattr_buf);
                    const mattrs = mattr_buf.slice();
                    const mmatch = svgFindMatchingCtx(ctx, mtag, span.end);
                    if (svgGetAttr(mattrs, "mask-type")) |mt| {
                        mask_alpha_only = svgSliceEq(mt.val, mt.vlen, "alpha");
                    }
                    if (svgGetAttr(mattrs, "style")) |ms| {
                        var search: usize = 0;
                        while (search + 5 <= ms.vlen) : (search += 1) {
                            if (svgSliceEqCi(ms.val + search, 5, "alpha")) mask_alpha_only = true;
                        }
                    }
                    const mask_user_units = if (svgGetAttr(mattrs, "maskUnits")) |mu| svgSliceEq(mu.val, mu.vlen, "userSpaceOnUse") else false;
                    if (!mask_user_units) {
                        mask_region = svgOboxRect(elem_bbox, mattrs, -0.1, -0.1, 1.2, 1.2);
                    }
                    if (svgGetAttr(mattrs, "maskUnits")) |mu| {
                        if (svgSliceEq(mu.val, mu.vlen, "userSpaceOnUse")) {
                            const mx = svgNumAttr(mattrs, "x", 0);
                            const my = svgNumAttr(mattrs, "y", 0);
                            const mw = svgNumAttr(mattrs, "width", 0);
                            const mh = svgNumAttr(mattrs, "height", 0);
                            if (mw > 0 and mh > 0) {
                                const corners = [4][2]f64{ state.mat.apply(mx, my), state.mat.apply(mx + mw, my), state.mat.apply(mx, my + mh), state.mat.apply(mx + mw, my + mh) };
                                var region = [4]f64{ 1e30, 1e30, -1e30, -1e30 };
                                for (corners) |corner| {
                                    region[0] = @min(region[0], corner[0]);
                                    region[1] = @min(region[1], corner[1]);
                                    region[2] = @max(region[2], corner[0]);
                                    region[3] = @max(region[3], corner[1]);
                                }
                                mask_region = region;
                            }
                        }
                    }
                    mask_buf = svgAllocLayer(ctx);
                    if (mask_buf) |mb| {
                        var mask_state = SvgState{};
                        mask_state.mat = state.mat;
                        mask_state.color = state.color;
                        mask_state.font_size = state.font_size;
                        if (svgGetAttr(mattrs, "maskContentUnits")) |mcu| {
                            if (svgSliceEq(mcu.val, mcu.vlen, "objectBoundingBox")) {
                                mask_state.mat = .{ .a = elem_bbox[2] - elem_bbox[0], .d = elem_bbox[3] - elem_bbox[1], .e = elem_bbox[0], .f = elem_bbox[1] };
                            }
                        }
                        ctx.buf = mb;
                        ctx.layer_depth += 1;
                        svgWalk(ctx, mtag.content_start, mmatch[0], mask_state, depth + 1);
                        ctx.layer_depth -= 1;
                        ctx.buf = saved_buf;
                    }
                }
            }
        }
    }
    const sw = ctx.w * ctx.ss;
    const sh = ctx.h * ctx.ss;
    const ssf: f64 = @floatFromInt(ctx.ss);
    const opacity: f32 = @floatCast(state.opacity);
    for (0..sh) |y| {
        for (0..sw) |x| {
            const idx = (y * sw + x) * 4;
            var factor: f32 = opacity;
            if (clip_buf) |cb| factor *= @max(0, @min(1, cb[idx + 3]));
            if (mask_buf) |mb| {
                var mf: f32 = 0;
                if (mask_alpha_only) {
                    mf = mb[idx + 3];
                } else {
                    mf = 0.2126 * mb[idx] + 0.7152 * mb[idx + 1] + 0.0722 * mb[idx + 2];
                }
                if (mask_region) |region| {
                    const px = (@as(f64, @floatFromInt(x)) + 0.5) / ssf;
                    const py = (@as(f64, @floatFromInt(y)) + 0.5) / ssf;
                    if (px < region[0] or px >= region[2] or py < region[1] or py >= region[3]) mf = 0;
                }
                factor *= @max(0, @min(1, mf));
            }
            if (factor <= 0) continue;
            const sa = @max(0, @min(1, layer[idx + 3] * factor));
            const inv = 1 - sa;
            ctx.buf[idx] = layer[idx] * factor + ctx.buf[idx] * inv;
            ctx.buf[idx + 1] = layer[idx + 1] * factor + ctx.buf[idx + 1] * inv;
            ctx.buf[idx + 2] = layer[idx + 2] * factor + ctx.buf[idx + 2] * inv;
            ctx.buf[idx + 3] = sa + ctx.buf[idx + 3] * inv;
        }
    }
}
fn svgRenderMarkerAt(ctx: *SvgCtx, ref: SvgRef, state: *const SvgState, vx: f64, vy: f64, angle_in: f64, is_start: bool, depth: usize) void {
    const span = svgFindId(ctx, ref) orelse return;
    const tag = svgNextTag(ctx.data, ctx.len, span.start, span.end) orelse return;
    if (!svgSliceEq(tag.name, tag.nlen, "marker")) return;
    var attr_buf = SvgAttrs{};
    defer attr_buf.deinit();
    _ = svgParseAttrs(ctx.data + tag.tag_start, tag.content_start - tag.tag_start, &attr_buf);
    const attrs = attr_buf.slice();
    const matching = svgFindMatchingCtx(ctx, tag, span.end);
    const ref_x = svgNumAttr(attrs, "refX", 0);
    const ref_y = svgNumAttr(attrs, "refY", 0);
    const marker_w = svgNumAttr(attrs, "markerWidth", 3);
    const marker_h = svgNumAttr(attrs, "markerHeight", 3);
    var unit: f64 = state.stroke_width;
    if (svgGetAttr(attrs, "markerUnits")) |mu| {
        if (svgSliceEq(mu.val, mu.vlen, "userSpaceOnUse")) unit = 1;
    }
    var angle = angle_in;
    if (svgGetAttr(attrs, "orient")) |oa| {
        const tr = svgTrim(oa.val, oa.vlen);
        const ov = oa.val + tr[0];
        const on = tr[1] - tr[0];
        if (svgSliceEq(ov, on, "auto-start-reverse")) {
            if (is_start) angle += 3.141592653589793;
        } else if (!svgSliceEq(ov, on, "auto")) {
            var p: usize = 0;
            if (svgParseNum(ov, on, &p)) |deg| angle = deg * 3.141592653589793 / 180.0;
        }
    }
    var sx = unit;
    var sy = unit;
    if (svgGetAttr(attrs, "viewBox")) |vb| {
        var nums: [4]f64 = @splat(0);
        var p: usize = 0;
        var got: usize = 0;
        while (got < 4) {
            nums[got] = svgParseNum(vb.val, vb.vlen, &p) orelse break;
            got += 1;
        }
        if (got == 4 and nums[2] > 0 and nums[3] > 0) {
            sx = marker_w * unit / nums[2];
            sy = marker_h * unit / nums[3];
        }
    }
    const cs = @cos(angle);
    const sn = @sin(angle);
    const rot = SvgMat{ .a = cs, .b = sn, .cc = -sn, .d = cs };
    var marker_state = state.*;
    marker_state.opacity = 1;
    marker_state.clip_ref = .{};
    marker_state.mask_ref = .{};
    marker_state.filter_ref = .{};
    marker_state.marker_refs = @splat(.{});
    marker_state.mat = state.mat.mul(.{ .e = vx, .f = vy }).mul(rot).mul(.{ .a = sx, .d = sy }).mul(.{ .e = -ref_x, .f = -ref_y });
    const marker_state_applied = svgApplyState(ctx, marker_state, tag.name, tag.nlen, attrs);
    var final_state = marker_state_applied;
    final_state.mat = marker_state.mat;
    final_state.opacity = 1;
    svgWalk(ctx, tag.content_start, matching[0], final_state, depth + 1);
}
fn svgRenderMarkers(ctx: *SvgCtx, user: *const SvgPath, state: *const SvgState, depth: usize) void {
    if (depth > 32) return;
    for (0..user.starts.len) |si| {
        const start = user.starts.ptr.?[si];
        const end = if (si + 1 < user.starts.len) user.starts.ptr.?[si + 1] else user.pts.len;
        const count = end - start;
        if (count < 2) continue;
        const closed = user.closed.ptr.?[si];
        for (0..count) |i| {
            if (i > 0 and i + 1 < count and !user.isVertex(start + i)) continue;
            const p = user.pts.ptr.?[start + i];
            var ref: SvgRef = .{};
            var is_start = false;
            if (i == 0 and !closed) {
                ref = state.marker_refs[0];
                is_start = true;
            } else if (i == count - 1 and !closed) {
                ref = state.marker_refs[2];
            } else {
                ref = state.marker_refs[1];
                if (!ref.has and closed and i == 0) {
                    ref = state.marker_refs[0];
                    is_start = true;
                }
            }
            if (!ref.has) continue;
            var angle: f64 = 0;
            if (i == 0 and !closed) {
                const q = user.pts.ptr.?[start + 1];
                angle = svgAtan2(q.y - p.y, q.x - p.x);
            } else if (i == count - 1 and !closed) {
                const q = user.pts.ptr.?[start + i - 1];
                angle = svgAtan2(p.y - q.y, p.x - q.x);
            } else {
                const prev = user.pts.ptr.?[start + (i + count - 1) % count];
                const next = user.pts.ptr.?[start + (i + 1) % count];
                const a1 = svgAtan2(p.y - prev.y, p.x - prev.x);
                const a2 = svgAtan2(next.y - p.y, next.x - p.x);
                var diff = a2 - a1;
                while (diff > 3.141592653589793) diff -= 6.283185307179586;
                while (diff < -3.141592653589793) diff += 6.283185307179586;
                angle = a1 + diff / 2;
            }
            svgRenderMarkerAt(ctx, ref, state, p.x, p.y, angle, is_start, depth);
        }
    }
}
const svg_glyphs = [95][7]u5{ .{ 0, 0, 0, 0, 0, 0, 0 }, .{ 4, 4, 4, 4, 4, 0, 4 }, .{ 10, 10, 10, 0, 0, 0, 0 }, .{ 10, 10, 31, 10, 31, 10, 10 }, .{ 4, 15, 20, 14, 5, 30, 4 }, .{ 25, 26, 1, 2, 4, 8, 19 }, .{ 12, 18, 20, 8, 21, 18, 13 }, .{ 4, 4, 8, 0, 0, 0, 0 }, .{ 2, 4, 8, 8, 8, 4, 2 }, .{ 8, 4, 2, 2, 2, 4, 8 }, .{ 0, 10, 4, 31, 4, 10, 0 }, .{ 0, 4, 4, 31, 4, 4, 0 }, .{ 0, 0, 0, 0, 12, 12, 8 }, .{ 0, 0, 0, 31, 0, 0, 0 }, .{ 0, 0, 0, 0, 0, 12, 12 }, .{ 1, 1, 2, 4, 8, 16, 16 }, .{ 14, 19, 21, 25, 17, 17, 14 }, .{ 4, 12, 20, 4, 4, 4, 31 }, .{ 14, 17, 1, 2, 4, 8, 31 }, .{ 14, 17, 1, 6, 1, 17, 14 }, .{ 2, 6, 10, 18, 31, 2, 2 }, .{ 31, 16, 30, 1, 1, 17, 14 }, .{ 6, 8, 16, 30, 17, 17, 14 }, .{ 31, 1, 2, 4, 4, 4, 4 }, .{ 14, 17, 17, 14, 17, 17, 14 }, .{ 14, 17, 17, 15, 1, 2, 12 }, .{ 0, 12, 12, 0, 12, 12, 0 }, .{ 0, 12, 12, 0, 12, 12, 8 }, .{ 2, 4, 8, 16, 8, 4, 2 }, .{ 0, 0, 31, 0, 31, 0, 0 }, .{ 8, 4, 2, 1, 2, 4, 8 }, .{ 14, 17, 1, 2, 4, 0, 4 }, .{ 14, 17, 23, 21, 20, 16, 14 }, .{ 14, 17, 17, 31, 17, 17, 17 }, .{ 30, 17, 17, 30, 17, 17, 30 }, .{ 14, 17, 16, 16, 16, 17, 14 }, .{ 28, 18, 17, 17, 17, 18, 28 }, .{ 31, 16, 16, 30, 16, 16, 31 }, .{ 31, 16, 16, 16, 16, 16, 16 }, .{ 14, 17, 16, 23, 17, 17, 14 }, .{ 17, 17, 17, 31, 17, 17, 17 }, .{ 14, 4, 4, 4, 4, 4, 14 }, .{ 7, 1, 1, 1, 1, 17, 14 }, .{ 17, 18, 20, 24, 20, 18, 17 }, .{ 16, 16, 16, 16, 16, 16, 31 }, .{ 17, 27, 21, 21, 17, 17, 17 }, .{ 17, 25, 25, 21, 19, 19, 17 }, .{ 14, 17, 17, 17, 17, 17, 14 }, .{ 30, 17, 17, 30, 16, 16, 16 }, .{ 14, 17, 17, 17, 21, 18, 13 }, .{ 30, 17, 17, 30, 20, 18, 17 }, .{ 15, 16, 16, 14, 1, 1, 30 }, .{ 31, 4, 4, 4, 4, 4, 4 }, .{ 17, 17, 17, 17, 17, 17, 14 }, .{ 17, 17, 17, 17, 17, 10, 4 }, .{ 17, 17, 17, 21, 21, 27, 17 }, .{ 17, 10, 4, 4, 4, 10, 17 }, .{ 17, 17, 10, 4, 4, 4, 4 }, .{ 31, 1, 2, 4, 8, 16, 31 }, .{ 6, 4, 4, 4, 4, 4, 6 }, .{ 16, 16, 8, 4, 2, 1, 1 }, .{ 12, 4, 4, 4, 4, 4, 12 }, .{ 4, 10, 17, 0, 0, 0, 0 }, .{ 0, 0, 0, 0, 0, 0, 31 }, .{ 4, 4, 2, 0, 0, 0, 0 }, .{ 0, 0, 14, 1, 15, 17, 15 }, .{ 16, 16, 30, 17, 17, 17, 30 }, .{ 0, 0, 14, 16, 16, 17, 14 }, .{ 1, 1, 15, 17, 17, 17, 15 }, .{ 0, 0, 14, 17, 31, 16, 14 }, .{ 6, 8, 8, 30, 8, 8, 8 }, .{ 0, 15, 17, 17, 15, 1, 1 }, .{ 16, 16, 30, 17, 17, 17, 17 }, .{ 4, 0, 12, 4, 4, 4, 14 }, .{ 2, 0, 6, 2, 2, 18, 12 }, .{ 16, 16, 18, 20, 24, 20, 18 }, .{ 12, 4, 4, 4, 4, 4, 14 }, .{ 0, 0, 26, 21, 21, 21, 21 }, .{ 0, 0, 30, 17, 17, 17, 17 }, .{ 0, 0, 14, 17, 17, 17, 14 }, .{ 0, 30, 17, 17, 30, 16, 16 }, .{ 0, 15, 17, 17, 15, 1, 1 }, .{ 0, 0, 22, 25, 16, 16, 16 }, .{ 0, 0, 15, 16, 14, 1, 30 }, .{ 8, 8, 30, 8, 8, 9, 6 }, .{ 0, 0, 17, 17, 17, 19, 13 }, .{ 0, 0, 17, 17, 17, 10, 4 }, .{ 0, 0, 17, 21, 21, 21, 10 }, .{ 0, 0, 17, 10, 4, 10, 17 }, .{ 0, 0, 17, 17, 17, 15, 1 }, .{ 0, 0, 31, 2, 4, 8, 31 }, .{ 3, 4, 4, 12, 4, 4, 3 }, .{ 4, 4, 4, 4, 4, 4, 4 }, .{ 24, 4, 4, 6, 4, 4, 24 }, .{ 0, 0, 13, 19, 0, 0, 0 } };
fn svgIsBidiControl(cp: u32) bool {
    return cp == 0x00AD or cp == 0x061C or cp == 0x180E or cp == 0x200B or cp == 0x200C or cp == 0x200D or cp == 0x200E or cp == 0x200F or (cp >= 0x202A and cp <= 0x202E) or cp == 0x2060 or (cp >= 0x2061 and cp <= 0x2069) or cp == 0xFEFF;
}
fn svgTextAdvanceEm(cp: u32) f64 {
    if (svgIsBidiControl(cp)) return 0;
    if (cp == ' ') return 0.3;
    if (cp == 'i' or cp == 'l' or cp == 'j' or cp == 'I' or cp == '.' or cp == ',' or cp == ':' or cp == ';' or cp == '!' or cp == '|' or cp == '\'') return 0.32;
    if (cp == 'm' or cp == 'w' or cp == 'M' or cp == 'W') return 0.92;
    if (cp >= 0x1100 and (cp <= 0x115f or cp == 0x2329 or cp == 0x232a or (cp >= 0x2e80 and cp <= 0xa4cf) or (cp >= 0xac00 and cp <= 0xd7a3) or (cp >= 0xf900 and cp <= 0xfaff) or (cp >= 0xfe30 and cp <= 0xfe6f) or (cp >= 0xff00 and cp <= 0xff60) or (cp >= 0x20000 and cp <= 0x2fffd))) return 1.0;
    return 0.6;
}
fn svgDecodeTextChar(s: [*]const u8, n: usize, pos: *usize) ?u32 {
    if (pos.* >= n) return null;
    const b0 = s[pos.*];
    if (b0 == '&') {
        var i = pos.* + 1;
        while (i < n and i < pos.* + 12 and s[i] != ';') i += 1;
        if (i < n and s[i] == ';') {
            const ent = s + pos.* + 1;
            const elen = i - pos.* - 1;
            pos.* = i + 1;
            if (svgSliceEq(ent, elen, "amp")) return '&';
            if (svgSliceEq(ent, elen, "lt")) return '<';
            if (svgSliceEq(ent, elen, "gt")) return '>';
            if (svgSliceEq(ent, elen, "quot")) return '"';
            if (svgSliceEq(ent, elen, "apos")) return '\'';
            if (svgSliceEq(ent, elen, "nbsp")) return 0xa0;
            if (elen >= 2 and ent[0] == '#') {
                var val: u32 = 0;
                if (ent[1] == 'x' or ent[1] == 'X') {
                    for (2..elen) |k| {
                        const hv = svgHexVal(ent[k]) orelse return '?';
                        val = val * 16 + hv;
                    }
                } else {
                    for (1..elen) |k| {
                        if (ent[k] < '0' or ent[k] > '9') return '?';
                        val = val * 10 + (ent[k] - '0');
                    }
                }
                if (val > 0x10FFFF or (val >= 0xD800 and val <= 0xDFFF)) return 0xFFFD;
                return val;
            }
            return '?';
        }
    }
    if (b0 < 0x80) {
        pos.* += 1;
        return b0;
    }
    var cp: u32 = 0;
    var extra: usize = 0;
    if (b0 >= 0xf0) {
        cp = b0 & 0x07;
        extra = 3;
    } else if (b0 >= 0xe0) {
        cp = b0 & 0x0f;
        extra = 2;
    } else if (b0 >= 0xc0) {
        cp = b0 & 0x1f;
        extra = 1;
    } else {
        pos.* += 1;
        return 0xfffd;
    }
    if (pos.* + extra >= n) {
        pos.* = n;
        return 0xfffd;
    }
    for (1..extra + 1) |k| {
        const cb = s[pos.* + k];
        if (cb & 0xc0 != 0x80) {
            pos.* += 1;
            return 0xfffd;
        }
        cp = (cp << 6) | (cb & 0x3f);
    }
    pos.* += extra + 1;
    return cp;
}
const SvgGlyphBitmap = extern struct { width: c_int, height: c_int, left: c_int, top: c_int, stride: c_int, advance_x: f32, advance_y: f32, pixels: ?[*]u8 };
const SvgFontRasterizeFn = *const fn (?*const anyopaque, u32, f32, c_int, *SvgGlyphBitmap) callconv(.c) c_int;
const SvgFontMeasureFn = *const fn (?*const anyopaque, ?[*]const u8, usize, f32, *f32) callconv(.c) c_int;
const SvgFontFreeFn = *const fn (*SvgGlyphBitmap) callconv(.c) void;
var svg_font_chain_rasterize: ?SvgFontRasterizeFn = null;
var svg_font_chain_measure: ?SvgFontMeasureFn = null;
var svg_font_bitmap_free: ?SvgFontFreeFn = null;
export fn if_image_set_font_fns(rasterize: ?SvgFontRasterizeFn, measure: ?SvgFontMeasureFn, free_fn: ?SvgFontFreeFn) callconv(.c) void {
    svg_font_chain_rasterize = rasterize;
    svg_font_chain_measure = measure;
    svg_font_bitmap_free = free_fn;
}
var svg_font_chain: ?*const anyopaque = null;
const SvgFontChainEntry = struct {
    family: [64]u8 = @splat(0),
    family_len: usize = 0,
    weight: u16 = 400,
    style: u8 = 0,
    chain: ?*const anyopaque = null,
    ranges: [8][2]u32 = @splat(.{ 0, 0x10FFFF }),
    range_count: u8 = 0,
};
var svg_font_chains: [16]SvgFontChainEntry = @splat(.{});
var svg_font_chain_count: usize = 0;
export fn if_image_set_font_chain(chain: ?*const anyopaque) callconv(.c) void {
    svg_font_chain = chain;
}
export fn if_image_set_font_chain_for(family: ?[*]const u8, family_len: usize, weight: c_int, style: c_int, chain: ?*const anyopaque) callconv(.c) c_int {
    return if_image_set_font_chain_for_ranges(family, family_len, weight, style, chain, null, 0);
}
export fn if_image_set_font_chain_for_ranges(family: ?[*]const u8, family_len: usize, weight: c_int, style: c_int, chain: ?*const anyopaque, ranges: ?[*]const [2]u32, range_count: usize) callconv(.c) c_int {
    const fam = family orelse return ERR_INVALID;
    if (family_len == 0 or family_len > 64 or svg_font_chain_count >= 16) return ERR_INVALID;
    if (range_count > 8) return ERR_INVALID;
    if (range_count > 0 and ranges == null) return ERR_INVALID;
    var entry = SvgFontChainEntry{ .family_len = family_len, .weight = @intCast(@max(100, @min(900, weight))), .style = @intCast(@max(0, @min(2, style))), .chain = chain, .range_count = @intCast(range_count) };
    for (0..family_len) |i| entry.family[i] = fam[i];
    if (ranges) |r| {
        for (0..range_count) |i| {
            if (r[i][0] > r[i][1] or r[i][1] > 0x10FFFF) return ERR_INVALID;
            entry.ranges[i] = r[i];
        }
    }
    svg_font_chains[svg_font_chain_count] = entry;
    svg_font_chain_count += 1;
    return OK;
}
export fn if_image_clear_font_chains() callconv(.c) void {
    for (0..svg_font_chain_count) |i| svg_font_chains[i] = .{};
    svg_font_chain_count = 0;
}
fn svgFontChainCovers(entry: *const SvgFontChainEntry, cp: u32) bool {
    if (entry.range_count == 0) return true;
    for (0..entry.range_count) |i| {
        if (cp >= entry.ranges[i][0] and cp <= entry.ranges[i][1]) return true;
    }
    return false;
}
export fn if_image_font_chain_count() callconv(.c) c_int {
    return @intCast(svg_font_chain_count);
}
fn svgSelectFontChain(state: SvgState) ?*const anyopaque {
    return svgSelectFontChainFor(state, null);
}
fn svgSelectFontChainFor(state: SvgState, cp: ?u32) ?*const anyopaque {
    if (!state.font_family.has or svg_font_chain_count == 0) return svg_font_chain;
    var best: ?*const anyopaque = null;
    var best_score: i64 = -1;
    for (0..svg_font_chain_count) |i| {
        const entry = &svg_font_chains[i];
        if (!svgSliceEqCi(&entry.family, entry.family_len, state.font_family.ptr[0..state.font_family.len])) continue;
        if (cp) |code| {
            if (!svgFontChainCovers(entry, code)) continue;
        }
        const wdiff: i64 = @intCast(if (entry.weight > state.font_weight) entry.weight - state.font_weight else state.font_weight - entry.weight);
        var score: i64 = 10000 - wdiff;
        if (entry.style == state.font_style) score += 500;
        if (score > best_score) {
            best_score = score;
            best = entry.chain;
        }
    }
    return best orelse svg_font_chain;
}
fn svgFontAdvance(cp: u32, state: SvgState) ?f64 {
    if (svgIsBidiControl(cp)) return 0;
    const chain = svgSelectFontChainFor(state, cp) orelse return null;
    const rasterize = svg_font_chain_rasterize orelse return null;
    var bm = SvgGlyphBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
    if (rasterize(chain, cp, @floatCast(state.font_size), 0, &bm) != 0) return null;
    const adv = bm.advance_x;
    if (svg_font_bitmap_free) |free_fn| free_fn(&bm);
    if (!(adv > 0)) return null;
    return adv;
}
fn svgMeasureText(s: [*]const u8, n: usize, state: SvgState) f64 {
    var pos: usize = 0;
    var width: f64 = 0;
    var count: usize = 0;
    var pending_space: f64 = 0;
    while (svgDecodeTextChar(s, n, &pos)) |cp| {
        if (cp == '\n' or cp == '\r' or cp == '\t') continue;
        if (svgIsBidiControl(cp)) continue;
        if (cp == ' ') {
            if (count > 0) pending_space += svgTextAdvanceEm(cp) * state.font_size;
            continue;
        }
        width += pending_space;
        pending_space = 0;
        width += (svgFontAdvance(cp, state) orelse svgTextAdvanceEm(cp) * state.font_size) + state.letter_spacing;
        count += 1;
    }
    if (count > 0) width -= state.letter_spacing;
    return width;
}
fn svgDrawTextRunFont(ctx: *SvgCtx, s: [*]const u8, n: usize, state: SvgState, start_x: f64, baseline_y: f64) ?f64 {
    if (svg_font_chain == null and svg_font_chain_count == 0) return null;
    const rasterize = svg_font_chain_rasterize orelse return null;
    if (state.fill.kind == 0 or state.stroke.kind != 0 or ctx.clip_mode) return null;
    const inv = state.mat.inverse() orelse return null;
    var pos: usize = 0;
    var cursor = start_x;
    var started = false;
    var pending_space: f64 = 0;
    while (svgDecodeTextChar(s, n, &pos)) |cp| {
        if (cp == '\n' or cp == '\r' or cp == '\t') continue;
        if (svgIsBidiControl(cp)) continue;
        if (cp == ' ') {
            if (started) pending_space += svgFontAdvance(cp, state) orelse svgTextAdvanceEm(cp) * state.font_size;
            continue;
        }
        cursor += pending_space;
        pending_space = 0;
        started = true;
        const chain = svgSelectFontChainFor(state, cp) orelse {
            cursor += svgTextAdvanceEm(cp) * state.font_size + state.letter_spacing;
            continue;
        };
        var bm = SvgGlyphBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
        const rc = rasterize(chain, cp, @floatCast(state.font_size), 0, &bm);
        if (rc != 0) {
            cursor += svgTextAdvanceEm(cp) * state.font_size + state.letter_spacing;
            continue;
        }
        const adv: f64 = if (bm.advance_x > 0) bm.advance_x else svgTextAdvanceEm(cp) * state.font_size;
        if (bm.pixels != null and bm.width > 0 and bm.height > 0) {
            const lx0 = cursor + @as(f64, @floatFromInt(bm.left));
            const ly0 = baseline_y - @as(f64, @floatFromInt(bm.top));
            const lx1 = lx0 + @as(f64, @floatFromInt(bm.width));
            const ly1 = ly0 + @as(f64, @floatFromInt(bm.height));
            const corners = [4][2]f64{ state.mat.apply(lx0, ly0), state.mat.apply(lx1, ly0), state.mat.apply(lx0, ly1), state.mat.apply(lx1, ly1) };
            var bx0: f64 = 1e30;
            var by0: f64 = 1e30;
            var bx1: f64 = -1e30;
            var by1: f64 = -1e30;
            for (corners) |corner| {
                bx0 = @min(bx0, corner[0]);
                by0 = @min(by0, corner[1]);
                bx1 = @max(bx1, corner[0]);
                by1 = @max(by1, corner[1]);
            }
            const ev = svgMakePaintEval(ctx, state.fill, &state, .{ cursor, baseline_y - state.font_size, cursor + adv, baseline_y }, state.opacity * state.fill_opacity);
            const ssf: f64 = @floatFromInt(ctx.ss);
            const dx0: i64 = @max(0, @as(i64, @intFromFloat(@floor(bx0 * ssf))));
            const dy0: i64 = @max(0, @as(i64, @intFromFloat(@floor(by0 * ssf))));
            const dx1: i64 = @min(@as(i64, @intCast(ctx.w * ctx.ss)), @as(i64, @intFromFloat(@ceil(bx1 * ssf))));
            const dy1: i64 = @min(@as(i64, @intCast(ctx.h * ctx.ss)), @as(i64, @intFromFloat(@ceil(by1 * ssf))));
            var dy = dy0;
            while (dy < dy1) : (dy += 1) {
                var dx = dx0;
                while (dx < dx1) : (dx += 1) {
                    const local = inv.apply((@as(f64, @floatFromInt(dx)) + 0.5) / ssf, (@as(f64, @floatFromInt(dy)) + 0.5) / ssf);
                    const gx = local[0] - lx0 - 0.5;
                    const gy = local[1] - ly0 - 0.5;
                    if (gx < -1 or gy < -1 or gx > @as(f64, @floatFromInt(bm.width)) or gy > @as(f64, @floatFromInt(bm.height))) continue;
                    const x0: i64 = @intFromFloat(@floor(gx));
                    const y0: i64 = @intFromFloat(@floor(gy));
                    const tx = gx - @floor(gx);
                    const ty = gy - @floor(gy);
                    var cov: f64 = 0;
                    for (0..2) |j| {
                        for (0..2) |i| {
                            const px = x0 + @as(i64, @intCast(i));
                            const py = y0 + @as(i64, @intCast(j));
                            if (px < 0 or py < 0 or px >= bm.width or py >= bm.height) continue;
                            const wgt = (if (i == 0) 1.0 - tx else tx) * (if (j == 0) 1.0 - ty else ty);
                            cov += wgt * @as(f64, @floatFromInt(bm.pixels.?[@as(usize, @intCast(py)) * @as(usize, @intCast(bm.stride)) + @as(usize, @intCast(px))])) / 255.0;
                        }
                    }
                    if (cov <= 0) continue;
                    var col = ev.at((@as(f64, @floatFromInt(dx)) + 0.5) / ssf, (@as(f64, @floatFromInt(dy)) + 0.5) / ssf);
                    for (0..4) |ci| col[ci] = @floatCast(@as(f64, col[ci]) * cov);
                    svgComposite(ctx, @intCast(dx), @intCast(dy), col);
                }
            }
            if (ev.tile) |tile| freePtr(tile);
        }
        if (svg_font_bitmap_free) |free_fn| free_fn(&bm);
        cursor += adv + state.letter_spacing;
    }
    if (started) cursor -= state.letter_spacing;
    return cursor;
}
const SvgBidiClassFn = *const fn (u32) callconv(.c) c_int;
const svg_text_bidi_class_fn = @extern(?SvgBidiClassFn, .{ .name = "if_text_bidi_class", .linkage = .weak });
fn svgBidiType(cp: u32) u8 {
    if (svg_text_bidi_class_fn) |class_fn| {
        return switch (class_fn(cp)) {
            0 => 0,
            1 => 1,
            2 => 2,
            3 => 3,
            4 => 4,
            5 => 5,
            6 => 6,
            7 => 7,
            8 => 8,
            9 => 19,
            10 => 21,
            11 => 22,
            12 => 20,
            13 => 9,
            14 => 10,
            15 => 11,
            16 => 12,
            17 => 13,
            18 => 14,
            19 => 15,
            20 => 16,
            21 => 17,
            22 => 18,
            else => 9,
        };
    }
    if (cp == 0x202A) return 10;
    if (cp == 0x202B) return 11;
    if (cp == 0x202D) return 12;
    if (cp == 0x202E) return 13;
    if (cp == 0x202C) return 14;
    if (cp == 0x2066) return 15;
    if (cp == 0x2067) return 16;
    if (cp == 0x2068) return 17;
    if (cp == 0x2069) return 18;
    if (cp == 0x00AD or cp == 0x180E or cp == 0x200B or cp == 0x200C or cp == 0x200D or cp == 0x2060 or (cp >= 0x2061 and cp <= 0x2064) or (cp >= 0x206A and cp <= 0x206F) or cp == 0xFEFF) return 19;
    if (cp == ' ' or cp == 0x0C) return 20;
    if (cp == 0x0A or cp == 0x0D or cp == 0x85 or cp == 0x2029) return 21;
    if (cp == 0x09 or cp == 0x0B or cp == 0x1F or cp == 0x2028) return 22;
    if (cp == 0x200E) return 0;
    if (cp == 0x200F) return 1;
    if (cp == 0x061C) return 2;
    if (cp >= '0' and cp <= '9') return 3;
    if (cp >= 0x0660 and cp <= 0x0669) return 4;
    if (cp >= 0x06F0 and cp <= 0x06F9) return 3;
    if (cp >= 0xFF10 and cp <= 0xFF19) return 3;
    if ((cp >= 0x0300 and cp <= 0x036F) or (cp >= 0x0591 and cp <= 0x05BD) or cp == 0x05BF or (cp >= 0x05C1 and cp <= 0x05C2) or (cp >= 0x05C4 and cp <= 0x05C7) or (cp >= 0x0610 and cp <= 0x061A) or (cp >= 0x064B and cp <= 0x065F) or cp == 0x0670 or (cp >= 0x06D6 and cp <= 0x06DC) or (cp >= 0x06DF and cp <= 0x06E4) or (cp >= 0x06E7 and cp <= 0x06E8) or (cp >= 0x06EA and cp <= 0x06ED) or (cp >= 0x0711 and cp <= 0x0711) or (cp >= 0x0730 and cp <= 0x074A) or (cp >= 0x07A6 and cp <= 0x07B0) or (cp >= 0x07EB and cp <= 0x07F3) or (cp >= 0x0816 and cp <= 0x0819) or (cp >= 0x081B and cp <= 0x0823) or (cp >= 0x0825 and cp <= 0x0827) or (cp >= 0x0829 and cp <= 0x082D) or (cp >= 0x0859 and cp <= 0x085B) or (cp >= 0x08D3 and cp <= 0x0902) or (cp >= 0xFE00 and cp <= 0xFE0F) or (cp >= 0xFE20 and cp <= 0xFE2F)) return 8;
    if (cp == 0x060C or cp == 0x066B or cp == 0x066C or cp == ',' or cp == '.' or cp == '/' or cp == ':') return 7;
    if (cp == 0x066A or cp == 0x0609 or cp == 0x060A or cp == '#' or cp == '$' or cp == '%' or (cp >= 0x00A2 and cp <= 0x00A5) or cp == 0x00B0 or (cp >= 0x2030 and cp <= 0x2035) or (cp >= 0x20A0 and cp <= 0x20BF)) return 5;
    if (cp == '+' or cp == '-' or cp == 0x2212) return 6;
    if ((cp >= 0x0590 and cp <= 0x05FF) or (cp >= 0x07C0 and cp <= 0x085F) or (cp >= 0xFB1D and cp <= 0xFB4F) or (cp >= 0x10800 and cp <= 0x10CFF) or (cp >= 0x10D40 and cp <= 0x10EBF) or (cp >= 0x10F00 and cp <= 0x10F2F) or (cp >= 0x10F70 and cp <= 0x10FFF) or (cp >= 0x1E800 and cp <= 0x1EC6F) or (cp >= 0x1ECC0 and cp <= 0x1ECFF) or (cp >= 0x1ED50 and cp <= 0x1EDFF) or (cp >= 0x1EF00 and cp <= 0x1EFFF)) return 1;
    if ((cp >= 0x0600 and cp <= 0x07BF) or (cp >= 0x0860 and cp <= 0x08FF) or (cp >= 0xFB50 and cp <= 0xFDCF) or (cp >= 0xFDF0 and cp <= 0xFDFF) or (cp >= 0xFE70 and cp <= 0xFEFF) or (cp >= 0x10D00 and cp <= 0x10D3F) or (cp >= 0x10EC0 and cp <= 0x10EFF) or (cp >= 0x10F30 and cp <= 0x10F6F) or (cp >= 0x1EC70 and cp <= 0x1ECBF) or (cp >= 0x1ED00 and cp <= 0x1ED4F) or (cp >= 0x1EE00 and cp <= 0x1EEFF)) return 2;
    if (cp <= 0x40 or (cp >= 0x5B and cp <= 0x60) or (cp >= 0x7B and cp <= 0xBF) or (cp >= 0x2000 and cp <= 0x206F) or (cp >= 0x3000 and cp <= 0x303F) or (cp >= 0xFF01 and cp <= 0xFF65)) return 9;
    return 0;
}
const SvgBidiOrderFn = *const fn (?[*:0]const u8, c_int, ?[*]usize, usize) callconv(.c) usize;
const svg_canvas_bidi_order_fn = @extern(?SvgBidiOrderFn, .{ .name = "if_canvas_bidi_visual_order", .linkage = .weak });
fn svgEncodeCp(cp: u32, out: [*]u8, cap: usize, out_len: *usize) bool {
    const need: usize = if (cp < 0x80) 1 else if (cp < 0x800) 2 else if (cp < 0x10000) 3 else 4;
    if (out_len.* + need > cap) return false;
    var i = out_len.*;
    if (need == 1) {
        out[i] = @intCast(cp);
    } else if (need == 2) {
        out[i] = @intCast(0xC0 | (cp >> 6));
        out[i + 1] = @intCast(0x80 | (cp & 0x3F));
    } else if (need == 3) {
        out[i] = @intCast(0xE0 | (cp >> 12));
        out[i + 1] = @intCast(0x80 | ((cp >> 6) & 0x3F));
        out[i + 2] = @intCast(0x80 | (cp & 0x3F));
    } else {
        out[i] = @intCast(0xF0 | (cp >> 18));
        out[i + 1] = @intCast(0x80 | ((cp >> 12) & 0x3F));
        out[i + 2] = @intCast(0x80 | ((cp >> 6) & 0x3F));
        out[i + 3] = @intCast(0x80 | (cp & 0x3F));
    }
    i += need;
    out_len.* = i;
    return true;
}
fn svgBidiVisualOrder(cps: [*]const u32, count: usize, state: SvgState, order: [*]usize, oom: *bool) bool {
    const order_fn = svg_canvas_bidi_order_fn orelse return false;
    if (count == 0) return false;
    if (count > 67108864) {
        oom.* = true;
        return false;
    }
    const wrapped_raw = allocBytes((count + 4) * 4) orelse {
        oom.* = true;
        return false;
    };
    defer freePtr(wrapped_raw);
    const wrapped: [*]u32 = @ptrCast(@alignCast(wrapped_raw));
    var wn: usize = 0;
    const rtl = state.direction == 1;
    switch (state.unicode_bidi) {
        1 => {
            wrapped[wn] = if (rtl) 0x202B else 0x202A;
            wn += 1;
        },
        2 => {
            wrapped[wn] = if (rtl) 0x2067 else 0x2066;
            wn += 1;
        },
        3 => {
            wrapped[wn] = if (rtl) 0x202E else 0x202D;
            wn += 1;
        },
        4 => {
            wrapped[wn] = if (rtl) 0x2067 else 0x2066;
            wn += 1;
            wrapped[wn] = if (rtl) 0x202E else 0x202D;
            wn += 1;
        },
        else => {},
    }
    const prefix = wn;
    for (0..count) |i| {
        wrapped[wn] = cps[i];
        wn += 1;
    }
    switch (state.unicode_bidi) {
        1, 3 => {
            wrapped[wn] = 0x202C;
            wn += 1;
        },
        2 => {
            wrapped[wn] = 0x2069;
            wn += 1;
        },
        4 => {
            wrapped[wn] = 0x202C;
            wn += 1;
            wrapped[wn] = 0x2069;
            wn += 1;
        },
        else => {},
    }
    const utf_raw = allocBytes(wn * 4 + 1) orelse {
        oom.* = true;
        return false;
    };
    defer freePtr(utf_raw);
    const utf: [*]u8 = utf_raw;
    var ulen: usize = 0;
    for (0..wn) |i| {
        if (!svgEncodeCp(wrapped[i], utf, wn * 4, &ulen)) return false;
    }
    utf[ulen] = 0;
    const worder_raw = allocBytes(wn * @sizeOf(usize)) orelse {
        oom.* = true;
        return false;
    };
    defer freePtr(worder_raw);
    const worder: [*]usize = @ptrCast(@alignCast(worder_raw));
    const base_dir: c_int = if (state.unicode_bidi == 5) 2 else if (rtl) 1 else 0;
    const got = order_fn(@ptrCast(utf), base_dir, worder, wn);
    if (got != wn) return false;
    var out_count: usize = 0;
    for (0..wn) |i| {
        const idx = worder[i];
        if (idx < prefix or idx >= prefix + count) continue;
        order[out_count] = idx - prefix;
        out_count += 1;
    }
    return out_count == count;
}
fn svgBidiVisualText(s: [*]const u8, n: usize, state: SvgState, out: [*]u8, cap: usize, oom: *bool) ?usize {
    var cps_vec = svgVec(u32){};
    defer cps_vec.deinit();
    var types_vec = svgVec(u8){};
    defer types_vec.deinit();
    var pos: usize = 0;
    var has_rtl = false;
    var has_control = false;
    while (svgDecodeTextChar(s, n, &pos)) |cp| {
        const t = svgBidiType(cp);
        if (!cps_vec.append(cp) or !types_vec.append(t)) {
            oom.* = true;
            return null;
        }
        if (t == 1 or t == 2) has_rtl = true;
        if (t >= 10 and t <= 18) has_control = true;
    }
    const count = cps_vec.len;
    if (count == 0) return null;
    const cps: [*]u32 = cps_vec.ptr.?;
    const types: [*]u8 = types_vec.ptr.?;
    if (state.direction == 0 and !has_rtl and !has_control and state.unicode_bidi != 3 and state.unicode_bidi != 4 and state.unicode_bidi != 5) return null;
    {
        const order_raw = allocBytes(count * @sizeOf(usize));
        defer freePtr(order_raw);
        if (order_raw == null and svg_canvas_bidi_order_fn != null) oom.* = true;
        if (order_raw) |oraw| {
            const order: [*]usize = @ptrCast(@alignCast(oraw));
            if (svgBidiVisualOrder(cps, count, state, order, oom)) {
            var out_len: usize = 0;
            for (0..count) |vi| {
                const cp = cps[order[vi]];
                const t = svgBidiType(cp);
                if ((t >= 10 and t <= 14) or t == 19) continue;
                if (!svgEncodeCp(cp, out, cap, &out_len)) return null;
            }
            return out_len;
            }
        }
    }
    if (has_control) return null;
    var base: u8 = state.direction;
    if (state.unicode_bidi == 5) {
        base = 0;
        for (0..count) |i| {
            if (types[i] == 0) break;
            if (types[i] == 1 or types[i] == 2) {
                base = 1;
                break;
            }
        }
    }
    if (base == 0 and !has_rtl and state.unicode_bidi != 3 and state.unicode_bidi != 4) return null;
    const levels_raw = allocZero(count) orelse {
        oom.* = true;
        return null;
    };
    defer freePtr(levels_raw);
    const levels: [*]u8 = levels_raw;
    if (state.unicode_bidi == 3 or state.unicode_bidi == 4) {
        for (0..count) |i| levels[i] = base;
    } else {
        for (0..count) |i| {
            if (types[i] == 8) types[i] = if (i > 0) types[i - 1] else if (base == 1) 1 else 0;
        }
        var last_strong: u8 = if (base == 1) 1 else 0;
        for (0..count) |i| {
            if (types[i] == 3 and last_strong == 2) types[i] = 4;
            if (types[i] <= 2) last_strong = types[i];
        }
        for (0..count) |i| {
            if (types[i] == 2) types[i] = 1;
        }
        if (count >= 3) {
            for (1..count - 1) |i| {
                if ((types[i] == 6 or types[i] == 7) and types[i - 1] == 3 and types[i + 1] == 3) types[i] = 3;
                if (types[i] == 7 and types[i - 1] == 4 and types[i + 1] == 4) types[i] = 4;
            }
        }
        var k: usize = 0;
        while (k < count) {
            if (types[k] != 5) {
                k += 1;
                continue;
            }
            var j = k;
            while (j < count and types[j] == 5) j += 1;
            if ((k > 0 and types[k - 1] == 3) or (j < count and types[j] == 3)) {
                for (k..j) |m| types[m] = 3;
            }
            k = j;
        }
        for (0..count) |i| {
            if (types[i] == 5 or types[i] == 6 or types[i] == 7) types[i] = 9;
        }
        last_strong = if (base == 1) 1 else 0;
        for (0..count) |i| {
            if (types[i] == 3 and last_strong == 0) types[i] = 0;
            if (types[i] == 0 or types[i] == 1) last_strong = types[i];
        }
        k = 0;
        while (k < count) {
            if (types[k] != 9) {
                k += 1;
                continue;
            }
            var j = k;
            while (j < count and types[j] == 9) j += 1;
            var prev: u8 = if (base == 1) 1 else 0;
            if (k > 0) prev = if (types[k - 1] == 3 or types[k - 1] == 4) 1 else types[k - 1];
            var next: u8 = if (base == 1) 1 else 0;
            if (j < count) next = if (types[j] == 3 or types[j] == 4) 1 else types[j];
            const resolved: u8 = if (prev == next) prev else base;
            for (k..j) |m| types[m] = resolved;
            k = j;
        }
        for (0..count) |i| {
            var lv = base;
            if (base % 2 == 0) {
                if (types[i] == 1) lv += 1;
                if (types[i] == 3 or types[i] == 4) lv += 2;
            } else {
                if (types[i] == 0 or types[i] == 3 or types[i] == 4) lv += 1;
            }
            levels[i] = lv;
        }
        var e = count;
        while (e > 0 and (cps[e - 1] == ' ' or cps[e - 1] == 0x09)) {
            e -= 1;
            levels[e] = base;
        }
    }
    const order_raw = allocBytes(count * @sizeOf(usize)) orelse {
        oom.* = true;
        return null;
    };
    defer freePtr(order_raw);
    const order: [*]usize = @ptrCast(@alignCast(order_raw));
    for (0..count) |i| order[i] = i;
    var max_level: u8 = 0;
    var min_odd: u8 = 255;
    for (0..count) |i| {
        if (levels[i] > max_level) max_level = levels[i];
        if (levels[i] % 2 == 1 and levels[i] < min_odd) min_odd = levels[i];
    }
    if (min_odd != 255) {
        var lvl = max_level;
        while (lvl >= min_odd) : (lvl -= 1) {
            var a: usize = 0;
            while (a < count) {
                if (levels[order[a]] < lvl) {
                    a += 1;
                    continue;
                }
                var b = a;
                while (b < count and levels[order[b]] >= lvl) b += 1;
                var lo = a;
                var hi = b - 1;
                while (lo < hi) {
                    const tmp = order[lo];
                    order[lo] = order[hi];
                    order[hi] = tmp;
                    lo += 1;
                    hi -= 1;
                }
                a = b;
            }
            if (lvl == 0) break;
        }
    }
    var out_len: usize = 0;
    for (0..count) |vi| {
        const cp = cps[order[vi]];
        if (cp < 0x80) {
            if (out_len + 1 > cap) return null;
            out[out_len] = @intCast(cp);
            out_len += 1;
        } else if (cp < 0x800) {
            if (out_len + 2 > cap) return null;
            out[out_len] = @intCast(0xC0 | (cp >> 6));
            out[out_len + 1] = @intCast(0x80 | (cp & 0x3F));
            out_len += 2;
        } else if (cp < 0x10000) {
            if (out_len + 3 > cap) return null;
            out[out_len] = @intCast(0xE0 | (cp >> 12));
            out[out_len + 1] = @intCast(0x80 | ((cp >> 6) & 0x3F));
            out[out_len + 2] = @intCast(0x80 | (cp & 0x3F));
            out_len += 3;
        } else {
            if (out_len + 4 > cap) return null;
            out[out_len] = @intCast(0xF0 | (cp >> 18));
            out[out_len + 1] = @intCast(0x80 | ((cp >> 12) & 0x3F));
            out[out_len + 2] = @intCast(0x80 | ((cp >> 6) & 0x3F));
            out[out_len + 3] = @intCast(0x80 | (cp & 0x3F));
            out_len += 4;
        }
    }
    return out_len;
}
fn svgDrawTextRun(ctx: *SvgCtx, s_in: [*]const u8, n_in: usize, state: SvgState, start_x: f64, baseline_y: f64, depth: usize) f64 {
    if (state.font_size <= 0) return start_x;
    var visual_stack: [4096]u8 = @splat(0);
    var visual_heap: ?[*]u8 = null;
    defer freePtr(visual_heap);
    var visual_buf: [*]u8 = &visual_stack;
    var visual_cap: usize = visual_stack.len;
    if (n_in > 1024) {
        if (allocBytes(n_in * 4 + 4)) |raw| {
            visual_heap = raw;
            visual_buf = raw;
            visual_cap = n_in * 4 + 4;
        } else {
            ctx.oom = true;
        }
    }
    var s = s_in;
    var n = n_in;
    if (svgBidiVisualText(s_in, n_in, state, visual_buf, visual_cap, &ctx.oom)) |vlen| {
        s = visual_buf;
        n = vlen;
    }
    if (svgDrawTextRunFont(ctx, s, n, state, start_x, baseline_y)) |end_x| return end_x;
    var path = SvgPath{};
    defer path.deinit();
    var pos: usize = 0;
    var cursor = start_x;
    var started = false;
    var pending_space: f64 = 0;
    while (svgDecodeTextChar(s, n, &pos)) |cp| {
        if (cp == '\n' or cp == '\r' or cp == '\t') continue;
        if (svgIsBidiControl(cp)) continue;
        if (cp == ' ') {
            if (started) pending_space += svgTextAdvanceEm(cp) * state.font_size;
            continue;
        }
        cursor += pending_space;
        pending_space = 0;
        started = true;
        const adv = svgTextAdvanceEm(cp) * state.font_size;
        const glyph_w = @min(adv, 0.55 * state.font_size);
        const glyph_h = 0.72 * state.font_size;
        const gx = cursor + (adv - glyph_w) / 2;
        const gy = baseline_y - glyph_h;
        if (cp >= 32 and cp < 127) {
            const glyph = svg_glyphs[cp - 32];
            const cell_w = glyph_w / 5;
            const cell_h = glyph_h / 7;
            for (0..7) |row| {
                var col: usize = 0;
                while (col < 5) {
                    const bit = (glyph[row] >> @intCast(4 - col)) & 1;
                    if (bit == 0) {
                        col += 1;
                        continue;
                    }
                    var run_end = col + 1;
                    while (run_end < 5 and ((glyph[row] >> @intCast(4 - run_end)) & 1) == 1) run_end += 1;
                    const rx = gx + @as(f64, @floatFromInt(col)) * cell_w;
                    const ry = gy + @as(f64, @floatFromInt(row)) * cell_h;
                    const rw = @as(f64, @floatFromInt(run_end - col)) * cell_w;
                    if (!svgRectPath(&path, rx, ry, rw, cell_h, 0, 0)) {
                        ctx.oom = true;
                        return cursor;
                    }
                    col = run_end;
                }
            }
        } else if (cp != 0xa0) {
            const inset = 0.06 * state.font_size;
            if (!svgRectPath(&path, gx + inset, gy + inset, glyph_w - 2 * inset, glyph_h - 2 * inset, 0, 0)) {
                ctx.oom = true;
                return cursor;
            }
            if (!svgRectPath(&path, gx + inset * 2, gy + inset * 2, glyph_w - 4 * inset, glyph_h - 4 * inset, 0, 0)) {
                ctx.oom = true;
                return cursor;
            }
        }
        cursor += adv + state.letter_spacing;
    }
    if (path.pts.len > 0) {
        var draw_state = state;
        draw_state.marker_refs = @splat(.{});
        const saved_fill_rule = draw_state.fill_rule_evenodd;
        draw_state.fill_rule_evenodd = true;
        svgRenderShape(ctx, &path, &draw_state, depth);
        draw_state.fill_rule_evenodd = saved_fill_rule;
    }
    if (started) cursor -= state.letter_spacing;
    return cursor;
}
const SvgTextSeg = struct {
    text: [*]const u8 = undefined,
    len: usize = 0,
    state: SvgState = .{},
    has_x: bool = false,
    has_y: bool = false,
    x: f64 = 0,
    y: f64 = 0,
    dx: f64 = 0,
    dy: f64 = 0,
    has_path: bool = false,
    path_ref: SvgRef = .{},
    path_d: [*]const u8 = undefined,
    path_d_len: usize = 0,
    start_offset: f64 = 0,
    start_offset_frac: bool = false,
    side_right: bool = false,
    method_stretch: bool = false,
    spacing_auto: bool = false,
};
fn svgCollectTextSegs(ctx: *SvgCtx, start: usize, end: usize, state: SvgState, segs: *svgVec(SvgTextSeg), depth: usize) void {
    if (depth > 16) return;
    var pos = start;
    while (pos < end) {
        const lt = blk: {
            var i = pos;
            while (i < end and ctx.data[i] != '<') i += 1;
            break :blk i;
        };
        if (lt > pos) {
            if (!segs.append(.{ .text = ctx.data + pos, .len = lt - pos, .state = state })) ctx.oom = true;
        }
        if (lt >= end) break;
        const tag = svgNextTag(ctx.data, ctx.len, lt, end) orelse break;
        const matching = svgFindMatchingCtx(ctx, tag, end);
        pos = matching[1];
        if (tag.is_close) continue;
        var attr_buf = SvgAttrs{};
        defer attr_buf.deinit();
        _ = svgParseAttrs(ctx.data + tag.tag_start, tag.content_start - tag.tag_start, &attr_buf);
        const attrs = attr_buf.slice();
        const child_state = svgApplyState(ctx, state, tag.name, tag.nlen, attrs);
        if (svgSliceEq(tag.name, tag.nlen, "textPath")) {
            const before = segs.len;
            svgCollectTextSegs(ctx, tag.content_start, matching[0], child_state, segs, depth + 1);
            var path_ref = SvgRef{};
            const href = svgGetAttr(attrs, "href") orelse svgGetAttr(attrs, "xlink:href");
            if (href) |hr| {
                const tr = svgTrim(hr.val, hr.vlen);
                const hv = hr.val + tr[0];
                const hn = tr[1] - tr[0];
                if (hn > 1 and hv[0] == '#') path_ref = .{ .ptr = hv + 1, .len = hn - 1, .has = true };
            }
            var start_offset: f64 = 0;
            var start_frac = false;
            if (svgGetAttr(attrs, "startOffset")) |so| {
                var pp: usize = 0;
                start_offset = svgParseNum(so.val, so.vlen, &pp) orelse 0;
                if (pp < so.vlen and so.val[pp] == '%') {
                    start_offset /= 100.0;
                    start_frac = true;
                }
            }
            for (before..segs.len) |si| {
                segs.ptr.?[si].has_path = true;
                segs.ptr.?[si].path_ref = path_ref;
                segs.ptr.?[si].start_offset = start_offset;
                segs.ptr.?[si].start_offset_frac = start_frac;
                if (svgGetAttr(attrs, "side")) |side_attr| {
                    segs.ptr.?[si].side_right = svgSliceEq(side_attr.val, side_attr.vlen, "right");
                }
                if (svgGetAttr(attrs, "method")) |method_attr| {
                    const mtr = svgTrim(method_attr.val, method_attr.vlen);
                    segs.ptr.?[si].method_stretch = svgSliceEq(method_attr.val + mtr[0], mtr[1] - mtr[0], "stretch");
                }
                if (svgGetAttr(attrs, "spacing")) |spacing_attr| {
                    const str = svgTrim(spacing_attr.val, spacing_attr.vlen);
                    segs.ptr.?[si].spacing_auto = svgSliceEq(spacing_attr.val + str[0], str[1] - str[0], "auto");
                }
                if (svgGetAttr(attrs, "path")) |pa| {
                    segs.ptr.?[si].path_d = pa.val;
                    segs.ptr.?[si].path_d_len = pa.vlen;
                }
            }
        } else if (svgSliceEq(tag.name, tag.nlen, "tspan") or svgSliceEq(tag.name, tag.nlen, "a")) {
            const before = segs.len;
            svgCollectTextSegs(ctx, tag.content_start, matching[0], child_state, segs, depth + 1);
            if (segs.len > before) {
                if (svgGetAttr(attrs, "x")) |_| {
                    segs.ptr.?[before].has_x = true;
                    segs.ptr.?[before].x = svgNumAttr(attrs, "x", 0);
                }
                if (svgGetAttr(attrs, "y")) |_| {
                    segs.ptr.?[before].has_y = true;
                    segs.ptr.?[before].y = svgNumAttr(attrs, "y", 0);
                }
                segs.ptr.?[before].dx = svgNumAttr(attrs, "dx", 0);
                segs.ptr.?[before].dy = svgNumAttr(attrs, "dy", 0);
            }
        }
    }
}

fn svgPathPointAt(path: *const SvgPath, dist_in: f64) ?[3]f64 {
    var acc: f64 = 0;
    var last: ?[3]f64 = null;
    for (0..path.starts.len) |psi| {
        const start = path.starts.ptr.?[psi];
        const end = if (psi + 1 < path.starts.len) path.starts.ptr.?[psi + 1] else path.pts.len;
        if (end - start < 2) continue;
        const seg_count = if (path.closed.ptr.?[psi]) end - start else end - start - 1;
        for (0..seg_count) |i| {
            const a = path.pts.ptr.?[start + i];
            const b = path.pts.ptr.?[start + (i + 1) % (end - start)];
            const seg_len = @sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
            if (seg_len <= 0) continue;
            last = .{ b.x, b.y, svgAtan2(b.y - a.y, b.x - a.x) };
            if (dist_in <= acc + seg_len) {
                const t = @max(0, @min(1, (dist_in - acc) / seg_len));
                return .{ a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, svgAtan2(b.y - a.y, b.x - a.x) };
            }
            acc += seg_len;
        }
    }
    return last;
}
const SvgPathCum = struct {
    a_idx: svgVec(usize) = .{},
    b_idx: svgVec(usize) = .{},
    cum: svgVec(f64) = .{},
    seg_len: svgVec(f64) = .{},
    total: f64 = 0,
    fn deinit(self: *SvgPathCum) void {
        self.a_idx.deinit();
        self.b_idx.deinit();
        self.cum.deinit();
        self.seg_len.deinit();
    }
    fn build(self: *SvgPathCum, path: *const SvgPath) bool {
        for (0..path.starts.len) |psi| {
            const start = path.starts.ptr.?[psi];
            const end = if (psi + 1 < path.starts.len) path.starts.ptr.?[psi + 1] else path.pts.len;
            if (end - start < 2) continue;
            const seg_count = if (path.closed.ptr.?[psi]) end - start else end - start - 1;
            for (0..seg_count) |i| {
                const ai = start + i;
                const bi = start + (i + 1) % (end - start);
                const a = path.pts.ptr.?[ai];
                const b = path.pts.ptr.?[bi];
                const len = @sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
                if (!(len > 0)) continue;
                if (!self.a_idx.append(ai) or !self.b_idx.append(bi) or !self.cum.append(self.total) or !self.seg_len.append(len)) return false;
                self.total += len;
            }
        }
        return true;
    }
    fn pointAt(self: *const SvgPathCum, path: *const SvgPath, dist_in: f64) ?[3]f64 {
        if (self.cum.len == 0) return null;
        var lo: usize = 0;
        var hi: usize = self.cum.len;
        while (lo + 1 < hi) {
            const mid = lo + (hi - lo) / 2;
            if (dist_in >= self.cum.ptr.?[mid]) {
                lo = mid;
            } else {
                hi = mid;
            }
        }
        const a = path.pts.ptr.?[self.a_idx.ptr.?[lo]];
        const b = path.pts.ptr.?[self.b_idx.ptr.?[lo]];
        const len = self.seg_len.ptr.?[lo];
        const t = @max(0, @min(1, (dist_in - self.cum.ptr.?[lo]) / len));
        return .{ a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, svgAtan2(b.y - a.y, b.x - a.x) };
    }
};
fn svgRenderTextPath(ctx: *SvgCtx, segs: [*]SvgTextSeg, nsegs: usize, depth: usize) void {
    var path = SvgPath{};
    defer path.deinit();
    var have_path = false;
    if (segs[0].path_d_len > 0) {
        have_path = svgParsePathData(&path, segs[0].path_d, segs[0].path_d_len);
    } else if (svgFindId(ctx, segs[0].path_ref)) |span| {
        if (svgNextTag(ctx.data, ctx.len, span.start, span.end)) |ptag| {
            var pattr_buf = SvgAttrs{};
            defer pattr_buf.deinit();
            _ = svgParseAttrs(ctx.data + ptag.tag_start, ptag.content_start - ptag.tag_start, &pattr_buf);
            const pattrs = pattr_buf.slice();
            if (svgGetAttr(pattrs, "d")) |d_attr| {
                have_path = svgParsePathData(&path, d_attr.val, d_attr.vlen);
                if (have_path) {
                    if (svgGetAttr(pattrs, "transform")) |ta| {
                        const mat = svgParseTransform(ta.val, ta.vlen);
                        for (0..path.pts.len) |i| {
                            const pt = path.pts.ptr.?[i];
                            const q = mat.apply(pt.x, pt.y);
                            path.pts.ptr.?[i] = .{ .x = q[0], .y = q[1] };
                        }
                    }
                }
            }
        }
    }
    if (!have_path or path.pts.len < 2) return;
    var cum = SvgPathCum{};
    defer cum.deinit();
    if (!cum.build(&path)) {
        ctx.oom = true;
        return;
    }
    const total_len = cum.total;
    if (!(total_len > 0)) return;
    var text_width: f64 = 0;
    for (0..nsegs) |i| text_width += svgMeasureText(segs[i].text, segs[i].len, segs[i].state);
    var cursor: f64 = if (segs[0].start_offset_frac) segs[0].start_offset * total_len else segs[0].start_offset;
    const anchor = segs[0].state.text_anchor;
    if (anchor == 1) {
        cursor -= text_width / 2;
    } else if ((anchor == 2) != (segs[0].state.direction == 1)) {
        cursor -= text_width;
    }
    for (0..nsegs) |si| {
        const seg = segs[si];
        var visual_stack: [4096]u8 = @splat(0);
        var visual_heap: ?[*]u8 = null;
        defer freePtr(visual_heap);
        var visual_buf: [*]u8 = &visual_stack;
        var visual_cap: usize = visual_stack.len;
        if (seg.len > 1024) {
            if (allocBytes(seg.len * 4 + 4)) |raw| {
                visual_heap = raw;
                visual_buf = raw;
                visual_cap = seg.len * 4 + 4;
            } else {
                ctx.oom = true;
            }
        }
        var seg_text = seg.text;
        var seg_len = seg.len;
        if (svgBidiVisualText(seg.text, seg.len, seg.state, visual_buf, visual_cap, &ctx.oom)) |vlen| {
            seg_text = visual_buf;
            seg_len = vlen;
        }
        var pos: usize = 0;
        var started = false;
        var pending_space: f64 = 0;
        while (pos < seg_len) {
            const byte_start = pos;
            const cp = svgDecodeTextChar(seg_text, seg_len, &pos) orelse break;
            if (cp == '\n' or cp == '\r' or cp == '\t') continue;
            if (svgIsBidiControl(cp)) continue;
            if (cp == ' ') {
                if (started) pending_space += svgFontAdvance(cp, seg.state) orelse svgTextAdvanceEm(cp) * seg.state.font_size;
                continue;
            }
            cursor += pending_space;
            pending_space = 0;
            started = true;
            const adv = svgFontAdvance(cp, seg.state) orelse svgTextAdvanceEm(cp) * seg.state.font_size;
            const center = if (seg.side_right) total_len - (cursor + adv / 2) else cursor + adv / 2;
            if (center >= 0 and center <= total_len) {
                const found_pt = cum.pointAt(&path, center);
                if (found_pt) |fp| {
                    var glyph_state = seg.state;
                    const ang = if (seg.side_right) fp[2] + 3.141592653589793 else fp[2];
                    const cs = @cos(ang);
                    const sn = @sin(ang);
                    var stretch_x: f64 = 1;
                    if (seg.method_stretch and adv > 0) {
                        const p0 = cum.pointAt(&path, @max(0, center - adv / 2));
                        const p1 = cum.pointAt(&path, @min(total_len, center + adv / 2));
                        if (p0 != null and p1 != null) {
                            const chord = @sqrt((p1.?[0] - p0.?[0]) * (p1.?[0] - p0.?[0]) + (p1.?[1] - p0.?[1]) * (p1.?[1] - p0.?[1]));
                            if (chord > 0) stretch_x = @max(0.25, @min(2.0, chord / adv));
                        }
                    }
                    glyph_state.mat = seg.state.mat.mul(.{ .e = fp[0], .f = fp[1] }).mul(.{ .a = cs, .b = sn, .cc = -sn, .d = cs }).mul(.{ .a = stretch_x });
                    _ = svgDrawTextRun(ctx, seg_text + byte_start, pos - byte_start, glyph_state, -adv / 2, 0, depth);
                }
            }
            cursor += adv + seg.state.letter_spacing;
        }
    }
}
fn svgRenderText(ctx: *SvgCtx, tag: SvgTag, content_end: usize, attrs: []const SvgAttr, state: SvgState, depth: usize) void {
    var segs_vec = svgVec(SvgTextSeg){};
    defer segs_vec.deinit();
    svgCollectTextSegs(ctx, tag.content_start, content_end, state, &segs_vec, 0);
    const nsegs = segs_vec.len;
    const segs: [*]SvgTextSeg = if (nsegs > 0) segs_vec.ptr.? else undefined;
    var cursor_x = svgNumAttr(attrs, "x", 0);
    var cursor_y = svgNumAttr(attrs, "y", 0);
    const text_length = svgNumAttr(attrs, "textLength", 0);
    var i: usize = 0;
    while (i < nsegs) {
        if (segs[i].has_path) {
            var group_end = i + 1;
            while (group_end < nsegs and segs[group_end].has_path and segs[group_end].start_offset == segs[i].start_offset and segs[group_end].side_right == segs[i].side_right and segs[group_end].method_stretch == segs[i].method_stretch and segs[group_end].spacing_auto == segs[i].spacing_auto and segs[group_end].path_ref.len == segs[i].path_ref.len and (segs[i].path_ref.len == 0 or svgSliceEq(segs[group_end].path_ref.ptr, segs[group_end].path_ref.len, segs[i].path_ref.ptr[0..segs[i].path_ref.len]))) group_end += 1;
            svgRenderTextPath(ctx, segs + i, group_end - i, depth);
            i = group_end;
            continue;
        }
        var chunk_end = i + 1;
        while (chunk_end < nsegs and !segs[chunk_end].has_path and !segs[chunk_end].has_x and !segs[chunk_end].has_y) chunk_end += 1;
        if (segs[i].has_x) cursor_x = segs[i].x;
        if (segs[i].has_y) cursor_y = segs[i].y;
        cursor_x += segs[i].dx;
        cursor_y += segs[i].dy;
        var chunk_width: f64 = 0;
        for (i..chunk_end) |j| {
            chunk_width += svgMeasureText(segs[j].text, segs[j].len, segs[j].state);
            if (j > i) chunk_width += segs[j].dx;
        }
        var start_x = cursor_x;
        const anchor = segs[i].state.text_anchor;
        if (anchor == 1) {
            start_x -= chunk_width / 2;
        } else if ((anchor == 2) != (segs[i].state.direction == 1)) {
            start_x -= chunk_width;
        }
        var scale_x: f64 = 1;
        if (text_length > 0 and chunk_width > 0 and i == 0) {
            scale_x = text_length / chunk_width;
        }
        var x = start_x;
        var chunk_drawn = false;
        if (chunk_end > i + 1 and scale_x == 1) {
            var cps_vec = svgVec(u32){};
            defer cps_vec.deinit();
            var cp_seg_vec = svgVec(usize){};
            defer cp_seg_vec.deinit();
            var count: usize = 0;
            var needs_bidi = segs[i].state.direction == 1;
            var eligible = true;
            for (i..chunk_end) |j| {
                if (j > i and (segs[j].dx != 0 or segs[j].dy != 0)) eligible = false;
                if (segs[j].state.direction == 1) needs_bidi = true;
                var p: usize = 0;
                while (svgDecodeTextChar(segs[j].text, segs[j].len, &p)) |cp| {
                    const t = svgBidiType(cp);
                    if (t == 1 or t == 2 or (t >= 10 and t <= 18)) needs_bidi = true;
                    if (!cps_vec.append(cp) or !cp_seg_vec.append(j)) {
                        ctx.oom = true;
                        eligible = false;
                        break;
                    }
                    count += 1;
                }
            }
            if (eligible and needs_bidi and count > 0) {
                const cps: [*]u32 = cps_vec.ptr.?;
                const cp_seg: [*]usize = cp_seg_vec.ptr.?;
                const order_raw = allocBytes(count * @sizeOf(usize));
                defer freePtr(order_raw);
                if (order_raw == null) ctx.oom = true;
                if (order_raw) |oraw| {
                    const order: [*]usize = @ptrCast(@alignCast(oraw));
                    if (svgBidiVisualOrder(cps, count, segs[i].state, order, &ctx.oom)) {
                    var started = false;
                    var pending_space: f64 = 0;
                    for (0..count) |vi| {
                        const idx = order[vi];
                        const cp = cps[idx];
                        if (cp == '\n' or cp == '\r' or cp == '\t') continue;
                        if (svgIsBidiControl(cp)) continue;
                        const seg_state = segs[cp_seg[idx]].state;
                        if (cp == ' ') {
                            if (started) pending_space += svgTextAdvanceEm(cp) * seg_state.font_size;
                            continue;
                        }
                        x += pending_space;
                        pending_space = 0;
                        started = true;
                        var ch_buf: [4]u8 = @splat(0);
                        var ch_len: usize = 0;
                        _ = svgEncodeCp(cp, &ch_buf, ch_buf.len, &ch_len);
                        const next_x = svgDrawTextRun(ctx, &ch_buf, ch_len, seg_state, x, cursor_y, depth);
                        x = next_x + seg_state.letter_spacing;
                    }
                    if (started) x -= segs[i].state.letter_spacing;
                    chunk_drawn = true;
                    }
                }
            }
        }
        if (!chunk_drawn) {
            for (i..chunk_end) |j| {
                if (j > i) {
                    x += segs[j].dx;
                    cursor_y += segs[j].dy;
                }
                var seg_state = segs[j].state;
                if (scale_x != 1) {
                    seg_state.mat = seg_state.mat.mul(.{ .a = scale_x, .e = x * (1 - scale_x) });
                }
                const seg_start = if (scale_x != 1) x else x;
                const next_x = svgDrawTextRun(ctx, segs[j].text, segs[j].len, seg_state, seg_start, cursor_y, depth);
                x = if (scale_x != 1) x + (next_x - seg_start) * scale_x else next_x;
            }
        }
        cursor_x = x;
        i = chunk_end;
    }
}
fn svgWalk(ctx: *SvgCtx, start: usize, end: usize, state_in: SvgState, depth: usize) void {
    if (depth > 64 or ctx.oom) return;
    var pos = start;
    while (svgNextTag(ctx.data, ctx.len, pos, end)) |tag| {
        pos = tag.content_start;
        if (tag.is_close) continue;
        const matching = svgFindMatchingCtx(ctx, tag, end);
        const content_end = matching[0];
        const after = matching[1];
        pos = after;
        var attr_buf = SvgAttrs{};
        defer attr_buf.deinit();
        const tag_text = ctx.data + tag.tag_start;
        const tag_text_len = tag.content_start - tag.tag_start;
        _ = svgParseAttrs(tag_text, tag_text_len, &attr_buf);
        const attrs = attr_buf.slice();
        const name = tag.name;
        const nlen = tag.nlen;
        if (svgSliceEq(name, nlen, "defs") or svgSliceEq(name, nlen, "style") or svgSliceEq(name, nlen, "title") or svgSliceEq(name, nlen, "desc") or svgSliceEq(name, nlen, "metadata") or svgSliceEq(name, nlen, "clipPath") or svgSliceEq(name, nlen, "mask") or svgSliceEq(name, nlen, "filter") or svgSliceEq(name, nlen, "pattern") or svgSliceEq(name, nlen, "marker") or svgSliceEq(name, nlen, "linearGradient") or svgSliceEq(name, nlen, "radialGradient") or svgSliceEq(name, nlen, "symbol") or svgSliceEq(name, nlen, "foreignObject")) {
            continue;
        }
        const state = svgApplyState(ctx, state_in, name, nlen, attrs);
        if (state.hidden) continue;
        const needs_layer = !ctx.clip_mode and ctx.layer_depth < 16 and (state.opacity < 0.999 or state.clip_ref.has or state.mask_ref.has or state.filter_ref.has);
        if (needs_layer) {
            svgRenderLayer(ctx, tag, content_end, attrs, state, depth);
        } else {
            svgWalkElement(ctx, tag, content_end, attrs, state, depth);
        }
        if (ctx.oom) return;
    }
}
fn svgWalkElement(ctx: *SvgCtx, tag: SvgTag, content_end: usize, attrs: []const SvgAttr, state: SvgState, depth: usize) void {
    const name = tag.name;
    const nlen = tag.nlen;
    if (svgSliceEq(name, nlen, "g") or svgSliceEq(name, nlen, "a") or svgSliceEq(name, nlen, "switch")) {
            svgWalk(ctx, tag.content_start, content_end, state, depth + 1);
        } else if (svgSliceEq(name, nlen, "svg")) {
            var nested = state;
            const nx = svgNumAttr(attrs, "x", 0);
            const ny = svgNumAttr(attrs, "y", 0);
            nested.mat = nested.mat.mul(.{ .e = nx, .f = ny });
            if (svgGetAttr(attrs, "viewBox")) |vb| {
                var nums: [4]f64 = @splat(0);
                var p: usize = 0;
                var got: usize = 0;
                while (got < 4) {
                    nums[got] = svgParseNum(vb.val, vb.vlen, &p) orelse break;
                    got += 1;
                }
                const nw = svgNumAttr(attrs, "width", 0);
                const nh = svgNumAttr(attrs, "height", 0);
                if (got == 4 and nums[2] > 0 and nums[3] > 0 and nw > 0 and nh > 0) {
                    const sc = @min(nw / nums[2], nh / nums[3]);
                    nested.mat = nested.mat.mul(.{ .a = sc, .d = sc, .e = -nums[0] * sc, .f = -nums[1] * sc });
                }
            }
            svgWalk(ctx, tag.content_start, content_end, nested, depth + 1);
        } else if (svgSliceEq(name, nlen, "use")) {
            const href = svgGetAttr(attrs, "href") orelse svgGetAttr(attrs, "xlink:href");
            if (href) |hr| {
                const tr = svgTrim(hr.val, hr.vlen);
                const hv = hr.val + tr[0];
                const hn = tr[1] - tr[0];
                if (hn > 1 and hv[0] == '#') {
                    if (svgFindId(ctx, .{ .ptr = hv + 1, .len = hn - 1, .has = true })) |span| {
                            var use_state = state;
                            const ux = svgNumAttr(attrs, "x", 0);
                            const uy = svgNumAttr(attrs, "y", 0);
                            use_state.mat = use_state.mat.mul(.{ .e = ux, .f = uy });
                            const uw = svgNumAttr(attrs, "width", 0);
                            const uh = svgNumAttr(attrs, "height", 0);
                            if (svgNextTag(ctx.data, ctx.len, span.start, span.end)) |target| {
                                var tattr_buf = SvgAttrs{};
                                defer tattr_buf.deinit();
                                _ = svgParseAttrs(ctx.data + target.tag_start, target.content_start - target.tag_start, &tattr_buf);
                                const tattrs = tattr_buf.slice();
                                if ((svgSliceEq(target.name, target.nlen, "symbol") or svgSliceEq(target.name, target.nlen, "svg")) and uw > 0 and uh > 0) {
                                    if (svgGetAttr(tattrs, "viewBox")) |vb| {
                                        var nums: [4]f64 = @splat(0);
                                        var p: usize = 0;
                                        var got: usize = 0;
                                        while (got < 4) {
                                            nums[got] = svgParseNum(vb.val, vb.vlen, &p) orelse break;
                                            got += 1;
                                        }
                                        if (got == 4 and nums[2] > 0 and nums[3] > 0) {
                                            const sc = @min(uw / nums[2], uh / nums[3]);
                                            use_state.mat = use_state.mat.mul(.{ .a = sc, .d = sc, .e = -nums[0] * sc, .f = -nums[1] * sc });
                                        }
                                    }
                                }
                                const tstate = svgApplyState(ctx, use_state, target.name, target.nlen, tattrs);
                                if (svgSliceEq(target.name, target.nlen, "symbol") or svgSliceEq(target.name, target.nlen, "svg") or svgSliceEq(target.name, target.nlen, "g")) {
                                    const tm = svgFindMatchingCtx(ctx, target, span.end);
                                    svgWalk(ctx, target.content_start, tm[0], tstate, depth + 1);
                                } else {
                                    svgWalk(ctx, span.start, span.end, use_state, depth + 1);
                                }
                            }
                        }
                }
            }
        } else if (svgSliceEq(name, nlen, "image")) {
            const href = svgGetAttr(attrs, "href") orelse svgGetAttr(attrs, "xlink:href");
            if (href) |hr| {
                const tr = svgTrim(hr.val, hr.vlen);
                const hv = hr.val + tr[0];
                const hn = tr[1] - tr[0];
                if (hn > 1 and hv[0] == '#') {
                    const img_ref = SvgRef{ .ptr = hv + 1, .len = hn - 1, .has = true };
                    if (svgFindId(ctx, img_ref)) |span| {
                        if (ctx.layer_depth < 16 and depth < 32) {
                            if (svgAllocLayer(ctx)) |layer| {
                                defer freePtr(layer);
                                const ix = svgNumAttr(attrs, "x", 0);
                                const iy = svgNumAttr(attrs, "y", 0);
                                const iw = svgNumAttr(attrs, "width", 0);
                                const ih = svgNumAttr(attrs, "height", 0);
                                var img_state = state;
                                img_state.opacity = 1;
                                img_state.clip_ref = .{};
                                img_state.mask_ref = .{};
                                img_state.filter_ref = .{};
                                img_state.mat = state.mat.mul(.{ .e = ix, .f = iy });
                                if (svgNextTag(ctx.data, ctx.len, span.start, span.end)) |target| {
                                    var tattr_buf = SvgAttrs{};
                                    defer tattr_buf.deinit();
                                    _ = svgParseAttrs(ctx.data + target.tag_start, target.content_start - target.tag_start, &tattr_buf);
                                    const tattrs = tattr_buf.slice();
                                    var vb = [4]f64{ 0, 0, 0, 0 };
                                    var has_vb = false;
                                    if (svgGetAttr(tattrs, "viewBox")) |vb_attr| {
                                        var pp: usize = 0;
                                        var got: usize = 0;
                                        while (got < 4) {
                                            vb[got] = svgParseNum(vb_attr.val, vb_attr.vlen, &pp) orelse break;
                                            got += 1;
                                        }
                                        has_vb = got == 4 and vb[2] > 0 and vb[3] > 0;
                                    }
                                    const tw = if (has_vb) vb[2] else svgNumAttr(tattrs, "width", 0);
                                    const th = if (has_vb) vb[3] else svgNumAttr(tattrs, "height", 0);
                                    if (iw > 0 and ih > 0 and tw > 0 and th > 0) {
                                        var par_none = false;
                                        var par_slice = false;
                                        var align_x: f64 = 0.5;
                                        var align_y: f64 = 0.5;
                                        if (svgGetAttr(attrs, "preserveAspectRatio")) |par| {
                                            const tr2 = svgTrim(par.val, par.vlen);
                                            const pv = par.val + tr2[0];
                                            const pn = tr2[1] - tr2[0];
                                            par_none = pn >= 4 and svgSliceEq(pv, 4, "none");
                                            var scan: usize = 0;
                                            while (scan + 5 <= pn) : (scan += 1) {
                                                if (svgSliceEq(pv + scan, 5, "slice")) par_slice = true;
                                                if (svgSliceEq(pv + scan, 4, "xMin")) align_x = 0;
                                                if (svgSliceEq(pv + scan, 4, "xMax")) align_x = 1;
                                                if (svgSliceEq(pv + scan, 4, "YMin")) align_y = 0;
                                                if (svgSliceEq(pv + scan, 4, "YMax")) align_y = 1;
                                            }
                                        }
                                        if (par_none) {
                                            const sx = iw / tw;
                                            const sy = ih / th;
                                            img_state.mat = img_state.mat.mul(.{ .a = sx, .d = sy, .e = -vb[0] * sx, .f = -vb[1] * sy });
                                        } else {
                                            const sc = if (par_slice) @max(iw / tw, ih / th) else @min(iw / tw, ih / th);
                                            const ox = (iw - tw * sc) * align_x - vb[0] * sc;
                                            const oy = (ih - th * sc) * align_y - vb[1] * sc;
                                            img_state.mat = img_state.mat.mul(.{ .a = sc, .d = sc, .e = ox, .f = oy });
                                        }
                                    }
                                    const saved_buf = ctx.buf;
                                    ctx.buf = layer;
                                    ctx.layer_depth += 1;
                                    if (svgSliceEq(target.name, target.nlen, "symbol") or svgSliceEq(target.name, target.nlen, "svg") or svgSliceEq(target.name, target.nlen, "g")) {
                                        const tm = svgFindMatchingCtx(ctx, target, span.end);
                                        const tstate = svgApplyState(ctx, img_state, target.name, target.nlen, tattrs);
                                        svgWalk(ctx, target.content_start, tm[0], tstate, depth + 1);
                                    } else {
                                        svgWalk(ctx, span.start, span.end, img_state, depth + 1);
                                    }
                                    ctx.layer_depth -= 1;
                                    ctx.buf = saved_buf;
                                }
                                if (iw > 0 and ih > 0) {
                                    svgClipBufToQuad(ctx, layer, state.mat, ix, iy, iw, ih);
                                }
                                if (state.opacity < 0.999) {
                                    const total = ctx.w * ctx.ss * ctx.h * ctx.ss;
                                    for (0..total * 4) |i| layer[i] = @floatCast(@as(f64, layer[i]) * state.opacity);
                                }
                                svgCompositeOver(ctx.buf, layer, ctx.w * ctx.ss * ctx.h * ctx.ss);
                            }
                        }
                    }
                } else if (hn > 0) {
                    if (svgAllocLayer(ctx)) |layer| {
                        defer freePtr(layer);
                        const viewport = [4]f64{ 0, 0, @floatFromInt(ctx.w), @floatFromInt(ctx.h) };
                        svgFeImageData(ctx, layer, hv, hn, attrs, state, viewport, false, viewport);
                        if (state.opacity < 0.999) {
                            const total = ctx.w * ctx.ss * ctx.h * ctx.ss;
                            for (0..total * 4) |i| layer[i] = @floatCast(@as(f64, layer[i]) * state.opacity);
                        }
                        svgCompositeOver(ctx.buf, layer, ctx.w * ctx.ss * ctx.h * ctx.ss);
                    }
                }
            }
        } else if (svgSliceEq(name, nlen, "rect") or svgSliceEq(name, nlen, "circle") or svgSliceEq(name, nlen, "ellipse") or svgSliceEq(name, nlen, "line") or svgSliceEq(name, nlen, "polyline") or svgSliceEq(name, nlen, "polygon") or svgSliceEq(name, nlen, "path")) {
            var path = SvgPath{};
            defer path.deinit();
            var ok = true;
            if (svgSliceEq(name, nlen, "rect")) {
                const x = svgNumAttr(attrs, "x", 0);
                const y = svgNumAttr(attrs, "y", 0);
                const w = svgNumAttr(attrs, "width", 0);
                const h = svgNumAttr(attrs, "height", 0);
                var rx = svgNumAttr(attrs, "rx", -1);
                var ry = svgNumAttr(attrs, "ry", -1);
                if (rx < 0 and ry < 0) {
                    rx = 0;
                    ry = 0;
                } else if (rx < 0) {
                    rx = ry;
                } else if (ry < 0) {
                    ry = rx;
                }
                if (w > 0 and h > 0) ok = svgRectPath(&path, x, y, w, h, rx, ry);
            } else if (svgSliceEq(name, nlen, "circle")) {
                const r = svgNumAttr(attrs, "r", 0);
                if (r > 0) ok = svgEllipsePath(&path, svgNumAttr(attrs, "cx", 0), svgNumAttr(attrs, "cy", 0), r, r);
            } else if (svgSliceEq(name, nlen, "ellipse")) {
                const rx = svgNumAttr(attrs, "rx", 0);
                const ry = svgNumAttr(attrs, "ry", 0);
                if (rx > 0 and ry > 0) ok = svgEllipsePath(&path, svgNumAttr(attrs, "cx", 0), svgNumAttr(attrs, "cy", 0), rx, ry);
            } else if (svgSliceEq(name, nlen, "line")) {
                ok = path.begin(svgNumAttr(attrs, "x1", 0), svgNumAttr(attrs, "y1", 0));
                if (ok) ok = path.line(svgNumAttr(attrs, "x2", 0), svgNumAttr(attrs, "y2", 0));
            } else if (svgSliceEq(name, nlen, "polyline") or svgSliceEq(name, nlen, "polygon")) {
                if (svgGetAttr(attrs, "points")) |pts_attr| {
                    var p: usize = 0;
                    var first = true;
                    while (true) {
                        const x = svgParseNum(pts_attr.val, pts_attr.vlen, &p) orelse break;
                        const y = svgParseNum(pts_attr.val, pts_attr.vlen, &p) orelse break;
                        ok = if (first) path.begin(x, y) else path.line(x, y);
                        if (!ok) break;
                        first = false;
                    }
                    if (svgSliceEq(name, nlen, "polygon")) path.close();
                }
            } else if (svgSliceEq(name, nlen, "path")) {
                if (svgGetAttr(attrs, "d")) |d_attr| {
                    ok = svgParsePathData(&path, d_attr.val, d_attr.vlen);
                }
            }
            if (!ok) {
                ctx.oom = true;
                return;
            }
            svgRenderShape(ctx, &path, &state, depth);
        } else if (svgSliceEq(name, nlen, "text")) {
            svgRenderText(ctx, tag, content_end, attrs, state, depth);
        } else {
            svgWalk(ctx, tag.content_start, content_end, state, depth + 1);
        }
}
fn svgCollect(ctx: *SvgCtx) void {
    var pos: usize = 0;
    while (svgNextTag(ctx.data, ctx.len, pos, ctx.len)) |tag| {
        pos = tag.content_start;
        if (tag.is_close) continue;
        var attr_buf = SvgAttrs{};
        defer attr_buf.deinit();
        _ = svgParseAttrs(ctx.data + tag.tag_start, tag.content_start - tag.tag_start, &attr_buf);
        const attrs = attr_buf.slice();
        if (svgGetAttr(attrs, "id")) |id_attr| {
            const matching = svgFindMatchingCtx(ctx, tag, ctx.len);
            if (!ctx.ids.append(.{ .id_ptr = id_attr.val, .id_len = id_attr.vlen, .start = tag.tag_start, .end = matching[1] })) ctx.oom = true;
        }
        if (svgSliceEq(tag.name, tag.nlen, "linearGradient") or svgSliceEq(tag.name, tag.nlen, "radialGradient")) {
            var grad = SvgGradient{};
            grad.radial = svgSliceEq(tag.name, tag.nlen, "radialGradient");
            if (svgGetAttr(attrs, "id")) |id_attr| {
                grad.id_ptr = id_attr.val;
                grad.id_len = id_attr.vlen;
            } else continue;
            if (svgGetAttr(attrs, "gradientUnits")) |gu| {
                grad.bbox_units = !svgSliceEq(gu.val, gu.vlen, "userSpaceOnUse");
            }
            if (svgGetAttr(attrs, "gradientTransform")) |gt| {
                grad.mat = svgParseTransform(gt.val, gt.vlen);
            }
            if (svgGetAttr(attrs, "spreadMethod")) |sm| {
                if (svgSliceEq(sm.val, sm.vlen, "repeat")) grad.spread = 1 else if (svgSliceEq(sm.val, sm.vlen, "reflect")) grad.spread = 2;
            }
            const parse_grad_num = struct {
                fn f(at: []const SvgAttr, nm: []const u8, default: f64) f64 {
                    const v = svgGetAttr(at, nm) orelse return default;
                    var p: usize = 0;
                    const num = svgParseNum(v.val, v.vlen, &p) orelse return default;
                    if (p < v.vlen and v.val[p] == '%') return num / 100.0;
                    return num;
                }
            }.f;
            if (grad.radial) {
                grad.x1 = parse_grad_num(attrs, "cx", 0.5);
                grad.y1 = parse_grad_num(attrs, "cy", 0.5);
                grad.x2 = grad.x1;
                grad.y2 = grad.y1;
                grad.r = parse_grad_num(attrs, "r", 0.5);
            } else {
                grad.x1 = parse_grad_num(attrs, "x1", 0);
                grad.y1 = parse_grad_num(attrs, "y1", 0);
                grad.x2 = parse_grad_num(attrs, "x2", 1);
                grad.y2 = parse_grad_num(attrs, "y2", 0);
            }
            const matching = svgFindMatchingCtx(ctx, tag, ctx.len);
            var spos = tag.content_start;
            while (svgNextTag(ctx.data, ctx.len, spos, matching[0])) |stag| {
                spos = stag.content_start;
                if (stag.is_close or !svgSliceEq(stag.name, stag.nlen, "stop")) continue;
                var sattr_buf = SvgAttrs{};
                defer sattr_buf.deinit();
                _ = svgParseAttrs(ctx.data + stag.tag_start, stag.content_start - stag.tag_start, &sattr_buf);
                const sattrs = sattr_buf.slice();
                var stop = SvgStop{};
                stop.off = parse_grad_num(sattrs, "offset", 0);
                stop.off = @max(0, @min(1, stop.off));
                var stop_color: [4]f32 = .{ 0, 0, 0, 1 };
                var stop_opacity: f64 = 1;
                if (svgGetAttr(sattrs, "stop-color")) |sc| {
                    if (svgParseColor(sc.val, sc.vlen, stop_color)) |col| stop_color = col;
                }
                if (svgGetAttr(sattrs, "stop-opacity")) |so| {
                    var p: usize = 0;
                    if (svgParseNum(so.val, so.vlen, &p)) |num| stop_opacity = num;
                }
                if (svgGetAttr(sattrs, "style")) |style_attr| {
                    var i: usize = 0;
                    while (i < style_attr.vlen) {
                        var j = i;
                        while (j < style_attr.vlen and style_attr.val[j] != ';') j += 1;
                        var colon: ?usize = null;
                        for (i..j) |k| {
                            if (style_attr.val[k] == ':') {
                                colon = k;
                                break;
                            }
                        }
                        if (colon) |ci| {
                            const ptr = svgTrim(style_attr.val + i, ci - i);
                            const prop = style_attr.val + i + ptr[0];
                            const plen = ptr[1] - ptr[0];
                            if (svgSliceEqCi(prop, plen, "stop-color")) {
                                if (svgParseColor(style_attr.val + ci + 1, j - ci - 1, stop_color)) |col| stop_color = col;
                            } else if (svgSliceEqCi(prop, plen, "stop-opacity")) {
                                var p: usize = 0;
                                if (svgParseNum(style_attr.val + ci + 1, j - ci - 1, &p)) |num| stop_opacity = num;
                            }
                        }
                        i = j + 1;
                    }
                }
                stop_color[3] = @floatCast(@as(f64, stop_color[3]) * @max(0, @min(1, stop_opacity)));
                if (grad.stops.len > 0 and stop.off < grad.stops.ptr.?[grad.stops.len - 1].off) {
                    stop.off = grad.stops.ptr.?[grad.stops.len - 1].off;
                }
                stop.color = stop_color;
                if (!grad.stops.append(stop)) ctx.oom = true;
            }
            if (grad.stops.len == 0) {
                const href = svgGetAttr(attrs, "href") orelse svgGetAttr(attrs, "xlink:href");
                if (href) |hr| {
                    const tr = svgTrim(hr.val, hr.vlen);
                    const hv = hr.val + tr[0];
                    const hn = tr[1] - tr[0];
                    if (hn > 1 and hv[0] == '#') {
                        const gi = svgFindGradient(ctx, hv + 1, hn - 1);
                        if (gi >= 0) {
                            const src_stops = &ctx.grads.ptr.?[@intCast(gi)].stops;
                            for (0..src_stops.len) |si2| {
                                if (!grad.stops.append(src_stops.ptr.?[si2])) ctx.oom = true;
                            }
                        }
                    }
                }
            }
            if (!ctx.grads.append(grad)) {
                grad.stops.deinit();
                ctx.oom = true;
            }
        } else if (svgSliceEq(tag.name, tag.nlen, "pattern")) {
            {
                if (svgGetAttr(attrs, "id")) |id_attr| {
                    var pat = SvgPattern{};
                    pat.id_ptr = id_attr.val;
                    pat.id_len = id_attr.vlen;
                    const parse_pct = struct {
                        fn f(at: []const SvgAttr, nm: []const u8, default: f64) f64 {
                            const v = svgGetAttr(at, nm) orelse return default;
                            var p: usize = 0;
                            const num = svgParseNum(v.val, v.vlen, &p) orelse return default;
                            if (p < v.vlen and v.val[p] == '%') return num / 100.0;
                            return num;
                        }
                    }.f;
                    pat.x = parse_pct(attrs, "x", 0);
                    pat.y = parse_pct(attrs, "y", 0);
                    pat.w = parse_pct(attrs, "width", 0);
                    pat.h = parse_pct(attrs, "height", 0);
                    if (svgGetAttr(attrs, "patternUnits")) |pu| {
                        pat.bbox_units = !svgSliceEq(pu.val, pu.vlen, "userSpaceOnUse");
                    }
                    if (svgGetAttr(attrs, "patternTransform")) |pt| {
                        pat.mat = svgParseTransform(pt.val, pt.vlen);
                    }
                    if (svgGetAttr(attrs, "viewBox")) |vb| {
                        var p: usize = 0;
                        var got: usize = 0;
                        while (got < 4) {
                            pat.vb[got] = svgParseNum(vb.val, vb.vlen, &p) orelse break;
                            got += 1;
                        }
                        pat.has_vb = got == 4 and pat.vb[2] > 0 and pat.vb[3] > 0;
                    }
                    const matching = svgFindMatchingCtx(ctx, tag, ctx.len);
                    pat.content_start = tag.content_start;
                    pat.content_end = matching[0];
                    const href = svgGetAttr(attrs, "href") orelse svgGetAttr(attrs, "xlink:href");
                    if (href) |hr| {
                        const tr = svgTrim(hr.val, hr.vlen);
                        const hv = hr.val + tr[0];
                        const hn = tr[1] - tr[0];
                        if (hn > 1 and hv[0] == '#') {
                            const pi = svgFindPattern(ctx, hv + 1, hn - 1);
                            if (pi >= 0) {
                                const src_pat = ctx.patterns.ptr.?[@intCast(pi)];
                                if (pat.w == 0) pat.w = src_pat.w;
                                if (pat.h == 0) pat.h = src_pat.h;
                                if (!pat.has_vb and src_pat.has_vb) {
                                    pat.has_vb = true;
                                    pat.vb = src_pat.vb;
                                }
                                if (pat.content_end <= pat.content_start) {
                                    pat.content_start = src_pat.content_start;
                                    pat.content_end = src_pat.content_end;
                                }
                            }
                        }
                    }
                    if (!ctx.patterns.append(pat)) ctx.oom = true;
                }
            }
        } else if (svgSliceEq(tag.name, tag.nlen, "style")) {
            const matching = svgFindMatchingCtx(ctx, tag, ctx.len);
            const text = ctx.data + tag.content_start;
            const tlen = matching[0] - tag.content_start;
            var i: usize = 0;
            while (i < tlen) {
                while (i < tlen and text[i] != '{') i += 1;
                if (i >= tlen) break;
                const brace = i;
                var j = i + 1;
                while (j < tlen and text[j] != '}') j += 1;
                if (j >= tlen) break;
                var sel_start: usize = 0;
                var k: usize = brace;
                while (k > 0 and text[k - 1] != '}' and text[k - 1] != '{') k -= 1;
                sel_start = k;
                var part_start = sel_start;
                var q = sel_start;
                while (q <= brace) : (q += 1) {
                    if (q == brace or text[q] == ',') {
                        const tr = svgTrim(text + part_start, q - part_start);
                        const sel = text + part_start + tr[0];
                        const slen = tr[1] - tr[0];
                        if (slen > 0) {
                            var complex = false;
                            for (0..slen) |ci| {
                                const ch = sel[ci];
                                if (ch == ' ' or ch == '>' or ch == '+' or ch == '~' or ch == ':' or ch == '[' or ch == '*') complex = true;
                            }
                            if (!complex) {
                                const rule_kind: u8 = if (sel[0] == '.') 2 else if (sel[0] == '#') 1 else 0;
                                const rule_name = if (rule_kind == 0) sel else sel + 1;
                                const rule_nlen = if (rule_kind == 0) slen else slen - 1;
                                if (!ctx.rules.append(.{ .kind = rule_kind, .name = rule_name, .nlen = rule_nlen, .decl = text + brace + 1, .dlen = j - brace - 1 })) ctx.oom = true;
                            }
                        }
                        part_start = q + 1;
                    }
                }
                i = j + 1;
            }
        }
    }
}
fn svgRootInfo(data: [*]const u8, len: usize, out_w: *usize, out_h: *usize, out_vb: *[4]f64, out_has_vb: *bool, out_root: *SvgTag) bool {
    const start = svgTagOffset(data, len) orelse return false;
    const tag = svgNextTag(data, len, start, len) orelse return false;
    out_root.* = tag;
    var attr_buf = SvgAttrs{};
    defer attr_buf.deinit();
    _ = svgParseAttrs(data + tag.tag_start, tag.content_start - tag.tag_start, &attr_buf);
    const attrs = attr_buf.slice();
    var vb = [4]f64{ 0, 0, 0, 0 };
    var has_vb = false;
    if (svgGetAttr(attrs, "viewBox")) |vb_attr| {
        var p: usize = 0;
        var got: usize = 0;
        while (got < 4) {
            vb[got] = svgParseNum(vb_attr.val, vb_attr.vlen, &p) orelse break;
            got += 1;
        }
        has_vb = got == 4 and vb[2] > 0 and vb[3] > 0 and vb[0] > -1e18 and vb[0] < 1e18 and vb[1] > -1e18 and vb[1] < 1e18 and vb[2] < 1e18 and vb[3] < 1e18;
    }
    out_vb.* = vb;
    out_has_vb.* = has_vb;
    var w: f64 = 0;
    var h: f64 = 0;
    if (svgGetAttr(attrs, "width")) |wa| {
        var p: usize = 0;
        if (svgParseNum(wa.val, wa.vlen, &p)) |_| {
            if (!(p < wa.vlen and wa.val[p] == '%')) w = svgNumAttr(attrs, "width", 0);
        }
    }
    if (svgGetAttr(attrs, "height")) |ha| {
        var p: usize = 0;
        if (svgParseNum(ha.val, ha.vlen, &p)) |_| {
            if (!(p < ha.vlen and ha.val[p] == '%')) h = svgNumAttr(attrs, "height", 0);
        }
    }
    if (w <= 0 and h <= 0) {
        if (has_vb) {
            w = vb[2];
            h = vb[3];
        } else {
            w = 300;
            h = 150;
        }
    } else if (w <= 0) {
        w = if (has_vb) h * vb[2] / vb[3] else 300;
    } else if (h <= 0) {
        h = if (has_vb) w * vb[3] / vb[2] else 150;
    }
    const cap_dim: f64 = @floatFromInt(MAX_DIM + 1);
    out_w.* = @intFromFloat(if (w >= 1) @min(cap_dim, @round(w)) else if (w > 0) 1 else cap_dim);
    out_h.* = @intFromFloat(if (h >= 1) @min(cap_dim, @round(h)) else if (h > 0) 1 else cap_dim);
    return true;
}
fn decodeSvg(data: [*]const u8, len: usize, out: *Image) c_int {
    return decodeSvgSized(data, len, out, 0, 0);
}
fn decodeSvgSized(data: [*]const u8, len: usize, out: *Image, max_w: usize, max_h: usize) c_int {
    var w: usize = 0;
    var h: usize = 0;
    var vb: [4]f64 = @splat(0);
    var has_vb = false;
    var root: SvgTag = undefined;
    if (!svgRootInfo(data, len, &w, &h, &vb, &has_vb, &root)) return ERR_PARSE;
    if (!validDims(w, h)) return ERR_INVALID;
    if (max_w > 0 and w > max_w) {
        h = @max(1, h * max_w / w);
        w = max_w;
    }
    if (max_h > 0 and h > max_h) {
        w = @max(1, w * max_h / h);
        h = max_h;
    }
    const pixels = singleFrameImage(out, 12, w, h) orelse return ERR_OOM;
    const ss: usize = if (w * h <= 262144) 4 else if (w * h <= 1048576) 2 else 1;
    const sw = w * ss;
    const sh = h * ss;
    const buf_raw = allocZero(sw * sh * 4 * 4) orelse {
        imageFreeRaw(out);
        return ERR_OOM;
    };
    defer freePtr(buf_raw);
    const buf: [*]f32 = @ptrCast(@alignCast(buf_raw));
    svg_attr_oom = false;
    var ctx = SvgCtx{ .data = data, .len = len, .w = w, .h = h, .ss = ss, .buf = buf };
    defer {
        for (0..ctx.grads.len) |gi| ctx.grads.ptr.?[gi].stops.deinit();
        ctx.grads.deinit();
    }
    defer ctx.patterns.deinit();
    defer ctx.rules.deinit();
    defer ctx.ids.deinit();
    defer freePtr(ctx.grad_index);
    defer freePtr(ctx.pat_index);
    defer freePtr(ctx.id_index);
    svgCollect(&ctx);
    if (svg_attr_oom) ctx.oom = true;
    svgBuildIndexes(&ctx);
    if (ctx.oom) {
        imageFreeRaw(out);
        return ERR_OOM;
    }
    var state = SvgState{};
    var attr_buf = SvgAttrs{};
    defer attr_buf.deinit();
    _ = svgParseAttrs(data + root.tag_start, root.content_start - root.tag_start, &attr_buf);
    const attrs = attr_buf.slice();
    state = svgApplyState(&ctx, state, root.name, root.nlen, attrs);
    if (has_vb) {
        var preserve_none = false;
        var slice = false;
        var align_x: f64 = 0.5;
        var align_y: f64 = 0.5;
        if (svgGetAttr(attrs, "preserveAspectRatio")) |par| {
            var pos: usize = 0;
            while (pos < par.vlen) {
                while (pos < par.vlen and (par.val[pos] == ' ' or par.val[pos] == '\t')) pos += 1;
                const ts = pos;
                while (pos < par.vlen and par.val[pos] != ' ' and par.val[pos] != '\t') pos += 1;
                const tok = par.val + ts;
                const tlen = pos - ts;
                if (svgSliceEq(tok, tlen, "none")) preserve_none = true;
                if (svgSliceEq(tok, tlen, "slice")) slice = true;
                if (tlen >= 8 and svgSliceEq(tok, 4, "xMin")) align_x = 0;
                if (tlen >= 8 and svgSliceEq(tok, 4, "xMax")) align_x = 1;
                if (tlen >= 8 and svgSliceEq(tok + 4, 4, "YMin")) align_y = 0;
                if (tlen >= 8 and svgSliceEq(tok + 4, 4, "YMax")) align_y = 1;
            }
        }
        const wf: f64 = @floatFromInt(w);
        const hf: f64 = @floatFromInt(h);
        if (preserve_none) {
            const sx = wf / vb[2];
            const sy = hf / vb[3];
            state.mat = state.mat.mul(.{ .a = sx, .d = sy, .e = -vb[0] * sx, .f = -vb[1] * sy });
        } else {
            const sc = if (slice) @max(wf / vb[2], hf / vb[3]) else @min(wf / vb[2], hf / vb[3]);
            const tx = (wf - vb[2] * sc) * align_x - vb[0] * sc;
            const ty = (hf - vb[3] * sc) * align_y - vb[1] * sc;
            state.mat = state.mat.mul(.{ .a = sc, .d = sc, .e = tx, .f = ty });
        }
    }
    const matching = svgFindMatching(data, len, root, len);
    svgWalk(&ctx, root.content_start, matching[0], state, 0);
    if (svg_attr_oom) ctx.oom = true;
    if (ctx.oom) {
        imageFreeRaw(out);
        return ERR_OOM;
    }
    const ssf: f32 = @floatFromInt(ss * ss);
    for (0..h) |y| {
        for (0..w) |x| {
            var acc: [4]f32 = @splat(0);
            for (0..ss) |dy| {
                for (0..ss) |dx| {
                    const idx = ((y * ss + dy) * sw + x * ss + dx) * 4;
                    for (0..4) |ch| acc[ch] += buf[idx + ch];
                }
            }
            const dp = pixels + (y * w + x) * 4;
            const alpha = acc[3] / ssf;
            if (alpha <= 0) {
                dp[0] = 0;
                dp[1] = 0;
                dp[2] = 0;
                dp[3] = 0;
            } else {
                for (0..3) |ch| {
                    const v = (acc[ch] / ssf) / alpha;
                    dp[ch] = clampByteF(@max(0, @min(1, v)) * 255);
                }
                dp[3] = clampByteF(alpha * 255);
            }
        }
    }
    return OK;
}


const AvifItem = struct {
    id: u32 = 0,
    extent_off: usize = 0,
    extent_len: usize = 0,
    construction: u16 = 0,
    is_grid: bool = false,
    is_alpha: bool = false,
    extent_bad: bool = false,
};
const AvifInfo = struct {
    w: usize = 0,
    h: usize = 0,
    primary_id: u32 = 0,
    items: svgVec(AvifItem) = .{},
    items_oom: bool = false,
    av1c_profile: u8 = 0,
    av1c_level: u8 = 0,
    av1c_tier: u8 = 0,
    av1c_bitdepth: u8 = 8,
    av1c_chroma_x: u8 = 0,
    av1c_chroma_y: u8 = 0,
    av1c_mono: bool = false,
    has_av1c: bool = false,
    colr_primaries: u16 = 2,
    colr_transfer: u16 = 2,
    colr_matrix: u16 = 2,
    colr_full_range: bool = false,
    has_nclx: bool = false,
    icc_off: usize = 0,
    icc_len: usize = 0,
    seq_header: bool = false,
    frame_obu: bool = false,
    alpha_item: bool = false,
    grid_item: bool = false,
    overflow_item: AvifItem = .{},
    items_truncated: bool = false,
    iref_version: u8 = 0,
    item_index: ?[*]i32 = null,
    item_index_mask: usize = 0,
};
fn avifItemIndexGrow(info: *AvifInfo) bool {
    const want = if (info.item_index == null) 64 else (info.item_index_mask + 1) * 2;
    if (want > 4194304) return false;
    const raw = allocBytes(want * 4) orelse return false;
    const table: [*]i32 = @ptrCast(@alignCast(raw));
    for (0..want) |i| table[i] = -1;
    const mask = want - 1;
    for (0..info.items.len) |i| {
        var slot = (info.items.ptr.?[i].id *% 2654435761) >> 16 & @as(u32, @intCast(mask));
        while (table[slot] >= 0) slot = (slot + 1) & @as(u32, @intCast(mask));
        table[slot] = @intCast(i);
    }
    freePtr(info.item_index);
    info.item_index = table;
    info.item_index_mask = mask;
    return true;
}
fn avifFindItem(info: *AvifInfo, id: u32) *AvifItem {
    if (info.item_index == null and info.items.len >= 32) _ = avifItemIndexGrow(info);
    if (info.item_index) |table| {
        const mask: u32 = @intCast(info.item_index_mask);
        var slot = (id *% 2654435761) >> 16 & mask;
        while (table[slot] >= 0) {
            const idx: usize = @intCast(table[slot]);
            if (info.items.ptr.?[idx].id == id) return &info.items.ptr.?[idx];
            slot = (slot + 1) & mask;
        }
        if (info.items.len * 2 >= info.item_index_mask + 1) {
            if (avifItemIndexGrow(info)) return avifFindItem(info, id);
        }
    } else {
        for (0..info.items.len) |i| {
            if (info.items.ptr.?[i].id == id) return &info.items.ptr.?[i];
        }
    }
    if (info.items.len > 0x7fffffff or !info.items.append(.{ .id = id })) {
        info.items_truncated = true;
        info.items_oom = true;
        info.overflow_item = .{ .id = id };
        return &info.overflow_item;
    }
    const idx = info.items.len - 1;
    if (info.item_index != null and info.items.len >= info.item_index_mask + 1) {
        freePtr(info.item_index);
        info.item_index = null;
        info.item_index_mask = 0;
    }
    if (info.item_index) |table| {
        const mask: u32 = @intCast(info.item_index_mask);
        var slot = (id *% 2654435761) >> 16 & mask;
        while (table[slot] >= 0) slot = (slot + 1) & mask;
        table[slot] = @intCast(idx);
    }
    return &info.items.ptr.?[idx];
}
fn avifInfoDeinit(info: *AvifInfo) void {
    info.items.deinit();
    freePtr(info.item_index);
    info.item_index = null;
    info.item_index_mask = 0;
}
fn avifLeb128(data: [*]const u8, len: usize, pos: usize, value: *u64) usize {
    var v: u64 = 0;
    var i: usize = 0;
    while (i < 8 and pos + i < len) : (i += 1) {
        const byte = data[pos + i];
        v |= @as(u64, byte & 0x7f) << @intCast(i * 7);
        if ((byte & 0x80) == 0) {
            value.* = v;
            return i + 1;
        }
    }
    return 0;
}
fn avifWalkBoxes(info: *AvifInfo, data: [*]const u8, start: usize, end: usize, depth: usize, total_len: usize) void {
    if (depth > 8) return;
    var pos = start;
    while (pos + 8 <= end) {
        var box_size: usize = rd32be(data + pos);
        const box_type = data + pos + 4;
        var header: usize = 8;
        if (box_size == 1) {
            if (pos + 16 > end) return;
            const hi: u64 = rd32be(data + pos + 8);
            const lo: u64 = rd32be(data + pos + 12);
            const full = (hi << 32) | lo;
            if (full > end - pos) return;
            box_size = @intCast(full);
            header = 16;
        } else if (box_size == 0) {
            box_size = end - pos;
        }
        if (box_size < header or pos + box_size > end) return;
        const content = pos + header;
        const content_len = box_size - header;
        if (memEq(box_type, "meta")) {
            if (content_len >= 4) avifWalkBoxes(info, data, content + 4, pos + box_size, depth + 1, total_len);
        } else if (memEq(box_type, "iprp") or memEq(box_type, "ipco") or memEq(box_type, "moov") or memEq(box_type, "trak") or memEq(box_type, "mdia") or memEq(box_type, "minf") or memEq(box_type, "stbl")) {
            avifWalkBoxes(info, data, content, pos + box_size, depth + 1, total_len);
        } else if (memEq(box_type, "ispe")) {
            if (content_len >= 12 and info.w == 0) {
                info.w = rd32be(data + content + 4);
                info.h = rd32be(data + content + 8);
            }
        } else if (memEq(box_type, "av1C")) {
            if (content_len >= 4) {
                info.has_av1c = true;
                const b1 = data[content + 1];
                const b2 = data[content + 2];
                const b3 = data[content + 3];
                info.av1c_profile = b1 >> 5;
                info.av1c_level = b1 & 0x1f;
                info.av1c_tier = b2 >> 7;
                info.av1c_bitdepth = if ((b2 & 0x40) != 0) (if ((b2 & 0x20) != 0) 12 else 10) else 8;
                info.av1c_mono = (b2 & 0x10) != 0;
                info.av1c_chroma_x = (b2 >> 3) & 1;
                info.av1c_chroma_y = (b2 >> 2) & 1;
                _ = b3;
            }
        } else if (memEq(box_type, "colr")) {
            if (content_len >= 4 and memEq(data + content, "nclx") and content_len >= 11) {
                info.has_nclx = true;
                info.colr_primaries = rd16be(data + content + 4);
                info.colr_transfer = rd16be(data + content + 6);
                info.colr_matrix = rd16be(data + content + 8);
                info.colr_full_range = (data[content + 10] & 0x80) != 0;
            } else if (content_len >= 4 and (memEq(data + content, "prof") or memEq(data + content, "rICC"))) {
                info.icc_off = content + 4;
                info.icc_len = content_len - 4;
            }
        } else if (memEq(box_type, "pitm")) {
            if (content_len >= 6) {
                const version = data[content];
                info.primary_id = if (version == 0) rd16be(data + content + 4) else if (content_len >= 8) rd32be(data + content + 4) else 0;
            }
        } else if (memEq(box_type, "iloc")) {
            avifParseIloc(info, data, content, content_len, total_len);
        } else if (memEq(box_type, "iinf")) {
            if (content_len >= 4) {
                const version = data[content];
                const entry_header: usize = if (version == 0) 6 else 8;
                if (content_len >= entry_header) avifWalkBoxes(info, data, content + entry_header, pos + box_size, depth + 1, total_len);
            }
        } else if (memEq(box_type, "infe")) {
            if (content_len >= 12) {
                const version = data[content];
                if (version >= 2) {
                    const item_id: u32 = if (version == 2) rd16be(data + content + 4) else rd32be(data + content + 4);
                    const type_off: usize = if (version == 2) content + 8 else content + 10;
                    if (type_off + 4 <= pos + box_size) {
                        const item = avifFindItem(info, item_id);
                        if (memEq(data + type_off, "grid")) {
                            item.is_grid = true;
                            info.grid_item = true;
                        }
                    }
                }
            }
        } else if (memEq(box_type, "iref")) {
            if (content_len >= 4) {
                const saved_version = info.iref_version;
                info.iref_version = data[content];
                avifWalkBoxes(info, data, content + 4, pos + box_size, depth + 1, total_len);
                info.iref_version = saved_version;
            }
        } else if (memEq(box_type, "auxl") or memEq(box_type, "dimg")) {
            const id_size: usize = if (info.iref_version == 0) 2 else 4;
            if (content_len >= id_size + 2) {
                const from_id: u32 = if (id_size == 2) rd16be(data + content) else rd32be(data + content);
                const item = avifFindItem(info, from_id);
                if (memEq(box_type, "auxl")) {
                    item.is_alpha = true;
                    info.alpha_item = true;
                } else {
                    item.is_grid = true;
                    info.grid_item = true;
                }
            }
        }
        pos += box_size;
    }
}
fn avifReadUint(data: [*]const u8, pos: *usize, size: usize, end: usize) u64 {
    var v: u64 = 0;
    for (0..size) |_| {
        if (pos.* >= end) return v;
        v = (v << 8) | data[pos.*];
        pos.* += 1;
    }
    return v;
}
fn avifParseIloc(info: *AvifInfo, data: [*]const u8, content: usize, content_len: usize, total_len: usize) void {
    if (content_len < 6) return;
    const version = data[content];
    var pos = content + 4;
    const end = content + content_len;
    if (pos + 2 > end) return;
    const sizes = data[pos];
    const offset_size: usize = sizes >> 4;
    const length_size: usize = sizes & 15;
    pos += 1;
    if (pos >= end) return;
    const sizes2 = data[pos];
    const base_offset_size: usize = sizes2 >> 4;
    const index_size: usize = if (version == 1 or version == 2) sizes2 & 15 else 0;
    if (offset_size > 8 or length_size > 8 or base_offset_size > 8 or index_size > 8) {
        info.items_truncated = true;
        return;
    }
    pos += 1;
    var item_count: usize = 0;
    if (version < 2) {
        if (pos + 2 > end) return;
        item_count = rd16be(data + pos);
        pos += 2;
    } else {
        if (pos + 4 > end) return;
        item_count = rd32be(data + pos);
        pos += 4;
    }
    for (0..item_count) |_| {
        var item_id: u32 = 0;
        if (version < 2) {
            if (pos + 2 > end) return;
            item_id = rd16be(data + pos);
            pos += 2;
        } else {
            if (pos + 4 > end) return;
            item_id = rd32be(data + pos);
            pos += 4;
        }
        var construction: u16 = 0;
        if (version == 1 or version == 2) {
            if (pos + 2 > end) return;
            construction = rd16be(data + pos) & 0x0fff;
            pos += 2;
        }
        if (pos + 2 > end) return;
        pos += 2;
        if (base_offset_size > end - pos) return;
        const base_offset = avifReadUint(data, &pos, base_offset_size, end);
        if (pos + 2 > end) return;
        const extent_count: usize = rd16be(data + pos);
        pos += 2;
        const item = avifFindItem(info, item_id);
        item.construction = construction;
        if (extent_count == 0) item.extent_bad = true;
        for (0..extent_count) |ei| {
            if (index_size + offset_size + length_size > end - pos) {
                item.extent_bad = true;
                item.extent_off = 0;
                item.extent_len = 0;
                return;
            }
            if (version == 1 or version == 2) {
                _ = avifReadUint(data, &pos, index_size, end);
            }
            const extent_offset = avifReadUint(data, &pos, offset_size, end);
            const extent_length = avifReadUint(data, &pos, length_size, end);
            const abs_off = base_offset +% extent_offset;
            if (abs_off < base_offset or abs_off > total_len or extent_length > total_len - @as(usize, @intCast(@min(abs_off, @as(u64, @intCast(total_len)))))) {
                item.extent_bad = true;
                item.extent_off = 0;
                item.extent_len = 0;
                continue;
            }
            if (item.extent_bad) continue;
            if (ei == 0) {
                item.extent_off = @intCast(abs_off);
                item.extent_len = @intCast(extent_length);
            } else if (@as(u64, @intCast(item.extent_off + item.extent_len)) == abs_off) {
                item.extent_len += @intCast(extent_length);
            } else {
                item.extent_bad = true;
                item.extent_off = 0;
                item.extent_len = 0;
            }
        }
    }
}
fn avifParse(data: [*]const u8, len: usize, info: *AvifInfo) bool {
    info.* = AvifInfo{};
    if (len < 12 or !memEq(data + 4, "ftyp")) return false;
    avifWalkBoxes(info, data, 0, len, 0, len);
    if (info.w == 0 or info.h == 0) return false;
    var primary: ?*AvifItem = null;
    for (0..info.items.len) |i| {
        if (info.items.ptr.?[i].id == info.primary_id) primary = &info.items.ptr.?[i];
    }
    if (primary == null and info.primary_id == 0 and info.items.len > 0) primary = &info.items.ptr.?[0];
    if (primary) |item| {
        if (item.construction == 0 and item.extent_len > 0 and item.extent_off + item.extent_len <= len) {
            var pos = item.extent_off;
            const extent_end = item.extent_off + item.extent_len;
            var guard: usize = 0;
            while (pos < extent_end and guard < 256) : (guard += 1) {
                const header = data[pos];
                if ((header & 0x80) != 0) break;
                const obu_type = (header >> 3) & 0x0f;
                const has_ext = (header & 0x04) != 0;
                const has_size = (header & 0x02) != 0;
                pos += 1;
                if (has_ext) {
                    if (pos >= extent_end) break;
                    pos += 1;
                }
                var payload_len: u64 = extent_end - pos;
                if (has_size) {
                    var v: u64 = 0;
                    const used = avifLeb128(data, extent_end, pos, &v);
                    if (used == 0) break;
                    pos += used;
                    payload_len = v;
                }
                if (obu_type == 1) info.seq_header = true;
                if (obu_type == 3 or obu_type == 6) info.frame_obu = true;
                if (pos + payload_len > extent_end) break;
                pos += @intCast(payload_len);
            }
        }
    }
    return true;
}
const Av1Still = extern struct {
    width: c_int = 0,
    height: c_int = 0,
    bit_depth: c_int = 8,
    chroma_x: c_int = 1,
    chroma_y: c_int = 1,
    mono: c_int = 0,
    full_range: c_int = 0,
    matrix: c_int = 2,
    primaries: c_int = 2,
    transfer: c_int = 2,
    y: ?[*]u8 = null,
    u: ?[*]u8 = null,
    v: ?[*]u8 = null,
    alpha: ?[*]u8 = null,
    y_stride: c_int = 0,
    u_stride: c_int = 0,
    v_stride: c_int = 0,
    alpha_stride: c_int = 0,
};
const Av1DecodeFn = *const fn ([*]const u8, usize, *Av1Still) callconv(.c) c_int;
const Av1FreeFn = *const fn (*Av1Still) callconv(.c) void;
var av1_decode_still: ?Av1DecodeFn = null;
var av1_still_free: ?Av1FreeFn = null;
fn avifFindPrimary(info: *AvifInfo) ?*AvifItem {
    for (0..info.items.len) |i| {
        if (info.items.ptr.?[i].id == info.primary_id) return &info.items.ptr.?[i];
    }
    if (info.primary_id == 0 and info.items.len > 0) return &info.items.ptr.?[0];
    return null;
}
fn av1StillFree(still: *Av1Still) void {
    if (av1_still_free) |free_fn| free_fn(still);
}
fn decodeAvif(data: [*]const u8, len: usize, out: *Image, opts: DecodeOpts) c_int {
    var info = AvifInfo{};
    defer avifInfoDeinit(&info);
    if (!avifParse(data, len, &info)) return ERR_PARSE;
    if (info.items_oom) return ERR_OOM;
    if (!validDims(info.w, info.h)) return ERR_INVALID;
    const decode = av1_decode_still orelse return ERR_UNSUPPORTED;
    const primary = avifFindPrimary(&info) orelse return ERR_PARSE;
    if (primary.is_grid) return ERR_UNSUPPORTED;
    if (primary.extent_bad or primary.construction != 0 or primary.extent_len == 0 or primary.extent_off + primary.extent_len > len) return ERR_UNSUPPORTED;
    var still = Av1Still{};
    if (decode(data + primary.extent_off, primary.extent_len, &still) != 0) return ERR_UNSUPPORTED;
    defer av1StillFree(&still);
    if (still.bit_depth != 8 or still.width <= 0 or still.height <= 0) return ERR_UNSUPPORTED;
    const w: usize = @intCast(still.width);
    const h: usize = @intCast(still.height);
    if (!validDims(w, h)) return ERR_INVALID;
    const y_plane = still.y orelse return ERR_PARSE;
    const mono = still.mono != 0;
    const u_plane: ?[*]u8 = if (mono) null else still.u;
    const v_plane: ?[*]u8 = if (mono) null else still.v;
    if (!mono and (u_plane == null or v_plane == null)) return ERR_PARSE;
    if (still.y_stride < 0 or (still.y_stride > 0 and @as(usize, @intCast(still.y_stride)) < w)) return ERR_PARSE;
    if (still.alpha != null and (still.alpha_stride < 0 or (still.alpha_stride > 0 and @as(usize, @intCast(still.alpha_stride)) < w))) return ERR_PARSE;
    if (!mono) {
        const chroma_w = (w + (if (still.chroma_x != 0) @as(usize, 1) else 0)) >> (if (still.chroma_x != 0) @as(u6, 1) else 0);
        if (still.u_stride < 0 or (still.u_stride > 0 and @as(usize, @intCast(still.u_stride)) < chroma_w)) return ERR_PARSE;
        if (still.v_stride < 0 or (still.v_stride > 0 and @as(usize, @intCast(still.v_stride)) < chroma_w)) return ERR_PARSE;
    }
    const matrix: c_int = if (still.matrix != 2) still.matrix else @intCast(info.colr_matrix);
    const full_range = still.full_range != 0 or info.colr_full_range;
    var kr: f64 = 0.299;
    var kb: f64 = 0.114;
    switch (matrix) {
        0 => {},
        1 => {
            kr = 0.2126;
            kb = 0.0722;
        },
        4 => {
            kr = 0.30;
            kb = 0.11;
        },
        5, 6 => {},
        7 => {
            kr = 0.212;
            kb = 0.087;
        },
        9 => {
            kr = 0.2627;
            kb = 0.0593;
        },
        else => return ERR_UNSUPPORTED,
    }
    var alpha_still = Av1Still{};
    var have_alpha_still = false;
    defer if (have_alpha_still) av1StillFree(&alpha_still);
    if (still.alpha == null and info.alpha_item) {
        for (0..info.items.len) |i| {
            const item = &info.items.ptr.?[i];
            if (item.is_alpha and !item.extent_bad and item.construction == 0 and item.extent_len > 0 and item.extent_off + item.extent_len <= len) {
                if (decode(data + item.extent_off, item.extent_len, &alpha_still) == 0 and alpha_still.y != null and alpha_still.bit_depth == 8 and alpha_still.width == still.width and alpha_still.height == still.height and alpha_still.y_stride >= 0 and (alpha_still.y_stride == 0 or @as(usize, @intCast(alpha_still.y_stride)) >= @as(usize, @intCast(alpha_still.width)))) {
                    have_alpha_still = true;
                } else if (alpha_still.y != null or alpha_still.u != null or alpha_still.v != null or alpha_still.alpha != null) {
                    av1StillFree(&alpha_still);
                    alpha_still = Av1Still{};
                }
                break;
            }
        }
    }
    const dims = scaledDims(w, h, opts);
    const rgba = singleFrameImage(out, 11, dims[0], dims[1]) orelse return ERR_OOM;
    const avif_scaled = dims[0] < w or dims[1] < h;
    var avif_box: ?BoxDown = null;
    defer if (avif_box) |*b| b.deinit();
    var avif_row: ?[*]u8 = null;
    defer freePtr(avif_row);
    if (avif_scaled) {
        avif_box = BoxDown.init(w, h, dims[0], dims[1], rgba) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
        avif_row = allocBytes(w * 4) orelse {
            imageFreeRaw(out);
            return ERR_OOM;
        };
    }
    var avif_xf = ColorXform{};
    if (info.icc_len > 0 and info.icc_off + info.icc_len <= len) {
        _ = colorFromIcc(&avif_xf, data + info.icc_off, info.icc_len);
    } else {
        const primaries: c_int = if (still.primaries != 2) still.primaries else @intCast(info.colr_primaries);
        const transfer: c_int = if (still.transfer != 2) still.transfer else @intCast(info.colr_transfer);
        if (primaries >= 0 and primaries <= 255 and transfer >= 0 and transfer <= 255 and !(primaries == 1 and transfer == 13)) {
            _ = colorFromCicp(&avif_xf, @intCast(primaries), @intCast(transfer), 0);
        }
    }
    const y_stride: usize = if (still.y_stride > 0) @intCast(still.y_stride) else w;
    const packed_chroma_w = (w + (if (still.chroma_x != 0) @as(usize, 1) else 0)) >> (if (still.chroma_x != 0) @as(u6, 1) else 0);
    const u_stride: usize = if (still.u_stride > 0) @intCast(still.u_stride) else packed_chroma_w;
    const v_stride: usize = if (still.v_stride > 0) @intCast(still.v_stride) else packed_chroma_w;
    const a_stride: usize = if (still.alpha_stride > 0) @intCast(still.alpha_stride) else w;
    const aa_stride: usize = if (alpha_still.y_stride > 0) @intCast(alpha_still.y_stride) else w;
    const cx_shift: u6 = if (still.chroma_x != 0) 1 else 0;
    const cy_shift: u6 = if (still.chroma_y != 0) 1 else 0;
    const kg = 1.0 - kr - kb;
    for (0..h) |yy| {
        for (0..w) |xx| {
            const yv: f64 = @floatFromInt(y_plane[yy * y_stride + xx]);
            var r: f64 = yv;
            var g: f64 = yv;
            var b: f64 = yv;
            if (!mono) {
                const cx = xx >> cx_shift;
                const cy = yy >> cy_shift;
                const uv: f64 = @floatFromInt(u_plane.?[cy * u_stride + cx]);
                const vv: f64 = @floatFromInt(v_plane.?[cy * v_stride + cx]);
                if (matrix == 0) {
                    g = yv;
                    b = uv;
                    r = vv;
                } else {
                    const yn = if (full_range) yv / 255.0 else (yv - 16.0) / 219.0;
                    const un = if (full_range) (uv - 128.0) / 255.0 else (uv - 128.0) / 224.0;
                    const vn = if (full_range) (vv - 128.0) / 255.0 else (vv - 128.0) / 224.0;
                    r = (yn + vn * 2.0 * (1.0 - kr)) * 255.0;
                    b = (yn + un * 2.0 * (1.0 - kb)) * 255.0;
                    g = (yn - un * 2.0 * (1.0 - kb) * kb / kg - vn * 2.0 * (1.0 - kr) * kr / kg) * 255.0;
                }
            }
            var alpha: u8 = 255;
            if (still.alpha) |ap| {
                alpha = ap[yy * a_stride + xx];
            } else if (have_alpha_still) {
                if (xx < @as(usize, @intCast(@max(alpha_still.width, 0))) and yy < @as(usize, @intCast(@max(alpha_still.height, 0)))) {
                    alpha = alpha_still.y.?[yy * aa_stride + xx];
                }
            }
            const dp = if (avif_scaled) avif_row.? + xx * 4 else rgba + (yy * w + xx) * 4;
            dp[0] = clampByteF(r);
            dp[1] = clampByteF(g);
            dp[2] = clampByteF(b);
            dp[3] = alpha;
        }
        if (avif_scaled) {
            applyColorXformRow(avif_row.?, w, &avif_xf);
            avif_box.?.feedRow(yy, avif_row.?);
        } else {
            applyColorXformRow(rgba + yy * w * 4, w, &avif_xf);
        }
    }
    if (avif_scaled) avif_box.?.finish();
    return OK;
}

fn svgTagOffset(data: [*]const u8, len: usize) ?usize {
    var i: usize = 0;
    if (len >= 3 and data[0] == 0xef and data[1] == 0xbb and data[2] == 0xbf) i = 3;
    const limit = minUsize(len, 8192);
    while (i < limit) {
        while (i < limit and (data[i] == ' ' or data[i] == '\t' or data[i] == '\n' or data[i] == '\r')) i += 1;
        if (i + 4 <= limit and data[i] == '<' and (data[i + 1] == 's' or data[i + 1] == 'S') and (data[i + 2] == 'v' or data[i + 2] == 'V') and (data[i + 3] == 'g' or data[i + 3] == 'G')) return i;
        if (i + 2 <= limit and data[i] == '<' and (data[i + 1] == '?' or data[i + 1] == '!')) {
            while (i < limit and data[i] != '>') i += 1;
            if (i < limit) i += 1;
            continue;
        }
        return null;
    }
    return null;
}

fn svgAttrValue(tag: [*]const u8, tag_len: usize, name: []const u8) ?f64 {
    var i: usize = 0;
    while (i + name.len < tag_len) : (i += 1) {
        if (!memEq(tag + i, name)) continue;
        if (i > 0 and tag[i - 1] != ' ' and tag[i - 1] != '\t' and tag[i - 1] != '\n' and tag[i - 1] != '\r') continue;
        var j = i + name.len;
        while (j < tag_len and (tag[j] == ' ' or tag[j] == '\t')) j += 1;
        if (j >= tag_len or tag[j] != '=') continue;
        j += 1;
        while (j < tag_len and (tag[j] == ' ' or tag[j] == '\t' or tag[j] == '"' or tag[j] == '\'')) j += 1;
        if (j >= tag_len) return null;
        var value: f64 = 0;
        var digits: usize = 0;
        var frac: f64 = 0.1;
        var seen_dot = false;
        while (j < tag_len and ((tag[j] >= '0' and tag[j] <= '9') or tag[j] == '.')) {
            if (tag[j] == '.') {
                if (seen_dot) break;
                seen_dot = true;
            } else if (seen_dot) {
                value += @as(f64, @floatFromInt(tag[j] - '0')) * frac;
                frac *= 0.1;
                digits += 1;
            } else {
                value = value * 10 + @as(f64, @floatFromInt(tag[j] - '0'));
                digits += 1;
            }
            j += 1;
        }
        if (digits == 0) return null;
        if (j < tag_len and tag[j] == '%') return null;
        return value;
    }
    return null;
}

fn probeOrientation(fmt: c_int, data: [*]const u8, len: usize) usize {
    switch (fmt) {
        1 => {
            var pos: usize = 8;
            while (pos + 12 <= len) {
                const clen: usize = rd32be(data + pos);
                if (clen > len or pos + 12 + clen > len) break;
                if (memEq(data + pos + 4, "eXIf")) return exifOrientation(data + pos + 8, clen);
                if (memEq(data + pos + 4, "IDAT")) break;
                pos += 12 + clen;
            }
        },
        2 => {
            var pos: usize = 2;
            while (pos + 3 < len) {
                if (data[pos] != 0xff) break;
                var mp = pos;
                while (mp + 1 < len and data[mp + 1] == 0xff) mp += 1;
                if (mp + 1 >= len) break;
                const marker = data[mp + 1];
                pos = mp + 2;
                if (marker == 0xd9 or marker == 0xda) break;
                if (marker == 0x01 or (marker >= 0xd0 and marker <= 0xd8)) continue;
                if (pos + 2 > len) break;
                const seg_len: usize = rd16be(data + pos);
                if (seg_len < 2 or pos + seg_len > len) break;
                if (marker == 0xe1 and seg_len >= 8 and memEq(data + pos + 2, "Exif\x00\x00")) {
                    return exifOrientation(data + pos + 2, seg_len - 2);
                }
                pos += seg_len;
            }
        },
        7 => {
            var pos: usize = 12;
            while (pos + 8 <= len) {
                const chunk_size: usize = rd32le(data + pos + 4);
                if (pos + 8 + chunk_size > len) break;
                if (memEq(data + pos, "EXIF")) return exifOrientation(data + pos + 8, chunk_size);
                pos += 8 + chunk_size + (chunk_size & 1);
            }
        },
        10 => return exifOrientation(data, len),
        else => {},
    }
    return 1;
}

fn detectFormat(data: [*]const u8, len: usize) c_int {
    if (len >= 8 and data[0] == 137 and data[1] == 80 and data[2] == 78 and data[3] == 71) return 1;
    if (len >= 2 and data[0] == 0xff and data[1] == 0xd8) return 2;
    if (len >= 6 and memEq(data, "GIF8")) return 3;
    if (len >= 2 and data[0] == 'B' and data[1] == 'M') return 4;
    if (len >= 12 and memEq(data, "RIFF") and memEq(data + 8, "WEBP")) return 7;
    if (len >= 4 and ((data[0] == 'I' and data[1] == 'I' and data[2] == 42 and data[3] == 0) or (data[0] == 'M' and data[1] == 'M' and data[2] == 0 and data[3] == 42))) return 10;
    if (len >= 6 and data[0] == 0 and data[1] == 0 and (data[2] == 1 or data[2] == 2) and data[3] == 0) return 9;
    if (len >= 2 and data[0] == 'P') {
        if (data[1] == '6' or data[1] == '3') return 5;
        if (data[1] == '5' or data[1] == '2') return 6;
        if (data[1] == '7') return 8;
    }
    if (len >= 12 and memEq(data + 4, "ftyp") and (memEq(data + 8, "avif") or memEq(data + 8, "avis") or memEq(data + 8, "mif1") or memEq(data + 8, "mif2") or memEq(data + 8, "msf1"))) return 11;
    if (svgTagOffset(data, len) != null) return 12;
    return 0;
}

fn imageDecodeRaw(data: [*]const u8, len: usize, o: *Image, opts: DecodeOpts) c_int {
    const d = data;
    o.format = 0;
    o.width = 0;
    o.height = 0;
    o.frame_count = 0;
    o.loop_count = 0;
    o.frames = null;
    if (len == 0) return ERR_INVALID;
    const fmt = detectFormat(d, len);
    return switch (fmt) {
        1 => decodePng(d, len, o, opts),
        2 => decodeJpegScaled(d, len, o, opts.max_w, opts.max_h),
        3 => decodeGif(d, len, o, opts),
        4 => decodeBmp(d, len, o, opts),
        5, 6, 8 => decodePnm(d, len, o, opts),
        7 => decodeWebp(d, len, o, opts),
        9 => decodeIco(d, len, o, opts),
        10 => decodeTiff(d, len, o, opts),
        11 => decodeAvif(d, len, o, opts),
        12 => if (opts.max_w > 0 or opts.max_h > 0) decodeSvgSized(d, len, o, opts.max_w, opts.max_h) else decodeSvg(d, len, o),
        else => ERR_UNSUPPORTED,
    };
}

export fn if_image_decode(data: ?[*]const u8, len: usize, out: ?*Image) callconv(.c) c_int {
    const d = data orelse return ERR_INVALID;
    const o = out orelse return ERR_INVALID;
    if (len == 0) return ERR_INVALID;
    if (!imageBudgetAllows(d, len, 0, 0)) return ERR_OOM;
    const rc = imageDecodeRaw(d, len, o, .{});
    if (rc != OK) return rc;
    if (!imageBudgetAcceptDecoded(o)) return ERR_OOM;
    _ = liveRegister(o);
    return OK;
}
fn imageDecodeScaledRaw(d: [*]const u8, len: usize, max_width: c_int, max_height: c_int, o: *Image) c_int {
    return imageDecodeScaledRawLimit(d, len, max_width, max_height, o, 0);
}
fn imageDecodeScaledRawLimit(d: [*]const u8, len: usize, max_width: c_int, max_height: c_int, o: *Image, frame_limit: usize) c_int {
    o.format = 0;
    o.width = 0;
    o.height = 0;
    o.frame_count = 0;
    o.loop_count = 0;
    o.frames = null;
    if (len == 0) return ERR_INVALID;
    if (max_width < 0 or max_height < 0) return ERR_INVALID;
    const mw: usize = @intCast(max_width);
    const mh: usize = @intCast(max_height);
    if (!imageBudgetAllows(d, len, mw, mh)) return ERR_OOM;
    const fmt = detectFormat(d, len);
    const swap_max = (fmt == 1 or fmt == 2 or fmt == 7 or fmt == 10) and probeOrientation(fmt, d, len) >= 5;
    const opts = DecodeOpts{ .max_w = if (swap_max) mh else mw, .max_h = if (swap_max) mw else mh, .frame_limit = frame_limit };
    const rc = imageDecodeRaw(d, len, o, opts);
    if (rc != OK) return rc;
    if (fmt == 12 and (mw > 0 or mh > 0)) return OK;
    if (mw == 0 and mh == 0) {
        return OK;
    }
    return imageFitResize(o, mw, mh);
}
fn imageFitResize(o: *Image, mw: usize, mh: usize) c_int {
    const w: usize = @intCast(o.width);
    const h: usize = @intCast(o.height);
    const limit_w = if (mw == 0) w else mw;
    const limit_h = if (mh == 0) h else mh;
    if (w <= limit_w and h <= limit_h) {
        return OK;
    }
    var nw = limit_w;
    var nh = (h * limit_w + w / 2) / w;
    if (nh > limit_h) {
        nh = limit_h;
        nw = (w * limit_h + h / 2) / h;
    }
    if (nw == 0) nw = 1;
    if (nh == 0) nh = 1;
    for (0..@intCast(o.frame_count)) |i| {
        const f = &o.frames.?[i];
        const fw: usize = @intCast(f.width);
        const fh: usize = @intCast(f.height);
        const dst = allocBytes(nw * nh * 4) orelse {
            imageFreeRaw(o);
            return ERR_OOM;
        };
        resizeRgba(f.pixels.?, fw, fh, nw, nh, 1, dst);
        freePtr(f.pixels);
        f.pixels = dst;
        f.width = @intCast(nw);
        f.height = @intCast(nh);
        f.rect_x = @intCast(@as(usize, @intCast(@max(f.rect_x, 0))) * nw / w);
        f.rect_y = @intCast(@as(usize, @intCast(@max(f.rect_y, 0))) * nh / h);
        f.rect_width = @intCast(@as(usize, @intCast(@max(f.rect_width, 0))) * nw / w);
        f.rect_height = @intCast(@as(usize, @intCast(@max(f.rect_height, 0))) * nh / h);
    }
    o.width = @intCast(nw);
    o.height = @intCast(nh);
    return OK;
}
export fn if_image_decode_detached(data: ?[*]const u8, len: usize, max_width: c_int, max_height: c_int, out: ?*Image) callconv(.c) c_int {
    const d = data orelse return ERR_INVALID;
    const o = out orelse return ERR_INVALID;
    o.frames = null;
    o.frame_count = 0;
    if (len == 0 or max_width <= 0 or max_height <= 0) return ERR_INVALID;
    const fmt = detectFormat(d, len);
    if (fmt != 1 and fmt != 2 and fmt != 3 and fmt != 7) return ERR_UNSUPPORTED;
    const rc = imageDecodeScaledRaw(d, len, max_width, max_height, o);
    if (rc != OK) return rc;
    if (o.frame_count != 1 or o.frames == null or o.frames.?[0].pixels == null) {
        imageFreeRaw(o);
        return ERR_UNSUPPORTED;
    }
    return OK;
}
export fn if_image_free_detached(img: ?*Image) callconv(.c) void {
    imageFreeRaw(img);
}
export fn if_image_fit_detached(img: ?*Image, max_width: c_int, max_height: c_int) callconv(.c) c_int {
    const o = img orelse return ERR_INVALID;
    if (o.frames == null or o.frame_count <= 0 or o.width <= 0 or o.height <= 0) return ERR_INVALID;
    if (max_width <= 0 or max_height <= 0) return OK;
    return imageFitResize(o, @intCast(max_width), @intCast(max_height));
}
export fn if_image_adopt(img: ?*Image) callconv(.c) c_int {
    const o = img orelse return ERR_INVALID;
    if (o.frames == null) return ERR_INVALID;
    if (!imageBudgetAcceptDecoded(o)) return ERR_OOM;
    _ = liveRegister(o);
    return OK;
}
export fn if_image_decode_scaled(data: ?[*]const u8, len: usize, max_width: c_int, max_height: c_int, out: ?*Image) callconv(.c) c_int {
    const d = data orelse return ERR_INVALID;
    const o = out orelse return ERR_INVALID;
    const rc = imageDecodeScaledRaw(d, len, max_width, max_height, o);
    if (rc != OK) return rc;
    if (!imageBudgetAcceptDecoded(o)) return ERR_OOM;
    _ = liveRegister(o);
    return OK;
}

export fn if_image_decode_scaled_first(data: ?[*]const u8, len: usize, max_width: c_int, max_height: c_int, out: ?*Image) callconv(.c) c_int {
    const d = data orelse return ERR_INVALID;
    const o = out orelse return ERR_INVALID;
    const rc = imageDecodeScaledRawLimit(d, len, max_width, max_height, o, 1);
    if (rc != OK) return rc;
    if (!imageBudgetAcceptDecoded(o)) return ERR_OOM;
    _ = liveRegister(o);
    return OK;
}

export fn if_image_probe(data: ?[*]const u8, len: usize, out_format: ?*c_int, out_width: ?*c_int, out_height: ?*c_int, out_frame_count: ?*c_int) callconv(.c) c_int {
    const d = data orelse return ERR_INVALID;
    if (len == 0) return ERR_INVALID;
    const fmt = detectFormat(d, len);
    if (out_format) |p| p.* = fmt;
    if (out_width) |p| p.* = 0;
    if (out_height) |p| p.* = 0;
    if (out_frame_count) |p| p.* = 0;
    if (fmt == 0) return ERR_UNSUPPORTED;
    var w: usize = 0;
    var h: usize = 0;
    var frames: usize = 1;
    switch (fmt) {
        1 => {
            if (len < 33) return ERR_PARSE;
            w = rd32be(d + 16);
            h = rd32be(d + 20);
            var ppos: usize = 8;
            while (ppos + 12 <= len) {
                const clen: usize = rd32be(d + ppos);
                if (clen > len or ppos + 12 + clen > len) break;
                if (memEq(d + ppos + 4, "acTL") and clen == 8) {
                    frames = rd32be(d + ppos + 8);
                    if (frames == 0) frames = 1;
                    break;
                }
                if (memEq(d + ppos + 4, "IDAT")) break;
                ppos += 12 + clen;
            }
        },
        2 => {
            var pos: usize = 2;
            var found = false;
            while (pos + 3 < len) {
                if (d[pos] != 0xff) return ERR_PARSE;
                var mp = pos;
                while (mp + 1 < len and d[mp + 1] == 0xff) mp += 1;
                if (mp + 1 >= len) break;
                const marker = d[mp + 1];
                pos = mp + 2;
                if (marker == 0xd9 or marker == 0xda) break;
                if (marker == 0x01 or (marker >= 0xd0 and marker <= 0xd8)) continue;
                if (pos + 2 > len) return ERR_PARSE;
                const seg_len: usize = rd16be(d + pos);
                if (seg_len < 2 or pos + seg_len > len) return ERR_PARSE;
                if (marker == 0xc0 or marker == 0xc1 or marker == 0xc2 or marker == 0xc3 or marker == 0xc9 or marker == 0xca or marker == 0xcb) {
                    if (seg_len < 7) return ERR_PARSE;
                    h = rd16be(d + pos + 3);
                    w = rd16be(d + pos + 5);
                    found = true;
                    break;
                }
                pos += seg_len;
            }
            if (!found) return ERR_PARSE;
        },
        3 => {
            if (len < 13) return ERR_PARSE;
            w = rd16le(d + 6);
            h = rd16le(d + 8);
            frames = 0;
            var pos: usize = 13;
            const packed_flags = d[10];
            if ((packed_flags & 0x80) != 0) {
                pos += (@as(usize, 1) << @intCast((packed_flags & 0x07) + 1)) * 3;
            }
            while (pos < len) {
                const marker = d[pos];
                pos += 1;
                if (marker == 0x3b) break;
                if (marker == 0x21) {
                    if (pos >= len) break;
                    pos += 1;
                    if (!gifSkipSubBlocks(d, len, &pos)) break;
                } else if (marker == 0x2c) {
                    if (pos + 9 > len) break;
                    const ipacked_flags = d[pos + 8];
                    pos += 9;
                    if ((ipacked_flags & 0x80) != 0) {
                        pos += (@as(usize, 1) << @intCast((ipacked_flags & 0x07) + 1)) * 3;
                    }
                    if (pos >= len) break;
                    pos += 1;
                    frames += 1;
                    if (!gifSkipSubBlocks(d, len, &pos)) break;
                } else break;
            }
            if (frames == 0) frames = 1;
        },
        4 => {
            if (len < 26) return ERR_PARSE;
            const dib: usize = rd32le(d + 14);
            if (dib == 12) {
                w = rd16le(d + 18);
                h = rd16le(d + 20);
            } else {
                const wi: i32 = @bitCast(rd32le(d + 18));
                const hi: i32 = @bitCast(rd32le(d + 22));
                if (wi <= 0 or hi == 0) return ERR_PARSE;
                w = @intCast(wi);
                h = if (hi < 0) @as(usize, 0) -% @as(usize, @intCast(@as(u32, @bitCast(hi)))) else @intCast(hi);
            }
        },
        5, 6 => {
            var sc = PnmScanner{ .data = d, .len = len, .pos = 2 };
            w = sc.readUint() orelse return ERR_PARSE;
            h = sc.readUint() orelse return ERR_PARSE;
        },
        7 => {
            var pos: usize = 12;
            var found = false;
            frames = 0;
            while (pos + 8 <= len) {
                const chunk_size: usize = rd32le(d + pos + 4);
                if (pos + 8 + chunk_size > len) return ERR_PARSE;
                if (memEq(d + pos, "VP8X") and chunk_size >= 10) {
                    w = @as(usize, d[pos + 12]) | (@as(usize, d[pos + 13]) << 8) | (@as(usize, d[pos + 14]) << 16);
                    w += 1;
                    h = @as(usize, d[pos + 15]) | (@as(usize, d[pos + 16]) << 8) | (@as(usize, d[pos + 17]) << 16);
                    h += 1;
                    found = true;
                } else if (memEq(d + pos, "VP8L") and chunk_size >= 5) {
                    var r = LsbReader{ .data = d + pos + 8, .len = chunk_size };
                    _ = r.readBits(8);
                    w = @as(usize, r.readBits(14)) + 1;
                    h = @as(usize, r.readBits(14)) + 1;
                    found = true;
                } else if (memEq(d + pos, "VP8 ") and chunk_size >= 10) {
                    const p = pos + 8;
                    if (d[p + 3] == 0x9d and d[p + 4] == 0x01 and d[p + 5] == 0x2a) {
                        w = rd16le(d + p + 6) & 0x3fff;
                        h = rd16le(d + p + 8) & 0x3fff;
                        found = true;
                    }
                } else if (memEq(d + pos, "ANMF")) {
                    frames += 1;
                }
                pos += 8 + chunk_size + (chunk_size & 1);
            }
            if (!found) return ERR_PARSE;
            if (frames == 0) frames = 1;
        },
        8 => {
            var pos: usize = 2;
            var found_end = false;
            while (pos < len) {
                var line_end = pos;
                while (line_end < len and d[line_end] != '\n') line_end += 1;
                const line = d + pos;
                const line_len = line_end - pos;
                if (line_len >= 6 and memEq(line, "ENDHDR")) {
                    found_end = true;
                    break;
                }
                var word_end: usize = 0;
                while (word_end < line_len and line[word_end] != ' ' and line[word_end] != '\t') word_end += 1;
                var sc = PnmScanner{ .data = line, .len = line_len, .pos = word_end };
                const val = sc.readUint() orelse 0;
                if (word_end == 5 and memEq(line, "WIDTH")) w = val;
                if (word_end == 6 and memEq(line, "HEIGHT")) h = val;
                pos = if (line_end < len) line_end + 1 else line_end;
            }
            if (!found_end) return ERR_PARSE;
        },
        9 => {
            if (len < 6) return ERR_PARSE;
            const count: usize = rd16le(d + 4);
            if (count == 0 or count > 256 or 6 + count * 16 > len) return ERR_PARSE;
            var best_score: usize = 0;
            for (0..count) |i| {
                const e = d + 6 + i * 16;
                const ew: usize = if (e[0] == 0) 256 else e[0];
                const eh: usize = if (e[1] == 0) 256 else e[1];
                const bpp: usize = rd16le(e + 6);
                const score = ew * eh * 64 + bpp;
                if (score > best_score) {
                    best_score = score;
                    w = ew;
                    h = eh;
                }
            }
        },
        10 => {
            var orient: usize = 1;
            const rc = tiffProbe(d, len, &w, &h, &frames, &orient);
            if (rc != OK) return rc;
            if (!validDims(w, h) or frames > MAX_FRAMES) return ERR_INVALID;
            if (orient >= 5) {
                const t = w;
                w = h;
                h = t;
            }
            if (out_width) |p| p.* = @intCast(w);
            if (out_height) |p| p.* = @intCast(h);
            if (out_frame_count) |p| p.* = @intCast(frames);
            return OK;
        },
        11 => {
            var info = AvifInfo{};
            defer avifInfoDeinit(&info);
            if (!avifParse(d, len, &info)) return ERR_PARSE;
            w = info.w;
            h = info.h;
        },
        12 => {
            var vb: [4]f64 = @splat(0);
            var has_vb = false;
            var root: SvgTag = undefined;
            if (!svgRootInfo(d, len, &w, &h, &vb, &has_vb, &root)) return ERR_PARSE;
        },
        else => return ERR_UNSUPPORTED,
    }
    if (w == 0 or h == 0) return ERR_PARSE;
    if (!validDims(w, h) or frames > MAX_FRAMES) return ERR_INVALID;
    if (probeOrientation(fmt, d, len) >= 5) {
        const t = w;
        w = h;
        h = t;
    }
    if (out_width) |p| p.* = @intCast(w);
    if (out_height) |p| p.* = @intCast(h);
    if (out_frame_count) |p| p.* = @intCast(frames);
    return OK;
}


fn animScanDelays(data: [*]const u8, len: usize, fmt: c_int, delays: [*]c_int, cap: usize, loop_out: *c_int) usize {
    loop_out.* = 1;
    var found: usize = 0;
    switch (fmt) {
        1 => {
            var pos: usize = 8;
            while (pos + 12 <= len) {
                const clen: usize = rd32be(data + pos);
                if (clen > len or pos + 12 + clen > len) break;
                const ctype = data + pos + 4;
                const cdata = data + pos + 8;
                if (memEq(ctype, "acTL") and clen == 8) {
                    loop_out.* = @intCast(rd32be(cdata + 4));
                } else if (memEq(ctype, "fcTL") and clen == 26) {
                    const delay_num: usize = rd16be(cdata + 20);
                    var delay_den: usize = rd16be(cdata + 22);
                    if (delay_den == 0) delay_den = 100;
                    if (found < cap) delays[found] = @intCast(delay_num * 1000 / delay_den);
                    found += 1;
                } else if (memEq(ctype, "IEND")) {
                    break;
                }
                pos += 12 + clen;
            }
        },
        3 => {
            if (len < 13) return 0;
            var pos: usize = 13;
            const packed_flags = data[10];
            if ((packed_flags & 0x80) != 0) {
                pos += (@as(usize, 1) << @intCast((packed_flags & 0x07) + 1)) * 3;
            }
            var delay: c_int = 0;
            while (pos < len) {
                const marker = data[pos];
                pos += 1;
                if (marker == 0x3b) break;
                if (marker == 0x21) {
                    if (pos >= len) break;
                    const label = data[pos];
                    pos += 1;
                    if (label == 0xf9) {
                        if (pos >= len) break;
                        const sz = data[pos];
                        if (sz != 4 or pos + 1 + sz > len) break;
                        delay = @as(c_int, rd16le(data + pos + 2)) * 10;
                        pos += 1 + sz;
                        if (pos < len and data[pos] == 0) pos += 1;
                    } else if (label == 0xff) {
                        if (pos >= len) break;
                        const sz = data[pos];
                        if (pos + 1 + sz > len) break;
                        const is_netscape = sz == 11 and memEq(data + pos + 1, "NETSCAPE2.0");
                        pos += 1 + sz;
                        if (is_netscape and pos < len and data[pos] == 3 and pos + 3 < len and data[pos + 1] == 1) {
                            loop_out.* = rd16le(data + pos + 2);
                        }
                        if (!gifSkipSubBlocks(data, len, &pos)) break;
                    } else {
                        if (!gifSkipSubBlocks(data, len, &pos)) break;
                    }
                } else if (marker == 0x2c) {
                    if (pos + 9 > len) break;
                    const ipacked_flags = data[pos + 8];
                    pos += 9;
                    if ((ipacked_flags & 0x80) != 0) {
                        pos += (@as(usize, 1) << @intCast((ipacked_flags & 0x07) + 1)) * 3;
                    }
                    if (pos >= len) break;
                    pos += 1;
                    if (found < cap) delays[found] = delay;
                    found += 1;
                    delay = 0;
                    if (!gifSkipSubBlocks(data, len, &pos)) break;
                } else break;
            }
        },
        7 => {
            var pos: usize = 12;
            while (pos + 8 <= len) {
                const chunk_size: usize = rd32le(data + pos + 4);
                if (pos + 8 + chunk_size > len) break;
                if (memEq(data + pos, "ANIM") and chunk_size >= 6) {
                    loop_out.* = rd16le(data + pos + 12);
                } else if (memEq(data + pos, "ANMF") and chunk_size >= 16) {
                    const fd = data + pos + 8;
                    const duration: usize = @as(usize, fd[12]) | (@as(usize, fd[13]) << 8) | (@as(usize, fd[14]) << 16);
                    if (found < cap) delays[found] = @intCast(duration);
                    found += 1;
                }
                pos += 8 + chunk_size + (chunk_size & 1);
            }
        },
        else => {},
    }
    return found;
}

const AnimHandle = struct {
    data: [*]u8,
    len: usize,
    format: c_int,
    width: usize,
    height: usize,
    frame_count: usize,
    loop_count: c_int,
    max_w: usize,
    max_h: usize,
    delays: ?[*]c_int = null,
    ckpt_idx: usize = 0,
    ckpt_canvas: ?[*]u8 = null,
    ckpt_len: usize = 0,
    ckpt2_idx: usize = 0,
    ckpt2_canvas: ?[*]u8 = null,
    ckpt2_len: usize = 0,
    last_idx: i64 = -1,
    last: Image = .{ .format = 0, .width = 0, .height = 0, .frame_count = 0, .loop_count = 0, .frames = null },
    next: ?*AnimHandle = null,
};

fn decodeSingleFrameEx(data: [*]const u8, len: usize, fmt: c_int, idx: usize, max_w: usize, max_h: usize, out: *Image, resume_frame: usize, resume_canvas: ?[*]const u8, resume_len: usize, snapshot_out: ?*?[*]u8, snapshot_len: ?*usize, snapshot_at: i64) c_int {
    out.format = 0;
    out.width = 0;
    out.height = 0;
    out.frame_count = 0;
    out.loop_count = 0;
    out.frames = null;
    if (fmt == 1 or fmt == 3 or fmt == 7) {
        const swap_max = (fmt == 1 or fmt == 7) and probeOrientation(fmt, data, len) >= 5;
        const opts = DecodeOpts{
            .max_w = if (swap_max) max_h else max_w,
            .max_h = if (swap_max) max_w else max_h,
            .frame_limit = idx + 1,
            .keep_last = true,
            .resume_frame = resume_frame,
            .resume_canvas = resume_canvas,
            .resume_canvas_len = resume_len,
            .snapshot_after = if (snapshot_out != null) snapshot_at else -1,
            .snapshot_out = snapshot_out,
            .snapshot_len = snapshot_len,
        };
        return imageDecodeRaw(data, len, out, opts);
    }
    if (idx != 0) return ERR_INVALID;
    const mw: c_int = @intCast(minUsize(max_w, 2147483647));
    const mh: c_int = @intCast(minUsize(max_h, 2147483647));
    return imageDecodeScaledRaw(data, len, mw, mh, out);
}






export fn if_image_anim_bytes(handle: ?*const AnimHandle) callconv(.c) usize {
    const hnd = handle orelse return 0;
    var total = hnd.len + hnd.frame_count * @sizeOf(c_int) + @sizeOf(AnimHandle);
    total += imageDecodedBytes(&hnd.last);
    total += hnd.ckpt_len;
    total += hnd.ckpt2_len;
    return total;
}
