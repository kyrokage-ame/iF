const abi = @import("abi.zig");
const brotli_dict_data = @embedFile("brotli_dict.bin");
const c = abi.c;

pub const max_output: usize = 512 * 1024 * 1024;
var default_max_output: usize = max_output;

pub const SinkWriteFn = *const fn (?*anyopaque, [*]const u8, usize) bool;
pub const SourceReadFn = *const fn (?*anyopaque, [*]u8, usize) isize;
pub const OutSink = struct {
    ctx: ?*anyopaque = null,
    write: SinkWriteFn,
    retain: usize = 0,
    chunk: usize = 16384,
};
pub const StreamResult = enum { ok, invalid, unsupported, oom, aborted, limit };

pub const Xxh64 = struct {
    v1: u64 = 6983438078262162902,
    v2: u64 = 14029467366897019727,
    v3: u64 = 0,
    v4: u64 = 7046029288634856825,
    total: u64 = 0,
    buf: [32]u8 = @splat(0),
    buf_len: usize = 0,
    fn rotl(x: u64, r: u6) u64 {
        return (x << r) | (x >> @intCast(64 - @as(u32, r)));
    }
    fn load64(d: [*]const u8) u64 {
        var v: u64 = 0;
        for (0..8) |i| v |= @as(u64, d[i]) << @intCast(i * 8);
        return v;
    }
    fn stripe(self: *Xxh64, d: [*]const u8) void {
        const p1: u64 = 11400714785074694791;
        const p2: u64 = 14029467366897019727;
        self.v1 = rotl(self.v1 +% load64(d) *% p2, 31) *% p1;
        self.v2 = rotl(self.v2 +% load64(d + 8) *% p2, 31) *% p1;
        self.v3 = rotl(self.v3 +% load64(d + 16) *% p2, 31) *% p1;
        self.v4 = rotl(self.v4 +% load64(d + 24) *% p2, 31) *% p1;
    }
    pub fn reset(self: *Xxh64) void {
        self.* = .{};
    }
    pub fn update(self: *Xxh64, data: [*]const u8, len: usize) void {
        self.total +%= len;
        var pos: usize = 0;
        if (self.buf_len > 0) {
            const take = @min(32 - self.buf_len, len);
            if (take > 0) _ = c.memcpy(&self.buf[self.buf_len], data, take);
            self.buf_len += take;
            pos += take;
            if (self.buf_len == 32) {
                self.stripe(&self.buf);
                self.buf_len = 0;
            }
        }
        while (pos + 32 <= len) : (pos += 32) self.stripe(data + pos);
        if (pos < len) {
            _ = c.memcpy(&self.buf, data + pos, len - pos);
            self.buf_len = len - pos;
        }
    }
    pub fn digest(self: *const Xxh64) u64 {
        const p1: u64 = 11400714785074694791;
        const p2: u64 = 14029467366897019727;
        const p3: u64 = 1609587929392839161;
        const p4: u64 = 9650029242287828579;
        const p5: u64 = 2870177450012600261;
        var h: u64 = 0;
        var pos: usize = 0;
        const tail: [*]const u8 = &self.buf;
        const tail_len = self.buf_len;
        if (self.total >= 32) {
            h = rotl(self.v1, 1) +% rotl(self.v2, 7) +% rotl(self.v3, 12) +% rotl(self.v4, 18);
            const vs = [4]u64{ self.v1, self.v2, self.v3, self.v4 };
            for (vs) |v| {
                const vv = rotl(v *% p2, 31) *% p1;
                h = (h ^ vv) *% p1 +% p4;
            }
        } else {
            h = p5;
        }
        h +%= self.total;
        while (pos + 8 <= tail_len) : (pos += 8) {
            const k = rotl(load64(tail + pos) *% p2, 31) *% p1;
            h ^= k;
            h = rotl(h, 27) *% p1 +% p4;
        }
        if (pos + 4 <= tail_len) {
            var v: u64 = 0;
            for (0..4) |i| v |= @as(u64, tail[pos + i]) << @intCast(i * 8);
            h ^= v *% p1;
            h = rotl(h, 23) *% p2 +% p3;
            pos += 4;
        }
        while (pos < tail_len) : (pos += 1) {
            h ^= @as(u64, tail[pos]) *% p5;
            h = rotl(h, 11) *% p1;
        }
        h ^= h >> 33;
        h *%= p2;
        h ^= h >> 29;
        h *%= p3;
        h ^= h >> 32;
        return h;
    }
};

const OutBuf = struct {
    ptr: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    limit: usize = 0,
    limit_set: bool = false,
    base: usize = 0,
    sink: ?*OutSink = null,
    sink_failed: bool = false,
    flush_hold: u32 = 0,
    limit_exceeded: bool = false,
    hash: ?*Xxh64 = null,
    fn deinit(self: *OutBuf) void {
        if (self.ptr) |p| abi.secureZero(p, self.len);
        c.free(self.ptr);
        self.* = .{};
    }
    fn total(self: *const OutBuf) usize {
        return abi.satAdd(self.base, self.len);
    }
    fn effLimit(self: *const OutBuf) usize {
        return if (self.limit_set) self.limit else if (self.limit != 0) self.limit else abi.atomicLoadUsize(&default_max_output);
    }
    fn beginCopy(self: *OutBuf) void {
        self.flush_hold += 1;
    }
    fn endCopy(self: *OutBuf) bool {
        if (self.flush_hold > 0) self.flush_hold -= 1;
        if (self.flush_hold == 0) return self.maybeFlush();
        return true;
    }
    fn maybeFlush(self: *OutBuf) bool {
        if (self.flush_hold != 0) return true;
        const sink = self.sink orelse return true;
        const chunk = if (sink.chunk == 0) 16384 else sink.chunk;
        if (self.len <= abi.satAdd(sink.retain, chunk)) return true;
        const flush_n = self.len - sink.retain;
        var off: usize = 0;
        while (off < flush_n) {
            const take = @min(chunk, flush_n - off);
            if (!sink.write(sink.ctx, self.ptr.? + off, take)) {
                self.sink_failed = true;
                return false;
            }
            off += take;
        }
        if (sink.retain > 0) _ = c.memmove(self.ptr.?, self.ptr.? + flush_n, sink.retain);
        self.base += flush_n;
        self.len = sink.retain;
        const keep_cap = abi.satAdd(abi.satAdd(sink.retain, chunk), 65536);
        if (self.cap > keep_cap *| 4 and self.cap > 256 * 1024) {
            if (c.realloc(self.ptr, keep_cap)) |np| {
                self.ptr = @ptrCast(np);
                self.cap = keep_cap;
            }
        }
        return true;
    }
    fn flushAll(self: *OutBuf) bool {
        const sink = self.sink orelse return true;
        const chunk = if (sink.chunk == 0) 16384 else sink.chunk;
        var off: usize = 0;
        while (off < self.len) {
            const take = @min(chunk, self.len - off);
            if (!sink.write(sink.ctx, self.ptr.? + off, take)) {
                self.sink_failed = true;
                return false;
            }
            off += take;
        }
        self.base += self.len;
        self.len = 0;
        return true;
    }
    fn reserve(self: *OutBuf, extra: usize) bool {
        const limit = self.effLimit();
        if (extra > limit or self.total() > limit - extra) {
            self.limit_exceeded = true;
            return false;
        }
        const want = if (self.sink != null) @min(extra, 65536) else extra;
        if (want > ~@as(usize, 0) - self.len) return false;
        const need = self.len + want;
        if (need <= self.cap) return true;
        var cap_limit: usize = limit;
        if (self.sink) |sink| cap_limit = abi.satAdd(abi.satAdd(sink.retain, if (sink.chunk == 0) 16384 else sink.chunk), 65536);
        var ncap: usize = if (self.cap == 0) 4096 else self.cap;
        while (ncap < need) {
            if (ncap > cap_limit / 2) {
                ncap = @max(need, @min(cap_limit, need *| 2));
                break;
            }
            ncap *= 2;
        }
        if (ncap < need) ncap = need;
        const np = c.realloc(self.ptr, ncap) orelse return false;
        self.ptr = @ptrCast(np);
        self.cap = ncap;
        return true;
    }
    fn append(self: *OutBuf, data: [*]const u8, n: usize) bool {
        const limit = self.effLimit();
        if (n > limit or self.total() > limit - n) {
            self.limit_exceeded = true;
            return false;
        }
        var off: usize = 0;
        while (off < n) {
            const take = @min(n - off, 32768);
            if (!self.reserve(take)) return false;
            if (self.hash) |h| h.update(data + off, take);
            _ = c.memcpy(self.ptr.? + self.len, data + off, take);
            self.len += take;
            off += take;
            if (!self.maybeFlush()) return false;
        }
        return true;
    }
    fn appendByte(self: *OutBuf, b: u8) bool {
        return self.pushByte(b);
    }
    fn pushByte(self: *OutBuf, b: u8) bool {
        if (self.sink == null and self.hash == null and self.len < self.cap and self.total() < self.effLimit()) {
            self.ptr.?[self.len] = b;
            self.len += 1;
            return true;
        }
        if (!self.reserve(1)) return false;
        if (self.hash) |h| h.update(@ptrCast(&b), 1);
        self.ptr.?[self.len] = b;
        self.len += 1;
        return self.maybeFlush();
    }
    fn copyFrom(self: *OutBuf, offset: usize, n: usize) bool {
        if (offset == 0 or offset > self.len) return false;
        const limit = self.effLimit();
        if (n > limit or self.total() > limit - n) {
            self.limit_exceeded = true;
            return false;
        }
        self.beginCopy();
        var remaining = n;
        var ok = true;
        while (remaining > 0) {
            const take = @min(remaining, 32768);
            if (!self.reserve(take)) {
                ok = false;
                break;
            }
            const ptr = self.ptr orelse {
                ok = false;
                break;
            };
            const dst = ptr + self.len;
            if (offset == 1) {
                _ = c.memset(dst, ptr[self.len - 1], take);
            } else if (offset >= take) {
                _ = c.memcpy(dst, ptr + self.len - offset, take);
            } else {
                var done: usize = 0;
                const first = @min(offset, take);
                _ = c.memcpy(dst, ptr + self.len - offset, first);
                done = first;
                while (done < take) {
                    const chunk = @min(done, take - done);
                    _ = c.memcpy(dst + done, dst, chunk);
                    done += chunk;
                }
            }
            if (self.hash) |h| h.update(dst, take);
            self.len += take;
            remaining -= take;
        }
        if (!self.endCopy()) ok = false;
        return ok;
    }
    fn copyFromHistory(self: *OutBuf, dict: [*]const u8, dict_len: usize, max_allowed: usize, offset: usize, n: usize) bool {
        const history = abi.satAdd(dict_len, max_allowed);
        if (offset == 0 or offset > history) return false;
        const dict_addr = history - offset;
        self.beginCopy();
        var ok = true;
        var remaining = n;
        if (dict_addr < dict_len) {
            const take = @min(remaining, dict_len - dict_addr);
            if (self.append(dict + dict_addr, take)) {
                remaining -= take;
            } else {
                ok = false;
            }
        }
        if (ok and remaining > 0) {
            if (!self.copyFrom(offset, remaining)) ok = false;
        }
        if (!self.endCopy()) ok = false;
        return ok;
    }
    fn appendRepeat(self: *OutBuf, b: u8, n: usize) bool {
        const limit = self.effLimit();
        if (n > limit or self.total() > limit - n) {
            self.limit_exceeded = true;
            return false;
        }
        var off: usize = 0;
        while (off < n) {
            const take = @min(n - off, 32768);
            if (!self.reserve(take)) return false;
            _ = c.memset(self.ptr.? + self.len, b, take);
            if (self.hash) |h| h.update(self.ptr.? + self.len, take);
            self.len += take;
            off += take;
            if (!self.maybeFlush()) return false;
        }
        return true;
    }
};

const BitReader = struct {
    data: [*]const u8,
    len: usize,
    pos: usize = 0,
    bitbuf: u64 = 0,
    bitcnt: u32 = 0,
    src_ctx: ?*anyopaque = null,
    src_read: ?SourceReadFn = null,
    src_buf: ?[*]u8 = null,
    src_cap: usize = 0,
    src_eof: bool = false,
    src_failed: bool = false,
    base_pos: usize = 0,
    fn deinit(self: *BitReader) void {
        c.free(self.src_buf);
        self.src_buf = null;
    }
    fn refillInput(self: *BitReader) bool {
        if (self.pos < self.len) return true;
        const read_fn = self.src_read orelse return false;
        if (self.src_eof) return false;
        if (self.src_buf == null) {
            self.src_cap = 65536;
            const raw = c.malloc(self.src_cap) orelse {
                self.src_failed = true;
                self.src_eof = true;
                return false;
            };
            self.src_buf = @ptrCast(raw);
        }
        const n = read_fn(self.src_ctx, self.src_buf.?, self.src_cap);
        if (n < 0) {
            self.src_failed = true;
            self.src_eof = true;
            return false;
        }
        if (n == 0) {
            self.src_eof = true;
            return false;
        }
        if (n > @as(isize, @intCast(self.src_cap))) {
            self.src_failed = true;
            self.src_eof = true;
            return false;
        }
        self.base_pos += self.pos;
        self.data = self.src_buf.?;
        self.len = @intCast(n);
        self.pos = 0;
        return true;
    }
    fn fill(self: *BitReader) void {
        while (self.bitcnt <= 56) {
            if (self.pos >= self.len and !self.refillInput()) break;
            self.bitbuf |= @as(u64, self.data[self.pos]) << @intCast(self.bitcnt);
            self.pos += 1;
            self.bitcnt += 8;
        }
    }
    fn read(self: *BitReader, n: u32) ?u32 {
        if (n == 0) return 0;
        if (n > 32) return null;
        self.fill();
        if (self.bitcnt < n) return null;
        const mask: u64 = if (n == 64) ~@as(u64, 0) else (@as(u64, 1) << @intCast(n)) - 1;
        const v: u32 = @truncate(self.bitbuf & mask);
        self.bitbuf >>= @intCast(n);
        self.bitcnt -= n;
        return v;
    }
    fn alignByte(self: *BitReader) bool {
        const drop = self.bitcnt % 8;
        if (drop > 0) {
            const v = self.read(drop) orelse return false;
            if (v != 0) return false;
        }
        return true;
    }
    fn bytePos(self: *const BitReader) usize {
        return self.base_pos + self.pos - self.bitcnt / 8;
    }
    fn atEnd(self: *BitReader) bool {
        if (self.bitcnt >= 8) return false;
        if (self.pos < self.len) return false;
        if (self.src_read != null) return !self.refillInput() and !self.src_failed;
        return true;
    }
    fn skipBytes(self: *BitReader, n_in: usize) bool {
        if (!self.alignByte()) return false;
        var n = n_in;
        while (n > 0) {
            if (self.bitcnt >= 8) {
                const take = @min(n, self.bitcnt / 8);
                const drop_bits: u32 = @intCast(take * 8);
                self.bitbuf >>= @intCast(drop_bits);
                self.bitcnt -= drop_bits;
                n -= take;
                continue;
            }
            if (self.pos >= self.len and !self.refillInput()) return false;
            const take = @min(n, self.len - self.pos);
            self.pos += take;
            n -= take;
        }
        return true;
    }
    fn readBytes(self: *BitReader, out: *OutBuf, n_in: usize) bool {
        if (!self.alignByte()) return false;
        var remaining = n_in;
        while (remaining > 0) {
            if (self.bitcnt >= 8) {
                if (!out.appendByte(@truncate(self.bitbuf))) return false;
                self.bitbuf >>= 8;
                self.bitcnt -= 8;
                remaining -= 1;
                continue;
            }
            if (self.pos >= self.len and !self.refillInput()) return false;
            const take = @min(remaining, self.len - self.pos);
            if (!out.append(self.data + self.pos, take)) return false;
            self.pos += take;
            remaining -= take;
        }
        return true;
    }
};

const HuffTree = struct {
    counts: [16]u16 = @splat(0),
    symbols: ?[*]u16 = null,
    fast: ?[*]u32 = null,
    nsym: usize = 0,
    single: i32 = -1,
    fn deinit(self: *HuffTree) void {
        c.free(self.symbols);
        c.free(self.fast);
        self.* = .{};
    }
    fn build(self: *HuffTree, lengths: [*]const u8, alphabet: usize) bool {
        self.deinit();
        var total: usize = 0;
        var only: i32 = -1;
        for (0..alphabet) |i| {
            const l = lengths[i];
            if (l > 15) return false;
            if (l > 0) {
                self.counts[l] += 1;
                total += 1;
                only = @intCast(i);
            }
        }
        if (total == 0) return false;
        if (total == 1) {
            self.single = only;
            self.nsym = 1;
            return true;
        }
        var left: i32 = 1;
        for (1..16) |l| {
            left <<= 1;
            left -= self.counts[l];
            if (left < 0) return false;
        }
        if (left > 0) return false;
        const syms_raw = c.malloc(total * @sizeOf(u16)) orelse return false;
        const syms: [*]u16 = @ptrCast(@alignCast(syms_raw));
        var offsets: [16]usize = @splat(0);
        for (1..15) |l| offsets[l + 1] = offsets[l] + self.counts[l];
        for (0..alphabet) |i| {
            const l = lengths[i];
            if (l > 0) {
                syms[offsets[l]] = @intCast(i);
                offsets[l] += 1;
            }
        }
        self.symbols = syms;
        self.nsym = total;
        if (total >= 32) {
            if (c.calloc(512, @sizeOf(u32))) |raw| {
                const fast: [*]u32 = @ptrCast(@alignCast(raw));
                var code: u32 = 0;
                for (1..16) |l| {
                    for (0..alphabet) |i| {
                        if (lengths[i] != l) continue;
                        if (l <= 9) {
                            var idx: u32 = 0;
                            for (0..l) |bit| {
                                if ((code >> @intCast(l - 1 - bit)) & 1 != 0) idx |= @as(u32, 1) << @intCast(bit);
                            }
                            const span: u32 = @as(u32, 1) << @intCast(9 - l);
                            for (0..span) |k| {
                                fast[idx + (@as(u32, @intCast(k)) << @intCast(l))] = (@as(u32, @intCast(i)) << 4) | @as(u32, @intCast(l));
                            }
                        }
                        code += 1;
                    }
                    code <<= 1;
                }
                self.fast = fast;
            }
        }
        return true;
    }
    fn decode(self: *const HuffTree, br: *BitReader) ?u32 {
        if (self.single >= 0) return @intCast(self.single);
        if (self.fast) |fast| {
            br.fill();
            if (br.bitcnt > 0) {
                const e = fast[@intCast(br.bitbuf & 511)];
                const elen = e & 15;
                if (elen != 0 and elen <= br.bitcnt) {
                    br.bitbuf >>= @intCast(elen);
                    br.bitcnt -= elen;
                    return e >> 4;
                }
            }
        }
        var code: i32 = 0;
        var first: i32 = 0;
        var index: i32 = 0;
        for (1..16) |len| {
            const bit = br.read(1) orelse return null;
            code = (code << 1) | @as(i32, @intCast(bit));
            const count: i32 = self.counts[len];
            if (code - first < count) {
                return self.symbols.?[@intCast(index + (code - first))];
            }
            index += count;
            first = (first + count) << 1;
        }
        return null;
    }
};

fn alphabetBits(alphabet: usize) u32 {
    var bits: u32 = 0;
    var v: usize = 1;
    while (v < alphabet) : (v <<= 1) bits += 1;
    return bits;
}

fn readPrefixCode(br: *BitReader, alphabet: usize, tree: *HuffTree) bool {
    tree.deinit();
    if (alphabet == 0) return false;
    const hskip = br.read(2) orelse return false;
    var lengths: [704]u8 = @splat(0);
    if (alphabet > lengths.len) return false;
    if (hskip == 1) {
        const nsym = (br.read(2) orelse return false) + 1;
        const bits = alphabetBits(alphabet);
        var syms: [4]u32 = @splat(0);
        for (0..nsym) |i| {
            syms[i] = br.read(bits) orelse return false;
            if (syms[i] >= alphabet) return false;
            for (0..i) |j| if (syms[j] == syms[i]) return false;
        }
        if (nsym == 1) {
            tree.single = @intCast(syms[0]);
            tree.nsym = 1;
            return true;
        } else if (nsym == 2) {
            lengths[syms[0]] = 1;
            lengths[syms[1]] = 1;
        } else if (nsym == 3) {
            lengths[syms[0]] = 1;
            lengths[syms[1]] = 2;
            lengths[syms[2]] = 2;
        } else {
            const sel = br.read(1) orelse return false;
            if (sel == 0) {
                for (0..4) |i| lengths[syms[i]] = 2;
            } else {
                lengths[syms[0]] = 1;
                lengths[syms[1]] = 2;
                lengths[syms[2]] = 3;
                lengths[syms[3]] = 3;
            }
        }
        return tree.build(&lengths, alphabet);
    }
    const order = [18]u8{ 1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15 };
    var cl_lengths: [18]u8 = @splat(0);
    var space: i32 = 32;
    var nonzero: usize = 0;
    var idx: usize = hskip;
    while (idx < 18 and space > 0) : (idx += 1) {
        const sym = order[idx];
        const b0 = br.read(1) orelse return false;
        var len: u8 = 0;
        if (b0 == 0) {
            const b1 = br.read(1) orelse return false;
            len = if (b1 == 0) 0 else 3;
        } else {
            const b1 = br.read(1) orelse return false;
            if (b1 == 0) {
                len = 4;
            } else {
                const b2 = br.read(1) orelse return false;
                if (b2 == 0) {
                    len = 2;
                } else {
                    const b3 = br.read(1) orelse return false;
                    len = if (b3 == 0) 1 else 5;
                }
            }
        }
        cl_lengths[sym] = len;
        if (len > 0) {
            space -= @as(i32, 32) >> @intCast(len);
            nonzero += 1;
            if (space < 0) return false;
        }
    }
    if (nonzero == 0) return false;
    if (nonzero >= 2 and space != 0) return false;
    var cl_tree = HuffTree{};
    defer cl_tree.deinit();
    if (!cl_tree.build(&cl_lengths, 18)) return false;
    var prev_len: u8 = 8;
    var i: usize = 0;
    var sym_space: i32 = 32768;
    var prev_sym: i32 = -1;
    var repeat_total: usize = 0;
    var repeat_done: usize = 0;
    while (i < alphabet and sym_space > 0) {
        const sym = cl_tree.decode(br) orelse return false;
        if (sym < 16) {
            lengths[i] = @intCast(sym);
            i += 1;
            if (sym != 0) {
                prev_len = @intCast(sym);
                sym_space -= @as(i32, 32768) >> @intCast(sym);
                if (sym_space < 0) return false;
            }
            prev_sym = @intCast(sym);
            repeat_total = 0;
            repeat_done = 0;
        } else if (sym == 16) {
            const extra = (br.read(2) orelse return false) + 3;
            if (prev_sym == 16) {
                repeat_total = 4 * (repeat_total - 2) + extra;
            } else {
                repeat_total = extra;
                repeat_done = 0;
            }
            if (repeat_total > alphabet or i + (repeat_total - repeat_done) > alphabet) return false;
            const add = repeat_total - repeat_done;
            for (0..add) |_| {
                lengths[i] = prev_len;
                i += 1;
            }
            sym_space -= @as(i32, @intCast(add)) * (@as(i32, 32768) >> @intCast(prev_len));
            if (sym_space < 0) return false;
            repeat_done = repeat_total;
            prev_sym = 16;
        } else {
            const extra = (br.read(3) orelse return false) + 3;
            if (prev_sym == 17) {
                repeat_total = 8 * (repeat_total - 2) + extra;
            } else {
                repeat_total = extra;
                repeat_done = 0;
            }
            if (repeat_total > alphabet or i + (repeat_total - repeat_done) > alphabet) return false;
            const add = repeat_total - repeat_done;
            i += add;
            repeat_done = repeat_total;
            prev_sym = 17;
        }
    }
    if (sym_space != 0) return false;
    if (prev_sym == 0 or prev_sym == 17) return false;
    return tree.build(&lengths, alphabet);
}

const insert_base = [24]u32{ 0, 1, 2, 3, 4, 5, 6, 8, 10, 14, 18, 26, 34, 50, 66, 98, 130, 194, 322, 578, 1090, 2114, 6210, 22594 };
const insert_extra = [24]u32{ 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 12, 14, 24 };
const copy_base = [24]u32{ 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 18, 22, 30, 38, 54, 70, 102, 134, 198, 326, 582, 1094, 2118 };
const copy_extra = [24]u32{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 24 };
const block_base = [26]u32{ 1, 5, 9, 13, 17, 25, 33, 41, 49, 65, 81, 97, 113, 145, 177, 209, 241, 305, 369, 497, 753, 1265, 2289, 4337, 8433, 16625 };
const block_extra = [26]u32{ 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 6, 6, 7, 8, 9, 10, 11, 12, 13, 24 };

fn readBlockCount(br: *BitReader, tree: *const HuffTree) ?u32 {
    const code = tree.decode(br) orelse return null;
    if (code >= 26) return null;
    const extra = br.read(block_extra[code]) orelse return null;
    return block_base[code] + extra;
}

fn readVarLen(br: *BitReader) ?u32 {
    const b = br.read(1) orelse return null;
    if (b == 0) return 1;
    const v = br.read(3) orelse return null;
    if (v == 0) return 2;
    const extra = br.read(v) orelse return null;
    return (@as(u32, 1) << @intCast(v)) + 1 + extra;
}

const BlockCat = struct {
    ntypes: u32 = 1,
    type_tree: HuffTree = .{},
    count_tree: HuffTree = .{},
    prev_type: u32 = 1,
    curr_type: u32 = 0,
    remaining: u32 = 16777216,
    fn deinit(self: *BlockCat) void {
        self.type_tree.deinit();
        self.count_tree.deinit();
    }
    fn readHeader(self: *BlockCat, br: *BitReader) bool {
        self.ntypes = readVarLen(br) orelse return false;
        self.prev_type = 1;
        self.curr_type = 0;
        if (self.ntypes >= 2) {
            if (!readPrefixCode(br, self.ntypes + 2, &self.type_tree)) return false;
            if (!readPrefixCode(br, 26, &self.count_tree)) return false;
            self.remaining = readBlockCount(br, &self.count_tree) orelse return false;
        } else {
            self.remaining = 16777216;
        }
        return true;
    }
    fn next(self: *BlockCat, br: *BitReader) bool {
        if (self.remaining == 0) {
            if (self.ntypes < 2) return false;
            const code = self.type_tree.decode(br) orelse return false;
            var new_type: u32 = 0;
            if (code == 0) {
                new_type = self.prev_type;
            } else if (code == 1) {
                new_type = self.curr_type + 1;
                if (new_type >= self.ntypes) new_type = 0;
            } else {
                new_type = code - 2;
                if (new_type >= self.ntypes) return false;
            }
            self.prev_type = self.curr_type;
            self.curr_type = new_type;
            self.remaining = readBlockCount(br, &self.count_tree) orelse return false;
        }
        self.remaining -= 1;
        return true;
    }
};

fn readContextMap(br: *BitReader, ntrees: u32, size: usize, out_map: [*]u8) bool {
    for (0..size) |i| out_map[i] = 0;
    if (ntrees < 2) return true;
    var rlemax: u32 = 0;
    const b = br.read(1) orelse return false;
    if (b != 0) {
        rlemax = (br.read(4) orelse return false) + 1;
    }
    var tree = HuffTree{};
    defer tree.deinit();
    if (!readPrefixCode(br, ntrees + rlemax, &tree)) return false;
    var i: usize = 0;
    while (i < size) {
        const sym = tree.decode(br) orelse return false;
        if (sym == 0) {
            out_map[i] = 0;
            i += 1;
        } else if (sym <= rlemax) {
            const extra = br.read(sym) orelse return false;
            const count = (@as(usize, 1) << @intCast(sym)) + extra;
            if (count > size - i) return false;
            i += count;
        } else {
            const v = sym - rlemax;
            if (v >= ntrees or v > 255) return false;
            out_map[i] = @intCast(v);
            i += 1;
        }
    }
    const imtf = br.read(1) orelse return false;
    if (imtf != 0) {
        var mtf: [256]u8 = undefined;
        for (0..256) |j| mtf[j] = @intCast(j);
        for (0..size) |j| {
            const index = out_map[j];
            const value = mtf[index];
            out_map[j] = value;
            var k: usize = index;
            while (k > 0) : (k -= 1) mtf[k] = mtf[k - 1];
            mtf[0] = value;
        }
    }
    var seen: [256]bool = @splat(false);
    for (0..size) |j| {
        if (out_map[j] >= ntrees) return false;
        seen[out_map[j]] = true;
    }
    for (0..ntrees) |j| if (!seen[j]) return false;
    return true;
}

const lut0 = [256]u8{
    0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 4, 0, 0, 4, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    8, 12, 16, 12, 12, 20, 12, 16, 24, 28, 12, 12, 32, 12, 36, 12,
    44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 32, 32, 24, 40, 28, 12,
    12, 48, 52, 52, 52, 48, 52, 52, 52, 48, 52, 52, 52, 52, 52, 48,
    52, 52, 52, 52, 52, 48, 52, 52, 52, 52, 52, 24, 12, 28, 12, 12,
    12, 56, 60, 60, 60, 56, 60, 60, 60, 56, 60, 60, 60, 60, 60, 56,
    60, 60, 60, 60, 60, 56, 60, 60, 60, 60, 60, 24, 12, 28, 12, 0,
    0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1,
    0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1,
    0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1,
    0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1,
    2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3,
    2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3,
    2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3,
    2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 2, 3,
};
const lut1 = [256]u8{
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1,
    1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1,
    1, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,
    3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 1, 1, 1, 1, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
};
const lut2 = [256]u8{
    0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,
    3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,
    3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,
    3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,
    4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4,
    4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4,
    4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4,
    4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4,
    5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5,
    5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5,
    5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5,
    6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 7,
};

const dict_ndbits = [25]u8{ 0, 0, 0, 0, 10, 10, 11, 11, 10, 10, 10, 10, 10, 9, 9, 8, 7, 7, 8, 7, 7, 6, 6, 5, 5 };
const dict_offsets = [25]u32{ 0, 0, 0, 0, 0, 4096, 9216, 21504, 35840, 44032, 53248, 63488, 74752, 87040, 93696, 100864, 104704, 106752, 108928, 113536, 115968, 118528, 119872, 121280, 122016 };

const Transform = struct { prefix: []const u8, kind: u8, suffix: []const u8 };
const transforms = [121]Transform{
    .{ .prefix = "", .kind = 0, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = " " },
    .{ .prefix = " ", .kind = 0, .suffix = " " },
    .{ .prefix = "", .kind = 3, .suffix = "" },
    .{ .prefix = "", .kind = 1, .suffix = " " },
    .{ .prefix = "", .kind = 0, .suffix = " the " },
    .{ .prefix = " ", .kind = 0, .suffix = "" },
    .{ .prefix = "s ", .kind = 0, .suffix = " " },
    .{ .prefix = "", .kind = 0, .suffix = " of " },
    .{ .prefix = "", .kind = 1, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = " and " },
    .{ .prefix = "", .kind = 4, .suffix = "" },
    .{ .prefix = "", .kind = 12, .suffix = "" },
    .{ .prefix = ", ", .kind = 0, .suffix = " " },
    .{ .prefix = "", .kind = 0, .suffix = ", " },
    .{ .prefix = " ", .kind = 1, .suffix = " " },
    .{ .prefix = "", .kind = 0, .suffix = " in " },
    .{ .prefix = "", .kind = 0, .suffix = " to " },
    .{ .prefix = "e ", .kind = 0, .suffix = " " },
    .{ .prefix = "", .kind = 0, .suffix = "\"" },
    .{ .prefix = "", .kind = 0, .suffix = "." },
    .{ .prefix = "", .kind = 0, .suffix = "\">" },
    .{ .prefix = "", .kind = 0, .suffix = "\n" },
    .{ .prefix = "", .kind = 14, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = "]" },
    .{ .prefix = "", .kind = 0, .suffix = " for " },
    .{ .prefix = "", .kind = 5, .suffix = "" },
    .{ .prefix = "", .kind = 13, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = " a " },
    .{ .prefix = "", .kind = 0, .suffix = " that " },
    .{ .prefix = " ", .kind = 1, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = ". " },
    .{ .prefix = ".", .kind = 0, .suffix = "" },
    .{ .prefix = " ", .kind = 0, .suffix = ", " },
    .{ .prefix = "", .kind = 6, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = " with " },
    .{ .prefix = "", .kind = 0, .suffix = "'" },
    .{ .prefix = "", .kind = 0, .suffix = " from " },
    .{ .prefix = "", .kind = 0, .suffix = " by " },
    .{ .prefix = "", .kind = 7, .suffix = "" },
    .{ .prefix = "", .kind = 8, .suffix = "" },
    .{ .prefix = " the ", .kind = 0, .suffix = "" },
    .{ .prefix = "", .kind = 15, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = ". The " },
    .{ .prefix = "", .kind = 2, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = " on " },
    .{ .prefix = "", .kind = 0, .suffix = " as " },
    .{ .prefix = "", .kind = 0, .suffix = " is " },
    .{ .prefix = "", .kind = 18, .suffix = "" },
    .{ .prefix = "", .kind = 12, .suffix = "ing " },
    .{ .prefix = "", .kind = 0, .suffix = "\n\t" },
    .{ .prefix = "", .kind = 0, .suffix = ":" },
    .{ .prefix = " ", .kind = 0, .suffix = ". " },
    .{ .prefix = "", .kind = 0, .suffix = "ed " },
    .{ .prefix = "", .kind = 11, .suffix = "" },
    .{ .prefix = "", .kind = 9, .suffix = "" },
    .{ .prefix = "", .kind = 17, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = "(" },
    .{ .prefix = "", .kind = 1, .suffix = ", " },
    .{ .prefix = "", .kind = 19, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = " at " },
    .{ .prefix = "", .kind = 0, .suffix = "ly " },
    .{ .prefix = " the ", .kind = 0, .suffix = " of " },
    .{ .prefix = "", .kind = 16, .suffix = "" },
    .{ .prefix = "", .kind = 20, .suffix = "" },
    .{ .prefix = " ", .kind = 1, .suffix = ", " },
    .{ .prefix = "", .kind = 1, .suffix = "\"" },
    .{ .prefix = ".", .kind = 0, .suffix = "(" },
    .{ .prefix = "", .kind = 2, .suffix = " " },
    .{ .prefix = "", .kind = 1, .suffix = "\">" },
    .{ .prefix = "", .kind = 0, .suffix = "=\"" },
    .{ .prefix = " ", .kind = 0, .suffix = "." },
    .{ .prefix = ".com/", .kind = 0, .suffix = "" },
    .{ .prefix = " the ", .kind = 0, .suffix = " of the " },
    .{ .prefix = "", .kind = 1, .suffix = "'" },
    .{ .prefix = "", .kind = 0, .suffix = ". This " },
    .{ .prefix = "", .kind = 0, .suffix = "," },
    .{ .prefix = ".", .kind = 0, .suffix = " " },
    .{ .prefix = "", .kind = 1, .suffix = "(" },
    .{ .prefix = "", .kind = 1, .suffix = "." },
    .{ .prefix = "", .kind = 0, .suffix = " not " },
    .{ .prefix = " ", .kind = 0, .suffix = "=\"" },
    .{ .prefix = "", .kind = 0, .suffix = "er " },
    .{ .prefix = " ", .kind = 2, .suffix = " " },
    .{ .prefix = "", .kind = 0, .suffix = "al " },
    .{ .prefix = " ", .kind = 2, .suffix = "" },
    .{ .prefix = "", .kind = 0, .suffix = "='" },
    .{ .prefix = "", .kind = 2, .suffix = "\"" },
    .{ .prefix = "", .kind = 1, .suffix = ". " },
    .{ .prefix = " ", .kind = 0, .suffix = "(" },
    .{ .prefix = "", .kind = 0, .suffix = "ful " },
    .{ .prefix = " ", .kind = 1, .suffix = ". " },
    .{ .prefix = "", .kind = 0, .suffix = "ive " },
    .{ .prefix = "", .kind = 0, .suffix = "less " },
    .{ .prefix = "", .kind = 2, .suffix = "'" },
    .{ .prefix = "", .kind = 0, .suffix = "est " },
    .{ .prefix = " ", .kind = 1, .suffix = "." },
    .{ .prefix = "", .kind = 2, .suffix = "\">" },
    .{ .prefix = " ", .kind = 0, .suffix = "='" },
    .{ .prefix = "", .kind = 1, .suffix = "," },
    .{ .prefix = "", .kind = 0, .suffix = "ize " },
    .{ .prefix = "", .kind = 2, .suffix = "." },
    .{ .prefix = "\xc2\xa0", .kind = 0, .suffix = "" },
    .{ .prefix = " ", .kind = 0, .suffix = "," },
    .{ .prefix = "", .kind = 1, .suffix = "=\"" },
    .{ .prefix = "", .kind = 2, .suffix = "=\"" },
    .{ .prefix = "", .kind = 0, .suffix = "ous " },
    .{ .prefix = "", .kind = 2, .suffix = ", " },
    .{ .prefix = "", .kind = 1, .suffix = "='" },
    .{ .prefix = " ", .kind = 1, .suffix = "," },
    .{ .prefix = " ", .kind = 2, .suffix = "=\"" },
    .{ .prefix = " ", .kind = 2, .suffix = ", " },
    .{ .prefix = "", .kind = 2, .suffix = "," },
    .{ .prefix = "", .kind = 2, .suffix = "(" },
    .{ .prefix = "", .kind = 2, .suffix = ". " },
    .{ .prefix = " ", .kind = 2, .suffix = "." },
    .{ .prefix = "", .kind = 2, .suffix = "='" },
    .{ .prefix = " ", .kind = 2, .suffix = ". " },
    .{ .prefix = " ", .kind = 1, .suffix = "=\"" },
    .{ .prefix = " ", .kind = 2, .suffix = "='" },
    .{ .prefix = " ", .kind = 1, .suffix = "='" },
};

fn ferment(word: [*]u8, word_len: usize, pos: usize) usize {
    if (word[pos] < 192) {
        if (word[pos] >= 97 and word[pos] <= 122) word[pos] ^= 32;
        return 1;
    } else if (word[pos] < 224) {
        if (pos + 1 < word_len) word[pos + 1] ^= 32;
        return 2;
    } else {
        if (pos + 2 < word_len) word[pos + 2] ^= 5;
        return 3;
    }
}

const BrotliWordList = struct {
    size_bits: [28]u8 = @splat(0),
    offsets: [28]usize = @splat(0),
    data: ?[*]const u8 = null,
};
const BrotliTransformList = struct {
    ps_data: ?[*]const u8 = null,
    ps_len: usize = 0,
    num_stringlets: usize = 0,
    triplets: ?[*]const u8 = null,
    params: ?[*]const u8 = null,
    count: usize = 0,
};
const BrotliSharedDict = struct {
    prefix: ?[*]const u8 = null,
    prefix_len: usize = 0,
    word_lists: [64]BrotliWordList = @splat(.{}),
    num_word_lists: usize = 0,
    transform_lists: [64]BrotliTransformList = @splat(.{}),
    num_transform_lists: usize = 0,
    dict_word: [64]u8 = @splat(0),
    dict_transform: [64]u8 = @splat(0),
    num_dictionaries: usize = 1,
    context_enabled: bool = false,
    context_map: [64]u8 = @splat(0),
};
fn brotliStringlet(list: *const BrotliTransformList, index: usize, out_ptr: *?[*]const u8, out_len: *usize) bool {
    const data = list.ps_data orelse return false;
    var pos: usize = 0;
    var i: usize = 0;
    while (pos < list.ps_len) {
        const n: usize = data[pos];
        pos += 1;
        if (n > list.ps_len - pos) return false;
        if (i == index) {
            out_ptr.* = data + pos;
            out_len.* = n;
            return true;
        }
        pos += n;
        i += 1;
        if (n == 0) break;
    }
    return false;
}
fn brotliShiftScalar(word: [*]u8, word_len: usize, pos: usize, param: u16) usize {
    const b0 = word[pos];
    var nbytes: usize = 0;
    var value: u32 = 0;
    if (b0 < 0x80) {
        nbytes = 1;
        value = b0 & 0x7f;
    } else if (b0 >= 0xc0 and b0 < 0xe0) {
        nbytes = 2;
        if (pos + nbytes > word_len) return word_len - pos;
        value = (@as(u32, b0 & 0x1f) << 6) | (word[pos + 1] & 0x3f);
    } else if (b0 >= 0xe0 and b0 < 0xf0) {
        nbytes = 3;
        if (pos + nbytes > word_len) return word_len - pos;
        value = (@as(u32, b0 & 0x0f) << 12) | (@as(u32, word[pos + 1] & 0x3f) << 6) | (word[pos + 2] & 0x3f);
    } else if (b0 >= 0xf0 and b0 < 0xf8) {
        nbytes = 4;
        if (pos + nbytes > word_len) return word_len - pos;
        value = (@as(u32, b0 & 0x07) << 18) | (@as(u32, word[pos + 1] & 0x3f) << 12) | (@as(u32, word[pos + 2] & 0x3f) << 6) | (word[pos + 3] & 0x3f);
    } else {
        return 1;
    }
    var addend: u32 = param;
    if (addend >= 0x8000) addend += 0xff0000;
    const shifted: u32 = value +% addend;
    if (nbytes == 1) {
        word[pos] = @intCast(shifted & 0x7f);
    } else if (nbytes == 2) {
        word[pos] = (word[pos] & 0xe0) | @as(u8, @intCast((shifted >> 6) & 0x1f));
        word[pos + 1] = (word[pos + 1] & 0xc0) | @as(u8, @intCast(shifted & 0x3f));
    } else if (nbytes == 3) {
        word[pos] = (word[pos] & 0xf0) | @as(u8, @intCast((shifted >> 12) & 0x0f));
        word[pos + 1] = (word[pos + 1] & 0xc0) | @as(u8, @intCast((shifted >> 6) & 0x3f));
        word[pos + 2] = (word[pos + 2] & 0xc0) | @as(u8, @intCast(shifted & 0x3f));
    } else {
        word[pos] = (word[pos] & 0xf8) | @as(u8, @intCast((shifted >> 18) & 0x07));
        word[pos + 1] = (word[pos + 1] & 0xc0) | @as(u8, @intCast((shifted >> 12) & 0x3f));
        word[pos + 2] = (word[pos + 2] & 0xc0) | @as(u8, @intCast((shifted >> 6) & 0x3f));
        word[pos + 3] = (word[pos + 3] & 0xc0) | @as(u8, @intCast(shifted & 0x3f));
    }
    return nbytes;
}
fn dictWordShared(copy_len: usize, word_id_in: usize, context_id: usize, shared: *const BrotliSharedDict, out: *OutBuf) ?usize {
    var word_id = word_id_in;
    const first: usize = if (shared.context_enabled) shared.context_map[context_id & 63] else 0;
    if (first >= shared.num_dictionaries) return null;
    var order_pos: usize = 0;
    while (order_pos < shared.num_dictionaries) : (order_pos += 1) {
        const combo: usize = if (order_pos == 0) first else if (order_pos <= first) order_pos - 1 else order_pos;
        const word_idx: usize = shared.dict_word[combo];
        const transform_idx: usize = shared.dict_transform[combo];
        var nwords: usize = 0;
        var word_base: ?[*]const u8 = null;
        if (word_idx == shared.num_word_lists) {
            if (copy_len >= 4 and copy_len <= 24) {
                nwords = @as(usize, 1) << @intCast(dict_ndbits[copy_len]);
                word_base = brotli_dict_data[dict_offsets[copy_len]..].ptr;
            }
        } else if (word_idx < shared.num_word_lists and copy_len >= 4 and copy_len <= 31) {
            const list = &shared.word_lists[word_idx];
            const bits = list.size_bits[copy_len - 4];
            if (bits > 0) {
                nwords = @as(usize, 1) << @intCast(bits);
                if (list.data) |d| word_base = d + list.offsets[copy_len - 4];
            }
        } else {
            return null;
        }
        const ntransforms: usize = if (transform_idx == shared.num_transform_lists) transforms.len else if (transform_idx < shared.num_transform_lists) shared.transform_lists[transform_idx].count else return null;
        const capacity = nwords * ntransforms;
        if (capacity == 0 or word_id >= capacity) {
            word_id -= capacity;
            continue;
        }
        const base = word_base orelse return null;
        const index = word_id % nwords;
        const transform_id = word_id / nwords;
        var word: [31]u8 = undefined;
        _ = c.memcpy(&word, base + index * copy_len, copy_len);
        var prefix: ?[*]const u8 = null;
        var prefix_len: usize = 0;
        var suffix: ?[*]const u8 = null;
        var suffix_len: usize = 0;
        var start: usize = 0;
        var end: usize = copy_len;
        if (transform_idx == shared.num_transform_lists) {
            const t = transforms[transform_id];
            prefix = t.prefix.ptr;
            prefix_len = t.prefix.len;
            suffix = t.suffix.ptr;
            suffix_len = t.suffix.len;
            if (t.kind == 1) {
                _ = ferment(&word, copy_len, 0);
            } else if (t.kind == 2) {
                var i: usize = 0;
                while (i < copy_len) i += ferment(&word, copy_len, i);
            } else if (t.kind >= 3 and t.kind <= 11) {
                start = @min(@as(usize, t.kind - 2), copy_len);
            } else if (t.kind >= 12 and t.kind <= 20) {
                end = copy_len - @min(@as(usize, t.kind - 11), copy_len);
            }
        } else {
            const list = &shared.transform_lists[transform_idx];
            const triplets = list.triplets orelse return null;
            const prefix_index: usize = triplets[transform_id * 3];
            const suffix_index: usize = triplets[transform_id * 3 + 1];
            const op: usize = triplets[transform_id * 3 + 2];
            if (!brotliStringlet(list, prefix_index, &prefix, &prefix_len)) return null;
            if (!brotliStringlet(list, suffix_index, &suffix, &suffix_len)) return null;
            var param: u16 = 0;
            if (list.params) |params| {
                param = @as(u16, params[transform_id * 2]) | (@as(u16, params[transform_id * 2 + 1]) << 8);
            }
            if (op >= 1 and op <= 9) {
                end = copy_len - @min(op, copy_len);
            } else if (op == 10) {
                _ = ferment(&word, copy_len, 0);
            } else if (op == 11) {
                var i: usize = 0;
                while (i < copy_len) i += ferment(&word, copy_len, i);
            } else if (op >= 12 and op <= 20) {
                start = @min(op - 11, copy_len);
            } else if (op == 21) {
                _ = brotliShiftScalar(&word, copy_len, 0, param);
            } else if (op == 22) {
                var i: usize = 0;
                while (i < copy_len) i += brotliShiftScalar(&word, copy_len, i, param);
            } else if (op != 0) {
                return null;
            }
        }
        const total = prefix_len + (end - start) + suffix_len;
        if (prefix_len > 0 and !out.append(prefix.?, prefix_len)) return null;
        if (end > start and !out.append(word[start..].ptr, end - start)) return null;
        if (suffix_len > 0 and !out.append(suffix.?, suffix_len)) return null;
        return total;
    }
    return null;
}
fn parseBrotliSerializedDict(data: [*]const u8, len: usize, dict: *BrotliSharedDict) bool {
    dict.* = .{};
    if (len < 2 or data[0] != 0x91 or data[1] != 0) return false;
    var pos: usize = 2;
    var prefix_len: usize = 0;
    var shift: u6 = 0;
    var varint_bytes: usize = 0;
    while (true) {
        if (pos >= len or varint_bytes >= 9) return false;
        const byte = data[pos];
        pos += 1;
        varint_bytes += 1;
        if (varint_bytes == 9 and (byte & 0x80) != 0) return false;
        prefix_len |= @as(usize, byte & 0x7f) << shift;
        if ((byte & 0x80) == 0) break;
        shift += 7;
    }
    if (prefix_len > 1073741823 or prefix_len > len - pos) return false;
    if (prefix_len > 0) dict.prefix = data + pos;
    dict.prefix_len = prefix_len;
    pos += prefix_len;
    if (pos >= len) return false;
    dict.num_word_lists = data[pos];
    pos += 1;
    if (dict.num_word_lists > 64) return false;
    for (0..dict.num_word_lists) |wi| {
        if (len - pos < 28) return false;
        var list = &dict.word_lists[wi];
        var offset: usize = 0;
        for (0..28) |i| {
            const bits = data[pos + i];
            if (bits > 15) return false;
            list.size_bits[i] = bits;
            list.offsets[i] = offset;
            if (bits > 0) offset += (i + 4) << @intCast(bits);
        }
        pos += 28;
        if (offset > len - pos) return false;
        if (offset > 0) list.data = data + pos;
        pos += offset;
    }
    if (pos >= len) return false;
    dict.num_transform_lists = data[pos];
    pos += 1;
    if (dict.num_transform_lists > 64) return false;
    for (0..dict.num_transform_lists) |ti| {
        if (len - pos < 2) return false;
        const ps_len: usize = @as(usize, data[pos]) | (@as(usize, data[pos + 1]) << 8);
        pos += 2;
        if (ps_len == 0 or ps_len > len - pos) return false;
        var list = &dict.transform_lists[ti];
        list.ps_data = data + pos;
        list.ps_len = ps_len;
        var p: usize = 0;
        var count: usize = 0;
        while (true) {
            if (p >= ps_len or count >= 256) return false;
            const n: usize = data[pos + p];
            p += 1;
            count += 1;
            if (n == 0) {
                if (p != ps_len) return false;
                break;
            }
            if (n > ps_len - p) return false;
            p += n;
        }
        list.num_stringlets = count;
        pos += ps_len;
        if (pos >= len) return false;
        list.count = data[pos];
        pos += 1;
        if (list.count * 3 > len - pos) return false;
        if (list.count > 0) list.triplets = data + pos;
        var has_shift = false;
        for (0..list.count) |i| {
            if (data[pos + i * 3] >= count or data[pos + i * 3 + 1] >= count) return false;
            const op = data[pos + i * 3 + 2];
            if (op > 22) return false;
            if (op == 21 or op == 22) has_shift = true;
        }
        pos += list.count * 3;
        if (has_shift) {
            if (list.count * 2 > len - pos) return false;
            list.params = data + pos;
            for (0..list.count) |i| {
                const op = list.triplets.?[i * 3 + 2];
                const param: usize = @as(usize, data[pos + i * 2]) | (@as(usize, data[pos + i * 2 + 1]) << 8);
                if (op != 21 and op != 22 and param != 0) return false;
            }
            pos += list.count * 2;
        }
    }
    if (dict.num_word_lists == 0 and dict.num_transform_lists == 0) {
        dict.num_dictionaries = 1;
        return pos == len;
    }
    if (pos >= len) return false;
    dict.num_dictionaries = data[pos];
    pos += 1;
    if (dict.num_dictionaries == 0 or dict.num_dictionaries > 64) return false;
    if (dict.num_dictionaries * 2 > len - pos) return false;
    for (0..dict.num_dictionaries) |i| {
        dict.dict_word[i] = data[pos + i * 2];
        dict.dict_transform[i] = data[pos + i * 2 + 1];
        if (dict.dict_word[i] > dict.num_word_lists or dict.dict_transform[i] > dict.num_transform_lists) return false;
    }
    pos += dict.num_dictionaries * 2;
    if (pos >= len) return false;
    const context_enabled = data[pos];
    pos += 1;
    if (context_enabled > 1) return false;
    dict.context_enabled = context_enabled == 1;
    if (dict.context_enabled) {
        if (len - pos < 64) return false;
        for (0..64) |i| {
            dict.context_map[i] = data[pos + i];
            if (dict.context_map[i] >= dict.num_dictionaries) return false;
        }
        pos += 64;
    }
    return pos == len;
}

pub fn brotliDecompress(data: [*]const u8, len: usize, out: *OutBuf) bool {
    const shared = BrotliSharedDict{};
    return brotliDecompressShared(data, len, out, &shared);
}
fn brotliDecompressShared(data: [*]const u8, len: usize, out: *OutBuf, shared: *const BrotliSharedDict) bool {
    if (len == 0) return false;
    if (shared.prefix == null and shared.prefix_len != 0) return false;
    if (shared.prefix_len > max_output) return false;
    const saved_retain: ?usize = if (out.sink) |sink| sink.retain else null;
    defer if (out.sink) |sink| {
        sink.retain = saved_retain.?;
    };
    var br = BitReader{ .data = data, .len = len };
    return brotliDecode(&br, out, shared, 1 << 30);
}
fn brotliDecode(br: *BitReader, out: *OutBuf, shared: *const BrotliSharedDict, max_window: usize) bool {
    var wbits: u32 = 16;
    var large_window = false;
    const first = br.read(1) orelse return false;
    if (first != 0) {
        const a = br.read(3) orelse return false;
        if (a != 0) {
            wbits = 17 + a;
        } else {
            const b = br.read(3) orelse return false;
            if (b == 0) {
                wbits = 17;
            } else if (b == 1) {
                const z = br.read(1) orelse return false;
                if (z != 0) return false;
                wbits = br.read(6) orelse return false;
                if (wbits < 10 or wbits > 30) return false;
                large_window = true;
            } else {
                wbits = 8 + b;
            }
        }
    }
    if (wbits > 30) return false;
    const window: usize = (@as(usize, 1) << @intCast(wbits)) - 16;
    if (window > max_window) return false;
    if (out.sink) |sink| sink.retain = @max(window, 2);
    var dist_ring = [4]usize{ 4, 11, 15, 16 };
    while (true) {
        const is_last = br.read(1) orelse return false;
        if (is_last != 0) {
            const is_empty = br.read(1) orelse return false;
            if (is_empty != 0) {
                if (!br.alignByte()) return false;
                return br.atEnd();
            }
        }
        const mnibbles_code = br.read(2) orelse return false;
        if (mnibbles_code == 3) {
            const reserved = br.read(1) orelse return false;
            if (reserved != 0) return false;
            const mskipbytes = br.read(2) orelse return false;
            var mskiplen: usize = 0;
            if (mskipbytes > 0) {
                const v = br.read(mskipbytes * 8) orelse return false;
                if (mskipbytes > 1 and (v >> @intCast((mskipbytes - 1) * 8)) == 0) return false;
                mskiplen = v + 1;
            }
            if (!br.skipBytes(mskiplen)) return false;
            if (is_last != 0) return false;
            continue;
        }
        const mnibbles: u32 = mnibbles_code + 4;
        const mlen_minus1 = br.read(mnibbles * 4) orelse return false;
        if (mnibbles > 4 and (mlen_minus1 >> @intCast((mnibbles - 1) * 4)) == 0) return false;
        const mlen: usize = mlen_minus1 + 1;
        if (is_last == 0) {
            const is_uncompressed = br.read(1) orelse return false;
            if (is_uncompressed != 0) {
                if (!br.readBytes(out, mlen)) return false;
                continue;
            }
        }
        var cat_l = BlockCat{};
        var cat_i = BlockCat{};
        var cat_d = BlockCat{};
        defer cat_l.deinit();
        defer cat_i.deinit();
        defer cat_d.deinit();
        if (!cat_l.readHeader(br)) return false;
        if (!cat_i.readHeader(br)) return false;
        if (!cat_d.readHeader(br)) return false;
        const npostfix = br.read(2) orelse return false;
        const ndirect = (br.read(4) orelse return false) << @intCast(npostfix);
        var cmodes: [256]u8 = @splat(0);
        for (0..cat_l.ntypes) |i| cmodes[i] = @intCast(br.read(2) orelse return false);
        const ntrees_l = readVarLen(br) orelse return false;
        const cmap_l_size: usize = 64 * cat_l.ntypes;
        const cmap_l_raw = c.malloc(cmap_l_size) orelse return false;
        const cmap_l: [*]u8 = @ptrCast(cmap_l_raw);
        defer c.free(cmap_l);
        if (!readContextMap(br, ntrees_l, cmap_l_size, cmap_l)) return false;
        const ntrees_d = readVarLen(br) orelse return false;
        const cmap_d_size: usize = 4 * cat_d.ntypes;
        const cmap_d_raw = c.malloc(cmap_d_size) orelse return false;
        const cmap_d: [*]u8 = @ptrCast(cmap_d_raw);
        defer c.free(cmap_d);
        if (!readContextMap(br, ntrees_d, cmap_d_size, cmap_d)) return false;
        const lit_trees = allocTrees(ntrees_l) orelse return false;
        defer freeTrees(lit_trees, ntrees_l);
        for (0..ntrees_l) |i| if (!readPrefixCode(br, 256, &lit_trees[i])) return false;
        const ins_trees = allocTrees(cat_i.ntypes) orelse return false;
        defer freeTrees(ins_trees, cat_i.ntypes);
        for (0..cat_i.ntypes) |i| if (!readPrefixCode(br, 704, &ins_trees[i])) return false;
        const dist_levels: u32 = if (large_window) wbits else 24;
        const dist_alphabet: usize = 16 + ndirect + (@as(usize, dist_levels * 2) << @intCast(npostfix));
        const dist_trees = allocTrees(ntrees_d) orelse return false;
        defer freeTrees(dist_trees, ntrees_d);
        for (0..ntrees_d) |i| if (!readPrefixCode(br, dist_alphabet, &dist_trees[i])) return false;
        const meta_start = out.total();
        while (out.total() - meta_start < mlen) {
            if (!cat_i.next(br)) return false;
            const code = ins_trees[cat_i.curr_type].decode(br) orelse return false;
            if (code >= 704) return false;
            var ins_range: u32 = 0;
            var copy_range: u32 = 0;
            var implicit_dist0 = false;
            if (code < 64) {
                ins_range = 0;
                copy_range = 0;
                implicit_dist0 = true;
            } else if (code < 128) {
                ins_range = 0;
                copy_range = 8;
                implicit_dist0 = true;
            } else if (code < 192) {
                ins_range = 0;
                copy_range = 0;
            } else if (code < 256) {
                ins_range = 0;
                copy_range = 8;
            } else if (code < 320) {
                ins_range = 8;
                copy_range = 0;
            } else if (code < 384) {
                ins_range = 8;
                copy_range = 8;
            } else if (code < 448) {
                ins_range = 0;
                copy_range = 16;
            } else if (code < 512) {
                ins_range = 16;
                copy_range = 0;
            } else if (code < 576) {
                ins_range = 8;
                copy_range = 16;
            } else if (code < 640) {
                ins_range = 16;
                copy_range = 8;
            } else {
                ins_range = 16;
                copy_range = 16;
            }
            const ins_code = ins_range + ((code >> 3) & 7);
            const copy_code = copy_range + (code & 7);
            const ins_len = insert_base[ins_code] + (br.read(insert_extra[ins_code]) orelse return false);
            const copy_len = copy_base[copy_code] + (br.read(copy_extra[copy_code]) orelse return false);
            if (ins_len > mlen - (out.total() - meta_start)) return false;
            for (0..ins_len) |_| {
                if (!cat_l.next(br)) return false;
                const p1: u8 = if (out.len >= 1) out.ptr.?[out.len - 1] else 0;
                const p2: u8 = if (out.len >= 2) out.ptr.?[out.len - 2] else 0;
                const cid: usize = switch (cmodes[cat_l.curr_type]) {
                    0 => p1 & 0x3f,
                    1 => p1 >> 2,
                    2 => lut0[p1] | lut1[p2],
                    else => (@as(usize, lut2[p1]) << 3) | lut2[p2],
                };
                const tree_idx = cmap_l[64 * cat_l.curr_type + cid];
                const lit = lit_trees[tree_idx].decode(br) orelse return false;
                if (lit > 255) return false;
                if (!out.appendByte(@intCast(lit))) return false;
            }
            if (out.total() - meta_start == mlen) break;
            var distance: usize = 0;
            var dist_code: u32 = 0;
            if (implicit_dist0) {
                distance = dist_ring[0];
            } else {
                if (!cat_d.next(br)) return false;
                const cidd: usize = if (copy_len == 2) 0 else if (copy_len == 3) 1 else if (copy_len == 4) 2 else 3;
                const tree_idx = cmap_d[4 * cat_d.curr_type + cidd];
                dist_code = dist_trees[tree_idx].decode(br) orelse return false;
                if (dist_code < 16) {
                    const base_idx: usize = switch (dist_code) {
                        0, 4, 5, 6, 7, 8, 9 => 0,
                        1, 10, 11, 12, 13, 14, 15 => 1,
                        2 => 2,
                        else => 3,
                    };
                    const delta: i64 = switch (dist_code) {
                        0, 1, 2, 3 => 0,
                        4, 10 => -1,
                        5, 11 => 1,
                        6, 12 => -2,
                        7, 13 => 2,
                        8, 14 => -3,
                        else => 3,
                    };
                    const resolved: i64 = @as(i64, @intCast(dist_ring[base_idx])) + delta;
                    if (resolved <= 0) return false;
                    distance = @intCast(resolved);
                } else if (dist_code < 16 + ndirect) {
                    distance = dist_code - 15;
                } else {
                    const dcode = dist_code - ndirect - 16;
                    const ndistbits: u32 = 1 + (dcode >> @intCast(npostfix + 1));
                    if (ndistbits > 30) return false;
                    const dextra = br.read(ndistbits) orelse return false;
                    const hcode = dcode >> @intCast(npostfix);
                    const lcode = dcode & ((@as(u32, 1) << @intCast(npostfix)) - 1);
                    const offset = ((2 + (hcode & 1)) << @intCast(ndistbits)) - 4;
                    distance = (@as(usize, offset + dextra) << @intCast(npostfix)) + lcode + ndirect + 1;
                }
            }
            const max_allowed = @min(window, out.total());
            if (distance <= max_allowed) {
                if (copy_len > mlen - (out.total() - meta_start)) return false;
                if (!out.copyFrom(distance, copy_len)) return false;
                if (!implicit_dist0 and dist_code != 0) {
                    dist_ring[3] = dist_ring[2];
                    dist_ring[2] = dist_ring[1];
                    dist_ring[1] = dist_ring[0];
                    dist_ring[0] = distance;
                }
            } else if (distance <= max_allowed + shared.prefix_len) {
                if (copy_len > mlen - (out.total() - meta_start)) return false;
                if (!out.copyFromHistory(shared.prefix.?, shared.prefix_len, max_allowed, distance, copy_len)) return false;
                if (!implicit_dist0 and dist_code != 0) {
                    dist_ring[3] = dist_ring[2];
                    dist_ring[2] = dist_ring[1];
                    dist_ring[1] = dist_ring[0];
                    dist_ring[0] = distance;
                }
            } else {
                const word_id = distance - (max_allowed + 1 + shared.prefix_len);
                const p1: u8 = if (out.len >= 1) out.ptr.?[out.len - 1] else 0;
                const p2: u8 = if (out.len >= 2) out.ptr.?[out.len - 2] else 0;
                const context_id: usize = switch (cmodes[cat_l.curr_type]) {
                    0 => p1 & 0x3f,
                    1 => p1 >> 2,
                    2 => lut0[p1] | lut1[p2],
                    else => (@as(usize, lut2[p1]) << 3) | lut2[p2],
                };
                const before = out.total();
                const produced = dictWordShared(copy_len, word_id, context_id, shared, out) orelse return false;
                if (produced != out.total() - before) return false;
                if (produced > mlen - (before - meta_start)) return false;
            }
        }
        if (out.total() - meta_start != mlen) return false;
        if (is_last != 0) {
            if (!br.alignByte()) return false;
            return br.atEnd();
        }
    }
}

fn allocTrees(n: u32) ?[*]HuffTree {
    const raw = c.calloc(n, @sizeOf(HuffTree)) orelse return null;
    return @ptrCast(@alignCast(raw));
}
fn freeTrees(trees: [*]HuffTree, n: u32) void {
    for (0..n) |i| trees[i].deinit();
    c.free(trees);
}

const RevBitReader = struct {
    data: [*]const u8,
    len: usize,
    bits_left: usize = 0,
    fn init(data: [*]const u8, len: usize) ?RevBitReader {
        if (len == 0) return null;
        const last = data[len - 1];
        if (last == 0) return null;
        var lz: usize = 0;
        var v: u8 = last;
        while ((v & 0x80) == 0) : (v <<= 1) lz += 1;
        return .{ .data = data, .len = len, .bits_left = len * 8 - lz - 1 };
    }
    fn read(self: *RevBitReader, n: u32) u32 {
        if (n == 0) return 0;
        if (self.bits_left < n) {
            const avail = self.bits_left;
            const v = self.read(@intCast(avail));
            self.bits_left = 0;
            return v << @intCast(n - avail);
        }
        self.bits_left -= n;
        const bit_pos = self.bits_left;
        const byte_idx = bit_pos / 8;
        const bit_off: u32 = @intCast(bit_pos % 8);
        var acc: u64 = 0;
        var i: usize = 0;
        while (i < 8 and byte_idx + i < self.len) : (i += 1) {
            acc |= @as(u64, self.data[byte_idx + i]) << @intCast(i * 8);
        }
        acc >>= @intCast(bit_off);
        const mask: u64 = if (n == 32) 0xffffffff else (@as(u64, 1) << @intCast(n)) - 1;
        return @truncate(acc & mask);
    }
    fn peek(self: *const RevBitReader, n: u32) u32 {
        var copy = self.*;
        return copy.read(n);
    }
};

const FseTable = struct {
    accuracy_log: u32 = 0,
    size: usize = 0,
    symbol: [512]u16 = @splat(0),
    num_bits: [512]u8 = @splat(0),
    baseline: [512]u16 = @splat(0),
    fn build(self: *FseTable, counts: [*]const i16, max_symbol: usize, accuracy_log: u32) bool {
        if (accuracy_log == 0 or accuracy_log > 9) return false;
        self.accuracy_log = accuracy_log;
        self.size = @as(usize, 1) << @intCast(accuracy_log);
        var high_threshold: i32 = @intCast(self.size - 1);
        var symbol_next: [256]i32 = @splat(0);
        for (0..max_symbol + 1) |s| {
            const cnt = counts[s];
            if (cnt == -1) {
                self.symbol[@intCast(high_threshold)] = @intCast(s);
                self.num_bits[@intCast(high_threshold)] = @intCast(accuracy_log);
                self.baseline[@intCast(high_threshold)] = 0;
                high_threshold -= 1;
            }
            symbol_next[s] = if (cnt < 0) 1 else cnt;
        }
        const step: usize = (self.size >> 1) + (self.size >> 3) + 3;
        const mask: usize = self.size - 1;
        var pos: usize = 0;
        for (0..max_symbol + 1) |s| {
            const cnt = counts[s];
            if (cnt < 1) continue;
            var placed: i32 = 0;
            while (placed < cnt) {
                while (@as(i32, @intCast(pos)) > high_threshold) pos = (pos + step) & mask;
                self.symbol[pos] = @intCast(s);
                placed += 1;
                pos = (pos + step) & mask;
            }
        }
        for (0..self.size) |state| {
            if (@as(i32, @intCast(state)) > high_threshold) continue;
            const s = self.symbol[state];
            const next = symbol_next[s];
            symbol_next[s] += 1;
            var nb: u32 = 0;
            var v: i32 = next;
            while (v > 0) : (v >>= 1) nb += 1;
            nb = accuracy_log + 1 - nb;
            self.num_bits[state] = @intCast(nb);
            self.baseline[state] = @intCast((next << @intCast(nb)) - @as(i32, @intCast(self.size)));
        }
        return true;
    }
};

fn readFseCounts(data: [*]const u8, len: usize, max_accuracy_log: u32, max_symbol_limit: usize, counts: [*]i16, out_max_symbol: *usize, out_accuracy_log: *u32) ?usize {
    if (len == 0) return null;
    var br = BitReader{ .data = data, .len = len };
    const accuracy_log = (br.read(4) orelse return null) + 5;
    if (accuracy_log > max_accuracy_log) return null;
    var remaining: i32 = (@as(i32, 1) << @intCast(accuracy_log)) + 1;
    var threshold: i32 = @as(i32, 1) << @intCast(accuracy_log);
    var nb_bits: u32 = accuracy_log + 1;
    var symbol: usize = 0;
    while (remaining > 1 and symbol <= max_symbol_limit) {
        const max_value: i32 = (2 * threshold - 1) - remaining;
        br.fill();
        if (br.bitcnt < nb_bits and br.pos >= br.len and max_value > 0) {
            if (br.bitcnt < nb_bits - 1) return null;
        }
        const peek: i32 = @intCast(br.bitbuf & ((@as(u64, 1) << @intCast(nb_bits)) - 1));
        var count: i32 = 0;
        if ((peek & (threshold - 1)) < max_value) {
            count = peek & (threshold - 1);
            _ = br.read(nb_bits - 1) orelse return null;
        } else {
            count = peek & (2 * threshold - 1);
            if (count >= threshold) count -= max_value;
            _ = br.read(nb_bits) orelse return null;
        }
        count -= 1;
        if (count < -1) return null;
        counts[symbol] = @intCast(count);
        symbol += 1;
        remaining -= if (count < 0) -count else count;
        if (count == 0) {
            while (true) {
                const repeat = br.read(2) orelse return null;
                for (0..repeat) |_| {
                    if (symbol > max_symbol_limit) return null;
                    counts[symbol] = 0;
                    symbol += 1;
                }
                if (repeat < 3) break;
            }
        }
        if (remaining < threshold) {
            if (remaining <= 1) break;
            var hb: u32 = 0;
            var v: i32 = remaining;
            while (v > 0) : (v >>= 1) hb += 1;
            nb_bits = hb;
            threshold = @as(i32, 1) << @intCast(nb_bits - 1);
        }
    }
    if (remaining != 1) return null;
    if (symbol == 0) return null;
    out_max_symbol.* = symbol - 1;
    out_accuracy_log.* = accuracy_log;
    return (br.pos * 8 - br.bitcnt + 7) / 8;
}

const ll_default = [36]i16{ 4, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 2, 1, 1, 1, 1, 1, -1, -1, -1, -1 };
const ml_default = [53]i16{ 1, 4, 3, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -1, -1, -1, -1, -1, -1, -1 };
const of_default = [29]i16{ 1, 1, 1, 1, 1, 1, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -1, -1, -1, -1, -1 };
const ll_base = [36]u32{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 18, 20, 22, 24, 28, 32, 40, 48, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32768, 65536 };
const ll_extra = [36]u32{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 3, 3, 4, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 };
const ml_base = [53]u32{ 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 37, 39, 41, 43, 47, 51, 59, 67, 83, 99, 131, 259, 515, 1027, 2051, 4099, 8195, 16387, 32771, 65539 };
const ml_extra = [53]u32{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 3, 3, 4, 4, 5, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 };

const HuffTable = struct {
    max_bits: u32 = 0,
    symbol: [4096]u8 = @splat(0),
    num_bits: [4096]u8 = @splat(0),
    fn buildFromWeights(self: *HuffTable, weights: [*]const u8, nweights: usize) bool {
        var sum: u32 = 0;
        for (0..nweights) |i| {
            if (weights[i] > 0) sum += @as(u32, 1) << @intCast(weights[i] - 1);
        }
        if (sum == 0) return false;
        var max_bits: u32 = 0;
        var v: u32 = 1;
        while (v <= sum) : (v <<= 1) max_bits += 1;
        if (max_bits > 12) return false;
        const total = @as(u32, 1) << @intCast(max_bits);
        const rest = total - sum;
        if (rest == 0 or (rest & (rest - 1)) != 0) return false;
        var last_weight: u32 = 0;
        var r: u32 = rest;
        while (r > 0) : (r >>= 1) last_weight += 1;
        self.max_bits = max_bits;
        var code: u32 = 0;
        var w: u32 = 1;
        while (w <= max_bits) : (w += 1) {
            const nb: u32 = max_bits + 1 - w;
            const span: u32 = @as(u32, 1) << @intCast(max_bits - nb);
            for (0..nweights + 1) |s| {
                const sw: u32 = if (s < nweights) weights[s] else last_weight;
                if (sw != w) continue;
                if (code + span > total) return false;
                for (0..span) |k| {
                    self.symbol[code + k] = @intCast(s);
                    self.num_bits[code + k] = @intCast(nb);
                }
                code += span;
            }
        }
        return code == total;
    }
    fn decode(self: *const HuffTable, br: *RevBitReader) ?u8 {
        if (br.bits_left < self.max_bits) {
            if (br.bits_left == 0) return null;
        }
        const idx = br.peek(self.max_bits);
        const nb = self.num_bits[idx];
        if (nb == 0 or nb > br.bits_left) return null;
        _ = br.read(nb);
        return self.symbol[idx];
    }
};

fn readHuffmanTable(data: [*]const u8, len: usize, table: *HuffTable) ?usize {
    return readHuffmanTableMode(data, len, table, false);
}
fn readHuffmanTableMode(data: [*]const u8, len: usize, table: *HuffTable, legacy: bool) ?usize {
    if (len == 0) return null;
    const header = data[0];
    if (legacy and header >= 242) {
        const nb_ones = [14]usize{ 1, 2, 3, 4, 7, 8, 15, 16, 31, 32, 63, 64, 127, 128 };
        var weights: [256]u8 = @splat(0);
        const n = nb_ones[header - 242];
        for (0..n) |i| weights[i] = 1;
        if (!table.buildFromWeights(&weights, n)) return null;
        return 1;
    }
    var weights: [256]u8 = @splat(0);
    if (header >= 128) {
        const nweights: usize = header - 127;
        const need = 1 + (nweights + 1) / 2;
        if (need > len) return null;
        for (0..nweights) |i| {
            const byte = data[1 + i / 2];
            weights[i] = if (i % 2 == 0) byte >> 4 else byte & 0x0f;
        }
        if (!table.buildFromWeights(&weights, nweights)) return null;
        return need;
    }
    const fse_len: usize = header;
    if (1 + fse_len > len) return null;
    var counts: [256]i16 = @splat(0);
    var max_symbol: usize = 0;
    var accuracy_log: u32 = 0;
    const used = readFseCounts(data + 1, fse_len, 6, 255, &counts, &max_symbol, &accuracy_log) orelse return null;
    var fse = FseTable{};
    if (!fse.build(&counts, max_symbol, accuracy_log)) return null;
    var br = RevBitReader.init(data + 1 + used, fse_len - used) orelse return null;
    var state1: usize = br.read(accuracy_log);
    var state2: usize = br.read(accuracy_log);
    var n: usize = 0;
    while (true) {
        if (n >= 255) return null;
        weights[n] = @intCast(fse.symbol[state1]);
        n += 1;
        if (br.bits_left < fse.num_bits[state1]) {
            if (n >= 255) return null;
            weights[n] = @intCast(fse.symbol[state2]);
            n += 1;
            break;
        }
        state1 = fse.baseline[state1] + br.read(fse.num_bits[state1]);
        if (n >= 255) return null;
        weights[n] = @intCast(fse.symbol[state2]);
        n += 1;
        if (br.bits_left < fse.num_bits[state2]) {
            if (n >= 255) return null;
            weights[n] = @intCast(fse.symbol[state1]);
            n += 1;
            break;
        }
        state2 = fse.baseline[state2] + br.read(fse.num_bits[state2]);
    }
    if (!table.buildFromWeights(&weights, n)) return null;
    return 1 + fse_len;
}

const ZstdState = struct {
    huff: ?HuffTable = null,
    ll_fse: ?FseTable = null,
    ml_fse: ?FseTable = null,
    of_fse: ?FseTable = null,
    repeat: [3]usize = .{ 1, 4, 8 },
};

const ZstdDict = struct {
    id: u32 = 0,
    content: ?[*]const u8 = null,
    content_len: usize = 0,
    state: ZstdState = .{},
    has_state: bool = false,
};
fn zstdBlock(data: [*]const u8, len: usize, out: *OutBuf, state: *ZstdState, window_size: usize, frame_start: usize, legacy: bool, dict: ?*const ZstdDict) bool {
    if (len == 0) return false;
    var lit_type: u32 = data[0] & 3;
    var size_format: u32 = (data[0] >> 2) & 3;
    var regen_size: usize = 0;
    var comp_size: usize = 0;
    var header_len: usize = 0;
    if (legacy) {
        const legacy_type: u32 = data[0] >> 6;
        lit_type = switch (legacy_type) { 0 => 2, 1 => 3, 2 => 0, else => 1 };
        if (legacy_type == 2 or legacy_type == 3) {
            if ((data[0] & 0x20) == 0) {
                header_len = 1;
                regen_size = data[0] & 0x1f;
            } else if ((data[0] & 0x10) == 0) {
                if (len < 2) return false;
                header_len = 2;
                regen_size = (@as(usize, data[0] & 0x0f) << 8) | data[1];
            } else {
                if (len < 3) return false;
                header_len = 3;
                regen_size = (@as(usize, data[0] & 0x0f) << 16) | (@as(usize, data[1]) << 8) | data[2];
            }
            comp_size = regen_size;
        } else {
            const fmt: u32 = (data[0] >> 4) & 3;
            size_format = if (fmt == 1) 0 else 1;
            if (fmt == 0 or fmt == 1) {
                if (len < 3) return false;
                header_len = 3;
                const v: usize = (@as(usize, data[0] & 0x0f) << 16) | (@as(usize, data[1]) << 8) | data[2];
                regen_size = v >> 10;
                comp_size = v & 0x3ff;
            } else if (fmt == 2) {
                if (len < 4) return false;
                header_len = 4;
                const v: usize = (@as(usize, data[0] & 0x0f) << 24) | (@as(usize, data[1]) << 16) | (@as(usize, data[2]) << 8) | data[3];
                regen_size = v >> 14;
                comp_size = v & 0x3fff;
            } else {
                if (len < 5) return false;
                header_len = 5;
                const v: usize = (@as(usize, data[0] & 0x0f) << 32) | (@as(usize, data[1]) << 24) | (@as(usize, data[2]) << 16) | (@as(usize, data[3]) << 8) | data[4];
                regen_size = v >> 18;
                comp_size = v & 0x3ffff;
            }
        }
    } else if (lit_type == 0 or lit_type == 1) {
        if (size_format == 0 or size_format == 2) {
            header_len = 1;
            regen_size = data[0] >> 3;
        } else if (size_format == 1) {
            if (len < 2) return false;
            header_len = 2;
            regen_size = (data[0] >> 4) | (@as(usize, data[1]) << 4);
        } else {
            if (len < 3) return false;
            header_len = 3;
            regen_size = (data[0] >> 4) | (@as(usize, data[1]) << 4) | (@as(usize, data[2]) << 12);
        }
        comp_size = regen_size;
    } else {
        if (size_format == 0 or size_format == 1) {
            if (len < 3) return false;
            header_len = 3;
            const v: usize = (@as(usize, data[0]) >> 4) | (@as(usize, data[1]) << 4) | (@as(usize, data[2]) << 12);
            regen_size = v & 0x3ff;
            comp_size = v >> 10;
        } else if (size_format == 2) {
            if (len < 4) return false;
            header_len = 4;
            const v: usize = (@as(usize, data[0]) >> 4) | (@as(usize, data[1]) << 4) | (@as(usize, data[2]) << 12) | (@as(usize, data[3]) << 20);
            regen_size = v & 0x3fff;
            comp_size = v >> 14;
        } else {
            if (len < 5) return false;
            header_len = 5;
            const v: usize = (@as(usize, data[0]) >> 4) | (@as(usize, data[1]) << 4) | (@as(usize, data[2]) << 12) | (@as(usize, data[3]) << 20) | (@as(usize, data[4]) << 28);
            regen_size = v & 0x3ffff;
            comp_size = v >> 18;
        }
    }
    if (header_len + comp_size > len and lit_type != 1) return false;
    if (lit_type == 1 and header_len + 1 > len) return false;
    const literals_raw = c.malloc(@max(regen_size, 1)) orelse return false;
    const literals: [*]u8 = @ptrCast(literals_raw);
    defer c.free(literals);
    var lit_pos: usize = header_len;
    if (lit_type == 0) {
        _ = c.memcpy(literals, data + lit_pos, regen_size);
        lit_pos += regen_size;
    } else if (lit_type == 1) {
        _ = c.memset(literals, data[lit_pos], regen_size);
        lit_pos += 1;
    } else {
        var stream_start = lit_pos;
        if (lit_type == 2) {
            var table = HuffTable{};
            const used = readHuffmanTableMode(data + stream_start, comp_size, &table, legacy) orelse return false;
            state.huff = table;
            stream_start += used;
        } else {
            if (state.huff == null) return false;
        }
        const table = state.huff.?;
        const streams_len = header_len + comp_size - stream_start;
        if (size_format == 0) {
            var br = RevBitReader.init(data + stream_start, streams_len) orelse return false;
            for (0..regen_size) |i| {
                literals[i] = table.decode(&br) orelse return false;
            }
            if (br.bits_left != 0) return false;
        } else {
            if (streams_len < 6) return false;
            const s1: usize = data[stream_start] | (@as(usize, data[stream_start + 1]) << 8);
            const s2: usize = data[stream_start + 2] | (@as(usize, data[stream_start + 3]) << 8);
            const s3: usize = data[stream_start + 4] | (@as(usize, data[stream_start + 5]) << 8);
            if (6 + s1 + s2 + s3 > streams_len) return false;
            const s4 = streams_len - 6 - s1 - s2 - s3;
            const sizes = [4]usize{ s1, s2, s3, s4 };
            const per = (regen_size + 3) / 4;
            var offset = stream_start + 6;
            for (0..4) |s| {
                const count: usize = if (s < 3) @min(per, regen_size - s * per) else regen_size - 3 * per;
                var br = RevBitReader.init(data + offset, sizes[s]) orelse return false;
                for (0..count) |i| {
                    literals[s * per + i] = table.decode(&br) orelse return false;
                }
                if (br.bits_left != 0) return false;
                offset += sizes[s];
            }
        }
        lit_pos = header_len + comp_size;
    }
    if (lit_pos >= len) return false;
    var seq_count: usize = 0;
    var pos = lit_pos;
    const b0 = data[pos];
    pos += 1;
    if (b0 == 0) {
        seq_count = 0;
    } else if (b0 < 128) {
        seq_count = b0;
    } else if (b0 < 255) {
        if (pos >= len) return false;
        seq_count = ((@as(usize, b0 - 128)) << 8) + data[pos];
        pos += 1;
    } else {
        if (pos + 2 > len) return false;
        seq_count = @as(usize, data[pos]) + (@as(usize, data[pos + 1]) << 8) + 0x7f00;
        pos += 2;
    }
    if (seq_count == 0) {
        if (pos != len) return false;
        return out.append(literals, regen_size);
    }
    if (pos >= len) return false;
    const modes = data[pos];
    pos += 1;
    if ((modes & 3) != 0) return false;
    var ll_mode: u32 = modes >> 6;
    var of_mode: u32 = (modes >> 4) & 3;
    var ml_mode: u32 = (modes >> 2) & 3;
    if (legacy) {
        const map = struct { fn f(m: u32) u32 { return if (m == 2) 3 else if (m == 3) 2 else m; } }.f;
        ll_mode = map(ll_mode);
        of_mode = map(of_mode);
        ml_mode = map(ml_mode);
    }
    var ll_table = FseTable{};
    var ml_table = FseTable{};
    var of_table = FseTable{};
    var ll_rle: i32 = -1;
    var ml_rle: i32 = -1;
    var of_rle: i32 = -1;
    const specs = [3]struct { mode: u32, max_log: u32, max_sym: usize, which: u32 }{
        .{ .mode = ll_mode, .max_log = 9, .max_sym = 35, .which = 0 },
        .{ .mode = of_mode, .max_log = 8, .max_sym = 31, .which = 1 },
        .{ .mode = ml_mode, .max_log = 9, .max_sym = 52, .which = 2 },
    };
    for (specs) |spec| {
        var table: *FseTable = undefined;
        var rle: *i32 = undefined;
        if (spec.which == 0) {
            table = &ll_table;
            rle = &ll_rle;
        } else if (spec.which == 1) {
            table = &of_table;
            rle = &of_rle;
        } else {
            table = &ml_table;
            rle = &ml_rle;
        }
        if (spec.mode == 0) {
            const ok = switch (spec.which) {
                0 => table.build(&ll_default, 35, 6),
                1 => table.build(&of_default, 28, 5),
                else => table.build(&ml_default, 52, 6),
            };
            if (!ok) return false;
        } else if (spec.mode == 1) {
            if (pos >= len) return false;
            rle.* = data[pos];
            pos += 1;
            if (rle.* > @as(i32, @intCast(spec.max_sym))) return false;
        } else if (spec.mode == 2) {
            var counts: [256]i16 = @splat(0);
            var max_symbol: usize = 0;
            var accuracy_log: u32 = 0;
            const used = readFseCounts(data + pos, len - pos, spec.max_log, spec.max_sym, &counts, &max_symbol, &accuracy_log) orelse return false;
            pos += used;
            if (!table.build(&counts, max_symbol, accuracy_log)) return false;
        } else {
            const saved = switch (spec.which) {
                0 => state.ll_fse,
                1 => state.of_fse,
                else => state.ml_fse,
            };
            if (saved == null) return false;
            table.* = saved.?;
        }
        if (spec.mode != 1) {
            switch (spec.which) {
                0 => state.ll_fse = ll_table,
                1 => state.of_fse = of_table,
                else => state.ml_fse = ml_table,
            }
        }
    }
    var br = RevBitReader.init(data + pos, len - pos) orelse return false;
    var ll_state: usize = if (ll_rle >= 0) 0 else br.read(ll_table.accuracy_log);
    var of_state: usize = if (of_rle >= 0) 0 else br.read(of_table.accuracy_log);
    var ml_state: usize = if (ml_rle >= 0) 0 else br.read(ml_table.accuracy_log);
    var lit_index: usize = 0;
    for (0..seq_count) |seq_i| {
        const ll_code: usize = if (ll_rle >= 0) @intCast(ll_rle) else ll_table.symbol[ll_state];
        const of_code: usize = if (of_rle >= 0) @intCast(of_rle) else of_table.symbol[of_state];
        const ml_code: usize = if (ml_rle >= 0) @intCast(ml_rle) else ml_table.symbol[ml_state];
        if (ll_code > 35 or ml_code > 52 or of_code > 31) return false;
        const of_value: usize = (@as(usize, 1) << @intCast(of_code)) + br.read(@intCast(of_code));
        var ml_baseline: usize = ml_base[ml_code];
        if (legacy and ml_code >= 44) ml_baseline -= 1;
        const match_len = ml_baseline + br.read(ml_extra[ml_code]);
        const lit_len = ll_base[ll_code] + br.read(ll_extra[ll_code]);
        if (seq_i + 1 < seq_count) {
            if (ll_rle < 0) ll_state = ll_table.baseline[ll_state] + br.read(ll_table.num_bits[ll_state]);
            if (ml_rle < 0) ml_state = ml_table.baseline[ml_state] + br.read(ml_table.num_bits[ml_state]);
            if (of_rle < 0) of_state = of_table.baseline[of_state] + br.read(of_table.num_bits[of_state]);
        }
        if (lit_len > regen_size - lit_index) return false;
        if (!out.append(literals + lit_index, lit_len)) return false;
        lit_index += lit_len;
        var offset: usize = 0;
        if (of_value > 3) {
            offset = of_value - 3;
            state.repeat[2] = state.repeat[1];
            state.repeat[1] = state.repeat[0];
            state.repeat[0] = offset;
        } else if (legacy and lit_len == 0) {
            if (of_value == 1) {
                offset = state.repeat[1];
                state.repeat[1] = state.repeat[0];
                state.repeat[0] = offset;
            } else if (of_value == 2) {
                return false;
            } else {
                offset = state.repeat[0];
            }
        } else {
            var idx: usize = of_value - 1;
            if (lit_len == 0) {
                if (of_value == 3) {
                    if (state.repeat[0] == 0) return false;
                    offset = state.repeat[0] - 1;
                    if (offset == 0) return false;
                    state.repeat[2] = state.repeat[1];
                    state.repeat[1] = state.repeat[0];
                    state.repeat[0] = offset;
                    idx = 3;
                } else {
                    idx = of_value;
                }
            }
            if (idx < 3) {
                offset = state.repeat[idx];
                if (idx == 1) {
                    state.repeat[1] = state.repeat[0];
                    state.repeat[0] = offset;
                } else if (idx == 2) {
                    state.repeat[2] = state.repeat[1];
                    state.repeat[1] = state.repeat[0];
                    state.repeat[0] = offset;
                }
            }
        }
        const dict_len: usize = if (dict) |d| d.content_len else 0;
        const produced: usize = out.total() - frame_start;
        const max_allowed = @min(window_size, produced);
        if (offset == 0 or offset > dict_len + max_allowed) return false;
        if (offset <= max_allowed) {
            if (!out.copyFrom(offset, match_len)) return false;
        } else {
            if (!out.copyFromHistory(dict.?.content.?, dict_len, max_allowed, offset, match_len)) return false;
        }
    }
    if (br.bits_left != 0) return false;
    if (lit_index < regen_size) {
        if (!out.append(literals + lit_index, regen_size - lit_index)) return false;
    }
    return true;
}

fn xxh64(data: [*]const u8, len: usize) u64 {
    const p1: u64 = 11400714785074694791;
    const p2: u64 = 14029467366897019727;
    const p3: u64 = 1609587929392839161;
    const p4: u64 = 9650029242287828579;
    const p5: u64 = 2870177450012600261;
    const rotl = struct {
        fn f(x: u64, r: u6) u64 {
            return (x << r) | (x >> @intCast(64 - @as(u32, r)));
        }
    }.f;
    const load64 = struct {
        fn f(p: [*]const u8) u64 {
            var v: u64 = 0;
            for (0..8) |i| v |= @as(u64, p[i]) << @intCast(i * 8);
            return v;
        }
    }.f;
    const load32 = struct {
        fn f(p: [*]const u8) u64 {
            var v: u64 = 0;
            for (0..4) |i| v |= @as(u64, p[i]) << @intCast(i * 8);
            return v;
        }
    }.f;
    var pos: usize = 0;
    var h: u64 = 0;
    if (len >= 32) {
        var v1: u64 = p1 +% p2;
        var v2: u64 = p2;
        var v3: u64 = 0;
        var v4: u64 = 0 -% p1;
        while (pos + 32 <= len) : (pos += 32) {
            v1 = rotl(v1 +% load64(data + pos) *% p2, 31) *% p1;
            v2 = rotl(v2 +% load64(data + pos + 8) *% p2, 31) *% p1;
            v3 = rotl(v3 +% load64(data + pos + 16) *% p2, 31) *% p1;
            v4 = rotl(v4 +% load64(data + pos + 24) *% p2, 31) *% p1;
        }
        h = rotl(v1, 1) +% rotl(v2, 7) +% rotl(v3, 12) +% rotl(v4, 18);
        const merge = struct {
            fn f(acc: u64, v: u64, pp1: u64, pp2: u64) u64 {
                const vv = rotl(v *% pp2, 31) *% pp1;
                return (acc ^ vv) *% pp1 +% 9650029242287828579;
            }
        }.f;
        h = merge(h, v1, p1, p2);
        h = merge(h, v2, p1, p2);
        h = merge(h, v3, p1, p2);
        h = merge(h, v4, p1, p2);
    } else {
        h = p5;
    }
    h +%= len;
    while (pos + 8 <= len) : (pos += 8) {
        const k = rotl(load64(data + pos) *% p2, 31) *% p1;
        h ^= k;
        h = rotl(h, 27) *% p1 +% p4;
    }
    if (pos + 4 <= len) {
        h ^= load32(data + pos) *% p1;
        h = rotl(h, 23) *% p2 +% p3;
        pos += 4;
    }
    while (pos < len) : (pos += 1) {
        h ^= @as(u64, data[pos]) *% p5;
        h = rotl(h, 11) *% p1;
    }
    h ^= h >> 33;
    h *%= p2;
    h ^= h >> 29;
    h *%= p3;
    h ^= h >> 32;
    return h;
}

fn parseZstdDict(data: [*]const u8, len: usize, dict: *ZstdDict) bool {
    dict.* = .{};
    if (len >= 4 and data[0] == 0x37 and data[1] == 0xa4 and data[2] == 0x30 and data[3] == 0xec) {
        if (len < 8) return false;
        dict.id = @as(u32, data[4]) | (@as(u32, data[5]) << 8) | (@as(u32, data[6]) << 16) | (@as(u32, data[7]) << 24);
        if (dict.id == 0) return false;
        var pos: usize = 8;
        var huff = HuffTable{};
        const hused = readHuffmanTable(data + pos, len - pos, &huff) orelse return false;
        pos += hused;
        dict.state.huff = huff;
        const specs = [3]struct { max_log: u32, max_sym: usize, which: u32 }{
            .{ .max_log = 8, .max_sym = 31, .which = 1 },
            .{ .max_log = 9, .max_sym = 52, .which = 2 },
            .{ .max_log = 9, .max_sym = 35, .which = 0 },
        };
        for (specs) |spec| {
            var counts: [256]i16 = @splat(0);
            var max_symbol: usize = 0;
            var accuracy_log: u32 = 0;
            const used = readFseCounts(data + pos, len - pos, spec.max_log, spec.max_sym, &counts, &max_symbol, &accuracy_log) orelse return false;
            pos += used;
            var table = FseTable{};
            if (!table.build(&counts, max_symbol, accuracy_log)) return false;
            switch (spec.which) {
                0 => dict.state.ll_fse = table,
                1 => dict.state.of_fse = table,
                else => dict.state.ml_fse = table,
            }
        }
        if (len - pos < 12) return false;
        for (0..3) |i| {
            const v: usize = @as(usize, data[pos + i * 4]) | (@as(usize, data[pos + i * 4 + 1]) << 8) | (@as(usize, data[pos + i * 4 + 2]) << 16) | (@as(usize, data[pos + i * 4 + 3]) << 24);
            if (v == 0) return false;
            dict.state.repeat[i] = v;
        }
        pos += 12;
        dict.content = data + pos;
        dict.content_len = len - pos;
        for (0..3) |i| if (dict.state.repeat[i] > dict.content_len) return false;
        dict.has_state = true;
        return true;
    }
    dict.content = data;
    dict.content_len = len;
    return true;
}
pub fn zstdDecompress(data: [*]const u8, len: usize, out: *OutBuf) bool {
    return zstdDecompressDict(data, len, out, null);
}
pub fn zstdDecompressDict(data: [*]const u8, len: usize, out: *OutBuf, dict: ?*const ZstdDict) bool {
    if (dict) |d| {
        if (d.content == null and d.content_len != 0) return false;
        if (d.content_len > max_output) return false;
    }
    const saved_retain: ?usize = if (out.sink) |sink| sink.retain else null;
    defer if (out.sink) |sink| {
        sink.retain = saved_retain.?;
    };
    var pos: usize = 0;
    var any_frame = false;
    while (pos < len) {
        if (len - pos < 4) return false;
        const magic: u32 = @as(u32, data[pos]) | (@as(u32, data[pos + 1]) << 8) | (@as(u32, data[pos + 2]) << 16) | (@as(u32, data[pos + 3]) << 24);
        pos += 4;
        if (magic >= 0x184d2a50 and magic <= 0x184d2a5f) {
            if (len - pos < 4) return false;
            const size: usize = @as(usize, data[pos]) | (@as(usize, data[pos + 1]) << 8) | (@as(usize, data[pos + 2]) << 16) | (@as(usize, data[pos + 3]) << 24);
            pos += 4;
            if (size > len - pos) return false;
            pos += size;
            any_frame = true;
            continue;
        }
        var legacy = false;
        if (magic == 0xfd2fb528) {
        } else if (magic >= 0xfd2fb522 and magic <= 0xfd2fb527) {
            legacy = true;
        } else if (data[pos - 4] == 0xfd and data[pos - 3] == 0x2f and data[pos - 2] == 0xb5 and data[pos - 1] == 0x1e) {
            legacy = true;
        } else return false;
        if (pos >= len) return false;
        const descriptor = data[pos];
        pos += 1;
        if ((descriptor & 0x08) != 0) return false;
        const fcs_flag: u32 = descriptor >> 6;
        const single_segment = (descriptor & 0x20) != 0;
        const checksum_flag = (descriptor & 0x04) != 0;
        const dict_flag: u32 = descriptor & 3;
        var window_size: usize = 0;
        if (!single_segment) {
            if (pos >= len) return false;
            const wd = data[pos];
            pos += 1;
            const exponent: u32 = wd >> 3;
            const mantissa: u32 = wd & 7;
            const window_log: u32 = 10 + exponent;
            if (window_log > 41) return false;
            const window_base: u64 = @as(u64, 1) << @intCast(window_log);
            const window_wide: u64 = window_base + (window_base / 8) * mantissa;
            if (window_wide > max_output) return false;
            window_size = @intCast(window_wide);
        }
        const dict_size: usize = switch (dict_flag) {
            0 => 0,
            1 => 1,
            2 => 2,
            else => 4,
        };
        if (dict_size > len - pos) return false;
        var dict_id: u32 = 0;
        for (0..dict_size) |i| dict_id |= @as(u32, data[pos + i]) << @intCast(i * 8);
        pos += dict_size;
        if (dict_id != 0) {
            if (dict == null or dict.?.id != dict_id) return false;
        }
        var fcs_size: usize = 0;
        if (fcs_flag == 0) {
            fcs_size = if (single_segment) 1 else 0;
        } else if (fcs_flag == 1) {
            fcs_size = 2;
        } else if (fcs_flag == 2) {
            fcs_size = 4;
        } else {
            fcs_size = 8;
        }
        if (fcs_size > len - pos) return false;
        var content_size: ?usize = null;
        if (fcs_size > 0) {
            var v: u64 = 0;
            for (0..fcs_size) |i| v |= @as(u64, data[pos + i]) << @intCast(i * 8);
            if (fcs_flag == 1) v += 256;
            if (v > max_output) return false;
            content_size = @intCast(v);
            pos += fcs_size;
        }
        if (single_segment) {
            window_size = content_size orelse return false;
        }
        const block_max = @min(window_size, 128 * 1024);
        const frame_start = out.total();
        var frame_hash = Xxh64{};
        out.hash = &frame_hash;
        defer out.hash = null;
        if (out.sink) |sink| sink.retain = @max(window_size, 2);
        var state = ZstdState{};
        if (dict) |d| {
            if (d.has_state) state = d.state;
        }
        var legacy_checksum: u32 = 0;
        var have_legacy_checksum = false;
        while (true) {
            if (len - pos < 3) return false;
            var last = false;
            var block_type: u32 = 0;
            var block_size: usize = 0;
            if (legacy) {
                const bh: usize = (@as(usize, data[pos]) << 16) | (@as(usize, data[pos + 1]) << 8) | data[pos + 2];
                pos += 3;
                const legacy_type: u32 = @intCast(bh >> 22);
                block_size = bh & 0x3fffff;
                if (legacy_type == 3) {
                    legacy_checksum = @intCast(block_size);
                    have_legacy_checksum = true;
                    break;
                }
                block_type = switch (legacy_type) { 0 => 2, 1 => 0, else => 1 };
            } else {
                const bh: usize = @as(usize, data[pos]) | (@as(usize, data[pos + 1]) << 8) | (@as(usize, data[pos + 2]) << 16);
                pos += 3;
                last = (bh & 1) != 0;
                block_type = @intCast((bh >> 1) & 3);
                block_size = bh >> 3;
                if (block_type == 3) return false;
            }
            if (block_type != 1 and block_size > len - pos) return false;
            if (block_type == 1 and (len - pos < 1 or block_size > block_max)) return false;
            if (block_type == 0) {
                if (block_size > block_max) return false;
                if (!out.append(data + pos, block_size)) return false;
                pos += block_size;
            } else if (block_type == 1) {
                if (!out.appendRepeat(data[pos], block_size)) return false;
                pos += 1;
            } else {
                const before = out.total();
                if (!zstdBlock(data + pos, block_size, out, &state, window_size, frame_start, legacy, dict)) return false;
                if (out.total() - before > block_max) return false;
                pos += block_size;
            }
            if (last) break;
        }
        if (legacy and checksum_flag) {
            if (!have_legacy_checksum) return false;
            const hash22: u32 = @intCast((frame_hash.digest() >> 11) & 0x3fffff);
            if (hash22 != legacy_checksum) return false;
        }
        if (content_size) |cs| {
            if (out.total() - frame_start != cs) return false;
        }
        if (checksum_flag and !legacy) {
            if (len - pos < 4) return false;
            const stored: u32 = @as(u32, data[pos]) | (@as(u32, data[pos + 1]) << 8) | (@as(u32, data[pos + 2]) << 16) | (@as(u32, data[pos + 3]) << 24);
            pos += 4;
            const hash: u32 = @truncate(frame_hash.digest());
            if (hash != stored) return false;
        }
        any_frame = true;
    }
    return any_frame;
}

const PullReader = struct {
    ctx: ?*anyopaque = null,
    read_fn: SourceReadFn,
    buf: [8192]u8 = @splat(0),
    pos: usize = 0,
    len: usize = 0,
    eof: bool = false,
    failed: bool = false,
    fn fillMore(self: *PullReader) bool {
        if (self.pos < self.len) return true;
        if (self.eof) return false;
        const n = self.read_fn(self.ctx, &self.buf, self.buf.len);
        if (n < 0 or n > @as(isize, @intCast(self.buf.len))) {
            self.failed = true;
            self.eof = true;
            return false;
        }
        if (n == 0) {
            self.eof = true;
            return false;
        }
        self.pos = 0;
        self.len = @intCast(n);
        return true;
    }
    fn readExact(self: *PullReader, dst: [*]u8, n: usize) bool {
        var off: usize = 0;
        while (off < n) {
            if (!self.fillMore()) return false;
            const take = @min(n - off, self.len - self.pos);
            _ = c.memcpy(dst + off, &self.buf[self.pos], take);
            self.pos += take;
            off += take;
        }
        return true;
    }
    fn readByte(self: *PullReader) ?u8 {
        if (!self.fillMore()) return null;
        const b = self.buf[self.pos];
        self.pos += 1;
        return b;
    }
    fn skip(self: *PullReader, n_in: usize) bool {
        var n = n_in;
        while (n > 0) {
            if (!self.fillMore()) return false;
            const take = @min(n, self.len - self.pos);
            self.pos += take;
            n -= take;
        }
        return true;
    }
    fn copyTo(self: *PullReader, out: *OutBuf, n_in: usize) bool {
        var n = n_in;
        while (n > 0) {
            if (!self.fillMore()) return false;
            const take = @min(n, self.len - self.pos);
            if (!out.append(self.buf[self.pos..].ptr, take)) return false;
            self.pos += take;
            n -= take;
        }
        return true;
    }
};

fn streamLimit(limit: usize) usize {
    if (limit == 0) return abi.atomicLoadUsize(&default_max_output);
    return @min(limit, max_output);
}
fn streamMaxWindow(max_window: usize) usize {
    if (max_window == 0) return 64 * 1024 * 1024;
    return @min(max_window, max_output);
}
pub fn brotliStreamDecode(ctx: ?*anyopaque, read_fn: SourceReadFn, sink: *OutSink, dict_prefix: ?[*]const u8, dict_len: usize, max_window_in: usize, limit: usize) StreamResult {
    if (dict_len > max_output) return .invalid;
    if (dict_prefix == null and dict_len != 0) return .invalid;
    const saved_retain = sink.retain;
    defer sink.retain = saved_retain;
    const max_window = streamMaxWindow(max_window_in);
    var shared = BrotliSharedDict{ .prefix = dict_prefix, .prefix_len = dict_len };
    var out = OutBuf{ .sink = sink, .limit = streamLimit(limit), .limit_set = true };
    defer out.deinit();
    var br = BitReader{ .data = "", .len = 0, .src_ctx = ctx, .src_read = read_fn };
    defer br.deinit();
    if (!brotliDecode(&br, &out, &shared, max_window)) {
        if (out.limit_exceeded) return .limit;
        if (out.sink_failed or br.src_failed) return .aborted;
        return .invalid;
    }
    if (!out.flushAll()) return if (out.limit_exceeded) .limit else .aborted;
    return .ok;
}

pub fn zstdStreamDecode(ctx: ?*anyopaque, read_fn: SourceReadFn, sink: *OutSink, dict_data: ?[*]const u8, dict_len: usize, max_window_in: usize, limit: usize) StreamResult {
    if (dict_len > max_output) return .invalid;
    if (dict_data == null and dict_len != 0) return .invalid;
    const saved_retain = sink.retain;
    defer sink.retain = saved_retain;
    const max_window = streamMaxWindow(max_window_in);
    var dict = ZstdDict{};
    var dict_ptr: ?*const ZstdDict = null;
    if (dict_data) |d| {
        if (!parseZstdDict(d, dict_len, &dict)) return .invalid;
        dict_ptr = &dict;
    }
    var out = OutBuf{ .sink = sink, .limit = streamLimit(limit), .limit_set = true };
    defer out.deinit();
    var reader = PullReader{ .ctx = ctx, .read_fn = read_fn };
    var any_frame = false;
    while (true) {
        const first = reader.readByte() orelse {
            if (reader.failed) return .aborted;
            if (!any_frame) return .invalid;
            break;
        };
        var magic_buf: [4]u8 = @splat(0);
        magic_buf[0] = first;
        if (!reader.readExact(magic_buf[1..].ptr, 3)) return if (reader.failed) .aborted else .invalid;
        const magic: u32 = @as(u32, magic_buf[0]) | (@as(u32, magic_buf[1]) << 8) | (@as(u32, magic_buf[2]) << 16) | (@as(u32, magic_buf[3]) << 24);
        if (magic >= 0x184d2a50 and magic <= 0x184d2a5f) {
            var size_buf: [4]u8 = @splat(0);
            if (!reader.readExact(&size_buf, 4)) return if (reader.failed) .aborted else .invalid;
            const size: usize = @as(usize, size_buf[0]) | (@as(usize, size_buf[1]) << 8) | (@as(usize, size_buf[2]) << 16) | (@as(usize, size_buf[3]) << 24);
            if (!reader.skip(size)) return if (reader.failed) .aborted else .invalid;
            any_frame = true;
            continue;
        }
        var legacy = false;
        if (magic == 0xfd2fb528) {
        } else if (magic >= 0xfd2fb522 and magic <= 0xfd2fb527) {
            legacy = true;
        } else if (magic_buf[0] == 0xfd and magic_buf[1] == 0x2f and magic_buf[2] == 0xb5 and magic_buf[3] == 0x1e) {
            legacy = true;
        } else return .invalid;
        const descriptor = reader.readByte() orelse return if (reader.failed) .aborted else .invalid;
        if ((descriptor & 0x08) != 0) return .invalid;
        const fcs_flag: u32 = descriptor >> 6;
        const single_segment = (descriptor & 0x20) != 0;
        const checksum_flag = (descriptor & 0x04) != 0;
        const dict_flag: u32 = descriptor & 3;
        var window_size: usize = 0;
        if (!single_segment) {
            const wd = reader.readByte() orelse return if (reader.failed) .aborted else .invalid;
            const exponent: u32 = wd >> 3;
            const mantissa: u32 = wd & 7;
            const window_log: u32 = 10 + exponent;
            if (window_log > 41) return .invalid;
            const window_base: u64 = @as(u64, 1) << @intCast(window_log);
            const window_wide: u64 = window_base + (window_base / 8) * mantissa;
            if (window_wide > max_window) return .unsupported;
            window_size = @intCast(window_wide);
        }
        const dict_size: usize = switch (dict_flag) {
            0 => 0,
            1 => 1,
            2 => 2,
            else => 4,
        };
        var dict_id: u32 = 0;
        for (0..dict_size) |i| {
            const b = reader.readByte() orelse return if (reader.failed) .aborted else .invalid;
            dict_id |= @as(u32, b) << @intCast(i * 8);
        }
        if (dict_id != 0 and (dict_ptr == null or dict.id != dict_id)) return .invalid;
        var fcs_size: usize = 0;
        if (fcs_flag == 0) {
            fcs_size = if (single_segment) 1 else 0;
        } else if (fcs_flag == 1) {
            fcs_size = 2;
        } else if (fcs_flag == 2) {
            fcs_size = 4;
        } else {
            fcs_size = 8;
        }
        var content_size: ?usize = null;
        if (fcs_size > 0) {
            var v: u64 = 0;
            for (0..fcs_size) |i| {
                const b = reader.readByte() orelse return if (reader.failed) .aborted else .invalid;
                v |= @as(u64, b) << @intCast(i * 8);
            }
            if (fcs_flag == 1) v += 256;
            if (v > max_output) return .unsupported;
            content_size = @intCast(v);
        }
        if (single_segment) window_size = content_size orelse return .invalid;
        if (window_size > max_window) return .unsupported;
        sink.retain = @max(window_size, 2);
        const block_max = @min(window_size, 128 * 1024);
        const frame_start = out.total();
        var frame_hash = Xxh64{};
        out.hash = &frame_hash;
        var state = ZstdState{};
        if (dict_ptr) |d| {
            if (d.has_state) state = d.state;
        }
        var legacy_checksum: u32 = 0;
        var have_legacy_checksum = false;
        var frame_ok = true;
        while (true) {
            var bh_buf: [3]u8 = @splat(0);
            if (!reader.readExact(&bh_buf, 3)) {
                frame_ok = false;
                break;
            }
            var last = false;
            var block_type: u32 = 0;
            var block_size: usize = 0;
            if (legacy) {
                const bh: usize = (@as(usize, bh_buf[0]) << 16) | (@as(usize, bh_buf[1]) << 8) | bh_buf[2];
                const legacy_type: u32 = @intCast(bh >> 22);
                block_size = bh & 0x3fffff;
                if (legacy_type == 3) {
                    legacy_checksum = @intCast(block_size);
                    have_legacy_checksum = true;
                    break;
                }
                block_type = switch (legacy_type) { 0 => 2, 1 => 0, else => 1 };
            } else {
                const bh: usize = @as(usize, bh_buf[0]) | (@as(usize, bh_buf[1]) << 8) | (@as(usize, bh_buf[2]) << 16);
                last = (bh & 1) != 0;
                block_type = @intCast((bh >> 1) & 3);
                block_size = bh >> 3;
                if (block_type == 3) {
                    frame_ok = false;
                    break;
                }
            }
            if (block_type == 0) {
                if (block_size > block_max or !reader.copyTo(&out, block_size)) {
                    frame_ok = false;
                    break;
                }
            } else if (block_type == 1) {
                const b = reader.readByte() orelse {
                    frame_ok = false;
                    break;
                };
                if (block_size > block_max or !out.appendRepeat(b, block_size)) {
                    frame_ok = false;
                    break;
                }
            } else {
                if (block_size == 0 or block_size > 128 * 1024) {
                    frame_ok = false;
                    break;
                }
                const block_raw = c.malloc(block_size) orelse return .oom;
                const block_data: [*]u8 = @ptrCast(block_raw);
                const read_ok = reader.readExact(block_data, block_size);
                var block_ok = false;
                if (read_ok) {
                    const before = out.total();
                    block_ok = zstdBlock(block_data, block_size, &out, &state, window_size, frame_start, legacy, dict_ptr) and out.total() - before <= block_max;
                }
                c.free(block_data);
                if (!block_ok) {
                    frame_ok = false;
                    break;
                }
            }
            if (last) break;
        }
        out.hash = null;
        if (!frame_ok) {
            if (out.limit_exceeded) return .limit;
            if (out.sink_failed or reader.failed) return .aborted;
            return .invalid;
        }
        if (legacy and checksum_flag) {
            if (!have_legacy_checksum) return .invalid;
            const hash22: u32 = @intCast((frame_hash.digest() >> 11) & 0x3fffff);
            if (hash22 != legacy_checksum) return .invalid;
        }
        if (content_size) |cs| {
            if (out.total() - frame_start != cs) return .invalid;
        }
        if (checksum_flag and !legacy) {
            var sum_buf: [4]u8 = @splat(0);
            if (!reader.readExact(&sum_buf, 4)) return if (reader.failed) .aborted else .invalid;
            const stored: u32 = @as(u32, sum_buf[0]) | (@as(u32, sum_buf[1]) << 8) | (@as(u32, sum_buf[2]) << 16) | (@as(u32, sum_buf[3]) << 24);
            if (@as(u32, @truncate(frame_hash.digest())) != stored) return .invalid;
        }
        any_frame = true;
    }
    if (!out.flushAll()) return if (out.limit_exceeded) .limit else .aborted;
    return .ok;
}

pub export fn if_brotli_decompress(data: ?[*]const u8, len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const op = out_ptr orelse return -1;
    const ol = out_len orelse return -1;
    op.* = null;
    ol.* = 0;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    var out = OutBuf{};
    if (!brotliDecompress(d, len, &out)) {
        out.deinit();
        return -1;
    }
    if (out.ptr == null) {
        out.ptr = @ptrCast(c.malloc(1) orelse {
            out.deinit();
            return -1;
        });
    }
    op.* = out.ptr;
    ol.* = out.len;
    return 0;
}

pub export fn if_zstd_decompress(data: ?[*]const u8, len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const op = out_ptr orelse return -1;
    const ol = out_len orelse return -1;
    op.* = null;
    ol.* = 0;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    var out = OutBuf{};
    if (!zstdDecompress(d, len, &out)) {
        out.deinit();
        return -1;
    }
    if (out.ptr == null) {
        out.ptr = @ptrCast(c.malloc(1) orelse {
            out.deinit();
            return -1;
        });
    }
    op.* = out.ptr;
    ol.* = out.len;
    return 0;
}

fn zeroIntoBuf(out_buf: ?[*]u8, out_cap: usize) void {
    if (out_buf) |ob| {
        const n = @min(out_cap, 2147483647);
        if (n != 0) _ = c.memset(ob, 0, n);
    }
}
pub export fn if_brotli_decompress_into(data: ?[*]const u8, len: usize, out_buf: ?[*]u8, out_cap: usize) callconv(.c) c_int {
    zeroIntoBuf(out_buf, out_cap);
    if (out_buf == null and out_cap != 0) return -1;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    var out = OutBuf{ .limit = @min(out_cap, 2147483647), .limit_set = true };
    if (!brotliDecompress(d, len, &out)) {
        out.deinit();
        return -1;
    }
    if (out.len > out_cap or out.len > 2147483647) {
        out.deinit();
        return -1;
    }
    if (out.len > 0) {
        const ob = out_buf orelse {
            out.deinit();
            return -1;
        };
        _ = c.memcpy(ob, out.ptr.?, out.len);
    }
    const n: c_int = @intCast(out.len);
    out.deinit();
    return n;
}

pub export fn if_zstd_decompress_into(data: ?[*]const u8, len: usize, out_buf: ?[*]u8, out_cap: usize) callconv(.c) c_int {
    zeroIntoBuf(out_buf, out_cap);
    if (out_buf == null and out_cap != 0) return -1;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    var out = OutBuf{ .limit = @min(out_cap, 2147483647), .limit_set = true };
    if (!zstdDecompress(d, len, &out)) {
        out.deinit();
        return -1;
    }
    if (out.len > out_cap or out.len > 2147483647) {
        out.deinit();
        return -1;
    }
    if (out.len > 0) {
        const ob = out_buf orelse {
            out.deinit();
            return -1;
        };
        _ = c.memcpy(ob, out.ptr.?, out.len);
    }
    const n: c_int = @intCast(out.len);
    out.deinit();
    return n;
}

pub export fn if_brotli_decompress_with_dictionary(data: ?[*]const u8, len: usize, dict: ?[*]const u8, dict_len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const op = out_ptr orelse return -1;
    const ol = out_len orelse return -1;
    op.* = null;
    ol.* = 0;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    if (dict_len > 64 * 1024 * 1024) return -1;
    if (dict_len > 0 and dict == null) return -1;
    var shared = BrotliSharedDict{ .prefix = dict, .prefix_len = dict_len };
    var out = OutBuf{};
    if (!brotliDecompressShared(d, len, &out, &shared)) {
        out.deinit();
        return -1;
    }
    if (out.ptr == null) {
        out.ptr = @ptrCast(c.malloc(1) orelse {
            out.deinit();
            return -1;
        });
    }
    op.* = out.ptr;
    ol.* = out.len;
    return 0;
}
pub export fn if_brotli_decompress_with_dictionary_into(data: ?[*]const u8, len: usize, dict: ?[*]const u8, dict_len: usize, out_buf: ?[*]u8, out_cap: usize) callconv(.c) c_int {
    zeroIntoBuf(out_buf, out_cap);
    if (out_buf == null and out_cap != 0) return -1;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    if (dict_len > 64 * 1024 * 1024) return -1;
    if (dict_len > 0 and dict == null) return -1;
    var shared = BrotliSharedDict{ .prefix = dict, .prefix_len = dict_len };
    var out = OutBuf{ .limit = @min(out_cap, 2147483647), .limit_set = true };
    if (!brotliDecompressShared(d, len, &out, &shared)) {
        out.deinit();
        return -1;
    }
    if (out.len > out_cap or out.len > 2147483647) {
        out.deinit();
        return -1;
    }
    if (out.len > 0) {
        const ob = out_buf orelse {
            out.deinit();
            return -1;
        };
        _ = c.memcpy(ob, out.ptr.?, out.len);
    }
    const n: c_int = @intCast(out.len);
    out.deinit();
    return n;
}
pub export fn if_brotli_decompress_with_serialized_dictionary(data: ?[*]const u8, len: usize, dict: ?[*]const u8, dict_len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const op = out_ptr orelse return -1;
    const ol = out_len orelse return -1;
    op.* = null;
    ol.* = 0;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    const dict_data = dict orelse return -1;
    if (dict_len > 64 * 1024 * 1024) return -1;
    var shared = BrotliSharedDict{};
    if (!parseBrotliSerializedDict(dict_data, dict_len, &shared)) return -1;
    var out = OutBuf{};
    if (!brotliDecompressShared(d, len, &out, &shared)) {
        out.deinit();
        return -1;
    }
    if (out.ptr == null) {
        out.ptr = @ptrCast(c.malloc(1) orelse {
            out.deinit();
            return -1;
        });
    }
    op.* = out.ptr;
    ol.* = out.len;
    return 0;
}
pub export fn if_brotli_decompress_with_serialized_dictionary_into(data: ?[*]const u8, len: usize, dict: ?[*]const u8, dict_len: usize, out_buf: ?[*]u8, out_cap: usize) callconv(.c) c_int {
    zeroIntoBuf(out_buf, out_cap);
    if (out_buf == null and out_cap != 0) return -1;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    const dict_data = dict orelse return -1;
    if (dict_len > 64 * 1024 * 1024) return -1;
    var shared = BrotliSharedDict{};
    if (!parseBrotliSerializedDict(dict_data, dict_len, &shared)) return -1;
    var out = OutBuf{ .limit = @min(out_cap, 2147483647), .limit_set = true };
    if (!brotliDecompressShared(d, len, &out, &shared)) {
        out.deinit();
        return -1;
    }
    if (out.len > out_cap or out.len > 2147483647) {
        out.deinit();
        return -1;
    }
    if (out.len > 0) {
        const ob = out_buf orelse {
            out.deinit();
            return -1;
        };
        _ = c.memcpy(ob, out.ptr.?, out.len);
    }
    const n: c_int = @intCast(out.len);
    out.deinit();
    return n;
}
pub export fn if_zstd_decompress_with_dictionary(data: ?[*]const u8, len: usize, dict_data: ?[*]const u8, dict_len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const op = out_ptr orelse return -1;
    const ol = out_len orelse return -1;
    op.* = null;
    ol.* = 0;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    if (dict_len > 64 * 1024 * 1024) return -1;
    if (dict_len > 0 and dict_data == null) return -1;
    var dict = ZstdDict{};
    var dict_ptr: ?*const ZstdDict = null;
    if (dict_len > 0) {
        if (!parseZstdDict(dict_data.?, dict_len, &dict)) return -1;
        dict_ptr = &dict;
    }
    var out = OutBuf{};
    if (!zstdDecompressDict(d, len, &out, dict_ptr)) {
        out.deinit();
        return -1;
    }
    if (out.ptr == null) {
        out.ptr = @ptrCast(c.malloc(1) orelse {
            out.deinit();
            return -1;
        });
    }
    op.* = out.ptr;
    ol.* = out.len;
    return 0;
}
pub export fn if_zstd_decompress_with_dictionary_into(data: ?[*]const u8, len: usize, dict_data: ?[*]const u8, dict_len: usize, out_buf: ?[*]u8, out_cap: usize) callconv(.c) c_int {
    zeroIntoBuf(out_buf, out_cap);
    if (out_buf == null and out_cap != 0) return -1;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    if (dict_len > 64 * 1024 * 1024) return -1;
    if (dict_len > 0 and dict_data == null) return -1;
    var dict = ZstdDict{};
    var dict_ptr: ?*const ZstdDict = null;
    if (dict_len > 0) {
        if (!parseZstdDict(dict_data.?, dict_len, &dict)) return -1;
        dict_ptr = &dict;
    }
    var out = OutBuf{ .limit = @min(out_cap, 2147483647), .limit_set = true };
    if (!zstdDecompressDict(d, len, &out, dict_ptr)) {
        out.deinit();
        return -1;
    }
    if (out.len > out_cap or out.len > 2147483647) {
        out.deinit();
        return -1;
    }
    if (out.len > 0) {
        const ob = out_buf orelse {
            out.deinit();
            return -1;
        };
        _ = c.memcpy(ob, out.ptr.?, out.len);
    }
    const n: c_int = @intCast(out.len);
    out.deinit();
    return n;
}
pub export fn if_zstd_dictionary_id(dict_data: ?[*]const u8, dict_len: usize, out_id: ?*u32) callconv(.c) c_int {
    const p = out_id orelse return -1;
    p.* = 0;
    if (dict_len == 0) {
        p.* = 0;
        return 0;
    }
    if (dict_len > 64 * 1024 * 1024) return -1;
    const d = dict_data orelse return -1;
    var dict = ZstdDict{};
    if (!parseZstdDict(d, dict_len, &dict)) return -1;
    p.* = dict.id;
    return 0;
}

const BitWriter = struct {
    out: *OutBuf,
    bitbuf: u64 = 0,
    bitcnt: u32 = 0,
    failed: bool = false,
    fn bits(self: *BitWriter, value: u32, count: u32) void {
        if (count == 0 or self.failed) return;
        self.bitbuf |= @as(u64, value) << @intCast(self.bitcnt);
        self.bitcnt += count;
        while (self.bitcnt >= 8) {
            if (!self.out.appendByte(@truncate(self.bitbuf))) {
                self.failed = true;
                return;
            }
            self.bitbuf >>= 8;
            self.bitcnt -= 8;
        }
    }
    fn huff(self: *BitWriter, code: u32, count: u32) void {
        var reversed: u32 = 0;
        for (0..count) |i| {
            reversed = (reversed << 1) | ((code >> @intCast(i)) & 1);
        }
        self.bits(reversed, count);
    }
    fn alignByte(self: *BitWriter) void {
        if (self.bitcnt > 0) {
            const pad = 8 - (self.bitcnt % 8);
            if (pad < 8) self.bits(0, pad);
        }
    }
    fn finish(self: *BitWriter) bool {
        self.alignByte();
        return !self.failed;
    }
};
fn fixedLitCode(sym: u32, code: *u32, count: *u32) void {
    if (sym < 144) {
        code.* = 0x30 + sym;
        count.* = 8;
    } else if (sym < 256) {
        code.* = 0x190 + (sym - 144);
        count.* = 9;
    } else if (sym < 280) {
        code.* = sym - 256;
        count.* = 7;
    } else {
        code.* = 0xc0 + (sym - 280);
        count.* = 8;
    }
}
const deflate_len_base = [29]u16{ 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 };
const deflate_len_extra = [29]u32{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 };
const deflate_dist_base = [30]u16{ 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 };
const deflate_dist_extra = [30]u32{ 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 };
fn deflateHash(data: [*]const u8, pos: usize) u32 {
    const v: u32 = (@as(u32, data[pos]) << 16) | (@as(u32, data[pos + 1]) << 8) | data[pos + 2];
    return (v *% 0x9e3779b1) >> 17;
}
fn matchLength(data: [*]const u8, cand: usize, pos: usize, max_len: usize) usize {
    var n: usize = 0;
    while (n + 8 <= max_len) {
        var a: u64 = 0;
        var b: u64 = 0;
        _ = c.memcpy(&a, data + cand + n, 8);
        _ = c.memcpy(&b, data + pos + n, 8);
        const diff = a ^ b;
        if (diff != 0) {
            const byte_idx = if (comptime @import("builtin").cpu.arch.endian() == .little) @ctz(diff) / 8 else @clz(diff) / 8;
            return n + byte_idx;
        }
        n += 8;
    }
    while (n < max_len and data[cand + n] == data[pos + n]) n += 1;
    return n;
}
fn lzHeadSize(len: usize) usize {
    var size: usize = 1024;
    while (size < 32768 and size < len) size *= 2;
    return size;
}
fn deflateMatch(data: [*]const u8, len: usize, pos: usize, head: [*]const i32, head_mask: usize, prev: [*]const i32, prev_mask: usize, best_len: *usize, best_dist: *usize) void {
    best_len.* = 0;
    best_dist.* = 0;
    if (pos + 3 > len) return;
    const max_len = @min(@as(usize, 258), len - pos);
    var candidate = head[deflateHash(data, pos) & head_mask];
    var tries: usize = 0;
    while (candidate >= 0 and tries < 128) : (tries += 1) {
        if (best_len.* >= 128 and tries >= 8) break;
        if (best_len.* >= 32 and tries >= 32) break;
        const cand: usize = @intCast(candidate);
        if (cand >= pos) break;
        const dist = pos - cand;
        if (dist > 32768) break;
        const next_candidate = prev[cand & prev_mask];
        if (best_len.* == 0 or best_len.* >= max_len or data[cand + best_len.*] == data[pos + best_len.*]) {
            const match_len = matchLength(data, cand, pos, max_len);
            if (match_len >= 3 and (match_len > best_len.* or (match_len == best_len.* and dist < best_dist.*))) {
                best_len.* = match_len;
                best_dist.* = dist;
                if (match_len >= max_len) break;
            }
        }
        if (next_candidate >= candidate) break;
        candidate = next_candidate;
    }
}
fn deflateInsert(data: [*]const u8, len: usize, pos: usize, head: [*]i32, head_mask: usize, prev: [*]i32, prev_mask: usize) void {
    if (pos + 3 > len) return;
    const h = deflateHash(data, pos) & head_mask;
    prev[pos & prev_mask] = head[h];
    head[h] = @intCast(pos);
}
pub fn deflateCompress(data: [*]const u8, len: usize, out: *OutBuf) bool {
    if (len > max_output) return false;
    var compressed = OutBuf{};
    defer compressed.deinit();
    var bw = BitWriter{ .out = &compressed };
    bw.bits(1, 1);
    bw.bits(1, 2);
    const head_size = lzHeadSize(len);
    const head_mem = c.malloc(head_size * @sizeOf(i32)) orelse return false;
    defer c.free(head_mem);
    const head: [*]i32 = @ptrCast(@alignCast(head_mem));
    _ = c.memset(head_mem, 0xff, head_size * @sizeOf(i32));
    const prev_size = @min(head_size, @as(usize, 32768));
    const prev_mem = c.malloc(prev_size * @sizeOf(i32)) orelse return false;
    defer c.free(prev_mem);
    _ = c.memset(prev_mem, 0xff, prev_size * @sizeOf(i32));
    const prev: [*]i32 = @ptrCast(@alignCast(prev_mem));
    var pos: usize = 0;
    while (pos < len) {
        var match_len: usize = 0;
        var match_dist: usize = 0;
        deflateMatch(data, len, pos, head, head_size - 1, prev, prev_size - 1, &match_len, &match_dist);
        if (match_len >= 3 and pos + 1 < len) {
            deflateInsert(data, len, pos, head, head_size - 1, prev, prev_size - 1);
            var next_len: usize = 0;
            var next_dist: usize = 0;
            deflateMatch(data, len, pos + 1, head, head_size - 1, prev, prev_size - 1, &next_len, &next_dist);
            if (next_len > match_len + 1) {
                var code: u32 = 0;
                var count: u32 = 0;
                fixedLitCode(data[pos], &code, &count);
                bw.huff(code, count);
                pos += 1;
                continue;
            }
            var sym: u32 = 285;
            var extra_val: u32 = 0;
            var extra_bits: u32 = 0;
            if (match_len < 258) {
                var idx: usize = 0;
                while (idx + 1 < 29 and deflate_len_base[idx + 1] <= match_len) idx += 1;
                sym = @intCast(257 + idx);
                extra_val = @intCast(match_len - deflate_len_base[idx]);
                extra_bits = deflate_len_extra[idx];
            }
            var code: u32 = 0;
            var count: u32 = 0;
            fixedLitCode(sym, &code, &count);
            bw.huff(code, count);
            bw.bits(extra_val, extra_bits);
            var didx: usize = 0;
            while (didx + 1 < 30 and deflate_dist_base[didx + 1] <= match_dist) didx += 1;
            bw.huff(@intCast(didx), 5);
            bw.bits(@intCast(match_dist - deflate_dist_base[didx]), deflate_dist_extra[didx]);
            var inserted: usize = 1;
            while (inserted < match_len) : (inserted += 1) {
                deflateInsert(data, len, pos + inserted, head, head_size - 1, prev, prev_size - 1);
            }
            pos += match_len;
            continue;
        }
        var code: u32 = 0;
        var count: u32 = 0;
        fixedLitCode(data[pos], &code, &count);
        bw.huff(code, count);
        deflateInsert(data, len, pos, head, head_size - 1, prev, prev_size - 1);
        pos += 1;
    }
    var code: u32 = 0;
    var count: u32 = 0;
    fixedLitCode(256, &code, &count);
    bw.huff(code, count);
    if (!bw.finish()) return false;
    const stored_size = len + 5 * ((len + 65534) / 65535);
    if (len == 0 or compressed.len <= stored_size) {
        return out.append(compressed.ptr.?, compressed.len);
    }
    var spos: usize = 0;
    while (true) {
        const take = @min(@as(usize, 65535), len - spos);
        const last: u8 = if (spos + take >= len) 1 else 0;
        if (!out.appendByte(last)) return false;
        if (!out.appendByte(@truncate(take))) return false;
        if (!out.appendByte(@truncate(take >> 8))) return false;
        const nlen: u16 = ~@as(u16, @truncate(take));
        if (!out.appendByte(@truncate(nlen))) return false;
        if (!out.appendByte(@truncate(nlen >> 8))) return false;
        if (take > 0 and !out.append(data + spos, take)) return false;
        spos += take;
        if (last == 1) break;
    }
    return true;
}
fn adler32(data: [*]const u8, len: usize) u32 {
    var a: u32 = 1;
    var b: u32 = 0;
    var pos: usize = 0;
    while (pos < len) {
        const take = @min(@as(usize, 5552), len - pos);
        for (0..take) |i| {
            a += data[pos + i];
            b += a;
        }
        a %= 65521;
        b %= 65521;
        pos += take;
    }
    return (b << 16) | a;
}
const crc32_table: [256]u32 = blk: {
    @setEvalBranchQuota(10000);
    var t: [256]u32 = undefined;
    for (0..256) |i| {
        var crc: u32 = @intCast(i);
        for (0..8) |_| {
            crc = if (crc & 1 != 0) (crc >> 1) ^ 0xedb88320 else crc >> 1;
        }
        t[i] = crc;
    }
    break :blk t;
};
fn crc32(data: [*]const u8, len: usize) u32 {
    var crc: u32 = 0xffffffff;
    for (0..len) |i| {
        crc = crc32_table[(crc ^ data[i]) & 0xff] ^ (crc >> 8);
    }
    return crc ^ 0xffffffff;
}
pub fn zlibCompress(data: [*]const u8, len: usize, out: *OutBuf) bool {
    if (len > max_output) return false;
    if (!out.appendByte(0x78) or !out.appendByte(0x9c)) return false;
    if (!deflateCompress(data, len, out)) return false;
    const adler = adler32(data, len);
    for (0..4) |i| {
        if (!out.appendByte(@truncate(adler >> @intCast((3 - i) * 8)))) return false;
    }
    return true;
}
pub fn gzipCompress(data: [*]const u8, len: usize, out: *OutBuf) bool {
    if (len > max_output) return false;
    const header = [10]u8{ 0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 3 };
    if (!out.append(&header, header.len)) return false;
    if (!deflateCompress(data, len, out)) return false;
    const crc = crc32(data, len);
    for (0..4) |i| {
        if (!out.appendByte(@truncate(crc >> @intCast(i * 8)))) return false;
    }
    const input_size: u32 = @truncate(len);
    for (0..4) |i| {
        if (!out.appendByte(@truncate(input_size >> @intCast(i * 8)))) return false;
    }
    return true;
}

fn zstdCompressStored(data: [*]const u8, len: usize, out: *OutBuf) bool {
    const magic = [4]u8{ 0x28, 0xb5, 0x2f, 0xfd };
    if (!out.append(&magic, magic.len)) return false;
    var fcs_flag: u8 = 0;
    var fcs_size: usize = 1;
    var fcs_value: u64 = len;
    if (len >= 256 and len <= 65791) {
        fcs_flag = 1;
        fcs_size = 2;
        fcs_value = len - 256;
    } else if (len > 65791 and len <= 0xffffffff) {
        fcs_flag = 2;
        fcs_size = 4;
    } else if (len > 0xffffffff) {
        fcs_flag = 3;
        fcs_size = 8;
    }
    if (!out.appendByte((fcs_flag << 6) | 0x20 | 0x04)) return false;
    for (0..fcs_size) |i| {
        if (!out.appendByte(@truncate(fcs_value >> @intCast(i * 8)))) return false;
    }
    var pos: usize = 0;
    while (true) {
        const take = @min(@as(usize, 128 * 1024), len - pos);
        const last: u32 = if (pos + take >= len) 1 else 0;
        var rle = take > 1;
        if (rle) {
            for (1..take) |i| {
                if (data[pos + i] != data[pos]) {
                    rle = false;
                    break;
                }
            }
        }
        const block_type: u32 = if (rle) 1 else 0;
        const header: u32 = last | (block_type << 1) | (@as(u32, @truncate(take)) << 3);
        for (0..3) |i| {
            if (!out.appendByte(@truncate(header >> @intCast(i * 8)))) return false;
        }
        if (rle) {
            if (!out.appendByte(data[pos])) return false;
        } else if (take > 0) {
            if (!out.append(data + pos, take)) return false;
        }
        pos += take;
        if (last == 1) break;
    }
    const checksum: u32 = @truncate(xxh64(data, len));
    for (0..4) |i| {
        if (!out.appendByte(@truncate(checksum >> @intCast(i * 8)))) return false;
    }
    return true;
}
fn brotliCompressStored(data: [*]const u8, len: usize, out: *OutBuf) bool {
    var bw = BitWriter{ .out = out };
    bw.bits(0, 1);
    var pos: usize = 0;
    while (pos < len) {
        const take = @min(@as(usize, 0x1000000), len - pos);
        const mlen_minus1: u32 = @truncate(take - 1);
        var mnibbles: u32 = 4;
        if (mlen_minus1 >= 0x100000) {
            mnibbles = 6;
        } else if (mlen_minus1 >= 0x10000) {
            mnibbles = 5;
        }
        bw.bits(0, 1);
        bw.bits(mnibbles - 4, 2);
        bw.bits(mlen_minus1, mnibbles * 4);
        bw.bits(1, 1);
        bw.alignByte();
        if (bw.failed) return false;
        if (!out.append(data + pos, take)) return false;
        pos += take;
    }
    bw.bits(1, 1);
    bw.bits(1, 1);
    return bw.finish();
}
fn huffLengths(freq: [*]const u64, alphabet: usize, max_len: u8, lengths: [*]u8) bool {
    var total: u64 = 0;
    var nonzero: usize = 0;
    for (0..alphabet) |i| {
        lengths[i] = 0;
        total += freq[i];
        if (freq[i] > 0) nonzero += 1;
    }
    if (nonzero == 0 or total == 0) return false;
    if (nonzero == 1) {
        for (0..alphabet) |i| if (freq[i] > 0) {
            lengths[i] = 1;
        };
        return true;
    }
    for (0..alphabet) |i| {
        if (freq[i] == 0) continue;
        var l: u8 = 1;
        while (l < max_len and (freq[i] << @intCast(l)) < total) l += 1;
        lengths[i] = l;
    }
    const target: u64 = @as(u64, 1) << @intCast(max_len);
    var sum: u64 = 0;
    for (0..alphabet) |i| {
        if (lengths[i] > 0) sum += @as(u64, 1) << @intCast(max_len - lengths[i]);
    }
    var guard: usize = 0;
    while (sum > target and guard < 100000) : (guard += 1) {
        const excess = sum - target;
        var best: ?usize = null;
        for (0..alphabet) |i| {
            if (lengths[i] == 0 or lengths[i] >= max_len) continue;
            const delta = @as(u64, 1) << @intCast(max_len - lengths[i] - 1);
            if (delta > excess) continue;
            if (best == null or freq[i] < freq[best.?] or (freq[i] == freq[best.?] and lengths[i] > lengths[best.?])) best = i;
        }
        if (best == null) {
            for (0..alphabet) |i| {
                if (lengths[i] == 0 or lengths[i] >= max_len) continue;
                if (best == null or lengths[i] > lengths[best.?]) best = i;
            }
        }
        const i = best orelse return false;
        sum -= @as(u64, 1) << @intCast(max_len - lengths[i] - 1);
        lengths[i] += 1;
    }
    guard = 0;
    while (sum < target and guard < 100000) : (guard += 1) {
        const deficit = target - sum;
        var best: ?usize = null;
        for (0..alphabet) |i| {
            if (lengths[i] <= 1) continue;
            const delta = @as(u64, 1) << @intCast(max_len - lengths[i]);
            if (delta > deficit) continue;
            if (best == null or freq[i] > freq[best.?]) best = i;
        }
        if (best) |i| {
            sum += @as(u64, 1) << @intCast(max_len - lengths[i]);
            lengths[i] -= 1;
        } else {
            var pick: ?usize = null;
            for (0..alphabet) |i| {
                if (lengths[i] == 0 or lengths[i] >= max_len) continue;
                if (pick == null or freq[i] < freq[pick.?]) pick = i;
            }
            const i = pick orelse return false;
            sum -= @as(u64, 1) << @intCast(max_len - lengths[i] - 1);
            lengths[i] += 1;
        }
    }
    return sum == target;
}
fn canonicalCodes(lengths: [*]const u8, alphabet: usize, codes: [*]u32) void {
    var counts: [16]u32 = @splat(0);
    for (0..alphabet) |i| {
        codes[i] = 0;
        if (lengths[i] > 0) counts[lengths[i]] += 1;
    }
    var next: [16]u32 = @splat(0);
    var code: u32 = 0;
    for (1..16) |l| {
        code = (code + counts[l - 1]) << 1;
        next[l] = code;
    }
    for (0..alphabet) |i| {
        if (lengths[i] > 0) {
            codes[i] = next[lengths[i]];
            next[lengths[i]] += 1;
        }
    }
}
const ClToken = struct { sym: u8, extra: u32, extra_bits: u32 };
fn brotliWritePrefixCode(bw: *BitWriter, lengths: [*]const u8, alphabet: usize) bool {
    var syms: [704]usize = undefined;
    var nsym: usize = 0;
    for (0..alphabet) |i| {
        if (lengths[i] > 0) {
            syms[nsym] = i;
            nsym += 1;
        }
    }
    if (nsym == 0) return false;
    if (nsym <= 4) {
        var order: [4]usize = .{ 0, 0, 0, 0 };
        for (0..nsym) |i| order[i] = syms[i];
        var a: usize = 0;
        while (a < nsym) : (a += 1) {
            var b = a + 1;
            while (b < nsym) : (b += 1) {
                if (lengths[order[b]] < lengths[order[a]]) {
                    const tmp = order[a];
                    order[a] = order[b];
                    order[b] = tmp;
                }
            }
        }
        bw.bits(1, 2);
        bw.bits(@intCast(nsym - 1), 2);
        const bits = alphabetBits(alphabet);
        for (0..nsym) |i| bw.bits(@intCast(order[i]), bits);
        if (nsym == 4) bw.bits(if (lengths[order[0]] == 1) 1 else 0, 1);
        return !bw.failed;
    }
    var last: usize = 0;
    for (0..alphabet) |i| if (lengths[i] > 0) {
        last = i;
    };
    const tokens_mem = c.malloc((last + 2) * @sizeOf(ClToken)) orelse return false;
    defer c.free(tokens_mem);
    const tokens: [*]ClToken = @ptrCast(@alignCast(tokens_mem));
    var ntok: usize = 0;
    var i: usize = 0;
    while (i <= last) {
        const len = lengths[i];
        var run: usize = 1;
        while (i + run <= last and lengths[i + run] == len) run += 1;
        if (len == 0) {
            var left = run;
            while (left >= 3) {
                const take = @min(left, 10);
                tokens[ntok] = .{ .sym = 17, .extra = @intCast(take - 3), .extra_bits = 3 };
                ntok += 1;
                left -= take;
                if (left >= 3) {
                    tokens[ntok] = .{ .sym = 0, .extra = 0, .extra_bits = 0 };
                    ntok += 1;
                    left -= 1;
                }
            }
            while (left > 0) : (left -= 1) {
                tokens[ntok] = .{ .sym = 0, .extra = 0, .extra_bits = 0 };
                ntok += 1;
            }
        } else {
            tokens[ntok] = .{ .sym = len, .extra = 0, .extra_bits = 0 };
            ntok += 1;
            var left = run - 1;
            while (left >= 3) {
                const take = @min(left, 6);
                tokens[ntok] = .{ .sym = 16, .extra = @intCast(take - 3), .extra_bits = 2 };
                ntok += 1;
                left -= take;
                if (left >= 3) {
                    tokens[ntok] = .{ .sym = len, .extra = 0, .extra_bits = 0 };
                    ntok += 1;
                    left -= 1;
                }
            }
            while (left > 0) : (left -= 1) {
                tokens[ntok] = .{ .sym = len, .extra = 0, .extra_bits = 0 };
                ntok += 1;
            }
        }
        i += run;
    }
    var cl_freq: [18]u64 = @splat(0);
    for (0..ntok) |t| cl_freq[tokens[t].sym] += 1;
    var cl_lengths: [18]u8 = @splat(0);
    if (!huffLengths(&cl_freq, 18, 5, &cl_lengths)) return false;
    var cl_codes: [18]u32 = @splat(0);
    canonicalCodes(&cl_lengths, 18, &cl_codes);
    const order = [18]u8{ 1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15 };
    var hskip: u32 = 0;
    if (cl_lengths[order[0]] == 0 and cl_lengths[order[1]] == 0 and cl_lengths[order[2]] == 0) {
        hskip = 3;
    } else if (cl_lengths[order[0]] == 0 and cl_lengths[order[1]] == 0) {
        hskip = 2;
    }
    bw.bits(hskip, 2);
    var space: i32 = 32;
    var idx: usize = hskip;
    while (idx < 18 and space > 0) : (idx += 1) {
        const l = cl_lengths[order[idx]];
        switch (l) {
            0 => bw.bits(0, 2),
            3 => bw.bits(2, 2),
            4 => bw.bits(1, 2),
            2 => bw.bits(3, 3),
            1 => bw.bits(7, 4),
            5 => bw.bits(15, 4),
            else => return false,
        }
        if (l > 0) space -= @as(i32, 32) >> @intCast(l);
    }
    var cl_nonzero: usize = 0;
    for (0..18) |ci| if (cl_lengths[ci] > 0) {
        cl_nonzero += 1;
    };
    for (0..ntok) |t| {
        const sym = tokens[t].sym;
        if (cl_lengths[sym] == 0) return false;
        bw.huff(cl_codes[sym], if (cl_nonzero == 1) 0 else cl_lengths[sym]);
        bw.bits(tokens[t].extra, tokens[t].extra_bits);
    }
    return !bw.failed;
}
const LzToken = struct { lit_start: u32, lit_len: u32, copy_len: u32, dist: u32 };
fn lzMatch(data: [*]const u8, limit: usize, pos: usize, head: [*]const i32, head_mask: usize, prev: [*]const i32, prev_mask: usize, max_dist: usize, max_len_cap: usize, best_len: *usize, best_dist: *usize) void {
    best_len.* = 0;
    best_dist.* = 0;
    if (pos + 3 > limit) return;
    const max_len = @min(max_len_cap, limit - pos);
    var candidate = head[deflateHash(data, pos) & head_mask];
    var tries: usize = 0;
    while (candidate >= 0 and tries < 64) : (tries += 1) {
        if (best_len.* >= 256 and tries >= 8) break;
        if (best_len.* >= 64 and tries >= 24) break;
        const cand: usize = @intCast(candidate);
        if (cand >= pos) break;
        const dist = pos - cand;
        if (dist > max_dist) break;
        const next_candidate = prev[cand & prev_mask];
        if (best_len.* == 0 or best_len.* >= max_len or data[cand + best_len.*] == data[pos + best_len.*]) {
            const match_len = matchLength(data, cand, pos, max_len);
            if (match_len >= 3 and (match_len > best_len.* or (match_len == best_len.* and dist < best_dist.*))) {
                best_len.* = match_len;
                best_dist.* = dist;
                if (match_len >= max_len) break;
            }
        }
        if (next_candidate >= candidate) break;
        candidate = next_candidate;
    }
}
fn lzPushToken(tokens: *[*]LzToken, cap: *usize, ntok: *usize, max_tokens: usize, tok: LzToken) bool {
    if (ntok.* >= max_tokens) return true;
    if (ntok.* >= cap.*) {
        var new_cap: usize = if (cap.* == 0) 1024 else cap.* *| 2;
        if (new_cap > max_tokens) new_cap = max_tokens;
        if (new_cap <= cap.*) return false;
        const raw = c.realloc(@ptrCast(tokens.*), new_cap * @sizeOf(LzToken)) orelse return false;
        tokens.* = @ptrCast(@alignCast(raw));
        cap.* = new_cap;
    }
    tokens.*[ntok.*] = tok;
    ntok.* += 1;
    return true;
}
fn lzParse(data: [*]const u8, start: usize, end: usize, head: [*]i32, head_mask: usize, prev: [*]i32, prev_mask: usize, max_dist_cap: usize, max_copy: usize, tokens: *[*]LzToken, cap: *usize, max_tokens: usize) ?usize {
    var ntok: usize = 0;
    var pos = start;
    var lit_start = start;
    while (pos < end) {
        const max_dist = @min(pos, max_dist_cap);
        var match_len: usize = 0;
        var match_dist: usize = 0;
        if (max_dist > 0) lzMatch(data, end, pos, head, head_mask, prev, prev_mask, max_dist, max_copy, &match_len, &match_dist);
        const accept = match_len >= 4 or (match_len == 3 and match_dist <= 4096);
        if (accept and pos + 1 < end) {
            deflateInsert(data, end, pos, head, head_mask, prev, prev_mask);
            var next_len: usize = 0;
            var next_dist: usize = 0;
            const nd = @min(pos + 1, max_dist_cap);
            if (nd > 0) lzMatch(data, end, pos + 1, head, head_mask, prev, prev_mask, nd, max_copy, &next_len, &next_dist);
            if (next_len > match_len + 1) {
                pos += 1;
                continue;
            }
            if (!lzPushToken(tokens, cap, &ntok, max_tokens, .{ .lit_start = @intCast(lit_start), .lit_len = @intCast(pos - lit_start), .copy_len = @intCast(match_len), .dist = @intCast(match_dist) })) return null;
            var inserted: usize = 1;
            while (inserted < match_len) : (inserted += 1) deflateInsert(data, end, pos + inserted, head, head_mask, prev, prev_mask);
            pos += match_len;
            lit_start = pos;
            continue;
        }
        deflateInsert(data, end, pos, head, head_mask, prev, prev_mask);
        pos += 1;
    }
    if (!lzPushToken(tokens, cap, &ntok, max_tokens, .{ .lit_start = @intCast(lit_start), .lit_len = @intCast(end - lit_start), .copy_len = 0, .dist = 0 })) return null;
    return ntok;
}
fn brotliInsCode(ins_len: usize) u32 {
    var code: u32 = 0;
    while (code + 1 < 24 and insert_base[code + 1] <= ins_len) code += 1;
    return code;
}
fn brotliCopyCode(copy_len: usize) u32 {
    var code: u32 = 0;
    while (code + 1 < 24 and copy_base[code + 1] <= copy_len) code += 1;
    return code;
}
fn brotliDistCode(dist: usize, extra: *u32, extra_bits: *u32) u32 {
    var dcode: u32 = 0;
    while (dcode < 48) : (dcode += 1) {
        const nb: u32 = 1 + (dcode >> 1);
        const base: usize = ((@as(usize, 2 + (dcode & 1)) << @intCast(nb)) - 4) + 1;
        const span: usize = @as(usize, 1) << @intCast(nb);
        if (dist >= base and dist < base + span) {
            extra.* = @intCast(dist - base);
            extra_bits.* = nb;
            return 16 + dcode;
        }
    }
    extra.* = 0;
    extra_bits.* = 0;
    return 16;
}
fn brotliCmdCode(ins_code: u32, copy_code: u32) u32 {
    const ins_range: u32 = if (ins_code < 8) 0 else if (ins_code < 16) 8 else 16;
    const copy_range: u32 = if (copy_code < 8) 0 else if (copy_code < 16) 8 else 16;
    const seg: u32 = switch (ins_range) {
        0 => switch (copy_range) { 0 => 128, 8 => 192, else => 384 },
        8 => switch (copy_range) { 0 => 256, 8 => 320, else => 512 },
        else => switch (copy_range) { 0 => 448, 8 => 576, else => 640 },
    };
    return seg + ((ins_code - ins_range) << 3) + (copy_code - copy_range);
}
fn brotliCompressChunk(data: [*]const u8, start: usize, end: usize, is_last: bool, head: [*]i32, head_mask: usize, prev: [*]i32, prev_mask: usize, max_dist: usize, ring: *[4]usize, bw: *BitWriter) bool {
    const chunk_len = end - start;
    const max_tokens = chunk_len / 3 + 2;
    var token_cap: usize = @min(max_tokens, 1024);
    const tokens_mem = c.malloc(token_cap * @sizeOf(LzToken)) orelse return false;
    var tokens: [*]LzToken = @ptrCast(@alignCast(tokens_mem));
    defer c.free(@ptrCast(tokens));
    var ntok = lzParse(data, start, end, head, head_mask, prev, prev_mask, max_dist, 4096, &tokens, &token_cap, max_tokens) orelse return false;
    if (ntok > 1 and tokens[ntok - 1].lit_len == 0 and tokens[ntok - 1].copy_len == 0) ntok -= 1;
    var lit_freq: [256]u64 = @splat(0);
    var cmd_freq: [704]u64 = @splat(0);
    var dist_freq: [64]u64 = @splat(0);
    var ring_sim = ring.*;
    for (0..ntok) |t| {
        const tok = tokens[t];
        for (0..tok.lit_len) |i| lit_freq[data[tok.lit_start + i]] += 1;
        const ins_code = brotliInsCode(tok.lit_len);
        const copy_code = if (tok.copy_len > 0) brotliCopyCode(tok.copy_len) else 0;
        cmd_freq[brotliCmdCode(ins_code, copy_code)] += 1;
        if (tok.copy_len > 0) {
            if (tok.dist == ring_sim[0]) {
                dist_freq[0] += 1;
            } else {
                var extra: u32 = 0;
                var extra_bits: u32 = 0;
                dist_freq[brotliDistCode(tok.dist, &extra, &extra_bits)] += 1;
                ring_sim[3] = ring_sim[2];
                ring_sim[2] = ring_sim[1];
                ring_sim[1] = ring_sim[0];
                ring_sim[0] = tok.dist;
            }
        }
    }
    if (lit_freq[0] == 0 and ntok > 0) {
        var any_lit = false;
        for (0..256) |i| if (lit_freq[i] > 0) {
            any_lit = true;
        };
        if (!any_lit) lit_freq[0] = 1;
    }
    var dist_any = false;
    for (0..64) |i| if (dist_freq[i] > 0) {
        dist_any = true;
    };
    if (!dist_any) dist_freq[0] = 1;
    var lit_lengths: [256]u8 = @splat(0);
    var cmd_lengths: [704]u8 = @splat(0);
    var dist_lengths: [64]u8 = @splat(0);
    if (!huffLengths(&lit_freq, 256, 15, &lit_lengths)) return false;
    if (!huffLengths(&cmd_freq, 704, 15, &cmd_lengths)) return false;
    if (!huffLengths(&dist_freq, 64, 15, &dist_lengths)) return false;
    var lit_codes: [256]u32 = @splat(0);
    var cmd_codes: [704]u32 = @splat(0);
    var dist_codes: [64]u32 = @splat(0);
    canonicalCodes(&lit_lengths, 256, &lit_codes);
    canonicalCodes(&cmd_lengths, 704, &cmd_codes);
    canonicalCodes(&dist_lengths, 64, &dist_codes);
    var lit_enc_lengths = lit_lengths;
    var cmd_enc_lengths = cmd_lengths;
    var dist_enc_lengths = dist_lengths;
    {
        var n: usize = 0;
        for (0..256) |i| if (lit_lengths[i] > 0) {
            n += 1;
        };
        if (n == 1) lit_enc_lengths = @splat(0);
        n = 0;
        for (0..704) |i| if (cmd_lengths[i] > 0) {
            n += 1;
        };
        if (n == 1) cmd_enc_lengths = @splat(0);
        n = 0;
        for (0..64) |i| if (dist_lengths[i] > 0) {
            n += 1;
        };
        if (n == 1) dist_enc_lengths = @splat(0);
    }
    bw.bits(if (is_last) 1 else 0, 1);
    if (is_last) bw.bits(0, 1);
    const mlen_minus1: u32 = @intCast(chunk_len - 1);
    var mnibbles_code: u32 = 0;
    if (mlen_minus1 >= 0x100000) {
        mnibbles_code = 2;
    } else if (mlen_minus1 >= 0x10000) {
        mnibbles_code = 1;
    }
    bw.bits(mnibbles_code, 2);
    bw.bits(mlen_minus1, (mnibbles_code + 4) * 4);
    if (!is_last) bw.bits(0, 1);
    bw.bits(0, 1);
    bw.bits(0, 1);
    bw.bits(0, 1);
    bw.bits(0, 2);
    bw.bits(0, 4);
    bw.bits(0, 2);
    bw.bits(0, 1);
    bw.bits(0, 1);
    if (!brotliWritePrefixCode(bw, &lit_lengths, 256)) return false;
    if (!brotliWritePrefixCode(bw, &cmd_lengths, 704)) return false;
    if (!brotliWritePrefixCode(bw, &dist_lengths, 64)) return false;
    var produced: usize = 0;
    for (0..ntok) |t| {
        const tok = tokens[t];
        const ins_code = brotliInsCode(tok.lit_len);
        const copy_code = if (tok.copy_len > 0) brotliCopyCode(tok.copy_len) else 0;
        const cmd = brotliCmdCode(ins_code, copy_code);
        bw.huff(cmd_codes[cmd], cmd_enc_lengths[cmd]);
        bw.bits(@intCast(tok.lit_len - insert_base[ins_code]), insert_extra[ins_code]);
        const copy_len_field = if (tok.copy_len > 0) tok.copy_len else copy_base[0];
        bw.bits(@intCast(copy_len_field - copy_base[copy_code]), copy_extra[copy_code]);
        for (0..tok.lit_len) |i| {
            const b = data[tok.lit_start + i];
            bw.huff(lit_codes[b], lit_enc_lengths[b]);
        }
        produced += tok.lit_len;
        if (produced >= chunk_len) break;
        if (tok.dist == ring[0]) {
            bw.huff(dist_codes[0], dist_enc_lengths[0]);
        } else {
            var extra: u32 = 0;
            var extra_bits: u32 = 0;
            const dcode = brotliDistCode(tok.dist, &extra, &extra_bits);
            bw.huff(dist_codes[dcode], dist_enc_lengths[dcode]);
            bw.bits(extra, extra_bits);
            ring[3] = ring[2];
            ring[2] = ring[1];
            ring[1] = ring[0];
            ring[0] = tok.dist;
        }
        produced += tok.copy_len;
    }
    return !bw.failed and produced == chunk_len;
}
fn brotliCompressFull(data: [*]const u8, len: usize, out: *OutBuf) bool {
    var compressed = OutBuf{};
    defer compressed.deinit();
    var bw = BitWriter{ .out = &compressed };
    bw.bits(1, 1);
    bw.bits(5, 3);
    const head_size = lzHeadSize(len);
    const head_mem = c.malloc(head_size * @sizeOf(i32)) orelse return false;
    defer c.free(head_mem);
    const head: [*]i32 = @ptrCast(@alignCast(head_mem));
    _ = c.memset(head_mem, 0xff, head_size * @sizeOf(i32));
    var prev_size: usize = 1024;
    while (prev_size < @min(len, @as(usize, 1 << 22))) prev_size *= 2;
    const prev_mem = c.malloc(prev_size * @sizeOf(i32)) orelse return false;
    defer c.free(prev_mem);
    _ = c.memset(prev_mem, 0xff, prev_size * @sizeOf(i32));
    const prev: [*]i32 = @ptrCast(@alignCast(prev_mem));
    var ring = [4]usize{ 4, 11, 15, 16 };
    var pos: usize = 0;
    while (pos < len) {
        const take = @min(@as(usize, 1 << 20), len - pos);
        const is_last = pos + take >= len;
        if (!brotliCompressChunk(data, pos, pos + take, is_last, head, head_size - 1, prev, prev_size - 1, @min(prev_size - 16, @as(usize, (1 << 22) - 16)), &ring, &bw)) return false;
        pos += take;
    }
    if (!bw.finish()) return false;
    return out.append(compressed.ptr.?, compressed.len);
}
const RevBitWriter = struct {
    out: *OutBuf,
    start: usize,
    pos: usize = 0,
    fn init(out: *OutBuf) RevBitWriter {
        return .{ .out = out, .start = out.len };
    }
    fn push(self: *RevBitWriter, value: u32, nbits: u8) bool {
        const n: usize = nbits;
        if (n == 0) return true;
        const byte_idx = self.pos / 8;
        const need_bytes = byte_idx + (n + (self.pos % 8) + 7) / 8;
        while (self.out.len < self.start + need_bytes) {
            if (!self.out.appendByte(0)) return false;
        }
        const buf = self.out.ptr.? + self.start;
        const shift: u6 = @intCast(self.pos % 8);
        const v: u64 = if (n >= 32) value else value & ((@as(u32, 1) << @intCast(n)) - 1);
        var wide: u128 = @as(u128, v) << shift;
        var k: usize = 0;
        while (wide != 0) : (k += 1) {
            buf[byte_idx + k] |= @truncate(wide);
            wide >>= 8;
        }
        self.pos += n;
        return true;
    }
    fn finish(self: *RevBitWriter) bool {
        const byte_idx = self.pos / 8;
        while (self.out.len < self.start + byte_idx + 1) {
            if (!self.out.appendByte(0)) return false;
        }
        const buf = self.out.ptr.? + self.start;
        buf[byte_idx] |= @as(u8, 1) << @intCast(self.pos % 8);
        return true;
    }
};
fn zstdHuffLiteralStream(data: [*]const u8, tokens: [*]const LzToken, ntok: usize, lit_total: usize, range_start: usize, range_len: usize, lit_codes: *const [256]u32, lit_lengths: *const [256]u8, out: *OutBuf) bool {
    const range_end = range_start + range_len;
    var total_bits: usize = 0;
    var seg_start: usize = 0;
    for (0..ntok) |t| {
        const seg_end = seg_start + tokens[t].lit_len;
        const lo = @max(seg_start, range_start);
        const hi = @min(seg_end, range_end);
        if (hi > lo) {
            var i = lo;
            while (i < hi) : (i += 1) {
                const b = data[tokens[t].lit_start + (i - seg_start)];
                total_bits += lit_lengths[b];
            }
        }
        seg_start = seg_end;
    }
    const start = out.len;
    if (!out.appendRepeat(0, (total_bits + 8) / 8)) return false;
    const buf = out.ptr.? + start;
    buf[total_bits / 8] |= @as(u8, 1) << @intCast(total_bits % 8);
    var pos: usize = 0;
    var suffix = lit_total;
    var t = ntok;
    while (t > 0) {
        t -= 1;
        const seg_end = suffix;
        const s_start = seg_end - tokens[t].lit_len;
        suffix = s_start;
        const lo = @max(s_start, range_start);
        const hi = @min(seg_end, range_end);
        if (hi <= lo) continue;
        var i = hi;
        while (i > lo) {
            i -= 1;
            const b = data[tokens[t].lit_start + (i - s_start)];
            const n: usize = lit_lengths[b];
            if (n == 0) continue;
            const byte_idx = pos / 8;
            const shift: u6 = @intCast(pos % 8);
            var wide: u128 = @as(u128, lit_codes[b]) << shift;
            var k: usize = 0;
            while (wide != 0) : (k += 1) {
                buf[byte_idx + k] |= @truncate(wide);
                wide >>= 8;
            }
            pos += n;
        }
    }
    return pos == total_bits;
}
fn zstdSeqCode(base: [*]const u32, count: usize, value: usize) u32 {
    var code: u32 = 0;
    while (code + 1 < count and base[code + 1] <= value) code += 1;
    return code;
}
fn fseChooseState(table: *const FseTable, sym: u32) ?usize {
    for (0..table.size) |state| {
        if (table.symbol[state] == sym) return state;
    }
    return null;
}
fn fsePrevState(table: *const FseTable, sym: u32, next_state: usize, value: *u32, nbits: *u8) ?usize {
    for (0..table.size) |state| {
        if (table.symbol[state] != sym) continue;
        const nb = table.num_bits[state];
        const baseline: usize = table.baseline[state];
        if (next_state >= baseline and next_state < baseline + (@as(usize, 1) << @intCast(nb))) {
            value.* = @intCast(next_state - baseline);
            nbits.* = nb;
            return state;
        }
    }
    return null;
}
fn zstdCompressBlock(data: [*]const u8, start: usize, end: usize, head: [*]i32, head_mask: usize, prev: [*]i32, prev_mask: usize, max_dist: usize, out: *OutBuf) bool {
    const block_len = end - start;
    const max_tokens = block_len / 3 + 2;
    var token_cap: usize = @min(max_tokens, 1024);
    const tokens_mem = c.malloc(token_cap * @sizeOf(LzToken)) orelse return false;
    var tokens: [*]LzToken = @ptrCast(@alignCast(tokens_mem));
    defer c.free(@ptrCast(tokens));
    const ntok = lzParse(data, start, end, head, head_mask, prev, prev_mask, max_dist, 8192, &tokens, &token_cap, max_tokens) orelse return false;
    var seq_count: usize = 0;
    var lit_total: usize = 0;
    for (0..ntok) |t| {
        lit_total += tokens[t].lit_len;
        if (tokens[t].copy_len > 0) seq_count += 1;
    }
    var lit_freq: [256]u64 = @splat(0);
    var max_lit: usize = 0;
    var distinct: usize = 0;
    for (0..ntok) |t| {
        for (0..tokens[t].lit_len) |i| {
            const b = data[tokens[t].lit_start + i];
            if (lit_freq[b] == 0) distinct += 1;
            lit_freq[b] += 1;
            if (b > max_lit) max_lit = b;
        }
    }
    var block = OutBuf{};
    defer block.deinit();
    var use_huff = false;
    var lit_lengths: [256]u8 = @splat(0);
    var lit_codes: [256]u32 = @splat(0);
    var max_bits: u8 = 0;
    if (lit_total >= 64 and distinct >= 2 and max_lit <= 128) {
        if (huffLengths(&lit_freq, 256, 11, &lit_lengths)) {
            var est_bits: u64 = 0;
            for (0..256) |i| est_bits += lit_freq[i] * lit_lengths[i];
            const table_bytes = 1 + (max_lit + 1) / 2;
            if (est_bits / 8 + table_bytes + 16 < lit_total) {
                use_huff = true;
                for (0..256) |i| if (lit_lengths[i] > max_bits) {
                    max_bits = lit_lengths[i];
                };
                {
                    var index: u32 = 0;
                    var w: u8 = 1;
                    while (w <= max_bits) : (w += 1) {
                        const nb: u8 = max_bits + 1 - w;
                        for (0..max_lit + 1) |sym| {
                            const weight: u8 = if (lit_lengths[sym] > 0) max_bits + 1 - lit_lengths[sym] else 0;
                            if (weight != w) continue;
                            lit_codes[sym] = index >> @intCast(max_bits - nb);
                            index += @as(u32, 1) << @intCast(max_bits - nb);
                        }
                    }
                }
            }
        }
    }
    if (lit_total == 0) {
        if (!block.appendByte(0)) return false;
    } else if (distinct == 1) {
        var byte_val: u8 = 0;
        for (0..256) |i| if (lit_freq[i] > 0) {
            byte_val = @intCast(i);
        };
        if (lit_total < 32) {
            if (!block.appendByte(@intCast((lit_total << 3) | 1))) return false;
        } else if (lit_total < 4096) {
            const v: usize = (lit_total << 4) | (1 << 2) | 1;
            if (!block.appendByte(@truncate(v)) or !block.appendByte(@truncate(v >> 8))) return false;
        } else {
            const v: usize = (lit_total << 4) | (3 << 2) | 1;
            for (0..3) |i| if (!block.appendByte(@truncate(v >> @intCast(i * 8)))) return false;
        }
        if (!block.appendByte(byte_val)) return false;
    } else if (use_huff) {
        var streams = OutBuf{};
        defer streams.deinit();
        var table_desc = OutBuf{};
        defer table_desc.deinit();
        if (!table_desc.appendByte(@intCast(127 + max_lit))) return false;
        var wi: usize = 0;
        while (wi < max_lit) {
            const w0: u8 = if (lit_lengths[wi] > 0) max_bits + 1 - lit_lengths[wi] else 0;
            const w1: u8 = if (wi + 1 < max_lit and lit_lengths[wi + 1] > 0) max_bits + 1 - lit_lengths[wi + 1] else 0;
            if (!table_desc.appendByte((w0 << 4) | w1)) return false;
            wi += 2;
        }
        if (lit_total <= 1023) {
            var stream = OutBuf{};
            defer stream.deinit();
            if (!zstdHuffLiteralStream(data, tokens, ntok, lit_total, 0, lit_total, &lit_codes, &lit_lengths, &stream)) return false;
            const comp_size = table_desc.len + stream.len;
            if (comp_size <= 1023) {
                const v: usize = (comp_size << 10) | lit_total;
                if (!block.appendByte(@truncate(((v & 0xf) << 4) | 2))) return false;
                if (!block.appendByte(@truncate(v >> 4))) return false;
                if (!block.appendByte(@truncate(v >> 12))) return false;
                if (!block.append(table_desc.ptr.?, table_desc.len)) return false;
                if (!block.append(stream.ptr.?, stream.len)) return false;
            } else {
                use_huff = false;
            }
        }
        if (use_huff and lit_total > 1023) {
            const per = (lit_total + 3) / 4;
            var sizes: [4]usize = .{ 0, 0, 0, 0 };
            for (0..4) |s| {
                const fstart = s * per;
                const fend = @min(fstart + per, lit_total);
                var stream = OutBuf{};
                defer stream.deinit();
                if (!zstdHuffLiteralStream(data, tokens, ntok, lit_total, fstart, fend - fstart, &lit_codes, &lit_lengths, &stream)) return false;
                sizes[s] = stream.len;
                if (!streams.append(stream.ptr.?, stream.len)) return false;
            }
            const comp_size = table_desc.len + 6 + streams.len;
            if (lit_total < 16384 and comp_size < 16384) {
                const v: usize = (comp_size << 14) | lit_total;
                if (!block.appendByte(@truncate(((v & 0xf) << 4) | (2 << 2) | 2))) return false;
                for (1..4) |i| if (!block.appendByte(@truncate(v >> @intCast(i * 8 - 4)))) return false;
            } else {
                const v: usize = (comp_size << 18) | lit_total;
                if (!block.appendByte(@truncate(((v & 0xf) << 4) | (3 << 2) | 2))) return false;
                for (1..5) |i| if (!block.appendByte(@truncate(v >> @intCast(i * 8 - 4)))) return false;
            }
            if (!block.append(table_desc.ptr.?, table_desc.len)) return false;
            for (0..3) |s| {
                if (!block.appendByte(@truncate(sizes[s]))) return false;
                if (!block.appendByte(@truncate(sizes[s] >> 8))) return false;
            }
            if (!block.append(streams.ptr.?, streams.len)) return false;
        }
        if (!use_huff) {
            block.len = 0;
        }
    }
    if (lit_total > 0 and distinct > 1 and !use_huff) {
        if (lit_total < 32) {
            if (!block.appendByte(@intCast(lit_total << 3))) return false;
        } else if (lit_total < 4096) {
            const v: usize = (lit_total << 4) | (1 << 2);
            if (!block.appendByte(@truncate(v)) or !block.appendByte(@truncate(v >> 8))) return false;
        } else {
            const v: usize = (lit_total << 4) | (3 << 2);
            for (0..3) |i| if (!block.appendByte(@truncate(v >> @intCast(i * 8)))) return false;
        }
        for (0..ntok) |t| {
            if (tokens[t].lit_len > 0 and !block.append(data + tokens[t].lit_start, tokens[t].lit_len)) return false;
        }
    }
    if (seq_count == 0) {
        if (!block.appendByte(0)) return false;
    } else {
        if (seq_count < 128) {
            if (!block.appendByte(@intCast(seq_count))) return false;
        } else if (seq_count < 0x7f00) {
            if (!block.appendByte(@intCast(128 + (seq_count >> 8)))) return false;
            if (!block.appendByte(@truncate(seq_count))) return false;
        } else {
            const v = seq_count - 0x7f00;
            if (!block.appendByte(255)) return false;
            if (!block.appendByte(@truncate(v))) return false;
            if (!block.appendByte(@truncate(v >> 8))) return false;
        }
        if (!block.appendByte(0)) return false;
        var ll_table = FseTable{};
        var ml_table = FseTable{};
        var of_table = FseTable{};
        if (!ll_table.build(&ll_default, 35, 6)) return false;
        if (!ml_table.build(&ml_default, 52, 6)) return false;
        if (!of_table.build(&of_default, 28, 5)) return false;
        var fields = RevBitWriter.init(&block);
        var seq_idx: usize = seq_count;
        var tok_idx: usize = ntok;
        var cur_ll: usize = 0;
        var cur_ml: usize = 0;
        var cur_of: usize = 0;
        var first = true;
        while (seq_idx > 0) {
            seq_idx -= 1;
            while (tok_idx > 0 and tokens[tok_idx - 1].copy_len == 0) tok_idx -= 1;
            if (tok_idx == 0) return false;
            tok_idx -= 1;
            const tok = tokens[tok_idx];
            const ll_code = zstdSeqCode(&ll_base, 36, tok.lit_len);
            const ml_code = zstdSeqCode(&ml_base, 53, tok.copy_len);
            const of_value = tok.dist + 3;
            var of_code: u32 = 0;
            while ((@as(usize, 1) << @intCast(of_code + 1)) <= of_value) of_code += 1;
            if (first) {
                cur_ll = fseChooseState(&ll_table, ll_code) orelse return false;
                cur_ml = fseChooseState(&ml_table, ml_code) orelse return false;
                cur_of = fseChooseState(&of_table, of_code) orelse return false;
                first = false;
            }
            if (ll_extra[ll_code] > 0) {
                if (!fields.push(@intCast(tok.lit_len - ll_base[ll_code]), @intCast(ll_extra[ll_code]))) return false;
            }
            if (ml_extra[ml_code] > 0) {
                if (!fields.push(@intCast(tok.copy_len - ml_base[ml_code]), @intCast(ml_extra[ll_code]))) return false;
            }
            if (of_code > 0) {
                if (!fields.push(@intCast(of_value - (@as(usize, 1) << @intCast(of_code))), @intCast(of_code))) return false;
            }
            if (seq_idx > 0) {
                var prev_scan = tok_idx;
                var prev_tok_opt: ?LzToken = null;
                while (prev_scan > 0) {
                    prev_scan -= 1;
                    if (tokens[prev_scan].copy_len > 0) {
                        prev_tok_opt = tokens[prev_scan];
                        break;
                    }
                }
                const prev_tok = prev_tok_opt orelse return false;
                const p_ll = zstdSeqCode(&ll_base, 36, prev_tok.lit_len);
                const p_ml = zstdSeqCode(&ml_base, 53, prev_tok.copy_len);
                const p_of_value = prev_tok.dist + 3;
                var p_of: u32 = 0;
                while ((@as(usize, 1) << @intCast(p_of + 1)) <= p_of_value) p_of += 1;
                var value: u32 = 0;
                var nbits: u8 = 0;
                cur_of = fsePrevState(&of_table, p_of, cur_of, &value, &nbits) orelse return false;
                if (nbits > 0) {
                    if (!fields.push(value, nbits)) return false;
                }
                cur_ml = fsePrevState(&ml_table, p_ml, cur_ml, &value, &nbits) orelse return false;
                if (nbits > 0) {
                    if (!fields.push(value, nbits)) return false;
                }
                cur_ll = fsePrevState(&ll_table, p_ll, cur_ll, &value, &nbits) orelse return false;
                if (nbits > 0) {
                    if (!fields.push(value, nbits)) return false;
                }
            } else {
                if (!fields.push(@intCast(cur_ml), 6)) return false;
                if (!fields.push(@intCast(cur_of), 5)) return false;
                if (!fields.push(@intCast(cur_ll), 6)) return false;
            }
        }
        if (!fields.finish()) return false;
    }
    var all_same = block_len > 1;
    if (all_same) {
        for (1..block_len) |i| {
            if (data[start + i] != data[start]) {
                all_same = false;
                break;
            }
        }
    }
    const is_last: u32 = 0;
    _ = is_last;
    if (all_same) {
        const header: u32 = (1 << 1) | (@as(u32, @intCast(block_len)) << 3);
        for (0..3) |i| if (!out.appendByte(@truncate(header >> @intCast(i * 8)))) return false;
        return out.appendByte(data[start]);
    }
    if (block.len < block_len) {
        const header: u32 = (2 << 1) | (@as(u32, @intCast(block.len)) << 3);
        for (0..3) |i| if (!out.appendByte(@truncate(header >> @intCast(i * 8)))) return false;
        return out.append(block.ptr.?, block.len);
    }
    const header: u32 = @as(u32, @intCast(block_len)) << 3;
    for (0..3) |i| if (!out.appendByte(@truncate(header >> @intCast(i * 8)))) return false;
    return out.append(data + start, block_len);
}
fn zstdCompressFull(data: [*]const u8, len: usize, out: *OutBuf) bool {
    const magic = [4]u8{ 0x28, 0xb5, 0x2f, 0xfd };
    if (!out.append(&magic, magic.len)) return false;
    var fcs_flag: u8 = 0;
    var fcs_size: usize = 1;
    var fcs_value: u64 = len;
    if (len >= 256 and len <= 65791) {
        fcs_flag = 1;
        fcs_size = 2;
        fcs_value = len - 256;
    } else if (len > 65791 and len <= 0xffffffff) {
        fcs_flag = 2;
        fcs_size = 4;
    } else if (len > 0xffffffff) {
        fcs_flag = 3;
        fcs_size = 8;
    }
    if (!out.appendByte((fcs_flag << 6) | 0x20 | 0x04)) return false;
    for (0..fcs_size) |i| {
        if (!out.appendByte(@truncate(fcs_value >> @intCast(i * 8)))) return false;
    }
    const head_size = lzHeadSize(len);
    const head_mem = c.malloc(head_size * @sizeOf(i32)) orelse return false;
    defer c.free(head_mem);
    const head: [*]i32 = @ptrCast(@alignCast(head_mem));
    _ = c.memset(head_mem, 0xff, head_size * @sizeOf(i32));
    var prev_size: usize = 1024;
    while (prev_size < @min(len, @as(usize, 1 << 20))) prev_size *= 2;
    const prev_mem = c.malloc(prev_size * @sizeOf(i32)) orelse return false;
    defer c.free(prev_mem);
    _ = c.memset(prev_mem, 0xff, prev_size * @sizeOf(i32));
    const prev: [*]i32 = @ptrCast(@alignCast(prev_mem));
    var pos: usize = 0;
    while (true) {
        const take = @min(@as(usize, 128 * 1024), len - pos);
        var block_out = OutBuf{};
        defer block_out.deinit();
        if (take == 0) {
            const header: u32 = 1;
            for (0..3) |i| if (!out.appendByte(@truncate(header >> @intCast(i * 8)))) return false;
            break;
        }
        if (!zstdCompressBlock(data, pos, pos + take, head, head_size - 1, prev, prev_size - 1, prev_size - 16, &block_out)) return false;
        if (pos + take >= len) {
            block_out.ptr.?[0] |= 1;
        }
        if (!out.append(block_out.ptr.?, block_out.len)) return false;
        pos += take;
        if (pos >= len) break;
    }
    const checksum: u32 = @truncate(xxh64(data, len));
    for (0..4) |i| {
        if (!out.appendByte(@truncate(checksum >> @intCast(i * 8)))) return false;
    }
    return true;
}

pub fn zstdCompress(data: [*]const u8, len: usize, out: *OutBuf) bool {
    if (len > max_output) return false;
    return zstdCompressFull(data, len, out);
}
pub fn brotliCompress(data: [*]const u8, len: usize, out: *OutBuf) bool {
    if (len > max_output) return false;
    if (len < 32) return brotliCompressStored(data, len, out);
    var compressed = OutBuf{};
    defer compressed.deinit();
    if (!brotliCompressFull(data, len, &compressed)) return brotliCompressStored(data, len, out);
    if (compressed.len >= len + 16) return brotliCompressStored(data, len, out);
    return out.append(compressed.ptr.?, compressed.len);
}
fn compressExport(kind: u8, data: ?[*]const u8, len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) c_int {
    const op = out_ptr orelse return -1;
    const ol = out_len orelse return -1;
    op.* = null;
    ol.* = 0;
    if (len > 0 and data == null) return -1;
    if (len > max_output) return -1;
    const d: [*]const u8 = if (data) |p| p else @ptrFromInt(0x1000);
    var out = OutBuf{};
    const ok = switch (kind) {
        0 => deflateCompress(d, len, &out),
        1 => zlibCompress(d, len, &out),
        2 => gzipCompress(d, len, &out),
        3 => brotliCompress(d, len, &out),
        else => zstdCompress(d, len, &out),
    };
    if (!ok) {
        out.deinit();
        return -1;
    }
    if (out.ptr == null) {
        out.ptr = @ptrCast(c.malloc(1) orelse {
            out.deinit();
            return -1;
        });
    }
    op.* = out.ptr;
    ol.* = out.len;
    return 0;
}
pub export fn if_compress_deflate(data: ?[*]const u8, len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    return compressExport(0, data, len, out_ptr, out_len);
}
pub export fn if_compress_zlib(data: ?[*]const u8, len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    return compressExport(1, data, len, out_ptr, out_len);
}
pub export fn if_compress_gzip(data: ?[*]const u8, len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    return compressExport(2, data, len, out_ptr, out_len);
}

pub export fn if_compress_brotli(data: ?[*]const u8, len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    return compressExport(3, data, len, out_ptr, out_len);
}
pub export fn if_compress_zstd(data: ?[*]const u8, len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    return compressExport(4, data, len, out_ptr, out_len);
}
pub export fn if_brotli_compress(data: ?[*]const u8, len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    return compressExport(3, data, len, out_ptr, out_len);
}
pub export fn if_zstd_compress(data: ?[*]const u8, len: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    return compressExport(4, data, len, out_ptr, out_len);
}
pub export fn if_brotli_decompress_limited(data: ?[*]const u8, len: usize, limit: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const op = out_ptr orelse return -1;
    const ol = out_len orelse return -1;
    op.* = null;
    ol.* = 0;
    if (len > abi.max_alloc) return -1;
    const d = data orelse return -1;
    if (limit == 0 or limit > max_output) return -1;
    var out = OutBuf{ .limit = limit, .limit_set = true };
    if (!brotliDecompress(d, len, &out)) {
        out.deinit();
        return -1;
    }
    if (out.ptr == null) {
        out.ptr = @ptrCast(c.malloc(1) orelse {
            out.deinit();
            return -1;
        });
    }
    op.* = out.ptr;
    ol.* = out.len;
    return 0;
}
