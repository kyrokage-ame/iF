const abi = @import("abi.zig");
const psl = @import("psl.zig");
const c = abi.c;

const Z = [*:0]u8;
const CZ = [*:0]const u8;

fn Vec(comptime T: type) type {
    return struct {
        items: ?[*]T = null,
        len: usize = 0,
        cap: usize = 0,
        const Self = @This();
        fn ensure(self: *Self, need: usize) bool {
            if (need <= self.cap) return true;
            if (need > @divTrunc(~@as(usize, 0), @sizeOf(T))) return false;
            var nc: usize = if (self.cap == 0) 8 else self.cap * 2;
            while (nc < need) {
                if (nc > @divTrunc(~@as(usize, 0), 2)) {
                    nc = need;
                    break;
                }
                nc *= 2;
            }
            const raw = c.realloc(@ptrCast(self.items), nc * @sizeOf(T)) orelse return false;
            self.items = @ptrCast(@alignCast(raw));
            self.cap = nc;
            return true;
        }
        fn append(self: *Self, v: T) bool {
            if (!self.ensure(self.len + 1)) return false;
            self.items.?[self.len] = v;
            self.len += 1;
            return true;
        }
        fn appendSlice(self: *Self, s: []const T) bool {
            if (s.len == 0) return true;
            if (!self.ensure(self.len + s.len)) return false;
            _ = c.memcpy(@ptrCast(self.items.? + self.len), @ptrCast(s.ptr), s.len * @sizeOf(T));
            self.len += s.len;
            return true;
        }
        fn insertAt(self: *Self, idx_in: usize, v: T) bool {
            const idx = if (idx_in > self.len) self.len else idx_in;
            if (!self.ensure(self.len + 1)) return false;
            var i = self.len;
            while (i > idx) : (i -= 1) self.items.?[i] = self.items.?[i - 1];
            self.items.?[idx] = v;
            self.len += 1;
            return true;
        }
        fn removeAt(self: *Self, idx: usize) void {
            if (idx >= self.len) return;
            var i = idx;
            while (i + 1 < self.len) : (i += 1) self.items.?[i] = self.items.?[i + 1];
            self.len -= 1;
        }
        fn slice(self: *const Self) []T {
            if (self.items) |p| return p[0..self.len];
            return &[_]T{};
        }
        fn clear(self: *Self) void {
            self.len = 0;
        }
        fn deinit(self: *Self) void {
            c.free(@ptrCast(self.items));
            self.items = null;
            self.len = 0;
            self.cap = 0;
        }
    };
}

const Bytes = Vec(u8);

fn stableSort(comptime T: type, items: []T, comptime Ctx: type, ctx: Ctx, comptime less: fn (Ctx, T, T) bool) void {
    const n = items.len;
    if (n < 2) return;
    var tmp = Vec(T){};
    defer tmp.deinit();
    if (!tmp.ensure(n)) {
        var i: usize = 1;
        while (i < n) : (i += 1) {
            const cur = items[i];
            var j = i;
            while (j > 0 and less(ctx, cur, items[j - 1])) : (j -= 1) {
                items[j] = items[j - 1];
            }
            items[j] = cur;
        }
        return;
    }
    tmp.len = n;
    var width: usize = 1;
    while (width < n) : (width *= 2) {
        var lo: usize = 0;
        while (lo < n) : (lo += width * 2) {
            const mid = @min(lo + width, n);
            const hi = @min(lo + width * 2, n);
            var a = lo;
            var b = mid;
            var k = lo;
            while (a < mid and b < hi) : (k += 1) {
                if (less(ctx, items[b], items[a])) {
                    tmp.items.?[k] = items[b];
                    b += 1;
                } else {
                    tmp.items.?[k] = items[a];
                    a += 1;
                }
            }
            while (a < mid) : (a += 1) {
                tmp.items.?[k] = items[a];
                k += 1;
            }
            while (b < hi) : (b += 1) {
                tmp.items.?[k] = items[b];
                k += 1;
            }
        }
        @memcpy(items[0..n], tmp.items.?[0..n]);
    }
}

fn dupZ(s: []const u8) ?Z {
    const p = abi.allocBytes(s.len + 1) orelse return null;
    if (s.len > 0) _ = c.memcpy(p, s.ptr, s.len);
    p[s.len] = 0;
    return @ptrCast(p);
}
fn dupCZ(s: ?CZ) ?Z {
    const p = s orelse return null;
    return dupZ(abi.sliceZ(p));
}
fn freeZ(s: ?Z) void {
    c.free(@ptrCast(s));
}
fn sl(s: ?CZ) []const u8 {
    const p = s orelse return "";
    return abi.sliceZ(p);
}
fn eq(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    if (a.len == 0) return true;
    return c.memcmp(a.ptr, b.ptr, a.len) == 0;
}
fn lowerCh(ch: u8) u8 {
    if (ch >= 'A' and ch <= 'Z') return ch + 32;
    return ch;
}
fn ciEq(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    var i: usize = 0;
    while (i < a.len) : (i += 1) {
        if (lowerCh(a[i]) != lowerCh(b[i])) return false;
    }
    return true;
}
fn startsWith(a: []const u8, b: []const u8) bool {
    if (a.len < b.len) return false;
    return eq(a[0..b.len], b);
}
fn endsWith(a: []const u8, b: []const u8) bool {
    if (a.len < b.len) return false;
    return eq(a[a.len - b.len ..], b);
}
fn ciStartsWith(a: []const u8, b: []const u8) bool {
    if (a.len < b.len) return false;
    return ciEq(a[0..b.len], b);
}
fn indexOf(hay: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0) return 0;
    if (hay.len < needle.len) return null;
    var i: usize = 0;
    while (i + needle.len <= hay.len) : (i += 1) {
        if (eq(hay[i .. i + needle.len], needle)) return i;
    }
    return null;
}
fn indexOfFrom(hay: []const u8, needle: []const u8, from: usize) ?usize {
    if (from > hay.len) return null;
    const r = indexOf(hay[from..], needle) orelse return null;
    return from + r;
}
fn lastIndexOf(hay: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0) return hay.len;
    if (hay.len < needle.len) return null;
    var i = hay.len - needle.len + 1;
    while (i > 0) {
        i -= 1;
        if (eq(hay[i .. i + needle.len], needle)) return i;
    }
    return null;
}
fn isWs(ch: u8) bool {
    return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == 0x0B or ch == 0x0C;
}
fn trim(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and isWs(s[a])) a += 1;
    while (b > a and isWs(s[b - 1])) b -= 1;
    return s[a..b];
}
fn trimHttp(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and (s[a] == ' ' or s[a] == '\t' or s[a] == '\n' or s[a] == '\r')) a += 1;
    while (b > a and (s[b - 1] == ' ' or s[b - 1] == '\t' or s[b - 1] == '\n' or s[b - 1] == '\r')) b -= 1;
    return s[a..b];
}
fn parseI64(s_in: []const u8) ?i64 {
    const s = trim(s_in);
    if (s.len == 0) return null;
    var i: usize = 0;
    var neg = false;
    if (s[0] == '-' or s[0] == '+') {
        neg = s[0] == '-';
        i = 1;
    }
    if (i >= s.len) return null;
    var v: i64 = 0;
    var any = false;
    while (i < s.len) : (i += 1) {
        const ch = s[i];
        if (ch < '0' or ch > '9') return null;
        any = true;
        if (v > 900000000000000000) return null;
        v = v * 10 + @as(i64, ch - '0');
    }
    if (!any) return null;
    return if (neg) -v else v;
}
fn appendI64(out: *Bytes, v_in: i64) bool {
    var v = v_in;
    if (v < 0) {
        if (!out.append('-')) return false;
        v = -v;
    }
    return appendU64(out, @intCast(v));
}
fn appendU64(out: *Bytes, v_in: u64) bool {
    var tmp: [24]u8 = undefined;
    var n: usize = 0;
    var v = v_in;
    if (v == 0) return out.append('0');
    while (v > 0) {
        tmp[n] = @intCast('0' + (v % 10));
        n += 1;
        v /= 10;
    }
    while (n > 0) {
        n -= 1;
        if (!out.append(tmp[n])) return false;
    }
    return true;
}
fn appendF64(out: *Bytes, v: f64) bool {
    var buf: [64]u8 = undefined;
    const n = c.snprintf(&buf, buf.len, "%.17g", v);
    if (n <= 0) return false;
    const len: usize = @intCast(n);
    return out.appendSlice(buf[0..@min(len, buf.len - 1)]);
}
fn appendJsonStr(out: *Bytes, s: []const u8) bool {
    if (!out.append('"')) return false;
    for (s) |ch| {
        var ok = true;
        if (ch == '"') ok = out.appendSlice("\\\"") else if (ch == '\\') ok = out.appendSlice("\\\\") else if (ch == '\n') ok = out.appendSlice("\\n") else if (ch == '\r') ok = out.appendSlice("\\r") else if (ch == '\t') ok = out.appendSlice("\\t") else if (ch < 0x20) {
            const hex = "0123456789abcdef";
            ok = out.appendSlice("\\u00") and out.append(hex[ch >> 4]) and out.append(hex[ch & 15]);
        } else ok = out.append(ch);
        if (!ok) return false;
    }
    return out.append('"');
}
fn bytesToZ(out: *Bytes) ?Z {
    return dupZ(out.slice());
}
fn setOutZ(out: *?Z, s: []const u8) c_int {
    out.* = dupZ(s) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn nowMs() i64 {
    var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    _ = c.clock_gettime(0, &ts);
    return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
}
fn readWholeFile(path: CZ, out: *Bytes) bool {
    const f = c.fopen(path, "rb") orelse return false;
    defer _ = c.fclose(f);
    var buf: [8192]u8 = undefined;
    while (true) {
        const n = c.fread(&buf, 1, buf.len, f);
        if (n > 0) {
            if (out.len + n > 512 * 1024 * 1024) return false;
            if (!out.appendSlice(buf[0..n])) return false;
        }
        if (n < buf.len) break;
    }
    return true;
}
fn writeWholeFileAtomic(path: CZ, data: []const u8) bool {
    var tmp = Bytes{};
    defer tmp.deinit();
    if (!tmp.appendSlice(sl(path))) return false;
    if (!tmp.appendSlice(".tmp")) return false;
    if (!tmp.append(0)) return false;
    const tmpz: Z = @ptrCast(tmp.items.?);
    const f = c.fopen(tmpz, "wb") orelse return false;
    var ok = true;
    if (data.len > 0 and c.fwrite(data.ptr, 1, data.len, f) != data.len) ok = false;
    if (c.fclose(f) != 0) ok = false;
    if (!ok) {
        _ = c.remove(tmpz);
        return false;
    }
    if (c.rename(tmpz, path) != 0) {
        _ = c.remove(tmpz);
        return false;
    }
    return true;
}
fn putU32(out: *Bytes, v: u32) bool {
    var b: [4]u8 = undefined;
    b[0] = @intCast(v & 0xFF);
    b[1] = @intCast((v >> 8) & 0xFF);
    b[2] = @intCast((v >> 16) & 0xFF);
    b[3] = @intCast((v >> 24) & 0xFF);
    return out.appendSlice(&b);
}
fn putU64(out: *Bytes, v: u64) bool {
    var b: [8]u8 = undefined;
    var i: usize = 0;
    while (i < 8) : (i += 1) b[i] = @intCast((v >> @intCast(i * 8)) & 0xFF);
    return out.appendSlice(&b);
}
fn putI64(out: *Bytes, v: i64) bool {
    return putU64(out, @bitCast(v));
}
fn putStr(out: *Bytes, s: []const u8) bool {
    if (!putU32(out, @intCast(s.len))) return false;
    return out.appendSlice(s);
}
fn putOptStr(out: *Bytes, s: ?CZ) bool {
    if (s) |p| {
        if (!out.append(1)) return false;
        return putStr(out, sl(p));
    }
    return out.append(0);
}
const Reader = struct {
    data: []const u8,
    pos: usize = 0,
    fn u8v(self: *Reader) ?u8 {
        if (self.pos >= self.data.len) return null;
        const v = self.data[self.pos];
        self.pos += 1;
        return v;
    }
    fn u32v(self: *Reader) ?u32 {
        if (self.pos + 4 > self.data.len) return null;
        const d = self.data[self.pos .. self.pos + 4];
        self.pos += 4;
        return @as(u32, d[0]) | (@as(u32, d[1]) << 8) | (@as(u32, d[2]) << 16) | (@as(u32, d[3]) << 24);
    }
    fn u64v(self: *Reader) ?u64 {
        if (self.pos + 8 > self.data.len) return null;
        var v: u64 = 0;
        var i: usize = 0;
        while (i < 8) : (i += 1) v |= @as(u64, self.data[self.pos + i]) << @intCast(i * 8);
        self.pos += 8;
        return v;
    }
    fn i64v(self: *Reader) ?i64 {
        const v = self.u64v() orelse return null;
        return @bitCast(v);
    }
    fn str(self: *Reader) ?[]const u8 {
        const n = self.u32v() orelse return null;
        if (self.pos + n > self.data.len) return null;
        const s = self.data[self.pos .. self.pos + n];
        self.pos += n;
        return s;
    }
    fn optStr(self: *Reader) ?(?[]const u8) {
        const flag = self.u8v() orelse return null;
        if (flag == 0) return @as(?[]const u8, null);
        const s = self.str() orelse return null;
        return s;
    }
};
fn hexVal(ch: u8) ?u8 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}
fn pctDecodeInto(out: *Bytes, s: []const u8, plus_as_space: bool) bool {
    var i: usize = 0;
    while (i < s.len) {
        const ch = s[i];
        if (ch == '%' and i + 2 < s.len) {
            if (hexVal(s[i + 1])) |hi| {
                if (hexVal(s[i + 2])) |lo| {
                    if (!out.append(hi * 16 + lo)) return false;
                    i += 3;
                    continue;
                }
            }
        }
        if (ch == '+' and plus_as_space) {
            if (!out.append(' ')) return false;
        } else {
            if (!out.append(ch)) return false;
        }
        i += 1;
    }
    return true;
}
fn pctDecodeZ(s: []const u8, plus_as_space: bool) ?Z {
    var out = Bytes{};
    defer out.deinit();
    if (!pctDecodeInto(&out, s, plus_as_space)) return null;
    return bytesToZ(&out);
}
fn urlEncodeInto(out: *Bytes, s: []const u8) bool {
    const hex = "0123456789ABCDEF";
    for (s) |ch| {
        const keep = (ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') or ch == '*' or ch == '-' or ch == '.' or ch == '_';
        if (keep) {
            if (!out.append(ch)) return false;
        } else if (ch == ' ') {
            if (!out.append('+')) return false;
        } else {
            if (!out.append('%')) return false;
            if (!out.append(hex[ch >> 4])) return false;
            if (!out.append(hex[ch & 15])) return false;
        }
    }
    return true;
}

export fn if_wa_free(p: ?*anyopaque) callconv(.c) void {
    c.free(p);
}
export fn if_wa_now_ms() callconv(.c) i64 {
    return nowMs();
}

const b64_alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
fn b64Val(ch: u8) ?u8 {
    if (ch >= 'A' and ch <= 'Z') return ch - 'A';
    if (ch >= 'a' and ch <= 'z') return ch - 'a' + 26;
    if (ch >= '0' and ch <= '9') return ch - '0' + 52;
    if (ch == '+') return 62;
    if (ch == '/') return 63;
    return null;
}
export fn if_wa_btoa(input: ?[*]const u8, len: usize, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const p = input orelse {
        if (len != 0) return abi.ERR_INVALID;
        return setOutZ(out, "");
    };
    var i: usize = 0;
    while (i < len) : (i += 1) {
        if (p[i] > 0xFF) return abi.ERR_INVALID;
    }
    var buf = Bytes{};
    defer buf.deinit();
    i = 0;
    while (i + 3 <= len) : (i += 3) {
        const a: u32 = p[i];
        const b: u32 = p[i + 1];
        const d: u32 = p[i + 2];
        if (!buf.append(b64_alpha[a >> 2])) return abi.ERR_OOM;
        if (!buf.append(b64_alpha[((a & 3) << 4) | (b >> 4)])) return abi.ERR_OOM;
        if (!buf.append(b64_alpha[((b & 15) << 2) | (d >> 6)])) return abi.ERR_OOM;
        if (!buf.append(b64_alpha[d & 63])) return abi.ERR_OOM;
    }
    const rem = len - i;
    if (rem == 1) {
        const a: u32 = p[i];
        if (!buf.append(b64_alpha[a >> 2])) return abi.ERR_OOM;
        if (!buf.append(b64_alpha[(a & 3) << 4])) return abi.ERR_OOM;
        if (!buf.appendSlice("==")) return abi.ERR_OOM;
    } else if (rem == 2) {
        const a: u32 = p[i];
        const b: u32 = p[i + 1];
        if (!buf.append(b64_alpha[a >> 2])) return abi.ERR_OOM;
        if (!buf.append(b64_alpha[((a & 3) << 4) | (b >> 4)])) return abi.ERR_OOM;
        if (!buf.append(b64_alpha[(b & 15) << 2])) return abi.ERR_OOM;
        if (!buf.append('=')) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_atob(input: ?CZ, out: *?[*]u8, out_len: *usize) callconv(.c) c_int {
    out.* = null;
    out_len.* = 0;
    const s = sl(input);
    var clean = Bytes{};
    defer clean.deinit();
    for (s) |ch| {
        if (ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == 0x0C) continue;
        if (!clean.append(ch)) return abi.ERR_OOM;
    }
    var n = clean.len;
    if (n % 4 == 0) {
        var pad: usize = 0;
        while (pad < n and pad < 2 and clean.slice()[n - 1 - pad] == '=') pad += 1;
        n -= pad;
    }
    if (n % 4 == 1) return abi.ERR_INVALID;
    var buf = Bytes{};
    errdefer buf.deinit();
    var acc: u32 = 0;
    var acc_bits: u32 = 0;
    var i: usize = 0;
    while (i < n) : (i += 1) {
        const v = b64Val(clean.slice()[i]) orelse {
            buf.deinit();
            return abi.ERR_INVALID;
        };
        acc = (acc << 6) | v;
        acc_bits += 6;
        if (acc_bits >= 8) {
            acc_bits -= 8;
            const byte: u8 = @intCast((acc >> @intCast(acc_bits)) & 0xFF);
            if (!buf.append(byte)) {
                buf.deinit();
                return abi.ERR_OOM;
            }
        }
    }
    if (buf.len == 0) {
        buf.deinit();
        const p = abi.allocBytes(1) orelse return abi.ERR_OOM;
        p[0] = 0;
        out.* = p;
        out_len.* = 0;
        return abi.OK;
    }
    out.* = buf.items;
    out_len.* = buf.len;
    buf.items = null;
    buf.len = 0;
    buf.cap = 0;
    return abi.OK;
}

fn utf8EncodeCp(out: *Bytes, cp_in: u32) bool {
    var cp = cp_in;
    if (cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) cp = 0xFFFD;
    if (cp < 0x80) return out.append(@intCast(cp));
    if (cp < 0x800) {
        return out.append(@intCast(0xC0 | (cp >> 6))) and out.append(@intCast(0x80 | (cp & 0x3F)));
    }
    if (cp < 0x10000) {
        return out.append(@intCast(0xE0 | (cp >> 12))) and out.append(@intCast(0x80 | ((cp >> 6) & 0x3F))) and out.append(@intCast(0x80 | (cp & 0x3F)));
    }
    return out.append(@intCast(0xF0 | (cp >> 18))) and out.append(@intCast(0x80 | ((cp >> 12) & 0x3F))) and out.append(@intCast(0x80 | ((cp >> 6) & 0x3F))) and out.append(@intCast(0x80 | (cp & 0x3F)));
}
export fn if_wa_text_encode(input: ?[*]const u16, len: usize, out: *?[*]u8, out_len: *usize) callconv(.c) c_int {
    out.* = null;
    out_len.* = 0;
    var buf = Bytes{};
    errdefer buf.deinit();
    var i: usize = 0;
    while (i < len) {
        const p = input orelse return abi.ERR_INVALID;
        const u = p[i];
        if (u >= 0xD800 and u <= 0xDBFF) {
            if (i + 1 < len and p[i + 1] >= 0xDC00 and p[i + 1] <= 0xDFFF) {
                const cp: u32 = 0x10000 + ((@as(u32, u - 0xD800) << 10) | @as(u32, p[i + 1] - 0xDC00));
                if (!utf8EncodeCp(&buf, cp)) {
                    buf.deinit();
                    return abi.ERR_OOM;
                }
                i += 2;
            } else {
                if (!utf8EncodeCp(&buf, 0xFFFD)) {
                    buf.deinit();
                    return abi.ERR_OOM;
                }
                i += 1;
            }
        } else if (u >= 0xDC00 and u <= 0xDFFF) {
            if (!utf8EncodeCp(&buf, 0xFFFD)) {
                buf.deinit();
                return abi.ERR_OOM;
            }
            i += 1;
        } else {
            if (!utf8EncodeCp(&buf, u)) {
                buf.deinit();
                return abi.ERR_OOM;
            }
            i += 1;
        }
    }
    if (buf.len == 0) {
        buf.deinit();
        const p = abi.allocBytes(1) orelse return abi.ERR_OOM;
        p[0] = 0;
        out.* = p;
        return abi.OK;
    }
    out.* = buf.items;
    out_len.* = buf.len;
    buf.items = null;
    buf.len = 0;
    buf.cap = 0;
    return abi.OK;
}
export fn if_wa_text_encode_utf8(input: ?CZ, out: *?[*]u8, out_len: *usize) callconv(.c) c_int {
    const s = sl(input);
    out.* = null;
    out_len.* = 0;
    const p = abi.allocBytes(s.len + 1) orelse return abi.ERR_OOM;
    if (s.len > 0) _ = c.memcpy(p, s.ptr, s.len);
    p[s.len] = 0;
    out.* = p;
    out_len.* = s.len;
    return abi.OK;
}
export fn if_wa_text_encode_into(input: ?[*]const u16, len: usize, dst: ?[*]u8, cap: usize, out_read: *usize, out_written: *usize) callconv(.c) c_int {
    out_read.* = 0;
    out_written.* = 0;
    var written: usize = 0;
    var i: usize = 0;
    while (i < len) {
        const p = input orelse return abi.ERR_INVALID;
        const u = p[i];
        var cp: u32 = u;
        var consumed: usize = 1;
        if (u >= 0xD800 and u <= 0xDBFF) {
            if (i + 1 < len and p[i + 1] >= 0xDC00 and p[i + 1] <= 0xDFFF) {
                cp = 0x10000 + ((@as(u32, u - 0xD800) << 10) | @as(u32, p[i + 1] - 0xDC00));
                consumed = 2;
            } else cp = 0xFFFD;
        } else if (u >= 0xDC00 and u <= 0xDFFF) cp = 0xFFFD;
        var tmp = Bytes{};
        defer tmp.deinit();
        if (!utf8EncodeCp(&tmp, cp)) return abi.ERR_OOM;
        if (written + tmp.len > cap) break;
        const d = dst orelse return abi.ERR_INVALID;
        _ = c.memcpy(d + written, tmp.items.?, tmp.len);
        written += tmp.len;
        i += consumed;
    }
    out_read.* = i;
    out_written.* = written;
    return abi.OK;
}


extern fn if_enc_whatwg_from_label(label: ?CZ, out_enc: ?*c_int, out_name: ?*?CZ) callconv(.c) c_int;
extern fn if_enc_extra_decode_append_utf8(enc: c_int, data: ?[*]const u8, len: usize, out: ?*abi.Buf, errors: ?*usize) callconv(.c) c_int;
extern fn if_enc_extra_encode_append_utf8(enc: c_int, utf8: ?[*]const u8, len: usize, out: ?*abi.Buf, errors: ?*usize) callconv(.c) c_int;
extern fn if_enc_stream_new(enc: c_int) callconv(.c) ?*anyopaque;
extern fn if_enc_stream_free(state: ?*anyopaque) callconv(.c) void;
extern fn if_enc_stream_reset(state: ?*anyopaque) callconv(.c) void;
extern fn if_enc_stream_feed(state: ?*anyopaque, data: ?[*]const u8, len: usize, final: bool, out: ?*abi.Buf, errors: ?*usize) callconv(.c) c_int;

pub const TextDecoder = struct {
    enc_id: c_int = 1,
    name: []const u8 = "utf-8",
    fatal: bool = false,
    ignore_bom: bool = false,
    stream_state: ?*anyopaque = null,
    started: bool = false,
    bom_prefix: [3]u8 = .{ 0, 0, 0 },
    bom_prefix_len: usize = 0,
};
fn whatwgNameLower(name: []const u8) []const u8 {
    const table = [_][2][]const u8{
        .{ "UTF-8", "utf-8" }, .{ "UTF-16LE", "utf-16le" }, .{ "UTF-16BE", "utf-16be" },
        .{ "IBM866", "ibm866" }, .{ "ISO-8859-2", "iso-8859-2" }, .{ "ISO-8859-3", "iso-8859-3" },
        .{ "ISO-8859-4", "iso-8859-4" }, .{ "ISO-8859-5", "iso-8859-5" }, .{ "ISO-8859-6", "iso-8859-6" },
        .{ "ISO-8859-7", "iso-8859-7" }, .{ "ISO-8859-8", "iso-8859-8" }, .{ "ISO-8859-8-I", "iso-8859-8-i" },
        .{ "ISO-8859-10", "iso-8859-10" }, .{ "ISO-8859-13", "iso-8859-13" }, .{ "ISO-8859-14", "iso-8859-14" },
        .{ "ISO-8859-15", "iso-8859-15" }, .{ "ISO-8859-16", "iso-8859-16" }, .{ "KOI8-R", "koi8-r" },
        .{ "KOI8-U", "koi8-u" }, .{ "Shift_JIS", "shift_jis" }, .{ "EUC-JP", "euc-jp" },
        .{ "ISO-2022-JP", "iso-2022-jp" }, .{ "GBK", "gbk" }, .{ "GB18030", "gb18030" },
        .{ "Big5", "big5" }, .{ "EUC-KR", "euc-kr" },
    };
    for (table) |pair| {
        if (eq(name, pair[0])) return pair[1];
    }
    return name;
}
fn encodingFromLabel(label: []const u8, out_name: *[]const u8) ?c_int {
    const t = trim(label);
    if (t.len == 0) return null;
    var zbuf: [128]u8 = undefined;
    if (t.len >= zbuf.len) return null;
    _ = c.memcpy(&zbuf, t.ptr, t.len);
    zbuf[t.len] = 0;
    var enc: c_int = 0;
    var name_ptr: ?CZ = null;
    if (if_enc_whatwg_from_label(@ptrCast(&zbuf), &enc, &name_ptr) != abi.OK) return null;
    if (enc == 101) return null;
    if (enc == 4 or enc == 5 or enc == 10 or enc == 15) return null;
    if (!((enc >= 1 and enc <= 41) or enc == 100)) return null;
    if (enc == 39) enc = 40;
    out_name.* = whatwgNameLower(sl(name_ptr));
    if (enc == 40 and eq(out_name.*, "macintosh")) out_name.* = "x-mac-cyrillic";
    return enc;
}
export fn if_wa_decoder_new(label: ?CZ, fatal: bool, ignore_bom: bool) callconv(.c) ?*TextDecoder {
    var name: []const u8 = "utf-8";
    const enc = encodingFromLabel(if (label) |p| sl(p) else "utf-8", &name) orelse return null;
    const d = abi.create(TextDecoder) orelse return null;
    d.enc_id = enc;
    d.name = name;
    d.fatal = fatal;
    d.ignore_bom = ignore_bom;
    d.stream_state = if_enc_stream_new(enc);
    if (d.stream_state == null) {
        c.free(@ptrCast(d));
        return null;
    }
    return d;
}
export fn if_wa_decoder_destroy(d: ?*TextDecoder) callconv(.c) void {
    const p = d orelse return;
    if_enc_stream_free(p.stream_state);
    c.free(@ptrCast(p));
}
export fn if_wa_decoder_encoding(d: ?*const TextDecoder, out: *?Z) callconv(.c) c_int {
    const p = d orelse return abi.ERR_INVALID;
    return setOutZ(out, p.name);
}
export fn if_wa_decoder_fatal(d: ?*const TextDecoder) callconv(.c) bool {
    const p = d orelse return false;
    return p.fatal;
}
export fn if_wa_decoder_ignore_bom(d: ?*const TextDecoder) callconv(.c) bool {
    const p = d orelse return false;
    return p.ignore_bom;
}
export fn if_wa_decoder_reset(d: ?*TextDecoder) callconv(.c) c_int {
    const p = d orelse return abi.ERR_INVALID;
    if_enc_stream_reset(p.stream_state);
    p.started = false;
    p.bom_prefix_len = 0;
    return abi.OK;
}
fn decoderBom(d: *const TextDecoder) []const u8 {
    return switch (d.enc_id) {
        1 => "\xEF\xBB\xBF",
        2 => "\xFF\xFE",
        3 => "\xFE\xFF",
        else => "",
    };
}
export fn if_wa_decoder_decode(d: ?*TextDecoder, data: ?[*]const u8, len: usize, stream: bool, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const p = d orelse return abi.ERR_INVALID;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    const slice: []const u8 = if (data) |ptr| ptr[0..len] else "";
    var input = Bytes{};
    defer input.deinit();
    if (p.bom_prefix_len > 0) {
        if (!input.appendSlice(p.bom_prefix[0..p.bom_prefix_len])) return abi.ERR_OOM;
        p.bom_prefix_len = 0;
    }
    if (!input.appendSlice(slice)) return abi.ERR_OOM;
    var bytes = input.slice();
    if (!p.started) {
        const bom = decoderBom(p);
        if (bom.len > 0) {
            if (bytes.len < bom.len and stream and eq(bytes, bom[0..bytes.len])) {
                _ = c.memcpy(&p.bom_prefix, bytes.ptr, bytes.len);
                p.bom_prefix_len = bytes.len;
                return setOutZ(out, "");
            }
            if (bytes.len >= bom.len and eq(bytes[0..bom.len], bom)) {
                if (p.ignore_bom) {
                    var buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
                    defer c.free(buf.data);
                    var errs: usize = 0;
                    const rest = bytes[bom.len..];
                    const rc = if_enc_stream_feed(p.stream_state, if (rest.len > 0) rest.ptr else null, rest.len, !stream, &buf, &errs);
                    if (rc != abi.OK) return rc;
                    if (p.fatal and errs > 0) {
                        if (!stream) _ = if_wa_decoder_reset(p);
                        return abi.ERR_PARSE;
                    }
                    p.started = true;
                    if (!stream) _ = if_wa_decoder_reset(p);
                    var joined = Bytes{};
                    defer joined.deinit();
                    if (!joined.appendSlice("\xEF\xBB\xBF")) return abi.ERR_OOM;
                    if (buf.data) |bp| {
                        if (!joined.appendSlice(bp[0..buf.len])) return abi.ERR_OOM;
                    }
                    return setOutZ(out, joined.slice());
                }
                bytes = bytes[bom.len..];
            }
        }
        p.started = true;
    }
    var buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(buf.data);
    var errs: usize = 0;
    const rc = if_enc_stream_feed(p.stream_state, if (bytes.len > 0) bytes.ptr else null, bytes.len, !stream, &buf, &errs);
    if (!stream) _ = if_wa_decoder_reset(p);
    if (rc != abi.OK) return rc;
    if (p.fatal and errs > 0) return abi.ERR_PARSE;
    const text: []const u8 = if (buf.data) |bp| bp[0..buf.len] else "";
    return setOutZ(out, text);
}
export fn if_wa_text_decode(label: ?CZ, data: ?[*]const u8, len: usize, fatal: bool, ignore_bom: bool, out: *?Z) callconv(.c) c_int {
    const d = if_wa_decoder_new(label, fatal, ignore_bom) orelse return abi.ERR_UNSUPPORTED;
    defer if_wa_decoder_destroy(d);
    return if_wa_decoder_decode(d, data, len, false, out);
}
export fn if_wa_text_decode_b64(label: ?CZ, b64: ?CZ, fatal: bool, ignore_bom: bool, out: *?Z) callconv(.c) c_int {
    out.* = null;
    var raw: ?[*]u8 = null;
    var raw_len: usize = 0;
    const rc = if_wa_atob(b64, &raw, &raw_len);
    if (rc != abi.OK) return rc;
    defer c.free(raw);
    return if_wa_text_decode(label, raw, raw_len, fatal, ignore_bom, out);
}
export fn if_wa_text_encode_label(label: ?CZ, utf8: ?CZ, out: *?[*]u8, out_len: *usize) callconv(.c) c_int {
    out.* = null;
    out_len.* = 0;
    var name: []const u8 = "";
    const enc = encodingFromLabel(sl(label), &name) orelse return abi.ERR_UNSUPPORTED;
    const text = sl(utf8);
    var buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    var errs: usize = 0;
    const rc = if_enc_extra_encode_append_utf8(enc, if (text.len > 0) text.ptr else null, text.len, &buf, &errs);
    if (rc != abi.OK) {
        c.free(buf.data);
        return rc;
    }
    if (buf.data == null) {
        const empty = abi.allocBytes(1) orelse return abi.ERR_OOM;
        empty[0] = 0;
        out.* = empty;
        return abi.OK;
    }
    out.* = buf.data;
    out_len.* = buf.len;
    return abi.OK;
}

const Pair = struct { name: Z, value: Z };
fn freePairs(list: *Vec(Pair)) void {
    for (list.slice()) |pr| {
        freeZ(pr.name);
        freeZ(pr.value);
    }
    list.deinit();
}
pub const UrlSearchParams = struct {
    pairs: Vec(Pair) = .{},
};
export fn if_wa_usp_new(init: ?CZ) callconv(.c) ?*UrlSearchParams {
    const p = abi.create(UrlSearchParams) orelse return null;
    if (init) |s| {
        var text = sl(s);
        if (startsWith(text, "?")) text = text[1..];
        if (text.len > 0) {
            var start: usize = 0;
            while (start <= text.len) {
                var end = start;
                while (end < text.len and text[end] != '&') end += 1;
                const part = text[start..end];
                if (part.len > 0) {
                    const eqpos = indexOf(part, "=");
                    const raw_name = if (eqpos) |e| part[0..e] else part;
                    const raw_value = if (eqpos) |e| part[e + 1 ..] else "";
                    const name = pctDecodeZ(raw_name, true) orelse {
                        if_wa_usp_destroy(p);
                        return null;
                    };
                    const value = pctDecodeZ(raw_value, true) orelse {
                        freeZ(name);
                        if_wa_usp_destroy(p);
                        return null;
                    };
                    if (!p.pairs.append(.{ .name = name, .value = value })) {
                        freeZ(name);
                        freeZ(value);
                        if_wa_usp_destroy(p);
                        return null;
                    }
                }
                if (end >= text.len) break;
                start = end + 1;
            }
        }
    }
    return p;
}
export fn if_wa_usp_destroy(p: ?*UrlSearchParams) callconv(.c) void {
    const v = p orelse return;
    freePairs(&v.pairs);
    c.free(@ptrCast(v));
}
export fn if_wa_usp_clone(p: ?*const UrlSearchParams) callconv(.c) ?*UrlSearchParams {
    const src = p orelse return null;
    const n = abi.create(UrlSearchParams) orelse return null;
    for (src.pairs.slice()) |pr| {
        if (if_wa_usp_append(n, pr.name, pr.value) != abi.OK) {
            if_wa_usp_destroy(n);
            return null;
        }
    }
    return n;
}
export fn if_wa_usp_append(p: ?*UrlSearchParams, name: ?CZ, value: ?CZ) callconv(.c) c_int {
    const v = p orelse return abi.ERR_INVALID;
    const n = dupZ(sl(name)) orelse return abi.ERR_OOM;
    const val = dupZ(sl(value)) orelse {
        freeZ(n);
        return abi.ERR_OOM;
    };
    if (!v.pairs.append(.{ .name = n, .value = val })) {
        freeZ(n);
        freeZ(val);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_wa_usp_set(p: ?*UrlSearchParams, name: ?CZ, value: ?CZ) callconv(.c) c_int {
    const v = p orelse return abi.ERR_INVALID;
    var found = false;
    var i: usize = 0;
    while (i < v.pairs.len) {
        if (eq(sl(v.pairs.slice()[i].name), sl(name))) {
            if (!found) {
                const nv = dupZ(sl(value)) orelse return abi.ERR_OOM;
                freeZ(v.pairs.slice()[i].value);
                v.pairs.items.?[i].value = nv;
                found = true;
                i += 1;
            } else {
                freeZ(v.pairs.slice()[i].name);
                freeZ(v.pairs.slice()[i].value);
                v.pairs.removeAt(i);
            }
        } else i += 1;
    }
    if (!found) return if_wa_usp_append(p, name, value);
    return abi.OK;
}
export fn if_wa_usp_get(p: ?*const UrlSearchParams, name: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = p orelse return abi.ERR_INVALID;
    for (v.pairs.slice()) |pr| {
        if (eq(sl(pr.name), sl(name))) return setOutZ(out, sl(pr.value));
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_usp_get_all(p: ?*const UrlSearchParams, name: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = p orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    var first = true;
    for (v.pairs.slice()) |pr| {
        if (eq(sl(pr.name), sl(name))) {
            if (!first) {
                if (!buf.append('\n')) return abi.ERR_OOM;
            }
            first = false;
            if (!buf.appendSlice(sl(pr.value))) return abi.ERR_OOM;
        }
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_usp_has(p: ?*const UrlSearchParams, name: ?CZ, value: ?CZ) callconv(.c) bool {
    const v = p orelse return false;
    for (v.pairs.slice()) |pr| {
        if (eq(sl(pr.name), sl(name))) {
            if (value == null) return true;
            if (eq(sl(pr.value), sl(value))) return true;
        }
    }
    return false;
}
export fn if_wa_usp_delete(p: ?*UrlSearchParams, name: ?CZ, value: ?CZ) callconv(.c) c_int {
    const v = p orelse return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < v.pairs.len) {
        const pr = v.pairs.slice()[i];
        if (eq(sl(pr.name), sl(name)) and (value == null or eq(sl(pr.value), sl(value)))) {
            freeZ(pr.name);
            freeZ(pr.value);
            v.pairs.removeAt(i);
        } else i += 1;
    }
    return abi.OK;
}
export fn if_wa_usp_size(p: ?*const UrlSearchParams) callconv(.c) usize {
    const v = p orelse return 0;
    return v.pairs.len;
}
export fn if_wa_usp_entry_at(p: ?*const UrlSearchParams, idx: usize, out_name: *?Z, out_value: *?Z) callconv(.c) c_int {
    out_name.* = null;
    out_value.* = null;
    const v = p orelse return abi.ERR_INVALID;
    if (idx >= v.pairs.len) return abi.ERR_NOT_FOUND;
    const pr = v.pairs.slice()[idx];
    var rc = setOutZ(out_name, sl(pr.name));
    if (rc != abi.OK) return rc;
    rc = setOutZ(out_value, sl(pr.value));
    if (rc != abi.OK) {
        freeZ(out_name.*);
        out_name.* = null;
    }
    return rc;
}
fn uspPairLess(_: void, a: Pair, b: Pair) bool {
    return c.strcmp(a.name, b.name) < 0;
}
export fn if_wa_usp_sort(p: ?*UrlSearchParams) callconv(.c) void {
    const v = p orelse return;
    stableSort(Pair, v.pairs.slice(), void, {}, uspPairLess);
}
export fn if_wa_usp_to_string(p: ?*const UrlSearchParams, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = p orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    for (v.pairs.slice(), 0..) |pr, i| {
        if (i > 0) {
            if (!buf.append('&')) return abi.ERR_OOM;
        }
        if (!urlEncodeInto(&buf, sl(pr.name))) return abi.ERR_OOM;
        if (!buf.append('=')) return abi.ERR_OOM;
        if (!urlEncodeInto(&buf, sl(pr.value))) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}

pub const Headers = struct {
    pairs: Vec(Pair) = .{},
};
fn validHeaderName(name: []const u8) bool {
    if (name.len == 0) return false;
    for (name) |ch| {
        const ok = (ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') or ch == '!' or ch == '#' or ch == '$' or ch == '%' or ch == '&' or ch == '\'' or ch == '*' or ch == '+' or ch == '-' or ch == '.' or ch == '^' or ch == '_' or ch == '`' or ch == '|' or ch == '~';
        if (!ok) return false;
    }
    return true;
}
fn validHeaderValue(value: []const u8) bool {
    for (value) |ch| {
        if (ch == 0 or ch == '\r' or ch == '\n') return false;
    }
    return true;
}
fn lowerDupZ(s: []const u8) ?Z {
    const p = dupZ(s) orelse return null;
    var i: usize = 0;
    while (p[i] != 0) : (i += 1) p[i] = lowerCh(p[i]);
    return p;
}
export fn if_wa_headers_new() callconv(.c) ?*Headers {
    return abi.create(Headers);
}
export fn if_wa_headers_destroy(h: ?*Headers) callconv(.c) void {
    const v = h orelse return;
    freePairs(&v.pairs);
    c.free(@ptrCast(v));
}
export fn if_wa_headers_clone(h: ?*const Headers) callconv(.c) ?*Headers {
    const src = h orelse return null;
    const n = if_wa_headers_new() orelse return null;
    for (src.pairs.slice()) |pr| {
        const name = dupZ(sl(pr.name)) orelse {
            if_wa_headers_destroy(n);
            return null;
        };
        const value = dupZ(sl(pr.value)) orelse {
            freeZ(name);
            if_wa_headers_destroy(n);
            return null;
        };
        if (!n.pairs.append(.{ .name = name, .value = value })) {
            freeZ(name);
            freeZ(value);
            if_wa_headers_destroy(n);
            return null;
        }
    }
    return n;
}
export fn if_wa_headers_append(h: ?*Headers, name: ?CZ, value: ?CZ) callconv(.c) c_int {
    const v = h orelse return abi.ERR_INVALID;
    const raw_name = sl(name);
    if (!validHeaderName(raw_name)) return abi.ERR_INVALID;
    const raw_value = trimHttp(sl(value));
    if (!validHeaderValue(raw_value)) return abi.ERR_INVALID;
    const lname = lowerDupZ(raw_name) orelse return abi.ERR_OOM;
    if (!eq(sl(lname), "set-cookie")) {
        for (v.pairs.slice(), 0..) |pr, i| {
            if (eq(sl(pr.name), sl(lname))) {
                var buf = Bytes{};
                defer buf.deinit();
                if (!buf.appendSlice(sl(pr.value))) {
                    freeZ(lname);
                    return abi.ERR_OOM;
                }
                if (!buf.appendSlice(", ")) {
                    freeZ(lname);
                    return abi.ERR_OOM;
                }
                if (!buf.appendSlice(raw_value)) {
                    freeZ(lname);
                    return abi.ERR_OOM;
                }
                const nv = bytesToZ(&buf) orelse {
                    freeZ(lname);
                    return abi.ERR_OOM;
                };
                freeZ(v.pairs.slice()[i].value);
                v.pairs.items.?[i].value = nv;
                freeZ(lname);
                return abi.OK;
            }
        }
    }
    const val = dupZ(raw_value) orelse {
        freeZ(lname);
        return abi.ERR_OOM;
    };
    if (!v.pairs.append(.{ .name = lname, .value = val })) {
        freeZ(lname);
        freeZ(val);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_wa_headers_set(h: ?*Headers, name: ?CZ, value: ?CZ) callconv(.c) c_int {
    const v = h orelse return abi.ERR_INVALID;
    const raw_name = sl(name);
    if (!validHeaderName(raw_name)) return abi.ERR_INVALID;
    const raw_value = trimHttp(sl(value));
    if (!validHeaderValue(raw_value)) return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < v.pairs.len) {
        if (ciEq(sl(v.pairs.slice()[i].name), raw_name)) {
            freeZ(v.pairs.slice()[i].name);
            freeZ(v.pairs.slice()[i].value);
            v.pairs.removeAt(i);
        } else i += 1;
    }
    const lname = lowerDupZ(raw_name) orelse return abi.ERR_OOM;
    const val = dupZ(raw_value) orelse {
        freeZ(lname);
        return abi.ERR_OOM;
    };
    if (!v.pairs.append(.{ .name = lname, .value = val })) {
        freeZ(lname);
        freeZ(val);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_wa_headers_get(h: ?*const Headers, name: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = h orelse return abi.ERR_INVALID;
    if (!validHeaderName(sl(name))) return abi.ERR_INVALID;
    if (ciEq(sl(name), "set-cookie")) return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    var found = false;
    for (v.pairs.slice()) |pr| {
        if (ciEq(sl(pr.name), sl(name))) {
            if (found) {
                if (!buf.appendSlice(", ")) return abi.ERR_OOM;
            }
            found = true;
            if (!buf.appendSlice(sl(pr.value))) return abi.ERR_OOM;
        }
    }
    if (!found) return abi.ERR_NOT_FOUND;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_headers_get_set_cookie(h: ?*const Headers, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = h orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    var first = true;
    for (v.pairs.slice()) |pr| {
        if (eq(sl(pr.name), "set-cookie")) {
            if (!first) {
                if (!buf.append('\n')) return abi.ERR_OOM;
            }
            first = false;
            if (!buf.appendSlice(sl(pr.value))) return abi.ERR_OOM;
        }
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_headers_has(h: ?*const Headers, name: ?CZ) callconv(.c) bool {
    const v = h orelse return false;
    if (!validHeaderName(sl(name))) return false;
    for (v.pairs.slice()) |pr| {
        if (ciEq(sl(pr.name), sl(name))) return true;
    }
    return false;
}
export fn if_wa_headers_delete(h: ?*Headers, name: ?CZ) callconv(.c) c_int {
    const v = h orelse return abi.ERR_INVALID;
    if (!validHeaderName(sl(name))) return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < v.pairs.len) {
        if (ciEq(sl(v.pairs.slice()[i].name), sl(name))) {
            freeZ(v.pairs.slice()[i].name);
            freeZ(v.pairs.slice()[i].value);
            v.pairs.removeAt(i);
        } else i += 1;
    }
    return abi.OK;
}
fn headerIndexLess(h: *const Headers, a: usize, b: usize) bool {
    return c.strcmp(h.pairs.slice()[a].name, h.pairs.slice()[b].name) < 0;
}
fn sortedHeaderIndices(h: *const Headers, idxs: *Vec(usize)) bool {
    for (h.pairs.slice(), 0..) |_, i| {
        if (!idxs.append(i)) return false;
    }
    stableSort(usize, idxs.slice(), *const Headers, h, headerIndexLess);
    return true;
}
export fn if_wa_headers_count(h: ?*const Headers) callconv(.c) usize {
    const v = h orelse return 0;
    return v.pairs.len;
}
export fn if_wa_headers_entry_at(h: ?*const Headers, idx: usize, out_name: *?Z, out_value: *?Z) callconv(.c) c_int {
    out_name.* = null;
    out_value.* = null;
    const v = h orelse return abi.ERR_INVALID;
    var idxs = Vec(usize){};
    defer idxs.deinit();
    if (!sortedHeaderIndices(v, &idxs)) return abi.ERR_OOM;
    if (idx >= idxs.len) return abi.ERR_NOT_FOUND;
    const pr = v.pairs.slice()[idxs.slice()[idx]];
    var rc = setOutZ(out_name, sl(pr.name));
    if (rc != abi.OK) return rc;
    rc = setOutZ(out_value, sl(pr.value));
    if (rc != abi.OK) {
        freeZ(out_name.*);
        out_name.* = null;
    }
    return rc;
}
export fn if_wa_headers_from_pairs(h: ?*Headers, text: ?CZ) callconv(.c) c_int {
    const v = h orelse return abi.ERR_INVALID;
    _ = v;
    const s = sl(text);
    var start: usize = 0;
    while (start <= s.len) {
        var end = start;
        while (end < s.len and s[end] != '\n') end += 1;
        var line = s[start..end];
        if (line.len > 0 and line[line.len - 1] == '\r') line = line[0 .. line.len - 1];
        if (line.len > 0) {
            const colon = indexOf(line, ":") orelse return abi.ERR_PARSE;
            const name = trim(line[0..colon]);
            const value = trimHttp(line[colon + 1 ..]);
            const nz = dupZ(name) orelse return abi.ERR_OOM;
            defer freeZ(nz);
            const vz = dupZ(value) orelse return abi.ERR_OOM;
            defer freeZ(vz);
            const rc = if_wa_headers_append(h, nz, vz);
            if (rc != abi.OK) return rc;
        }
        if (end >= s.len) break;
        start = end + 1;
    }
    return abi.OK;
}
export fn if_wa_headers_to_string(h: ?*const Headers, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = h orelse return abi.ERR_INVALID;
    var idxs = Vec(usize){};
    defer idxs.deinit();
    if (!sortedHeaderIndices(v, &idxs)) return abi.ERR_OOM;
    var buf = Bytes{};
    defer buf.deinit();
    for (idxs.slice()) |i| {
        const pr = v.pairs.slice()[i];
        if (!buf.appendSlice(sl(pr.name))) return abi.ERR_OOM;
        if (!buf.appendSlice(": ")) return abi.ERR_OOM;
        if (!buf.appendSlice(sl(pr.value))) return abi.ERR_OOM;
        if (!buf.appendSlice("\r\n")) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}

pub const Blob = struct {
    data: Bytes = .{},
    typ: Z,
    name: ?Z = null,
    last_modified: i64 = 0,
    is_file: bool = false,
};
fn normalizeBlobType(t: []const u8) ?Z {
    for (t) |ch| {
        if (ch < 0x20 or ch > 0x7E) return dupZ("");
    }
    return lowerDupZ(t);
}
fn blobAlloc(data: []const u8, typ: []const u8) ?*Blob {
    const b = abi.create(Blob) orelse return null;
    b.typ = normalizeBlobType(typ) orelse {
        c.free(@ptrCast(b));
        return null;
    };
    if (!b.data.appendSlice(data)) {
        freeZ(b.typ);
        c.free(@ptrCast(b));
        return null;
    }
    return b;
}
export fn if_wa_blob_new(data: ?[*]const u8, len: usize, typ: ?CZ) callconv(.c) ?*Blob {
    if (len > 0 and data == null) return null;
    const slice: []const u8 = if (data) |p| p[0..len] else "";
    return blobAlloc(slice, sl(typ));
}
export fn if_wa_blob_new_text(text: ?CZ, typ: ?CZ) callconv(.c) ?*Blob {
    return blobAlloc(sl(text), sl(typ));
}
export fn if_wa_file_new(data: ?[*]const u8, len: usize, name: ?CZ, typ: ?CZ, last_modified: i64) callconv(.c) ?*Blob {
    const b = if_wa_blob_new(data, len, typ) orelse return null;
    b.name = dupZ(sl(name)) orelse {
        if_wa_blob_destroy(b);
        return null;
    };
    b.last_modified = if (last_modified != 0) last_modified else nowMs();
    b.is_file = true;
    return b;
}
export fn if_wa_blob_destroy(b: ?*Blob) callconv(.c) void {
    const v = b orelse return;
    v.data.deinit();
    freeZ(v.typ);
    freeZ(v.name);
    c.free(@ptrCast(v));
}
export fn if_wa_blob_size(b: ?*const Blob) callconv(.c) usize {
    const v = b orelse return 0;
    return v.data.len;
}
export fn if_wa_blob_type(b: ?*const Blob, out: *?Z) callconv(.c) c_int {
    const v = b orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.typ));
}
export fn if_wa_blob_name(b: ?*const Blob, out: *?Z) callconv(.c) c_int {
    const v = b orelse return abi.ERR_INVALID;
    if (v.name) |n| return setOutZ(out, sl(n));
    out.* = null;
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_blob_last_modified(b: ?*const Blob) callconv(.c) i64 {
    const v = b orelse return 0;
    return v.last_modified;
}
export fn if_wa_blob_is_file(b: ?*const Blob) callconv(.c) bool {
    const v = b orelse return false;
    return v.is_file;
}
export fn if_wa_blob_slice(b: ?*const Blob, start_in: i64, end_in: i64, has_end: bool, typ: ?CZ) callconv(.c) ?*Blob {
    const v = b orelse return null;
    const size: i64 = @intCast(v.data.len);
    var start = start_in;
    if (start < 0) start = @max(size + start, 0);
    if (start > size) start = size;
    var end: i64 = if (has_end) end_in else size;
    if (end < 0) end = @max(size + end, 0);
    if (end > size) end = size;
    if (end < start) end = start;
    const s: usize = @intCast(start);
    const e: usize = @intCast(end);
    return blobAlloc(v.data.slice()[s..e], if (typ) |t| sl(t) else "");
}
export fn if_wa_blob_read(b: ?*const Blob, offset: usize, dst: ?[*]u8, cap: usize) callconv(.c) usize {
    const v = b orelse return 0;
    const d = dst orelse return 0;
    if (offset >= v.data.len) return 0;
    const n = @min(cap, v.data.len - offset);
    if (n > 0) _ = c.memcpy(d, v.data.items.? + offset, n);
    return n;
}
export fn if_wa_blob_array_buffer(b: ?*const Blob, out: *?[*]u8, out_len: *usize) callconv(.c) c_int {
    out.* = null;
    out_len.* = 0;
    const v = b orelse return abi.ERR_INVALID;
    const p = abi.allocBytes(v.data.len + 1) orelse return abi.ERR_OOM;
    if (v.data.len > 0) _ = c.memcpy(p, v.data.items.?, v.data.len);
    p[v.data.len] = 0;
    out.* = p;
    out_len.* = v.data.len;
    return abi.OK;
}
export fn if_wa_blob_text(b: ?*const Blob, out: *?Z) callconv(.c) c_int {
    const v = b orelse return abi.ERR_INVALID;
    return if_wa_text_decode("utf-8", if (v.data.items) |p| p else null, v.data.len, false, false, out);
}
export fn if_wa_blob_concat(parts: ?[*]const ?*const Blob, count: usize, typ: ?CZ) callconv(.c) ?*Blob {
    var buf = Bytes{};
    defer buf.deinit();
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const arr = parts orelse return null;
        const part = arr[i] orelse return null;
        if (!buf.appendSlice(part.data.slice())) return null;
    }
    return blobAlloc(buf.slice(), sl(typ));
}

const FormEntry = struct {
    name: Z,
    value: Z,
    filename: ?Z = null,
    content_type: ?Z = null,
    data: Bytes = .{},
    is_file: bool = false,
};
pub const FormData = struct {
    entries: Vec(FormEntry) = .{},
};
fn freeFormEntry(e: *FormEntry) void {
    freeZ(e.name);
    freeZ(e.value);
    freeZ(e.filename);
    freeZ(e.content_type);
    e.data.deinit();
}
export fn if_wa_form_new() callconv(.c) ?*FormData {
    return abi.create(FormData);
}
export fn if_wa_form_destroy(f: ?*FormData) callconv(.c) void {
    const v = f orelse return;
    for (v.entries.slice()) |*e| freeFormEntry(e);
    v.entries.deinit();
    c.free(@ptrCast(v));
}
fn formAppendEntry(f: *FormData, entry: FormEntry) c_int {
    if (!f.entries.append(entry)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_form_append(f: ?*FormData, name: ?CZ, value: ?CZ) callconv(.c) c_int {
    const v = f orelse return abi.ERR_INVALID;
    const n = dupZ(sl(name)) orelse return abi.ERR_OOM;
    const val = dupZ(sl(value)) orelse {
        freeZ(n);
        return abi.ERR_OOM;
    };
    var e = FormEntry{ .name = n, .value = val };
    const rc = formAppendEntry(v, e);
    if (rc != abi.OK) freeFormEntry(&e);
    return rc;
}
export fn if_wa_form_append_file(f: ?*FormData, name: ?CZ, filename: ?CZ, content_type: ?CZ, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const v = f orelse return abi.ERR_INVALID;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    const n = dupZ(sl(name)) orelse return abi.ERR_OOM;
    const val = dupZ("") orelse {
        freeZ(n);
        return abi.ERR_OOM;
    };
    const fnm = dupZ(sl(filename)) orelse {
        freeZ(n);
        freeZ(val);
        return abi.ERR_OOM;
    };
    const ct = dupZ(if (content_type) |p| sl(p) else "application/octet-stream") orelse {
        freeZ(n);
        freeZ(val);
        freeZ(fnm);
        return abi.ERR_OOM;
    };
    var e = FormEntry{ .name = n, .value = val, .filename = fnm, .content_type = ct, .is_file = true };
    const slice: []const u8 = if (data) |p| p[0..len] else "";
    if (!e.data.appendSlice(slice)) {
        freeFormEntry(&e);
        return abi.ERR_OOM;
    }
    const rc = formAppendEntry(v, e);
    if (rc != abi.OK) freeFormEntry(&e);
    return rc;
}
export fn if_wa_form_append_blob(f: ?*FormData, name: ?CZ, blob: ?*const Blob, filename: ?CZ) callconv(.c) c_int {
    const b = blob orelse return abi.ERR_INVALID;
    const fname: CZ = if (filename) |p| p else if (b.name) |n| n else "blob";
    const ct: CZ = if (sl(b.typ).len > 0) b.typ else "application/octet-stream";
    return if_wa_form_append_file(f, name, fname, ct, if (b.data.items) |p| p else null, b.data.len);
}
export fn if_wa_form_set(f: ?*FormData, name: ?CZ, value: ?CZ) callconv(.c) c_int {
    const v = f orelse return abi.ERR_INVALID;
    var found = false;
    var i: usize = 0;
    while (i < v.entries.len) {
        if (eq(sl(v.entries.slice()[i].name), sl(name))) {
            if (!found) {
                const nv = dupZ(sl(value)) orelse return abi.ERR_OOM;
                var e = &v.entries.items.?[i];
                freeZ(e.value);
                freeZ(e.filename);
                freeZ(e.content_type);
                e.data.clear();
                e.value = nv;
                e.filename = null;
                e.content_type = null;
                e.is_file = false;
                found = true;
                i += 1;
            } else {
                var e = v.entries.slice()[i];
                freeFormEntry(&e);
                v.entries.removeAt(i);
            }
        } else i += 1;
    }
    if (!found) return if_wa_form_append(f, name, value);
    return abi.OK;
}
export fn if_wa_form_get(f: ?*const FormData, name: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = f orelse return abi.ERR_INVALID;
    for (v.entries.slice()) |e| {
        if (eq(sl(e.name), sl(name))) {
            if (e.is_file) return setOutZ(out, sl(e.filename.?));
            return setOutZ(out, sl(e.value));
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_form_get_all(f: ?*const FormData, name: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = f orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    var first = true;
    for (v.entries.slice()) |e| {
        if (eq(sl(e.name), sl(name))) {
            if (!first) {
                if (!buf.append('\n')) return abi.ERR_OOM;
            }
            first = false;
            const val = if (e.is_file) sl(e.filename.?) else sl(e.value);
            if (!buf.appendSlice(val)) return abi.ERR_OOM;
        }
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_form_has(f: ?*const FormData, name: ?CZ) callconv(.c) bool {
    const v = f orelse return false;
    for (v.entries.slice()) |e| {
        if (eq(sl(e.name), sl(name))) return true;
    }
    return false;
}
export fn if_wa_form_delete(f: ?*FormData, name: ?CZ) callconv(.c) c_int {
    const v = f orelse return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < v.entries.len) {
        if (eq(sl(v.entries.slice()[i].name), sl(name))) {
            var e = v.entries.slice()[i];
            freeFormEntry(&e);
            v.entries.removeAt(i);
        } else i += 1;
    }
    return abi.OK;
}
export fn if_wa_form_count(f: ?*const FormData) callconv(.c) usize {
    const v = f orelse return 0;
    return v.entries.len;
}
export fn if_wa_form_entry_at(f: ?*const FormData, idx: usize, out_name: *?Z, out_value: *?Z, out_filename: *?Z, out_content_type: *?Z, out_is_file: *bool) callconv(.c) c_int {
    out_name.* = null;
    out_value.* = null;
    out_filename.* = null;
    out_content_type.* = null;
    out_is_file.* = false;
    const v = f orelse return abi.ERR_INVALID;
    if (idx >= v.entries.len) return abi.ERR_NOT_FOUND;
    const e = v.entries.slice()[idx];
    out_is_file.* = e.is_file;
    var rc = setOutZ(out_name, sl(e.name));
    if (rc != abi.OK) return rc;
    rc = setOutZ(out_value, if (e.is_file) e.data.slice() else sl(e.value));
    if (rc != abi.OK) return rc;
    if (e.filename) |fnm| {
        rc = setOutZ(out_filename, sl(fnm));
        if (rc != abi.OK) return rc;
    }
    if (e.content_type) |ct| {
        rc = setOutZ(out_content_type, sl(ct));
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
fn escapeDisposition(out: *Bytes, s: []const u8) bool {
    for (s) |ch| {
        if (ch == '\n') {
            if (!out.appendSlice("%0A")) return false;
        } else if (ch == '\r') {
            if (!out.appendSlice("%0D")) return false;
        } else if (ch == '"') {
            if (!out.appendSlice("%22")) return false;
        } else {
            if (!out.append(ch)) return false;
        }
    }
    return true;
}
fn unescapeDisposition(s: []const u8) ?Z {
    var buf = Bytes{};
    defer buf.deinit();
    var i: usize = 0;
    while (i < s.len) {
        if (s[i] == '%' and i + 2 < s.len) {
            const code = s[i + 1 .. i + 3];
            if (ciEq(code, "0A")) {
                if (!buf.append('\n')) return null;
                i += 3;
                continue;
            }
            if (ciEq(code, "0D")) {
                if (!buf.append('\r')) return null;
                i += 3;
                continue;
            }
            if (ciEq(code, "22")) {
                if (!buf.append('"')) return null;
                i += 3;
                continue;
            }
        }
        if (!buf.append(s[i])) return null;
        i += 1;
    }
    return bytesToZ(&buf);
}
var boundary_counter: u64 = 0;
export fn if_wa_form_multipart(f: ?*const FormData, boundary_in: ?CZ, out: *?[*]u8, out_len: *usize, out_boundary: *?Z) callconv(.c) c_int {
    out.* = null;
    out_len.* = 0;
    out_boundary.* = null;
    const v = f orelse return abi.ERR_INVALID;
    var boundary_buf = Bytes{};
    defer boundary_buf.deinit();
    if (boundary_in) |b| {
        if (sl(b).len == 0 or sl(b).len > 70) return abi.ERR_INVALID;
        if (!boundary_buf.appendSlice(sl(b))) return abi.ERR_OOM;
    } else {
        boundary_counter += 1;
        if (!boundary_buf.appendSlice("----IllcaFormBoundary")) return abi.ERR_OOM;
        if (!appendU64(&boundary_buf, @bitCast(nowMs()))) return abi.ERR_OOM;
        if (!boundary_buf.append('x')) return abi.ERR_OOM;
        if (!appendU64(&boundary_buf, boundary_counter)) return abi.ERR_OOM;
    }
    const boundary = boundary_buf.slice();
    var buf = Bytes{};
    errdefer buf.deinit();
    for (v.entries.slice()) |e| {
        if (!buf.appendSlice("--")) {
            buf.deinit();
            return abi.ERR_OOM;
        }
        if (!buf.appendSlice(boundary)) {
            buf.deinit();
            return abi.ERR_OOM;
        }
        if (!buf.appendSlice("\r\nContent-Disposition: form-data; name=\"")) {
            buf.deinit();
            return abi.ERR_OOM;
        }
        if (!escapeDisposition(&buf, sl(e.name))) {
            buf.deinit();
            return abi.ERR_OOM;
        }
        if (!buf.append('"')) {
            buf.deinit();
            return abi.ERR_OOM;
        }
        if (e.is_file) {
            if (!buf.appendSlice("; filename=\"")) {
                buf.deinit();
                return abi.ERR_OOM;
            }
            if (!escapeDisposition(&buf, sl(e.filename.?))) {
                buf.deinit();
                return abi.ERR_OOM;
            }
            if (!buf.appendSlice("\"\r\nContent-Type: ")) {
                buf.deinit();
                return abi.ERR_OOM;
            }
            if (!buf.appendSlice(sl(e.content_type.?))) {
                buf.deinit();
                return abi.ERR_OOM;
            }
        }
        if (!buf.appendSlice("\r\n\r\n")) {
            buf.deinit();
            return abi.ERR_OOM;
        }
        if (e.is_file) {
            if (!buf.appendSlice(e.data.slice())) {
                buf.deinit();
                return abi.ERR_OOM;
            }
        } else {
            var normalized = Bytes{};
            defer normalized.deinit();
            const val = sl(e.value);
            var i: usize = 0;
            while (i < val.len) : (i += 1) {
                if (val[i] == '\r') {
                    if (i + 1 < val.len and val[i + 1] == '\n') i += 1;
                    if (!normalized.appendSlice("\r\n")) {
                        buf.deinit();
                        return abi.ERR_OOM;
                    }
                } else if (val[i] == '\n') {
                    if (!normalized.appendSlice("\r\n")) {
                        buf.deinit();
                        return abi.ERR_OOM;
                    }
                } else {
                    if (!normalized.append(val[i])) {
                        buf.deinit();
                        return abi.ERR_OOM;
                    }
                }
            }
            if (!buf.appendSlice(normalized.slice())) {
                buf.deinit();
                return abi.ERR_OOM;
            }
        }
        if (!buf.appendSlice("\r\n")) {
            buf.deinit();
            return abi.ERR_OOM;
        }
    }
    if (!buf.appendSlice("--")) {
        buf.deinit();
        return abi.ERR_OOM;
    }
    if (!buf.appendSlice(boundary)) {
        buf.deinit();
        return abi.ERR_OOM;
    }
    if (!buf.appendSlice("--\r\n")) {
        buf.deinit();
        return abi.ERR_OOM;
    }
    out_boundary.* = dupZ(boundary) orelse {
        buf.deinit();
        return abi.ERR_OOM;
    };
    if (buf.len == 0) {
        buf.deinit();
        const p = abi.allocBytes(1) orelse return abi.ERR_OOM;
        p[0] = 0;
        out.* = p;
        return abi.OK;
    }
    out.* = buf.items;
    out_len.* = buf.len;
    buf.items = null;
    buf.len = 0;
    buf.cap = 0;
    return abi.OK;
}
fn dispositionParam(header: []const u8, param: []const u8) ?[]const u8 {
    var search_from: usize = 0;
    while (search_from < header.len) {
        const pos = indexOfFrom(header, param, search_from) orelse return null;
        var i = pos + param.len;
        while (i < header.len and (header[i] == ' ' or header[i] == '\t')) i += 1;
        if (i < header.len and header[i] == '=') {
            i += 1;
            while (i < header.len and (header[i] == ' ' or header[i] == '\t')) i += 1;
            if (i < header.len and header[i] == '"') {
                const start = i + 1;
                var j = start;
                while (j < header.len and header[j] != '"') j += 1;
                return header[start..j];
            }
            const start = i;
            var j = start;
            while (j < header.len and header[j] != ';' and header[j] != ' ' and header[j] != '\t') j += 1;
            return header[start..j];
        }
        search_from = pos + param.len;
    }
    return null;
}
export fn if_wa_form_parse_multipart(data: ?[*]const u8, len: usize, content_type: ?CZ) callconv(.c) ?*FormData {
    if (len > 0 and data == null) return null;
    const body: []const u8 = if (data) |p| p[0..len] else "";
    const ct = sl(content_type);
    const bpos = indexOf(ct, "boundary=") orelse return null;
    var boundary = trim(ct[bpos + 9 ..]);
    if (indexOf(boundary, ";")) |semi| boundary = trim(boundary[0..semi]);
    if (boundary.len >= 2 and boundary[0] == '"' and boundary[boundary.len - 1] == '"') boundary = boundary[1 .. boundary.len - 1];
    if (boundary.len == 0) return null;
    var delim = Bytes{};
    defer delim.deinit();
    if (!delim.appendSlice("--")) return null;
    if (!delim.appendSlice(boundary)) return null;
    const f = if_wa_form_new() orelse return null;
    var pos = indexOf(body, delim.slice()) orelse {
        if_wa_form_destroy(f);
        return null;
    };
    pos += delim.len;
    while (pos < body.len) {
        if (startsWith(body[pos..], "--")) break;
        if (startsWith(body[pos..], "\r\n")) pos += 2 else if (pos < body.len and body[pos] == '\n') pos += 1 else {
            if_wa_form_destroy(f);
            return null;
        }
        const header_end = indexOfFrom(body, "\r\n\r\n", pos) orelse {
            if_wa_form_destroy(f);
            return null;
        };
        const header_block = body[pos..header_end];
        const content_start = header_end + 4;
        var end_marker = Bytes{};
        defer end_marker.deinit();
        if (!end_marker.appendSlice("\r\n")) {
            if_wa_form_destroy(f);
            return null;
        }
        if (!end_marker.appendSlice(delim.slice())) {
            if_wa_form_destroy(f);
            return null;
        }
        const content_end = indexOfFrom(body, end_marker.slice(), content_start) orelse {
            if_wa_form_destroy(f);
            return null;
        };
        const content = body[content_start..content_end];
        var disp: []const u8 = "";
        var part_ct: []const u8 = "text/plain";
        var line_start: usize = 0;
        while (line_start <= header_block.len) {
            var line_end = line_start;
            while (line_end < header_block.len and header_block[line_end] != '\n') line_end += 1;
            var line = header_block[line_start..line_end];
            if (line.len > 0 and line[line.len - 1] == '\r') line = line[0 .. line.len - 1];
            if (ciStartsWith(line, "content-disposition:")) disp = trim(line[20..]);
            if (ciStartsWith(line, "content-type:")) part_ct = trim(line[13..]);
            if (line_end >= header_block.len) break;
            line_start = line_end + 1;
        }
        const raw_name = dispositionParam(disp, "name") orelse {
            if_wa_form_destroy(f);
            return null;
        };
        const name = unescapeDisposition(raw_name) orelse {
            if_wa_form_destroy(f);
            return null;
        };
        defer freeZ(name);
        if (dispositionParam(disp, "filename")) |raw_fn| {
            const fnm = unescapeDisposition(raw_fn) orelse {
                if_wa_form_destroy(f);
                return null;
            };
            defer freeZ(fnm);
            const ctz = dupZ(part_ct) orelse {
                if_wa_form_destroy(f);
                return null;
            };
            defer freeZ(ctz);
            if (if_wa_form_append_file(f, name, fnm, ctz, content.ptr, content.len) != abi.OK) {
                if_wa_form_destroy(f);
                return null;
            }
        } else {
            const val = dupZ(content) orelse {
                if_wa_form_destroy(f);
                return null;
            };
            defer freeZ(val);
            if (if_wa_form_append(f, name, val) != abi.OK) {
                if_wa_form_destroy(f);
                return null;
            }
        }
        pos = content_end + end_marker.len;
    }
    return f;
}
export fn if_wa_form_urlencoded(f: ?*const FormData, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = f orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    for (v.entries.slice(), 0..) |e, i| {
        if (i > 0) {
            if (!buf.append('&')) return abi.ERR_OOM;
        }
        if (!urlEncodeInto(&buf, sl(e.name))) return abi.ERR_OOM;
        if (!buf.append('=')) return abi.ERR_OOM;
        const val = if (e.is_file) sl(e.filename.?) else sl(e.value);
        if (!urlEncodeInto(&buf, val)) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_form_parse_urlencoded(text: ?CZ) callconv(.c) ?*FormData {
    const usp = if_wa_usp_new(text) orelse return null;
    defer if_wa_usp_destroy(usp);
    const f = if_wa_form_new() orelse return null;
    for (usp.pairs.slice()) |pr| {
        if (if_wa_form_append(f, pr.name, pr.value) != abi.OK) {
            if_wa_form_destroy(f);
            return null;
        }
    }
    return f;
}

pub const Request = struct {
    method: Z,
    url: Z,
    headers: *Headers,
    body: Bytes = .{},
    has_body: bool = false,
    body_used: bool = false,
    mode: Z,
    credentials: Z,
    cache_mode: Z,
    redirect_mode: Z,
    referrer: Z,
    integrity: Z,
    keepalive: bool = false,
};
fn normalizeMethod(m: []const u8) ?Z {
    if (ciEq(m, "CONNECT") or ciEq(m, "TRACE") or ciEq(m, "TRACK")) return null;
    const upper_methods = [_][]const u8{ "DELETE", "GET", "HEAD", "OPTIONS", "POST", "PUT" };
    for (upper_methods) |um| {
        if (ciEq(m, um)) return dupZ(um);
    }
    if (!validHeaderName(m)) return null;
    return dupZ(m);
}
fn validEnumValue(v: []const u8, allowed: []const []const u8) bool {
    for (allowed) |a| {
        if (eq(v, a)) return true;
    }
    return false;
}
export fn if_wa_request_new(method: ?CZ, url: ?CZ, body: ?[*]const u8, body_len: usize, has_body: bool) callconv(.c) ?*Request {
    if (sl(url).len == 0) return null;
    const m = normalizeMethod(if (method) |p| sl(p) else "GET") orelse return null;
    if (has_body and (eq(sl(m), "GET") or eq(sl(m), "HEAD"))) {
        freeZ(m);
        return null;
    }
    if (body_len > 0 and body == null) {
        freeZ(m);
        return null;
    }
    const r = abi.create(Request) orelse {
        freeZ(m);
        return null;
    };
    r.method = m;
    r.url = dupZ(sl(url)) orelse {
        freeZ(m);
        c.free(@ptrCast(r));
        return null;
    };
    r.headers = if_wa_headers_new() orelse {
        freeZ(m);
        freeZ(r.url);
        c.free(@ptrCast(r));
        return null;
    };
    r.mode = dupZ("cors") orelse {
        if_wa_request_destroy(r);
        return null;
    };
    r.credentials = dupZ("same-origin") orelse {
        if_wa_request_destroy(r);
        return null;
    };
    r.cache_mode = dupZ("default") orelse {
        if_wa_request_destroy(r);
        return null;
    };
    r.redirect_mode = dupZ("follow") orelse {
        if_wa_request_destroy(r);
        return null;
    };
    r.referrer = dupZ("about:client") orelse {
        if_wa_request_destroy(r);
        return null;
    };
    r.integrity = dupZ("") orelse {
        if_wa_request_destroy(r);
        return null;
    };
    r.has_body = has_body;
    if (has_body and body_len > 0) {
        if (!r.body.appendSlice(body.?[0..body_len])) {
            if_wa_request_destroy(r);
            return null;
        }
    }
    return r;
}
export fn if_wa_request_destroy(r: ?*Request) callconv(.c) void {
    const v = r orelse return;
    freeZ(v.method);
    freeZ(v.url);
    if_wa_headers_destroy(v.headers);
    v.body.deinit();
    freeZ(v.mode);
    freeZ(v.credentials);
    freeZ(v.cache_mode);
    freeZ(v.redirect_mode);
    freeZ(v.referrer);
    freeZ(v.integrity);
    c.free(@ptrCast(v));
}
export fn if_wa_request_clone(r: ?*const Request) callconv(.c) ?*Request {
    const src = r orelse return null;
    if (src.body_used) return null;
    const n = if_wa_request_new(src.method, src.url, if (src.body.items) |p| p else null, src.body.len, src.has_body) orelse return null;
    if_wa_headers_destroy(n.headers);
    n.headers = if_wa_headers_clone(src.headers) orelse {
        if_wa_request_destroy(n);
        return null;
    };
    const fields = [_]struct { dst: *Z, src: Z }{
        .{ .dst = &n.mode, .src = src.mode },
        .{ .dst = &n.credentials, .src = src.credentials },
        .{ .dst = &n.cache_mode, .src = src.cache_mode },
        .{ .dst = &n.redirect_mode, .src = src.redirect_mode },
        .{ .dst = &n.referrer, .src = src.referrer },
        .{ .dst = &n.integrity, .src = src.integrity },
    };
    for (fields) |fld| {
        const nv = dupZ(sl(fld.src)) orelse {
            if_wa_request_destroy(n);
            return null;
        };
        freeZ(fld.dst.*);
        fld.dst.* = nv;
    }
    n.keepalive = src.keepalive;
    return n;
}
export fn if_wa_request_method(r: ?*const Request, out: *?Z) callconv(.c) c_int {
    const v = r orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.method));
}
export fn if_wa_request_url(r: ?*const Request, out: *?Z) callconv(.c) c_int {
    const v = r orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.url));
}
export fn if_wa_request_headers(r: ?*Request) callconv(.c) ?*Headers {
    const v = r orelse return null;
    return v.headers;
}
export fn if_wa_request_set_option(r: ?*Request, key: ?CZ, value: ?CZ) callconv(.c) c_int {
    const v = r orelse return abi.ERR_INVALID;
    const k = sl(key);
    const val = sl(value);
    var target: ?*Z = null;
    if (eq(k, "mode")) {
        if (!validEnumValue(val, &[_][]const u8{ "cors", "no-cors", "same-origin", "navigate", "websocket" })) return abi.ERR_INVALID;
        target = &v.mode;
    } else if (eq(k, "credentials")) {
        if (!validEnumValue(val, &[_][]const u8{ "omit", "same-origin", "include" })) return abi.ERR_INVALID;
        target = &v.credentials;
    } else if (eq(k, "cache")) {
        if (!validEnumValue(val, &[_][]const u8{ "default", "no-store", "reload", "no-cache", "force-cache", "only-if-cached" })) return abi.ERR_INVALID;
        target = &v.cache_mode;
    } else if (eq(k, "redirect")) {
        if (!validEnumValue(val, &[_][]const u8{ "follow", "error", "manual" })) return abi.ERR_INVALID;
        target = &v.redirect_mode;
    } else if (eq(k, "referrer")) {
        target = &v.referrer;
    } else if (eq(k, "integrity")) {
        target = &v.integrity;
    } else if (eq(k, "keepalive")) {
        v.keepalive = eq(val, "true") or eq(val, "1");
        return abi.OK;
    } else return abi.ERR_INVALID;
    const nv = dupZ(val) orelse return abi.ERR_OOM;
    freeZ(target.?.*);
    target.?.* = nv;
    return abi.OK;
}
export fn if_wa_request_get_option(r: ?*const Request, key: ?CZ, out: *?Z) callconv(.c) c_int {
    const v = r orelse return abi.ERR_INVALID;
    const k = sl(key);
    if (eq(k, "mode")) return setOutZ(out, sl(v.mode));
    if (eq(k, "credentials")) return setOutZ(out, sl(v.credentials));
    if (eq(k, "cache")) return setOutZ(out, sl(v.cache_mode));
    if (eq(k, "redirect")) return setOutZ(out, sl(v.redirect_mode));
    if (eq(k, "referrer")) return setOutZ(out, sl(v.referrer));
    if (eq(k, "integrity")) return setOutZ(out, sl(v.integrity));
    if (eq(k, "keepalive")) return setOutZ(out, if (v.keepalive) "true" else "false");
    return abi.ERR_INVALID;
}
export fn if_wa_request_body_used(r: ?*const Request) callconv(.c) bool {
    const v = r orelse return false;
    return v.body_used;
}
export fn if_wa_request_text(r: ?*Request, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = r orelse return abi.ERR_INVALID;
    if (v.body_used) return abi.ERR_INVALID;
    v.body_used = true;
    return if_wa_text_decode("utf-8", if (v.body.items) |p| p else null, v.body.len, false, false, out);
}
export fn if_wa_request_array_buffer(r: ?*Request, out: *?[*]u8, out_len: *usize) callconv(.c) c_int {
    out.* = null;
    out_len.* = 0;
    const v = r orelse return abi.ERR_INVALID;
    if (v.body_used) return abi.ERR_INVALID;
    v.body_used = true;
    const p = abi.allocBytes(v.body.len + 1) orelse return abi.ERR_OOM;
    if (v.body.len > 0) _ = c.memcpy(p, v.body.items.?, v.body.len);
    p[v.body.len] = 0;
    out.* = p;
    out_len.* = v.body.len;
    return abi.OK;
}
export fn if_wa_request_form_data(r: ?*Request) callconv(.c) ?*FormData {
    const v = r orelse return null;
    if (v.body_used) return null;
    v.body_used = true;
    var ct: ?Z = null;
    if (if_wa_headers_get(v.headers, "content-type", &ct) != abi.OK) return null;
    defer freeZ(ct);
    const cts = sl(ct);
    if (ciStartsWith(cts, "multipart/form-data")) {
        return if_wa_form_parse_multipart(if (v.body.items) |p| p else null, v.body.len, ct);
    }
    if (ciStartsWith(cts, "application/x-www-form-urlencoded")) {
        const text = dupZ(v.body.slice()) orelse return null;
        defer freeZ(text);
        return if_wa_form_parse_urlencoded(text);
    }
    return null;
}

pub const Response = struct {
    status: c_int = 200,
    status_text: Z,
    headers: *Headers,
    body: Bytes = .{},
    has_body: bool = false,
    body_used: bool = false,
    url: Z,
    redirected: bool = false,
    typ: Z,
};
fn defaultStatusText(status: c_int) []const u8 {
    return switch (status) {
        200 => "OK",
        201 => "Created",
        202 => "Accepted",
        204 => "No Content",
        206 => "Partial Content",
        301 => "Moved Permanently",
        302 => "Found",
        303 => "See Other",
        304 => "Not Modified",
        307 => "Temporary Redirect",
        308 => "Permanent Redirect",
        400 => "Bad Request",
        401 => "Unauthorized",
        403 => "Forbidden",
        404 => "Not Found",
        405 => "Method Not Allowed",
        408 => "Request Timeout",
        409 => "Conflict",
        410 => "Gone",
        418 => "I'm a teapot",
        429 => "Too Many Requests",
        500 => "Internal Server Error",
        501 => "Not Implemented",
        502 => "Bad Gateway",
        503 => "Service Unavailable",
        504 => "Gateway Timeout",
        else => "",
    };
}
export fn if_wa_response_new(body: ?[*]const u8, body_len: usize, has_body: bool, status: c_int, status_text: ?CZ, url: ?CZ) callconv(.c) ?*Response {
    if (status < 200 or status > 599) return null;
    if (body_len > 0 and body == null) return null;
    if (has_body and (status == 204 or status == 205 or status == 304)) return null;
    if (status_text) |st| {
        for (sl(st)) |ch| {
            if ((ch < 0x20 and ch != '\t') or ch == 0x7F) return null;
        }
    }
    const r = abi.create(Response) orelse return null;
    r.status = status;
    r.status_text = dupZ(if (status_text) |st| sl(st) else defaultStatusText(status)) orelse {
        c.free(@ptrCast(r));
        return null;
    };
    r.headers = if_wa_headers_new() orelse {
        freeZ(r.status_text);
        c.free(@ptrCast(r));
        return null;
    };
    r.url = dupZ(sl(url)) orelse {
        if_wa_response_destroy(r);
        return null;
    };
    r.typ = dupZ("default") orelse {
        if_wa_response_destroy(r);
        return null;
    };
    r.has_body = has_body;
    if (has_body and body_len > 0) {
        if (!r.body.appendSlice(body.?[0..body_len])) {
            if_wa_response_destroy(r);
            return null;
        }
    }
    return r;
}
export fn if_wa_response_error() callconv(.c) ?*Response {
    const r = abi.create(Response) orelse return null;
    r.status = 0;
    r.status_text = dupZ("") orelse {
        c.free(@ptrCast(r));
        return null;
    };
    r.headers = if_wa_headers_new() orelse {
        freeZ(r.status_text);
        c.free(@ptrCast(r));
        return null;
    };
    r.url = dupZ("") orelse {
        if_wa_response_destroy(r);
        return null;
    };
    r.typ = dupZ("error") orelse {
        if_wa_response_destroy(r);
        return null;
    };
    return r;
}
export fn if_wa_response_redirect(url: ?CZ, status: c_int) callconv(.c) ?*Response {
    if (sl(url).len == 0) return null;
    if (status != 301 and status != 302 and status != 303 and status != 307 and status != 308) return null;
    const r = if_wa_response_new(null, 0, false, status, null, "") orelse return null;
    if (if_wa_headers_set(r.headers, "location", url) != abi.OK) {
        if_wa_response_destroy(r);
        return null;
    }
    return r;
}
export fn if_wa_response_json(json: ?CZ, status: c_int) callconv(.c) ?*Response {
    const text = sl(json);
    const r = if_wa_response_new(text.ptr, text.len, true, status, null, "") orelse return null;
    if (if_wa_headers_set(r.headers, "content-type", "application/json") != abi.OK) {
        if_wa_response_destroy(r);
        return null;
    }
    return r;
}
export fn if_wa_response_destroy(r: ?*Response) callconv(.c) void {
    const v = r orelse return;
    freeZ(v.status_text);
    if_wa_headers_destroy(v.headers);
    v.body.deinit();
    freeZ(v.url);
    freeZ(v.typ);
    c.free(@ptrCast(v));
}
export fn if_wa_response_clone(r: ?*const Response) callconv(.c) ?*Response {
    const src = r orelse return null;
    if (src.body_used) return null;
    var n: *Response = undefined;
    if (src.status == 0) {
        n = if_wa_response_error() orelse return null;
    } else {
        n = if_wa_response_new(if (src.body.items) |p| p else null, src.body.len, src.has_body, src.status, src.status_text, src.url) orelse return null;
    }
    if_wa_headers_destroy(n.headers);
    n.headers = if_wa_headers_clone(src.headers) orelse {
        if_wa_response_destroy(n);
        return null;
    };
    const nt = dupZ(sl(src.typ)) orelse {
        if_wa_response_destroy(n);
        return null;
    };
    freeZ(n.typ);
    n.typ = nt;
    n.redirected = src.redirected;
    if (src.status == 0) {
        const nu = dupZ(sl(src.url)) orelse {
            if_wa_response_destroy(n);
            return null;
        };
        freeZ(n.url);
        n.url = nu;
    }
    return n;
}
export fn if_wa_response_status(r: ?*const Response) callconv(.c) c_int {
    const v = r orelse return 0;
    return v.status;
}
export fn if_wa_response_ok(r: ?*const Response) callconv(.c) bool {
    const v = r orelse return false;
    return v.status >= 200 and v.status <= 299;
}
export fn if_wa_response_status_text(r: ?*const Response, out: *?Z) callconv(.c) c_int {
    const v = r orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.status_text));
}
export fn if_wa_response_url(r: ?*const Response, out: *?Z) callconv(.c) c_int {
    const v = r orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.url));
}
export fn if_wa_response_type(r: ?*const Response, out: *?Z) callconv(.c) c_int {
    const v = r orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.typ));
}
export fn if_wa_response_redirected(r: ?*const Response) callconv(.c) bool {
    const v = r orelse return false;
    return v.redirected;
}
export fn if_wa_response_set_redirected(r: ?*Response, redirected: bool) callconv(.c) void {
    const v = r orelse return;
    v.redirected = redirected;
}
export fn if_wa_response_headers(r: ?*Response) callconv(.c) ?*Headers {
    const v = r orelse return null;
    return v.headers;
}
export fn if_wa_response_body_used(r: ?*const Response) callconv(.c) bool {
    const v = r orelse return false;
    return v.body_used;
}
export fn if_wa_response_text(r: ?*Response, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = r orelse return abi.ERR_INVALID;
    if (v.body_used) return abi.ERR_INVALID;
    v.body_used = true;
    return if_wa_text_decode("utf-8", if (v.body.items) |p| p else null, v.body.len, false, false, out);
}
export fn if_wa_response_array_buffer(r: ?*Response, out: *?[*]u8, out_len: *usize) callconv(.c) c_int {
    out.* = null;
    out_len.* = 0;
    const v = r orelse return abi.ERR_INVALID;
    if (v.body_used) return abi.ERR_INVALID;
    v.body_used = true;
    const p = abi.allocBytes(v.body.len + 1) orelse return abi.ERR_OOM;
    if (v.body.len > 0) _ = c.memcpy(p, v.body.items.?, v.body.len);
    p[v.body.len] = 0;
    out.* = p;
    out_len.* = v.body.len;
    return abi.OK;
}
export fn if_wa_response_blob(r: ?*Response) callconv(.c) ?*Blob {
    const v = r orelse return null;
    if (v.body_used) return null;
    v.body_used = true;
    var ct: ?Z = null;
    var typ: []const u8 = "";
    if (if_wa_headers_get(v.headers, "content-type", &ct) == abi.OK) typ = sl(ct);
    defer freeZ(ct);
    return blobAlloc(v.body.slice(), typ);
}
export fn if_wa_response_form_data(r: ?*Response) callconv(.c) ?*FormData {
    const v = r orelse return null;
    if (v.body_used) return null;
    v.body_used = true;
    var ct: ?Z = null;
    if (if_wa_headers_get(v.headers, "content-type", &ct) != abi.OK) return null;
    defer freeZ(ct);
    if (ciStartsWith(sl(ct), "multipart/form-data")) {
        return if_wa_form_parse_multipart(if (v.body.items) |p| p else null, v.body.len, ct);
    }
    if (ciStartsWith(sl(ct), "application/x-www-form-urlencoded")) {
        const text = dupZ(v.body.slice()) orelse return null;
        defer freeZ(text);
        return if_wa_form_parse_urlencoded(text);
    }
    return null;
}

const StorageArea = struct {
    origin: Z,
    session: bool = false,
    pairs: Vec(Pair) = .{},
};
pub const WebStorage = struct {
    path: ?Z = null,
    quota: usize = 5 * 1024 * 1024,
    areas: Vec(*StorageArea) = .{},
};
fn storageFindArea(ws: *WebStorage, origin: []const u8, session: bool) ?*StorageArea {
    for (ws.areas.slice()) |a| {
        if (a.session == session and eq(sl(a.origin), origin)) return a;
    }
    return null;
}
fn storageGetArea(ws: *WebStorage, origin: []const u8, session: bool) ?*StorageArea {
    if (storageFindArea(ws, origin, session)) |a| return a;
    const a = abi.create(StorageArea) orelse return null;
    a.origin = dupZ(origin) orelse {
        c.free(@ptrCast(a));
        return null;
    };
    a.session = session;
    if (!ws.areas.append(a)) {
        freeZ(a.origin);
        c.free(@ptrCast(a));
        return null;
    }
    return a;
}
fn storageAreaUsage(a: *const StorageArea) usize {
    var total: usize = 0;
    for (a.pairs.slice()) |pr| total += (sl(pr.name).len + sl(pr.value).len) * 2;
    return total;
}
fn storageSave(ws: *WebStorage) c_int {
    const path = ws.path orelse return abi.OK;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("AMWS1")) return abi.ERR_OOM;
    var count: u32 = 0;
    for (ws.areas.slice()) |a| {
        if (!a.session) count += 1;
    }
    if (!putU32(&buf, count)) return abi.ERR_OOM;
    for (ws.areas.slice()) |a| {
        if (a.session) continue;
        if (!putStr(&buf, sl(a.origin))) return abi.ERR_OOM;
        if (!putU32(&buf, @intCast(a.pairs.len))) return abi.ERR_OOM;
        for (a.pairs.slice()) |pr| {
            if (!putStr(&buf, sl(pr.name))) return abi.ERR_OOM;
            if (!putStr(&buf, sl(pr.value))) return abi.ERR_OOM;
        }
    }
    if (!writeWholeFileAtomic(path, buf.slice())) return abi.ERR_IO;
    return abi.OK;
}
fn storageLoad(ws: *WebStorage) c_int {
    const path = ws.path orelse return abi.OK;
    var data = Bytes{};
    defer data.deinit();
    if (!readWholeFile(path, &data)) return abi.OK;
    if (data.len < 5 or !eq(data.slice()[0..5], "AMWS1")) return abi.ERR_PARSE;
    var r = Reader{ .data = data.slice(), .pos = 5 };
    const count = r.u32v() orelse return abi.ERR_PARSE;
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const origin = r.str() orelse return abi.ERR_PARSE;
        const area = storageGetArea(ws, origin, false) orelse return abi.ERR_OOM;
        const n = r.u32v() orelse return abi.ERR_PARSE;
        var j: u32 = 0;
        while (j < n) : (j += 1) {
            const k = r.str() orelse return abi.ERR_PARSE;
            const v = r.str() orelse return abi.ERR_PARSE;
            const kz = dupZ(k) orelse return abi.ERR_OOM;
            const vz = dupZ(v) orelse {
                freeZ(kz);
                return abi.ERR_OOM;
            };
            if (!area.pairs.append(.{ .name = kz, .value = vz })) {
                freeZ(kz);
                freeZ(vz);
                return abi.ERR_OOM;
            }
        }
    }
    return abi.OK;
}
export fn if_wa_storage_open(path: ?CZ, quota: usize) callconv(.c) ?*WebStorage {
    const ws = abi.create(WebStorage) orelse return null;
    ws.quota = if (quota != 0) quota else 5 * 1024 * 1024;
    if (path) |p| {
        if (sl(p).len > 0) {
            ws.path = dupZ(sl(p)) orelse {
                c.free(@ptrCast(ws));
                return null;
            };
            if (storageLoad(ws) != abi.OK) {
                if_wa_storage_close(ws);
                return null;
            }
        }
    }
    return ws;
}
export fn if_wa_storage_close(ws: ?*WebStorage) callconv(.c) void {
    const v = ws orelse return;
    for (v.areas.slice()) |a| {
        freeZ(a.origin);
        freePairs(&a.pairs);
        c.free(@ptrCast(a));
    }
    v.areas.deinit();
    freeZ(v.path);
    c.free(@ptrCast(v));
}
export fn if_wa_storage_set_quota(ws: ?*WebStorage, quota: usize) callconv(.c) void {
    const v = ws orelse return;
    v.quota = quota;
}
export fn if_wa_storage_quota(ws: ?*const WebStorage) callconv(.c) usize {
    const v = ws orelse return 0;
    return v.quota;
}
export fn if_wa_storage_get(ws: ?*WebStorage, origin: ?CZ, session: bool, key: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ws orelse return abi.ERR_INVALID;
    const area = storageFindArea(v, sl(origin), session) orelse return abi.ERR_NOT_FOUND;
    for (area.pairs.slice()) |pr| {
        if (eq(sl(pr.name), sl(key))) return setOutZ(out, sl(pr.value));
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_storage_set(ws: ?*WebStorage, origin: ?CZ, session: bool, key: ?CZ, value: ?CZ) callconv(.c) c_int {
    const v = ws orelse return abi.ERR_INVALID;
    const area = storageGetArea(v, sl(origin), session) orelse return abi.ERR_OOM;
    var old_size: usize = 0;
    var found_idx: ?usize = null;
    for (area.pairs.slice(), 0..) |pr, i| {
        if (eq(sl(pr.name), sl(key))) {
            found_idx = i;
            old_size = (sl(pr.name).len + sl(pr.value).len) * 2;
        }
    }
    const new_size = (sl(key).len + sl(value).len) * 2;
    const usage = storageAreaUsage(area);
    if (usage - old_size + new_size > v.quota) return abi.ERR_UNSUPPORTED;
    if (found_idx) |i| {
        const nv = dupZ(sl(value)) orelse return abi.ERR_OOM;
        freeZ(area.pairs.slice()[i].value);
        area.pairs.items.?[i].value = nv;
    } else {
        const kz = dupZ(sl(key)) orelse return abi.ERR_OOM;
        const vz = dupZ(sl(value)) orelse {
            freeZ(kz);
            return abi.ERR_OOM;
        };
        if (!area.pairs.append(.{ .name = kz, .value = vz })) {
            freeZ(kz);
            freeZ(vz);
            return abi.ERR_OOM;
        }
    }
    if (!session) return storageSave(v);
    return abi.OK;
}
export fn if_wa_storage_remove(ws: ?*WebStorage, origin: ?CZ, session: bool, key: ?CZ) callconv(.c) c_int {
    const v = ws orelse return abi.ERR_INVALID;
    const area = storageFindArea(v, sl(origin), session) orelse return abi.OK;
    var i: usize = 0;
    while (i < area.pairs.len) {
        if (eq(sl(area.pairs.slice()[i].name), sl(key))) {
            freeZ(area.pairs.slice()[i].name);
            freeZ(area.pairs.slice()[i].value);
            area.pairs.removeAt(i);
        } else i += 1;
    }
    if (!session) return storageSave(v);
    return abi.OK;
}
export fn if_wa_storage_clear(ws: ?*WebStorage, origin: ?CZ, session: bool) callconv(.c) c_int {
    const v = ws orelse return abi.ERR_INVALID;
    const area = storageFindArea(v, sl(origin), session) orelse return abi.OK;
    for (area.pairs.slice()) |pr| {
        freeZ(pr.name);
        freeZ(pr.value);
    }
    area.pairs.clear();
    if (!session) return storageSave(v);
    return abi.OK;
}
export fn if_wa_storage_length(ws: ?*WebStorage, origin: ?CZ, session: bool) callconv(.c) usize {
    const v = ws orelse return 0;
    const area = storageFindArea(v, sl(origin), session) orelse return 0;
    return area.pairs.len;
}
export fn if_wa_storage_key_at(ws: ?*WebStorage, origin: ?CZ, session: bool, idx: usize, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ws orelse return abi.ERR_INVALID;
    const area = storageFindArea(v, sl(origin), session) orelse return abi.ERR_NOT_FOUND;
    if (idx >= area.pairs.len) return abi.ERR_NOT_FOUND;
    return setOutZ(out, sl(area.pairs.slice()[idx].name));
}
export fn if_wa_storage_usage(ws: ?*WebStorage, origin: ?CZ, session: bool) callconv(.c) usize {
    const v = ws orelse return 0;
    const area = storageFindArea(v, sl(origin), session) orelse return 0;
    return storageAreaUsage(area);
}
export fn if_wa_storage_origin_count(ws: ?*const WebStorage, session: bool) callconv(.c) usize {
    const v = ws orelse return 0;
    var n: usize = 0;
    for (v.areas.slice()) |a| {
        if (a.session == session) n += 1;
    }
    return n;
}
export fn if_wa_storage_origin_at(ws: ?*const WebStorage, session: bool, idx: usize, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ws orelse return abi.ERR_INVALID;
    var seen: usize = 0;
    for (v.areas.slice()) |a| {
        if (a.session == session) {
            if (seen == idx) return setOutZ(out, sl(a.origin));
            seen += 1;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_storage_flush(ws: ?*WebStorage) callconv(.c) c_int {
    const v = ws orelse return abi.ERR_INVALID;
    return storageSave(v);
}
export fn if_wa_storage_clear_session(ws: ?*WebStorage) callconv(.c) void {
    const v = ws orelse return;
    var i: usize = 0;
    while (i < v.areas.len) {
        const a = v.areas.slice()[i];
        if (a.session) {
            freeZ(a.origin);
            freePairs(&a.pairs);
            c.free(@ptrCast(a));
            v.areas.removeAt(i);
        } else i += 1;
    }
}

const UrlParts = struct {
    scheme: []const u8 = "",
    host: []const u8 = "",
    path: []const u8 = "/",
    query: []const u8 = "",
    has_query: bool = false,
};
fn parseUrlParts(url: []const u8) UrlParts {
    var parts = UrlParts{};
    var rest = url;
    if (indexOf(url, "://")) |p| {
        parts.scheme = url[0..p];
        rest = url[p + 3 ..];
        var auth_end = rest.len;
        var i: usize = 0;
        while (i < rest.len) : (i += 1) {
            if (rest[i] == '/' or rest[i] == '?' or rest[i] == '#') {
                auth_end = i;
                break;
            }
        }
        var authority = rest[0..auth_end];
        if (lastIndexOf(authority, "@")) |at| authority = authority[at + 1 ..];
        if (startsWith(authority, "[")) {
            if (indexOf(authority, "]")) |close| {
                parts.host = authority[1..close];
            } else parts.host = authority;
        } else {
            if (indexOf(authority, ":")) |colon| {
                parts.host = authority[0..colon];
            } else parts.host = authority;
        }
        rest = rest[auth_end..];
    } else if (indexOf(url, ":")) |p| {
        parts.scheme = url[0..p];
        rest = url[p + 1 ..];
    }
    var path_end = rest.len;
    var i: usize = 0;
    while (i < rest.len) : (i += 1) {
        if (rest[i] == '?' or rest[i] == '#') {
            path_end = i;
            break;
        }
    }
    if (path_end > 0) parts.path = rest[0..path_end];
    if (path_end < rest.len and rest[path_end] == '?') {
        parts.has_query = true;
        const q = rest[path_end + 1 ..];
        if (indexOf(q, "#")) |hash| {
            parts.query = q[0..hash];
        } else parts.query = q;
    }
    return parts;
}
fn isIpHost(host: []const u8) bool {
    if (host.len == 0) return false;
    if (indexOf(host, ":") != null) return true;
    var dots: usize = 0;
    for (host) |ch| {
        if (ch == '.') dots += 1 else if (ch < '0' or ch > '9') return false;
    }
    return dots == 3;
}
fn domainMatch(host: []const u8, domain: []const u8) bool {
    if (ciEq(host, domain)) return true;
    if (isIpHost(host)) return false;
    if (host.len <= domain.len) return false;
    if (!ciEq(host[host.len - domain.len ..], domain)) return false;
    return host[host.len - domain.len - 1] == '.';
}
fn pathMatch(req_path: []const u8, cookie_path: []const u8) bool {
    if (eq(req_path, cookie_path)) return true;
    if (!startsWith(req_path, cookie_path)) return false;
    if (cookie_path.len > 0 and cookie_path[cookie_path.len - 1] == '/') return true;
    return req_path.len > cookie_path.len and req_path[cookie_path.len] == '/';
}
fn defaultCookiePath(req_path: []const u8) []const u8 {
    if (req_path.len == 0 or req_path[0] != '/') return "/";
    const last = lastIndexOf(req_path, "/") orelse return "/";
    if (last == 0) return "/";
    return req_path[0..last];
}
fn isPublicSuffix(domain: []const u8) bool {
    var d = domain;
    if (d.len > 0 and d[0] == '.') d = d[1..];
    if (d.len == 0 or isIpHost(d)) return false;
    return psl.isPublicSuffix(d, true);
}
fn daysFromCivil(y_in: i64, m: i64, d: i64) i64 {
    var y = y_in;
    if (m <= 2) y -= 1;
    const era = @divFloor(y, 400);
    const yoe = y - era * 400;
    const mp = if (m > 2) m - 3 else m + 9;
    const doy = @divTrunc(153 * mp + 2, 5) + d - 1;
    const doe = yoe * 365 + @divTrunc(yoe, 4) - @divTrunc(yoe, 100) + doy;
    return era * 146097 + doe - 719468;
}
fn monthFromName(name: []const u8) ?i64 {
    const names = [_][]const u8{ "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec" };
    for (names, 0..) |n, i| {
        if (ciEq(name, n)) return @intCast(i + 1);
    }
    return null;
}
fn parseHttpDate(s_in: []const u8) ?i64 {
    const s = trim(s_in);
    var nums = Vec(i64){};
    defer nums.deinit();
    var month: ?i64 = null;
    var i: usize = 0;
    while (i < s.len) {
        const ch = s[i];
        if ((ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z')) {
            const start = i;
            while (i < s.len and ((s[i] >= 'A' and s[i] <= 'Z') or (s[i] >= 'a' and s[i] <= 'z'))) i += 1;
            const word = s[start..i];
            if (word.len >= 3) {
                if (monthFromName(word[0..3])) |m| month = m;
            }
        } else if (ch >= '0' and ch <= '9') {
            const start = i;
            while (i < s.len and s[i] >= '0' and s[i] <= '9') i += 1;
            const v = parseI64(s[start..i]) orelse return null;
            if (!nums.append(v)) return null;
        } else i += 1;
    }
    const m = month orelse return null;
    if (nums.len < 5) return null;
    const day = nums.slice()[0];
    var year = nums.slice()[1];
    if (year < 70) year += 2000 else if (year < 100) year += 1900;
    const hh = nums.slice()[2];
    const mm = nums.slice()[3];
    const ss = nums.slice()[4];
    if (day < 1 or day > 31 or hh > 23 or mm > 59 or ss > 60) return null;
    return daysFromCivil(year, m, day) * 86400 + hh * 3600 + mm * 60 + ss;
}
export fn if_wa_parse_http_date(text: ?CZ, out_epoch: *i64) callconv(.c) c_int {
    const v = parseHttpDate(sl(text)) orelse return abi.ERR_PARSE;
    out_epoch.* = v;
    return abi.OK;
}
fn civilFromDays(z_in: i64, out_y: *i64, out_m: *i64, out_d: *i64) void {
    const z = z_in + 719468;
    const era = @divFloor(z, 146097);
    const doe = z - era * 146097;
    const yoe = @divTrunc(doe - @divTrunc(doe, 1460) + @divTrunc(doe, 36524) - @divTrunc(doe, 146096), 365);
    var y = yoe + era * 400;
    const doy = doe - (365 * yoe + @divTrunc(yoe, 4) - @divTrunc(yoe, 100));
    const mp = @divTrunc(5 * doy + 2, 153);
    const d = doy - @divTrunc(153 * mp + 2, 5) + 1;
    const m = if (mp < 10) mp + 3 else mp - 9;
    if (m <= 2) y += 1;
    out_y.* = y;
    out_m.* = m;
    out_d.* = d;
}
export fn if_wa_format_http_date(epoch: i64, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const days = @divFloor(epoch, 86400);
    const secs = epoch - days * 86400;
    var y: i64 = 0;
    var m: i64 = 0;
    var d: i64 = 0;
    civilFromDays(days, &y, &m, &d);
    const weekdays = [_][]const u8{ "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" };
    const months = [_][]const u8{ "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };
    var wd: i64 = @mod(days + 4, 7);
    if (wd < 0) wd += 7;
    var buf: [64]u8 = undefined;
    const hh = @divTrunc(secs, 3600);
    const mm = @divTrunc(@mod(secs, 3600), 60);
    const ss = @mod(secs, 60);
    const n = c.snprintf(&buf, buf.len, "%s, %02lld %s %04lld %02lld:%02lld:%02lld GMT", weekdays[@intCast(wd)].ptr, d, months[@intCast(m - 1)].ptr, y, hh, mm, ss);
    if (n <= 0) return abi.ERR_OOM;
    return setOutZ(out, buf[0..@intCast(n)]);
}

pub const Cookie = struct {
    name: Z,
    value: Z,
    domain: Z,
    path: Z,
    expires: i64 = -1,
    secure: bool = false,
    http_only: bool = false,
    host_only: bool = true,
    same_site: c_int = 1,
    partitioned: bool = false,
    creation: u64 = 0,
};
pub const CookieJar = struct {
    cookies: Vec(Cookie) = .{},
    next_creation: u64 = 1,
};
fn freeCookie(ck: *Cookie) void {
    freeZ(ck.name);
    freeZ(ck.value);
    freeZ(ck.domain);
    freeZ(ck.path);
}
export fn if_wa_cookie_jar_new() callconv(.c) ?*CookieJar {
    const jar = abi.create(CookieJar) orelse return null;
    jar.next_creation = 1;
    return jar;
}
export fn if_wa_cookie_jar_destroy(jar: ?*CookieJar) callconv(.c) void {
    const v = jar orelse return;
    for (v.cookies.slice()) |*ck| freeCookie(ck);
    v.cookies.deinit();
    c.free(@ptrCast(v));
}
fn cookiePurgeExpired(jar: *CookieJar, now: i64) void {
    var i: usize = 0;
    while (i < jar.cookies.len) {
        const ck = jar.cookies.slice()[i];
        if (ck.expires >= 0 and ck.expires <= now) {
            var tmp = ck;
            freeCookie(&tmp);
            jar.cookies.removeAt(i);
        } else i += 1;
    }
}
fn cookieEvictOldest(jar: *CookieJar, domain: ?[]const u8) bool {
    var oldest: ?usize = null;
    var oldest_creation: u64 = ~@as(u64, 0);
    for (jar.cookies.slice(), 0..) |ck, i| {
        if (domain) |d| {
            if (!ciEq(sl(ck.domain), d)) continue;
        }
        if (ck.creation < oldest_creation) {
            oldest_creation = ck.creation;
            oldest = i;
        }
    }
    if (oldest) |i| {
        var tmp = jar.cookies.slice()[i];
        freeCookie(&tmp);
        jar.cookies.removeAt(i);
        return true;
    }
    return false;
}
fn cookieEnforceLimits(jar: *CookieJar, domain: []const u8) void {
    while (true) {
        var count: usize = 0;
        for (jar.cookies.slice()) |ck| {
            if (ciEq(sl(ck.domain), domain)) count += 1;
        }
        if (count <= 50) break;
        if (!cookieEvictOldest(jar, domain)) break;
    }
    while (jar.cookies.len > 3000) {
        if (!cookieEvictOldest(jar, null)) break;
    }
}
export fn if_wa_cookie_set(jar: ?*CookieJar, url: ?CZ, set_cookie: ?CZ, now_epoch: i64) callconv(.c) c_int {
    const v = jar orelse return abi.ERR_INVALID;
    const parts = parseUrlParts(sl(url));
    if (parts.host.len == 0) return abi.ERR_INVALID;
    const header = sl(set_cookie);
    const semi = indexOf(header, ";");
    const first = trim(if (semi) |s| header[0..s] else header);
    const eqpos = indexOf(first, "=") orelse return abi.ERR_PARSE;
    const name = trim(first[0..eqpos]);
    var value = trim(first[eqpos + 1 ..]);
    if (name.len == 0) return abi.ERR_PARSE;
    if (name.len + value.len > 4096) return abi.ERR_INVALID;
    for (name) |ch| {
        if (ch <= 0x20 or ch >= 0x7F or ch == '=' or ch == ';' or ch == ',') return abi.ERR_PARSE;
    }
    if (value.len >= 2 and value[0] == '"' and value[value.len - 1] == '"') value = value[1 .. value.len - 1];
    var domain_attr: ?[]const u8 = null;
    var path_attr: ?[]const u8 = null;
    var expires_attr: ?i64 = null;
    var max_age: ?i64 = null;
    var secure = false;
    var http_only = false;
    var partitioned = false;
    var same_site: c_int = 1;
    var rest: []const u8 = if (semi) |s| header[s + 1 ..] else "";
    while (rest.len > 0) {
        const next = indexOf(rest, ";");
        const attr = trim(if (next) |n| rest[0..n] else rest);
        rest = if (next) |n| rest[n + 1 ..] else "";
        if (attr.len == 0) continue;
        const ae = indexOf(attr, "=");
        const aname = trim(if (ae) |e| attr[0..e] else attr);
        const aval = if (ae) |e| trim(attr[e + 1 ..]) else "";
        if (ciEq(aname, "domain")) {
            var d = aval;
            if (startsWith(d, ".")) d = d[1..];
            if (d.len > 0) domain_attr = d;
        } else if (ciEq(aname, "path")) {
            if (startsWith(aval, "/")) path_attr = aval;
        } else if (ciEq(aname, "expires")) {
            expires_attr = parseHttpDate(aval);
        } else if (ciEq(aname, "max-age")) {
            max_age = parseI64(aval);
        } else if (ciEq(aname, "secure")) {
            secure = true;
        } else if (ciEq(aname, "httponly")) {
            http_only = true;
        } else if (ciEq(aname, "partitioned")) {
            partitioned = true;
        } else if (ciEq(aname, "samesite")) {
            if (ciEq(aval, "strict")) same_site = 0 else if (ciEq(aval, "lax")) same_site = 1 else if (ciEq(aval, "none")) same_site = 2;
        }
    }
    if (same_site == 2 and !secure) return abi.ERR_INVALID;
    if (partitioned and !secure) return abi.ERR_INVALID;
    const is_https = ciEq(parts.scheme, "https") or ciEq(parts.scheme, "wss");
    if (secure and !is_https and !ciEq(parts.host, "localhost")) return abi.ERR_INVALID;
    if (startsWith(name, "__Secure-") and !secure) return abi.ERR_INVALID;
    if (startsWith(name, "__Host-")) {
        if (!secure or domain_attr != null) return abi.ERR_INVALID;
        if (path_attr == null or !eq(path_attr.?, "/")) return abi.ERR_INVALID;
    }
    var domain: []const u8 = parts.host;
    var host_only = true;
    if (domain_attr) |d| {
        if (!domainMatch(parts.host, d)) return abi.ERR_INVALID;
        if (isPublicSuffix(d)) return abi.ERR_INVALID;
        domain = d;
        host_only = false;
    }
    const path = path_attr orelse defaultCookiePath(parts.path);
    var expires: i64 = -1;
    if (max_age) |ma| {
        expires = now_epoch + ma;
    } else if (expires_attr) |ea| expires = ea;
    cookiePurgeExpired(v, now_epoch);
    var existing: ?usize = null;
    for (v.cookies.slice(), 0..) |ck, i| {
        if (eq(sl(ck.name), name) and ciEq(sl(ck.domain), domain) and eq(sl(ck.path), path)) existing = i;
    }
    if (expires >= 0 and expires <= now_epoch) {
        if (existing) |i| {
            var tmp = v.cookies.slice()[i];
            freeCookie(&tmp);
            v.cookies.removeAt(i);
        }
        return abi.OK;
    }
    const name_z = dupZ(name) orelse return abi.ERR_OOM;
    const value_z = dupZ(value) orelse {
        freeZ(name_z);
        return abi.ERR_OOM;
    };
    const domain_z = lowerDupZ(domain) orelse {
        freeZ(name_z);
        freeZ(value_z);
        return abi.ERR_OOM;
    };
    const path_z = dupZ(path) orelse {
        freeZ(name_z);
        freeZ(value_z);
        freeZ(domain_z);
        return abi.ERR_OOM;
    };
    var creation = v.next_creation;
    if (existing) |i| {
        creation = v.cookies.slice()[i].creation;
        var tmp = v.cookies.slice()[i];
        freeCookie(&tmp);
        v.cookies.removeAt(i);
    } else v.next_creation += 1;
    const ck = Cookie{ .name = name_z, .value = value_z, .domain = domain_z, .path = path_z, .expires = expires, .secure = secure, .http_only = http_only, .host_only = host_only, .same_site = same_site, .partitioned = partitioned, .creation = creation };
    if (!v.cookies.append(ck)) {
        var tmp = ck;
        freeCookie(&tmp);
        return abi.ERR_OOM;
    }
    cookieEnforceLimits(v, domain);
    return abi.OK;
}
fn cookieIndexLess(v: *const CookieJar, a: usize, b: usize) bool {
    const alen = sl(v.cookies.slice()[a].path).len;
    const blen = sl(v.cookies.slice()[b].path).len;
    if (alen != blen) return alen > blen;
    return v.cookies.slice()[a].creation < v.cookies.slice()[b].creation;
}
export fn if_wa_cookie_header(jar: ?*CookieJar, url: ?CZ, context: c_int, from_script: bool, now_epoch: i64, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = jar orelse return abi.ERR_INVALID;
    const parts = parseUrlParts(sl(url));
    cookiePurgeExpired(v, now_epoch);
    const is_secure_ctx = ciEq(parts.scheme, "https") or ciEq(parts.scheme, "wss") or ciEq(parts.host, "localhost");
    var idxs = Vec(usize){};
    defer idxs.deinit();
    for (v.cookies.slice(), 0..) |ck, i| {
        if (ck.host_only) {
            if (!ciEq(parts.host, sl(ck.domain))) continue;
        } else if (!domainMatch(parts.host, sl(ck.domain))) continue;
        if (!pathMatch(parts.path, sl(ck.path))) continue;
        if (ck.secure and !is_secure_ctx) continue;
        if (from_script and ck.http_only) continue;
        if (context == 2 and ck.same_site != 2) continue;
        if (context == 1 and ck.same_site == 0) continue;
        if (!idxs.append(i)) return abi.ERR_OOM;
    }
    stableSort(usize, idxs.slice(), *const CookieJar, v, cookieIndexLess);
    var buf = Bytes{};
    defer buf.deinit();
    for (idxs.slice(), 0..) |idx, n| {
        const ck = v.cookies.slice()[idx];
        if (n > 0) {
            if (!buf.appendSlice("; ")) return abi.ERR_OOM;
        }
        if (!buf.appendSlice(sl(ck.name))) return abi.ERR_OOM;
        if (!buf.append('=')) return abi.ERR_OOM;
        if (!buf.appendSlice(sl(ck.value))) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_cookie_count(jar: ?*CookieJar, now_epoch: i64) callconv(.c) usize {
    const v = jar orelse return 0;
    cookiePurgeExpired(v, now_epoch);
    return v.cookies.len;
}
export fn if_wa_cookie_at(jar: ?*const CookieJar, idx: usize, out_name: *?Z, out_value: *?Z, out_domain: *?Z, out_path: *?Z, out_expires: *i64, out_secure: *bool, out_http_only: *bool, out_host_only: *bool, out_same_site: *c_int) callconv(.c) c_int {
    out_name.* = null;
    out_value.* = null;
    out_domain.* = null;
    out_path.* = null;
    const v = jar orelse return abi.ERR_INVALID;
    if (idx >= v.cookies.len) return abi.ERR_NOT_FOUND;
    const ck = v.cookies.slice()[idx];
    out_expires.* = ck.expires;
    out_secure.* = ck.secure;
    out_http_only.* = ck.http_only;
    out_host_only.* = ck.host_only;
    out_same_site.* = ck.same_site;
    var rc = setOutZ(out_name, sl(ck.name));
    if (rc != abi.OK) return rc;
    rc = setOutZ(out_value, sl(ck.value));
    if (rc != abi.OK) return rc;
    rc = setOutZ(out_domain, sl(ck.domain));
    if (rc != abi.OK) return rc;
    return setOutZ(out_path, sl(ck.path));
}
export fn if_wa_cookie_remove(jar: ?*CookieJar, name: ?CZ, domain: ?CZ, path: ?CZ) callconv(.c) c_int {
    const v = jar orelse return abi.ERR_INVALID;
    var removed = false;
    var i: usize = 0;
    while (i < v.cookies.len) {
        const ck = v.cookies.slice()[i];
        const domain_ok = domain == null or ciEq(sl(ck.domain), sl(domain));
        const path_ok = path == null or eq(sl(ck.path), sl(path));
        if (eq(sl(ck.name), sl(name)) and domain_ok and path_ok) {
            var tmp = ck;
            freeCookie(&tmp);
            v.cookies.removeAt(i);
            removed = true;
        } else i += 1;
    }
    return if (removed) abi.OK else abi.ERR_NOT_FOUND;
}
export fn if_wa_cookie_clear(jar: ?*CookieJar) callconv(.c) void {
    const v = jar orelse return;
    for (v.cookies.slice()) |*ck| freeCookie(ck);
    v.cookies.clear();
}
export fn if_wa_cookie_save(jar: ?*const CookieJar, path: ?CZ) callconv(.c) c_int {
    const v = jar orelse return abi.ERR_INVALID;
    const p = path orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("AMCK1")) return abi.ERR_OOM;
    if (!putU32(&buf, @intCast(v.cookies.len))) return abi.ERR_OOM;
    for (v.cookies.slice()) |ck| {
        if (!putStr(&buf, sl(ck.name))) return abi.ERR_OOM;
        if (!putStr(&buf, sl(ck.value))) return abi.ERR_OOM;
        if (!putStr(&buf, sl(ck.domain))) return abi.ERR_OOM;
        if (!putStr(&buf, sl(ck.path))) return abi.ERR_OOM;
        if (!putI64(&buf, ck.expires)) return abi.ERR_OOM;
        var flags: u8 = 0;
        if (ck.secure) flags |= 1;
        if (ck.http_only) flags |= 2;
        if (ck.host_only) flags |= 4;
        if (ck.partitioned) flags |= 8;
        if (!buf.append(flags)) return abi.ERR_OOM;
        if (!buf.append(@intCast(ck.same_site))) return abi.ERR_OOM;
        if (!putU64(&buf, ck.creation)) return abi.ERR_OOM;
    }
    if (!writeWholeFileAtomic(p, buf.slice())) return abi.ERR_IO;
    return abi.OK;
}
export fn if_wa_cookie_load(jar: ?*CookieJar, path: ?CZ) callconv(.c) c_int {
    const v = jar orelse return abi.ERR_INVALID;
    const p = path orelse return abi.ERR_INVALID;
    var data = Bytes{};
    defer data.deinit();
    if (!readWholeFile(p, &data)) return abi.ERR_IO;
    if (data.len < 5 or !eq(data.slice()[0..5], "AMCK1")) return abi.ERR_PARSE;
    var r = Reader{ .data = data.slice(), .pos = 5 };
    const count = r.u32v() orelse return abi.ERR_PARSE;
    if_wa_cookie_clear(v);
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const name = r.str() orelse return abi.ERR_PARSE;
        const value = r.str() orelse return abi.ERR_PARSE;
        const domain = r.str() orelse return abi.ERR_PARSE;
        const cpath = r.str() orelse return abi.ERR_PARSE;
        const expires = r.i64v() orelse return abi.ERR_PARSE;
        const flags = r.u8v() orelse return abi.ERR_PARSE;
        const same_site = r.u8v() orelse return abi.ERR_PARSE;
        const creation = r.u64v() orelse return abi.ERR_PARSE;
        var ck = Cookie{
            .name = dupZ(name) orelse return abi.ERR_OOM,
            .value = dupZ(value) orelse return abi.ERR_OOM,
            .domain = dupZ(domain) orelse return abi.ERR_OOM,
            .path = dupZ(cpath) orelse return abi.ERR_OOM,
            .expires = expires,
            .secure = (flags & 1) != 0,
            .http_only = (flags & 2) != 0,
            .host_only = (flags & 4) != 0,
            .partitioned = (flags & 8) != 0,
            .same_site = same_site,
            .creation = creation,
        };
        if (creation >= v.next_creation) v.next_creation = creation + 1;
        if (!v.cookies.append(ck)) {
            freeCookie(&ck);
            return abi.ERR_OOM;
        }
    }
    return abi.OK;
}

const HistoryEntry = struct {
    url: Z,
    title: Z,
    state: Z,
    scroll_x: f64 = 0,
    scroll_y: f64 = 0,
};
pub const History = struct {
    entries: Vec(HistoryEntry) = .{},
    index: i64 = -1,
    max_entries: usize = 200,
};
fn freeHistoryEntry(e: *HistoryEntry) void {
    freeZ(e.url);
    freeZ(e.title);
    freeZ(e.state);
}
export fn if_wa_history_new(max_entries: usize) callconv(.c) ?*History {
    const h = abi.create(History) orelse return null;
    h.max_entries = if (max_entries != 0) max_entries else 200;
    h.index = -1;
    return h;
}
export fn if_wa_history_destroy(h: ?*History) callconv(.c) void {
    const v = h orelse return;
    for (v.entries.slice()) |*e| freeHistoryEntry(e);
    v.entries.deinit();
    c.free(@ptrCast(v));
}
export fn if_wa_history_push(h: ?*History, url: ?CZ, title: ?CZ, state: ?CZ) callconv(.c) c_int {
    const v = h orelse return abi.ERR_INVALID;
    while (v.entries.len > @as(usize, @intCast(v.index + 1))) {
        var e = v.entries.slice()[v.entries.len - 1];
        freeHistoryEntry(&e);
        v.entries.len -= 1;
    }
    var e = HistoryEntry{
        .url = dupZ(sl(url)) orelse return abi.ERR_OOM,
        .title = dupZ(sl(title)) orelse return abi.ERR_OOM,
        .state = dupZ(if (state) |s| sl(s) else "null") orelse return abi.ERR_OOM,
    };
    if (!v.entries.append(e)) {
        freeHistoryEntry(&e);
        return abi.ERR_OOM;
    }
    v.index = @intCast(v.entries.len - 1);
    while (v.entries.len > v.max_entries and v.entries.len > 1) {
        var first = v.entries.slice()[0];
        freeHistoryEntry(&first);
        v.entries.removeAt(0);
        v.index -= 1;
    }
    return abi.OK;
}
export fn if_wa_history_replace(h: ?*History, url: ?CZ, title: ?CZ, state: ?CZ) callconv(.c) c_int {
    const v = h orelse return abi.ERR_INVALID;
    if (v.index < 0) return if_wa_history_push(h, url, title, state);
    const idx: usize = @intCast(v.index);
    const nu = dupZ(sl(url)) orelse return abi.ERR_OOM;
    const nt = dupZ(sl(title)) orelse {
        freeZ(nu);
        return abi.ERR_OOM;
    };
    const ns = dupZ(if (state) |s| sl(s) else "null") orelse {
        freeZ(nu);
        freeZ(nt);
        return abi.ERR_OOM;
    };
    var e = &v.entries.items.?[idx];
    freeZ(e.url);
    freeZ(e.title);
    freeZ(e.state);
    e.url = nu;
    e.title = nt;
    e.state = ns;
    return abi.OK;
}
export fn if_wa_history_length(h: ?*const History) callconv(.c) usize {
    const v = h orelse return 0;
    return v.entries.len;
}
export fn if_wa_history_index(h: ?*const History) callconv(.c) i64 {
    const v = h orelse return -1;
    return v.index;
}
export fn if_wa_history_current(h: ?*const History, out_url: *?Z, out_title: *?Z, out_state: *?Z) callconv(.c) c_int {
    out_url.* = null;
    out_title.* = null;
    out_state.* = null;
    const v = h orelse return abi.ERR_INVALID;
    if (v.index < 0) return abi.ERR_NOT_FOUND;
    const e = v.entries.slice()[@intCast(v.index)];
    var rc = setOutZ(out_url, sl(e.url));
    if (rc != abi.OK) return rc;
    rc = setOutZ(out_title, sl(e.title));
    if (rc != abi.OK) return rc;
    return setOutZ(out_state, sl(e.state));
}
export fn if_wa_history_entry_at(h: ?*const History, idx: usize, out_url: *?Z, out_title: *?Z, out_state: *?Z) callconv(.c) c_int {
    out_url.* = null;
    out_title.* = null;
    out_state.* = null;
    const v = h orelse return abi.ERR_INVALID;
    if (idx >= v.entries.len) return abi.ERR_NOT_FOUND;
    const e = v.entries.slice()[idx];
    var rc = setOutZ(out_url, sl(e.url));
    if (rc != abi.OK) return rc;
    rc = setOutZ(out_title, sl(e.title));
    if (rc != abi.OK) return rc;
    return setOutZ(out_state, sl(e.state));
}
export fn if_wa_history_go(h: ?*History, delta: i64) callconv(.c) c_int {
    const v = h orelse return abi.ERR_INVALID;
    if (delta == 0) return abi.OK;
    const target = v.index + delta;
    if (target < 0 or target >= @as(i64, @intCast(v.entries.len))) return abi.ERR_NOT_FOUND;
    v.index = target;
    return abi.OK;
}
export fn if_wa_history_back(h: ?*History) callconv(.c) c_int {
    return if_wa_history_go(h, -1);
}
export fn if_wa_history_forward(h: ?*History) callconv(.c) c_int {
    return if_wa_history_go(h, 1);
}
export fn if_wa_history_can_back(h: ?*const History) callconv(.c) bool {
    const v = h orelse return false;
    return v.index > 0;
}
export fn if_wa_history_can_forward(h: ?*const History) callconv(.c) bool {
    const v = h orelse return false;
    return v.index + 1 < @as(i64, @intCast(v.entries.len));
}
export fn if_wa_history_set_scroll(h: ?*History, x: f64, y: f64) callconv(.c) c_int {
    const v = h orelse return abi.ERR_INVALID;
    if (v.index < 0) return abi.ERR_NOT_FOUND;
    v.entries.items.?[@intCast(v.index)].scroll_x = x;
    v.entries.items.?[@intCast(v.index)].scroll_y = y;
    return abi.OK;
}
export fn if_wa_history_get_scroll(h: ?*const History, out_x: *f64, out_y: *f64) callconv(.c) c_int {
    const v = h orelse return abi.ERR_INVALID;
    if (v.index < 0) return abi.ERR_NOT_FOUND;
    const e = v.entries.slice()[@intCast(v.index)];
    out_x.* = e.scroll_x;
    out_y.* = e.scroll_y;
    return abi.OK;
}

const CacheEntry = struct {
    url: Z,
    method: Z,
    status: c_int = 200,
    status_text: Z,
    headers_text: Z,
    body: Bytes = .{},
    stored_at: i64 = 0,
};
pub const Cache = struct {
    name: Z,
    entries: Vec(CacheEntry) = .{},
};
pub const CacheStorage = struct {
    caches: Vec(*Cache) = .{},
};
fn freeCacheEntry(e: *CacheEntry) void {
    freeZ(e.url);
    freeZ(e.method);
    freeZ(e.status_text);
    freeZ(e.headers_text);
    e.body.deinit();
}
fn destroyCacheObject(cache: *Cache) void {
    for (cache.entries.slice()) |*e| freeCacheEntry(e);
    cache.entries.deinit();
    freeZ(cache.name);
    c.free(@ptrCast(cache));
}
export fn if_wa_cache_storage_new() callconv(.c) ?*CacheStorage {
    return abi.create(CacheStorage);
}
export fn if_wa_cache_storage_destroy(cs: ?*CacheStorage) callconv(.c) void {
    const v = cs orelse return;
    for (v.caches.slice()) |cache| destroyCacheObject(cache);
    v.caches.deinit();
    c.free(@ptrCast(v));
}
fn cacheStorageFind(cs: *CacheStorage, name: []const u8) ?*Cache {
    for (cs.caches.slice()) |cache| {
        if (eq(sl(cache.name), name)) return cache;
    }
    return null;
}
export fn if_wa_cache_open(cs: ?*CacheStorage, name: ?CZ) callconv(.c) ?*Cache {
    const v = cs orelse return null;
    if (cacheStorageFind(v, sl(name))) |existing| return existing;
    const cache = abi.create(Cache) orelse return null;
    cache.name = dupZ(sl(name)) orelse {
        c.free(@ptrCast(cache));
        return null;
    };
    if (!v.caches.append(cache)) {
        freeZ(cache.name);
        c.free(@ptrCast(cache));
        return null;
    }
    return cache;
}
export fn if_wa_cache_has(cs: ?*CacheStorage, name: ?CZ) callconv(.c) bool {
    const v = cs orelse return false;
    return cacheStorageFind(v, sl(name)) != null;
}
export fn if_wa_cache_delete_storage(cs: ?*CacheStorage, name: ?CZ) callconv(.c) bool {
    const v = cs orelse return false;
    for (v.caches.slice(), 0..) |cache, i| {
        if (eq(sl(cache.name), sl(name))) {
            destroyCacheObject(cache);
            v.caches.removeAt(i);
            return true;
        }
    }
    return false;
}
export fn if_wa_cache_keys(cs: ?*const CacheStorage, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = cs orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    for (v.caches.slice(), 0..) |cache, i| {
        if (i > 0) {
            if (!buf.append('\n')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice(sl(cache.name))) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_cache_name(cache: ?*const Cache, out: *?Z) callconv(.c) c_int {
    const v = cache orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.name));
}
fn stripFragment(url: []const u8) []const u8 {
    if (indexOf(url, "#")) |h| return url[0..h];
    return url;
}
fn stripQuery(url: []const u8) []const u8 {
    if (indexOf(url, "?")) |q| return url[0..q];
    return url;
}
export fn if_wa_cache_put(cache: ?*Cache, url: ?CZ, method: ?CZ, status: c_int, status_text: ?CZ, headers_text: ?CZ, body: ?[*]const u8, body_len: usize) callconv(.c) c_int {
    const v = cache orelse return abi.ERR_INVALID;
    const m = if (method) |p| sl(p) else "GET";
    if (!ciEq(m, "GET")) return abi.ERR_INVALID;
    if (status == 206) return abi.ERR_INVALID;
    const headers = sl(headers_text);
    if (indexOf(headers, "vary: *") != null or indexOf(headers, "Vary: *") != null) return abi.ERR_INVALID;
    if (body_len > 0 and body == null) return abi.ERR_INVALID;
    if (body_len > 64 * 1024 * 1024) return abi.ERR_OOM;
    const clean_url = stripFragment(sl(url));
    var i: usize = 0;
    while (i < v.entries.len) {
        if (eq(sl(v.entries.slice()[i].url), clean_url)) {
            var e = v.entries.slice()[i];
            freeCacheEntry(&e);
            v.entries.removeAt(i);
        } else i += 1;
    }
    var e = CacheEntry{
        .url = dupZ(clean_url) orelse return abi.ERR_OOM,
        .method = dupZ("GET") orelse return abi.ERR_OOM,
        .status = status,
        .status_text = dupZ(if (status_text) |p| sl(p) else defaultStatusText(status)) orelse return abi.ERR_OOM,
        .headers_text = dupZ(headers) orelse return abi.ERR_OOM,
        .stored_at = nowMs(),
    };
    if (body_len > 0) {
        if (!e.body.appendSlice(body.?[0..body_len])) {
            freeCacheEntry(&e);
            return abi.ERR_OOM;
        }
    }
    if (!v.entries.append(e)) {
        freeCacheEntry(&e);
        return abi.ERR_OOM;
    }
    while (v.entries.len > 4096) {
        var old = v.entries.slice()[0];
        freeCacheEntry(&old);
        v.entries.removeAt(0);
    }
    while (true) {
        var total: usize = 0;
        for (v.entries.slice()) |entry| total += entry.body.len;
        if (total <= 256 * 1024 * 1024 or v.entries.len <= 1) break;
        var old = v.entries.slice()[0];
        freeCacheEntry(&old);
        v.entries.removeAt(0);
    }
    return abi.OK;
}
export fn if_wa_cache_put_response(cache: ?*Cache, url: ?CZ, response: ?*const Response) callconv(.c) c_int {
    const resp = response orelse return abi.ERR_INVALID;
    if (resp.body_used) return abi.ERR_INVALID;
    var headers_text: ?Z = null;
    const rc = if_wa_headers_to_string(resp.headers, &headers_text);
    if (rc != abi.OK) return rc;
    defer freeZ(headers_text);
    return if_wa_cache_put(cache, url, "GET", resp.status, resp.status_text, headers_text, if (resp.body.items) |p| p else null, resp.body.len);
}
fn cacheFindEntry(cache: *const Cache, url: []const u8, ignore_search: bool) ?usize {
    const target = stripFragment(url);
    for (cache.entries.slice(), 0..) |e, i| {
        const stored = sl(e.url);
        if (ignore_search) {
            if (eq(stripQuery(stored), stripQuery(target))) return i;
        } else if (eq(stored, target)) return i;
    }
    return null;
}
export fn if_wa_cache_match(cache: ?*const Cache, url: ?CZ, ignore_search: bool) callconv(.c) ?*Response {
    const v = cache orelse return null;
    const idx = cacheFindEntry(v, sl(url), ignore_search) orelse return null;
    const e = v.entries.slice()[idx];
    const resp = if_wa_response_new(if (e.body.items) |p| p else null, e.body.len, true, e.status, e.status_text, e.url) orelse return null;
    if (if_wa_headers_from_pairs(resp.headers, e.headers_text) != abi.OK) {
        if_wa_response_destroy(resp);
        return null;
    }
    return resp;
}
export fn if_wa_cache_match_all_count(cache: ?*const Cache, url: ?CZ, ignore_search: bool) callconv(.c) usize {
    const v = cache orelse return 0;
    if (url == null) return v.entries.len;
    const target = stripFragment(sl(url));
    var n: usize = 0;
    for (v.entries.slice()) |e| {
        const stored = sl(e.url);
        if (ignore_search) {
            if (eq(stripQuery(stored), stripQuery(target))) n += 1;
        } else if (eq(stored, target)) n += 1;
    }
    return n;
}
export fn if_wa_cache_delete(cache: ?*Cache, url: ?CZ, ignore_search: bool) callconv(.c) bool {
    const v = cache orelse return false;
    var removed = false;
    var i: usize = 0;
    const target = stripFragment(sl(url));
    while (i < v.entries.len) {
        const stored = sl(v.entries.slice()[i].url);
        const hit = if (ignore_search) eq(stripQuery(stored), stripQuery(target)) else eq(stored, target);
        if (hit) {
            var e = v.entries.slice()[i];
            freeCacheEntry(&e);
            v.entries.removeAt(i);
            removed = true;
        } else i += 1;
    }
    return removed;
}
export fn if_wa_cache_entry_keys(cache: ?*const Cache, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = cache orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    for (v.entries.slice(), 0..) |e, i| {
        if (i > 0) {
            if (!buf.append('\n')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice(sl(e.url))) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_cache_count(cache: ?*const Cache) callconv(.c) usize {
    const v = cache orelse return 0;
    return v.entries.len;
}
export fn if_wa_cache_storage_match(cs: ?*CacheStorage, url: ?CZ, ignore_search: bool) callconv(.c) ?*Response {
    const v = cs orelse return null;
    for (v.caches.slice()) |cache| {
        if (if_wa_cache_match(cache, url, ignore_search)) |resp| return resp;
    }
    return null;
}
export fn if_wa_cache_storage_usage(cs: ?*const CacheStorage) callconv(.c) usize {
    const v = cs orelse return 0;
    var total: usize = 0;
    for (v.caches.slice()) |cache| {
        for (cache.entries.slice()) |e| total += e.body.len + sl(e.url).len + sl(e.headers_text).len;
    }
    return total;
}
export fn if_wa_cache_storage_save(cs: ?*const CacheStorage, path: ?CZ) callconv(.c) c_int {
    const v = cs orelse return abi.ERR_INVALID;
    const p = path orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("AMCA1")) return abi.ERR_OOM;
    if (!putU32(&buf, @intCast(v.caches.len))) return abi.ERR_OOM;
    for (v.caches.slice()) |cache| {
        if (!putStr(&buf, sl(cache.name))) return abi.ERR_OOM;
        if (!putU32(&buf, @intCast(cache.entries.len))) return abi.ERR_OOM;
        for (cache.entries.slice()) |e| {
            if (!putStr(&buf, sl(e.url))) return abi.ERR_OOM;
            if (!putU32(&buf, @bitCast(e.status))) return abi.ERR_OOM;
            if (!putStr(&buf, sl(e.status_text))) return abi.ERR_OOM;
            if (!putStr(&buf, sl(e.headers_text))) return abi.ERR_OOM;
            if (!putI64(&buf, e.stored_at)) return abi.ERR_OOM;
            if (!putStr(&buf, e.body.slice())) return abi.ERR_OOM;
        }
    }
    if (!writeWholeFileAtomic(p, buf.slice())) return abi.ERR_IO;
    return abi.OK;
}
export fn if_wa_cache_storage_load(cs: ?*CacheStorage, path: ?CZ) callconv(.c) c_int {
    const v = cs orelse return abi.ERR_INVALID;
    const p = path orelse return abi.ERR_INVALID;
    var data = Bytes{};
    defer data.deinit();
    if (!readWholeFile(p, &data)) return abi.ERR_IO;
    if (data.len < 5 or !eq(data.slice()[0..5], "AMCA1")) return abi.ERR_PARSE;
    var r = Reader{ .data = data.slice(), .pos = 5 };
    const cache_count = r.u32v() orelse return abi.ERR_PARSE;
    var i: u32 = 0;
    while (i < cache_count) : (i += 1) {
        const name = r.str() orelse return abi.ERR_PARSE;
        const name_z = dupZ(name) orelse return abi.ERR_OOM;
        defer freeZ(name_z);
        const cache = if_wa_cache_open(v, name_z) orelse return abi.ERR_OOM;
        const entry_count = r.u32v() orelse return abi.ERR_PARSE;
        var j: u32 = 0;
        while (j < entry_count) : (j += 1) {
            const url = r.str() orelse return abi.ERR_PARSE;
            const status_bits = r.u32v() orelse return abi.ERR_PARSE;
            const status_text = r.str() orelse return abi.ERR_PARSE;
            const headers_text = r.str() orelse return abi.ERR_PARSE;
            _ = r.i64v() orelse return abi.ERR_PARSE;
            const body = r.str() orelse return abi.ERR_PARSE;
            const url_z = dupZ(url) orelse return abi.ERR_OOM;
            defer freeZ(url_z);
            const st_z = dupZ(status_text) orelse return abi.ERR_OOM;
            defer freeZ(st_z);
            const ht_z = dupZ(headers_text) orelse return abi.ERR_OOM;
            defer freeZ(ht_z);
            const rc = if_wa_cache_put(cache, url_z, "GET", @bitCast(status_bits), st_z, ht_z, body.ptr, body.len);
            if (rc != abi.OK) return rc;
        }
    }
    return abi.OK;
}

const IdbRecord = struct {
    key: Z,
    key_is_number: bool = false,
    key_number: f64 = 0,
    value: Z,
};
const IdbIndex = struct {
    name: Z,
    key_path: Z,
    unique: bool = false,
    multi_entry: bool = false,
};
const IdbStore = struct {
    name: Z,
    key_path: ?Z = null,
    auto_increment: bool = false,
    next_key: i64 = 1,
    records: Vec(IdbRecord) = .{},
    indexes: Vec(IdbIndex) = .{},
};
pub const IdbDatabase = struct {
    name: Z,
    version: u64 = 1,
    stores: Vec(*IdbStore) = .{},
};
pub const IdbConnection = struct { id: u64, name: Z, version: u64 };
pub const IdbManager = struct {
    path: ?Z = null,
    databases: Vec(*IdbDatabase) = .{},
    connections: Vec(IdbConnection) = .{},
    next_connection_id: u64 = 1,
};
pub const IdbTransaction = struct {
    db: *IdbDatabase,
    mode: c_int = 0,
    active: bool = true,
    idle_deadline_ms: i64 = 0,
    store_names: Vec(Z) = .{},
    snapshots: Vec(*IdbStore) = .{},
};
fn freeIdbRecord(r: *IdbRecord) void {
    freeZ(r.key);
    freeZ(r.value);
}
fn freeIdbStore(s: *IdbStore) void {
    freeZ(s.name);
    freeZ(s.key_path);
    for (s.records.slice()) |*r| freeIdbRecord(r);
    s.records.deinit();
    for (s.indexes.slice()) |idx| {
        freeZ(idx.name);
        freeZ(idx.key_path);
    }
    s.indexes.deinit();
    c.free(@ptrCast(s));
}
fn cloneIdbStore(src: *const IdbStore) ?*IdbStore {
    const s = abi.create(IdbStore) orelse return null;
    s.name = dupZ(sl(src.name)) orelse {
        c.free(@ptrCast(s));
        return null;
    };
    if (src.key_path) |kp| {
        s.key_path = dupZ(sl(kp)) orelse {
            freeIdbStore(s);
            return null;
        };
    }
    s.auto_increment = src.auto_increment;
    s.next_key = src.next_key;
    for (src.records.slice()) |r| {
        var nr = IdbRecord{
            .key = dupZ(sl(r.key)) orelse {
                freeIdbStore(s);
                return null;
            },
            .key_is_number = r.key_is_number,
            .key_number = r.key_number,
            .value = dupZ(sl(r.value)) orelse {
                freeIdbStore(s);
                return null;
            },
        };
        if (!s.records.append(nr)) {
            freeIdbRecord(&nr);
            freeIdbStore(s);
            return null;
        }
    }
    for (src.indexes.slice()) |idx| {
        const ni = IdbIndex{
            .name = dupZ(sl(idx.name)) orelse {
                freeIdbStore(s);
                return null;
            },
            .key_path = dupZ(sl(idx.key_path)) orelse {
                freeIdbStore(s);
                return null;
            },
            .unique = idx.unique,
            .multi_entry = idx.multi_entry,
        };
        if (!s.indexes.append(ni)) {
            freeZ(ni.name);
            freeZ(ni.key_path);
            freeIdbStore(s);
            return null;
        }
    }
    return s;
}
fn idbFindDb(mgr: *IdbManager, name: []const u8) ?*IdbDatabase {
    for (mgr.databases.slice()) |db| {
        if (eq(sl(db.name), name)) return db;
    }
    return null;
}
fn idbFindStore(db: *IdbDatabase, name: []const u8) ?*IdbStore {
    for (db.stores.slice()) |s| {
        if (eq(sl(s.name), name)) return s;
    }
    return null;
}
fn idbSave(mgr: *IdbManager) c_int {
    const path = mgr.path orelse return abi.OK;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("AMID1")) return abi.ERR_OOM;
    if (!putU32(&buf, @intCast(mgr.databases.len))) return abi.ERR_OOM;
    for (mgr.databases.slice()) |db| {
        if (!putStr(&buf, sl(db.name))) return abi.ERR_OOM;
        if (!putU64(&buf, db.version)) return abi.ERR_OOM;
        if (!putU32(&buf, @intCast(db.stores.len))) return abi.ERR_OOM;
        for (db.stores.slice()) |s| {
            if (!putStr(&buf, sl(s.name))) return abi.ERR_OOM;
            if (!putOptStr(&buf, s.key_path)) return abi.ERR_OOM;
            if (!buf.append(if (s.auto_increment) @as(u8, 1) else 0)) return abi.ERR_OOM;
            if (!putI64(&buf, s.next_key)) return abi.ERR_OOM;
            if (!putU32(&buf, @intCast(s.indexes.len))) return abi.ERR_OOM;
            for (s.indexes.slice()) |idx| {
                if (!putStr(&buf, sl(idx.name))) return abi.ERR_OOM;
                if (!putStr(&buf, sl(idx.key_path))) return abi.ERR_OOM;
                var flags: u8 = 0;
                if (idx.unique) flags |= 1;
                if (idx.multi_entry) flags |= 2;
                if (!buf.append(flags)) return abi.ERR_OOM;
            }
            if (!putU32(&buf, @intCast(s.records.len))) return abi.ERR_OOM;
            for (s.records.slice()) |r| {
                if (!putStr(&buf, sl(r.key))) return abi.ERR_OOM;
                if (!buf.append(if (r.key_is_number) @as(u8, 1) else 0)) return abi.ERR_OOM;
                if (!putU64(&buf, @bitCast(r.key_number))) return abi.ERR_OOM;
                if (!putStr(&buf, sl(r.value))) return abi.ERR_OOM;
            }
        }
    }
    if (!writeWholeFileAtomic(path, buf.slice())) return abi.ERR_IO;
    return abi.OK;
}
fn idbLoad(mgr: *IdbManager) c_int {
    const path = mgr.path orelse return abi.OK;
    var data = Bytes{};
    defer data.deinit();
    if (!readWholeFile(path, &data)) return abi.OK;
    if (data.len < 5 or !eq(data.slice()[0..5], "AMID1")) return abi.ERR_PARSE;
    var r = Reader{ .data = data.slice(), .pos = 5 };
    const db_count = r.u32v() orelse return abi.ERR_PARSE;
    var i: u32 = 0;
    while (i < db_count) : (i += 1) {
        const name = r.str() orelse return abi.ERR_PARSE;
        const version = r.u64v() orelse return abi.ERR_PARSE;
        const db = abi.create(IdbDatabase) orelse return abi.ERR_OOM;
        db.name = dupZ(name) orelse return abi.ERR_OOM;
        db.version = version;
        if (!mgr.databases.append(db)) return abi.ERR_OOM;
        const store_count = r.u32v() orelse return abi.ERR_PARSE;
        var j: u32 = 0;
        while (j < store_count) : (j += 1) {
            const sname = r.str() orelse return abi.ERR_PARSE;
            const key_path = r.optStr() orelse return abi.ERR_PARSE;
            const auto_inc = r.u8v() orelse return abi.ERR_PARSE;
            const next_key = r.i64v() orelse return abi.ERR_PARSE;
            const s = abi.create(IdbStore) orelse return abi.ERR_OOM;
            s.name = dupZ(sname) orelse return abi.ERR_OOM;
            if (key_path) |kp| s.key_path = dupZ(kp) orelse return abi.ERR_OOM;
            s.auto_increment = auto_inc != 0;
            s.next_key = next_key;
            if (!db.stores.append(s)) return abi.ERR_OOM;
            const index_count = r.u32v() orelse return abi.ERR_PARSE;
            var k: u32 = 0;
            while (k < index_count) : (k += 1) {
                const iname = r.str() orelse return abi.ERR_PARSE;
                const ikp = r.str() orelse return abi.ERR_PARSE;
                const flags = r.u8v() orelse return abi.ERR_PARSE;
                const idx = IdbIndex{
                    .name = dupZ(iname) orelse return abi.ERR_OOM,
                    .key_path = dupZ(ikp) orelse return abi.ERR_OOM,
                    .unique = (flags & 1) != 0,
                    .multi_entry = (flags & 2) != 0,
                };
                if (!s.indexes.append(idx)) return abi.ERR_OOM;
            }
            const record_count = r.u32v() orelse return abi.ERR_PARSE;
            var m: u32 = 0;
            while (m < record_count) : (m += 1) {
                const key = r.str() orelse return abi.ERR_PARSE;
                const is_num = r.u8v() orelse return abi.ERR_PARSE;
                const num_bits = r.u64v() orelse return abi.ERR_PARSE;
                const value = r.str() orelse return abi.ERR_PARSE;
                const rec = IdbRecord{
                    .key = dupZ(key) orelse return abi.ERR_OOM,
                    .key_is_number = is_num != 0,
                    .key_number = @bitCast(num_bits),
                    .value = dupZ(value) orelse return abi.ERR_OOM,
                };
                if (!s.records.append(rec)) return abi.ERR_OOM;
            }
        }
    }
    return abi.OK;
}
export fn if_wa_idb_open_manager(path: ?CZ) callconv(.c) ?*IdbManager {
    const mgr = abi.create(IdbManager) orelse return null;
    if (path) |p| {
        if (sl(p).len > 0) {
            mgr.path = dupZ(sl(p)) orelse {
                c.free(@ptrCast(mgr));
                return null;
            };
            if (idbLoad(mgr) != abi.OK) {
                if_wa_idb_close_manager(mgr);
                return null;
            }
        }
    }
    return mgr;
}
export fn if_wa_idb_close_manager(mgr: ?*IdbManager) callconv(.c) void {
    const v = mgr orelse return;
    for (v.databases.slice()) |db| {
        for (db.stores.slice()) |s| freeIdbStore(s);
        db.stores.deinit();
        freeZ(db.name);
        c.free(@ptrCast(db));
    }
    v.databases.deinit();
    for (v.connections.slice()) |conn| freeZ(conn.name);
    v.connections.deinit();
    freeZ(v.path);
    c.free(@ptrCast(v));
}
export fn if_wa_idb_flush(mgr: ?*IdbManager) callconv(.c) c_int {
    const v = mgr orelse return abi.ERR_INVALID;
    return idbSave(v);
}
export fn if_wa_idb_open(mgr: ?*IdbManager, name: ?CZ, version: u64, out_upgraded: *bool) callconv(.c) ?*IdbDatabase {
    out_upgraded.* = false;
    const v = mgr orelse return null;
    if (idbFindDb(v, sl(name))) |db| {
        if (version != 0 and version < db.version) return null;
        if (version > db.version) {
            db.version = version;
            out_upgraded.* = true;
            _ = idbSave(v);
        }
        return db;
    }
    const db = abi.create(IdbDatabase) orelse return null;
    db.name = dupZ(sl(name)) orelse {
        c.free(@ptrCast(db));
        return null;
    };
    db.version = if (version == 0) 1 else version;
    if (!v.databases.append(db)) {
        freeZ(db.name);
        c.free(@ptrCast(db));
        return null;
    }
    out_upgraded.* = true;
    _ = idbSave(v);
    return db;
}
export fn if_wa_idb_delete_database(mgr: ?*IdbManager, name: ?CZ) callconv(.c) c_int {
    const v = mgr orelse return abi.ERR_INVALID;
    for (v.databases.slice(), 0..) |db, i| {
        if (eq(sl(db.name), sl(name))) {
            for (db.stores.slice()) |s| freeIdbStore(s);
            db.stores.deinit();
            freeZ(db.name);
            c.free(@ptrCast(db));
            v.databases.removeAt(i);
            return idbSave(v);
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_idb_database_version(db: ?*const IdbDatabase) callconv(.c) u64 {
    const v = db orelse return 0;
    return v.version;
}
export fn if_wa_idb_store_names(db: ?*const IdbDatabase, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = db orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    for (v.stores.slice(), 0..) |s, i| {
        if (i > 0) {
            if (!buf.append('\n')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice(sl(s.name))) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn validIdbKeyPath(path: []const u8) bool {
    if (path.len == 0) return true;
    var start: usize = 0;
    while (start <= path.len) {
        var end = start;
        while (end < path.len and path[end] != '.') end += 1;
        const part = path[start..end];
        if (part.len == 0) return false;
        var all_digits = true;
        for (part) |ch| {
            if (ch < '0' or ch > '9') all_digits = false;
        }
        if (!all_digits) {
            const first = part[0];
            const first_ok = (first >= 'A' and first <= 'Z') or (first >= 'a' and first <= 'z') or first == '_' or first == '$' or first >= 0x80;
            if (!first_ok) return false;
            for (part) |ch| {
                const ok = (ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') or ch == '_' or ch == '$' or ch >= 0x80;
                if (!ok) return false;
            }
        }
        if (end >= path.len) break;
        start = end + 1;
    }
    return true;
}
export fn if_wa_idb_create_store(mgr: ?*IdbManager, db: ?*IdbDatabase, name: ?CZ, key_path: ?CZ, auto_increment: bool) callconv(.c) c_int {
    const d = db orelse return abi.ERR_INVALID;
    if (key_path) |kp| {
        if (!validIdbKeyPath(sl(kp))) return abi.ERR_INVALID;
    }
    if (idbFindStore(d, sl(name)) != null) return abi.ERR_INVALID;
    const s = abi.create(IdbStore) orelse return abi.ERR_OOM;
    s.name = dupZ(sl(name)) orelse {
        c.free(@ptrCast(s));
        return abi.ERR_OOM;
    };
    if (key_path) |kp| {
        if (sl(kp).len > 0) {
            s.key_path = dupZ(sl(kp)) orelse {
                freeIdbStore(s);
                return abi.ERR_OOM;
            };
        }
    }
    s.auto_increment = auto_increment;
    s.next_key = 1;
    if (!d.stores.append(s)) {
        freeIdbStore(s);
        return abi.ERR_OOM;
    }
    if (mgr) |m| return idbSave(m);
    return abi.OK;
}
export fn if_wa_idb_delete_store(mgr: ?*IdbManager, db: ?*IdbDatabase, name: ?CZ) callconv(.c) c_int {
    const d = db orelse return abi.ERR_INVALID;
    for (d.stores.slice(), 0..) |s, i| {
        if (eq(sl(s.name), sl(name))) {
            freeIdbStore(s);
            d.stores.removeAt(i);
            if (mgr) |m| return idbSave(m);
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_idb_create_index(mgr: ?*IdbManager, db: ?*IdbDatabase, store_name: ?CZ, index_name: ?CZ, key_path: ?CZ, unique: bool, multi_entry: bool) callconv(.c) c_int {
    const d = db orelse return abi.ERR_INVALID;
    if (key_path == null or !validIdbKeyPath(sl(key_path))) return abi.ERR_INVALID;
    const s = idbFindStore(d, sl(store_name)) orelse return abi.ERR_NOT_FOUND;
    for (s.indexes.slice()) |idx| {
        if (eq(sl(idx.name), sl(index_name))) return abi.ERR_INVALID;
    }
    const idx = IdbIndex{
        .name = dupZ(sl(index_name)) orelse return abi.ERR_OOM,
        .key_path = dupZ(sl(key_path)) orelse return abi.ERR_OOM,
        .unique = unique,
        .multi_entry = multi_entry,
    };
    if (!s.indexes.append(idx)) {
        freeZ(idx.name);
        freeZ(idx.key_path);
        return abi.ERR_OOM;
    }
    if (mgr) |m| return idbSave(m);
    return abi.OK;
}
export fn if_wa_idb_delete_index(mgr: ?*IdbManager, db: ?*IdbDatabase, store_name: ?CZ, index_name: ?CZ) callconv(.c) c_int {
    const d = db orelse return abi.ERR_INVALID;
    const s = idbFindStore(d, sl(store_name)) orelse return abi.ERR_NOT_FOUND;
    for (s.indexes.slice(), 0..) |idx, i| {
        if (eq(sl(idx.name), sl(index_name))) {
            freeZ(idx.name);
            freeZ(idx.key_path);
            s.indexes.removeAt(i);
            if (mgr) |m| return idbSave(m);
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_idb_index_names(db: ?*IdbDatabase, store_name: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const d = db orelse return abi.ERR_INVALID;
    const s = idbFindStore(d, sl(store_name)) orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    for (s.indexes.slice(), 0..) |idx, i| {
        if (i > 0) {
            if (!buf.append('\n')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice(sl(idx.name))) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn jsonSkipWs(s: []const u8, pos: *usize) void {
    while (pos.* < s.len and isWs(s[pos.*])) pos.* += 1;
}
fn jsonParseString(s: []const u8, pos: *usize, out: *Bytes) bool {
    if (pos.* >= s.len or s[pos.*] != '"') return false;
    pos.* += 1;
    while (pos.* < s.len) {
        const ch = s[pos.*];
        pos.* += 1;
        if (ch == '"') return true;
        if (ch == '\\') {
            if (pos.* >= s.len) return false;
            const esc = s[pos.*];
            pos.* += 1;
            switch (esc) {
                '"' => {
                    if (!out.append('"')) return false;
                },
                '\\' => {
                    if (!out.append('\\')) return false;
                },
                '/' => {
                    if (!out.append('/')) return false;
                },
                'b' => {
                    if (!out.append(8)) return false;
                },
                'f' => {
                    if (!out.append(12)) return false;
                },
                'n' => {
                    if (!out.append('\n')) return false;
                },
                'r' => {
                    if (!out.append('\r')) return false;
                },
                't' => {
                    if (!out.append('\t')) return false;
                },
                'u' => {
                    if (pos.* + 4 > s.len) return false;
                    var cp: u32 = 0;
                    var i: usize = 0;
                    while (i < 4) : (i += 1) {
                        const hv = hexVal(s[pos.* + i]) orelse return false;
                        cp = cp * 16 + hv;
                    }
                    pos.* += 4;
                    if (cp >= 0xD800 and cp <= 0xDBFF and pos.* + 6 <= s.len and s[pos.*] == '\\' and s[pos.* + 1] == 'u') {
                        var lo: u32 = 0;
                        var ok = true;
                        i = 0;
                        while (i < 4) : (i += 1) {
                            const hv = hexVal(s[pos.* + 2 + i]) orelse {
                                ok = false;
                                break;
                            };
                            lo = lo * 16 + hv;
                        }
                        if (ok and lo >= 0xDC00 and lo <= 0xDFFF) {
                            cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                            pos.* += 6;
                        } else cp = 0xFFFD;
                    }
                    if (!utf8EncodeCp(out, cp)) return false;
                },
                else => return false,
            }
        } else {
            if (!out.append(ch)) return false;
        }
    }
    return false;
}
fn jsonSkipValue(s: []const u8, pos: *usize) bool {
    jsonSkipWs(s, pos);
    if (pos.* >= s.len) return false;
    const ch = s[pos.*];
    if (ch == '"') {
        var tmp = Bytes{};
        defer tmp.deinit();
        return jsonParseString(s, pos, &tmp);
    }
    if (ch == '{' or ch == '[') {
        const open = ch;
        const close: u8 = if (open == '{') '}' else ']';
        pos.* += 1;
        jsonSkipWs(s, pos);
        if (pos.* < s.len and s[pos.*] == close) {
            pos.* += 1;
            return true;
        }
        while (pos.* < s.len) {
            if (open == '{') {
                jsonSkipWs(s, pos);
                var tmp = Bytes{};
                defer tmp.deinit();
                if (!jsonParseString(s, pos, &tmp)) return false;
                jsonSkipWs(s, pos);
                if (pos.* >= s.len or s[pos.*] != ':') return false;
                pos.* += 1;
            }
            if (!jsonSkipValue(s, pos)) return false;
            jsonSkipWs(s, pos);
            if (pos.* < s.len and s[pos.*] == ',') {
                pos.* += 1;
                continue;
            }
            if (pos.* < s.len and s[pos.*] == close) {
                pos.* += 1;
                return true;
            }
            return false;
        }
        return false;
    }
    while (pos.* < s.len and s[pos.*] != ',' and s[pos.*] != '}' and s[pos.*] != ']' and !isWs(s[pos.*])) pos.* += 1;
    return true;
}
const JsonField = struct {
    found: bool = false,
    is_string: bool = false,
    is_number: bool = false,
    text: Bytes = .{},
    number: f64 = 0,
};
fn jsonExtractField(json: []const u8, field_path: []const u8) JsonField {
    var result = JsonField{};
    var current = json;
    var rest_path = field_path;
    while (true) {
        const dot = indexOf(rest_path, ".");
        const field = if (dot) |d| rest_path[0..d] else rest_path;
        var pos: usize = 0;
        jsonSkipWs(current, &pos);
        if (pos >= current.len or current[pos] != '{') return result;
        pos += 1;
        var found_value: ?[]const u8 = null;
        while (pos < current.len) {
            jsonSkipWs(current, &pos);
            if (pos < current.len and current[pos] == '}') break;
            var key = Bytes{};
            defer key.deinit();
            if (!jsonParseString(current, &pos, &key)) return result;
            jsonSkipWs(current, &pos);
            if (pos >= current.len or current[pos] != ':') return result;
            pos += 1;
            jsonSkipWs(current, &pos);
            const value_start = pos;
            if (!jsonSkipValue(current, &pos)) return result;
            if (eq(key.slice(), field)) {
                found_value = current[value_start..pos];
                break;
            }
            jsonSkipWs(current, &pos);
            if (pos < current.len and current[pos] == ',') {
                pos += 1;
                continue;
            }
            break;
        }
        const value = found_value orelse return result;
        if (dot) |d| {
            current = value;
            rest_path = rest_path[d + 1 ..];
            continue;
        }
        result.found = true;
        const trimmed = trim(value);
        if (trimmed.len > 0 and trimmed[0] == '"') {
            var p2: usize = 0;
            if (jsonParseString(trimmed, &p2, &result.text)) result.is_string = true;
        } else {
            const num_z = dupZ(trimmed) orelse return result;
            defer freeZ(num_z);
            var end_ptr: [*]u8 = @ptrCast(num_z);
            const num = c.strtod(num_z, &end_ptr);
            if (end_ptr != @as([*]u8, @ptrCast(num_z))) {
                result.is_number = true;
                result.number = num;
                _ = result.text.appendSlice(trimmed);
            } else {
                _ = result.text.appendSlice(trimmed);
            }
        }
        return result;
    }
}
fn idbKeyCompare(a_num: bool, a_val: f64, a_str: []const u8, b_num: bool, b_val: f64, b_str: []const u8) c_int {
    if (a_num and !b_num) return -1;
    if (!a_num and b_num) return 1;
    if (a_num and b_num) {
        if (a_val < b_val) return -1;
        if (a_val > b_val) return 1;
        return 0;
    }
    const n = @min(a_str.len, b_str.len);
    if (n > 0) {
        const cmp = c.memcmp(a_str.ptr, b_str.ptr, n);
        if (cmp < 0) return -1;
        if (cmp > 0) return 1;
    }
    if (a_str.len < b_str.len) return -1;
    if (a_str.len > b_str.len) return 1;
    return 0;
}
fn idbRecordLess(_: void, a: IdbRecord, b: IdbRecord) bool {
    return idbKeyCompare(a.key_is_number, a.key_number, sl(a.key), b.key_is_number, b.key_number, sl(b.key)) < 0;
}
fn idbSortRecords(s: *IdbStore) void {
    stableSort(IdbRecord, s.records.slice(), void, {}, idbRecordLess);
}
fn idbCheckUniqueIndexes(s: *IdbStore, value_json: []const u8, replacing_key: ?[]const u8) bool {
    for (s.indexes.slice()) |idx| {
        if (!idx.unique) continue;
        var field = jsonExtractField(value_json, sl(idx.key_path));
        defer field.text.deinit();
        if (!field.found) continue;
        for (s.records.slice()) |r| {
            if (replacing_key) |rk| {
                if (eq(sl(r.key), rk)) continue;
            }
            var other = jsonExtractField(sl(r.value), sl(idx.key_path));
            defer other.text.deinit();
            if (!other.found) continue;
            if (field.is_number and other.is_number) {
                if (field.number == other.number) return false;
            } else if (eq(field.text.slice(), other.text.slice())) return false;
        }
    }
    return true;
}
fn idbPutInternal(mgr: ?*IdbManager, db: *IdbDatabase, store_name: []const u8, key_in: ?CZ, value_json: []const u8, add_only: bool, out_key: ?*?Z) c_int {
    const s = idbFindStore(db, store_name) orelse return abi.ERR_NOT_FOUND;
    if (value_json.len == 0) return abi.ERR_INVALID;
    if (s.key_path != null and key_in != null) return abi.ERR_INVALID;
    var key_buf = Bytes{};
    defer key_buf.deinit();
    var key_is_number = false;
    var key_number: f64 = 0;
    if (s.key_path) |kp| {
        var field = jsonExtractField(value_json, sl(kp));
        defer field.text.deinit();
        if (field.found) {
            if (!key_buf.appendSlice(field.text.slice())) return abi.ERR_OOM;
            key_is_number = field.is_number;
            key_number = field.number;
        } else if (s.auto_increment) {
            key_is_number = true;
            key_number = @floatFromInt(s.next_key);
            if (!appendI64(&key_buf, s.next_key)) return abi.ERR_OOM;
            s.next_key += 1;
        } else return abi.ERR_INVALID;
    } else if (key_in) |k| {
        if (!key_buf.appendSlice(sl(k))) return abi.ERR_OOM;
        const parsed = parseI64(sl(k));
        if (parsed != null and sl(k).len > 0 and (sl(k)[0] == '-' or (sl(k)[0] >= '0' and sl(k)[0] <= '9'))) {
            var all_num = true;
            for (sl(k)) |ch| {
                if (!((ch >= '0' and ch <= '9') or ch == '-' or ch == '.' or ch == 'e' or ch == 'E' or ch == '+')) all_num = false;
            }
            if (all_num) {
                const kz = dupZ(sl(k)) orelse return abi.ERR_OOM;
                defer freeZ(kz);
                key_number = c.strtod(kz, null);
                key_is_number = true;
            }
        }
    } else if (s.auto_increment) {
        key_is_number = true;
        key_number = @floatFromInt(s.next_key);
        if (!appendI64(&key_buf, s.next_key)) return abi.ERR_OOM;
        s.next_key += 1;
    } else return abi.ERR_INVALID;
    if (key_is_number and key_number >= @as(f64, @floatFromInt(s.next_key))) {
        s.next_key = @as(i64, @intFromFloat(key_number)) + 1;
    }
    var existing: ?usize = null;
    for (s.records.slice(), 0..) |r, i| {
        if (eq(sl(r.key), key_buf.slice()) and r.key_is_number == key_is_number) existing = i;
    }
    if (add_only and existing != null) return abi.ERR_INVALID;
    if (!idbCheckUniqueIndexes(s, value_json, key_buf.slice())) return abi.ERR_INVALID;
    if (existing) |i| {
        const nv = dupZ(value_json) orelse return abi.ERR_OOM;
        freeZ(s.records.slice()[i].value);
        s.records.items.?[i].value = nv;
    } else {
        var rec = IdbRecord{
            .key = dupZ(key_buf.slice()) orelse return abi.ERR_OOM,
            .key_is_number = key_is_number,
            .key_number = key_number,
            .value = dupZ(value_json) orelse return abi.ERR_OOM,
        };
        if (!s.records.append(rec)) {
            freeIdbRecord(&rec);
            return abi.ERR_OOM;
        }
        idbSortRecords(s);
    }
    if (out_key) |ok| {
        ok.* = dupZ(key_buf.slice()) orelse return abi.ERR_OOM;
    }
    if (mgr) |m| return idbSave(m);
    return abi.OK;
}
export fn if_wa_idb_put(mgr: ?*IdbManager, db: ?*IdbDatabase, store_name: ?CZ, key: ?CZ, value_json: ?CZ, out_key: *?Z) callconv(.c) c_int {
    out_key.* = null;
    const d = db orelse return abi.ERR_INVALID;
    return idbPutInternal(mgr, d, sl(store_name), key, sl(value_json), false, out_key);
}
export fn if_wa_idb_add(mgr: ?*IdbManager, db: ?*IdbDatabase, store_name: ?CZ, key: ?CZ, value_json: ?CZ, out_key: *?Z) callconv(.c) c_int {
    out_key.* = null;
    const d = db orelse return abi.ERR_INVALID;
    return idbPutInternal(mgr, d, sl(store_name), key, sl(value_json), true, out_key);
}
export fn if_wa_idb_get(db: ?*IdbDatabase, store_name: ?CZ, key: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const d = db orelse return abi.ERR_INVALID;
    const s = idbFindStore(d, sl(store_name)) orelse return abi.ERR_NOT_FOUND;
    for (s.records.slice()) |r| {
        if (eq(sl(r.key), sl(key))) return setOutZ(out, sl(r.value));
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_idb_delete(mgr: ?*IdbManager, db: ?*IdbDatabase, store_name: ?CZ, key: ?CZ) callconv(.c) c_int {
    const d = db orelse return abi.ERR_INVALID;
    const s = idbFindStore(d, sl(store_name)) orelse return abi.ERR_NOT_FOUND;
    var i: usize = 0;
    while (i < s.records.len) {
        if (eq(sl(s.records.slice()[i].key), sl(key))) {
            var r = s.records.slice()[i];
            freeIdbRecord(&r);
            s.records.removeAt(i);
        } else i += 1;
    }
    if (mgr) |m| return idbSave(m);
    return abi.OK;
}
export fn if_wa_idb_clear(mgr: ?*IdbManager, db: ?*IdbDatabase, store_name: ?CZ) callconv(.c) c_int {
    const d = db orelse return abi.ERR_INVALID;
    const s = idbFindStore(d, sl(store_name)) orelse return abi.ERR_NOT_FOUND;
    for (s.records.slice()) |*r| freeIdbRecord(r);
    s.records.clear();
    if (mgr) |m| return idbSave(m);
    return abi.OK;
}
export fn if_wa_idb_count(db: ?*IdbDatabase, store_name: ?CZ) callconv(.c) i64 {
    const d = db orelse return -1;
    const s = idbFindStore(d, sl(store_name)) orelse return -1;
    return @intCast(s.records.len);
}
fn idbInRange(r: *const IdbRecord, lower: ?CZ, lower_open: bool, upper: ?CZ, upper_open: bool) bool {
    if (lower) |lo| {
        const lo_num = parseI64(sl(lo));
        const cmp = idbKeyCompare(r.key_is_number, r.key_number, sl(r.key), lo_num != null and r.key_is_number, if (lo_num) |n| @floatFromInt(n) else 0, sl(lo));
        if (cmp < 0) return false;
        if (cmp == 0 and lower_open) return false;
    }
    if (upper) |hi| {
        const hi_num = parseI64(sl(hi));
        const cmp = idbKeyCompare(r.key_is_number, r.key_number, sl(r.key), hi_num != null and r.key_is_number, if (hi_num) |n| @floatFromInt(n) else 0, sl(hi));
        if (cmp > 0) return false;
        if (cmp == 0 and upper_open) return false;
    }
    return true;
}
export fn if_wa_idb_get_all(db: ?*IdbDatabase, store_name: ?CZ, lower: ?CZ, lower_open: bool, upper: ?CZ, upper_open: bool, limit: usize, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const d = db orelse return abi.ERR_INVALID;
    const s = idbFindStore(d, sl(store_name)) orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var emitted: usize = 0;
    for (s.records.slice()) |*r| {
        if (!idbInRange(r, lower, lower_open, upper, upper_open)) continue;
        if (limit != 0 and emitted >= limit) break;
        if (emitted > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice(sl(r.value))) return abi.ERR_OOM;
        emitted += 1;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_idb_get_all_keys(db: ?*IdbDatabase, store_name: ?CZ, lower: ?CZ, lower_open: bool, upper: ?CZ, upper_open: bool, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const d = db orelse return abi.ERR_INVALID;
    const s = idbFindStore(d, sl(store_name)) orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    var first = true;
    for (s.records.slice()) |*r| {
        if (!idbInRange(r, lower, lower_open, upper, upper_open)) continue;
        if (!first) {
            if (!buf.append('\n')) return abi.ERR_OOM;
        }
        first = false;
        if (!buf.appendSlice(sl(r.key))) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_idb_index_get(db: ?*IdbDatabase, store_name: ?CZ, index_name: ?CZ, index_value: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const d = db orelse return abi.ERR_INVALID;
    const s = idbFindStore(d, sl(store_name)) orelse return abi.ERR_NOT_FOUND;
    var idx: ?*IdbIndex = null;
    for (s.indexes.slice()) |*candidate| {
        if (eq(sl(candidate.name), sl(index_name))) idx = candidate;
    }
    const index = idx orelse return abi.ERR_NOT_FOUND;
    for (s.records.slice()) |r| {
        var field = jsonExtractField(sl(r.value), sl(index.key_path));
        defer field.text.deinit();
        if (field.found and eq(field.text.slice(), sl(index_value))) return setOutZ(out, sl(r.value));
        if (index.multi_entry and field.found) {
            var arr = Bytes{};
            defer arr.deinit();
            _ = arr.appendSlice(field.text.slice());
            if (indexOf(arr.slice(), sl(index_value)) != null) return setOutZ(out, sl(r.value));
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_idb_index_get_all(db: ?*IdbDatabase, store_name: ?CZ, index_name: ?CZ, index_value: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const d = db orelse return abi.ERR_INVALID;
    const s = idbFindStore(d, sl(store_name)) orelse return abi.ERR_NOT_FOUND;
    var idx: ?*IdbIndex = null;
    for (s.indexes.slice()) |*candidate| {
        if (eq(sl(candidate.name), sl(index_name))) idx = candidate;
    }
    const index = idx orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var emitted: usize = 0;
    for (s.records.slice()) |r| {
        var field = jsonExtractField(sl(r.value), sl(index.key_path));
        defer field.text.deinit();
        if (!field.found) continue;
        var hit = eq(field.text.slice(), sl(index_value));
        if (!hit and index.multi_entry and indexOf(field.text.slice(), sl(index_value)) != null) hit = true;
        if (!hit) continue;
        if (emitted > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice(sl(r.value))) return abi.ERR_OOM;
        emitted += 1;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_idb_transaction_begin(db: ?*IdbDatabase, store_names_csv: ?CZ, mode: c_int) callconv(.c) ?*IdbTransaction {
    const d = db orelse return null;
    if (mode != 0 and mode != 1) return null;
    if (trim(sl(store_names_csv)).len == 0) return null;
    const tx = abi.create(IdbTransaction) orelse return null;
    tx.db = d;
    tx.mode = mode;
    tx.active = true;
    const csv = sl(store_names_csv);
    var start: usize = 0;
    while (start <= csv.len) {
        var end = start;
        while (end < csv.len and csv[end] != ',') end += 1;
        const name = trim(csv[start..end]);
        if (name.len > 0) {
            const store = idbFindStore(d, name) orelse {
                if_wa_idb_transaction_destroy(tx);
                return null;
            };
            const nz = dupZ(name) orelse {
                if_wa_idb_transaction_destroy(tx);
                return null;
            };
            if (!tx.store_names.append(nz)) {
                freeZ(nz);
                if_wa_idb_transaction_destroy(tx);
                return null;
            }
            const snapshot = cloneIdbStore(store) orelse {
                if_wa_idb_transaction_destroy(tx);
                return null;
            };
            if (!tx.snapshots.append(snapshot)) {
                freeIdbStore(snapshot);
                if_wa_idb_transaction_destroy(tx);
                return null;
            }
        }
        if (end >= csv.len) break;
        start = end + 1;
    }
    return tx;
}
export fn if_wa_idb_transaction_destroy(tx: ?*IdbTransaction) callconv(.c) void {
    const v = tx orelse return;
    for (v.store_names.slice()) |n| freeZ(n);
    v.store_names.deinit();
    for (v.snapshots.slice()) |s| freeIdbStore(s);
    v.snapshots.deinit();
    c.free(@ptrCast(v));
}
export fn if_wa_idb_transaction_active(tx: ?*IdbTransaction) callconv(.c) bool {
    const v = tx orelse return false;
    txExpireIfIdle(v);
    return v.active;
}
export fn if_wa_idb_transaction_set_idle_timeout(tx: ?*IdbTransaction, timeout_ms: i64) callconv(.c) c_int {
    const v = tx orelse return abi.ERR_INVALID;
    if (!v.active) return abi.ERR_INVALID;
    v.idle_deadline_ms = if (timeout_ms <= 0) 0 else nowMs() + timeout_ms;
    return abi.OK;
}
fn txExpireIfIdle(tx: *IdbTransaction) void {
    if (tx.active and tx.idle_deadline_ms > 0 and nowMs() >= tx.idle_deadline_ms) tx.active = false;
}
fn txAllows(tx: *IdbTransaction, store_name: []const u8, write: bool) bool {
    txExpireIfIdle(tx);
    if (!tx.active) return false;
    if (write and tx.mode != 1) return false;
    for (tx.store_names.slice()) |n| {
        if (eq(sl(n), store_name)) return true;
    }
    return false;
}
export fn if_wa_idb_tx_put(tx: ?*IdbTransaction, store_name: ?CZ, key: ?CZ, value_json: ?CZ, out_key: *?Z) callconv(.c) c_int {
    out_key.* = null;
    const v = tx orelse return abi.ERR_INVALID;
    if (!txAllows(v, sl(store_name), true)) return abi.ERR_INVALID;
    return idbPutInternal(null, v.db, sl(store_name), key, sl(value_json), false, out_key);
}
export fn if_wa_idb_tx_get(tx: ?*IdbTransaction, store_name: ?CZ, key: ?CZ, out: *?Z) callconv(.c) c_int {
    const v = tx orelse return abi.ERR_INVALID;
    if (!txAllows(v, sl(store_name), false)) return abi.ERR_INVALID;
    return if_wa_idb_get(v.db, store_name, key, out);
}
export fn if_wa_idb_tx_delete(tx: ?*IdbTransaction, store_name: ?CZ, key: ?CZ) callconv(.c) c_int {
    const v = tx orelse return abi.ERR_INVALID;
    if (!txAllows(v, sl(store_name), true)) return abi.ERR_INVALID;
    return if_wa_idb_delete(null, v.db, store_name, key);
}
export fn if_wa_idb_transaction_commit(mgr: ?*IdbManager, tx: ?*IdbTransaction) callconv(.c) c_int {
    const v = tx orelse return abi.ERR_INVALID;
    if (!v.active) return abi.ERR_INVALID;
    v.active = false;
    if (mgr) |m| return idbSave(m);
    return abi.OK;
}
export fn if_wa_idb_transaction_abort(tx: ?*IdbTransaction) callconv(.c) c_int {
    const v = tx orelse return abi.ERR_INVALID;
    if (!v.active) return abi.ERR_INVALID;
    v.active = false;
    for (v.store_names.slice(), 0..) |name, i| {
        const snapshot = v.snapshots.slice()[i];
        for (v.db.stores.slice(), 0..) |store, j| {
            if (eq(sl(store.name), sl(name))) {
                const restored = cloneIdbStore(snapshot) orelse return abi.ERR_OOM;
                freeIdbStore(store);
                v.db.stores.items.?[j] = restored;
            }
        }
    }
    return abi.OK;
}

fn waJsonString(out: *Bytes, text: []const u8) bool {
    if (!out.append('"')) return false;
    for (text) |ch| {
        if (ch == '"' or ch == '\\') {
            if (!out.append('\\')) return false;
            if (!out.append(ch)) return false;
        } else if (ch < 0x20) {
            if (!out.appendSlice("\\u00")) return false;
            const hex = "0123456789abcdef";
            if (!out.append(hex[ch >> 4])) return false;
            if (!out.append(hex[ch & 15])) return false;
        } else if (!out.append(ch)) return false;
    }
    return out.append('"');
}
pub const IdbCursor = struct {
    db: *IdbDatabase,
    store_name: Z,
    index_name: ?Z = null,
    direction: c_int = 0,
    lower: ?Z = null,
    lower_open: bool = false,
    upper: ?Z = null,
    upper_open: bool = false,
    position: ?Z = null,
    position_is_number: bool = false,
    position_number: f64 = 0,
    started: bool = false,
    exhausted: bool = false,
    current_key: ?Z = null,
    current_primary_key: ?Z = null,
    current_value: ?Z = null,
};
fn idbKeyInRange(key_is_number: bool, key_number: f64, key: []const u8, lower: ?[]const u8, lower_open: bool, upper: ?[]const u8, upper_open: bool) bool {
    if (lower) |lo| {
        const lo_num = parseI64(lo);
        const cmp = idbKeyCompare(key_is_number, key_number, key, lo_num != null, if (lo_num) |n| @floatFromInt(n) else 0, lo);
        if (cmp < 0) return false;
        if (lower_open and cmp == 0) return false;
    }
    if (upper) |hi| {
        const hi_num = parseI64(hi);
        const cmp = idbKeyCompare(key_is_number, key_number, key, hi_num != null, if (hi_num) |n| @floatFromInt(n) else 0, hi);
        if (cmp > 0) return false;
        if (upper_open and cmp == 0) return false;
    }
    return true;
}
const CursorCandidate = struct {
    sort_key: []const u8,
    sort_is_number: bool,
    sort_number: f64,
    primary_key: []const u8,
    value: []const u8,
};
fn cursorAdvanceInternal(cursor: *IdbCursor, steps: usize, seek_key: ?[]const u8) c_int {
    if (cursor.exhausted) return abi.ERR_NOT_FOUND;
    const store = idbFindStore(cursor.db, sl(cursor.store_name)) orelse return abi.ERR_NOT_FOUND;
    idbSortRecords(store);
    var remaining = steps;
    while (true) {
        var best: ?CursorCandidate = null;
        for (store.records.slice()) |r| {
            const sort_key: []const u8 = sl(r.key);
            var sort_is_number = r.key_is_number;
            var sort_number = r.key_number;
            if (cursor.index_name) |index_name| {
                var index_found = false;
                for (store.indexes.slice()) |idx| {
                    if (eq(sl(idx.name), sl(index_name))) {
                        index_found = true;
                        var field = jsonExtractField(sl(r.value), sl(idx.key_path));
                        defer field.text.deinit();
                        if (!field.found) continue;
                        if (field.is_number) {
                            sort_is_number = true;
                            sort_number = field.number;
                        }
                        if (!cursorSeekMatches(cursor, field.text.slice(), field.is_number, field.number, seek_key)) continue;
                        const candidate = CursorCandidate{ .sort_key = field.text.slice(), .sort_is_number = sort_is_number, .sort_number = sort_number, .primary_key = sl(r.key), .value = sl(r.value) };
                        if (cursorBetter(cursor, candidate, best)) best = cursorDupCandidate(candidate) orelse return abi.ERR_OOM;
                    }
                }
                if (!index_found) return abi.ERR_NOT_FOUND;
                continue;
            }
            if (!cursorSeekMatches(cursor, sort_key, sort_is_number, sort_number, seek_key)) continue;
            const candidate = CursorCandidate{ .sort_key = sort_key, .sort_is_number = sort_is_number, .sort_number = sort_number, .primary_key = sl(r.key), .value = sl(r.value) };
            if (cursorBetter(cursor, candidate, best)) best = candidate;
        }
        const chosen = best orelse {
            cursor.exhausted = true;
            freeZ(cursor.current_key);
            cursor.current_key = null;
            freeZ(cursor.current_primary_key);
            cursor.current_primary_key = null;
            freeZ(cursor.current_value);
            cursor.current_value = null;
            return abi.ERR_NOT_FOUND;
        };
        freeZ(cursor.position);
        cursor.position = dupZ(chosen.sort_key) orelse return abi.ERR_OOM;
        cursor.position_is_number = chosen.sort_is_number;
        cursor.position_number = chosen.sort_number;
        cursor.started = true;
        freeZ(cursor.current_key);
        cursor.current_key = dupZ(chosen.sort_key) orelse return abi.ERR_OOM;
        freeZ(cursor.current_primary_key);
        cursor.current_primary_key = dupZ(chosen.primary_key) orelse return abi.ERR_OOM;
        freeZ(cursor.current_value);
        cursor.current_value = dupZ(chosen.value) orelse return abi.ERR_OOM;
        if (remaining <= 1) return abi.OK;
        remaining -= 1;
    }
}
var cursor_dup_storage: [3]?Z = .{ null, null, null };
fn cursorDupCandidate(candidate: CursorCandidate) ?CursorCandidate {
    for (&cursor_dup_storage) |*slot| {
        freeZ(slot.*);
        slot.* = null;
    }
    cursor_dup_storage[0] = dupZ(candidate.sort_key) orelse return null;
    cursor_dup_storage[1] = dupZ(candidate.primary_key) orelse return null;
    cursor_dup_storage[2] = dupZ(candidate.value) orelse return null;
    return .{
        .sort_key = sl(cursor_dup_storage[0]),
        .sort_is_number = candidate.sort_is_number,
        .sort_number = candidate.sort_number,
        .primary_key = sl(cursor_dup_storage[1]),
        .value = sl(cursor_dup_storage[2]),
    };
}
fn cursorSeekMatches(cursor: *IdbCursor, key: []const u8, key_is_number: bool, key_number: f64, seek_key: ?[]const u8) bool {
    const lower: ?[]const u8 = if (cursor.lower) |l| sl(l) else null;
    const upper: ?[]const u8 = if (cursor.upper) |u| sl(u) else null;
    if (!idbKeyInRange(key_is_number, key_number, key, lower, cursor.lower_open, upper, cursor.upper_open)) return false;
    const reverse = cursor.direction == 1 or cursor.direction == 3;
    if (seek_key) |seek| {
        const seek_num = parseI64(seek);
        const cmp = idbKeyCompare(key_is_number, key_number, key, seek_num != null, if (seek_num) |n| @floatFromInt(n) else 0, seek);
        if (reverse) {
            if (cmp > 0) return false;
        } else if (cmp < 0) return false;
    }
    if (cursor.started) {
        const pos: []const u8 = if (cursor.position) |p| sl(p) else "";
        const cmp = idbKeyCompare(key_is_number, key_number, key, cursor.position_is_number, cursor.position_number, pos);
        const unique = cursor.direction == 2 or cursor.direction == 3;
        if (reverse) {
            if (cmp > 0) return false;
            if (cmp == 0 and unique) return false;
            if (cmp == 0 and seek_key == null) {
                const primary_cmp = idbKeyCompare(false, 0, key, false, 0, pos);
                _ = primary_cmp;
                return false;
            }
        } else {
            if (cmp < 0) return false;
            if (cmp == 0) return false;
        }
    }
    return true;
}
fn cursorBetter(cursor: *IdbCursor, candidate: CursorCandidate, best: ?CursorCandidate) bool {
    const current = best orelse return true;
    const cmp = idbKeyCompare(candidate.sort_is_number, candidate.sort_number, candidate.sort_key, current.sort_is_number, current.sort_number, current.sort_key);
    const reverse = cursor.direction == 1 or cursor.direction == 3;
    if (reverse) return cmp > 0;
    return cmp < 0;
}
export fn if_wa_idb_open_cursor(db: ?*IdbDatabase, store_name: ?CZ, index_name: ?CZ, lower: ?CZ, lower_open: bool, upper: ?CZ, upper_open: bool, direction: c_int) callconv(.c) ?*IdbCursor {
    const d = db orelse return null;
    if (direction < 0 or direction > 3) return null;
    const cursor_store = idbFindStore(d, sl(store_name)) orelse return null;
    if (index_name) |idx_name| {
        var index_found = false;
        for (cursor_store.indexes.slice()) |idx| {
            if (eq(sl(idx.name), sl(idx_name))) index_found = true;
        }
        if (!index_found) return null;
    }
    const cursor = abi.create(IdbCursor) orelse return null;
    cursor.db = d;
    cursor.store_name = dupZ(sl(store_name)) orelse {
        c.free(@ptrCast(cursor));
        return null;
    };
    if (index_name) |name| cursor.index_name = dupZ(sl(name));
    if (lower) |l| cursor.lower = dupZ(sl(l));
    if (upper) |u| cursor.upper = dupZ(sl(u));
    cursor.lower_open = lower_open;
    cursor.upper_open = upper_open;
    cursor.direction = direction;
    _ = cursorAdvanceInternal(cursor, 1, null);
    return cursor;
}
export fn if_wa_idb_cursor_destroy(cursor: ?*IdbCursor) callconv(.c) void {
    const v = cursor orelse return;
    freeZ(v.store_name);
    freeZ(v.index_name);
    freeZ(v.lower);
    freeZ(v.upper);
    freeZ(v.position);
    freeZ(v.current_key);
    freeZ(v.current_primary_key);
    freeZ(v.current_value);
    c.free(@ptrCast(v));
}
export fn if_wa_idb_cursor_valid(cursor: ?*const IdbCursor) callconv(.c) bool {
    const v = cursor orelse return false;
    return !v.exhausted and v.current_key != null;
}
export fn if_wa_idb_cursor_key(cursor: ?*const IdbCursor, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = cursor orelse return abi.ERR_INVALID;
    if (!if_wa_idb_cursor_valid(cursor)) return abi.ERR_NOT_FOUND;
    return setOutZ(out, sl(v.current_key));
}
export fn if_wa_idb_cursor_primary_key(cursor: ?*const IdbCursor, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = cursor orelse return abi.ERR_INVALID;
    if (!if_wa_idb_cursor_valid(cursor)) return abi.ERR_NOT_FOUND;
    return setOutZ(out, sl(v.current_primary_key));
}
export fn if_wa_idb_cursor_value(cursor: ?*const IdbCursor, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = cursor orelse return abi.ERR_INVALID;
    if (!if_wa_idb_cursor_valid(cursor)) return abi.ERR_NOT_FOUND;
    return setOutZ(out, sl(v.current_value));
}
export fn if_wa_idb_cursor_continue(cursor: ?*IdbCursor, seek_key: ?CZ) callconv(.c) c_int {
    const v = cursor orelse return abi.ERR_INVALID;
    if (seek_key) |seek| {
        v.started = false;
        return cursorAdvanceInternal(v, 1, sl(seek));
    }
    return cursorAdvanceInternal(v, 1, null);
}
export fn if_wa_idb_cursor_advance(cursor: ?*IdbCursor, count: usize) callconv(.c) c_int {
    const v = cursor orelse return abi.ERR_INVALID;
    if (count == 0) return abi.ERR_INVALID;
    return cursorAdvanceInternal(v, count, null);
}
export fn if_wa_idb_cursor_update(mgr: ?*IdbManager, cursor: ?*IdbCursor, value_json: ?CZ, out_key: *?Z) callconv(.c) c_int {
    out_key.* = null;
    const v = cursor orelse return abi.ERR_INVALID;
    if (!if_wa_idb_cursor_valid(cursor)) return abi.ERR_INVALID;
    const primary: CZ = v.current_primary_key orelse return abi.ERR_INVALID;
    const cursor_store = idbFindStore(v.db, sl(v.store_name)) orelse return abi.ERR_NOT_FOUND;
    const put_key: ?CZ = if (cursor_store.key_path != null) null else primary;
    const rc = idbPutInternal(mgr, v.db, sl(v.store_name), put_key, sl(value_json), false, out_key);
    if (rc == abi.OK) {
        freeZ(v.current_value);
        v.current_value = dupZ(sl(value_json));
    }
    return rc;
}
export fn if_wa_idb_cursor_delete(mgr: ?*IdbManager, cursor: ?*IdbCursor) callconv(.c) c_int {
    const v = cursor orelse return abi.ERR_INVALID;
    if (!if_wa_idb_cursor_valid(cursor)) return abi.ERR_INVALID;
    const primary: CZ = v.current_primary_key orelse return abi.ERR_INVALID;
    return if_wa_idb_delete(mgr, v.db, v.store_name, primary);
}
export fn if_wa_idb_databases(mgr: ?*IdbManager, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const m = mgr orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    for (m.databases.slice(), 0..) |db, i| {
        if (i > 0 and !buf.append(',')) return abi.ERR_OOM;
        if (!buf.appendSlice("{\"name\":")) return abi.ERR_OOM;
        if (!waJsonString(&buf, sl(db.name))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"version\":")) return abi.ERR_OOM;
        if (!appendI64(&buf, @intCast(db.version))) return abi.ERR_OOM;
        if (!buf.append('}')) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_idb_key_compare(a: ?CZ, b: ?CZ) callconv(.c) c_int {
    const a_text = sl(a);
    const b_text = sl(b);
    const a_num = parseI64(a_text);
    const b_num = parseI64(b_text);
    return idbKeyCompare(a_num != null, if (a_num) |n| @floatFromInt(n) else 0, a_text, b_num != null, if (b_num) |n| @floatFromInt(n) else 0, b_text);
}

fn idbConnectionCountFor(mgr: *IdbManager, name: []const u8, except_id: u64) usize {
    var count: usize = 0;
    for (mgr.connections.slice()) |conn| {
        if (conn.id != except_id and eq(sl(conn.name), name)) count += 1;
    }
    return count;
}
export fn if_wa_idb_connection_register(mgr: ?*IdbManager, name: ?CZ, version: u64, out_id: *u64) callconv(.c) c_int {
    out_id.* = 0;
    const v = mgr orelse return abi.ERR_INVALID;
    if (sl(name).len == 0) return abi.ERR_INVALID;
    if (v.next_connection_id == 0) v.next_connection_id = 1;
    const id = v.next_connection_id;
    v.next_connection_id += 1;
    const conn = IdbConnection{ .id = id, .name = dupZ(sl(name)) orelse return abi.ERR_OOM, .version = version };
    if (!v.connections.append(conn)) {
        freeZ(conn.name);
        return abi.ERR_OOM;
    }
    out_id.* = id;
    return abi.OK;
}
export fn if_wa_idb_connection_unregister(mgr: ?*IdbManager, id: u64) callconv(.c) c_int {
    const v = mgr orelse return abi.ERR_INVALID;
    for (v.connections.slice(), 0..) |conn, i| {
        if (conn.id == id) {
            freeZ(conn.name);
            v.connections.removeAt(i);
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_idb_connection_count(mgr: ?*const IdbManager, name: ?CZ) callconv(.c) usize {
    const v = mgr orelse return 0;
    var count: usize = 0;
    for (v.connections.slice()) |conn| {
        if (eq(sl(conn.name), sl(name))) count += 1;
    }
    return count;
}
export fn if_wa_idb_open_ex(mgr: ?*IdbManager, name: ?CZ, version: u64, out_state: *c_int, out_old_version: *u64) callconv(.c) ?*IdbDatabase {
    out_state.* = 0;
    out_old_version.* = 0;
    const v = mgr orelse return null;
    if (sl(name).len == 0) return null;
    if (idbFindDb(v, sl(name))) |db| {
        out_old_version.* = db.version;
        if (version != 0 and version < db.version) {
            out_state.* = 3;
            return null;
        }
        if (version > db.version) {
            if (idbConnectionCountFor(v, sl(name), 0) > 0) {
                out_state.* = 2;
                return null;
            }
            db.version = version;
            out_state.* = 1;
            _ = idbSave(v);
        }
        return db;
    }
    var upgraded = false;
    const db = if_wa_idb_open(mgr, name, version, &upgraded);
    if (db != null) out_state.* = 1;
    return db;
}
export fn if_wa_idb_delete_ex(mgr: ?*IdbManager, name: ?CZ, out_state: *c_int) callconv(.c) c_int {
    out_state.* = 0;
    const v = mgr orelse return abi.ERR_INVALID;
    if (idbFindDb(v, sl(name)) == null) {
        out_state.* = 1;
        return abi.OK;
    }
    if (idbConnectionCountFor(v, sl(name), 0) > 0) {
        out_state.* = 2;
        return abi.ERR_INVALID;
    }
    return if_wa_idb_delete_database(mgr, name);
}
fn boolJsonStr(b: bool) CZ { return if (b) "true" else "false"; }
fn idbJsonRawOrString(out: *Bytes, text: []const u8) bool {
    const t = trim(text);
    if (t.len > 0 and (t[0] == '{' or t[0] == '[' or t[0] == '"' or t[0] == '-' or (t[0] >= '0' and t[0] <= '9') or eq(t, "true") or eq(t, "false") or eq(t, "null"))) {
        var pos: usize = 0;
        if (jsonSkipValue(t, &pos) and trim(t[pos..]).len == 0) return out.appendSlice(t);
    }
    return waJsonString(out, text);
}
export fn if_wa_idb_snapshot_export(mgr: ?*IdbManager, name: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = mgr orelse return abi.ERR_INVALID;
    const db = idbFindDb(v, sl(name)) orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("{\"name\":")) return abi.ERR_OOM;
    if (!waJsonString(&buf, sl(db.name))) return abi.ERR_OOM;
    var tmp: [64]u8 = undefined;
    var written = c.snprintf(&tmp, tmp.len, ",\"version\":%llu,\"stores\":[", db.version);
    if (written < 0 or !buf.appendSlice(tmp[0..@intCast(written)])) return abi.ERR_OOM;
    for (db.stores.slice(), 0..) |store, si| {
        if (si > 0 and !buf.append(',')) return abi.ERR_OOM;
        if (!buf.appendSlice("{\"name\":")) return abi.ERR_OOM;
        if (!waJsonString(&buf, sl(store.name))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"keyPath\":")) return abi.ERR_OOM;
        if (store.key_path) |kp| {
            if (!idbJsonRawOrString(&buf, sl(kp))) return abi.ERR_OOM;
        } else if (!buf.appendSlice("null")) return abi.ERR_OOM;
        written = c.snprintf(&tmp, tmp.len, ",\"autoIncrement\":%s,\"next\":%lld,\"indexes\":[", boolJsonStr(store.auto_increment), store.next_key);
        if (written < 0 or !buf.appendSlice(tmp[0..@intCast(written)])) return abi.ERR_OOM;
        for (store.indexes.slice(), 0..) |idx, ii| {
            if (ii > 0 and !buf.append(',')) return abi.ERR_OOM;
            if (!buf.appendSlice("{\"name\":")) return abi.ERR_OOM;
            if (!waJsonString(&buf, sl(idx.name))) return abi.ERR_OOM;
            if (!buf.appendSlice(",\"keyPath\":")) return abi.ERR_OOM;
            if (!idbJsonRawOrString(&buf, sl(idx.key_path))) return abi.ERR_OOM;
            written = c.snprintf(&tmp, tmp.len, ",\"unique\":%s,\"multiEntry\":%s}", boolJsonStr(idx.unique), boolJsonStr(idx.multi_entry));
            if (written < 0 or !buf.appendSlice(tmp[0..@intCast(written)])) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("],\"records\":[")) return abi.ERR_OOM;
        for (store.records.slice(), 0..) |rec, ri| {
            if (ri > 0 and !buf.append(',')) return abi.ERR_OOM;
            if (!buf.appendSlice("{\"key\":")) return abi.ERR_OOM;
            if (rec.key_is_number) {
                written = c.snprintf(&tmp, tmp.len, "%.17g", rec.key_number);
                if (written < 0 or !buf.appendSlice(tmp[0..@intCast(written)])) return abi.ERR_OOM;
            } else if (!idbJsonRawOrString(&buf, sl(rec.key))) return abi.ERR_OOM;
            if (!buf.appendSlice(",\"value\":")) return abi.ERR_OOM;
            if (!idbJsonRawOrString(&buf, sl(rec.value))) return abi.ERR_OOM;
            if (!buf.append('}')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("]}")) return abi.ERR_OOM;
    }
    if (!buf.appendSlice("]}")) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn jsonArrayItems(s: []const u8, out: *Vec([]const u8)) bool {
    var pos: usize = 0;
    jsonSkipWs(s, &pos);
    if (pos >= s.len or s[pos] != '[') return false;
    pos += 1;
    jsonSkipWs(s, &pos);
    if (pos < s.len and s[pos] == ']') return true;
    while (pos < s.len) {
        jsonSkipWs(s, &pos);
        const start = pos;
        if (!jsonSkipValue(s, &pos)) return false;
        if (!out.append(s[start..pos])) return false;
        jsonSkipWs(s, &pos);
        if (pos < s.len and s[pos] == ',') {
            pos += 1;
            continue;
        }
        if (pos < s.len and s[pos] == ']') return true;
        return false;
    }
    return false;
}
fn jsonFieldRaw(json: []const u8, field: []const u8) ?[]const u8 {
    var pos: usize = 0;
    jsonSkipWs(json, &pos);
    if (pos >= json.len or json[pos] != '{') return null;
    pos += 1;
    while (pos < json.len) {
        jsonSkipWs(json, &pos);
        if (pos < json.len and json[pos] == '}') return null;
        var key = Bytes{};
        defer key.deinit();
        if (!jsonParseString(json, &pos, &key)) return null;
        jsonSkipWs(json, &pos);
        if (pos >= json.len or json[pos] != ':') return null;
        pos += 1;
        jsonSkipWs(json, &pos);
        const start = pos;
        if (!jsonSkipValue(json, &pos)) return null;
        if (eq(key.slice(), field)) return json[start..pos];
        jsonSkipWs(json, &pos);
        if (pos < json.len and json[pos] == ',') {
            pos += 1;
            continue;
        }
        return null;
    }
    return null;
}
fn jsonRawString(raw: []const u8, out: *Bytes) bool {
    var pos: usize = 0;
    return jsonParseString(trim(raw), &pos, out);
}
fn jsonRawBool(raw: ?[]const u8) bool {
    const r = raw orelse return false;
    return eq(trim(r), "true");
}
fn jsonRawU64(raw: ?[]const u8, fallback: u64) u64 {
    const r = raw orelse return fallback;
    const z = dupZ(trim(r)) orelse return fallback;
    defer freeZ(z);
    return @intFromFloat(@max(c.strtod(z, null), 0));
}
export fn if_wa_idb_snapshot_import(mgr: ?*IdbManager, json: ?CZ) callconv(.c) c_int {
    const v = mgr orelse return abi.ERR_INVALID;
    const text = sl(json);
    var name_buf = Bytes{};
    defer name_buf.deinit();
    const name_raw = jsonFieldRaw(text, "name") orelse return abi.ERR_PARSE;
    if (!jsonRawString(name_raw, &name_buf) or name_buf.len == 0) return abi.ERR_PARSE;
    const version = jsonRawU64(jsonFieldRaw(text, "version"), 1);
    const stores_raw = jsonFieldRaw(text, "stores") orelse return abi.ERR_PARSE;
    var store_items = Vec([]const u8){};
    defer store_items.deinit();
    if (!jsonArrayItems(stores_raw, &store_items)) return abi.ERR_PARSE;
    if (idbFindDb(v, name_buf.slice()) != null) {
        var state: c_int = 0;
        const drc = if_wa_idb_delete_ex(mgr, @ptrCast(name_buf.items.?), &state);
        if (drc != abi.OK) return drc;
    }
    var upgraded = false;
    const name_z = dupZ(name_buf.slice()) orelse return abi.ERR_OOM;
    defer freeZ(name_z);
    const db = if_wa_idb_open(mgr, name_z, if (version == 0) 1 else version, &upgraded) orelse return abi.ERR_OOM;
    for (store_items.slice()) |store_json| {
        var sname = Bytes{};
        defer sname.deinit();
        const sname_raw = jsonFieldRaw(store_json, "name") orelse return abi.ERR_PARSE;
        if (!jsonRawString(sname_raw, &sname)) return abi.ERR_PARSE;
        const sname_z = dupZ(sname.slice()) orelse return abi.ERR_OOM;
        defer freeZ(sname_z);
        var key_path_z: ?Z = null;
        defer freeZ(key_path_z);
        if (jsonFieldRaw(store_json, "keyPath")) |kp_raw| {
            if (!eq(trim(kp_raw), "null")) {
                var kp = Bytes{};
                defer kp.deinit();
                if (jsonRawString(kp_raw, &kp)) {
                    key_path_z = dupZ(kp.slice()) orelse return abi.ERR_OOM;
                } else {
                    key_path_z = dupZ(trim(kp_raw)) orelse return abi.ERR_OOM;
                }
            }
        }
        const auto_inc = jsonRawBool(jsonFieldRaw(store_json, "autoIncrement"));
        const crc = if_wa_idb_create_store(mgr, db, sname_z, key_path_z, auto_inc);
        if (crc != abi.OK) return crc;
        const store = idbFindStore(db, sname.slice()) orelse return abi.ERR_INVALID;
        store.next_key = @intCast(jsonRawU64(jsonFieldRaw(store_json, "next"), 1));
        if (jsonFieldRaw(store_json, "indexes")) |indexes_raw| {
            var index_items = Vec([]const u8){};
            defer index_items.deinit();
            if (!jsonArrayItems(indexes_raw, &index_items)) return abi.ERR_PARSE;
            for (index_items.slice()) |index_json| {
                var iname = Bytes{};
                defer iname.deinit();
                var ikp = Bytes{};
                defer ikp.deinit();
                const iname_raw = jsonFieldRaw(index_json, "name") orelse return abi.ERR_PARSE;
                if (!jsonRawString(iname_raw, &iname)) return abi.ERR_PARSE;
                if (jsonFieldRaw(index_json, "keyPath")) |ikp_raw| {
                    if (!jsonRawString(ikp_raw, &ikp)) {
                        if (!ikp.appendSlice(trim(ikp_raw))) return abi.ERR_OOM;
                    }
                }
                const iname_z = dupZ(iname.slice()) orelse return abi.ERR_OOM;
                defer freeZ(iname_z);
                const ikp_z = dupZ(ikp.slice()) orelse return abi.ERR_OOM;
                defer freeZ(ikp_z);
                const irc = if_wa_idb_create_index(mgr, db, sname_z, iname_z, ikp_z, jsonRawBool(jsonFieldRaw(index_json, "unique")), jsonRawBool(jsonFieldRaw(index_json, "multiEntry")));
                if (irc != abi.OK) return irc;
            }
        }
        if (jsonFieldRaw(store_json, "records")) |records_raw| {
            var record_items = Vec([]const u8){};
            defer record_items.deinit();
            if (!jsonArrayItems(records_raw, &record_items)) return abi.ERR_PARSE;
            for (record_items.slice()) |record_json| {
                const key_raw = jsonFieldRaw(record_json, "key") orelse return abi.ERR_PARSE;
                const value_raw = jsonFieldRaw(record_json, "value") orelse return abi.ERR_PARSE;
                var key_text = Bytes{};
                defer key_text.deinit();
                var key_is_number = false;
                var key_number: f64 = 0;
                const kt = trim(key_raw);
                if (kt.len > 0 and kt[0] == '"') {
                    if (!jsonRawString(kt, &key_text)) return abi.ERR_PARSE;
                } else {
                    if (!key_text.appendSlice(kt)) return abi.ERR_OOM;
                    const kz = dupZ(kt) orelse return abi.ERR_OOM;
                    defer freeZ(kz);
                    var end_ptr: [*]u8 = @ptrCast(kz);
                    const num = c.strtod(kz, &end_ptr);
                    if (end_ptr != @as([*]u8, @ptrCast(kz)) and end_ptr[0] == 0) {
                        key_is_number = true;
                        key_number = num;
                    }
                }
                const rec = IdbRecord{
                    .key = dupZ(key_text.slice()) orelse return abi.ERR_OOM,
                    .key_is_number = key_is_number,
                    .key_number = key_number,
                    .value = dupZ(trim(value_raw)) orelse return abi.ERR_OOM,
                };
                if (!store.records.append(rec)) {
                    freeZ(rec.key);
                    freeZ(rec.value);
                    return abi.ERR_OOM;
                }
            }
        }
    }
    return idbSave(v);
}
export fn if_wa_idb_snapshot_list(mgr: ?*IdbManager, out: *?Z) callconv(.c) c_int {
    return if_wa_idb_databases(mgr, out);
}
export fn if_wa_idb_structured_clone_validate(encoded_json: ?CZ) callconv(.c) c_int {
    const text = trim(sl(encoded_json));
    if (text.len == 0) return abi.ERR_INVALID;
    var pos: usize = 0;
    if (!jsonSkipValue(text, &pos) or trim(text[pos..]).len != 0) return abi.ERR_PARSE;
    const allowed = [_][]const u8{ "\"$t\":\"undefined\"", "\"$t\":\"bigint\"", "\"$t\":\"nan\"", "\"$t\":\"inf\"", "\"$t\":\"-inf\"", "\"$t\":\"-0\"", "\"$t\":\"ref\"", "\"$t\":\"date\"", "\"$t\":\"regexp\"", "\"$t\":\"buffer\"", "\"$t\":\"view\"", "\"$t\":\"file\"", "\"$t\":\"blob\"", "\"$t\":\"array\"", "\"$t\":\"map\"", "\"$t\":\"set\"", "\"$t\":\"error\"", "\"$t\":\"object\"" };
    var scan: usize = 0;
    while (indexOf(text[scan..], "\"$t\"")) |rel| {
        const at = scan + rel;
        var ok = false;
        for (allowed) |a| {
            if (startsWith(text[at..], a)) ok = true;
        }
        if (!ok) return abi.ERR_INVALID;
        scan = at + 4;
    }
    return abi.OK;
}
const KeySystemEntry = struct {
    name: Z,
    alias: ?Z = null,
    kind: c_int,
    available: bool,
    persistent: bool,
    distinctive: bool,
    robustness: Z,
    init_data_types: u32 = 7,
    session_types: u32 = 1,
    schemes: u32 = 3,
    max_robustness: c_int = 0,
    hdcp_max: c_int = 0,
};
var key_systems: Vec(KeySystemEntry) = .{};
var key_systems_init: bool = false;
var key_systems_revision: u64 = 0;
const EmeSystemsChangedFn = *const fn (?*anyopaque, [*:0]const u8, u64) callconv(.c) void;
var eme_systems_changed_fn: ?EmeSystemsChangedFn = null;
var eme_systems_changed_ctx: ?*anyopaque = null;
var eme_platform_host: ?*anyopaque = null;
var eme_device: ?*anyopaque = null;
var eme_host: ?*anyopaque = null;
var eme_storage: ?*anyopaque = null;
var eme_allow_wrapped_chinadrm: bool = false;
const DrmIssuerKey = extern struct { issuer_id: [16]u8, public_key: [32]u8, key_epoch: u32, not_before: u64, expires: u64, revoked: c_int };
const DrmIssuerKeyV3 = extern struct { issuer_id: [16]u8, sig_alg: c_int, key_epoch: u32, not_before: u64, expires: u64, revoked: c_int, public_key_len: usize, public_key: [544]u8 };
const DrmTrustListInfo = extern struct { generation: u64, issued_at: u64, expires: u64, min_key_epoch: u32, root_sig_alg: c_int, issuer_count: usize, revoked_license_count: usize, revoked_kid_count: usize };
const DrmDecryptPlan = extern struct { plan: c_int, can_read_plaintext: c_int, requires_secure_decoder: c_int };
var eme_issuers: ?[*]DrmIssuerKey = null;
var eme_issuer_count: usize = 0;
var eme_issuer_min_epoch: u32 = 0;
var eme_issuers_v3: ?[*]DrmIssuerKeyV3 = null;
var eme_issuer_v3_count: usize = 0;
var eme_issuer_v3_min_epoch: u32 = 0;
var eme_trust_root_alg: c_int = 0;
var eme_trust_root_pub: ?[*]u8 = null;
var eme_trust_root_pub_len: usize = 0;
var eme_trust_blob: ?[*]u8 = null;
var eme_trust_blob_len: usize = 0;
var eme_trust_generation: u64 = 0;
const DrmKeySystem = extern struct {
    key_system: ?[*:0]const u8,
    alias: ?[*:0]const u8,
    name: ?[*:0]const u8,
    system_id: [16]u8,
    schemes: u32,
    session_types: u32,
    caps: u32,
    max_robustness: c_int,
    license_format: ?[*:0]const u8,
    route_kind: c_int,
    init_data_types: u32,
};
const DrmRoute = extern struct {
    route: c_int,
    advertise: c_int,
    max_robustness: c_int,
    schemes: u32,
    session_types: u32,
    security_level: c_int,
    decrypt_mode: c_int,
    reason: [96]u8,
    init_data_types: u32,
    persistent: c_int,
    distinctive_id: c_int,
    can_load_session: c_int,
    fallback_route: c_int,
    hdcp_max: c_int,
};
extern fn if_drm_key_system_count() c_int;
extern fn if_drm_key_system_at(index: c_int) ?*const DrmKeySystem;
extern fn if_drm_route(key_system: ?[*:0]const u8, platform: ?*anyopaque, allow_wrapped_chinadrm: c_int, out: ?*DrmRoute) c_int;
extern fn if_drm_eme_open(key_system: ?[*:0]const u8, platform: ?*anyopaque, device: ?*anyopaque, host: ?*anyopaque, allow_wrapped_chinadrm: c_int, now: u64, session_type: u32, init_data_type: c_int, init_data: ?[*]const u8, init_data_len: usize, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int, route_out: ?*DrmRoute, error_out: ?*c_int) ?*anyopaque;
extern fn if_drm_eme_load(key_system: ?[*:0]const u8, platform: ?*anyopaque, device: ?*anyopaque, host: ?*anyopaque, storage: ?*anyopaque, allow_wrapped_chinadrm: c_int, now: u64, session_id: ?[*:0]const u8, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int, route_out: ?*DrmRoute, error_out: ?*c_int) ?*anyopaque;
extern fn if_drm_eme_session_id(eme: ?*const anyopaque) ?[*:0]const u8;
extern fn if_drm_eme_update(eme: ?*anyopaque, response: ?[*]const u8, response_len: usize) c_int;
extern fn if_drm_eme_close(eme: ?*anyopaque) c_int;
extern fn if_drm_eme_remove_ex(eme: ?*anyopaque, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int) c_int;
extern fn if_drm_eme_decrypt(eme: ?*anyopaque, kid: ?[*]const u8, kid_len: usize, iv: ?[*]const u8, iv_len: usize, scheme: u32, crypt_byte_block: u32, skip_byte_block: u32, input: ?[*]const u8, out: ?[*]u8, len: usize, subsamples: ?*const anyopaque, subsample_count: usize) c_int;
extern fn if_drm_eme_destroy(eme: ?*anyopaque) void;
const DrmKeyStatusEntry = extern struct { kid: [16]u8, kid_len: usize, status: c_int, expires: u64 };
extern fn if_drm_eme_session_keys(eme: ?*anyopaque, entries: ?[*]DrmKeyStatusEntry, entry_cap: usize, entry_count: ?*usize) c_int;
extern fn if_drm_eme_set_issuers(eme: ?*anyopaque, issuers: ?[*]const DrmIssuerKey, issuer_count: usize, min_key_epoch: u32) c_int;
extern fn if_drm_eme_set_issuers_v3(eme: ?*anyopaque, issuers: ?[*]const DrmIssuerKeyV3, issuer_count: usize, min_key_epoch: u32) c_int;
extern fn if_drm_eme_apply_trust_list(eme: ?*anyopaque, root_sig_alg: c_int, root_public_key: ?[*]const u8, root_public_key_len: usize, blob: ?[*]const u8, blob_len: usize, now: u64, min_generation: u64, info_out: ?*DrmTrustListInfo) c_int;
extern fn if_drm_trust_list_verify(root_sig_alg: c_int, root_public_key: ?[*]const u8, root_public_key_len: usize, blob: ?[*]const u8, blob_len: usize, now: u64, min_generation: u64, info_out: ?*DrmTrustListInfo, issuers_out: ?[*]DrmIssuerKeyV3, issuer_cap: usize, issuer_count_out: ?*usize, revoked_license_ids_out: ?[*][16]u8, revoked_license_cap: usize, revoked_license_count_out: ?*usize, revoked_kids_out: ?[*][16]u8, revoked_kid_cap: usize, revoked_kid_count_out: ?*usize) c_int;
extern fn if_drm_decrypt_plan(route: ?*const DrmRoute, scheme: u32, out: ?*DrmDecryptPlan) c_int;
fn emeApplyIssuers(backend: ?*anyopaque) void {
    if (backend == null) return;
    if (eme_issuer_count > 0) _ = if_drm_eme_set_issuers(backend, eme_issuers, eme_issuer_count, eme_issuer_min_epoch);
    if (eme_issuer_v3_count > 0) _ = if_drm_eme_set_issuers_v3(backend, eme_issuers_v3, eme_issuer_v3_count, eme_issuer_v3_min_epoch);
    if (eme_trust_blob != null and eme_trust_root_pub != null) {
        var info: DrmTrustListInfo = undefined;
        _ = c.memset(@ptrCast(&info), 0, @sizeOf(DrmTrustListInfo));
        _ = if_drm_eme_apply_trust_list(backend, eme_trust_root_alg, eme_trust_root_pub, eme_trust_root_pub_len, eme_trust_blob, eme_trust_blob_len, @intCast(@max(@divTrunc(nowMs(), 1000), 0)), eme_trust_generation, &info);
    }
}
export fn if_wa_eme_set_issuers_v3(issuers: ?[*]const DrmIssuerKeyV3, issuer_count: usize, min_key_epoch: u32) callconv(.c) c_int {
    if (issuer_count > 0 and issuers == null) return abi.ERR_INVALID;
    if (issuer_count > 1024) return abi.ERR_INVALID;
    var next: ?[*]DrmIssuerKeyV3 = null;
    if (issuer_count > 0) {
        const raw = c.malloc(issuer_count * @sizeOf(DrmIssuerKeyV3)) orelse return abi.ERR_OOM;
        next = @ptrCast(@alignCast(raw));
        _ = c.memcpy(@ptrCast(next.?), @ptrCast(issuers.?), issuer_count * @sizeOf(DrmIssuerKeyV3));
    }
    c.free(@ptrCast(eme_issuers_v3));
    eme_issuers_v3 = next;
    eme_issuer_v3_count = issuer_count;
    eme_issuer_v3_min_epoch = min_key_epoch;
    return abi.OK;
}
export fn if_wa_eme_apply_trust_list(root_sig_alg: c_int, root_public_key: ?[*]const u8, root_public_key_len: usize, blob: ?[*]const u8, blob_len: usize, now: u64, min_generation: u64, info_out: ?*DrmTrustListInfo) callconv(.c) c_int {
    const root_pub = root_public_key orelse return abi.ERR_INVALID;
    const data = blob orelse return abi.ERR_INVALID;
    if (root_public_key_len == 0 or root_public_key_len > 544 or blob_len == 0 or blob_len > 1048576) return abi.ERR_INVALID;
    const floor = @max(min_generation, eme_trust_generation);
    var info: DrmTrustListInfo = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(DrmTrustListInfo));
    const rc = if_drm_trust_list_verify(root_sig_alg, root_pub, root_public_key_len, data, blob_len, now, floor, &info, null, 0, null, null, 0, null, null, 0, null);
    if (rc != abi.OK) return rc;
    const next_pub_raw = c.malloc(root_public_key_len) orelse return abi.ERR_OOM;
    const next_blob_raw = c.malloc(blob_len) orelse {
        c.free(next_pub_raw);
        return abi.ERR_OOM;
    };
    const next_pub: [*]u8 = @ptrCast(next_pub_raw);
    const next_blob: [*]u8 = @ptrCast(next_blob_raw);
    _ = c.memcpy(next_pub, root_pub, root_public_key_len);
    _ = c.memcpy(next_blob, data, blob_len);
    c.free(@ptrCast(eme_trust_root_pub));
    c.free(@ptrCast(eme_trust_blob));
    eme_trust_root_alg = root_sig_alg;
    eme_trust_root_pub = next_pub;
    eme_trust_root_pub_len = root_public_key_len;
    eme_trust_blob = next_blob;
    eme_trust_blob_len = blob_len;
    eme_trust_generation = info.generation;
    if (info_out) |out| out.* = info;
    return abi.OK;
}
export fn if_wa_eme_set_issuers(issuers: ?[*]const DrmIssuerKey, issuer_count: usize, min_key_epoch: u32) callconv(.c) c_int {
    if (issuer_count > 0 and issuers == null) return abi.ERR_INVALID;
    if (issuer_count > 1024) return abi.ERR_INVALID;
    var next: ?[*]DrmIssuerKey = null;
    if (issuer_count > 0) {
        const raw = c.malloc(issuer_count * @sizeOf(DrmIssuerKey)) orelse return abi.ERR_OOM;
        next = @ptrCast(@alignCast(raw));
        _ = c.memcpy(@ptrCast(next.?), @ptrCast(issuers.?), issuer_count * @sizeOf(DrmIssuerKey));
    }
    c.free(@ptrCast(eme_issuers));
    eme_issuers = next;
    eme_issuer_count = issuer_count;
    eme_issuer_min_epoch = min_key_epoch;
    return abi.OK;
}
export fn if_wa_eme_decrypt_plan(key_system: ?CZ, scheme: u32, out_plan: *c_int, out_can_read_plaintext: *bool, out_requires_secure_decoder: *bool) callconv(.c) c_int {
    out_plan.* = 0;
    out_can_read_plaintext.* = false;
    out_requires_secure_decoder.* = false;
    if (scheme != 1 and scheme != 2) return abi.ERR_INVALID;
    var route: DrmRoute = undefined;
    _ = c.memset(@ptrCast(&route), 0, @sizeOf(DrmRoute));
    const rc = if_drm_route(key_system, eme_platform_host, if (eme_allow_wrapped_chinadrm) 1 else 0, &route);
    if (rc != abi.OK) return rc;
    var plan: DrmDecryptPlan = .{ .plan = 0, .can_read_plaintext = 0, .requires_secure_decoder = 0 };
    const prc = if_drm_decrypt_plan(&route, scheme, &plan);
    if (prc != abi.OK) return prc;
    out_plan.* = plan.plan;
    out_can_read_plaintext.* = plan.can_read_plaintext != 0;
    out_requires_secure_decoder.* = plan.requires_secure_decoder != 0;
    return abi.OK;
}
fn notifyKeySystemsChanged() void {
    key_systems_revision += 1;
    const callback = eme_systems_changed_fn orelse return;
    var json: ?Z = null;
    if (buildKeySystemsJson(&json) != abi.OK) return;
    const text = json orelse return;
    defer freeZ(text);
    callback(eme_systems_changed_ctx, text, key_systems_revision);
}
fn emeExpectedKind(name: []const u8) c_int {
    if (eq(name, "org.w3.clearkey")) return 0;
    if (eq(name, "com.widevine.alpha") or eq(name, "com.microsoft.playready") or eq(name, "com.microsoft.playready.recommendation") or eq(name, "com.apple.fps") or eq(name, "com.apple.fps.1_0")) return 2;
    return 1;
}
fn emeRobustnessCsvValid(csv: []const u8) bool {
    if (csv.len == 0) return true;
    const allowed = [_][]const u8{ "SW_SECURE_CRYPTO", "SW_SECURE_DECODE", "HW_SECURE_CRYPTO", "HW_SECURE_DECODE", "HW_SECURE_ALL" };
    var start: usize = 0;
    while (start <= csv.len) {
        var end = start;
        while (end < csv.len and csv[end] != ',') end += 1;
        const token = trim(csv[start..end]);
        var ok = false;
        for (allowed) |a| {
            if (eq(token, a)) ok = true;
        }
        if (!ok) return false;
        if (end >= csv.len) break;
        start = end + 1;
    }
    return true;
}
fn registerKeySystemInternal(name: []const u8, alias: ?[]const u8, kind: c_int, available: bool, persistent_in: bool, distinctive_in: bool, robustness_csv_in: []const u8, init_data_types_in: u32, session_types_in: u32, schemes_in: u32, max_robustness_in: c_int, hdcp_max_in: c_int) c_int {
    if (name.len == 0 or kind < 0 or kind > 2) return abi.ERR_INVALID;
    if (kind != emeExpectedKind(name)) return abi.ERR_INVALID;
    if (!emeRobustnessCsvValid(robustness_csv_in)) return abi.ERR_INVALID;
    if ((init_data_types_in & ~@as(u32, 0x1F)) != 0) return abi.ERR_INVALID;
    if ((session_types_in & ~@as(u32, 0x7)) != 0) return abi.ERR_INVALID;
    if ((schemes_in & ~@as(u32, 0x3)) != 0) return abi.ERR_INVALID;
    if (max_robustness_in < 0 or max_robustness_in > 5) return abi.ERR_INVALID;
    if (hdcp_max_in < 0 or hdcp_max_in > 23) return abi.ERR_INVALID;
    var persistent = persistent_in;
    var distinctive = distinctive_in;
    var robustness_csv = robustness_csv_in;
    var session_types = session_types_in;
    var max_robustness = max_robustness_in;
    var hdcp_max = hdcp_max_in;
    const init_data_types = init_data_types_in;
    const schemes = schemes_in;
    if (kind == 0) {
        persistent = false;
        distinctive = false;
        robustness_csv = "";
        session_types = 1;
        max_robustness = 0;
        hdcp_max = 0;
    }
    if (!persistent) session_types &= 1;
    if (session_types == 0) session_types = 1;
    for (key_systems.slice()) |*entry| {
        if (eq(sl(entry.name), name)) {
            entry.kind = kind;
            entry.available = available;
            entry.persistent = persistent;
            entry.distinctive = distinctive;
            entry.init_data_types = init_data_types;
            entry.session_types = session_types;
            entry.schemes = schemes;
            entry.max_robustness = max_robustness;
            entry.hdcp_max = hdcp_max;
            freeZ(entry.alias);
            entry.alias = if (alias) |a| dupZ(a) else null;
            freeZ(entry.robustness);
            entry.robustness = dupZ(robustness_csv) orelse return abi.ERR_OOM;
            return abi.OK;
        }
    }
    const entry = KeySystemEntry{
        .name = dupZ(name) orelse return abi.ERR_OOM,
        .alias = if (alias) |a| dupZ(a) else null,
        .kind = kind,
        .available = available,
        .persistent = persistent,
        .distinctive = distinctive,
        .robustness = dupZ(robustness_csv) orelse return abi.ERR_OOM,
        .init_data_types = init_data_types,
        .session_types = session_types,
        .schemes = schemes,
        .max_robustness = max_robustness,
        .hdcp_max = hdcp_max,
    };
    if (!key_systems.append(entry)) return abi.ERR_OOM;
    return abi.OK;
}
fn robustnessCsv(max_robustness: c_int) []const u8 {
    return switch (max_robustness) {
        0 => "",
        1 => "SW_SECURE_CRYPTO",
        2 => "SW_SECURE_CRYPTO,SW_SECURE_DECODE",
        3 => "SW_SECURE_CRYPTO,SW_SECURE_DECODE,HW_SECURE_CRYPTO",
        4 => "SW_SECURE_CRYPTO,SW_SECURE_DECODE,HW_SECURE_CRYPTO,HW_SECURE_DECODE",
        else => "SW_SECURE_CRYPTO,SW_SECURE_DECODE,HW_SECURE_CRYPTO,HW_SECURE_DECODE,HW_SECURE_ALL",
    };
}
fn syncDrmKeySystemsInternal() c_int {
    const count = if_drm_key_system_count();
    if (count < 0) return abi.ERR_INVALID;
    var index: c_int = 0;
    while (index < count) : (index += 1) {
        const ks = if_drm_key_system_at(index) orelse continue;
        const name = sl(ks.key_system);
        if (name.len == 0) continue;
        var route: DrmRoute = undefined;
        _ = c.memset(@ptrCast(&route), 0, @sizeOf(DrmRoute));
        const rc = if_drm_route(ks.key_system, eme_platform_host, if (eme_allow_wrapped_chinadrm) 1 else 0, &route);
        var available = rc == abi.OK and route.advertise != 0 and route.route != 0;
        const is_clearkey = eq(name, "org.w3.clearkey");
        if (available and route.route == 1 and !is_clearkey and eme_device == null) available = false;
        const kind: c_int = if (is_clearkey) 0 else if (route.route == 2) 2 else 1;
        var persistent = route.persistent != 0;
        if (route.route == 1 and !is_clearkey and eme_storage == null) persistent = false;
        const distinctive = route.distinctive_id != 0 and (route.route != 1 or is_clearkey or eme_device != null);
        const alias: ?[]const u8 = if (ks.alias) |a| sl(a) else null;
        const rrc = registerKeySystemInternal(name, alias, kind, available, persistent, distinctive, if (is_clearkey) "" else robustnessCsv(route.max_robustness), route.init_data_types, route.session_types, route.schemes, if (is_clearkey) 0 else route.max_robustness, if (is_clearkey) 0 else route.hdcp_max);
        if (rrc != abi.OK) return rrc;
    }
    return abi.OK;
}
fn ensureKeySystems() void {
    if (key_systems_init) return;
    key_systems_init = true;
    _ = syncDrmKeySystemsInternal();
    if (key_systems.len == 0) {
        _ = registerKeySystemInternal("org.w3.clearkey", null, 0, true, false, false, "", 7, 1, 3, 0, 0);
    }
}
export fn if_wa_eme_sync_key_systems() callconv(.c) c_int {
    ensureKeySystems();
    const rc = syncDrmKeySystemsInternal();
    if (rc == abi.OK) notifyKeySystemsChanged();
    return rc;
}
export fn if_wa_eme_set_backend(platform_host: ?*anyopaque, device: ?*anyopaque, host: ?*anyopaque, storage: ?*anyopaque, allow_wrapped_chinadrm: bool) callconv(.c) c_int {
    eme_platform_host = platform_host;
    eme_device = device;
    eme_host = host;
    eme_storage = storage;
    eme_allow_wrapped_chinadrm = allow_wrapped_chinadrm;
    ensureKeySystems();
    const rc = syncDrmKeySystemsInternal();
    if (rc == abi.OK) notifyKeySystemsChanged();
    return rc;
}
export fn if_wa_eme_register_key_system(name: ?CZ, kind: c_int, available: bool, persistent: bool, distinctive: bool, robustness_csv: ?CZ) callconv(.c) c_int {
    ensureKeySystems();
    const rc = registerKeySystemInternal(sl(name), null, kind, available, persistent, distinctive, sl(robustness_csv), 7, if (persistent) 7 else 1, 3, 0, 0);
    if (rc == abi.OK) notifyKeySystemsChanged();
    return rc;
}
export fn if_wa_eme_register_key_system_ex(name: ?CZ, alias: ?CZ, kind: c_int, available: bool, persistent: bool, distinctive: bool, robustness_csv: ?CZ, init_data_types: u32, session_types: u32, schemes: u32, max_robustness: c_int, hdcp_max: c_int) callconv(.c) c_int {
    ensureKeySystems();
    const alias_text: ?[]const u8 = if (alias) |a| sl(a) else null;
    const rc = registerKeySystemInternal(sl(name), alias_text, kind, available, persistent, distinctive, sl(robustness_csv), init_data_types, session_types, schemes, max_robustness, hdcp_max);
    if (rc == abi.OK) notifyKeySystemsChanged();
    return rc;
}
export fn if_wa_eme_unregister_key_system(name: ?CZ) callconv(.c) c_int {
    ensureKeySystems();
    const name_text = sl(name);
    for (key_systems.slice(), 0..) |entry, i| {
        if (eq(sl(entry.name), name_text)) {
            freeZ(entry.name);
            freeZ(entry.alias);
            freeZ(entry.robustness);
            key_systems.removeAt(i);
            notifyKeySystemsChanged();
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_eme_key_systems_revision() callconv(.c) u64 {
    ensureKeySystems();
    return key_systems_revision;
}
export fn if_wa_eme_set_systems_changed_callback(callback: ?EmeSystemsChangedFn, ctx: ?*anyopaque) callconv(.c) c_int {
    ensureKeySystems();
    eme_systems_changed_fn = callback;
    eme_systems_changed_ctx = ctx;
    if (callback != null) notifyKeySystemsChanged();
    return abi.OK;
}
fn appendKeySystemJson(buf: *Bytes, entry: *const KeySystemEntry, name: []const u8) bool {
    if (!buf.appendSlice("{\"keySystem\":")) return false;
    if (!waJsonString(buf, name)) return false;
    const kind_name: []const u8 = switch (entry.kind) {
        0 => "clearkey",
        1 => "illca-drm",
        2 => "platform",
        else => "unknown",
    };
    if (!buf.appendSlice(",\"kind\":")) return false;
    if (!waJsonString(buf, kind_name)) return false;
    if (!buf.appendSlice(",\"available\":")) return false;
    if (!buf.appendSlice(if (entry.available) "true" else "false")) return false;
    if (!buf.appendSlice(",\"persistentState\":")) return false;
    if (!buf.appendSlice(if (entry.persistent) "true" else "false")) return false;
    if (!buf.appendSlice(",\"distinctiveIdentifier\":")) return false;
    if (!buf.appendSlice(if (entry.distinctive) "true" else "false")) return false;
    if (!buf.appendSlice(",\"robustness\":")) return false;
    if (!waJsonString(buf, sl(entry.robustness))) return false;
    if (!buf.appendSlice(",\"initDataTypes\":[")) return false;
    var first = true;
    const init_names = [_][]const u8{ "cenc", "keyids", "webm" };
    for (init_names, 0..) |init_name, i| {
        if ((entry.init_data_types & (@as(u32, 1) << @intCast(i))) != 0) {
            if (!first and !buf.append(',')) return false;
            first = false;
            if (!waJsonString(buf, init_name)) return false;
        }
    }
    if (!buf.appendSlice("],\"sessionTypes\":[")) return false;
    first = true;
    const session_names = [_][]const u8{ "temporary", "persistent-license", "persistent-usage-record" };
    for (session_names, 0..) |session_name, i| {
        if ((entry.session_types & (@as(u32, 1) << @intCast(i))) != 0) {
            if (!first and !buf.append(',')) return false;
            first = false;
            if (!waJsonString(buf, session_name)) return false;
        }
    }
    if (!buf.appendSlice("],\"encryptionSchemes\":[")) return false;
    first = true;
    if ((entry.schemes & 1) != 0) {
        if (!waJsonString(buf, "cenc")) return false;
        first = false;
    }
    if ((entry.schemes & 2) != 0) {
        if (!first and !buf.append(',')) return false;
        if (!waJsonString(buf, "cbcs")) return false;
    }
    if (!buf.appendSlice("],\"maxRobustness\":")) return false;
    if (!appendI64(buf, entry.max_robustness)) return false;
    if (!buf.appendSlice(",\"hdcpMax\":")) return false;
    if (!appendI64(buf, entry.hdcp_max)) return false;
    return buf.append('}');
}
fn buildKeySystemsJson(out: *?Z) c_int {
    out.* = null;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var first = true;
    for (key_systems.slice()) |*entry| {
        if (!first and !buf.append(',')) return abi.ERR_OOM;
        first = false;
        if (!appendKeySystemJson(&buf, entry, sl(entry.name))) return abi.ERR_OOM;
        if (entry.alias) |alias| {
            if (!buf.append(',')) return abi.ERR_OOM;
            if (!appendKeySystemJson(&buf, entry, sl(alias))) return abi.ERR_OOM;
        }
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_eme_key_systems_json(out: *?Z) callconv(.c) c_int {
    ensureKeySystems();
    return buildKeySystemsJson(out);
}
export fn if_wa_eme_systems_snapshot_json(out: *?Z, revision: ?*u64) callconv(.c) c_int {
    ensureKeySystems();
    if (revision) |r| r.* = key_systems_revision;
    return buildKeySystemsJson(out);
}
export fn if_wa_eme_platform_candidates_json(out: *?Z) callconv(.c) c_int {
    out.* = null;
    ensureKeySystems();
    var buf = Bytes{};
    defer buf.deinit();
    const candidates = [_][2][]const u8{
        .{ "com.widevine.alpha", "Android MediaDrm or desktop Widevine CDM" },
        .{ "com.microsoft.playready", "Windows PlayReady" },
        .{ "com.apple.fps", "Apple FairPlay" },
        .{ "com.apple.fps.1_0", "Apple FairPlay" },
        .{ "org.w3.clearkey", "ClearKey" },
    };
    if (!buf.append('[')) return abi.ERR_OOM;
    for (candidates, 0..) |candidate, i| {
        if (i > 0 and !buf.append(',')) return abi.ERR_OOM;
        var available = false;
        var kind: c_int = -1;
        for (key_systems.slice()) |entry| {
            if (eq(sl(entry.name), candidate[0])) {
                available = entry.available;
                kind = entry.kind;
            }
        }
        if (!buf.appendSlice("{\"keySystem\":")) return abi.ERR_OOM;
        if (!waJsonString(&buf, candidate[0])) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"backend\":")) return abi.ERR_OOM;
        if (!waJsonString(&buf, candidate[1])) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"available\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (available) "true" else "false")) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"registered\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (kind >= 0) "true" else "false")) return abi.ERR_OOM;
        if (!buf.append('}')) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn emeConfigSupported(entry: *const KeySystemEntry, config_json: []const u8) bool {
    if (!entry.available) return false;
    var field = jsonExtractField(config_json, "persistentState");
    defer field.text.deinit();
    if (field.found and eq(field.text.slice(), "required") and !entry.persistent) return false;
    var distinctive = jsonExtractField(config_json, "distinctiveIdentifier");
    defer distinctive.text.deinit();
    if (distinctive.found and eq(distinctive.text.slice(), "required") and !entry.distinctive) return false;
    if (indexOf(config_json, "\"persistent-license\"") != null and ((entry.session_types & 2) == 0 or !entry.persistent)) return false;
    if (indexOf(config_json, "\"persistent-usage-record\"") != null and ((entry.session_types & 4) == 0 or !entry.persistent)) return false;
    const init_values = [_]struct { name: []const u8, mask: u32 }{
        .{ .name = "\"cenc\"", .mask = 1 },
        .{ .name = "\"keyids\"", .mask = 2 },
        .{ .name = "\"webm\"", .mask = 4 },
    };
    if (indexOf(config_json, "\"initDataTypes\"") != null) {
        var any_init = false;
        for (init_values) |value| {
            if (indexOf(config_json, value.name) != null and (entry.init_data_types & value.mask) != 0) any_init = true;
        }
        if (!any_init) return false;
    }
    if (indexOf(config_json, "\"encryptionScheme\":\"cenc\"") != null and (entry.schemes & 1) == 0) return false;
    if ((indexOf(config_json, "\"encryptionScheme\":\"cbcs\"") != null or indexOf(config_json, "\"encryptionScheme\":\"cbcs-1-9\"") != null) and (entry.schemes & 2) == 0) return false;
    const robustness_values = [_][]const u8{ "HW_SECURE_ALL", "HW_SECURE_DECODE", "HW_SECURE_CRYPTO", "SW_SECURE_DECODE", "SW_SECURE_CRYPTO" };
    for (robustness_values) |value| {
        if (indexOf(config_json, value) != null) {
            if (indexOf(sl(entry.robustness), value) == null and entry.kind == 0) return false;
            if (entry.kind != 0 and sl(entry.robustness).len > 0 and indexOf(sl(entry.robustness), value) == null) return false;
        }
    }
    return true;
}
export fn if_wa_eme_request_access(key_system: ?CZ, configs_json: ?CZ, out_config: *?Z) callconv(.c) c_int {
    out_config.* = null;
    ensureKeySystems();
    const name = sl(key_system);
    var found: ?*KeySystemEntry = null;
    for (key_systems.slice()) |*entry| {
        if (eq(sl(entry.name), name) or (entry.alias != null and eq(sl(entry.alias), name))) found = entry;
    }
    const entry = found orelse return abi.ERR_NOT_FOUND;
    if (!entry.available) return abi.ERR_NOT_FOUND;
    const configs = sl(configs_json);
    if (configs.len == 0 or eq(trim(configs), "[]")) return abi.ERR_INVALID;
    var pos: usize = 0;
    while (pos < configs.len) {
        while (pos < configs.len and configs[pos] != '{') pos += 1;
        if (pos >= configs.len) break;
        const start = pos;
        var depth: i32 = 0;
        var in_string = false;
        var escaped = false;
        while (pos < configs.len) {
            const ch = configs[pos];
            if (in_string) {
                if (escaped) escaped = false else if (ch == '\\') escaped = true else if (ch == '"') in_string = false;
            } else if (ch == '"') in_string = true else if (ch == '{') depth += 1 else if (ch == '}') {
                depth -= 1;
                if (depth == 0) {
                    pos += 1;
                    break;
                }
            }
            pos += 1;
        }
        const config = configs[start..pos];
        if (emeConfigSupported(entry, config)) {
            out_config.* = dupZ(config) orelse return abi.ERR_OOM;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
const EmeKey = struct {
    kid: Bytes = .{},
    key: Bytes = .{},
    status: Z,
};
pub const EmeSession = struct {
    key_system: Z,
    kind: c_int = 0,
    session_id: Z,
    keys: Vec(EmeKey) = .{},
    events: Bytes = .{},
    closed: bool = false,
    expiration_ms: i64 = -1,
    init_data_type: ?Z = null,
    backend: ?*anyopaque = null,
    session_type_mask: u32 = 1,
};
pub const EmeKeys = struct {
    key_system: Z,
    kind: c_int = 0,
    sessions: Vec(*EmeSession) = .{},
    next_session: i64 = 1,
    server_certificate: Bytes = .{},
};
export fn if_wa_eme_create_keys(key_system: ?CZ) callconv(.c) ?*EmeKeys {
    ensureKeySystems();
    const name = sl(key_system);
    var kind: ?c_int = null;
    for (key_systems.slice()) |entry| {
        if ((eq(sl(entry.name), name) or (entry.alias != null and eq(sl(entry.alias), name))) and entry.available) kind = entry.kind;
    }
    const found_kind = kind orelse return null;
    const keys = abi.create(EmeKeys) orelse return null;
    keys.key_system = dupZ(name) orelse {
        c.free(@ptrCast(keys));
        return null;
    };
    keys.kind = found_kind;
    keys.next_session = 1;
    return keys;
}
fn freeEmeSession(session: *EmeSession) void {
    if (session.backend) |backend| if_drm_eme_destroy(backend);
    session.backend = null;
    freeZ(session.key_system);
    freeZ(session.session_id);
    for (session.keys.slice()) |*key| {
        key.kid.deinit();
        if (key.key.items) |kp| _ = c.memset(@ptrCast(kp), 0, key.key.cap);
        key.key.deinit();
        freeZ(key.status);
    }
    session.keys.deinit();
    session.events.deinit();
    freeZ(session.init_data_type);
    c.free(@ptrCast(session));
}
export fn if_wa_eme_keys_destroy(keys: ?*EmeKeys) callconv(.c) void {
    const v = keys orelse return;
    for (v.sessions.slice()) |session| freeEmeSession(session);
    v.sessions.deinit();
    v.server_certificate.deinit();
    freeZ(v.key_system);
    c.free(@ptrCast(v));
}
export fn if_wa_eme_set_server_certificate(keys: ?*EmeKeys, cert: ?[*]const u8, len: usize) callconv(.c) bool {
    const v = keys orelse return false;
    if (len == 0 or cert == null) return false;
    _ = v;
    return false;
}
export fn if_wa_eme_get_status_for_policy(keys: ?*EmeKeys, min_hdcp_version: ?CZ, out_status: *?Z) callconv(.c) c_int {
    out_status.* = null;
    const v = keys orelse return abi.ERR_INVALID;
    ensureKeySystems();
    var hdcp_max: c_int = 0;
    var found = false;
    for (key_systems.slice()) |entry| {
        if ((eq(sl(entry.name), sl(v.key_system)) or (entry.alias != null and eq(sl(entry.alias), sl(v.key_system)))) and entry.available) {
            hdcp_max = entry.hdcp_max;
            found = true;
        }
    }
    if (!found) return abi.ERR_NOT_FOUND;
    const version = sl(min_hdcp_version);
    const required: c_int = if (version.len == 0) 0 else if (eq(version, "1.0")) 10 else if (eq(version, "1.1")) 11 else if (eq(version, "1.2")) 12 else if (eq(version, "1.3")) 13 else if (eq(version, "1.4")) 14 else if (eq(version, "2.0")) 20 else if (eq(version, "2.1")) 21 else if (eq(version, "2.2")) 22 else if (eq(version, "2.3")) 23 else return abi.ERR_INVALID;
    const status: []const u8 = if (required == 0 or hdcp_max >= required) "usable" else "output-restricted";
    out_status.* = dupZ(status) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_eme_create_session(keys: ?*EmeKeys, session_type: ?CZ) callconv(.c) ?*EmeSession {
    const v = keys orelse return null;
    const stype = sl(session_type);
    if (stype.len > 0 and !eq(stype, "temporary") and !eq(stype, "persistent-license") and !eq(stype, "persistent-usage-record")) return null;
    if (stype.len > 0 and !eq(stype, "temporary")) {
        var persistent = false;
        for (key_systems.slice()) |entry| {
            if (eq(sl(entry.name), sl(v.key_system)) or (entry.alias != null and eq(sl(entry.alias), sl(v.key_system)))) persistent = entry.persistent;
        }
        if (!persistent) return null;
    }
    const session = abi.create(EmeSession) orelse return null;
    session.key_system = dupZ(sl(v.key_system)) orelse {
        c.free(@ptrCast(session));
        return null;
    };
    session.kind = v.kind;
    session.session_type_mask = if (eq(stype, "persistent-license")) 2 else if (eq(stype, "persistent-usage-record")) 4 else 1;
    session.expiration_ms = -1;
    var id_buf = Bytes{};
    defer id_buf.deinit();
    _ = id_buf.appendSlice("session-");
    _ = appendI64(&id_buf, v.next_session);
    v.next_session += 1;
    session.session_id = bytesToZ(&id_buf) orelse {
        freeEmeSession(session);
        return null;
    };
    if (!v.sessions.append(session)) {
        freeEmeSession(session);
        return null;
    }
    return session;
}
export fn if_wa_eme_session_id(session: ?*const EmeSession, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = session orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.session_id));
}
fn b64UrlDecode(text: []const u8, out: *Bytes) bool {
    var vals: [4]u8 = undefined;
    var n: usize = 0;
    var seen_pad = false;
    for (text) |ch| {
        if (ch == '=') {
            seen_pad = true;
            continue;
        }
        if (seen_pad) return false;
        const value: ?u8 = if (ch >= 'A' and ch <= 'Z') ch - 'A' else if (ch >= 'a' and ch <= 'z') ch - 'a' + 26 else if (ch >= '0' and ch <= '9') ch - '0' + 52 else if (ch == '-' or ch == '+') 62 else if (ch == '_' or ch == '/') 63 else null;
        vals[n] = value orelse return false;
        n += 1;
        if (n == 4) {
            if (!out.append((vals[0] << 2) | (vals[1] >> 4))) return false;
            if (!out.append((vals[1] << 4) | (vals[2] >> 2))) return false;
            if (!out.append((vals[2] << 6) | vals[3])) return false;
            n = 0;
        }
    }
    if (n == 2) {
        if (!out.append((vals[0] << 2) | (vals[1] >> 4))) return false;
    } else if (n == 3) {
        if (!out.append((vals[0] << 2) | (vals[1] >> 4))) return false;
        if (!out.append((vals[1] << 4) | (vals[2] >> 2))) return false;
    } else if (n == 1) return false;
    return true;
}
fn b64UrlEncode(data: []const u8, out: *Bytes) bool {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    var i: usize = 0;
    while (i < data.len) : (i += 3) {
        const rem = data.len - i;
        const v: u32 = (@as(u32, data[i]) << 16) | (if (rem > 1) @as(u32, data[i + 1]) << 8 else 0) | (if (rem > 2) @as(u32, data[i + 2]) else 0);
        if (!out.append(alphabet[(v >> 18) & 63])) return false;
        if (!out.append(alphabet[(v >> 12) & 63])) return false;
        if (rem > 1 and !out.append(alphabet[(v >> 6) & 63])) return false;
        if (rem > 2 and !out.append(alphabet[v & 63])) return false;
    }
    return true;
}
fn emeQueueEvent(session: *EmeSession, event_json: []const u8) bool {
    if (session.events.len > 262144) {
        var drop: usize = session.events.len - 131072;
        while (drop < session.events.len and session.events.slice()[drop] != '\n') drop += 1;
        if (drop < session.events.len) drop += 1;
        const keep = session.events.len - drop;
        _ = c.memmove(@ptrCast(session.events.items.?), @ptrCast(session.events.items.? + drop), keep);
        session.events.len = keep;
    }
    if (!session.events.appendSlice(event_json)) return false;
    return session.events.append('\n');
}
fn emeGenerateRequestInternal(session: ?*EmeSession, init_data_type: ?CZ, init_data: ?[*]const u8, init_len: usize, out_message: *Bytes, out_message_type: *c_int) c_int {
    out_message.clear();
    out_message_type.* = 0;
    const v = session orelse return abi.ERR_INVALID;
    if (v.closed) return abi.ERR_INVALID;
    if (v.init_data_type != null) return abi.ERR_INVALID;
    if (init_len == 0 or init_data == null) return abi.ERR_INVALID;
    const idt = sl(init_data_type);
    freeZ(v.init_data_type);
    v.init_data_type = dupZ(idt);
    var kids = Vec(Bytes){};
    defer {
        for (kids.slice()) |*kid| kid.deinit();
        kids.deinit();
    }
    const data: []const u8 = if (init_data) |p| p[0..init_len] else "";
    if (v.kind != 0) {
        const init_type: c_int = if (eq(idt, "cenc")) 0 else if (eq(idt, "keyids")) 1 else if (eq(idt, "webm")) 2 else return abi.ERR_UNSUPPORTED;
        var cap: usize = 65536;
        while (true) {
            const raw = c.malloc(cap) orelse return abi.ERR_OOM;
            const message_buf: [*]u8 = @ptrCast(raw);
            var message_len: usize = 0;
            var message_type: c_int = 0;
            var route: DrmRoute = undefined;
            var backend_error: c_int = abi.OK;
            const now_seconds: u64 = @intCast(@max(nowMs(), 0) / 1000);
            const backend = if_drm_eme_open(v.key_system, eme_platform_host, eme_device, eme_host, if (eme_allow_wrapped_chinadrm) 1 else 0, now_seconds, v.session_type_mask, init_type, data.ptr, data.len, message_buf, cap, &message_len, &message_type, &route, &backend_error);
            if (backend == null and backend_error == -39 and message_len > cap and message_len <= 1048576) {
                c.free(raw);
                cap = message_len;
                continue;
            }
            if (backend == null) {
                c.free(raw);
                freeZ(v.init_data_type);
                v.init_data_type = null;
                return if (backend_error != abi.OK) backend_error else abi.ERR_UNSUPPORTED;
            }
            v.backend = backend;
            emeApplyIssuers(backend);
            if (if_drm_eme_session_id(backend)) |backend_id| {
                if (dupZ(sl(backend_id))) |next_id| {
                    freeZ(v.session_id);
                    v.session_id = next_id;
                }
            }
            if (!out_message.appendSlice(message_buf[0..@min(message_len, cap)])) {
                c.free(raw);
                return abi.ERR_OOM;
            }
            c.free(raw);
            out_message_type.* = message_type;
            var event = Bytes{};
            defer event.deinit();
            const type_name: []const u8 = switch (message_type) {
                1 => "license-renewal",
                2 => "license-release",
                3 => "individualization-request",
                else => "license-request",
            };
            if (!event.appendSlice("{\"type\":\"message\",\"messageType\":")) return abi.ERR_OOM;
            if (!waJsonString(&event, type_name)) return abi.ERR_OOM;
            if (!event.appendSlice(",\"messageBase64\":\"")) return abi.ERR_OOM;
            if (!b64UrlEncode(out_message.slice(), &event)) return abi.ERR_OOM;
            if (!event.appendSlice("\"}")) return abi.ERR_OOM;
            if (!emeQueueEvent(v, event.slice())) return abi.ERR_OOM;
            return abi.OK;
        }
    }
    if (eq(idt, "keyids")) {
        var pos: usize = 0;
        while (indexOfFrom(data, "\"", pos)) |start| {
            var end = start + 1;
            while (end < data.len and data[end] != '"') end += 1;
            if (end >= data.len) break;
            const token = data[start + 1 .. end];
            pos = end + 1;
            if (token.len >= 16 and !eq(token, "kids") and !eq(token, "type")) {
                var kid = Bytes{};
                if (b64UrlDecode(token, &kid) and kid.len >= 8) {
                    if (!kids.append(kid)) return abi.ERR_OOM;
                } else kid.deinit();
            }
        }
    } else if (eq(idt, "cenc") or eq(idt, "webm")) {
        var pos: usize = 0;
        while (pos + 8 <= data.len) {
            const box_size: usize = (@as(usize, data[pos]) << 24) | (@as(usize, data[pos + 1]) << 16) | (@as(usize, data[pos + 2]) << 8) | data[pos + 3];
            if (box_size < 8 or pos + box_size > data.len) break;
            if (eq(data[pos + 4 .. pos + 8], "pssh") and box_size >= 32) {
                const version = data[pos + 8];
                var p = pos + 8 + 4 + 16;
                if (version > 0 and p + 4 <= pos + box_size) {
                    const kid_count: usize = (@as(usize, data[p]) << 24) | (@as(usize, data[p + 1]) << 16) | (@as(usize, data[p + 2]) << 8) | data[p + 3];
                    p += 4;
                    var k: usize = 0;
                    while (k < kid_count and p + 16 <= pos + box_size) : (k += 1) {
                        var kid = Bytes{};
                        if (!kid.appendSlice(data[p .. p + 16])) return abi.ERR_OOM;
                        if (!kids.append(kid)) return abi.ERR_OOM;
                        p += 16;
                    }
                }
                if (kids.len == 0) {
                    var kid = Bytes{};
                    if (!kid.appendSlice(data[pos + 12 .. pos + 28])) return abi.ERR_OOM;
                    if (!kids.append(kid)) return abi.ERR_OOM;
                }
            }
            pos += box_size;
        }
    } else if (eq(idt, "sinf") or eq(idt, "skd")) {
        var kid = Bytes{};
        if (!kid.appendSlice(data)) return abi.ERR_OOM;
        if (!kids.append(kid)) return abi.ERR_OOM;
    } else return abi.ERR_UNSUPPORTED;
    var generated_message = Bytes{};
    defer generated_message.deinit();
    if (v.kind == 0) {
        if (!generated_message.appendSlice("{\"kids\":[")) return abi.ERR_OOM;
        for (kids.slice(), 0..) |kid, i| {
            if (i > 0 and !generated_message.append(',')) return abi.ERR_OOM;
            if (!generated_message.append('"')) return abi.ERR_OOM;
            if (!b64UrlEncode(kid.slice(), &generated_message)) return abi.ERR_OOM;
            if (!generated_message.append('"')) return abi.ERR_OOM;
        }
        if (!generated_message.appendSlice("],\"type\":\"temporary\"}")) return abi.ERR_OOM;
    } else {
        if (!generated_message.appendSlice("{\"keySystem\":")) return abi.ERR_OOM;
        if (!waJsonString(&generated_message, sl(v.key_system))) return abi.ERR_OOM;
        if (!generated_message.appendSlice(",\"initDataType\":")) return abi.ERR_OOM;
        if (!waJsonString(&generated_message, idt)) return abi.ERR_OOM;
        if (!generated_message.appendSlice(",\"kids\":[")) return abi.ERR_OOM;
        for (kids.slice(), 0..) |kid, i| {
            if (i > 0 and !generated_message.append(',')) return abi.ERR_OOM;
            if (!generated_message.append('"')) return abi.ERR_OOM;
            if (!b64UrlEncode(kid.slice(), &generated_message)) return abi.ERR_OOM;
            if (!generated_message.append('"')) return abi.ERR_OOM;
        }
        if (!generated_message.appendSlice("]}")) return abi.ERR_OOM;
    }
    var event = Bytes{};
    defer event.deinit();
    if (!event.appendSlice("{\"type\":\"message\",\"messageType\":\"license-request\",\"message\":")) return abi.ERR_OOM;
    if (!waJsonString(&event, generated_message.slice())) return abi.ERR_OOM;
    if (!event.append('}')) return abi.ERR_OOM;
    if (!emeQueueEvent(v, event.slice())) return abi.ERR_OOM;
    if (!out_message.appendSlice(generated_message.slice())) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_eme_session_generate_request(session: ?*EmeSession, init_data_type: ?CZ, init_data: ?[*]const u8, init_len: usize, out_message: *?Z) callconv(.c) c_int {
    out_message.* = null;
    var message = Bytes{};
    defer message.deinit();
    var message_type: c_int = 0;
    const rc = emeGenerateRequestInternal(session, init_data_type, init_data, init_len, &message, &message_type);
    if (rc != abi.OK) return rc;
    out_message.* = dupZ(message.slice()) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_eme_session_generate_request_ex(session: ?*EmeSession, init_data_type: ?CZ, init_data: ?[*]const u8, init_len: usize, out_message: ?*?[*]u8, out_len: ?*usize, out_message_type: ?*c_int) callconv(.c) c_int {
    const out = out_message orelse return abi.ERR_INVALID;
    out.* = null;
    if (out_len) |len| len.* = 0;
    if (out_message_type) |kind| kind.* = 0;
    var message = Bytes{};
    defer message.deinit();
    var message_type: c_int = 0;
    const rc = emeGenerateRequestInternal(session, init_data_type, init_data, init_len, &message, &message_type);
    if (rc != abi.OK) return rc;
    const raw = c.malloc(if (message.len == 0) 1 else message.len) orelse return abi.ERR_OOM;
    const bytes: [*]u8 = @ptrCast(raw);
    if (message.len > 0) _ = c.memcpy(@ptrCast(bytes), @ptrCast(message.slice().ptr), message.len);
    out.* = bytes;
    if (out_len) |len| len.* = message.len;
    if (out_message_type) |kind| kind.* = message_type;
    return abi.OK;
}
export fn if_wa_eme_session_load_ex(session: ?*EmeSession, session_id: ?CZ, out_message: ?*?[*]u8, out_len: ?*usize, out_message_type: ?*c_int) callconv(.c) c_int {
    const v = session orelse return abi.ERR_INVALID;
    const out = out_message orelse return abi.ERR_INVALID;
    out.* = null;
    if (out_len) |len| len.* = 0;
    if (out_message_type) |kind| kind.* = 0;
    if (v.closed or v.init_data_type != null or v.backend != null or v.session_type_mask == 1) return abi.ERR_INVALID;
    const id = sl(session_id);
    if (id.len == 0) return abi.ERR_INVALID;
    if (v.kind == 0) return abi.ERR_UNSUPPORTED;
    var cap: usize = 65536;
    while (true) {
        const raw = c.malloc(cap) orelse return abi.ERR_OOM;
        const message_buf: [*]u8 = @ptrCast(raw);
        var message_len: usize = 0;
        var message_type: c_int = 0;
        var route: DrmRoute = undefined;
        var backend_error: c_int = abi.OK;
        const now_seconds: u64 = @intCast(@max(nowMs(), 0) / 1000);
        const backend = if_drm_eme_load(v.key_system, eme_platform_host, eme_device, eme_host, eme_storage, if (eme_allow_wrapped_chinadrm) 1 else 0, now_seconds, session_id, message_buf, cap, &message_len, &message_type, &route, &backend_error);
        if (backend == null and backend_error == -39 and message_len > cap and message_len <= 1048576) {
            c.free(raw);
            cap = message_len;
            continue;
        }
        if (backend == null) {
            c.free(raw);
            return if (backend_error != abi.OK) backend_error else abi.ERR_NOT_FOUND;
        }
        v.backend = backend;
        v.init_data_type = dupZ("load");
        freeZ(v.session_id);
        v.session_id = dupZ(id) orelse return abi.ERR_OOM;
        const message_copy = c.malloc(if (message_len == 0) 1 else message_len) orelse {
            c.free(raw);
            return abi.ERR_OOM;
        };
        const bytes: [*]u8 = @ptrCast(message_copy);
        if (message_len > 0) _ = c.memcpy(@ptrCast(bytes), @ptrCast(message_buf), @min(message_len, cap));
        c.free(raw);
        out.* = bytes;
        if (out_len) |len| len.* = message_len;
        if (out_message_type) |kind| kind.* = message_type;
        if (message_len > 0) {
            var event = Bytes{};
            defer event.deinit();
            const type_name: []const u8 = switch (message_type) {
                1 => "license-renewal",
                2 => "license-release",
                3 => "individualization-request",
                else => "license-request",
            };
            if (event.appendSlice("{\"type\":\"message\",\"messageType\":") and waJsonString(&event, type_name) and event.appendSlice(",\"messageBase64\":\"") and b64UrlEncode(bytes[0..message_len], &event) and event.appendSlice("\"}")) {
                _ = emeQueueEvent(v, event.slice());
            }
        }
        _ = emeQueueEvent(v, "{\"type\":\"keystatuseschange\"}");
        return abi.OK;
    }
}
export fn if_wa_eme_session_update(session: ?*EmeSession, response: ?[*]const u8, response_len: usize) callconv(.c) c_int {
    const v = session orelse return abi.ERR_INVALID;
    if (v.closed) return abi.ERR_INVALID;
    if (v.init_data_type == null) return abi.ERR_INVALID;
    if (response_len == 0 or response == null) return abi.ERR_INVALID;
    const data: []const u8 = if (response) |p| p[0..response_len] else "";
    if (v.kind != 0) {
        const backend = v.backend orelse return abi.ERR_INVALID;
        const rc = if_drm_eme_update(backend, data.ptr, data.len);
        if (rc != abi.OK) return rc;
        if (!emeQueueEvent(v, "{\"type\":\"keystatuseschange\"}")) return abi.ERR_OOM;
        return abi.OK;
    }
    var pos: usize = 0;
    var added: usize = 0;
    while (indexOfFrom(data, "\"kty\"", pos)) |kty_pos| {
        const object_start = if (std.mem.lastIndexOf(u8, data[0..kty_pos], "{")) |s| s else kty_pos;
        var kid_field = jsonExtractField(data[object_start..], "kid");
        defer kid_field.text.deinit();
        var k_field = jsonExtractField(data[object_start..], "k");
        defer k_field.text.deinit();
        pos = kty_pos + 5;
        if (!kid_field.found or !k_field.found) continue;
        var kid = Bytes{};
        var key = Bytes{};
        if (!b64UrlDecode(kid_field.text.slice(), &kid) or !b64UrlDecode(k_field.text.slice(), &key)) {
            kid.deinit();
            key.deinit();
            continue;
        }
        var replaced = false;
        for (v.keys.slice()) |*existing| {
            if (eq(existing.kid.slice(), kid.slice())) {
                existing.key.deinit();
                existing.key = key;
                freeZ(existing.status);
                existing.status = dupZ("usable") orelse return abi.ERR_OOM;
                replaced = true;
            }
        }
        if (replaced) {
            kid.deinit();
        } else {
            const entry = EmeKey{ .kid = kid, .key = key, .status = dupZ("usable") orelse return abi.ERR_OOM };
            if (!v.keys.append(entry)) return abi.ERR_OOM;
        }
        added += 1;
    }
    if (added == 0) return abi.ERR_PARSE;
    if (!emeQueueEvent(v, "{\"type\":\"keystatuseschange\"}")) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_eme_session_key_statuses(session: ?*const EmeSession, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = session orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    if (v.backend) |backend| {
        var entries: [16]DrmKeyStatusEntry = undefined;
        var count: usize = 0;
        const rc = if_drm_eme_session_keys(@constCast(backend), &entries, entries.len, &count);
        if (rc == abi.OK) {
            const status_names = [_][]const u8{ "usable", "internal-error", "expired", "output-restricted", "output-downscaled", "status-pending", "released" };
            for (0..@min(count, entries.len)) |i| {
                if (i > 0 and !buf.append(',')) return abi.ERR_OOM;
                if (!buf.appendSlice("{\"keyId\":\"")) return abi.ERR_OOM;
                if (!b64UrlEncode(entries[i].kid[0..@min(entries[i].kid_len, 16)], &buf)) return abi.ERR_OOM;
                if (!buf.appendSlice("\",\"status\":")) return abi.ERR_OOM;
                const status = if (entries[i].status >= 0 and entries[i].status < status_names.len) status_names[@intCast(entries[i].status)] else "internal-error";
                if (!waJsonString(&buf, status)) return abi.ERR_OOM;
                if (!buf.append('}')) return abi.ERR_OOM;
            }
        }
    } else {
        for (v.keys.slice(), 0..) |key, i| {
            if (i > 0 and !buf.append(',')) return abi.ERR_OOM;
            if (!buf.appendSlice("{\"keyId\":\"")) return abi.ERR_OOM;
            if (!b64UrlEncode(key.kid.slice(), &buf)) return abi.ERR_OOM;
            if (!buf.appendSlice("\",\"status\":")) return abi.ERR_OOM;
            if (!waJsonString(&buf, sl(key.status))) return abi.ERR_OOM;
            if (!buf.append('}')) return abi.ERR_OOM;
        }
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_eme_session_drain_events(session: ?*EmeSession, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = session orelse return abi.ERR_INVALID;
    out.* = dupZ(v.events.slice()) orelse return abi.ERR_OOM;
    v.events.clear();
    return abi.OK;
}
export fn if_wa_eme_session_close(session: ?*EmeSession) callconv(.c) c_int {
    const v = session orelse return abi.ERR_INVALID;
    if (v.backend) |backend| {
        const rc = if_drm_eme_close(backend);
        if (rc != abi.OK) return rc;
    }
    v.closed = true;
    for (v.keys.slice()) |*key| {
        if (key.key.items) |kp| _ = c.memset(@ptrCast(kp), 0, key.key.cap);
        key.key.len = 0;
        freeZ(key.status);
        key.status = dupZ("released") orelse return abi.ERR_OOM;
    }
    if (!emeQueueEvent(v, "{\"type\":\"keystatuseschange\"}")) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_eme_session_remove_ex(session: ?*EmeSession, out_message: ?*?[*]u8, out_len: ?*usize, out_message_type: ?*c_int) callconv(.c) c_int {
    const v = session orelse return abi.ERR_INVALID;
    const out = out_message orelse return abi.ERR_INVALID;
    out.* = null;
    if (out_len) |len| len.* = 0;
    if (out_message_type) |kind| kind.* = 2;
    if (v.closed) return abi.ERR_INVALID;
    if (v.backend) |backend| {
        var cap: usize = 65536;
        while (true) {
            const raw = c.malloc(cap) orelse return abi.ERR_OOM;
            const message_buf: [*]u8 = @ptrCast(raw);
            var message_len: usize = 0;
            var message_type: c_int = 2;
            const rc = if_drm_eme_remove_ex(backend, message_buf, cap, &message_len, &message_type);
            if (rc == -39 and message_len > cap and message_len <= 1048576) {
                c.free(raw);
                cap = message_len;
                continue;
            }
            if (rc != abi.OK) {
                c.free(raw);
                return rc;
            }
            out.* = message_buf;
            if (out_len) |len| len.* = message_len;
            if (out_message_type) |kind| kind.* = message_type;
            v.closed = true;
            if (message_len > 0) {
                var event = Bytes{};
                defer event.deinit();
                if (event.appendSlice("{\"type\":\"message\",\"messageType\":\"license-release\",\"messageBase64\":\"") and b64UrlEncode(message_buf[0..message_len], &event) and event.appendSlice("\"}")) {
                    _ = emeQueueEvent(v, event.slice());
                }
            }
            _ = emeQueueEvent(v, "{\"type\":\"keystatuseschange\"}");
            return abi.OK;
        }
    }
    if (v.kind != 0) return abi.ERR_INVALID;
    const text = "{\"type\":\"license-release\"}";
    const raw = c.malloc(text.len) orelse return abi.ERR_OOM;
    const bytes: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(@ptrCast(bytes), @ptrCast(text.ptr), text.len);
    out.* = bytes;
    if (out_len) |len| len.* = text.len;
    v.closed = true;
    _ = emeQueueEvent(v, "{\"type\":\"keystatuseschange\"}");
    return abi.OK;
}
export fn if_wa_eme_session_remove(session: ?*EmeSession, out_message: *?Z) callconv(.c) c_int {
    out_message.* = null;
    var message: ?[*]u8 = null;
    var message_len: usize = 0;
    var message_type: c_int = 0;
    const rc = if_wa_eme_session_remove_ex(session, &message, &message_len, &message_type);
    if (rc != abi.OK) return rc;
    defer c.free(@ptrCast(message));
    const bytes = message orelse return abi.ERR_OOM;
    out_message.* = dupZ(bytes[0..message_len]) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_eme_session_expiration(session: ?*const EmeSession) callconv(.c) i64 {
    const v = session orelse return -1;
    return v.expiration_ms;
}
const std = @import("std");
extern fn if_aes_ctr_crypt(key: ?[*]const u8, key_len: usize, counter: ?[*]const u8, counter_bits: usize, input: ?[*]const u8, out: ?[*]u8, len: usize) c_int;
fn aes128EncryptBlock(key: *const [16]u8, input: *const [16]u8, out: *[16]u8) void {
    const zeros: [16]u8 = @splat(0);
    _ = if_aes_ctr_crypt(key, 16, input, 128, &zeros, out, 16);
}
export fn if_wa_eme_decrypt_sample(session: ?*EmeSession, kid: ?[*]const u8, kid_len: usize, iv: ?[*]const u8, iv_len: usize, data: ?[*]const u8, data_len: usize, pattern_crypt_blocks: usize, pattern_skip_blocks: usize, out: ?[*]u8) callconv(.c) c_int {
    const v = session orelse return abi.ERR_INVALID;
    const kid_ptr = kid orelse return abi.ERR_INVALID;
    const iv_ptr = iv orelse return abi.ERR_INVALID;
    const data_ptr = data orelse return abi.ERR_INVALID;
    const out_ptr = out orelse return abi.ERR_INVALID;
    if (kid_len == 0 or iv_len == 0 or iv_len > 16) return abi.ERR_INVALID;
    if (pattern_crypt_blocks > 255 or pattern_skip_blocks > 255) return abi.ERR_INVALID;
    if (v.kind != 0) {
        const backend = v.backend orelse return abi.ERR_INVALID;
        const scheme: u32 = if (pattern_crypt_blocks > 0 or pattern_skip_blocks > 0) 2 else 1;
        var plan: c_int = 0;
        var can_read = false;
        var secure_only = false;
        if (if_wa_eme_decrypt_plan(v.key_system, scheme, &plan, &can_read, &secure_only) == abi.OK and secure_only and !can_read) return abi.ERR_UNSUPPORTED;
        return if_drm_eme_decrypt(backend, kid_ptr, kid_len, iv_ptr, iv_len, scheme, @intCast(pattern_crypt_blocks), @intCast(pattern_skip_blocks), data_ptr, out_ptr, data_len, null, 0);
    }
    var found_key: ?[]const u8 = null;
    for (v.keys.slice()) |key| {
        if (eq(key.kid.slice(), kid_ptr[0..kid_len])) found_key = key.key.slice();
    }
    const key_bytes = found_key orelse return abi.ERR_NOT_FOUND;
    if (key_bytes.len != 16) return abi.ERR_INVALID;
    var key: [16]u8 = undefined;
    _ = c.memcpy(&key, key_bytes.ptr, 16);
    var counter: [16]u8 = undefined;
    _ = c.memset(&counter, 0, 16);
    const iv_copy = @min(iv_len, 16);
    _ = c.memcpy(&counter, iv_ptr, iv_copy);
    var pos: usize = 0;
    var block_index: usize = 0;
    while (pos < data_len) {
        const in_pattern = pattern_crypt_blocks == 0 or (block_index % (pattern_crypt_blocks + pattern_skip_blocks)) < pattern_crypt_blocks;
        const take = @min(@as(usize, 16), data_len - pos);
        if (in_pattern) {
            var keystream: [16]u8 = undefined;
            aes128EncryptBlock(&key, &counter, &keystream);
            var j: usize = 0;
            while (j < take) : (j += 1) out_ptr[pos + j] = data_ptr[pos + j] ^ keystream[j];
            var carry: usize = 16;
            while (carry > 0) {
                carry -= 1;
                counter[carry] +%= 1;
                if (counter[carry] != 0) break;
            }
        } else {
            _ = c.memcpy(out_ptr + pos, data_ptr + pos, take);
        }
        pos += take;
        block_index += 1;
    }
    return abi.OK;
}
const MseRange = struct { start: f64, end: f64 };
pub const MseSourceBuffer = struct {
    mime_type: Z,
    mode: c_int = 0,
    updating: bool = false,
    timestamp_offset: f64 = 0,
    append_window_start: f64 = 0,
    append_window_end: f64 = 1e30,
    ranges: Vec(MseRange) = .{},
    bytes: Bytes = .{},
    init_received: bool = false,
    segment_count: usize = 0,
    quota: usize = 64 * 1024 * 1024,
    events: Bytes = .{},
    next_append_time: f64 = 0,
    track_ids: [16]u32 = .{0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0},
    track_timescales: [16]u32 = .{0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0},
    track_default_durations: [16]u32 = .{0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0},
    track_count: usize = 0,
    webm_scale: u64 = 1000000,
    webm_track_ids: [16]u64 = .{0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0},
    webm_default_durations: [16]u64 = .{0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0},
    webm_track_count: usize = 0,
};
pub const MseMediaSource = struct {
    ready_state: c_int = 0,
    duration: f64 = -1,
    buffers: Vec(*MseSourceBuffer) = .{},
    events: Bytes = .{},
};
fn mseCodecKind(token: []const u8) []const u8 {
    if (token.len == 4 and (ciEq(token, "avc1") or ciEq(token, "avc3"))) return "avc";
    if (token.len == 11 and (ciStartsWith(token, "avc1.") or ciStartsWith(token, "avc3."))) {
        for (token[5..]) |ch| {
            const hex = (ch >= '0' and ch <= '9') or (ch >= 'a' and ch <= 'f') or (ch >= 'A' and ch <= 'F');
            if (!hex) return "";
        }
        return "avc";
    }
    if (ciEq(token, "mp4a")) return "mp4a";
    if (ciStartsWith(token, "mp4a.40.")) {
        const tail = token[8..];
        const tails = [_][]const u8{ "2", "02", "5", "05", "29", "42" };
        for (tails) |t| if (eq(tail, t)) return "mp4a";
        return "";
    }
    if (ciEq(token, "vorbis")) return "vorbis";
    if (ciEq(token, "vp8") or ciEq(token, "vp8.0")) return "vp8";
    if (ciEq(token, "vp9") or ciStartsWith(token, "vp09.") or ciStartsWith(token, "vp9.")) return "vp9";
    if (ciEq(token, "opus")) return "opus";
    if (ciEq(token, "flac")) return "flac";
    if (ciEq(token, "mp3")) return "mp3";
    return "";
}
export fn if_wa_mse_is_type_supported(mime_type: ?CZ) callconv(.c) bool {
    const mime = trimHttp(sl(mime_type));
    const containers = [_][]const u8{ "video/mp4", "audio/mp4", "video/webm", "audio/webm", "audio/ogg", "video/ogg", "audio/mpeg", "audio/flac", "audio/aac", "video/mp2t" };
    const allowed = [_][]const []const u8{
        &[_][]const u8{ "avc", "mp4a", "vp9" },
        &[_][]const u8{"mp4a"},
        &[_][]const u8{ "vp8", "vp9", "vorbis", "opus" },
        &[_][]const u8{ "vorbis", "opus" },
        &[_][]const u8{ "vorbis", "opus", "flac" },
        &[_][]const u8{ "vp8", "vp9", "vorbis", "opus" },
        &[_][]const u8{"mp3"},
        &[_][]const u8{"flac"},
        &[_][]const u8{"mp4a"},
        &[_][]const u8{ "avc", "mp4a" },
    };
    for (containers, 0..) |prefix, ci| {
        if (mime.len >= prefix.len and ciEq(mime[0..prefix.len], prefix) and (mime.len == prefix.len or mime[prefix.len] == ';' or mime[prefix.len] == ' ' or mime[prefix.len] == '\t')) {
            if (indexOf(mime, "codecs=")) |idx| {
                const codecs = mime[idx + 7 ..];
                var pos: usize = 0;
                var any = false;
                while (pos < codecs.len) {
                    while (pos < codecs.len and (codecs[pos] == ' ' or codecs[pos] == '"' or codecs[pos] == ',')) pos += 1;
                    const start = pos;
                    while (pos < codecs.len and codecs[pos] != ',' and codecs[pos] != '"' and codecs[pos] != ';') pos += 1;
                    var end = pos;
                    while (end > start and codecs[end - 1] == ' ') end -= 1;
                    if (end <= start) continue;
                    any = true;
                    const kind = mseCodecKind(codecs[start..end]);
                    if (kind.len == 0) return false;
                    var ok = false;
                    for (allowed[ci]) |codec| {
                        if (eq(kind, codec)) ok = true;
                    }
                    if (!ok) return false;
                }
                return any;
            }
            return true;
        }
    }
    return false;
}
export fn if_wa_mse_new() callconv(.c) ?*MseMediaSource {
    const source = abi.create(MseMediaSource) orelse return null;
    source.duration = -1;
    return source;
}
export fn if_wa_mse_destroy(source: ?*MseMediaSource) callconv(.c) void {
    const v = source orelse return;
    for (v.buffers.slice()) |buffer| {
        freeZ(buffer.mime_type);
        buffer.ranges.deinit();
        buffer.bytes.deinit();
        buffer.events.deinit();
        c.free(@ptrCast(buffer));
    }
    v.buffers.deinit();
    v.events.deinit();
    c.free(@ptrCast(v));
}
export fn if_wa_mse_open(source: ?*MseMediaSource) callconv(.c) c_int {
    const v = source orelse return abi.ERR_INVALID;
    v.ready_state = 1;
    if (!mseEvent(&v.events, "sourceopen\n")) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_mse_ready_state(source: ?*const MseMediaSource) callconv(.c) c_int {
    const v = source orelse return -1;
    return v.ready_state;
}
export fn if_wa_mse_add_source_buffer(source: ?*MseMediaSource, mime_type: ?CZ) callconv(.c) ?*MseSourceBuffer {
    const v = source orelse return null;
    if (v.ready_state != 1) return null;
    if (!if_wa_mse_is_type_supported(mime_type)) return null;
    const buffer = abi.create(MseSourceBuffer) orelse return null;
    buffer.quota = 64 * 1024 * 1024;
    buffer.append_window_end = 1e30;
    buffer.mime_type = dupZ(sl(mime_type)) orelse {
        c.free(@ptrCast(buffer));
        return null;
    };
    if (!v.buffers.append(buffer)) {
        freeZ(buffer.mime_type);
        c.free(@ptrCast(buffer));
        return null;
    }
    if (!mseEvent(&v.events, "addsourcebuffer\n")) return null;
    return buffer;
}
export fn if_wa_mse_remove_source_buffer(source: ?*MseMediaSource, buffer_in: ?*MseSourceBuffer) callconv(.c) c_int {
    const v = source orelse return abi.ERR_INVALID;
    const target = buffer_in orelse return abi.ERR_INVALID;
    for (v.buffers.slice(), 0..) |buffer, i| {
        if (buffer == target) {
            v.buffers.removeAt(i);
            freeZ(buffer.mime_type);
            buffer.ranges.deinit();
            buffer.bytes.deinit();
            buffer.events.deinit();
            c.free(@ptrCast(buffer));
            if (!mseEvent(&v.events, "removesourcebuffer\n")) return abi.ERR_OOM;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_wa_mse_source_buffer_count(source: ?*const MseMediaSource) callconv(.c) usize {
    const v = source orelse return 0;
    return v.buffers.len;
}
export fn if_wa_mse_set_duration(source: ?*MseMediaSource, duration: f64) callconv(.c) c_int {
    const v = source orelse return abi.ERR_INVALID;
    if (!(duration >= 0)) return abi.ERR_INVALID;
    if (v.ready_state == 0) return abi.ERR_INVALID;
    v.duration = duration;
    if (!mseEvent(&v.events, "durationchange\n")) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_mse_duration(source: ?*const MseMediaSource) callconv(.c) f64 {
    const v = source orelse return -1;
    if (v.duration >= 0) return v.duration;
    var max_end: f64 = 0;
    for (v.buffers.slice()) |buffer| {
        for (buffer.ranges.slice()) |range| {
            if (range.end > max_end) max_end = range.end;
        }
    }
    return max_end;
}
export fn if_wa_mse_end_of_stream(source: ?*MseMediaSource, error_name: ?CZ) callconv(.c) c_int {
    const v = source orelse return abi.ERR_INVALID;
    if (v.ready_state != 1) return abi.ERR_INVALID;
    for (v.buffers.slice()) |buffer| {
        if (buffer.updating) return abi.ERR_INVALID;
    }
    if (error_name) |err_name| {
        const err_text = sl(err_name);
        if (err_text.len > 0 and !eq(err_text, "network") and !eq(err_text, "decode")) return abi.ERR_INVALID;
    }
    v.ready_state = 2;
    if (!mseEvent(&v.events, "sourceended\n")) return abi.ERR_OOM;
    return abi.OK;
}
fn mseEvent(events: *Bytes, text: []const u8) bool {
    if (events.len > 65536) {
        const drop = events.len - 32768;
        var i: usize = 0;
        while (i + drop < events.len) : (i += 1) {
            events.items.?[i] = events.slice()[i + drop];
        }
        events.len -= drop;
    }
    return events.appendSlice(text);
}
fn mseRangeLess(_: void, a: MseRange, b: MseRange) bool {
    return a.start < b.start;
}
fn mseMergeRanges(buffer: *MseSourceBuffer) void {
    var sorted = true;
    if (buffer.ranges.len > 1) {
        var si: usize = 1;
        while (si < buffer.ranges.len) : (si += 1) {
            if (buffer.ranges.slice()[si].start < buffer.ranges.slice()[si - 1].start) {
                sorted = false;
                break;
            }
        }
    }
    if (!sorted) stableSort(MseRange, buffer.ranges.slice(), void, {}, mseRangeLess);
    var write: usize = 0;
    var read: usize = 0;
    while (read < buffer.ranges.len) : (read += 1) {
        const range = buffer.ranges.slice()[read];
        if (write > 0 and range.start <= buffer.ranges.items.?[write - 1].end + 0.001) {
            if (range.end > buffer.ranges.items.?[write - 1].end) buffer.ranges.items.?[write - 1].end = range.end;
        } else {
            buffer.ranges.items.?[write] = range;
            write += 1;
        }
    }
    buffer.ranges.len = write;
}

fn mseU32(data: []const u8, pos: usize) u32 {
    if (pos + 4 > data.len) return 0;
    return (@as(u32, data[pos]) << 24) | (@as(u32, data[pos + 1]) << 16) | (@as(u32, data[pos + 2]) << 8) | data[pos + 3];
}
fn mseU64(data: []const u8, pos: usize) u64 {
    return (@as(u64, mseU32(data, pos)) << 32) | mseU32(data, pos + 4);
}
fn mseTrackIndex(buffer: *MseSourceBuffer, track_id: u32) usize {
    for (0..buffer.track_count) |i| {
        if (buffer.track_ids[i] == track_id) return i;
    }
    if (buffer.track_count >= 16) return 15;
    const idx = buffer.track_count;
    buffer.track_count += 1;
    buffer.track_ids[idx] = track_id;
    return idx;
}
const MseDemux = struct { init: bool = false, err: bool = false, ranges: Vec(MseRange) = .{} };
const Mp4Ctx = struct { track_id: u32 = 0, timescale: u32 = 0, default_duration: u32 = 0, decode_time: u64 = 0, duration: u64 = 0 };
fn mseWalkMp4(buffer: *MseSourceBuffer, data: []const u8, start: usize, end: usize, ctx: *Mp4Ctx, result: *MseDemux) void {
    var pos = start;
    while (pos + 8 <= end and pos + 8 <= data.len) {
        var size: u64 = mseU32(data, pos);
        const typ = data[pos + 4 .. pos + 8];
        var header: usize = 8;
        if (size == 1) {
            if (pos + 16 > end) {
                result.err = true;
                return;
            }
            size = mseU64(data, pos + 8);
            header = 16;
        } else if (size == 0) size = end - pos;
        if (size < header or pos + size > end) {
            result.err = true;
            return;
        }
        const body = pos + header;
        const box_end: usize = @intCast(pos + size);
        if (eq(typ, "ftyp") or eq(typ, "styp")) {
            result.init = true;
        } else if (eq(typ, "moov")) {
            result.init = true;
            var child = Mp4Ctx{};
            mseWalkMp4(buffer, data, body, box_end, &child, result);
        } else if (eq(typ, "trak")) {
            var child = Mp4Ctx{};
            mseWalkMp4(buffer, data, body, box_end, &child, result);
            if (child.track_id != 0 and child.timescale != 0) {
                const idx = mseTrackIndex(buffer, child.track_id);
                buffer.track_timescales[idx] = child.timescale;
            }
        } else if (eq(typ, "tkhd")) {
            ctx.track_id = if (data[body] == 1) mseU32(data, body + 20) else mseU32(data, body + 12);
        } else if (eq(typ, "mdia") or eq(typ, "minf") or eq(typ, "stbl") or eq(typ, "mvex") or eq(typ, "moof")) {
            mseWalkMp4(buffer, data, body, box_end, ctx, result);
        } else if (eq(typ, "mdhd")) {
            ctx.timescale = if (data[body] == 1) mseU32(data, body + 20) else mseU32(data, body + 12);
        } else if (eq(typ, "trex")) {
            const idx = mseTrackIndex(buffer, mseU32(data, body + 4));
            buffer.track_default_durations[idx] = mseU32(data, body + 12);
        } else if (eq(typ, "traf")) {
            var child = Mp4Ctx{};
            mseWalkMp4(buffer, data, body, box_end, &child, result);
            if (child.track_id != 0 and child.duration > 0) {
                const idx = mseTrackIndex(buffer, child.track_id);
                const timescale: f64 = if (buffer.track_timescales[idx] != 0) @floatFromInt(buffer.track_timescales[idx]) else 90000;
                const start_time: f64 = @as(f64, @floatFromInt(child.decode_time)) / timescale;
                const dur: f64 = @as(f64, @floatFromInt(child.duration)) / timescale;
                _ = result.ranges.append(.{ .start = start_time, .end = start_time + dur });
            }
        } else if (eq(typ, "tfhd")) {
            const flags: u32 = (@as(u32, data[body + 1]) << 16) | (@as(u32, data[body + 2]) << 8) | data[body + 3];
            var p = body + 4;
            ctx.track_id = mseU32(data, p);
            p += 4;
            if ((flags & 0x000001) != 0) p += 8;
            if ((flags & 0x000002) != 0) p += 4;
            if ((flags & 0x000008) != 0) {
                ctx.default_duration = mseU32(data, p);
                p += 4;
            }
        } else if (eq(typ, "tfdt")) {
            ctx.decode_time = if (data[body] == 1) mseU64(data, body + 4) else mseU32(data, body + 4);
        } else if (eq(typ, "trun")) {
            const flags: u32 = (@as(u32, data[body + 1]) << 16) | (@as(u32, data[body + 2]) << 8) | data[body + 3];
            const sample_count = mseU32(data, body + 4);
            var q = body + 8;
            if ((flags & 0x000001) != 0) q += 4;
            if ((flags & 0x000004) != 0) q += 4;
            var fallback = ctx.default_duration;
            if (fallback == 0 and ctx.track_id != 0) {
                const idx = mseTrackIndex(buffer, ctx.track_id);
                fallback = buffer.track_default_durations[idx];
            }
            var total: u64 = 0;
            var i: u32 = 0;
            while (i < sample_count) : (i += 1) {
                var dur = fallback;
                if ((flags & 0x000100) != 0) {
                    dur = mseU32(data, q);
                    q += 4;
                }
                if ((flags & 0x000200) != 0) q += 4;
                if ((flags & 0x000400) != 0) q += 4;
                if ((flags & 0x000800) != 0) q += 4;
                total += dur;
            }
            ctx.duration += total;
        } else if (eq(typ, "sidx")) {
            const version = data[body];
            const timescale = mseU32(data, body + 8);
            const earliest: u64 = if (version == 1) mseU64(data, body + 12) else mseU32(data, body + 12);
            const ref_pos = body + (if (version == 1) @as(usize, 28) else 20);
            if (ref_pos + 2 <= box_end) {
                const ref_count: usize = (@as(usize, data[ref_pos]) << 8) | data[ref_pos + 1];
                var total: u64 = 0;
                var r: usize = 0;
                while (r < ref_count) : (r += 1) {
                    const entry = ref_pos + 2 + r * 12;
                    if (entry + 12 > box_end) break;
                    total += mseU32(data, entry + 4);
                }
                if (timescale > 0 and total > 0) {
                    const ts: f64 = @floatFromInt(timescale);
                    _ = result.ranges.append(.{ .start = @as(f64, @floatFromInt(earliest)) / ts, .end = @as(f64, @floatFromInt(earliest + total)) / ts });
                }
            }
        }
        pos = box_end;
    }
}
fn ebmlVint(data: []const u8, pos: usize, keep_marker: bool, out_value: *u64, out_len: *usize, out_unknown: *bool) bool {
    if (pos >= data.len or data[pos] == 0) return false;
    var length: usize = 1;
    var mask: u8 = 0x80;
    while (length <= 8 and (data[pos] & mask) == 0) {
        length += 1;
        mask >>= 1;
    }
    if (length > 8 or pos + length > data.len) return false;
    var value: u64 = if (keep_marker) data[pos] else data[pos] & (mask - 1);
    var i: usize = 1;
    while (i < length) : (i += 1) value = value * 256 + data[pos + i];
    out_value.* = value;
    out_len.* = length;
    out_unknown.* = !keep_marker and value == (@as(u64, 1) << @intCast(7 * length)) - 1;
    return true;
}
fn ebmlUint(data: []const u8, start: usize, end: usize) u64 {
    var value: u64 = 0;
    var i = start;
    while (i < end) : (i += 1) value = value * 256 + data[i];
    return value;
}
const WebmBlock = struct { track: u64, time: f64, duration: f64 };
const WebmCtx = struct { number: u64 = 0, default_duration: u64 = 0, block_duration: f64 = 0 };
fn mseWalkWebm(buffer: *MseSourceBuffer, data: []const u8, start: usize, end: usize, ctx: *WebmCtx, cluster_time: *u64, blocks: *Vec(WebmBlock), result: *MseDemux) void {
    var pos = start;
    while (pos < end) {
        var id: u64 = 0;
        var id_len: usize = 0;
        var unknown = false;
        if (!ebmlVint(data, pos, true, &id, &id_len, &unknown)) {
            result.err = true;
            return;
        }
        var size: u64 = 0;
        var size_len: usize = 0;
        if (!ebmlVint(data, pos + id_len, false, &size, &size_len, &unknown)) {
            result.err = true;
            return;
        }
        const body = pos + id_len + size_len;
        const box_end: usize = if (unknown) end else @min(end, body + @as(usize, @intCast(size)));
        if (!unknown and body + size > end) {
            result.err = true;
            return;
        }
        switch (id) {
            0x1A45DFA3 => result.init = true,
            0x18538067, 0x1549A966, 0x1654AE6B, 0xA0 => mseWalkWebm(buffer, data, body, box_end, ctx, cluster_time, blocks, result),
            0x1F43B675 => {
                cluster_time.* = 0;
                mseWalkWebm(buffer, data, body, box_end, ctx, cluster_time, blocks, result);
            },
            0x2AD7B1 => buffer.webm_scale = @max(ebmlUint(data, body, box_end), 1),
            0xAE => {
                var child = WebmCtx{};
                mseWalkWebm(buffer, data, body, box_end, &child, cluster_time, blocks, result);
                if (child.number != 0 and child.default_duration != 0 and buffer.webm_track_count < 16) {
                    buffer.webm_track_ids[buffer.webm_track_count] = child.number;
                    buffer.webm_default_durations[buffer.webm_track_count] = child.default_duration;
                    buffer.webm_track_count += 1;
                }
            },
            0xD7 => ctx.number = ebmlUint(data, body, box_end),
            0x23E383 => ctx.default_duration = ebmlUint(data, body, box_end),
            0xE7 => cluster_time.* = ebmlUint(data, body, box_end),
            0xA3, 0xA1 => {
                var track: u64 = 0;
                var track_len: usize = 0;
                var unknown2 = false;
                if (ebmlVint(data, body, false, &track, &track_len, &unknown2) and body + track_len + 3 <= box_end) {
                    const tc_pos = body + track_len;
                    var timecode: i64 = (@as(i64, data[tc_pos]) << 8) | data[tc_pos + 1];
                    if (timecode >= 32768) timecode -= 65536;
                    const scale: f64 = @floatFromInt(buffer.webm_scale);
                    const time: f64 = (@as(f64, @floatFromInt(cluster_time.*)) + @as(f64, @floatFromInt(timecode))) * scale / 1e9;
                    _ = blocks.append(.{ .track = track, .time = time, .duration = ctx.block_duration });
                }
            },
            0x9B => ctx.block_duration = @as(f64, @floatFromInt(ebmlUint(data, body, box_end))) * @as(f64, @floatFromInt(buffer.webm_scale)) / 1e9,
            else => {},
        }
        pos = box_end;
        if (unknown) break;
    }
}
fn mseDemux(buffer: *MseSourceBuffer, data: []const u8) MseDemux {
    var result = MseDemux{};
    const mime = sl(buffer.mime_type);
    if (indexOf(mime, "mp4") != null or (data.len >= 8 and eq(data[4..8], "ftyp"))) {
        var ctx = Mp4Ctx{};
        mseWalkMp4(buffer, data, 0, data.len, &ctx, &result);
        return result;
    }
    if (indexOf(mime, "webm") != null or indexOf(mime, "ogg") != null or (data.len >= 4 and data[0] == 0x1A and data[1] == 0x45)) {
        var blocks = Vec(WebmBlock){};
        defer blocks.deinit();
        var ctx = WebmCtx{};
        var cluster_time: u64 = 0;
        mseWalkWebm(buffer, data, 0, data.len, &ctx, &cluster_time, &blocks, &result);
        var i: usize = 0;
        while (i < blocks.len) : (i += 1) {
            const block = blocks.slice()[i];
            var dur = block.duration;
            if (dur == 0) {
                for (0..buffer.webm_track_count) |t| {
                    if (buffer.webm_track_ids[t] == block.track) dur = @as(f64, @floatFromInt(buffer.webm_default_durations[t])) / 1e9;
                }
            }
            if (dur == 0) {
                var j = i + 1;
                while (j < blocks.len) : (j += 1) {
                    if (blocks.slice()[j].track == block.track and blocks.slice()[j].time > block.time) {
                        dur = blocks.slice()[j].time - block.time;
                        break;
                    }
                }
            }
            if (dur == 0) dur = 0.04;
            _ = result.ranges.append(.{ .start = block.time, .end = block.time + dur });
        }
        return result;
    }
    if (indexOf(mime, "mpeg") != null) {
        result.init = true;
        var pos: usize = 0;
        if (data.len > 10 and data[0] == 0x49 and data[1] == 0x44 and data[2] == 0x33) {
            const tag_size = (@as(usize, data[6] & 127) << 21) | (@as(usize, data[7] & 127) << 14) | (@as(usize, data[8] & 127) << 7) | (data[9] & 127);
            pos = 10 + tag_size;
        }
        const bitrates_v1 = [_]u32{ 0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0 };
        const bitrates_v2 = [_]u32{ 0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0 };
        var total: f64 = 0;
        var frames: usize = 0;
        while (pos + 4 <= data.len) {
            if (data[pos] != 0xFF or (data[pos + 1] & 0xE0) != 0xE0) {
                pos += 1;
                continue;
            }
            const version = (data[pos + 1] >> 3) & 3;
            const layer = (data[pos + 1] >> 1) & 3;
            if (version == 1 or layer != 1) {
                pos += 1;
                continue;
            }
            const br_idx = (data[pos + 2] >> 4) & 15;
            const rate_idx = (data[pos + 2] >> 2) & 3;
            const padding = (data[pos + 2] >> 1) & 1;
            if (br_idx == 0 or br_idx == 15 or rate_idx == 3) {
                pos += 1;
                continue;
            }
            const bitrate: f64 = @floatFromInt((if (version == 3) bitrates_v1[br_idx] else bitrates_v2[br_idx]) * 1000);
            const rate: f64 = switch (version) {
                3 => ([_]f64{ 44100, 48000, 32000 })[rate_idx],
                2 => ([_]f64{ 22050, 24000, 16000 })[rate_idx],
                else => ([_]f64{ 11025, 12000, 8000 })[rate_idx],
            };
            const frame_len: usize = @intFromFloat((if (version == 3) @as(f64, 144) else 72) * bitrate / rate + @as(f64, @floatFromInt(padding)));
            if (frame_len < 4 or pos + frame_len > data.len) break;
            total += (if (version == 3) @as(f64, 1152) else 576) / rate;
            frames += 1;
            pos += frame_len;
        }
        if (frames > 0) {
            _ = result.ranges.append(.{ .start = buffer.next_append_time, .end = buffer.next_append_time + total });
        } else result.err = true;
        return result;
    }
    if (indexOf(mime, "aac") != null) {
        result.init = true;
        const rates = [_]f64{ 96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350 };
        var pos: usize = 0;
        var frames: usize = 0;
        var total: f64 = 0;
        while (pos + 7 <= data.len) {
            if (data[pos] != 0xFF or (data[pos + 1] & 0xF6) != 0xF0) {
                pos += 1;
                continue;
            }
            const rate_idx = (data[pos + 2] >> 2) & 15;
            const frame_len: usize = (@as(usize, data[pos + 3] & 3) << 11) | (@as(usize, data[pos + 4]) << 3) | ((data[pos + 5] >> 5) & 7);
            const blocks: f64 = @floatFromInt((data[pos + 6] & 3) + 1);
            if (rate_idx >= rates.len or frame_len < 7 or pos + frame_len > data.len) break;
            total += 1024 * blocks / rates[rate_idx];
            frames += 1;
            pos += frame_len;
        }
        if (frames > 0) {
            _ = result.ranges.append(.{ .start = buffer.next_append_time, .end = buffer.next_append_time + total });
        } else result.err = true;
        return result;
    }
    result.err = true;
    return result;
}

export fn if_wa_mse_append_buffer(buffer_in: ?*MseSourceBuffer, data: ?[*]const u8, len: usize, segment_start: f64, segment_end: f64) callconv(.c) c_int {
    const buffer = buffer_in orelse return abi.ERR_INVALID;
    if (buffer.updating) return abi.ERR_INVALID;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    if (segment_start != segment_start or segment_end != segment_end) return abi.ERR_INVALID;
    if (segment_start < 0 or segment_end < 0) return abi.ERR_INVALID;
    const bytes: []const u8 = if (data) |p| p[0..len] else "";
    buffer.updating = true;
    if (!mseEvent(&buffer.events, "updatestart\n")) {
        buffer.updating = false;
        return abi.ERR_OOM;
    }
    var demuxed = mseDemux(buffer, bytes);
    defer demuxed.ranges.deinit();
    const has_frames = demuxed.ranges.len > 0 or segment_end > segment_start;
    if (len == 0 or (demuxed.err and !demuxed.init and !has_frames) or (!buffer.init_received and !demuxed.init)) {
        buffer.updating = false;
        if (!mseEvent(&buffer.events, "error\nupdateend\n")) return abi.ERR_OOM;
        return abi.ERR_PARSE;
    }
    if (demuxed.init) buffer.init_received = true;
    buffer.segment_count += 1;
    while (buffer.bytes.len + len > buffer.quota and buffer.ranges.len > 1) {
        const evict_end = buffer.ranges.slice()[0].end;
        buffer.updating = false;
        _ = if_wa_mse_remove_range(buffer, 0, evict_end);
        buffer.updating = true;
    }
    if (buffer.bytes.len + len > buffer.quota) {
        buffer.updating = false;
        if (!mseEvent(&buffer.events, "error\nupdateend\n")) return abi.ERR_OOM;
        return abi.ERR_OOM;
    }
    if (!buffer.bytes.appendSlice(bytes)) {
        buffer.updating = false;
        return abi.ERR_OOM;
    }
    var ranges = demuxed.ranges.slice();
    var fallback_range = MseRange{ .start = segment_start, .end = segment_end };
    if (ranges.len == 0 and segment_end > segment_start) ranges = @as([]MseRange, @ptrCast(&fallback_range))[0..1];
    var group_start: ?f64 = null;
    var group_end: ?f64 = null;
    for (ranges) |range| {
        var start_time = range.start;
        var end_time = range.end;
        if (buffer.mode == 1) {
            const shift = buffer.next_append_time - (group_start orelse start_time);
            start_time += shift;
            end_time += shift;
        } else {
            start_time += buffer.timestamp_offset;
            end_time += buffer.timestamp_offset;
        }
        if (group_start == null) group_start = start_time;
        if (group_end == null or end_time > group_end.?) group_end = end_time;
        const clipped_start = @max(start_time, buffer.append_window_start);
        const clipped_end = @min(end_time, buffer.append_window_end);
        if (clipped_end > clipped_start) {
            if (!buffer.ranges.append(.{ .start = clipped_start, .end = clipped_end })) {
                buffer.updating = false;
                return abi.ERR_OOM;
            }
        }
    }
    mseMergeRanges(buffer);
    if (group_end) |ge| {
        buffer.next_append_time = ge;
        if (buffer.mode == 1) buffer.timestamp_offset = ge;
    }
    buffer.updating = false;
    if (!mseEvent(&buffer.events, "update\nupdateend\n")) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_mse_append_stream(buffer_in: ?*MseSourceBuffer, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    return if_wa_mse_append_buffer(buffer_in, data, len, 0, 0);
}
export fn if_wa_mse_remove_range(buffer_in: ?*MseSourceBuffer, start: f64, end: f64) callconv(.c) c_int {
    const buffer = buffer_in orelse return abi.ERR_INVALID;
    if (!(start >= 0)) return abi.ERR_INVALID;
    if (!(end > start)) return abi.ERR_INVALID;
    var total_duration: f64 = 0;
    var removed_duration: f64 = 0;
    for (buffer.ranges.slice()) |range| {
        total_duration += @max(range.end - range.start, 0);
        const overlap_start = @max(range.start, start);
        const overlap_end = @min(range.end, end);
        if (overlap_end > overlap_start) removed_duration += overlap_end - overlap_start;
    }
    var new_ranges = Vec(MseRange){};
    defer new_ranges.deinit();
    for (buffer.ranges.slice()) |range| {
        if (range.end <= start or range.start >= end) {
            if (!new_ranges.append(range)) return abi.ERR_OOM;
        } else {
            if (range.start < start) {
                if (!new_ranges.append(.{ .start = range.start, .end = start })) return abi.ERR_OOM;
            }
            if (range.end > end) {
                if (!new_ranges.append(.{ .start = end, .end = range.end })) return abi.ERR_OOM;
            }
        }
    }
    buffer.ranges.clear();
    for (new_ranges.slice()) |range| {
        if (!buffer.ranges.append(range)) return abi.ERR_OOM;
    }
    if (buffer.bytes.len > 0 and buffer.ranges.len == 0) {
        buffer.bytes.clear();
    } else if (buffer.bytes.len > 0 and total_duration > 0 and removed_duration > 0) {
        const fraction = removed_duration / total_duration;
        const drop_f = @as(f64, @floatFromInt(buffer.bytes.len)) * fraction;
        const drop: usize = @min(buffer.bytes.len, @as(usize, @intFromFloat(drop_f)));
        if (drop > 0) {
            var i: usize = 0;
            while (i + drop < buffer.bytes.len) : (i += 1) buffer.bytes.items.?[i] = buffer.bytes.slice()[i + drop];
            buffer.bytes.len -= drop;
        }
    }
    if (!mseEvent(&buffer.events, "updatestart\nupdate\nupdateend\n")) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_mse_abort(buffer_in: ?*MseSourceBuffer) callconv(.c) c_int {
    const buffer = buffer_in orelse return abi.ERR_INVALID;
    buffer.updating = false;
    buffer.append_window_start = 0;
    buffer.append_window_end = 1e30;
    buffer.track_count = 0;
    buffer.webm_track_count = 0;
    if (!mseEvent(&buffer.events, "abort\n")) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_mse_buffered(buffer_in: ?*const MseSourceBuffer, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const buffer = buffer_in orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    for (buffer.ranges.slice(), 0..) |range, i| {
        if (i > 0 and !buf.append(',')) return abi.ERR_OOM;
        var tmp: [96]u8 = undefined;
        const written = c.snprintf(&tmp, tmp.len, "[%.6f,%.6f]", range.start, range.end);
        if (written < 0) return abi.ERR_INVALID;
        if (!buf.appendSlice(tmp[0..@min(@as(usize, @intCast(written)), tmp.len - 1)])) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_mse_set_timestamp_offset(buffer_in: ?*MseSourceBuffer, offset: f64) callconv(.c) c_int {
    const buffer = buffer_in orelse return abi.ERR_INVALID;
    if (offset != offset) return abi.ERR_INVALID;
    if (buffer.updating) return abi.ERR_INVALID;
    buffer.timestamp_offset = offset;
    return abi.OK;
}
export fn if_wa_mse_set_append_window(buffer_in: ?*MseSourceBuffer, start: f64, end: f64) callconv(.c) c_int {
    const buffer = buffer_in orelse return abi.ERR_INVALID;
    if (!(end > start) or start < 0) return abi.ERR_INVALID;
    buffer.append_window_start = start;
    buffer.append_window_end = end;
    return abi.OK;
}
export fn if_wa_mse_set_mode(buffer_in: ?*MseSourceBuffer, mode: c_int) callconv(.c) c_int {
    const buffer = buffer_in orelse return abi.ERR_INVALID;
    if (mode != 0 and mode != 1) return abi.ERR_INVALID;
    buffer.mode = mode;
    return abi.OK;
}
export fn if_wa_mse_buffer_updating(buffer_in: ?*const MseSourceBuffer) callconv(.c) bool {
    const buffer = buffer_in orelse return false;
    return buffer.updating;
}
export fn if_wa_mse_buffer_bytes(buffer_in: ?*const MseSourceBuffer) callconv(.c) usize {
    const buffer = buffer_in orelse return 0;
    return buffer.bytes.len;
}
export fn if_wa_mse_change_type(buffer_in: ?*MseSourceBuffer, mime_type: ?CZ) callconv(.c) c_int {
    const buffer = buffer_in orelse return abi.ERR_INVALID;
    if (buffer.updating) return abi.ERR_INVALID;
    if (!if_wa_mse_is_type_supported(mime_type)) return abi.ERR_UNSUPPORTED;
    const next = dupZ(sl(mime_type)) orelse return abi.ERR_OOM;
    freeZ(buffer.mime_type);
    buffer.mime_type = next;
    buffer.init_received = false;
    buffer.track_count = 0;
    buffer.webm_track_count = 0;
    return abi.OK;
}
export fn if_wa_mse_buffered_text(buffer_in: ?*const MseSourceBuffer, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const buffer = buffer_in orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    for (buffer.ranges.slice(), 0..) |range, i| {
        if (i > 0 and !buf.append(';')) return abi.ERR_OOM;
        var tmp: [96]u8 = undefined;
        const written = c.snprintf(&tmp, tmp.len, "%.6f,%.6f", range.start, range.end);
        if (written < 0) return abi.ERR_INVALID;
        if (!buf.appendSlice(tmp[0..@min(@as(usize, @intCast(written)), tmp.len - 1)])) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_wa_mse_drain_events(source: ?*MseMediaSource, buffer_in: ?*MseSourceBuffer, out: *?Z) callconv(.c) c_int {
    out.* = null;
    var buf = Bytes{};
    defer buf.deinit();
    if (source) |v| {
        if (!buf.appendSlice(v.events.slice())) return abi.ERR_OOM;
        v.events.clear();
    }
    if (buffer_in) |buffer| {
        if (!buf.appendSlice(buffer.events.slice())) return abi.ERR_OOM;
        buffer.events.clear();
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}

const if_wa_js_prelude_text = @embedFile("webapi_prelude.js");

export fn if_wa_js_prelude() callconv(.c) CZ {
    return if_wa_js_prelude_text.ptr;
}

var if_wa_prelude_len_cache: usize = 0;

export fn if_wa_js_prelude_len() callconv(.c) usize {
    if (if_wa_prelude_len_cache == 0) {
        if_wa_prelude_len_cache = c.strlen(if_wa_js_prelude());
    }
    return if_wa_prelude_len_cache;
}

var if_wa_section_starts: [13]usize = .{0,0,0,0,0,0,0,0,0,0,0,0,0};
var if_wa_section_ends: [13]usize = .{0,0,0,0,0,0,0,0,0,0,0,0,0};
var if_wa_sections_ready: bool = false;

fn ifWaSectionIndex(name: [*:0]const u8) ?usize {
    const name_len = c.strlen(name);
    if (name_len == 0 or name_len > 32) return null;
    for (if_wa_prelude_section_names, 0..) |known, i| {
        if (c.strlen(known) == name_len and
            std.mem.eql(u8, known[0..name_len], name[0..name_len]))
            return i;
    }
    return null;
}

fn ifWaSectionsInit() bool {
    if (if_wa_sections_ready) return true;
    const prelude = if_wa_js_prelude();
    const total = if_wa_js_prelude_len();
    const text = prelude[0..total];
    var search_from: usize = 0;
    for (if_wa_prelude_section_names, 0..) |known, i| {
        var marker_buf: [64]u8 = undefined;
        const prefix = "/*__IF_SECTION:";
        const suffix = "__*/";
        const name_len = c.strlen(known);
        if (prefix.len + name_len + suffix.len > marker_buf.len)
            return false;
        @memcpy(marker_buf[0..prefix.len], prefix);
        @memcpy(
            marker_buf[prefix.len .. prefix.len + name_len],
            known[0..name_len],
        );
        @memcpy(
            marker_buf[prefix.len + name_len ..
                prefix.len + name_len + suffix.len],
            suffix,
        );
        const marker =
            marker_buf[0 .. prefix.len + name_len + suffix.len];
        const start = std.mem.indexOfPos(
            u8,
            text,
            search_from,
            marker,
        ) orelse return false;
        if_wa_section_starts[i] = start;
        if (i > 0) if_wa_section_ends[i - 1] = start;
        search_from = start + marker.len;
    }
    if_wa_section_ends[if_wa_prelude_section_names.len - 1] = text.len;
    if_wa_sections_ready = true;
    return true;
}


const if_wa_prelude_section_names = [_][*:0]const u8{
    "core",
    "streams",
    "eme",
    "media",
    "dom",
    "canvas",
    "webgpu",
    "glsl",
    "webgl",
    "worker",
    "ext",
    "init",
    "globals",
};



const if_wa_prelude_section_deps = [_][*:0]const u8{
    "",
    "core",
    "core,streams,media",
    "core,eme",
    "core,streams,media,canvas,webgl",
    "core,dom,glsl,webgpu,webgl",
    "core,dom,canvas,glsl",
    "",
    "core,dom,canvas,glsl",
    "core,dom,webgl",
    "core,streams,eme,media,dom,canvas,webgpu,glsl,webgl,worker",
    "dom,webgl,worker,ext",
    "init",
};

