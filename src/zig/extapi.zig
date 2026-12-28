const abi = @import("abi.zig");
const webapi = struct { pub const CookieJar = opaque {}; };
const c = abi.c;

const Z = [*:0]u8;
extern fn if_wa_cookie_jar_new() ?*webapi.CookieJar;
extern fn if_wa_cookie_jar_destroy(jar: ?*webapi.CookieJar) void;
extern fn if_wa_cookie_set(jar: ?*webapi.CookieJar, url: ?CZ, set_cookie: ?CZ, now_epoch: i64) c_int;
extern fn if_wa_cookie_header(jar: ?*webapi.CookieJar, url: ?CZ, context: c_int, from_script: bool, now_epoch: i64, out: *?Z) c_int;
extern fn if_wa_cookie_count(jar: ?*webapi.CookieJar, now_epoch: i64) usize;
extern fn if_wa_cookie_at(jar: ?*const webapi.CookieJar, idx: usize, out_name: *?Z, out_value: *?Z, out_domain: *?Z, out_path: *?Z, out_expires: *i64, out_secure: *bool, out_http_only: *bool, out_host_only: *bool, out_same_site: *c_int) c_int;
extern fn if_wa_cookie_remove(jar: ?*webapi.CookieJar, name: ?CZ, domain: ?CZ, path: ?CZ) c_int;

const CZ = [*:0]const u8;
extern "c" fn ferror(stream: ?*anyopaque) c_int;

pub const EventFn = *const fn (?*anyopaque, CZ, CZ) callconv(.c) void;
pub const DecisionFn = *const fn (?*anyopaque, CZ) callconv(.c) c_int;
pub const ExecutorFn = *const fn (?*anyopaque, c_int, CZ, CZ, *?Z) callconv(.c) c_int;
pub const MessageFn = *const fn (?*anyopaque, CZ, CZ, *?Z) callconv(.c) c_int;
pub const SuggestionFn = *const fn (?*anyopaque, CZ, *?Z) callconv(.c) c_int;
pub const UiFn = *const fn (?*anyopaque, CZ, CZ, *?Z) callconv(.c) c_int;

fn Vec(comptime T: type) type {
    return struct {
        items: ?[*]T = null,
        len: usize = 0,
        cap: usize = 0,
        failed: bool = false,
        const Self = @This();
        fn ensure(self: *Self, need: usize) bool {
            if (need <= self.cap) return true;
            if (need > 268435456 / @max(@sizeOf(T), 1)) {
                self.failed = true;
                return false;
            }
            var nc: usize = if (self.cap == 0) 8 else self.cap * 2;
            while (nc < need) {
                if (nc > 134217728) {
                    self.failed = true;
                    return false;
                }
                nc *= 2;
            }
            const raw = c.realloc(@ptrCast(self.items), nc * @sizeOf(T)) orelse {
                self.failed = true;
                return false;
            };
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
            self.failed = false;
        }
        fn deinit(self: *Self) void {
            c.free(@ptrCast(self.items));
            self.items = null;
            self.len = 0;
            self.cap = 0;
            self.failed = false;
        }
    };
}
const Bytes = Vec(u8);
const Pair = struct { name: Z, value: Z };

fn dupZ(s: []const u8) ?Z {
    const p = abi.allocBytes(s.len + 1) orelse return null;
    if (s.len > 0) _ = c.memcpy(p, s.ptr, s.len);
    p[s.len] = 0;
    return @ptrCast(p);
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
fn indexOf(hay: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0) return 0;
    if (hay.len < needle.len) return null;
    var i: usize = 0;
    const last_start = hay.len - needle.len;
    while (i <= last_start) {
        const hit = c.memchr(hay.ptr + i, needle[0], last_start + 1 - i) orelse return null;
        i = @intFromPtr(hit) - @intFromPtr(hay.ptr);
        if (hay[i + needle.len - 1] == needle[needle.len - 1] and eq(hay[i .. i + needle.len], needle)) return i;
        i += 1;
    }
    return null;
}
fn indexOfFrom(hay: []const u8, needle: []const u8, from: usize) ?usize {
    if (from > hay.len) return null;
    const r = indexOf(hay[from..], needle) orelse return null;
    return from + r;
}
fn containsCi(hay: []const u8, needle: []const u8) bool {
    if (needle.len == 0) return true;
    if (hay.len < needle.len) return false;
    var i: usize = 0;
    while (i + needle.len <= hay.len) : (i += 1) {
        if (ciEq(hay[i .. i + needle.len], needle)) return true;
    }
    return false;
}
fn isWs(ch: u8) bool {
    return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r';
}
fn trim(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and isWs(s[a])) a += 1;
    while (b > a and isWs(s[b - 1])) b -= 1;
    return s[a..b];
}
fn appendI64(out: *Bytes, v_in: i64) bool {
    if (v_in < 0) {
        if (!out.append('-')) return false;
        return appendU64(out, @intCast(-(v_in + 1) + 1));
    }
    return appendU64(out, @intCast(v_in));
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
    if (len >= buf.len) return false;
    return out.appendSlice(buf[0..len]);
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
    if (out.failed) return null;
    return dupZ(out.slice());
}
fn setOutZ(out: *?Z, s: []const u8) c_int {
    out.* = dupZ(s) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn satAddI64(a: i64, b: i64) i64 {
    if (b > 0 and a > 9223372036854775807 - b) return 9223372036854775807;
    if (b < 0 and a < -9223372036854775808 - b) return -9223372036854775808;
    return a + b;
}
fn nowMs() i64 {
    var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    _ = c.clock_gettime(0, &ts);
    if (ts.sec > 9223372036854775) return 9223372036854775807;
    if (ts.sec < -9223372036854775) return -9223372036854775808;
    return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
}
fn readWholeFile(path: CZ, out: *Bytes) c_int {
    const f = c.fopen(path, "rb") orelse return abi.ERR_NOT_FOUND;
    defer _ = c.fclose(f);
    var buf: [8192]u8 = undefined;
    while (true) {
        const n = c.fread(&buf, 1, buf.len, f);
        if (n > 0) {
            if (out.len > 64 * 1024 * 1024 or n > 64 * 1024 * 1024 - out.len) return abi.ERR_INVALID;
            if (!out.appendSlice(buf[0..n])) return abi.ERR_OOM;
        }
        if (n < buf.len) {
            if (ferror(f) != 0) return abi.ERR_IO;
            break;
        }
    }
    return abi.OK;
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
fn putStr(out: *Bytes, s: []const u8) bool {
    if (s.len > 4294967295) return false;
    if (!putU32(out, @intCast(s.len))) return false;
    return out.appendSlice(s);
}
const Reader = struct {
    data: []const u8,
    pos: usize = 0,
    fn u32v(self: *Reader) ?u32 {
        if (self.pos > self.data.len or self.data.len - self.pos < 4) return null;
        const d = self.data[self.pos .. self.pos + 4];
        self.pos += 4;
        return @as(u32, d[0]) | (@as(u32, d[1]) << 8) | (@as(u32, d[2]) << 16) | (@as(u32, d[3]) << 24);
    }
    fn str(self: *Reader) ?[]const u8 {
        const n = self.u32v() orelse return null;
        if (self.pos > self.data.len or n > self.data.len - self.pos) return null;
        const s = self.data[self.pos .. self.pos + n];
        self.pos += n;
        return s;
    }
};
fn freePairs(list: *Vec(Pair)) void {
    for (list.slice()) |pr| {
        freeZ(pr.name);
        freeZ(pr.value);
    }
    list.deinit();
}
fn pairsSet(list: *Vec(Pair), name: []const u8, value: []const u8) c_int {
    for (list.slice(), 0..) |pr, i| {
        if (eq(sl(pr.name), name)) {
            const nv = dupZ(value) orelse return abi.ERR_OOM;
            freeZ(list.slice()[i].value);
            list.items.?[i].value = nv;
            return abi.OK;
        }
    }
    const nz = dupZ(name) orelse return abi.ERR_OOM;
    const vz = dupZ(value) orelse {
        freeZ(nz);
        return abi.ERR_OOM;
    };
    if (!list.append(.{ .name = nz, .value = vz })) {
        freeZ(nz);
        freeZ(vz);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
fn pairsGet(list: *const Vec(Pair), name: []const u8) ?[]const u8 {
    for (list.slice()) |pr| {
        if (eq(sl(pr.name), name)) return sl(pr.value);
    }
    return null;
}
fn pairsRemove(list: *Vec(Pair), name: []const u8) bool {
    var i: usize = 0;
    var removed = false;
    while (i < list.len) {
        if (eq(sl(list.slice()[i].name), name)) {
            freeZ(list.slice()[i].name);
            freeZ(list.slice()[i].value);
            list.removeAt(i);
            removed = true;
        } else i += 1;
    }
    return removed;
}
const PairIndexEntry = struct { name: ?Z = null, pair_idx: usize = 0, state: u8 = 0 };
const PairIndex = struct {
    entries: Vec(PairIndexEntry) = .{},
    used: usize = 0,
    tombstones: usize = 0,
    valid: bool = false,
};
fn pairHash(name: []const u8) u64 {
    var hash: u64 = 0xcbf29ce484222325;
    for (name) |byte| {
        hash ^= byte;
        hash *%= 0x100000001b3;
    }
    hash ^= hash >> 33;
    hash *%= 0xff51afd7ed558ccd;
    hash ^= hash >> 33;
    return hash;
}
fn pairIndexDeinit(idx: *PairIndex) void {
    idx.entries.deinit();
    idx.used = 0;
    idx.tombstones = 0;
    idx.valid = false;
}
fn pairIndexInvalidate(idx: *PairIndex) void {
    idx.used = 0;
    idx.tombstones = 0;
    idx.valid = false;
}
fn pairIndexRebuild(idx: *PairIndex, pairs: *const Vec(Pair)) bool {
    if (pairs.len > 16777216) {
        idx.valid = false;
        return false;
    }
    var cap: usize = 16;
    while (cap < pairs.len * 2 + 16) cap *= 2;
    if (idx.entries.cap < cap) {
        idx.entries.deinit();
        if (!idx.entries.ensure(cap)) {
            idx.valid = false;
            return false;
        }
    }
    idx.entries.len = idx.entries.cap;
    for (idx.entries.slice()) |*entry| entry.* = .{};
    idx.used = 0;
    idx.tombstones = 0;
    idx.valid = true;
    for (pairs.slice(), 0..) |pr, i| {
        if (!pairIndexInsertEntry(idx, pr.name, i)) {
            idx.valid = false;
            return false;
        }
    }
    return true;
}
fn pairIndexInsertEntry(idx: *PairIndex, name_z: Z, pair_idx: usize) bool {
    if (!idx.valid or idx.entries.len == 0) return false;
    const mask = idx.entries.len - 1;
    var pos: usize = @intCast(pairHash(sl(name_z)) & @as(u64, @intCast(mask)));
    var first_tomb: ?usize = null;
    var probes: usize = 0;
    while (probes < idx.entries.len) : (probes += 1) {
        const entry = &idx.entries.items.?[pos];
        if (entry.state == 0) {
            const target = first_tomb orelse pos;
            idx.entries.items.?[target] = .{ .name = name_z, .pair_idx = pair_idx, .state = 1 };
            idx.used += 1;
            if (first_tomb != null and idx.tombstones > 0) idx.tombstones -= 1;
            return true;
        }
        if (entry.state == 2) {
            if (first_tomb == null) first_tomb = pos;
        } else if (eq(sl(entry.name), sl(name_z))) {
            return true;
        }
        pos = (pos + 1) & mask;
    }
    if (first_tomb) |target| {
        idx.entries.items.?[target] = .{ .name = name_z, .pair_idx = pair_idx, .state = 1 };
        idx.used += 1;
        if (idx.tombstones > 0) idx.tombstones -= 1;
        return true;
    }
    return false;
}
fn pairIndexEnsure(idx: *PairIndex, pairs: *const Vec(Pair)) bool {
    if (idx.valid) {
        if (idx.entries.len == 0 or idx.used + idx.tombstones < idx.entries.len - idx.entries.len / 3) return true;
    }
    return pairIndexRebuild(idx, pairs);
}
fn pairIndexFind(idx: *PairIndex, pairs: *const Vec(Pair), name: []const u8) ?usize {
    if (!pairIndexEnsure(idx, pairs)) {
        for (pairs.slice(), 0..) |pr, i| {
            if (eq(sl(pr.name), name)) return i;
        }
        return null;
    }
    if (idx.entries.len == 0) return null;
    const mask = idx.entries.len - 1;
    var pos: usize = @intCast(pairHash(name) & @as(u64, @intCast(mask)));
    var probes: usize = 0;
    while (probes < idx.entries.len) : (probes += 1) {
        const entry = idx.entries.slice()[pos];
        if (entry.state == 0) return null;
        if (entry.state == 1 and eq(sl(entry.name), name)) {
            if (entry.pair_idx < pairs.len and eq(sl(pairs.slice()[entry.pair_idx].name), name)) return entry.pair_idx;
            pairIndexInvalidate(idx);
            for (pairs.slice(), 0..) |pr, i| {
                if (eq(sl(pr.name), name)) return i;
            }
            return null;
        }
        pos = (pos + 1) & mask;
    }
    pairIndexInvalidate(idx);
    for (pairs.slice(), 0..) |pr, i| {
        if (eq(sl(pr.name), name)) return i;
    }
    return null;
}
fn pairIndexDelete(idx: *PairIndex, name: []const u8) void {
    if (!idx.valid or idx.entries.len == 0) return;
    const mask = idx.entries.len - 1;
    var pos: usize = @intCast(pairHash(name) & @as(u64, @intCast(mask)));
    var probes: usize = 0;
    while (probes < idx.entries.len) : (probes += 1) {
        const entry = &idx.entries.items.?[pos];
        if (entry.state == 0) return;
        if (entry.state == 1 and eq(sl(entry.name), name)) {
            entry.state = 2;
            entry.name = null;
            if (idx.used > 0) idx.used -= 1;
            idx.tombstones += 1;
            return;
        }
        pos = (pos + 1) & mask;
    }
}
fn pairIndexUpdateIdx(idx: *PairIndex, name: []const u8, pair_idx: usize) void {
    if (!idx.valid or idx.entries.len == 0) return;
    const mask = idx.entries.len - 1;
    var pos: usize = @intCast(pairHash(name) & @as(u64, @intCast(mask)));
    var probes: usize = 0;
    while (probes < idx.entries.len) : (probes += 1) {
        const entry = &idx.entries.items.?[pos];
        if (entry.state == 0) return;
        if (entry.state == 1 and eq(sl(entry.name), name)) {
            entry.pair_idx = pair_idx;
            return;
        }
        pos = (pos + 1) & mask;
    }
}
fn pairsSetIndexed(list: *Vec(Pair), idx: *PairIndex, name: []const u8, value: []const u8) c_int {
    if (pairIndexFind(idx, list, name)) |i| {
        const nv = dupZ(value) orelse return abi.ERR_OOM;
        freeZ(list.items.?[i].value);
        list.items.?[i].value = nv;
        return abi.OK;
    }
    const nz = dupZ(name) orelse return abi.ERR_OOM;
    const vz = dupZ(value) orelse {
        freeZ(nz);
        return abi.ERR_OOM;
    };
    if (!list.append(.{ .name = nz, .value = vz })) {
        freeZ(nz);
        freeZ(vz);
        return abi.ERR_OOM;
    }
    if (idx.valid) {
        if (idx.entries.len == 0 or idx.used + idx.tombstones + 1 >= idx.entries.len - idx.entries.len / 3) {
            if (!pairIndexRebuild(idx, list)) pairIndexInvalidate(idx);
        } else if (!pairIndexInsertEntry(idx, nz, list.len - 1)) {
            pairIndexInvalidate(idx);
        }
    }
    return abi.OK;
}
fn splitCsv(s: []const u8, out: *Vec(Z)) bool {
    if (s.len > 1024 * 1024) return false;
    var start: usize = 0;
    while (start <= s.len) {
        var end = start;
        while (end < s.len and s[end] != ',') end += 1;
        const part = trim(s[start..end]);
        if (part.len > 8192) return false;
        if (out.len >= 4096) return false;
        if (part.len > 0) {
            const z = dupZ(part) orelse return false;
            if (!out.append(z)) {
                freeZ(z);
                return false;
            }
        }
        if (end >= s.len) break;
        start = end + 1;
    }
    return true;
}
fn splitCsvEscaped(s: []const u8, out: *Vec(Z)) bool {
    if (s.len > 16 * 1024 * 1024) return false;
    if (s.len == 0) return true;
    var cur = Bytes{};
    defer cur.deinit();
    var i: usize = 0;
    while (true) {
        if (i >= s.len or s[i] == ',') {
            if (cur.len > 8192) return false;
            if (out.len >= 100000) return false;
            const z = dupZ(cur.slice()) orelse return false;
            if (!out.append(z)) {
                freeZ(z);
                return false;
            }
            cur.clear();
            if (i >= s.len) break;
            i += 1;
            continue;
        }
        if (cur.len > 8192) return false;
        if (s[i] == '\\' and i + 1 < s.len and (s[i + 1] == ',' or s[i + 1] == '\\')) {
            if (!cur.append(s[i + 1])) return false;
            i += 2;
            continue;
        }
        if (!cur.append(s[i])) return false;
        i += 1;
    }
    return true;
}
fn parseJsonStringArray(json: []const u8, out: *Vec(Z)) c_int {
    var i: usize = 0;
    while (i < json.len and isWs(json[i])) i += 1;
    if (i >= json.len or json[i] != '[') return abi.ERR_PARSE;
    i += 1;
    while (i < json.len and isWs(json[i])) i += 1;
    if (i < json.len and json[i] == ']') {
        i += 1;
        while (i < json.len and isWs(json[i])) i += 1;
        return if (i == json.len) abi.OK else abi.ERR_PARSE;
    }
    while (i < json.len) {
        while (i < json.len and isWs(json[i])) i += 1;
        if (i >= json.len or json[i] != '"') return abi.ERR_PARSE;
        i += 1;
        var cur = Bytes{};
        defer cur.deinit();
        var closed = false;
        while (i < json.len) {
            const ch = json[i];
            i += 1;
            if (ch == '"') {
                closed = true;
                break;
            }
            if (ch < 0x20) return abi.ERR_PARSE;
            if (ch == '\\') {
                if (i >= json.len) return abi.ERR_PARSE;
                const esc = json[i];
                i += 1;
                switch (esc) {
                    '"', '\\', '/' => if (!cur.append(esc)) return abi.ERR_OOM,
                    'b' => if (!cur.append(8)) return abi.ERR_OOM,
                    'f' => if (!cur.append(12)) return abi.ERR_OOM,
                    'n' => if (!cur.append('\n')) return abi.ERR_OOM,
                    'r' => if (!cur.append('\r')) return abi.ERR_OOM,
                    't' => if (!cur.append('\t')) return abi.ERR_OOM,
                    'u' => {
                        if (i + 4 > json.len) return abi.ERR_PARSE;
                        var cp: u32 = 0;
                        var j: usize = 0;
                        while (j < 4) : (j += 1) {
                            const hv = hexDigit(json[i + j]) orelse return abi.ERR_PARSE;
                            cp = cp * 16 + hv;
                        }
                        i += 4;
                        if (cp >= 0xD800 and cp <= 0xDBFF and i + 6 <= json.len and json[i] == '\\' and json[i + 1] == 'u') {
                            var lo: u32 = 0;
                            var ok_lo = true;
                            var k: usize = 0;
                            while (k < 4) : (k += 1) {
                                const hv = hexDigit(json[i + 2 + k]) orelse {
                                    ok_lo = false;
                                    break;
                                };
                                lo = lo * 16 + hv;
                            }
                            if (ok_lo and lo >= 0xDC00 and lo <= 0xDFFF) {
                                cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                                i += 6;
                            }
                        }
                        if (cp >= 0xD800 and cp <= 0xDFFF) return abi.ERR_PARSE;
                        if (!appendUtf8(&cur, cp)) return abi.ERR_OOM;
                    },
                    else => return abi.ERR_PARSE,
                }
            } else {
                if (!cur.append(ch)) return abi.ERR_OOM;
            }
            if (cur.len > 8192) return abi.ERR_PARSE;
        }
        if (!closed) return abi.ERR_PARSE;
        if (out.len >= 100000) return abi.ERR_PARSE;
        const z = dupZ(cur.slice()) orelse return abi.ERR_OOM;
        if (!out.append(z)) {
            freeZ(z);
            return abi.ERR_OOM;
        }
        while (i < json.len and isWs(json[i])) i += 1;
        if (i < json.len and json[i] == ',') {
            i += 1;
            continue;
        }
        if (i < json.len and json[i] == ']') {
            i += 1;
            while (i < json.len and isWs(json[i])) i += 1;
            return if (i == json.len) abi.OK else abi.ERR_PARSE;
        }
        return abi.ERR_PARSE;
    }
    return abi.ERR_PARSE;
}
fn appendUtf8(out: *Bytes, cp: u32) bool {
    if (cp < 0x80) return out.append(@intCast(cp));
    if (cp < 0x800) return out.append(@intCast(0xC0 | (cp >> 6))) and out.append(@intCast(0x80 | (cp & 0x3F)));
    if (cp < 0x10000) return out.append(@intCast(0xE0 | (cp >> 12))) and out.append(@intCast(0x80 | ((cp >> 6) & 0x3F))) and out.append(@intCast(0x80 | (cp & 0x3F)));
    return out.append(@intCast(0xF0 | (cp >> 18))) and out.append(@intCast(0x80 | ((cp >> 12) & 0x3F))) and out.append(@intCast(0x80 | ((cp >> 6) & 0x3F))) and out.append(@intCast(0x80 | (cp & 0x3F)));
}
fn freeZList(list: *Vec(Z)) void {
    for (list.slice()) |z| freeZ(z);
    list.deinit();
}
fn validMatchPattern(pattern: []const u8) bool {
    if (eq(pattern, "<all_urls>")) return true;
    if (pattern.len == 0 or pattern.len > 2048) return false;
    const sep = indexOf(pattern, "://") orelse return false;
    if (sep == 0 or sep > 32) return false;
    const scheme = pattern[0..sep];
    const scheme_ok = ciEq(scheme, "*") or ciEq(scheme, "http") or ciEq(scheme, "https") or ciEq(scheme, "file") or
        ciEq(scheme, "ftp") or ciEq(scheme, "ws") or ciEq(scheme, "wss") or ciEq(scheme, "chrome-extension") or
        ciEq(scheme, "moz-extension") or ciEq(scheme, "safari-web-extension");
    if (!scheme_ok) return false;
    const rest = pattern[sep + 3 ..];
    const slash = indexOf(rest, "/") orelse return false;
    const host = rest[0..slash];
    const path = rest[slash..];
    if (indexOf(path, "#") != null) return false;
    for (path) |ch| {
        if (ch <= 0x20 or ch == 0x7f) return false;
    }
    if (ciEq(scheme, "file")) return host.len == 0 or eq(host, "*") or ciEq(host, "localhost");
    if (host.len == 0) return false;
    if (eq(host, "*")) return true;
    var domain = host;
    if (host.len > 2 and host[0] == '*' and host[1] == '.') domain = host[2..];
    if (domain.len == 0 or domain[0] == '.' or domain[domain.len - 1] == '.') return false;
    if (indexOf(domain, "..") != null) return false;
    var label_start: usize = 0;
    var li: usize = 0;
    while (li <= domain.len) : (li += 1) {
        if (li == domain.len or domain[li] == '.') {
            const label = domain[label_start..li];
            if (label.len == 0 or label.len > 63) return false;
            if (label[0] == '-' or label[label.len - 1] == '-') return false;
            label_start = li + 1;
        } else {
            const ch = domain[li];
            const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-';
            if (!ok) return false;
        }
    }
    if (domain.len > 253) return false;
    return true;
}
fn patternContains(granted: []const u8, requested: []const u8) bool {
    if (!validMatchPattern(granted) or !validMatchPattern(requested)) return false;
    if (eq(granted, "<all_urls>")) {
        if (eq(requested, "<all_urls>")) return true;
        const sep = indexOf(requested, "://") orelse return false;
        const scheme = requested[0..sep];
        return ciEq(scheme, "*") or ciEq(scheme, "http") or ciEq(scheme, "https") or ciEq(scheme, "file") or ciEq(scheme, "ftp") or ciEq(scheme, "ws") or ciEq(scheme, "wss");
    }
    if (eq(requested, "<all_urls>")) return false;
    const g_sep = indexOf(granted, "://") orelse return false;
    const r_sep = indexOf(requested, "://") orelse return false;
    const g_scheme = granted[0..g_sep];
    const r_scheme = requested[0..r_sep];
    if (eq(g_scheme, "*")) {
        if (!ciEq(r_scheme, "http") and !ciEq(r_scheme, "https")) return false;
    } else if (!ciEq(g_scheme, r_scheme)) return false;
    const g_rest = granted[g_sep + 3 ..];
    const r_rest = requested[r_sep + 3 ..];
    const g_slash = indexOf(g_rest, "/") orelse return false;
    const r_slash = indexOf(r_rest, "/") orelse return false;
    const g_host = g_rest[0..g_slash];
    const r_host = r_rest[0..r_slash];
    if (ciEq(g_scheme, "file")) {
        if (!(g_host.len == 0 or eq(g_host, "*"))) {
            if (!ciEq(g_host, r_host)) return false;
        }
    } else if (eq(g_host, "*")) {
    } else if (startsWith(g_host, "*.")) {
        const suffix = g_host[2..];
        const r_domain = if (startsWith(r_host, "*.")) r_host[2..] else r_host;
        if (eq(r_host, "*")) return false;
        if (!ciEq(r_domain, suffix)) {
            if (r_domain.len <= suffix.len) return false;
            if (!ciEq(r_domain[r_domain.len - suffix.len ..], suffix)) return false;
            if (r_domain[r_domain.len - suffix.len - 1] != '.') return false;
        }
    } else if (!ciEq(g_host, r_host)) return false;
    return globMatch(g_rest[g_slash..], r_rest[r_slash..]);
}
fn validRelPath(path: []const u8) bool {
    if (path.len == 0 or path.len > 1024) return false;
    if (path[0] == '/' or path[0] == '\\') return false;
    if (indexOf(path, "://") != null) return false;
    if (containsCi(path, "%00") or containsCi(path, "%2e") or containsCi(path, "%2f") or containsCi(path, "%5c")) return false;
    if (containsCi(path, "%2500") or containsCi(path, "%252e") or containsCi(path, "%252f") or containsCi(path, "%255c") or containsCi(path, "%2525")) return false;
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
fn matchPattern(pattern: []const u8, url: []const u8) bool {
    if (!validMatchPattern(pattern)) return false;
    if (eq(pattern, "<all_urls>")) {
        return startsWith(url, "http://") or startsWith(url, "https://") or startsWith(url, "file://") or startsWith(url, "ftp://") or startsWith(url, "ws://") or startsWith(url, "wss://");
    }
    const scheme_end = indexOf(pattern, "://") orelse return eq(pattern, url);
    const p_scheme = pattern[0..scheme_end];
    const u_scheme_end = indexOf(url, "://") orelse return false;
    const u_scheme = url[0..u_scheme_end];
    if (!eq(p_scheme, "*")) {
        if (!ciEq(p_scheme, u_scheme)) return false;
    } else {
        if (!ciEq(u_scheme, "http") and !ciEq(u_scheme, "https")) return false;
    }
    const p_rest = pattern[scheme_end + 3 ..];
    const u_rest = url[u_scheme_end + 3 ..];
    const p_slash = indexOf(p_rest, "/") orelse return false;
    const p_host = p_rest[0..p_slash];
    const p_path = p_rest[p_slash..];
    const u_slash = indexOf(u_rest, "/");
    const u_hostport = if (u_slash) |s| u_rest[0..s] else u_rest;
    const u_path_full = if (u_slash) |s| u_rest[s..] else "/";
    var u_host = u_hostport;
    if (indexOf(u_hostport, ":")) |colon| u_host = u_hostport[0..colon];
    if (eq(p_host, "*")) {} else if (startsWith(p_host, "*.")) {
        const suffix = p_host[2..];
        if (!ciEq(u_host, suffix)) {
            if (u_host.len <= suffix.len) return false;
            if (!ciEq(u_host[u_host.len - suffix.len ..], suffix)) return false;
            if (u_host[u_host.len - suffix.len - 1] != '.') return false;
        }
    } else if (!ciEq(p_host, u_host)) return false;
    return globMatch(p_path, u_path_full);
}
fn globMatch(pattern: []const u8, text: []const u8) bool {
    var p: usize = 0;
    var t: usize = 0;
    var star_p: ?usize = null;
    var star_t: usize = 0;
    while (t < text.len) {
        if (p < pattern.len and pattern[p] == '*') {
            star_p = p;
            star_t = t;
            p += 1;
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

const Listener = struct {
    event: Z,
    fn_ptr: EventFn,
    ud: ?*anyopaque,
};
const EventLogEntry = struct {
    event: Z,
    payload: Z,
};
const StorageAreaExt = struct {
    pairs: Vec(Pair) = .{},
    index: PairIndex = .{},
    quota_total: usize,
    quota_item: usize,
    max_items: usize,
    total_bytes: usize = 0,
};
fn storageFind(area: *StorageAreaExt, name: []const u8) ?usize {
    return pairIndexFind(&area.index, &area.pairs, name);
}
fn storageGetValue(area: *StorageAreaExt, name: []const u8) ?[]const u8 {
    const i = storageFind(area, name) orelse return null;
    return sl(area.pairs.slice()[i].value);
}
fn storageSetPair(area: *StorageAreaExt, name: []const u8, value: []const u8) c_int {
    return pairsSetIndexed(&area.pairs, &area.index, name, value);
}
fn storageRemovePair(area: *StorageAreaExt, name: []const u8) bool {
    const i = storageFind(area, name) orelse return false;
    pairIndexDelete(&area.index, name);
    freeZ(area.pairs.slice()[i].name);
    freeZ(area.pairs.slice()[i].value);
    const shifted = area.pairs.len - i - 1;
    area.pairs.removeAt(i);
    if (shifted > 64) {
        pairIndexInvalidate(&area.index);
    } else {
        var j = i;
        while (j < area.pairs.len) : (j += 1) {
            pairIndexUpdateIdx(&area.index, sl(area.pairs.slice()[j].name), j);
        }
    }
    return true;
}
const BookmarkNode = struct {
    id: Z,
    parent_id: Z,
    title: Z,
    url: ?Z = null,
    date_added: i64 = 0,
    index: c_int = 0,
};
const HistoryVisit = struct {
    url: Z,
    title: Z,
    last_visit: i64 = 0,
    visit_count: i64 = 0,
    typed_count: i64 = 0,
};
const Download = struct {
    id: c_int,
    url: Z,
    filename: Z,
    state: c_int = 0,
    paused: bool = false,
    can_resume: bool = true,
    danger: Z,
    mime: Z,
    start_time: i64 = 0,
    end_time: i64 = 0,
    bytes_received: i64 = 0,
    total_bytes: i64 = -1,
    file_size: i64 = 0,
    exists: bool = false,
    error_text: Z,
    by_extension_id: Z,
};
const Alarm = struct {
    name: Z,
    scheduled_time: i64 = 0,
    period_minutes: f64 = 0,
};
const Notification = struct {
    id: Z,
    typ: Z,
    title: Z,
    message: Z,
    icon_url: Z,
    priority: c_int = 0,
    buttons: Vec(Z) = .{},
    require_interaction: bool = false,
    silent: bool = false,
    shown: bool = false,
};
const MenuItem = struct {
    id: Z,
    title: Z,
    parent_id: ?Z = null,
    contexts: u32 = 1,
    typ: Z,
    checked: bool = false,
    enabled: bool = true,
    visible: bool = true,
    document_url_patterns: Vec(Z) = .{},
    target_url_patterns: Vec(Z) = .{},
};
const Tab = struct {
    id: c_int,
    window_id: c_int,
    index: c_int = 0,
    url: Z,
    title: Z,
    active: bool = false,
    highlighted: bool = false,
    pinned: bool = false,
    audible: bool = false,
    muted: bool = false,
    incognito: bool = false,
    status: Z,
    fav_icon_url: Z,
    group_id: c_int = -1,
    opener_tab_id: c_int = -1,
    last_accessed: i64 = 0,
    discarded: bool = false,
    auto_discardable: bool = true,
};
const Window = struct {
    id: c_int,
    focused: bool = false,
    top: c_int = 0,
    left: c_int = 0,
    width: c_int = 1280,
    height: c_int = 800,
    typ: Z,
    state: Z,
    incognito: bool = false,
    always_on_top: bool = false,
};
const TabGroup = struct {
    id: c_int,
    window_id: c_int,
    title: Z,
    color: Z,
    collapsed: bool = false,
};
const Command = struct {
    name: Z,
    description: Z,
    shortcut: Z,
};
const ReadingEntry = struct {
    url: Z,
    title: Z,
    has_been_read: bool = false,
    creation_time: i64 = 0,
    last_update_time: i64 = 0,
};
const ClosedSession = struct {
    session_id: Z,
    is_window: bool = false,
    url: Z,
    title: Z,
    window_id: c_int = 0,
    last_modified: i64 = 0,
    tab_count: c_int = 1,
};
const ManagedExt = struct {
    id: Z,
    name: Z,
    version: Z,
    description: Z,
    enabled: bool = true,
    typ: Z,
    install_type: Z,
    permissions: Vec(Z) = .{},
    host_permissions: Vec(Z) = .{},
    may_disable: bool = true,
    may_enable: bool = true,
    offline_enabled: bool = false,
    homepage_url: Z,
    update_url: Z,
};
const ActionState = struct {
    tab_id: c_int,
    badge_text: Z,
    badge_color: Z,
    title: Z,
    icon: Z,
    popup: Z,
    enabled: bool = true,
};
const ContentScriptReg = struct {
    id: Z,
    matches: Vec(Z) = .{},
    exclude_matches: Vec(Z) = .{},
    include_globs: Vec(Z) = .{},
    exclude_globs: Vec(Z) = .{},
    js: Vec(Z) = .{},
    css: Vec(Z) = .{},
    run_at: Z,
    world: Z,
    all_frames: bool = false,
    persist: bool = true,
    match_origin_as_fallback: bool = false,
    match_about_blank: bool = false,
};
const CssInjection = struct {
    tab_id: c_int,
    css: Z,
    origin: Z,
};
const DnrRule = struct {
    id: c_int,
    priority: c_int = 1,
    action: Z,
    redirect_url: ?Z = null,
    regex_substitution: ?Z = null,
    url_filter: ?Z = null,
    regex_filter: ?Z = null,
    resource_types: Vec(Z) = .{},
    excluded_resource_types: Vec(Z) = .{},
    request_domains: Vec(Z) = .{},
    excluded_request_domains: Vec(Z) = .{},
    initiator_domains: Vec(Z) = .{},
    excluded_initiator_domains: Vec(Z) = .{},
    request_methods: Vec(Z) = .{},
    excluded_request_methods: Vec(Z) = .{},
    tab_ids: Vec(c_int) = .{},
    excluded_tab_ids: Vec(c_int) = .{},
    domain_type: Z,
    extension_path: ?Z = null,
    transform_json: ?Z = null,
    header_ops: Vec(Pair) = .{},
    session: bool = false,
    case_sensitive: bool = false,
    source: c_int = 0,
    ruleset_id: ?Z = null,
    enabled: bool = true,
    rt_mask: u32 = 0,
    rt_excl_mask: u32 = 0,
    method_mask: u32 = 0,
    method_excl_mask: u32 = 0,
    index_ready: bool = false,
    index_fallback: bool = false,
    filter_literal: ?Z = null,
    regex_literal: ?Z = null,
    aux_index_ready: bool = false,
    tab_index: Vec(c_int) = .{},
    excl_tab_index: Vec(c_int) = .{},
    req_dom_index: Vec(Z) = .{},
    excl_req_dom_index: Vec(Z) = .{},
    ini_dom_index: Vec(Z) = .{},
    excl_ini_dom_index: Vec(Z) = .{},
};
const StaticRuleset = struct {
    id: Z,
    enabled: bool = false,
    rule_count: usize = 0,
};
const MatchedRule = struct {
    rule_id: c_int,
    url: Z,
    time: i64 = 0,
    tab_id: c_int = -1,
    session: bool = false,
    ruleset_id: ?Z = null,
};
const AllowedFrame = struct {
    tab_id: c_int,
    frame_id: c_int = -1,
    parent_frame_id: c_int = -1,
    is_main: bool = false,
    priority: c_int,
    rule_id: c_int = -1,
    seq: u64 = 0,
};
const IdentityToken = struct {
    account: Z,
    scopes: Z,
    token: Z,
    expires: i64 = 0,
};

pub const Port = struct {
    ctx: ?*ExtContext = null,
    name: Z,
    sender_id: Z,
    peer: ?*Port = null,
    disconnected: bool = false,
    inbox: Vec(Z) = .{},
    on_message: ?EventFn = null,
    on_message_ud: ?*anyopaque = null,
    on_disconnect: ?EventFn = null,
    on_disconnect_ud: ?*anyopaque = null,
    callback_depth: usize = 0,
};

pub const ExtContext = struct {
    id: Z,
    name: Z,
    version: Z,
    manifest_json: Z,
    last_error: ?Z = null,
    listeners: Vec(Listener) = .{},
    event_log: Vec(EventLogEntry) = .{},
    cookie_jar: *webapi.CookieJar,
    bookmarks: Vec(BookmarkNode) = .{},
    next_bookmark_id: i64 = 100,
    history: Vec(HistoryVisit) = .{},
    downloads: Vec(Download) = .{},
    next_download_id: c_int = 1,
    alarms: Vec(Alarm) = .{},
    notifications: Vec(Notification) = .{},
    notification_permission: c_int = 1,
    menus: Vec(MenuItem) = .{},
    tabs: Vec(Tab) = .{},
    windows: Vec(Window) = .{},
    groups: Vec(TabGroup) = .{},
    next_tab_id: c_int = 1,
    next_window_id: c_int = 1,
    next_group_id: c_int = 1,
    focused_window_id: c_int = -1,
    commands: Vec(Command) = .{},
    granted_permissions: Vec(Z) = .{},
    granted_origins: Vec(Z) = .{},
    decision_fn: ?DecisionFn = null,
    decision_ud: ?*anyopaque = null,
    omnibox_default: Z,
    omnibox_suggestions: Z,
    suggestion_fn: ?SuggestionFn = null,
    suggestion_ud: ?*anyopaque = null,
    closed_sessions: Vec(ClosedSession) = .{},
    session_devices_json: ?Z = null,
    next_session_id: i64 = 1,
    reading_list: Vec(ReadingEntry) = .{},
    managed: Vec(ManagedExt) = .{},
    storage_local: StorageAreaExt,
    storage_sync: StorageAreaExt,
    storage_session: StorageAreaExt,
    storage_path: ?Z = null,
    sync_write_times: Vec(i64) = .{},
    bg_kind: c_int = 0,
    bg_persistent: bool = false,
    bg_started_ms: i64 = 0,
    bg_last_activity_ms: i64 = 0,
    actions: Vec(ActionState) = .{},
    ports: Vec(*Port) = .{},
    message_fn: ?MessageFn = null,
    message_ud: ?*anyopaque = null,
    executor_fn: ?ExecutorFn = null,
    executor_ud: ?*anyopaque = null,
    content_scripts: Vec(ContentScriptReg) = .{},
    css_injections: Vec(CssInjection) = .{},
    dnr_rules: Vec(DnrRule) = .{},
    matched_rules: Vec(MatchedRule) = .{},
    matched_head: usize = 0,
    matched_recording: bool = true,
    matched_record_failed: bool = false,
    state_exact_commands: bool = false,
    dnr_action_options_display: bool = false,
    side_panel_json: ?Z = null,
    dnr_dynamic_count: usize = 0,
    dnr_session_count: usize = 0,
    dnr_regex_count: usize = 0,
    dnr_static_rules: Vec(DnrRule) = .{},
    dnr_static_sets: Vec(StaticRuleset) = .{},
    dnr_static_regex_count: usize = 0,
    allowed_frames: Vec(AllowedFrame) = .{},
    allowed_frame_seq: u64 = 0,
    identity_accounts: Vec(Z) = .{},
    identity_tokens: Vec(IdentityToken) = .{},
    profile_email: Z,
    profile_id: Z,
    ui_fn: ?UiFn = null,
    ui_ud: ?*anyopaque = null,
    auth_flow_pending: bool = false,
    auth_flow_url: Z,
    installed_reason: Z,
    callback_depth: usize = 0,
    destroy_pending: bool = false,
};

fn emit(ctx: *ExtContext, event: []const u8, payload_in: []const u8) void {
    if (ctx.destroy_pending) return;
    ctx.bg_last_activity_ms = nowMs();
    const payload = if (payload_in.len > 262144) "{\"truncated\":true}" else payload_in;
    const ez = dupZ(event) orelse return;
    const pz = dupZ(payload) orelse {
        freeZ(ez);
        return;
    };
    if (ctx.event_log.len >= 512) {
        const first = ctx.event_log.slice()[0];
        freeZ(first.event);
        freeZ(first.payload);
        ctx.event_log.removeAt(0);
    }
    if (!ctx.event_log.append(.{ .event = ez, .payload = pz })) {
        freeZ(ez);
        freeZ(pz);
        return;
    }
    var snapshot = Vec(Listener){};
    defer snapshot.deinit();
    if (!snapshot.ensure(ctx.listeners.len)) return;
    for (ctx.listeners.slice()) |listener| {
        if (eq(sl(listener.event), event)) {
            snapshot.items.?[snapshot.len] = listener;
            snapshot.len += 1;
        }
    }
    if (ctx.callback_depth >= 64) return;
    const dispatch_event = dupZ(event) orelse return;
    defer freeZ(dispatch_event);
    const dispatch_payload = dupZ(payload) orelse return;
    defer freeZ(dispatch_payload);
    ctx.callback_depth += 1;
    defer ctx.callback_depth -= 1;
    for (snapshot.slice()) |listener| {
        if (ctx.destroy_pending) break;
        listener.fn_ptr(listener.ud, dispatch_event, dispatch_payload);
    }
}
fn emitJson(ctx: *ExtContext, event: []const u8, buf: *Bytes) void {
    if (buf.failed) {
        emit(ctx, event, "{\"truncated\":true}");
        return;
    }
    emit(ctx, event, buf.slice());
}
fn setLastError(ctx: *ExtContext, msg: []const u8) void {
    const next = dupZ(msg) orelse return;
    freeZ(ctx.last_error);
    ctx.last_error = next;
}
fn failInvalid(ctx: *ExtContext, msg: []const u8) c_int {
    setLastError(ctx, msg);
    return abi.ERR_INVALID;
}
fn eqCi(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        var lx = x;
        var ly = y;
        if (lx >= 'A' and lx <= 'Z') lx += 32;
        if (ly >= 'A' and ly <= 'Z') ly += 32;
        if (lx != ly) return false;
    }
    return true;
}
fn eqAny(value: []const u8, names: []const []const u8) bool {
    for (names) |name| {
        if (eq(value, name)) return true;
    }
    return false;
}
fn jsonWsAt(json: []const u8, i: *usize) void {
    while (i.* < json.len and isWs(json[i.*])) i.* += 1;
}
fn jsonStringAt(json: []const u8, i: *usize) bool {
    if (i.* >= json.len or json[i.*] != '"') return false;
    i.* += 1;
    while (i.* < json.len) {
        const ch = json[i.*];
        i.* += 1;
        if (ch == '"') return true;
        if (ch < 0x20) return false;
        if (ch == '\\') {
            if (i.* >= json.len) return false;
            const esc = json[i.*];
            i.* += 1;
            if (esc == 'u') {
                if (i.* + 4 > json.len) return false;
                var j: usize = 0;
                while (j < 4) : (j += 1) {
                    if (hexDigit(json[i.* + j]) == null) return false;
                }
                i.* += 4;
            } else if (esc != '"' and esc != '\\' and esc != '/' and esc != 'b' and esc != 'f' and esc != 'n' and esc != 'r' and esc != 't') return false;
        }
    }
    return false;
}
fn jsonValueAt(json: []const u8, i: *usize, depth: u32) bool {
    if (depth > 512) return false;
    jsonWsAt(json, i);
    if (i.* >= json.len) return false;
    const ch = json[i.*];
    if (ch == '"') return jsonStringAt(json, i);
    if (ch == '{') {
        i.* += 1;
        jsonWsAt(json, i);
        if (i.* < json.len and json[i.*] == '}') {
            i.* += 1;
            return true;
        }
        while (true) {
            jsonWsAt(json, i);
            if (!jsonStringAt(json, i)) return false;
            jsonWsAt(json, i);
            if (i.* >= json.len or json[i.*] != ':') return false;
            i.* += 1;
            if (!jsonValueAt(json, i, depth + 1)) return false;
            jsonWsAt(json, i);
            if (i.* < json.len and json[i.*] == ',') {
                i.* += 1;
                continue;
            }
            if (i.* < json.len and json[i.*] == '}') {
                i.* += 1;
                return true;
            }
            return false;
        }
    }
    if (ch == '[') {
        i.* += 1;
        jsonWsAt(json, i);
        if (i.* < json.len and json[i.*] == ']') {
            i.* += 1;
            return true;
        }
        while (true) {
            if (!jsonValueAt(json, i, depth + 1)) return false;
            jsonWsAt(json, i);
            if (i.* < json.len and json[i.*] == ',') {
                i.* += 1;
                continue;
            }
            if (i.* < json.len and json[i.*] == ']') {
                i.* += 1;
                return true;
            }
            return false;
        }
    }
    if (ch == 't') {
        if (i.* + 4 <= json.len and eq(json[i.* .. i.* + 4], "true")) {
            i.* += 4;
            return true;
        }
        return false;
    }
    if (ch == 'f') {
        if (i.* + 5 <= json.len and eq(json[i.* .. i.* + 5], "false")) {
            i.* += 5;
            return true;
        }
        return false;
    }
    if (ch == 'n') {
        if (i.* + 4 <= json.len and eq(json[i.* .. i.* + 4], "null")) {
            i.* += 4;
            return true;
        }
        return false;
    }
    if (ch == '-' or (ch >= '0' and ch <= '9')) {
        if (ch == '-') i.* += 1;
        if (i.* >= json.len) return false;
        if (json[i.*] == '0') {
            i.* += 1;
        } else if (json[i.*] >= '1' and json[i.*] <= '9') {
            while (i.* < json.len and json[i.*] >= '0' and json[i.*] <= '9') i.* += 1;
        } else return false;
        if (i.* < json.len and json[i.*] == '.') {
            i.* += 1;
            if (i.* >= json.len or json[i.*] < '0' or json[i.*] > '9') return false;
            while (i.* < json.len and json[i.*] >= '0' and json[i.*] <= '9') i.* += 1;
        }
        if (i.* < json.len and (json[i.*] == 'e' or json[i.*] == 'E')) {
            i.* += 1;
            if (i.* < json.len and (json[i.*] == '+' or json[i.*] == '-')) i.* += 1;
            if (i.* >= json.len or json[i.*] < '0' or json[i.*] > '9') return false;
            while (i.* < json.len and json[i.*] >= '0' and json[i.*] <= '9') i.* += 1;
        }
        return true;
    }
    return false;
}
fn validJson(json: []const u8) bool {
    var i: usize = 0;
    if (!jsonValueAt(json, &i, 0)) return false;
    jsonWsAt(json, &i);
    return i == json.len;
}
fn validJsonObject(json: []const u8) bool {
    var i: usize = 0;
    jsonWsAt(json, &i);
    if (i >= json.len or json[i] != '{') return false;
    return validJson(json);
}
fn csvAllIn(csv: []const u8, names: []const []const u8, case_insensitive: bool) bool {
    var parts = Vec(Z){};
    defer freeZList(&parts);
    if (!splitCsv(csv, &parts)) return false;
    for (parts.slice()) |part| {
        var ok = false;
        for (names) |name| {
            if (eq(sl(part), name)) ok = true;
            if (case_insensitive and eqCi(sl(part), name)) ok = true;
        }
        if (!ok) return false;
    }
    return true;
}
fn callUi(ctx: *ExtContext, kind: []const u8, payload: []const u8, out_result: ?*?Z) c_int {
    const f = ctx.ui_fn orelse return abi.ERR_UNSUPPORTED;
    const ud = ctx.ui_ud;
    const kind_z = dupZ(kind) orelse return abi.ERR_OOM;
    defer freeZ(kind_z);
    const payload_z = dupZ(payload) orelse return abi.ERR_OOM;
    defer freeZ(payload_z);
    var result: ?Z = null;
    ctx.callback_depth += 1;
    const rc = f(ud, kind_z, payload_z, &result);
    ctx.callback_depth -= 1;
    if (sl(result).len > 16 * 1024 * 1024) {
        freeZ(result);
        return abi.ERR_INVALID;
    }
    if (out_result) |o| {
        o.* = result;
    } else freeZ(result);
    return rc;
}
export fn if_ea_set_ui_host(ctx: ?*ExtContext, fn_ptr: ?UiFn, ud: ?*anyopaque) callconv(.c) void {
    const v = ctx orelse return;
    v.ui_fn = fn_ptr;
    v.ui_ud = ud;
}
export fn if_ea_ui_host_registered(ctx: ?*const ExtContext) callconv(.c) bool {
    const v = ctx orelse return false;
    return v.ui_fn != null;
}
export fn if_ea_notifications_shown_count(ctx: ?*const ExtContext) callconv(.c) usize {
    const v = ctx orelse return 0;
    var n: usize = 0;
    for (v.notifications.slice()) |notif| {
        if (notif.shown) n += 1;
    }
    return n;
}

export fn if_ea_free(p: ?*anyopaque) callconv(.c) void {
    c.free(p);
}
export fn if_ea_context_new(id: ?CZ, name: ?CZ, version: ?CZ) callconv(.c) ?*ExtContext {
    if (sl(id).len > 1024 or sl(name).len > 8192 or sl(version).len > 256) return null;
    const ctx = abi.create(ExtContext) orelse return null;
    ctx.id = dupZ(sl(id)) orelse {
        c.free(@ptrCast(ctx));
        return null;
    };
    ctx.name = dupZ(sl(name)) orelse {
        freeZ(ctx.id);
        c.free(@ptrCast(ctx));
        return null;
    };
    ctx.version = dupZ(sl(version)) orelse {
        freeZ(ctx.id);
        freeZ(ctx.name);
        c.free(@ptrCast(ctx));
        return null;
    };
    ctx.manifest_json = dupZ("{}") orelse {
        freeZ(ctx.id);
        freeZ(ctx.name);
        freeZ(ctx.version);
        c.free(@ptrCast(ctx));
        return null;
    };
    ctx.cookie_jar = if_wa_cookie_jar_new() orelse {
        freeZ(ctx.id);
        freeZ(ctx.name);
        freeZ(ctx.version);
        freeZ(ctx.manifest_json);
        c.free(@ptrCast(ctx));
        return null;
    };
    ctx.omnibox_default = dupZ("") orelse {
        if_ea_context_destroy(ctx);
        return null;
    };
    ctx.omnibox_suggestions = dupZ("[]") orelse {
        if_ea_context_destroy(ctx);
        return null;
    };
    ctx.storage_local = .{ .quota_total = 10 * 1024 * 1024, .quota_item = 10 * 1024 * 1024, .max_items = 100000 };
    ctx.storage_sync = .{ .quota_total = 102400, .quota_item = 8192, .max_items = 512 };
    ctx.storage_session = .{ .quota_total = 10 * 1024 * 1024, .quota_item = 10 * 1024 * 1024, .max_items = 100000 };
    ctx.notification_permission = 1;
    ctx.next_bookmark_id = 100;
    ctx.next_download_id = 1;
    ctx.next_tab_id = 1;
    ctx.next_window_id = 1;
    ctx.next_group_id = 1;
    ctx.focused_window_id = -1;
    ctx.next_session_id = 1;
    ctx.profile_email = dupZ("") orelse {
        if_ea_context_destroy(ctx);
        return null;
    };
    ctx.profile_id = dupZ("") orelse {
        if_ea_context_destroy(ctx);
        return null;
    };
    ctx.auth_flow_url = dupZ("") orelse {
        if_ea_context_destroy(ctx);
        return null;
    };
    ctx.installed_reason = dupZ("") orelse {
        if_ea_context_destroy(ctx);
        return null;
    };
    const roots = [_]struct { id: []const u8, parent: []const u8, title: []const u8 }{
        .{ .id = "0", .parent = "", .title = "" },
        .{ .id = "1", .parent = "0", .title = "Bookmarks Bar" },
        .{ .id = "2", .parent = "0", .title = "Other Bookmarks" },
        .{ .id = "3", .parent = "0", .title = "Mobile Bookmarks" },
    };
    for (roots, 0..) |root, i| {
        const node_id = dupZ(root.id) orelse {
            if_ea_context_destroy(ctx);
            return null;
        };
        const node_parent = dupZ(root.parent) orelse {
            freeZ(node_id);
            if_ea_context_destroy(ctx);
            return null;
        };
        const node_title = dupZ(root.title) orelse {
            freeZ(node_id);
            freeZ(node_parent);
            if_ea_context_destroy(ctx);
            return null;
        };
        const node = BookmarkNode{
            .id = node_id,
            .parent_id = node_parent,
            .title = node_title,
            .date_added = nowMs(),
            .index = @intCast(i),
        };
        if (!ctx.bookmarks.append(node)) {
            freeZ(node.id);
            freeZ(node.parent_id);
            freeZ(node.title);
            if_ea_context_destroy(ctx);
            return null;
        }
    }
    return ctx;
}
fn freeBookmarkNode(n: *BookmarkNode) void {
    freeZ(n.id);
    freeZ(n.parent_id);
    freeZ(n.title);
    freeZ(n.url);
}
fn freeDownload(d: *Download) void {
    freeZ(d.url);
    freeZ(d.filename);
    freeZ(d.danger);
    freeZ(d.mime);
    freeZ(d.error_text);
    freeZ(d.by_extension_id);
}
fn freeNotification(n: *Notification) void {
    freeZ(n.id);
    freeZ(n.typ);
    freeZ(n.title);
    freeZ(n.message);
    freeZ(n.icon_url);
    freeZList(&n.buttons);
}
fn freeMenu(m: *MenuItem) void {
    freeZ(m.id);
    freeZ(m.title);
    freeZ(m.parent_id);
    freeZ(m.typ);
    freeZList(&m.document_url_patterns);
    freeZList(&m.target_url_patterns);
}
fn freeTab(t: *Tab) void {
    freeZ(t.url);
    freeZ(t.title);
    freeZ(t.status);
    freeZ(t.fav_icon_url);
}
fn freeWindow(w: *Window) void {
    freeZ(w.typ);
    freeZ(w.state);
}
fn freeGroup(g: *TabGroup) void {
    freeZ(g.title);
    freeZ(g.color);
}
fn freeManaged(m: *ManagedExt) void {
    freeZ(m.id);
    freeZ(m.name);
    freeZ(m.version);
    freeZ(m.description);
    freeZ(m.typ);
    freeZ(m.install_type);
    freeZList(&m.permissions);
    freeZList(&m.host_permissions);
    freeZ(m.homepage_url);
    freeZ(m.update_url);
}
fn freeAction(a: *ActionState) void {
    freeZ(a.badge_text);
    freeZ(a.badge_color);
    freeZ(a.title);
    freeZ(a.icon);
    freeZ(a.popup);
}
fn freeContentScript(s: *ContentScriptReg) void {
    freeZ(s.id);
    freeZList(&s.matches);
    freeZList(&s.exclude_matches);
    freeZList(&s.include_globs);
    freeZList(&s.exclude_globs);
    freeZList(&s.js);
    freeZList(&s.css);
    freeZ(s.run_at);
    freeZ(s.world);
}
fn freeDnrRule(r: *DnrRule) void {
    freeZ(r.action);
    freeZ(r.redirect_url);
    freeZ(r.regex_substitution);
    freeZ(r.url_filter);
    freeZ(r.filter_literal);
    freeZ(r.regex_literal);
    r.tab_index.deinit();
    r.excl_tab_index.deinit();
    r.req_dom_index.deinit();
    r.excl_req_dom_index.deinit();
    r.ini_dom_index.deinit();
    r.excl_ini_dom_index.deinit();
    freeZ(r.regex_filter);
    freeZList(&r.resource_types);
    freeZList(&r.excluded_resource_types);
    freeZList(&r.request_domains);
    freeZList(&r.excluded_request_domains);
    freeZList(&r.initiator_domains);
    freeZList(&r.excluded_initiator_domains);
    freeZList(&r.request_methods);
    freeZList(&r.excluded_request_methods);
    r.tab_ids.deinit();
    r.excluded_tab_ids.deinit();
    freeZ(r.domain_type);
    freeZ(r.extension_path);
    freeZ(r.transform_json);
    freeZ(r.ruleset_id);
    freePairs(&r.header_ops);
}
export fn if_ea_context_destroy(ctx_in: ?*ExtContext) callconv(.c) void {
    const ctx = ctx_in orelse return;
    if (ctx.callback_depth > 0) {
        ctx.destroy_pending = true;
        return;
    }
    for (ctx.ports.slice()) |port| {
        freeZ(port.name);
        freeZ(port.sender_id);
        freeZList(&port.inbox);
        c.free(@ptrCast(port));
    }
    ctx.ports.deinit();
    for (ctx.listeners.slice()) |l| freeZ(l.event);
    ctx.listeners.deinit();
    for (ctx.event_log.slice()) |e| {
        freeZ(e.event);
        freeZ(e.payload);
    }
    ctx.event_log.deinit();
    if (@intFromPtr(ctx.cookie_jar) != 0) if_wa_cookie_jar_destroy(ctx.cookie_jar);
    for (ctx.bookmarks.slice()) |*n| freeBookmarkNode(n);
    ctx.bookmarks.deinit();
    for (ctx.history.slice()) |h| {
        freeZ(h.url);
        freeZ(h.title);
    }
    ctx.history.deinit();
    for (ctx.downloads.slice()) |*d| freeDownload(d);
    ctx.downloads.deinit();
    for (ctx.alarms.slice()) |a| freeZ(a.name);
    ctx.alarms.deinit();
    for (ctx.notifications.slice()) |*n| freeNotification(n);
    ctx.notifications.deinit();
    for (ctx.menus.slice()) |*m| freeMenu(m);
    ctx.menus.deinit();
    for (ctx.tabs.slice()) |*t| freeTab(t);
    ctx.tabs.deinit();
    for (ctx.windows.slice()) |*w| freeWindow(w);
    ctx.windows.deinit();
    for (ctx.groups.slice()) |*g| freeGroup(g);
    ctx.groups.deinit();
    for (ctx.commands.slice()) |cmd| {
        freeZ(cmd.name);
        freeZ(cmd.description);
        freeZ(cmd.shortcut);
    }
    ctx.commands.deinit();
    freeZList(&ctx.granted_permissions);
    freeZList(&ctx.granted_origins);
    for (ctx.closed_sessions.slice()) |s| {
        freeZ(s.session_id);
        freeZ(s.url);
        freeZ(s.title);
    }
    ctx.closed_sessions.deinit();
    freeZ(ctx.session_devices_json);
    for (ctx.reading_list.slice()) |r| {
        freeZ(r.url);
        freeZ(r.title);
    }
    ctx.reading_list.deinit();
    for (ctx.managed.slice()) |*m| freeManaged(m);
    ctx.managed.deinit();
    freePairs(&ctx.storage_local.pairs);
    freePairs(&ctx.storage_sync.pairs);
    freePairs(&ctx.storage_session.pairs);
    pairIndexDeinit(&ctx.storage_local.index);
    pairIndexDeinit(&ctx.storage_sync.index);
    pairIndexDeinit(&ctx.storage_session.index);
    ctx.sync_write_times.deinit();
    freeZ(ctx.storage_path);
    for (ctx.actions.slice()) |*a| freeAction(a);
    ctx.actions.deinit();
    for (ctx.content_scripts.slice()) |*s| freeContentScript(s);
    ctx.content_scripts.deinit();
    for (ctx.css_injections.slice()) |inj| {
        freeZ(inj.css);
        freeZ(inj.origin);
    }
    ctx.css_injections.deinit();
    for (ctx.dnr_rules.slice()) |*r| freeDnrRule(r);
    ctx.dnr_rules.deinit();
    for (ctx.dnr_static_rules.slice()) |*r| freeDnrRule(r);
    ctx.dnr_static_rules.deinit();
    for (ctx.dnr_static_sets.slice()) |set| freeZ(set.id);
    ctx.dnr_static_sets.deinit();
    for (ctx.matched_rules.slice()[ctx.matched_head..]) |m| {
        freeZ(m.url);
        freeZ(m.ruleset_id);
    }
    ctx.matched_rules.deinit();
    ctx.allowed_frames.deinit();
    freeZList(&ctx.identity_accounts);
    for (ctx.identity_tokens.slice()) |t| {
        freeZ(t.account);
        freeZ(t.scopes);
        freeZ(t.token);
    }
    ctx.identity_tokens.deinit();
    freeZ(ctx.id);
    freeZ(ctx.name);
    freeZ(ctx.version);
    freeZ(ctx.manifest_json);
    freeZ(ctx.last_error);
    freeZ(ctx.omnibox_default);
    freeZ(ctx.omnibox_suggestions);
    freeZ(ctx.profile_email);
    freeZ(ctx.profile_id);
    freeZ(ctx.side_panel_json);
    freeZ(ctx.auth_flow_url);
    freeZ(ctx.installed_reason);
    c.free(@ptrCast(ctx));
}
export fn if_ea_add_listener(ctx: ?*ExtContext, event: ?CZ, fn_ptr: ?EventFn, ud: ?*anyopaque) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const f = fn_ptr orelse return abi.ERR_INVALID;
    if (sl(event).len == 0 or sl(event).len > 256) return failInvalid(v, "Invalid argument: event name is required");
    if (v.listeners.len >= 1024) return failInvalid(v, "Invalid argument: too many event listeners");
    const ez = dupZ(sl(event)) orelse return abi.ERR_OOM;
    if (!v.listeners.append(.{ .event = ez, .fn_ptr = f, .ud = ud })) {
        freeZ(ez);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_ea_remove_listeners(ctx: ?*ExtContext, event: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < v.listeners.len) {
        if (eq(sl(v.listeners.slice()[i].event), sl(event))) {
            freeZ(v.listeners.slice()[i].event);
            v.listeners.removeAt(i);
        } else i += 1;
    }
    return abi.OK;
}
export fn if_ea_event_count(ctx: ?*const ExtContext, event: ?CZ) callconv(.c) usize {
    const v = ctx orelse return 0;
    if (event == null) return v.event_log.len;
    var n: usize = 0;
    for (v.event_log.slice()) |e| {
        if (eq(sl(e.event), sl(event))) n += 1;
    }
    return n;
}
export fn if_ea_event_at(ctx: ?*const ExtContext, idx: usize, out_event: *?Z, out_payload: *?Z) callconv(.c) c_int {
    out_event.* = null;
    out_payload.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (idx >= v.event_log.len) return abi.ERR_NOT_FOUND;
    const e = v.event_log.slice()[idx];
    var rc = setOutZ(out_event, sl(e.event));
    if (rc != abi.OK) return rc;
    rc = setOutZ(out_payload, sl(e.payload));
    if (rc != abi.OK) {
        freeZ(out_event.*);
        out_event.* = null;
    }
    return rc;
}
export fn if_ea_event_clear(ctx: ?*ExtContext) callconv(.c) void {
    const v = ctx orelse return;
    for (v.event_log.slice()) |e| {
        freeZ(e.event);
        freeZ(e.payload);
    }
    v.event_log.clear();
}
export fn if_ea_last_error(ctx: ?*const ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (v.last_error) |e| return setOutZ(out, sl(e));
    return abi.ERR_NOT_FOUND;
}
export fn if_ea_clear_last_error(ctx: ?*ExtContext) callconv(.c) void {
    const v = ctx orelse return;
    freeZ(v.last_error);
    v.last_error = null;
}

fn storageAreaByKind(ctx: *ExtContext, kind: c_int) ?*StorageAreaExt {
    if (kind == 0) return &ctx.storage_local;
    if (kind == 1) return &ctx.storage_sync;
    if (kind == 2) return &ctx.storage_session;
    return null;
}
fn storageKindName(kind: c_int) []const u8 {
    if (kind == 0) return "local";
    if (kind == 1) return "sync";
    return "session";
}
fn extStorageSave(ctx: *ExtContext) c_int {
    const path = ctx.storage_path orelse return abi.OK;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("AMEX1")) return abi.ERR_OOM;
    const areas = [_]*StorageAreaExt{ &ctx.storage_local, &ctx.storage_sync };
    for (areas) |area| {
        if (!putU32(&buf, @intCast(area.pairs.len))) return abi.ERR_OOM;
        for (area.pairs.slice()) |pr| {
            if (!putStr(&buf, sl(pr.name))) return abi.ERR_OOM;
            if (!putStr(&buf, sl(pr.value))) return abi.ERR_OOM;
        }
    }
    if (!writeWholeFileAtomic(path, buf.slice())) return abi.ERR_IO;
    return abi.OK;
}
fn syncWritePrune(v: *ExtContext, now: i64) void {
    var write: usize = 0;
    for (v.sync_write_times.slice()) |t| {
        if (t > 0 and t <= satAddI64(now, 60000) and (t > now or now - t < 3600000)) {
            v.sync_write_times.items.?[write] = t;
            write += 1;
        }
    }
    v.sync_write_times.len = write;
}
fn syncWriteCheck(v: *ExtContext) c_int {
    const now = nowMs();
    syncWritePrune(v, now);
    var minute_count: usize = 0;
    for (v.sync_write_times.slice()) |t| {
        if (t <= now and now - t < 60000) minute_count += 1;
    }
    if (minute_count >= 120) {
        setLastError(v, "MAX_WRITE_OPERATIONS_PER_MINUTE quota exceeded");
        return abi.ERR_UNSUPPORTED;
    }
    if (v.sync_write_times.len >= 1800) {
        setLastError(v, "MAX_WRITE_OPERATIONS_PER_HOUR quota exceeded");
        return abi.ERR_UNSUPPORTED;
    }
    return abi.OK;
}
fn syncWriteRecord(v: *ExtContext) bool {
    const now = nowMs();
    syncWritePrune(v, now);
    if (v.sync_write_times.len >= 1800) return false;
    return v.sync_write_times.append(now);
}
fn syncWriteReserve(v: *ExtContext) c_int {
    const rc = syncWriteCheck(v);
    if (rc != abi.OK) return rc;
    if (!syncWriteRecord(v)) {
        setLastError(v, "storage.sync write could not be recorded");
        return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_ea_storage_restore_sync_write_times(ctx: ?*ExtContext, json: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const text = trim(sl(json));
    if (text.len < 2 or text[0] != '[' or text[text.len - 1] != ']') return failInvalid(v, "Invalid argument: write times must be a JSON array");
    var times = Vec(i64){};
    defer times.deinit();
    const inner = trim(text[1 .. text.len - 1]);
    if (inner.len > 0) {
        var rest = inner;
        while (rest.len > 0) {
            const comma = indexOf(rest, ",");
            const part = trim(if (comma) |ci| rest[0..ci] else rest);
            var value: i64 = 0;
            var digits: usize = 0;
            for (part) |ch| {
                if (ch < '0' or ch > '9') return failInvalid(v, "Invalid argument: write times must be timestamps");
                value = value * 10 + (ch - '0');
                digits += 1;
                if (digits > 15) return failInvalid(v, "Invalid argument: write time is out of range");
            }
            if (digits == 0) return failInvalid(v, "Invalid argument: write times must be timestamps");
            if (times.len >= 1800) return failInvalid(v, "Invalid argument: too many write times");
            if (!times.append(value)) return abi.ERR_OOM;
            if (comma) |ci| {
                if (trim(rest[ci + 1 ..]).len == 0) return failInvalid(v, "Invalid argument: write times must be timestamps");
                rest = rest[ci + 1 ..];
            } else rest = "";
        }
    }
    var old_times = v.sync_write_times;
    v.sync_write_times = times;
    times = .{};
    old_times.deinit();
    syncWritePrune(v, nowMs());
    return abi.OK;
}
export fn if_ea_storage_open(ctx: ?*ExtContext, path: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const p = path orelse return abi.ERR_INVALID;
    if (sl(p).len == 0 or sl(p).len > 4096) return abi.ERR_INVALID;
    var data = Bytes{};
    defer data.deinit();
    const read_rc = readWholeFile(p, &data);
    if (read_rc == abi.ERR_NOT_FOUND) {
        const np = dupZ(sl(p)) orelse return abi.ERR_OOM;
        freePairs(&v.storage_local.pairs);
        freePairs(&v.storage_sync.pairs);
        v.storage_local.pairs = .{};
        v.storage_sync.pairs = .{};
        pairIndexInvalidate(&v.storage_local.index);
        pairIndexInvalidate(&v.storage_sync.index);
        v.storage_local.total_bytes = 0;
        v.storage_sync.total_bytes = 0;
        freeZ(v.storage_path);
        v.storage_path = np;
        return abi.OK;
    }
    if (read_rc != abi.OK) return read_rc;
    if (data.len < 5 or !eq(data.slice()[0..5], "AMEX1")) return abi.ERR_PARSE;
    var loaded_local = Vec(Pair){};
    var loaded_sync = Vec(Pair){};
    var loaded_indexes = [_]PairIndex{ .{}, .{} };
    defer pairIndexDeinit(&loaded_indexes[0]);
    defer pairIndexDeinit(&loaded_indexes[1]);
    defer freePairs(&loaded_local);
    defer freePairs(&loaded_sync);
    const loaded = [_]*Vec(Pair){ &loaded_local, &loaded_sync };
    const quotas = [_]usize{ v.storage_local.quota_total, v.storage_sync.quota_total };
    const max_items = [_]usize{ v.storage_local.max_items, v.storage_sync.max_items };
    var r = Reader{ .data = data.slice(), .pos = 5 };
    for (loaded, 0..) |list, ai| {
        const count = r.u32v() orelse return abi.ERR_PARSE;
        if (count > max_items[ai]) return abi.ERR_PARSE;
        var total: usize = 0;
        var i: u32 = 0;
        while (i < count) : (i += 1) {
            const k = r.str() orelse return abi.ERR_PARSE;
            const val = r.str() orelse return abi.ERR_PARSE;
            if (k.len == 0 or k.len > 8192) return abi.ERR_PARSE;
            if (k.len + val.len > (if (ai == 0) v.storage_local.quota_item else v.storage_sync.quota_item)) return abi.ERR_PARSE;
            if (!validJson(val)) return abi.ERR_PARSE;
            if (pairIndexFind(&loaded_indexes[ai], list, k) != null) return abi.ERR_PARSE;
            total += k.len + val.len;
            if (total > quotas[ai]) return abi.ERR_PARSE;
            if (pairsSetIndexed(list, &loaded_indexes[ai], k, val) != abi.OK) return abi.ERR_OOM;
        }
    }
    if (r.pos != data.len) return abi.ERR_PARSE;
    const np = dupZ(sl(p)) orelse return abi.ERR_OOM;
    freePairs(&v.storage_local.pairs);
    freePairs(&v.storage_sync.pairs);
    v.storage_local.pairs = loaded_local;
    v.storage_sync.pairs = loaded_sync;
    pairIndexInvalidate(&v.storage_local.index);
    pairIndexInvalidate(&v.storage_sync.index);
    v.storage_local.total_bytes = storageBytesInUse(&v.storage_local);
    v.storage_sync.total_bytes = storageBytesInUse(&v.storage_sync);
    loaded_local = .{};
    loaded_sync = .{};
    freeZ(v.storage_path);
    v.storage_path = np;
    return abi.OK;
}
export fn if_ea_storage_get(ctx: ?*ExtContext, kind: c_int, keys_csv: ?CZ, defaults_json: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (keys_csv == null or sl(keys_csv).len == 0) return storageGetWithKeys(v, kind, null, defaults_json, out);
    var keys = Vec(Z){};
    defer freeZList(&keys);
    if (!splitCsvEscaped(sl(keys_csv), &keys)) return abi.ERR_OOM;
    return storageGetWithKeys(v, kind, &keys, defaults_json, out);
}
fn storageGetWithKeys(v: *ExtContext, kind: c_int, keys_in: ?*Vec(Z), defaults_json: ?CZ, out: *?Z) c_int {
    const area = storageAreaByKind(v, kind) orelse return failInvalid(v, "Invalid storage area");
    if (defaults_json) |d| {
        if (sl(d).len > 0 and !validJsonObject(sl(d))) return failInvalid(v, "Invalid argument: defaults must be an object");
    }
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('{')) return abi.ERR_OOM;
    var first = true;
    if (keys_in == null) {
        for (area.pairs.slice()) |pr| {
            if (!first) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            first = false;
            if (!appendJsonStr(&buf, sl(pr.name))) return abi.ERR_OOM;
            if (!buf.append(':')) return abi.ERR_OOM;
            if (!buf.appendSlice(sl(pr.value))) return abi.ERR_OOM;
        }
    } else {
        const keys = keys_in.?;
        var default_pairs = Vec(Pair){};
        defer freePairs(&default_pairs);
        var default_index = PairIndex{};
        defer pairIndexDeinit(&default_index);
        var defaults_ok = false;
        if (defaults_json != null and sl(defaults_json).len > 0) {
            defaults_ok = parseFlatJsonObjectIndexed(sl(defaults_json), &default_pairs, &default_index) == abi.OK;
        }
        var seen = PairIndex{};
        defer pairIndexDeinit(&seen);
        seen.valid = true;
        if (!seen.entries.ensure(16)) return abi.ERR_OOM;
        seen.entries.len = seen.entries.cap;
        for (seen.entries.slice()) |*entry| entry.* = .{};
        for (keys.slice(), 0..) |key, ki| {
            if ((seen.used + seen.tombstones + 1) * 10 >= seen.entries.len * 7) {
                var cap: usize = seen.entries.len * 2;
                if (cap < 16) cap = 16;
                var fresh = PairIndex{};
                fresh.valid = true;
                if (!fresh.entries.ensure(cap)) return abi.ERR_OOM;
                fresh.entries.len = fresh.entries.cap;
                for (fresh.entries.slice()) |*entry| entry.* = .{};
                for (seen.entries.slice()) |entry| {
                    if (entry.state == 1) _ = pairIndexInsertEntry(&fresh, entry.name.?, entry.pair_idx);
                }
                pairIndexDeinit(&seen);
                seen = fresh;
            }
            const before_used = seen.used;
            _ = pairIndexInsertEntry(&seen, key, ki);
            if (seen.used == before_used) continue;
            const value = storageGetValue(area, sl(key));
            if (value == null and defaults_json == null) continue;
            if (!first) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            first = false;
            if (!appendJsonStr(&buf, sl(key))) return abi.ERR_OOM;
            if (!buf.append(':')) return abi.ERR_OOM;
            if (value) |val| {
                if (!buf.appendSlice(val)) return abi.ERR_OOM;
            } else {
                var default_value: []const u8 = "null";
                if (defaults_ok) {
                    if (pairIndexFind(&default_index, &default_pairs, sl(key))) |di| {
                        default_value = sl(default_pairs.slice()[di].value);
                    }
                }
                if (!buf.appendSlice(default_value)) return abi.ERR_OOM;
            }
        }
    }
    if (!buf.append('}')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn storageBytesInUse(area: *const StorageAreaExt) usize {
    var total: usize = 0;
    for (area.pairs.slice()) |pr| total += sl(pr.name).len + sl(pr.value).len;
    return total;
}
export fn if_ea_storage_get_bytes_in_use(ctx: ?*ExtContext, kind: c_int, keys_csv: ?CZ) callconv(.c) i64 {
    const v = ctx orelse return -1;
    const area = storageAreaByKind(v, kind) orelse return -1;
    if (keys_csv == null or sl(keys_csv).len == 0) return @intCast(area.total_bytes);
    var keys = Vec(Z){};
    defer freeZList(&keys);
    if (!splitCsvEscaped(sl(keys_csv), &keys)) return -1;
    return storageBytesForKeys(area, &keys);
}
fn storageBytesForKeys(area: *StorageAreaExt, keys: *Vec(Z)) i64 {
    var total: usize = 0;
    var seen = PairIndex{};
    defer pairIndexDeinit(&seen);
    seen.valid = true;
    if (!seen.entries.ensure(16)) return -1;
    seen.entries.len = seen.entries.cap;
    for (seen.entries.slice()) |*entry| entry.* = .{};
    for (keys.slice(), 0..) |key, ki| {
        if ((seen.used + seen.tombstones + 1) * 10 >= seen.entries.len * 7) {
            var cap: usize = seen.entries.len * 2;
            if (cap < 16) cap = 16;
            var fresh = PairIndex{};
            fresh.valid = true;
            if (!fresh.entries.ensure(cap)) return -1;
            fresh.entries.len = fresh.entries.cap;
            for (fresh.entries.slice()) |*entry| entry.* = .{};
            for (seen.entries.slice()) |entry| {
                if (entry.state == 1) _ = pairIndexInsertEntry(&fresh, entry.name.?, entry.pair_idx);
            }
            pairIndexDeinit(&seen);
            seen = fresh;
        }
        const before_used = seen.used;
        _ = pairIndexInsertEntry(&seen, key, ki);
        if (seen.used == before_used) continue;
        if (storageGetValue(area, sl(key))) |value| total += sl(key).len + value.len;
    }
    return @intCast(total);
}
fn parseFlatJsonObject(json: []const u8, out: *Vec(Pair)) c_int {
    var idx = PairIndex{};
    defer pairIndexDeinit(&idx);
    return parseFlatJsonObjectIndexed(json, out, &idx);
}
fn parseFlatJsonObjectIndexed(json: []const u8, out: *Vec(Pair), idx: ?*PairIndex) c_int {
    var i: usize = 0;
    while (i < json.len and isWs(json[i])) i += 1;
    if (i >= json.len or json[i] != '{') return abi.ERR_PARSE;
    i += 1;
    while (i < json.len) {
        while (i < json.len and isWs(json[i])) i += 1;
        if (i < json.len and json[i] == '}') {
            i += 1;
            while (i < json.len and isWs(json[i])) i += 1;
            return if (i == json.len) abi.OK else abi.ERR_PARSE;
        }
        if (i >= json.len or json[i] != '"') return abi.ERR_PARSE;
        i += 1;
        var key = Bytes{};
        defer key.deinit();
        var closed = false;
        while (i < json.len) {
            const ch = json[i];
            i += 1;
            if (ch == '"') {
                closed = true;
                break;
            }
            if (ch == '\\' and i < json.len) {
                const esc = json[i];
                i += 1;
                if (esc != '"' and esc != '\\' and esc != '/' and esc != 'b' and esc != 'f' and esc != 'n' and esc != 'r' and esc != 't' and esc != 'u') return abi.ERR_PARSE;
                const decoded: u8 = switch (esc) {
                    'n' => '\n',
                    'r' => '\r',
                    't' => '\t',
                    'b' => 8,
                    'f' => 12,
                    else => esc,
                };
                if (esc == 'u' and i + 4 <= json.len) {
                    var cp: u32 = 0;
                    var j: usize = 0;
                    while (j < 4) : (j += 1) {
                        const hv = hexDigit(json[i + j]) orelse return abi.ERR_PARSE;
                        cp = cp * 16 + hv;
                    }
                    i += 4;
                    if (cp >= 0xD800 and cp <= 0xDBFF and i + 6 <= json.len and json[i] == '\\' and json[i + 1] == 'u') {
                        var lo: u32 = 0;
                        var ok_lo = true;
                        var k: usize = 0;
                        while (k < 4) : (k += 1) {
                            const hv = hexDigit(json[i + 2 + k]) orelse {
                                ok_lo = false;
                                break;
                            };
                            lo = lo * 16 + hv;
                        }
                        if (ok_lo and lo >= 0xDC00 and lo <= 0xDFFF) {
                            cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                            i += 6;
                        }
                    }
                    if (cp >= 0xD800 and cp <= 0xDFFF) return abi.ERR_PARSE;
                    if (!appendUtf8(&key, cp)) return abi.ERR_OOM;
                } else {
                    if (!key.append(decoded)) return abi.ERR_OOM;
                }
            } else {
                if (!key.append(ch)) return abi.ERR_OOM;
            }
        }
        if (!closed) return abi.ERR_PARSE;
        while (i < json.len and isWs(json[i])) i += 1;
        if (i >= json.len or json[i] != ':') return abi.ERR_PARSE;
        i += 1;
        while (i < json.len and isWs(json[i])) i += 1;
        const value_start = i;
        var depth: i32 = 0;
        var in_str = false;
        while (i < json.len) {
            const ch = json[i];
            if (in_str) {
                if (ch == '\\') i += 1 else if (ch == '"') in_str = false;
            } else if (ch == '"') in_str = true else if (ch == '{' or ch == '[') depth += 1 else if (ch == '}' or ch == ']') {
                if (depth == 0) break;
                depth -= 1;
            } else if (ch == ',' and depth == 0) break;
            i += 1;
        }
        const value = trim(json[value_start..i]);
        if (!validJson(value)) return abi.ERR_PARSE;
        if (idx) |index| {
            if (pairsSetIndexed(out, index, key.slice(), value) != abi.OK) return abi.ERR_OOM;
        } else if (pairsSet(out, key.slice(), value) != abi.OK) return abi.ERR_OOM;
        while (i < json.len and isWs(json[i])) i += 1;
        if (i < json.len and json[i] == ',') {
            i += 1;
            continue;
        }
        if (i < json.len and json[i] == '}') {
            i += 1;
            while (i < json.len and isWs(json[i])) i += 1;
            return if (i == json.len) abi.OK else abi.ERR_PARSE;
        }
        return abi.ERR_PARSE;
    }
    return abi.ERR_PARSE;
}
fn hexDigit(ch: u8) ?u32 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}
export fn if_ea_storage_set(ctx: ?*ExtContext, kind: c_int, items_json: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const area = storageAreaByKind(v, kind) orelse return abi.ERR_INVALID;
    var items = Vec(Pair){};
    defer freePairs(&items);
    var items_index = PairIndex{};
    defer pairIndexDeinit(&items_index);
    const rc = parseFlatJsonObjectIndexed(sl(items_json), &items, &items_index);
    if (rc != abi.OK) {
        if (rc == abi.ERR_PARSE) setLastError(v, "Invalid argument: items must be an object with JSON values");
        return rc;
    }
    var new_total = area.total_bytes;
    var new_count = area.pairs.len;
    var has_change = false;
    for (items.slice()) |pr| {
        if (sl(pr.name).len == 0 or sl(pr.name).len > 8192) return failInvalid(v, "Invalid argument: storage key is too long");
        const item_size = sl(pr.name).len + sl(pr.value).len;
        if (item_size > area.quota_item) {
            setLastError(v, "QUOTA_BYTES_PER_ITEM quota exceeded");
            return abi.ERR_UNSUPPORTED;
        }
        if (storageGetValue(area, sl(pr.name))) |old| {
            new_total -= sl(pr.name).len + old.len;
            if (!eq(old, sl(pr.value))) has_change = true;
        } else {
            new_count += 1;
            has_change = true;
        }
        new_total += item_size;
    }
    if (new_total > area.quota_total or new_count > area.max_items) {
        setLastError(v, "QUOTA_BYTES quota exceeded");
        return abi.ERR_UNSUPPORTED;
    }
    if (!has_change) return abi.OK;
    if (kind == 1) {
        const limit_rc = syncWriteReserve(v);
        if (limit_rc != abi.OK) return limit_rc;
    }
    var changes = Bytes{};
    defer changes.deinit();
    if (!changes.append('{')) return abi.ERR_OOM;
    var first = true;
    for (items.slice()) |pr| {
        const old = storageGetValue(area, sl(pr.name));
        if (old) |ov| {
            if (eq(ov, sl(pr.value))) continue;
        }
        if (!first) {
            if (!changes.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!appendJsonStr(&changes, sl(pr.name))) return abi.ERR_OOM;
        if (!changes.appendSlice(":{")) return abi.ERR_OOM;
        if (old) |ov| {
            if (!changes.appendSlice("\"oldValue\":")) return abi.ERR_OOM;
            if (!changes.appendSlice(ov)) return abi.ERR_OOM;
            if (!changes.append(',')) return abi.ERR_OOM;
        }
        if (!changes.appendSlice("\"newValue\":")) return abi.ERR_OOM;
        if (!changes.appendSlice(sl(pr.value))) return abi.ERR_OOM;
        if (!changes.append('}')) return abi.ERR_OOM;
    }
    if (!changes.append('}')) return abi.ERR_OOM;
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"changes\":")) return abi.ERR_OOM;
    if (!payload.appendSlice(changes.slice())) return abi.ERR_OOM;
    if (!payload.appendSlice(",\"areaName\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, storageKindName(kind))) return abi.ERR_OOM;
    if (!payload.append('}')) return abi.ERR_OOM;
    var snapshot = Vec(Pair){};
    defer freePairs(&snapshot);
    const want_snapshot = kind != 2 and v.storage_path != null;
    if (want_snapshot) {
        if (!snapshot.ensure(area.pairs.len)) return abi.ERR_OOM;
        for (area.pairs.slice()) |pr| {
            const nz = dupZ(sl(pr.name)) orelse return abi.ERR_OOM;
            const vz = dupZ(sl(pr.value)) orelse {
                freeZ(nz);
                return abi.ERR_OOM;
            };
            if (!snapshot.append(.{ .name = nz, .value = vz })) {
                freeZ(nz);
                freeZ(vz);
                return abi.ERR_OOM;
            }
        }
    }
    var undo = Vec(Pair){};
    defer freePairs(&undo);
    var undo_index = PairIndex{};
    defer pairIndexDeinit(&undo_index);
    for (items.slice()) |pr| {
        if (storageGetValue(area, sl(pr.name))) |old| {
            if (pairsSetIndexed(&undo, &undo_index, sl(pr.name), old) != abi.OK) return abi.ERR_OOM;
        }
    }
    for (items.slice()) |pr| {
        const old = storageGetValue(area, sl(pr.name));
        if (old) |ov| {
            if (eq(ov, sl(pr.value))) continue;
        }
        if (storageSetPair(area, sl(pr.name), sl(pr.value)) != abi.OK) {
            for (items.slice()) |done| {
                if (pairIndexFind(&undo_index, &undo, sl(done.name))) |ui| {
                    _ = storageSetPair(area, sl(done.name), sl(undo.slice()[ui].value));
                } else {
                    _ = storageRemovePair(area, sl(done.name));
                }
            }
            area.total_bytes = storageBytesInUse(area);
            setLastError(v, "storage write failed and rollback may be incomplete");
            return abi.ERR_OOM;
        }
    }
    if (kind != 2) {
        const save_rc = extStorageSave(v);
        if (save_rc != abi.OK) {
            if (v.storage_path != null) {
                freePairs(&area.pairs);
                area.pairs = snapshot;
                snapshot = .{};
                pairIndexInvalidate(&area.index);
            }
            setLastError(v, "storage write failed");
            return save_rc;
        }
    }
    area.total_bytes = new_total;
    emitJson(v, "storage.onChanged", &payload);
    return abi.OK;
}
export fn if_ea_storage_remove(ctx: ?*ExtContext, kind: c_int, keys_csv: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    var keys = Vec(Z){};
    defer freeZList(&keys);
    if (!splitCsvEscaped(sl(keys_csv), &keys)) return abi.ERR_OOM;
    return storageRemoveWithKeys(v, kind, &keys);
}
fn storageRemoveWithKeys(v: *ExtContext, kind: c_int, keys: *Vec(Z)) c_int {
    const area = storageAreaByKind(v, kind) orelse return abi.ERR_INVALID;
    var undo = Vec(Pair){};
    defer freePairs(&undo);
    var undo_index = PairIndex{};
    defer pairIndexDeinit(&undo_index);
    for (keys.slice()) |key| {
        if (storageGetValue(area, sl(key))) |old| {
            if (pairsSetIndexed(&undo, &undo_index, sl(key), old) != abi.OK) return abi.ERR_OOM;
        }
    }
    if (undo.len == 0) return abi.OK;
    if (kind == 1) {
        const limit_rc = syncWriteReserve(v);
        if (limit_rc != abi.OK) return limit_rc;
    }
    var changes = Bytes{};
    defer changes.deinit();
    if (!changes.append('{')) return abi.ERR_OOM;
    for (undo.slice(), 0..) |pr, i| {
        if (i > 0) {
            if (!changes.append(',')) return abi.ERR_OOM;
        }
        if (!appendJsonStr(&changes, sl(pr.name))) return abi.ERR_OOM;
        if (!changes.appendSlice(":{\"oldValue\":")) return abi.ERR_OOM;
        if (!changes.appendSlice(sl(pr.value))) return abi.ERR_OOM;
        if (!changes.append('}')) return abi.ERR_OOM;
    }
    if (!changes.append('}')) return abi.ERR_OOM;
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"changes\":")) return abi.ERR_OOM;
    if (!payload.appendSlice(changes.slice())) return abi.ERR_OOM;
    if (!payload.appendSlice(",\"areaName\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, storageKindName(kind))) return abi.ERR_OOM;
    if (!payload.append('}')) return abi.ERR_OOM;
    var removed_bytes: usize = 0;
    for (undo.slice()) |pr| {
        removed_bytes += sl(pr.name).len + sl(pr.value).len;
        _ = storageRemovePair(area, sl(pr.name));
    }
    if (kind != 2) {
        const save_rc = extStorageSave(v);
        if (save_rc != abi.OK) {
            var rollback_ok = true;
            for (undo.slice()) |pr| {
                if (storageSetPair(area, sl(pr.name), sl(pr.value)) != abi.OK) rollback_ok = false;
            }
            area.total_bytes = storageBytesInUse(area);
            if (!rollback_ok) setLastError(v, "storage write failed and rollback may be incomplete") else setLastError(v, "storage write failed");
            return save_rc;
        }
    }
    area.total_bytes -= removed_bytes;
    emitJson(v, "storage.onChanged", &payload);
    return abi.OK;
}
export fn if_ea_storage_clear(ctx: ?*ExtContext, kind: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const area = storageAreaByKind(v, kind) orelse return abi.ERR_INVALID;
    if (area.pairs.len == 0) return abi.OK;
    if (kind == 1) {
        const limit_rc = syncWriteReserve(v);
        if (limit_rc != abi.OK) return limit_rc;
    }
    var changes = Bytes{};
    defer changes.deinit();
    if (!changes.append('{')) return abi.ERR_OOM;
    for (area.pairs.slice(), 0..) |pr, i| {
        if (i > 0) {
            if (!changes.append(',')) return abi.ERR_OOM;
        }
        if (!appendJsonStr(&changes, sl(pr.name))) return abi.ERR_OOM;
        if (!changes.appendSlice(":{\"oldValue\":")) return abi.ERR_OOM;
        if (!changes.appendSlice(sl(pr.value))) return abi.ERR_OOM;
        if (!changes.append('}')) return abi.ERR_OOM;
    }
    if (!changes.append('}')) return abi.ERR_OOM;
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"changes\":")) return abi.ERR_OOM;
    if (!payload.appendSlice(changes.slice())) return abi.ERR_OOM;
    if (!payload.appendSlice(",\"areaName\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, storageKindName(kind))) return abi.ERR_OOM;
    if (!payload.append('}')) return abi.ERR_OOM;
    var backup = area.pairs;
    area.pairs = .{};
    pairIndexInvalidate(&area.index);
    if (kind != 2) {
        const save_rc = extStorageSave(v);
        if (save_rc != abi.OK) {
            area.pairs = backup;
            setLastError(v, "storage write failed");
            return save_rc;
        }
    }
    freePairs(&backup);
    area.total_bytes = 0;
    emitJson(v, "storage.onChanged", &payload);
    return abi.OK;
}
export fn if_ea_storage_keys(ctx: ?*ExtContext, kind: c_int, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const area = storageAreaByKind(v, kind) orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    for (area.pairs.slice(), 0..) |pr, i| {
        if (i > 0) {
            if (!buf.append('\n')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice(sl(pr.name))) return abi.ERR_OOM;
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_storage_quota(ctx: ?*ExtContext, kind: c_int, out_total: *usize, out_item: *usize, out_max_items: *usize) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const area = storageAreaByKind(v, kind) orelse return abi.ERR_INVALID;
    out_total.* = area.quota_total;
    out_item.* = area.quota_item;
    out_max_items.* = area.max_items;
    return abi.OK;
}

fn listContains(list: *const Vec(Z), value: []const u8) bool {
    for (list.slice()) |item| {
        if (eq(sl(item), value)) return true;
    }
    return false;
}
fn listAdd(list: *Vec(Z), value: []const u8) bool {
    if (listContains(list, value)) return true;
    if (list.len >= 4096) return false;
    const z = dupZ(value) orelse return false;
    if (!list.append(z)) {
        freeZ(z);
        return false;
    }
    return true;
}
fn listRemove(list: *Vec(Z), value: []const u8) bool {
    var i: usize = 0;
    var removed = false;
    while (i < list.len) {
        if (eq(sl(list.slice()[i]), value)) {
            freeZ(list.slice()[i]);
            list.removeAt(i);
            removed = true;
        } else i += 1;
    }
    return removed;
}
fn originGranted(ctx: *ExtContext, origin: []const u8) bool {
    for (ctx.granted_origins.slice()) |pattern| {
        if (patternContains(sl(pattern), origin)) return true;
    }
    return false;
}
fn knownPermission(name: []const u8) bool {
    const names = [_][]const u8{
        "activeTab", "alarms", "audio", "background", "bookmarks", "browsingData", "certificateProvider",
        "clipboardRead", "clipboardWrite", "contentSettings", "contextMenus", "cookies", "debugger",
        "declarativeContent", "declarativeNetRequest", "declarativeNetRequestFeedback",
        "declarativeNetRequestWithHostAccess", "desktopCapture", "documentScan", "downloads", "downloads.open",
        "downloads.ui", "enterprise.deviceAttributes", "enterprise.hardwarePlatform", "enterprise.networkingAttributes",
        "enterprise.platformKeys", "experimental", "favicon", "fileBrowserHandler", "fileSystemProvider",
        "fontSettings", "gcm", "geolocation", "history", "identity", "identity.email", "idle", "loginState",
        "management", "menus", "nativeMessaging", "notifications", "offscreen", "pageCapture", "platformKeys",
        "power", "printerProvider", "printing", "printingMetrics", "privacy", "processes", "proxy",
        "readingList", "runtime", "scripting", "search", "sessions", "sidePanel", "storage", "system.cpu",
        "system.display", "system.memory", "system.storage", "tabCapture", "tabGroups", "tabs", "topSites",
        "tts", "ttsEngine", "unlimitedStorage", "vpnProvider", "wallpaper", "webNavigation", "webRequest",
        "webRequestBlocking", "webRequestAuthProvider", "browserSettings", "captivePortal",
        "contextualIdentities", "dns", "find", "menus.overrideContext", "pkcs11", "theme", "urlbar",
        "userScripts", "webRequestFilterResponse", "webRequestFilterResponse.serviceWorkerScript",
    };
    for (names) |candidate| {
        if (eq(name, candidate)) return true;
    }
    return false;
}
fn validatePermissionLists(ctx: *ExtContext, perms: *Vec(Z), origins: *Vec(Z)) c_int {
    for (perms.slice()) |perm| {
        if (validMatchPattern(sl(perm))) {
            return failInvalid(ctx, "Invalid argument: host patterns must be requested as origins, not permissions");
        }
        if (!knownPermission(sl(perm))) {
            var buf = Bytes{};
            defer buf.deinit();
            if (buf.appendSlice("Unknown permission '") and buf.appendSlice(sl(perm)) and buf.appendSlice("'.")) {
                setLastError(ctx, buf.slice());
            } else {
                setLastError(ctx, "Unknown permission.");
            }
            return abi.ERR_INVALID;
        }
    }
    for (origins.slice()) |origin| {
        if (!validMatchPattern(sl(origin))) {
            return failInvalid(ctx, "Invalid argument: origin is not a valid match pattern");
        }
    }
    return abi.OK;
}
export fn if_ea_permissions_grant_initial(ctx: ?*ExtContext, permissions_csv: ?CZ, origins_csv: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    var perms = Vec(Z){};
    defer freeZList(&perms);
    var origins = Vec(Z){};
    defer freeZList(&origins);
    if (!splitCsv(sl(permissions_csv), &perms)) return abi.ERR_OOM;
    if (!splitCsv(sl(origins_csv), &origins)) return abi.ERR_OOM;
    const validate_rc = validatePermissionLists(v, &perms, &origins);
    if (validate_rc != abi.OK) return validate_rc;
    var new_perms: usize = 0;
    for (perms.slice()) |p| {
        if (!listContains(&v.granted_permissions, sl(p))) new_perms += 1;
    }
    var new_origins: usize = 0;
    for (origins.slice()) |o| {
        if (!listContains(&v.granted_origins, sl(o))) new_origins += 1;
    }
    if (v.granted_permissions.len + new_perms > 4096 or v.granted_origins.len + new_origins > 4096) return abi.ERR_OOM;
    for (perms.slice()) |p| {
        if (!listAdd(&v.granted_permissions, sl(p))) return abi.ERR_OOM;
    }
    for (origins.slice()) |o| {
        if (!listAdd(&v.granted_origins, sl(o))) return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_ea_permissions_contains(ctx: ?*ExtContext, permissions_csv: ?CZ, origins_csv: ?CZ) callconv(.c) bool {
    const v = ctx orelse return false;
    var perms = Vec(Z){};
    defer freeZList(&perms);
    var origins = Vec(Z){};
    defer freeZList(&origins);
    if (!splitCsv(sl(permissions_csv), &perms)) return false;
    if (!splitCsv(sl(origins_csv), &origins)) return false;
    for (perms.slice()) |p| {
        if (!listContains(&v.granted_permissions, sl(p))) return false;
    }
    for (origins.slice()) |o| {
        if (!originGranted(v, sl(o))) return false;
    }
    return true;
}
export fn if_ea_permissions_set_decision_handler(ctx: ?*ExtContext, fn_ptr: ?DecisionFn, ud: ?*anyopaque) callconv(.c) void {
    const v = ctx orelse return;
    v.decision_fn = fn_ptr;
    v.decision_ud = ud;
}
fn permissionsPayload(perms: *Vec(Z), origins: *Vec(Z), buf: *Bytes) bool {
    if (!buf.appendSlice("{\"permissions\":[")) return false;
    for (perms.slice(), 0..) |p, i| {
        if (i > 0) {
            if (!buf.append(',')) return false;
        }
        if (!appendJsonStr(buf, sl(p))) return false;
    }
    if (!buf.appendSlice("],\"origins\":[")) return false;
    for (origins.slice(), 0..) |o, i| {
        if (i > 0) {
            if (!buf.append(',')) return false;
        }
        if (!appendJsonStr(buf, sl(o))) return false;
    }
    return buf.appendSlice("]}");
}
export fn if_ea_permissions_request(ctx: ?*ExtContext, permissions_csv: ?CZ, origins_csv: ?CZ, out_granted: *bool) callconv(.c) c_int {
    out_granted.* = false;
    const v = ctx orelse return abi.ERR_INVALID;
    var perms = Vec(Z){};
    defer freeZList(&perms);
    var origins = Vec(Z){};
    defer freeZList(&origins);
    if (!splitCsv(sl(permissions_csv), &perms)) return abi.ERR_OOM;
    if (!splitCsv(sl(origins_csv), &origins)) return abi.ERR_OOM;
    if (perms.len == 0 and origins.len == 0) return failInvalid(v, "Invalid argument: at least one permission or origin is required");
    const validate_rc = validatePermissionLists(v, &perms, &origins);
    if (validate_rc != abi.OK) return validate_rc;
    if (if_ea_permissions_contains(ctx, permissions_csv, origins_csv)) {
        out_granted.* = true;
        return abi.OK;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (!permissionsPayload(&perms, &origins, &payload)) return abi.ERR_OOM;
    const payload_z = bytesToZ(&payload) orelse return abi.ERR_OOM;
    defer freeZ(payload_z);
    var approved = false;
    if (v.decision_fn) |f| {
        const ud = v.decision_ud;
        v.callback_depth += 1;
        approved = f(ud, payload_z) != 0;
        v.callback_depth -= 1;
    }
    if (!approved) return abi.OK;
    var added_perms = Vec(Z){};
    defer freeZList(&added_perms);
    var added_origins = Vec(Z){};
    defer freeZList(&added_origins);
    var grant_failed = false;
    for (perms.slice()) |p| {
        if (!listContains(&v.granted_permissions, sl(p))) {
            const z = dupZ(sl(p)) orelse {
                grant_failed = true;
                break;
            };
            if (!added_perms.append(z)) {
                freeZ(z);
                grant_failed = true;
                break;
            }
        }
        if (!listAdd(&v.granted_permissions, sl(p))) {
            grant_failed = true;
            break;
        }
    }
    if (!grant_failed) {
        for (origins.slice()) |o| {
            if (!listContains(&v.granted_origins, sl(o))) {
                const z = dupZ(sl(o)) orelse {
                    grant_failed = true;
                    break;
                };
                if (!added_origins.append(z)) {
                    freeZ(z);
                    grant_failed = true;
                    break;
                }
            }
            if (!listAdd(&v.granted_origins, sl(o))) {
                grant_failed = true;
                break;
            }
        }
    }
    if (grant_failed) {
        for (added_perms.slice()) |p| _ = listRemove(&v.granted_permissions, sl(p));
        for (added_origins.slice()) |o| _ = listRemove(&v.granted_origins, sl(o));
        return abi.ERR_OOM;
    }
    out_granted.* = true;
    var event_payload = Bytes{};
    defer event_payload.deinit();
    if (permissionsPayload(&added_perms, &added_origins, &event_payload)) {
        emitJson(v, "permissions.onAdded", &event_payload);
    }
    return abi.OK;
}
export fn if_ea_permissions_remove(ctx: ?*ExtContext, permissions_csv: ?CZ, origins_csv: ?CZ, out_removed: *bool) callconv(.c) c_int {
    out_removed.* = false;
    const v = ctx orelse return abi.ERR_INVALID;
    var perms = Vec(Z){};
    defer freeZList(&perms);
    var origins = Vec(Z){};
    defer freeZList(&origins);
    if (!splitCsv(sl(permissions_csv), &perms)) return abi.ERR_OOM;
    if (!splitCsv(sl(origins_csv), &origins)) return abi.ERR_OOM;
    var removed_perms = Vec(Z){};
    defer freeZList(&removed_perms);
    var removed_origins = Vec(Z){};
    defer freeZList(&removed_origins);
    for (perms.slice()) |p| {
        if (listRemove(&v.granted_permissions, sl(p))) {
            const z = dupZ(sl(p)) orelse return abi.ERR_OOM;
            if (!removed_perms.append(z)) {
                freeZ(z);
                return abi.ERR_OOM;
            }
        }
    }
    for (origins.slice()) |o| {
        if (listRemove(&v.granted_origins, sl(o))) {
            const z = dupZ(sl(o)) orelse return abi.ERR_OOM;
            if (!removed_origins.append(z)) {
                freeZ(z);
                return abi.ERR_OOM;
            }
        }
    }
    out_removed.* = removed_perms.len > 0 or removed_origins.len > 0;
    if (out_removed.*) {
        var payload = Bytes{};
        defer payload.deinit();
        if (permissionsPayload(&removed_perms, &removed_origins, &payload)) {
            emitJson(v, "permissions.onRemoved", &payload);
        }
    }
    return abi.OK;
}
export fn if_ea_permissions_get_all(ctx: ?*const ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    var perms = Vec(Z){};
    defer perms.deinit();
    var origins = Vec(Z){};
    defer origins.deinit();
    for (v.granted_permissions.slice()) |p| {
        if (!perms.append(p)) return abi.ERR_OOM;
    }
    for (v.granted_origins.slice()) |o| {
        if (!origins.append(o)) return abi.ERR_OOM;
    }
    if (!permissionsPayload(&perms, &origins, &buf)) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}

export fn if_ea_runtime_id(ctx: ?*const ExtContext, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.id));
}
export fn if_ea_runtime_set_manifest(ctx: ?*ExtContext, manifest_json: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(manifest_json).len > 16 * 1024 * 1024) return failInvalid(v, "Invalid argument: manifest is too large");
    if (!validJsonObject(sl(manifest_json))) return failInvalid(v, "Invalid argument: manifest must be a JSON object");
    const nv = dupZ(sl(manifest_json)) orelse return abi.ERR_OOM;
    freeZ(v.manifest_json);
    v.manifest_json = nv;
    return abi.OK;
}
export fn if_ea_runtime_get_manifest(ctx: ?*const ExtContext, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.manifest_json));
}
export fn if_ea_runtime_get_url(ctx: ?*const ExtContext, path: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(path).len > 16384) return abi.ERR_INVALID;
    for (sl(path)) |ch| {
        if (ch < 0x20 or ch == 0x7f) return abi.ERR_INVALID;
    }
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("chrome-extension://")) return abi.ERR_OOM;
    if (!buf.appendSlice(sl(v.id))) return abi.ERR_OOM;
    const p = sl(path);
    if (p.len == 0 or p[0] != '/') {
        if (!buf.append('/')) return abi.ERR_OOM;
    }
    if (!buf.appendSlice(p)) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_runtime_on_installed(ctx: ?*ExtContext, reason: ?CZ, previous_version: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (!eq(sl(reason), "install") and !eq(sl(reason), "update") and !eq(sl(reason), "chrome_update") and !eq(sl(reason), "shared_module_update")) return abi.ERR_INVALID;
    if (sl(previous_version).len > 256) return abi.ERR_INVALID;
    const nr = dupZ(sl(reason)) orelse return abi.ERR_OOM;
    freeZ(v.installed_reason);
    v.installed_reason = nr;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("{\"reason\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&buf, sl(reason))) return abi.ERR_OOM;
    if (previous_version) |pv| {
        if (!buf.appendSlice(",\"previousVersion\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(pv))) return abi.ERR_OOM;
    }
    if (!buf.append('}')) return abi.ERR_OOM;
    emitJson(v, "runtime.onInstalled", &buf);
    return abi.OK;
}
export fn if_ea_runtime_on_startup(ctx: ?*ExtContext) callconv(.c) void {
    const v = ctx orelse return;
    emit(v, "runtime.onStartup", "{}");
}
export fn if_ea_runtime_on_suspend(ctx: ?*ExtContext) callconv(.c) void {
    const v = ctx orelse return;
    emit(v, "runtime.onSuspend", "{}");
}
export fn if_ea_runtime_set_message_handler(ctx: ?*ExtContext, fn_ptr: ?MessageFn, ud: ?*anyopaque) callconv(.c) void {
    const v = ctx orelse return;
    v.message_fn = fn_ptr;
    v.message_ud = ud;
}
export fn if_ea_runtime_send_message(ctx: ?*ExtContext, message_json: ?CZ, sender_json: ?CZ, out_response: *?Z) callconv(.c) c_int {
    out_response.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (message_json) |mj| {
        if (sl(mj).len > 0 and !validJson(sl(mj))) return failInvalid(v, "Invalid argument: message must be JSON-serializable");
    }
    if (sender_json) |sj| {
        if (sl(sj).len > 0 and !validJsonObject(sl(sj))) return failInvalid(v, "Invalid argument: sender must be an object");
    }
    if (sl(message_json).len > 16 * 1024 * 1024 or sl(sender_json).len > 1024 * 1024) return failInvalid(v, "Invalid argument: message is too large");
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"message\":")) return abi.ERR_OOM;
    if (!payload.appendSlice(if (sl(message_json).len > 0) sl(message_json) else "null")) return abi.ERR_OOM;
    if (!payload.appendSlice(",\"sender\":")) return abi.ERR_OOM;
    if (!payload.appendSlice(if (sender_json) |s| sl(s) else "{}")) return abi.ERR_OOM;
    if (!payload.append('}')) return abi.ERR_OOM;
    emitJson(v, "runtime.onMessage", &payload);
    if (v.message_fn) |f| {
        var response: ?Z = null;
        const ud = v.message_ud;
        v.callback_depth += 1;
        const rc = f(ud, if (message_json) |mj| mj else "null", if (sender_json) |s| s else "{}", &response);
        v.callback_depth -= 1;
        if (sl(response).len > 16 * 1024 * 1024) {
            freeZ(response);
            setLastError(v, "message handler returned a response that is too large");
            return abi.ERR_INVALID;
        }
        if (rc != abi.OK) {
            freeZ(response);
            setLastError(v, "message handler failed");
            return rc;
        }
        out_response.* = response;
        return abi.OK;
    }
    setLastError(v, "Could not establish connection. Receiving end does not exist.");
    return abi.ERR_NOT_FOUND;
}
fn portAlloc(ctx: *ExtContext, name: []const u8, sender_id: []const u8) ?*Port {
    if (ctx.ports.len >= 256) return null;
    const port = abi.create(Port) orelse return null;
    port.ctx = ctx;
    port.name = dupZ(name) orelse {
        c.free(@ptrCast(port));
        return null;
    };
    port.sender_id = dupZ(sender_id) orelse {
        freeZ(port.name);
        c.free(@ptrCast(port));
        return null;
    };
    if (!ctx.ports.append(port)) {
        freeZ(port.name);
        freeZ(port.sender_id);
        c.free(@ptrCast(port));
        return null;
    }
    return port;
}
export fn if_ea_runtime_connect(ctx: ?*ExtContext, name: ?CZ, out_local: *?*Port, out_remote: *?*Port) callconv(.c) c_int {
    out_local.* = null;
    out_remote.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(name).len > 1024) return failInvalid(v, "Invalid argument: port name is too long");
    const local = portAlloc(v, sl(name), sl(v.id)) orelse return abi.ERR_OOM;
    const remote = portAlloc(v, sl(name), sl(v.id)) orelse {
        _ = if_ea_port_release(local);
        return abi.ERR_OOM;
    };
    local.peer = remote;
    remote.peer = local;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("{\"name\":") or !appendJsonStr(&buf, sl(name)) or !buf.appendSlice(",\"sender\":{\"id\":") or !appendJsonStr(&buf, sl(v.id)) or !buf.appendSlice("}}")) {
        _ = if_ea_port_release(local);
        _ = if_ea_port_release(remote);
        return abi.ERR_OOM;
    }
    emitJson(v, "runtime.onConnect", &buf);
    out_local.* = local;
    out_remote.* = remote;
    return abi.OK;
}
export fn if_ea_port_name(port: ?*const Port, out: *?Z) callconv(.c) c_int {
    const v = port orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.name));
}
export fn if_ea_port_set_on_message(port: ?*Port, fn_ptr: ?EventFn, ud: ?*anyopaque) callconv(.c) void {
    const v = port orelse return;
    v.on_message = fn_ptr;
    v.on_message_ud = ud;
}
export fn if_ea_port_set_on_disconnect(port: ?*Port, fn_ptr: ?EventFn, ud: ?*anyopaque) callconv(.c) void {
    const v = port orelse return;
    v.on_disconnect = fn_ptr;
    v.on_disconnect_ud = ud;
}
export fn if_ea_port_post_message(port: ?*Port, message_json: ?CZ) callconv(.c) c_int {
    const v = port orelse return abi.ERR_INVALID;
    if (message_json) |mj| {
        if (sl(mj).len > 0 and !validJson(sl(mj))) {
            if (v.ctx) |ctx| setLastError(ctx, "Invalid argument: message must be JSON-serializable");
            return abi.ERR_INVALID;
        }
    }
    if (sl(message_json).len > 16 * 1024 * 1024) return abi.ERR_INVALID;
    if (v.disconnected) return abi.ERR_INVALID;
    if (v.callback_depth >= 64) return abi.ERR_INVALID;
    const peer = v.peer orelse return abi.ERR_INVALID;
    if (peer.disconnected) return abi.ERR_INVALID;
    if (peer.inbox.len >= 1024) return abi.ERR_INVALID;
    var inbox_bytes: usize = 0;
    for (peer.inbox.slice()) |queued| inbox_bytes += sl(queued).len;
    if (inbox_bytes + sl(message_json).len > 16 * 1024 * 1024) return abi.ERR_INVALID;
    const msg = dupZ(sl(message_json)) orelse return abi.ERR_OOM;
    const msg_copy = if (peer.on_message != null) dupZ(sl(message_json)) orelse {
        freeZ(msg);
        return abi.ERR_OOM;
    } else null;
    defer freeZ(msg_copy);
    if (!peer.inbox.append(msg)) {
        freeZ(msg);
        return abi.ERR_OOM;
    }
    if (peer.on_message) |f| {
        const msg_copy_z = msg_copy orelse msg;
        const ud = peer.on_message_ud;
        peer.callback_depth += 1;
        v.callback_depth += 1;
        if (v.ctx) |ctx| ctx.callback_depth += 1;
        f(ud, "port.onMessage", msg_copy_z);
        if (v.ctx) |ctx| ctx.callback_depth -= 1;
        v.callback_depth -= 1;
        peer.callback_depth -= 1;
    }
    if (v.ctx) |ctx| {
        var buf = Bytes{};
        defer buf.deinit();
        if (buf.appendSlice("{\"name\":")) {
            _ = appendJsonStr(&buf, sl(v.name));
            _ = buf.appendSlice(",\"message\":");
            _ = buf.appendSlice(if (sl(message_json).len > 0) sl(message_json) else "null");
            _ = buf.append('}');
            emitJson(ctx, "runtime.portMessage", &buf);
        }
    }
    return abi.OK;
}
export fn if_ea_port_inbox_count(port: ?*const Port) callconv(.c) usize {
    const v = port orelse return 0;
    return v.inbox.len;
}
export fn if_ea_port_inbox_at(port: ?*const Port, idx: usize, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = port orelse return abi.ERR_INVALID;
    if (idx >= v.inbox.len) return abi.ERR_NOT_FOUND;
    return setOutZ(out, sl(v.inbox.slice()[idx]));
}
export fn if_ea_port_disconnect(port: ?*Port) callconv(.c) c_int {
    const v = port orelse return abi.ERR_INVALID;
    if (v.disconnected) return abi.OK;
    v.disconnected = true;
    if (v.peer) |peer| {
        const was = peer.disconnected;
        peer.disconnected = true;
        if (!was) {
            if (peer.on_disconnect) |f| {
                const ud = peer.on_disconnect_ud;
                peer.callback_depth += 1;
                v.callback_depth += 1;
                if (v.ctx) |ctx| ctx.callback_depth += 1;
                f(ud, "port.onDisconnect", "{}");
                if (v.ctx) |ctx| ctx.callback_depth -= 1;
                v.callback_depth -= 1;
                peer.callback_depth -= 1;
            }
        }
    }
    if (v.ctx) |ctx| {
        var buf = Bytes{};
        defer buf.deinit();
        if (buf.appendSlice("{\"name\":")) {
            _ = appendJsonStr(&buf, sl(v.name));
            _ = buf.append('}');
            emitJson(ctx, "runtime.portDisconnect", &buf);
        }
    }
    return abi.OK;
}
export fn if_ea_port_release(port: ?*Port) callconv(.c) c_int {
    const v = port orelse return abi.ERR_INVALID;
    if (v.callback_depth > 0) return abi.ERR_INVALID;
    if (v.peer) |peer| {
        if (peer.callback_depth > 0) return abi.ERR_INVALID;
    }
    _ = if_ea_port_disconnect(v);
    if (v.peer) |peer| {
        if (peer.peer == v) peer.peer = null;
    }
    if (v.ctx) |ctx| {
        var i: usize = 0;
        while (i < ctx.ports.len) {
            if (ctx.ports.slice()[i] == v) {
                ctx.ports.removeAt(i);
            } else i += 1;
        }
    }
    freeZ(v.name);
    freeZ(v.sender_id);
    freeZList(&v.inbox);
    c.free(@ptrCast(v));
    return abi.OK;
}
export fn if_ea_port_disconnected(port: ?*const Port) callconv(.c) bool {
    const v = port orelse return true;
    return v.disconnected;
}

export fn if_ea_cookies_set(ctx: ?*ExtContext, url: ?CZ, name: ?CZ, value: ?CZ, domain: ?CZ, path: ?CZ, secure: bool, http_only: bool, same_site: ?CZ, expiration_date: i64, now_epoch: i64) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(url).len == 0) return failInvalid(v, "Invalid argument: url is required");
    if (sl(name).len == 0) return failInvalid(v, "Invalid argument: name is required");
    for (sl(name)) |ch| {
        if (ch <= 0x20 or ch >= 0x7f or ch == '(' or ch == ')' or ch == '<' or ch == '>' or ch == '@' or ch == ',' or ch == ';' or ch == ':' or ch == '\\' or ch == '"' or ch == '/' or ch == '[' or ch == ']' or ch == '?' or ch == '=' or ch == '{' or ch == '}') return failInvalid(v, "Invalid argument: name contains invalid characters");
    }
    for (sl(value)) |ch| {
        if (ch < 0x20 or ch == 0x7f or ch == ';') return failInvalid(v, "Invalid argument: value contains invalid characters");
    }
    if (same_site) |ss| {
        if (!eqAny(sl(ss), &.{ "", "no_restriction", "lax", "strict", "unspecified" })) return failInvalid(v, "Invalid argument: sameSite must be no_restriction, lax, strict or unspecified");
        if (eq(sl(ss), "no_restriction") and !secure) return failInvalid(v, "Invalid argument: sameSite no_restriction requires secure");
    }
    if (domain) |d| {
        for (sl(d)) |ch| {
            const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '.' or ch == '_';
            if (!ok) return failInvalid(v, "Invalid argument: domain contains invalid characters");
        }
        if (sl(d).len > 253) return failInvalid(v, "Invalid argument: domain is too long");
    }
    if (path) |pp| {
        if (sl(pp).len > 0 and sl(pp)[0] != '/') return failInvalid(v, "Invalid argument: path must start with /");
        for (sl(pp)) |ch| {
            if (ch < 0x20 or ch == 0x7f or ch == ';') return failInvalid(v, "Invalid argument: path contains invalid characters");
        }
    }
    if (startsWith(sl(name), "__Secure-") and !secure) return failInvalid(v, "Invalid argument: __Secure- cookies require secure");
    if (startsWith(sl(name), "__Host-")) {
        if (!secure) return failInvalid(v, "Invalid argument: __Host- cookies require secure");
        if (domain != null and sl(domain).len > 0) return failInvalid(v, "Invalid argument: __Host- cookies must not set domain");
        if (path == null or !eq(sl(path), "/")) return failInvalid(v, "Invalid argument: __Host- cookies require path /");
    }
    if (sl(name).len + sl(value).len > 4096) return failInvalid(v, "Invalid argument: cookie is too large");
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice(sl(name))) return abi.ERR_OOM;
    if (!buf.append('=')) return abi.ERR_OOM;
    if (!buf.appendSlice(sl(value))) return abi.ERR_OOM;
    if (domain) |d| {
        if (sl(d).len > 0) {
            if (!buf.appendSlice("; Domain=")) return abi.ERR_OOM;
            if (!buf.appendSlice(sl(d))) return abi.ERR_OOM;
        }
    }
    if (!buf.appendSlice("; Path=")) return abi.ERR_OOM;
    if (!buf.appendSlice(if (path) |p| sl(p) else "/")) return abi.ERR_OOM;
    if (secure) {
        if (!buf.appendSlice("; Secure")) return abi.ERR_OOM;
    }
    if (http_only) {
        if (!buf.appendSlice("; HttpOnly")) return abi.ERR_OOM;
    }
    if (same_site) |ss| {
        if (sl(ss).len > 0 and !eq(sl(ss), "unspecified")) {
            if (!buf.appendSlice("; SameSite=")) return abi.ERR_OOM;
            if (!buf.appendSlice(sl(ss))) return abi.ERR_OOM;
        }
    }
    if (expiration_date > 0) {
        if (!buf.appendSlice("; Max-Age=")) return abi.ERR_OOM;
        const delta = if (expiration_date > now_epoch) expiration_date - now_epoch else 0;
        if (!appendI64(&buf, delta)) return abi.ERR_OOM;
    }
    const header = bytesToZ(&buf) orelse return abi.ERR_OOM;
    defer freeZ(header);
    const rc = if_wa_cookie_set(v.cookie_jar, url, header, now_epoch);
    if (rc == abi.OK) {
        var payload = Bytes{};
        defer payload.deinit();
        const removed_flag = expiration_date > 0 and expiration_date <= now_epoch;
        if (payload.appendSlice(if (removed_flag) "{\"removed\":true,\"cause\":\"expired\",\"cookie\":{\"name\":" else "{\"removed\":false,\"cookie\":{\"name\":")) {
            _ = appendJsonStr(&payload, sl(name));
            _ = payload.appendSlice(",\"value\":");
            _ = appendJsonStr(&payload, sl(value));
            _ = payload.appendSlice(",\"domain\":");
            _ = appendJsonStr(&payload, sl(domain));
            _ = payload.appendSlice(",\"path\":");
            _ = appendJsonStr(&payload, if (path) |p| sl(p) else "/");
            _ = payload.appendSlice("}}");
            emitJson(v, "cookies.onChanged", &payload);
        }
    }
    return rc;
}
export fn if_ea_cookies_set_from_header(ctx: ?*ExtContext, url: ?CZ, set_cookie: ?CZ, now_epoch: i64) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const rc = if_wa_cookie_set(v.cookie_jar, url, set_cookie, now_epoch);
    if (rc == abi.OK) emit(v, "cookies.onChanged", "{\"removed\":false}");
    return rc;
}
fn cookieToJson(ck_name: []const u8, ck_value: []const u8, ck_domain: []const u8, ck_path: []const u8, expires: i64, secure: bool, http_only: bool, host_only: bool, same_site: c_int, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"name\":")) return false;
    if (!appendJsonStr(buf, ck_name)) return false;
    if (!buf.appendSlice(",\"value\":")) return false;
    if (!appendJsonStr(buf, ck_value)) return false;
    if (!buf.appendSlice(",\"domain\":")) return false;
    if (!appendJsonStr(buf, ck_domain)) return false;
    if (!buf.appendSlice(",\"path\":")) return false;
    if (!appendJsonStr(buf, ck_path)) return false;
    if (!buf.appendSlice(",\"secure\":")) return false;
    if (!buf.appendSlice(if (secure) "true" else "false")) return false;
    if (!buf.appendSlice(",\"httpOnly\":")) return false;
    if (!buf.appendSlice(if (http_only) "true" else "false")) return false;
    if (!buf.appendSlice(",\"hostOnly\":")) return false;
    if (!buf.appendSlice(if (host_only) "true" else "false")) return false;
    if (!buf.appendSlice(",\"session\":")) return false;
    if (!buf.appendSlice(if (expires < 0) "true" else "false")) return false;
    if (expires >= 0) {
        if (!buf.appendSlice(",\"expirationDate\":")) return false;
        if (!appendI64(buf, expires)) return false;
    }
    if (!buf.appendSlice(",\"sameSite\":")) return false;
    const ss: []const u8 = if (same_site == 0) "strict" else if (same_site == 2) "no_restriction" else "lax";
    if (!appendJsonStr(buf, ss)) return false;
    return buf.append('}');
}
export fn if_ea_cookies_get(ctx: ?*ExtContext, url: ?CZ, name: ?CZ, now_epoch: i64, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var header: ?Z = null;
    const rc = if_wa_cookie_header(v.cookie_jar, url, 0, false, now_epoch, &header);
    if (rc != abi.OK) return rc;
    freeZ(header);
    const count = if_wa_cookie_count(v.cookie_jar, now_epoch);
    var i: usize = 0;
    while (i < count) : (i += 1) {
        var cn: ?Z = null;
        var cv: ?Z = null;
        var cd: ?Z = null;
        var cp: ?Z = null;
        var expires: i64 = -1;
        var secure = false;
        var http_only = false;
        var host_only = false;
        var same_site: c_int = 1;
        if (if_wa_cookie_at(v.cookie_jar, i, &cn, &cv, &cd, &cp, &expires, &secure, &http_only, &host_only, &same_site) != abi.OK) continue;
        defer freeZ(cn);
        defer freeZ(cv);
        defer freeZ(cd);
        defer freeZ(cp);
        if (eq(sl(cn), sl(name))) {
            var single: ?Z = null;
            const hrc = if_wa_cookie_header(v.cookie_jar, url, 0, false, now_epoch, &single);
            if (hrc != abi.OK) return hrc;
            defer freeZ(single);
            var header_hit = false;
            {
                var rest = sl(single);
                while (rest.len > 0) {
                    const semi = indexOf(rest, ";");
                    const pair = trim(if (semi) |si| rest[0..si] else rest);
                    if (indexOf(pair, "=")) |eqpos| {
                        if (eq(pair[0..eqpos], sl(name))) header_hit = true;
                    }
                    if (semi == null) break;
                    rest = rest[semi.? + 1 ..];
                }
            }
            if (!header_hit) continue;
            var buf = Bytes{};
            defer buf.deinit();
            if (!cookieToJson(sl(cn), sl(cv), sl(cd), sl(cp), expires, secure, http_only, host_only, same_site, &buf)) return abi.ERR_OOM;
            out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_ea_cookies_get_all(ctx: ?*ExtContext, domain: ?CZ, name: ?CZ, secure_filter: c_int, session_filter: c_int, now_epoch: i64, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const count = if_wa_cookie_count(v.cookie_jar, now_epoch);
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var emitted: usize = 0;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        var cn: ?Z = null;
        var cv: ?Z = null;
        var cd: ?Z = null;
        var cp: ?Z = null;
        var expires: i64 = -1;
        var secure = false;
        var http_only = false;
        var host_only = false;
        var same_site: c_int = 1;
        if (if_wa_cookie_at(v.cookie_jar, i, &cn, &cv, &cd, &cp, &expires, &secure, &http_only, &host_only, &same_site) != abi.OK) continue;
        defer freeZ(cn);
        defer freeZ(cv);
        defer freeZ(cd);
        defer freeZ(cp);
        if (domain) |d| {
            if (sl(d).len > 0) {
                const dom = sl(cd);
                const want = sl(d);
                const hit = ciEq(dom, want) or (dom.len > want.len and ciEq(dom[dom.len - want.len ..], want) and dom[dom.len - want.len - 1] == '.') or (want.len > dom.len and ciEq(want[want.len - dom.len ..], dom) and want[want.len - dom.len - 1] == '.');
                if (!hit) continue;
            }
        }
        if (name) |n| {
            if (sl(n).len > 0 and !eq(sl(cn), sl(n))) continue;
        }
        if (secure_filter == 1 and !secure) continue;
        if (secure_filter == 0 and secure) continue;
        if (session_filter == 1 and expires >= 0) continue;
        if (session_filter == 0 and expires < 0) continue;
        if (emitted > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!cookieToJson(sl(cn), sl(cv), sl(cd), sl(cp), expires, secure, http_only, host_only, same_site, &buf)) return abi.ERR_OOM;
        emitted += 1;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_cookies_remove(ctx: ?*ExtContext, url: ?CZ, name: ?CZ, now_epoch: i64, out_removed: *bool) callconv(.c) c_int {
    out_removed.* = false;
    const v = ctx orelse return abi.ERR_INVALID;
    var header: ?Z = null;
    _ = if_wa_cookie_header(v.cookie_jar, url, 0, false, now_epoch, &header);
    freeZ(header);
    const count = if_wa_cookie_count(v.cookie_jar, now_epoch);
    var i: usize = 0;
    var target_domain: ?Z = null;
    var target_path: ?Z = null;
    defer freeZ(target_domain);
    defer freeZ(target_path);
    while (i < count) : (i += 1) {
        var cn: ?Z = null;
        var cv: ?Z = null;
        var cd: ?Z = null;
        var cp: ?Z = null;
        var expires: i64 = -1;
        var secure = false;
        var http_only = false;
        var host_only = false;
        var same_site: c_int = 1;
        if (if_wa_cookie_at(v.cookie_jar, i, &cn, &cv, &cd, &cp, &expires, &secure, &http_only, &host_only, &same_site) != abi.OK) continue;
        const hit = eq(sl(cn), sl(name));
        freeZ(cn);
        freeZ(cv);
        if (hit and target_domain == null) {
            target_domain = cd;
            target_path = cp;
        } else {
            freeZ(cd);
            freeZ(cp);
        }
    }
    if (target_domain == null) return abi.OK;
    {
        var check_header: ?Z = null;
        const hrc = if_wa_cookie_header(v.cookie_jar, url, 0, false, now_epoch, &check_header);
        defer freeZ(check_header);
        if (hrc != abi.OK) return hrc;
        var header_hit = false;
        var rest = sl(check_header);
        while (rest.len > 0) {
            const semi = indexOf(rest, ";");
            const pair = trim(if (semi) |si| rest[0..si] else rest);
            if (indexOf(pair, "=")) |eqpos| {
                if (eq(pair[0..eqpos], sl(name))) header_hit = true;
            }
            if (semi == null) break;
            rest = rest[semi.? + 1 ..];
        }
        if (!header_hit) return abi.OK;
    }
    const rc = if_wa_cookie_remove(v.cookie_jar, name, target_domain, target_path);
    if (rc == abi.OK) {
        out_removed.* = true;
        var payload = Bytes{};
        defer payload.deinit();
        if (payload.appendSlice("{\"removed\":true,\"cause\":\"explicit\",\"cookie\":{\"name\":")) {
            _ = appendJsonStr(&payload, sl(name));
            _ = payload.appendSlice("}}");
            emitJson(v, "cookies.onChanged", &payload);
        }
        return abi.OK;
    }
    setLastError(v, "cookie removal failed");
    return rc;
}
export fn if_ea_cookies_header(ctx: ?*ExtContext, url: ?CZ, context: c_int, now_epoch: i64, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return if_wa_cookie_header(v.cookie_jar, url, context, false, now_epoch, out);
}

fn bookmarkFind(ctx: *ExtContext, id: []const u8) ?usize {
    for (ctx.bookmarks.slice(), 0..) |n, i| {
        if (eq(sl(n.id), id)) return i;
    }
    return null;
}
fn bookmarkJson(ctx: *ExtContext, idx: usize, include_children: bool, depth: usize, buf: *Bytes) bool {
    if (depth > 64) return false;
    const n = ctx.bookmarks.slice()[idx];
    if (!buf.appendSlice("{\"id\":")) return false;
    if (!appendJsonStr(buf, sl(n.id))) return false;
    if (!buf.appendSlice(",\"parentId\":")) return false;
    if (!appendJsonStr(buf, sl(n.parent_id))) return false;
    if (!buf.appendSlice(",\"index\":")) return false;
    if (!appendI64(buf, n.index)) return false;
    if (!buf.appendSlice(",\"title\":")) return false;
    if (!appendJsonStr(buf, sl(n.title))) return false;
    if (n.url) |u| {
        if (!buf.appendSlice(",\"url\":")) return false;
        if (!appendJsonStr(buf, sl(u))) return false;
    }
    if (!buf.appendSlice(",\"dateAdded\":")) return false;
    if (!appendI64(buf, n.date_added)) return false;
    if (include_children and n.url == null) {
        if (!buf.appendSlice(",\"children\":[")) return false;
        var first = true;
        for (ctx.bookmarks.slice(), 0..) |child, ci| {
            if (eq(sl(child.parent_id), sl(n.id))) {
                if (!first) {
                    if (!buf.append(',')) return false;
                }
                first = false;
                if (!bookmarkJson(ctx, ci, true, depth + 1, buf)) return false;
            }
        }
        if (!buf.append(']')) return false;
    }
    return buf.append('}');
}
fn bookmarkReindex(ctx: *ExtContext, parent_id: []const u8) void {
    var next: c_int = 0;
    for (ctx.bookmarks.slice()) |*n| {
        if (eq(sl(n.parent_id), parent_id)) {
            n.index = next;
            next += 1;
        }
    }
}
export fn if_ea_bookmarks_create(ctx: ?*ExtContext, parent_id: ?CZ, title: ?CZ, url: ?CZ, index: c_int, out_id: *?Z) callconv(.c) c_int {
    out_id.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (index < -1) return failInvalid(v, "Invalid argument: index must be a non-negative integer");
    if (sl(title).len > 8192 or sl(url).len > 16384) return failInvalid(v, "Invalid argument: bookmark title or url is too long");
    if (v.bookmarks.len >= 100000) return failInvalid(v, "Invalid argument: too many bookmarks");
    if (v.next_bookmark_id >= 9007199254740991) return failInvalid(v, "Invalid argument: bookmark id space exhausted");
    const parent = if (parent_id) |p| sl(p) else "2";
    const parent_idx = bookmarkFind(v, parent) orelse return abi.ERR_NOT_FOUND;
    if (v.bookmarks.slice()[parent_idx].url != null) return abi.ERR_INVALID;
    var id_buf = Bytes{};
    defer id_buf.deinit();
    if (!appendI64(&id_buf, v.next_bookmark_id)) return abi.ERR_OOM;
    v.next_bookmark_id += 1;
    const node_id = dupZ(id_buf.slice()) orelse return abi.ERR_OOM;
    const node_parent = dupZ(parent) orelse {
        freeZ(node_id);
        return abi.ERR_OOM;
    };
    const node_title = dupZ(sl(title)) orelse {
        freeZ(node_id);
        freeZ(node_parent);
        return abi.ERR_OOM;
    };
    var node = BookmarkNode{
        .id = node_id,
        .parent_id = node_parent,
        .title = node_title,
        .url = if (url) |u| dupZ(sl(u)) else null,
        .date_added = nowMs(),
        .index = 0,
    };
    if (url != null and node.url == null) {
        freeBookmarkNode(&node);
        return abi.ERR_OOM;
    }
    if (index >= 0) {
        var seen: c_int = 0;
        var insert_pos = v.bookmarks.len;
        for (v.bookmarks.slice(), 0..) |n, i| {
            if (eq(sl(n.parent_id), parent)) {
                if (seen == index) {
                    insert_pos = i;
                    break;
                }
                seen += 1;
            }
        }
        if (!v.bookmarks.insertAt(insert_pos, node)) {
            freeBookmarkNode(&node);
            return abi.ERR_OOM;
        }
    } else {
        if (!v.bookmarks.append(node)) {
            freeBookmarkNode(&node);
            return abi.ERR_OOM;
        }
    }
    bookmarkReindex(v, parent);
    var payload = Bytes{};
    defer payload.deinit();
    const new_idx = bookmarkFind(v, id_buf.slice()) orelse return abi.ERR_OOM;
    if (payload.appendSlice("{\"id\":")) {
        _ = appendJsonStr(&payload, id_buf.slice());
        _ = payload.appendSlice(",\"bookmark\":");
        _ = bookmarkJson(v, new_idx, false, 0, &payload);
        _ = payload.append('}');
        emitJson(v, "bookmarks.onCreated", &payload);
    }
    return setOutZ(out_id, id_buf.slice());
}
export fn if_ea_bookmarks_get(ctx: ?*ExtContext, id: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = bookmarkFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    if (!bookmarkJson(v, idx, false, 0, &buf)) return abi.ERR_OOM;
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_bookmarks_get_children(ctx: ?*ExtContext, id: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (bookmarkFind(v, sl(id)) == null) return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var first = true;
    for (v.bookmarks.slice(), 0..) |n, i| {
        if (eq(sl(n.parent_id), sl(id))) {
            if (!first) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            first = false;
            if (!bookmarkJson(v, i, false, 0, &buf)) return abi.ERR_OOM;
        }
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_bookmarks_get_tree(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const root = bookmarkFind(v, "0") orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    if (!bookmarkJson(v, root, true, 0, &buf)) return abi.ERR_OOM;
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_bookmarks_get_subtree(ctx: ?*ExtContext, id: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = bookmarkFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    if (!bookmarkJson(v, idx, true, 0, &buf)) return abi.ERR_OOM;
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_bookmarks_update(ctx: ?*ExtContext, id: ?CZ, title: ?CZ, url: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(title).len > 8192 or sl(url).len > 16384) return failInvalid(v, "Invalid argument: bookmark title or url is too long");
    const idx = bookmarkFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    var node = &v.bookmarks.items.?[idx];
    if (url) |u| {
        if (node.url == null and sl(u).len > 0) {
            for (v.bookmarks.slice()) |n| {
                if (eq(sl(n.parent_id), sl(id))) return abi.ERR_INVALID;
            }
        }
    }
    var new_title: ?Z = null;
    if (title) |t| new_title = dupZ(sl(t)) orelse return abi.ERR_OOM;
    var new_url: ?Z = null;
    if (url) |u| {
        if (sl(u).len > 0) new_url = dupZ(sl(u)) orelse {
            freeZ(new_title);
            return abi.ERR_OOM;
        };
    }
    if (title != null) {
        freeZ(node.title);
        node.title = new_title.?;
    }
    if (url != null) {
        freeZ(node.url);
        node.url = new_url;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"id\":")) {
        _ = appendJsonStr(&payload, sl(id));
        _ = payload.appendSlice(",\"changeInfo\":");
        _ = bookmarkJson(v, idx, false, 0, &payload);
        _ = payload.append('}');
        emitJson(v, "bookmarks.onChanged", &payload);
    }
    return abi.OK;
}
fn bookmarkIsDescendant(ctx: *ExtContext, candidate: []const u8, ancestor: []const u8) bool {
    var current = candidate;
    var guard: usize = 0;
    while (guard < 1000) : (guard += 1) {
        if (eq(current, ancestor)) return true;
        const idx = bookmarkFind(ctx, current) orelse return false;
        const parent = sl(ctx.bookmarks.slice()[idx].parent_id);
        if (parent.len == 0) return false;
        current = parent;
    }
    return true;
}
export fn if_ea_bookmarks_move(ctx: ?*ExtContext, id: ?CZ, parent_id: ?CZ, index: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (eq(sl(id), "0") or eq(sl(id), "1") or eq(sl(id), "2") or eq(sl(id), "3")) return abi.ERR_INVALID;
    const idx = bookmarkFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    const new_parent = if (parent_id) |p| sl(p) else sl(v.bookmarks.slice()[idx].parent_id);
    const parent_idx = bookmarkFind(v, new_parent) orelse return abi.ERR_NOT_FOUND;
    if (v.bookmarks.slice()[parent_idx].url != null) return abi.ERR_INVALID;
    if (bookmarkIsDescendant(v, new_parent, sl(id))) return abi.ERR_INVALID;
    const old_parent = dupZ(sl(v.bookmarks.slice()[idx].parent_id)) orelse return abi.ERR_OOM;
    defer freeZ(old_parent);
    const new_parent_z = dupZ(new_parent) orelse return abi.ERR_OOM;
    const old_index = v.bookmarks.slice()[idx].index;
    if (!v.bookmarks.ensure(v.bookmarks.len + 1)) {
        freeZ(new_parent_z);
        return abi.ERR_OOM;
    }
    var node = v.bookmarks.slice()[idx];
    v.bookmarks.removeAt(idx);
    freeZ(node.parent_id);
    node.parent_id = new_parent_z;
    if (index >= 0) {
        var seen: c_int = 0;
        var insert_pos = v.bookmarks.len;
        for (v.bookmarks.slice(), 0..) |n, i| {
            if (eq(sl(n.parent_id), new_parent)) {
                if (seen == index) {
                    insert_pos = i;
                    break;
                }
                seen += 1;
            }
        }
        if (!v.bookmarks.insertAt(insert_pos, node)) {
            if (dupZ(sl(old_parent))) |restored| {
                freeZ(node.parent_id);
                node.parent_id = restored;
            }
            if (!v.bookmarks.insertAt(@min(idx, v.bookmarks.len), node)) freeBookmarkNode(&node);
            return abi.ERR_OOM;
        }
    } else {
        if (!v.bookmarks.append(node)) {
            if (dupZ(sl(old_parent))) |restored| {
                freeZ(node.parent_id);
                node.parent_id = restored;
            }
            if (!v.bookmarks.insertAt(@min(idx, v.bookmarks.len), node)) freeBookmarkNode(&node);
            return abi.ERR_OOM;
        }
    }
    bookmarkReindex(v, sl(old_parent));
    bookmarkReindex(v, new_parent);
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"id\":")) {
        _ = appendJsonStr(&payload, sl(id));
        _ = payload.appendSlice(",\"moveInfo\":{\"parentId\":");
        _ = appendJsonStr(&payload, new_parent);
        _ = payload.appendSlice(",\"oldParentId\":");
        _ = appendJsonStr(&payload, sl(old_parent));
        _ = payload.appendSlice(",\"oldIndex\":");
        _ = appendI64(&payload, old_index);
        _ = payload.appendSlice("}}");
        emitJson(v, "bookmarks.onMoved", &payload);
    }
    return abi.OK;
}
fn bookmarkRemoveRecursive(ctx: *ExtContext, id: []const u8, depth: usize) bool {
    if (depth > 128) return false;
    var ok = true;
    var i: usize = 0;
    while (i < ctx.bookmarks.len) {
        if (eq(sl(ctx.bookmarks.slice()[i].parent_id), id)) {
            const child_id = dupZ(sl(ctx.bookmarks.slice()[i].id)) orelse return false;
            const child_ok = bookmarkRemoveRecursive(ctx, sl(child_id), depth + 1);
            freeZ(child_id);
            if (!child_ok) {
                ok = false;
                i += 1;
            }
        } else i += 1;
    }
    if (!ok) return false;
    if (bookmarkFind(ctx, id)) |idx| {
        var node = ctx.bookmarks.slice()[idx];
        freeBookmarkNode(&node);
        ctx.bookmarks.removeAt(idx);
        return true;
    }
    return false;
}
export fn if_ea_bookmarks_remove(ctx: ?*ExtContext, id: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (eq(sl(id), "0") or eq(sl(id), "1") or eq(sl(id), "2") or eq(sl(id), "3")) return abi.ERR_INVALID;
    const idx = bookmarkFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    for (v.bookmarks.slice()) |n| {
        if (eq(sl(n.parent_id), sl(id))) return abi.ERR_INVALID;
    }
    const parent = dupZ(sl(v.bookmarks.slice()[idx].parent_id)) orelse return abi.ERR_OOM;
    defer freeZ(parent);
    var node = v.bookmarks.slice()[idx];
    freeBookmarkNode(&node);
    v.bookmarks.removeAt(idx);
    bookmarkReindex(v, sl(parent));
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"id\":")) {
        _ = appendJsonStr(&payload, sl(id));
        _ = payload.appendSlice(",\"removeInfo\":{\"parentId\":");
        _ = appendJsonStr(&payload, sl(parent));
        _ = payload.appendSlice("}}");
        emitJson(v, "bookmarks.onRemoved", &payload);
    }
    return abi.OK;
}
export fn if_ea_bookmarks_remove_tree(ctx: ?*ExtContext, id: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (eq(sl(id), "0") or eq(sl(id), "1") or eq(sl(id), "2") or eq(sl(id), "3")) return abi.ERR_INVALID;
    const idx = bookmarkFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    const parent = dupZ(sl(v.bookmarks.slice()[idx].parent_id)) orelse return abi.ERR_OOM;
    defer freeZ(parent);
    if (!bookmarkRemoveRecursive(v, sl(id), 0)) return abi.ERR_OOM;
    bookmarkReindex(v, sl(parent));
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"id\":")) {
        _ = appendJsonStr(&payload, sl(id));
        _ = payload.appendSlice(",\"removeInfo\":{\"parentId\":");
        _ = appendJsonStr(&payload, sl(parent));
        _ = payload.appendSlice("}}");
        emitJson(v, "bookmarks.onRemoved", &payload);
    }
    return abi.OK;
}
export fn if_ea_bookmarks_search(ctx: ?*ExtContext, query: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var first = true;
    for (v.bookmarks.slice(), 0..) |n, i| {
        if (eq(sl(n.id), "0")) continue;
        const hit = containsCi(sl(n.title), sl(query)) or (n.url != null and containsCi(sl(n.url.?), sl(query)));
        if (!hit) continue;
        if (!first) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!bookmarkJson(v, i, false, 0, &buf)) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_bookmarks_count(ctx: ?*const ExtContext) callconv(.c) usize {
    const v = ctx orelse return 0;
    return v.bookmarks.len;
}

fn historyScore(h: HistoryVisit) i128 {
    return @as(i128, h.visit_count) * 2 + @as(i128, h.typed_count) * 3;
}
fn historyIdxBefore(ctx: *ExtContext, a: usize, b: usize, by_score: bool) bool {
    const ha = ctx.history.slice()[a];
    const hb = ctx.history.slice()[b];
    if (by_score) {
        const sa = historyScore(ha);
        const sb = historyScore(hb);
        if (sa != sb) return sa > sb;
    }
    if (ha.last_visit != hb.last_visit) return ha.last_visit > hb.last_visit;
    return a < b;
}
fn sortHistoryIdx(ctx: *ExtContext, idxs: *Vec(usize), by_score: bool) bool {
    if (idxs.len < 2) return true;
    var aux = Vec(usize){};
    defer aux.deinit();
    if (!aux.ensure(idxs.len)) return false;
    aux.len = idxs.len;
    var width: usize = 1;
    while (width < idxs.len) : (width *= 2) {
        var lo: usize = 0;
        while (lo < idxs.len) : (lo += width * 2) {
            const mid = @min(lo + width, idxs.len);
            const hi = @min(lo + width * 2, idxs.len);
            var i = lo;
            var j = mid;
            var k = lo;
            while (i < mid and j < hi) : (k += 1) {
                if (historyIdxBefore(ctx, idxs.slice()[j], idxs.slice()[i], by_score)) {
                    aux.items.?[k] = idxs.slice()[j];
                    j += 1;
                } else {
                    aux.items.?[k] = idxs.slice()[i];
                    i += 1;
                }
            }
            while (i < mid) : (i += 1) {
                aux.items.?[k] = idxs.slice()[i];
                k += 1;
            }
            while (j < hi) : (j += 1) {
                aux.items.?[k] = idxs.slice()[j];
                k += 1;
            }
        }
        for (aux.slice(), 0..) |v, i| idxs.items.?[i] = v;
    }
    return true;
}
fn historyJson(h: *const HistoryVisit, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"id\":")) return false;
    if (!appendJsonStr(buf, sl(h.url))) return false;
    if (!buf.appendSlice(",\"url\":")) return false;
    if (!appendJsonStr(buf, sl(h.url))) return false;
    if (!buf.appendSlice(",\"title\":")) return false;
    if (!appendJsonStr(buf, sl(h.title))) return false;
    if (!buf.appendSlice(",\"lastVisitTime\":")) return false;
    if (!appendI64(buf, h.last_visit)) return false;
    if (!buf.appendSlice(",\"visitCount\":")) return false;
    if (!appendI64(buf, h.visit_count)) return false;
    if (!buf.appendSlice(",\"typedCount\":")) return false;
    if (!appendI64(buf, h.typed_count)) return false;
    return buf.append('}');
}
export fn if_ea_history_add_url(ctx: ?*ExtContext, url: ?CZ, title: ?CZ, visit_time: i64, typed: bool) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(url).len == 0 or sl(url).len > 16384 or sl(title).len > 8192) return failInvalid(v, "Invalid argument: history url or title is invalid");
    const when = if (visit_time != 0) visit_time else nowMs();
    for (v.history.slice()) |*h| {
        if (eq(sl(h.url), sl(url))) {
            if (h.visit_count < 1000000000) h.visit_count += 1;
            if (typed and h.typed_count < 1000000000) h.typed_count += 1;
            h.last_visit = when;
            if (title) |t| {
                if (sl(t).len > 0) {
                    const nt = dupZ(sl(t)) orelse return abi.ERR_OOM;
                    freeZ(h.title);
                    h.title = nt;
                }
            }
            var payload = Bytes{};
            defer payload.deinit();
            if (historyJson(h, &payload)) emitJson(v, "history.onVisited", &payload);
            return abi.OK;
        }
    }
    if (v.history.len >= 100000) return failInvalid(v, "Invalid argument: too many history entries");
    const entry_url = dupZ(sl(url)) orelse return abi.ERR_OOM;
    const entry_title = dupZ(sl(title)) orelse {
        freeZ(entry_url);
        return abi.ERR_OOM;
    };
    const entry = HistoryVisit{
        .url = entry_url,
        .title = entry_title,
        .last_visit = when,
        .visit_count = 1,
        .typed_count = if (typed) 1 else 0,
    };
    if (!v.history.append(entry)) {
        freeZ(entry.url);
        freeZ(entry.title);
        return abi.ERR_OOM;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (historyJson(&v.history.slice()[v.history.len - 1], &payload)) emitJson(v, "history.onVisited", &payload);
    return abi.OK;
}
export fn if_ea_history_search(ctx: ?*ExtContext, text: ?CZ, start_time: i64, end_time: i64, max_results: c_int, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (max_results < 0) return failInvalid(v, "Invalid argument: maxResults must be a non-negative integer");
    if (start_time > 0 and end_time > 0 and end_time < start_time) return failInvalid(v, "Invalid argument: endTime must not be before startTime");
    var idxs = Vec(usize){};
    defer idxs.deinit();
    for (v.history.slice(), 0..) |h, i| {
        if (start_time > 0 and h.last_visit < start_time) continue;
        if (end_time > 0 and h.last_visit > end_time) continue;
        if (sl(text).len > 0 and !containsCi(sl(h.url), sl(text)) and !containsCi(sl(h.title), sl(text))) continue;
        if (!idxs.append(i)) return abi.ERR_OOM;
    }
    if (!sortHistoryIdx(v, &idxs, false)) return abi.ERR_OOM;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var emitted: usize = 0;
    for (idxs.slice()) |idx| {
        if (max_results > 0 and emitted >= @as(usize, @intCast(max_results))) break;
        if (emitted > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!historyJson(&v.history.slice()[idx], &buf)) return abi.ERR_OOM;
        emitted += 1;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_history_get_visits(ctx: ?*ExtContext, url: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    for (v.history.slice()) |h| {
        if (eq(sl(h.url), sl(url))) {
            var n: i64 = 0;
            while (n < h.visit_count) : (n += 1) {
                if (buf.len > 16 * 1024 * 1024) return abi.ERR_INVALID;
                if (n > 0) {
                    if (!buf.append(',')) return abi.ERR_OOM;
                }
                if (!buf.appendSlice("{\"id\":")) return abi.ERR_OOM;
                if (!appendJsonStr(&buf, sl(h.url))) return abi.ERR_OOM;
                if (!buf.appendSlice(",\"visitId\":")) return abi.ERR_OOM;
                if (!appendJsonStr(&buf, sl(h.url))) return abi.ERR_OOM;
                if (!buf.appendSlice(",\"visitTime\":")) return abi.ERR_OOM;
                if (!appendI64(&buf, h.last_visit)) return abi.ERR_OOM;
                if (!buf.appendSlice(",\"transition\":\"link\"}")) return abi.ERR_OOM;
            }
            break;
        }
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_history_delete_url(ctx: ?*ExtContext, url: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    var removed = false;
    var write: usize = 0;
    for (v.history.slice()) |h| {
        if (eq(sl(h.url), sl(url))) {
            freeZ(h.url);
            freeZ(h.title);
            removed = true;
        } else {
            v.history.items.?[write] = h;
            write += 1;
        }
    }
    v.history.len = write;
    if (removed) {
        var payload = Bytes{};
        defer payload.deinit();
        if (payload.appendSlice("{\"allHistory\":false,\"urls\":[")) {
            _ = appendJsonStr(&payload, sl(url));
            _ = payload.appendSlice("]}");
            emitJson(v, "history.onVisitRemoved", &payload);
        }
    }
    return abi.OK;
}
export fn if_ea_history_delete_range(ctx: ?*ExtContext, start_time: i64, end_time: i64) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (end_time < start_time) return failInvalid(v, "Invalid argument: endTime must not be before startTime");
    var write: usize = 0;
    for (v.history.slice()) |h| {
        if (h.last_visit >= start_time and h.last_visit <= end_time) {
            freeZ(h.url);
            freeZ(h.title);
        } else {
            v.history.items.?[write] = h;
            write += 1;
        }
    }
    v.history.len = write;
    emit(v, "history.onVisitRemoved", "{\"allHistory\":false,\"urls\":[]}");
    return abi.OK;
}
export fn if_ea_history_delete_all(ctx: ?*ExtContext) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    for (v.history.slice()) |h| {
        freeZ(h.url);
        freeZ(h.title);
    }
    v.history.clear();
    emit(v, "history.onVisitRemoved", "{\"allHistory\":true,\"urls\":[]}");
    return abi.OK;
}
export fn if_ea_history_count(ctx: ?*const ExtContext) callconv(.c) usize {
    const v = ctx orelse return 0;
    return v.history.len;
}
export fn if_ea_top_sites_get(ctx: ?*ExtContext, max_results: c_int, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (max_results < 0) return failInvalid(v, "Invalid argument: maxResults must be a non-negative integer");
    var idxs = Vec(usize){};
    defer idxs.deinit();
    for (v.history.slice(), 0..) |_, i| {
        if (!idxs.append(i)) return abi.ERR_OOM;
    }
    if (!sortHistoryIdx(v, &idxs, true)) return abi.ERR_OOM;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var emitted: usize = 0;
    for (idxs.slice()) |idx| {
        if (max_results > 0 and emitted >= @as(usize, @intCast(max_results))) break;
        if (emitted > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        const h = v.history.slice()[idx];
        if (!buf.appendSlice("{\"url\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(h.url))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"title\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(h.title))) return abi.ERR_OOM;
        if (!buf.append('}')) return abi.ERR_OOM;
        emitted += 1;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn readingJson(r: *const ReadingEntry, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"url\":")) return false;
    if (!appendJsonStr(buf, sl(r.url))) return false;
    if (!buf.appendSlice(",\"title\":")) return false;
    if (!appendJsonStr(buf, sl(r.title))) return false;
    if (!buf.appendSlice(",\"hasBeenRead\":")) return false;
    if (!buf.appendSlice(if (r.has_been_read) "true" else "false")) return false;
    if (!buf.appendSlice(",\"creationTime\":")) return false;
    if (!appendI64(buf, r.creation_time)) return false;
    if (!buf.appendSlice(",\"lastUpdateTime\":")) return false;
    if (!appendI64(buf, r.last_update_time)) return false;
    return buf.append('}');
}
export fn if_ea_reading_list_add(ctx: ?*ExtContext, url: ?CZ, title: ?CZ, has_been_read: bool) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(url).len == 0 or sl(url).len > 16384 or sl(title).len > 8192) return failInvalid(v, "Invalid argument: reading list url or title is invalid");
    if (v.reading_list.len >= 100000) return failInvalid(v, "Invalid argument: too many reading list entries");
    for (v.reading_list.slice()) |r| {
        if (eq(sl(r.url), sl(url))) {
            setLastError(v, "Duplicate URL");
            return abi.ERR_INVALID;
        }
    }
    const now = nowMs();
    const entry_url = dupZ(sl(url)) orelse return abi.ERR_OOM;
    const entry_title = dupZ(sl(title)) orelse {
        freeZ(entry_url);
        return abi.ERR_OOM;
    };
    const entry = ReadingEntry{
        .url = entry_url,
        .title = entry_title,
        .has_been_read = has_been_read,
        .creation_time = now,
        .last_update_time = now,
    };
    if (!v.reading_list.append(entry)) {
        freeZ(entry.url);
        freeZ(entry.title);
        return abi.ERR_OOM;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (readingJson(&v.reading_list.slice()[v.reading_list.len - 1], &payload)) emitJson(v, "readingList.onEntryAdded", &payload);
    return abi.OK;
}
export fn if_ea_reading_list_update(ctx: ?*ExtContext, url: ?CZ, title: ?CZ, has_been_read: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(title).len > 8192) return failInvalid(v, "Invalid argument: reading list title is too long");
    for (v.reading_list.slice()) |*r| {
        if (eq(sl(r.url), sl(url))) {
            if (title) |t| {
                const nt = dupZ(sl(t)) orelse return abi.ERR_OOM;
                freeZ(r.title);
                r.title = nt;
            }
            if (has_been_read == 0) r.has_been_read = false;
            if (has_been_read == 1) r.has_been_read = true;
            r.last_update_time = nowMs();
            var payload = Bytes{};
            defer payload.deinit();
            if (readingJson(r, &payload)) emitJson(v, "readingList.onEntryUpdated", &payload);
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_ea_reading_list_remove(ctx: ?*ExtContext, url: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    for (v.reading_list.slice(), 0..) |r, i| {
        if (eq(sl(r.url), sl(url))) {
            freeZ(r.url);
            freeZ(r.title);
            v.reading_list.removeAt(i);
            var payload = Bytes{};
            defer payload.deinit();
            if (payload.appendSlice("{\"url\":")) {
                _ = appendJsonStr(&payload, sl(url));
                _ = payload.append('}');
                emitJson(v, "readingList.onEntryRemoved", &payload);
            }
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_ea_reading_list_query(ctx: ?*ExtContext, url: ?CZ, title: ?CZ, has_been_read: c_int, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var first = true;
    for (v.reading_list.slice()) |*r| {
        if (url) |u| {
            if (sl(u).len > 0 and !eq(sl(r.url), sl(u))) continue;
        }
        if (title) |t| {
            if (sl(t).len > 0 and !containsCi(sl(r.title), sl(t))) continue;
        }
        if (has_been_read == 0 and r.has_been_read) continue;
        if (has_been_read == 1 and !r.has_been_read) continue;
        if (!first) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!readingJson(r, &buf)) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}

fn downloadStateName(state: c_int) []const u8 {
    if (state == 0) return "in_progress";
    if (state == 1) return "interrupted";
    return "complete";
}
fn downloadJson(d: *const Download, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"id\":")) return false;
    if (!appendI64(buf, d.id)) return false;
    if (!buf.appendSlice(",\"url\":")) return false;
    if (!appendJsonStr(buf, sl(d.url))) return false;
    if (!buf.appendSlice(",\"filename\":")) return false;
    if (!appendJsonStr(buf, sl(d.filename))) return false;
    if (!buf.appendSlice(",\"state\":")) return false;
    if (!appendJsonStr(buf, downloadStateName(d.state))) return false;
    if (!buf.appendSlice(",\"paused\":")) return false;
    if (!buf.appendSlice(if (d.paused) "true" else "false")) return false;
    if (!buf.appendSlice(",\"canResume\":")) return false;
    if (!buf.appendSlice(if (d.can_resume) "true" else "false")) return false;
    if (!buf.appendSlice(",\"danger\":")) return false;
    if (!appendJsonStr(buf, sl(d.danger))) return false;
    if (!buf.appendSlice(",\"mime\":")) return false;
    if (!appendJsonStr(buf, sl(d.mime))) return false;
    if (!buf.appendSlice(",\"startTime\":")) return false;
    if (!appendI64(buf, d.start_time)) return false;
    if (d.end_time > 0) {
        if (!buf.appendSlice(",\"endTime\":")) return false;
        if (!appendI64(buf, d.end_time)) return false;
    }
    if (!buf.appendSlice(",\"bytesReceived\":")) return false;
    if (!appendI64(buf, d.bytes_received)) return false;
    if (!buf.appendSlice(",\"totalBytes\":")) return false;
    if (!appendI64(buf, d.total_bytes)) return false;
    if (!buf.appendSlice(",\"fileSize\":")) return false;
    if (!appendI64(buf, d.file_size)) return false;
    if (!buf.appendSlice(",\"exists\":")) return false;
    if (!buf.appendSlice(if (d.exists) "true" else "false")) return false;
    if (sl(d.error_text).len > 0) {
        if (!buf.appendSlice(",\"error\":")) return false;
        if (!appendJsonStr(buf, sl(d.error_text))) return false;
    }
    return buf.append('}');
}
fn downloadFind(ctx: *ExtContext, id: c_int) ?usize {
    for (ctx.downloads.slice(), 0..) |d, i| {
        if (d.id == id) return i;
    }
    return null;
}
fn downloadEmitChanged(ctx: *ExtContext, d: *const Download) void {
    var buf = Bytes{};
    defer buf.deinit();
    if (buf.appendSlice("{\"id\":")) {
        _ = appendI64(&buf, d.id);
        _ = buf.appendSlice(",\"state\":{\"current\":");
        _ = appendJsonStr(&buf, downloadStateName(d.state));
        _ = buf.appendSlice("},\"paused\":{\"current\":");
        _ = buf.appendSlice(if (d.paused) "true" else "false");
        _ = buf.appendSlice("}}");
        emitJson(ctx, "downloads.onChanged", &buf);
    }
}
export fn if_ea_downloads_download(ctx: ?*ExtContext, url: ?CZ, filename: ?CZ, total_bytes: i64, out_id: *c_int) callconv(.c) c_int {
    out_id.* = -1;
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(url).len == 0 or sl(url).len > 16384 or sl(filename).len > 4096) return failInvalid(v, "Invalid argument: download url or filename is invalid");
    if (total_bytes < -1) return failInvalid(v, "Invalid argument: totalBytes must be -1 or non-negative");
    if (v.downloads.len >= 100000) return failInvalid(v, "Invalid argument: too many downloads");
    if (v.next_download_id >= 2147483647) return failInvalid(v, "Invalid argument: download id space exhausted");
    var fname_buf = Bytes{};
    defer fname_buf.deinit();
    if (filename) |f| {
        if (sl(f).len > 0) {
            if (!fname_buf.appendSlice(sl(f))) return abi.ERR_OOM;
        }
    }
    if (fname_buf.len == 0) {
        const u = sl(url);
        var path = u;
        if (indexOf(u, "?")) |q| path = u[0..q];
        var last_slash: ?usize = null;
        for (path, 0..) |ch, i| {
            if (ch == '/') last_slash = i;
        }
        const base = if (last_slash) |s| path[s + 1 ..] else path;
        if (!fname_buf.appendSlice(if (base.len > 0) base else "download")) return abi.ERR_OOM;
    }
    const dl_url = dupZ(sl(url)) orelse return abi.ERR_OOM;
    const dl_filename = dupZ(fname_buf.slice()) orelse {
        freeZ(dl_url);
        return abi.ERR_OOM;
    };
    const dl_danger = dupZ("safe") orelse {
        freeZ(dl_url);
        freeZ(dl_filename);
        return abi.ERR_OOM;
    };
    const dl_mime = dupZ("") orelse {
        freeZ(dl_url);
        freeZ(dl_filename);
        freeZ(dl_danger);
        return abi.ERR_OOM;
    };
    const dl_error = dupZ("") orelse {
        freeZ(dl_url);
        freeZ(dl_filename);
        freeZ(dl_danger);
        freeZ(dl_mime);
        return abi.ERR_OOM;
    };
    const dl_by = dupZ(sl(v.id)) orelse {
        freeZ(dl_url);
        freeZ(dl_filename);
        freeZ(dl_danger);
        freeZ(dl_mime);
        freeZ(dl_error);
        return abi.ERR_OOM;
    };
    var d = Download{
        .id = v.next_download_id,
        .url = dl_url,
        .filename = dl_filename,
        .danger = dl_danger,
        .mime = dl_mime,
        .state = 0,
        .paused = false,
        .can_resume = true,
        .start_time = nowMs(),
        .total_bytes = total_bytes,
        .error_text = dl_error,
        .by_extension_id = dl_by,
    };
    if (!v.downloads.append(d)) {
        freeDownload(&d);
        return abi.ERR_OOM;
    }
    v.next_download_id += 1;
    out_id.* = d.id;
    var payload = Bytes{};
    defer payload.deinit();
    if (downloadJson(&v.downloads.slice()[v.downloads.len - 1], &payload)) emitJson(v, "downloads.onCreated", &payload);
    return abi.OK;
}
export fn if_ea_downloads_progress(ctx: ?*ExtContext, id: c_int, bytes_delta: i64, total_bytes: i64) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = downloadFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var d = &v.downloads.items.?[idx];
    if (d.state != 0 or d.paused) return abi.ERR_INVALID;
    if (bytes_delta < 0 or total_bytes < -1) return failInvalid(v, "Invalid argument: download progress must be non-negative");
    if (total_bytes >= 0) d.total_bytes = total_bytes;
    d.bytes_received = if (bytes_delta > 9223372036854775807 - d.bytes_received) 9223372036854775807 else d.bytes_received + bytes_delta;
    if (d.total_bytes >= 0 and d.bytes_received >= d.total_bytes) {
        d.bytes_received = d.total_bytes;
        d.state = 2;
        d.file_size = d.total_bytes;
        d.exists = true;
        d.end_time = nowMs();
        d.can_resume = false;
    }
    downloadEmitChanged(v, d);
    return abi.OK;
}
export fn if_ea_downloads_pause(ctx: ?*ExtContext, id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = downloadFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var d = &v.downloads.items.?[idx];
    if (d.state != 0 or d.paused) return abi.ERR_INVALID;
    d.paused = true;
    downloadEmitChanged(v, d);
    return abi.OK;
}
export fn if_ea_downloads_resume(ctx: ?*ExtContext, id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = downloadFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var d = &v.downloads.items.?[idx];
    if (!d.can_resume) return abi.ERR_INVALID;
    if (d.state == 1) d.state = 0;
    if (d.state != 0) return abi.ERR_INVALID;
    const ne = dupZ("") orelse return abi.ERR_OOM;
    d.paused = false;
    freeZ(d.error_text);
    d.error_text = ne;
    downloadEmitChanged(v, d);
    return abi.OK;
}
export fn if_ea_downloads_cancel(ctx: ?*ExtContext, id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = downloadFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var d = &v.downloads.items.?[idx];
    if (d.state != 0) return abi.ERR_INVALID;
    const ne = dupZ("USER_CANCELED") orelse return abi.ERR_OOM;
    d.state = 1;
    d.paused = false;
    d.end_time = nowMs();
    freeZ(d.error_text);
    d.error_text = ne;
    downloadEmitChanged(v, d);
    return abi.OK;
}
export fn if_ea_downloads_fail(ctx: ?*ExtContext, id: c_int, error_name: ?CZ, can_resume: bool) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = downloadFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var d = &v.downloads.items.?[idx];
    if (d.state != 0) return abi.ERR_INVALID;
    if (sl(error_name).len > 1024) return failInvalid(v, "Invalid argument: download error name is too long");
    const ne = dupZ(if (error_name) |e| sl(e) else "NETWORK_FAILED") orelse return abi.ERR_OOM;
    d.state = 1;
    d.can_resume = can_resume;
    d.end_time = nowMs();
    freeZ(d.error_text);
    d.error_text = ne;
    downloadEmitChanged(v, d);
    return abi.OK;
}
export fn if_ea_downloads_search(ctx: ?*ExtContext, query: ?CZ, state: ?CZ, limit: c_int, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (limit < 0) return failInvalid(v, "Invalid argument: limit must be a non-negative integer");
    if (state) |st| {
        if (!eqAny(sl(st), &.{ "", "in_progress", "interrupted", "complete" })) return failInvalid(v, "Invalid argument: state must be in_progress, interrupted or complete");
    }
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var emitted: usize = 0;
    var i = v.downloads.len;
    while (i > 0) {
        i -= 1;
        const d = &v.downloads.slice()[i];
        if (state) |s| {
            if (sl(s).len > 0 and !eq(downloadStateName(d.state), sl(s))) continue;
        }
        if (query) |q| {
            if (sl(q).len > 0 and !containsCi(sl(d.url), sl(q)) and !containsCi(sl(d.filename), sl(q))) continue;
        }
        if (limit > 0 and emitted >= @as(usize, @intCast(limit))) break;
        if (emitted > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!downloadJson(d, &buf)) return abi.ERR_OOM;
        emitted += 1;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_downloads_erase(ctx: ?*ExtContext, id: c_int, out_erased: *c_int) callconv(.c) c_int {
    out_erased.* = 0;
    const v = ctx orelse return abi.ERR_INVALID;
    if (id >= 0) {
        const idx = downloadFind(v, id) orelse return abi.OK;
        var d = v.downloads.slice()[idx];
        freeDownload(&d);
        v.downloads.removeAt(idx);
        out_erased.* = 1;
        var payload = Bytes{};
        defer payload.deinit();
        if (payload.appendSlice("{\"id\":")) {
            _ = appendI64(&payload, id);
            _ = payload.append('}');
            emitJson(v, "downloads.onErased", &payload);
        }
        return abi.OK;
    }
    var erased_ids = Vec(c_int){};
    defer erased_ids.deinit();
    if (!erased_ids.ensure(v.downloads.len)) return abi.ERR_OOM;
    var write: usize = 0;
    for (v.downloads.slice()) |d0| {
        if (d0.state != 0) {
            var d = d0;
            erased_ids.items.?[erased_ids.len] = d.id;
            erased_ids.len += 1;
            freeDownload(&d);
        } else {
            v.downloads.items.?[write] = d0;
            write += 1;
        }
    }
    v.downloads.len = write;
    out_erased.* = @intCast(erased_ids.len);
    for (erased_ids.slice()) |did| {
        var payload = Bytes{};
        defer payload.deinit();
        if (payload.appendSlice("{\"id\":")) {
            _ = appendI64(&payload, did);
            _ = payload.append('}');
            emitJson(v, "downloads.onErased", &payload);
        }
    }
    return abi.OK;
}
export fn if_ea_downloads_remove_file(ctx: ?*ExtContext, id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = downloadFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var d = &v.downloads.items.?[idx];
    if (!d.exists) return abi.ERR_INVALID;
    d.exists = false;
    downloadEmitChanged(v, d);
    return abi.OK;
}
export fn if_ea_downloads_set_danger(ctx: ?*ExtContext, id: c_int, danger: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = downloadFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var d = &v.downloads.items.?[idx];
    const nd = dupZ(sl(danger)) orelse return abi.ERR_OOM;
    freeZ(d.danger);
    d.danger = nd;
    downloadEmitChanged(v, d);
    return abi.OK;
}
export fn if_ea_downloads_accept_danger(ctx: ?*ExtContext, id: c_int) callconv(.c) c_int {
    return if_ea_downloads_set_danger(ctx, id, "accepted");
}

fn alarmJson(a: *const Alarm, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"name\":")) return false;
    if (!appendJsonStr(buf, sl(a.name))) return false;
    if (!buf.appendSlice(",\"scheduledTime\":")) return false;
    if (!appendI64(buf, a.scheduled_time)) return false;
    if (a.period_minutes > 0) {
        if (!buf.appendSlice(",\"periodInMinutes\":")) return false;
        if (!appendF64(buf, a.period_minutes)) return false;
    }
    return buf.append('}');
}
export fn if_ea_alarms_create(ctx: ?*ExtContext, name: ?CZ, when_ms: i64, delay_minutes: f64, period_minutes: f64, now_ms: i64) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (when_ms < 0) return failInvalid(v, "Invalid argument: when must be a non-negative timestamp");
    if (sl(name).len > 1024) return failInvalid(v, "Invalid argument: alarm name is too long");
    if (delay_minutes != delay_minutes or delay_minutes < 0 or delay_minutes > 52560000) return failInvalid(v, "Invalid argument: delayInMinutes must be a non-negative number");
    if (period_minutes != period_minutes or period_minutes < 0 or period_minutes > 52560000) return failInvalid(v, "Invalid argument: periodInMinutes must be a non-negative number");
    const now = if (now_ms != 0) now_ms else nowMs();
    var scheduled: i64 = 0;
    if (when_ms > 0) {
        scheduled = when_ms;
    } else if (delay_minutes > 0) {
        scheduled = satAddI64(now, @as(i64, @intFromFloat(delay_minutes * 60000.0)));
    } else if (period_minutes > 0) {
        scheduled = satAddI64(now, @as(i64, @intFromFloat(period_minutes * 60000.0)));
    } else return failInvalid(v, "Invalid argument: when, delayInMinutes or periodInMinutes is required");
    var period = period_minutes;
    if (period > 0 and period < 0.5) period = 0.5;
    var replacing = false;
    for (v.alarms.slice()) |a| {
        if (eq(sl(a.name), sl(name))) replacing = true;
    }
    if (!replacing and v.alarms.len >= 500) return failInvalid(v, "Invalid argument: too many alarms");
    for (v.alarms.slice()) |*a| {
        if (eq(sl(a.name), sl(name))) {
            a.scheduled_time = scheduled;
            a.period_minutes = period;
            return abi.OK;
        }
    }
    const alarm = Alarm{
        .name = dupZ(sl(name)) orelse return abi.ERR_OOM,
        .scheduled_time = scheduled,
        .period_minutes = period,
    };
    if (!v.alarms.append(alarm)) {
        freeZ(alarm.name);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_ea_alarms_get(ctx: ?*ExtContext, name: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    for (v.alarms.slice()) |*a| {
        if (eq(sl(a.name), sl(name))) {
            var buf = Bytes{};
            defer buf.deinit();
            if (!alarmJson(a, &buf)) return abi.ERR_OOM;
            out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_ea_alarms_get_all(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    for (v.alarms.slice(), 0..) |*a, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!alarmJson(a, &buf)) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_alarms_clear(ctx: ?*ExtContext, name: ?CZ, out_cleared: *bool) callconv(.c) c_int {
    out_cleared.* = false;
    const v = ctx orelse return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < v.alarms.len) {
        if (eq(sl(v.alarms.slice()[i].name), sl(name))) {
            freeZ(v.alarms.slice()[i].name);
            v.alarms.removeAt(i);
            out_cleared.* = true;
        } else i += 1;
    }
    return abi.OK;
}
export fn if_ea_alarms_clear_all(ctx: ?*ExtContext, out_cleared: *bool) callconv(.c) c_int {
    out_cleared.* = false;
    const v = ctx orelse return abi.ERR_INVALID;
    out_cleared.* = v.alarms.len > 0;
    for (v.alarms.slice()) |a| freeZ(a.name);
    v.alarms.clear();
    return abi.OK;
}
export fn if_ea_alarms_tick(ctx: ?*ExtContext, now_ms: i64, out_fired: *c_int) callconv(.c) c_int {
    out_fired.* = 0;
    const v = ctx orelse return abi.ERR_INVALID;
    const now = if (now_ms != 0) now_ms else nowMs();
    var due = Vec(Z){};
    defer freeZList(&due);
    for (v.alarms.slice()) |a| {
        if (a.scheduled_time <= now) {
            const z = dupZ(sl(a.name)) orelse return abi.ERR_OOM;
            if (!due.append(z)) {
                freeZ(z);
                return abi.ERR_OOM;
            }
        }
    }
    for (due.slice()) |name_z| {
        var idx: ?usize = null;
        for (v.alarms.slice(), 0..) |a, i| {
            if (eq(sl(a.name), sl(name_z)) and a.scheduled_time <= now) idx = i;
        }
        const i = idx orelse continue;
        var payload = Bytes{};
        defer payload.deinit();
        if (alarmJson(&v.alarms.slice()[i], &payload)) emitJson(v, "alarms.onAlarm", &payload);
        out_fired.* += 1;
        var again: ?usize = null;
        for (v.alarms.slice(), 0..) |a, j| {
            if (eq(sl(a.name), sl(name_z))) again = j;
        }
        const j = again orelse continue;
        if (v.alarms.slice()[j].period_minutes > 0) {
            const period_ms: i64 = @intFromFloat(v.alarms.slice()[j].period_minutes * 60000.0);
            if (period_ms > 0 and v.alarms.slice()[j].scheduled_time <= now) {
                const steps = @divFloor(now - v.alarms.slice()[j].scheduled_time, period_ms) + 1;
                const advance: i128 = @as(i128, steps) * @as(i128, period_ms);
                const next_fire: i128 = @as(i128, v.alarms.slice()[j].scheduled_time) + advance;
                v.alarms.items.?[j].scheduled_time = if (next_fire > 9223372036854775807) 9223372036854775807 else @intCast(next_fire);
            }
        } else {
            freeZ(v.alarms.slice()[j].name);
            v.alarms.removeAt(j);
        }
    }
    return abi.OK;
}
export fn if_ea_alarms_next_fire(ctx: ?*const ExtContext) callconv(.c) i64 {
    const v = ctx orelse return -1;
    var best: i64 = -1;
    for (v.alarms.slice()) |a| {
        if (best < 0 or a.scheduled_time < best) best = a.scheduled_time;
    }
    return best;
}

fn notificationFind(ctx: *ExtContext, id: []const u8) ?usize {
    for (ctx.notifications.slice(), 0..) |n, i| {
        if (eq(sl(n.id), id)) return i;
    }
    return null;
}
fn notificationJson(n: *const Notification, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"type\":")) return false;
    if (!appendJsonStr(buf, sl(n.typ))) return false;
    if (!buf.appendSlice(",\"title\":")) return false;
    if (!appendJsonStr(buf, sl(n.title))) return false;
    if (!buf.appendSlice(",\"message\":")) return false;
    if (!appendJsonStr(buf, sl(n.message))) return false;
    if (!buf.appendSlice(",\"iconUrl\":")) return false;
    if (!appendJsonStr(buf, sl(n.icon_url))) return false;
    if (!buf.appendSlice(",\"priority\":")) return false;
    if (!appendI64(buf, n.priority)) return false;
    if (!buf.appendSlice(",\"buttons\":[")) return false;
    for (n.buttons.slice(), 0..) |b, i| {
        if (i > 0) {
            if (!buf.append(',')) return false;
        }
        if (!buf.appendSlice("{\"title\":")) return false;
        if (!appendJsonStr(buf, sl(b))) return false;
        if (!buf.append('}')) return false;
    }
    if (!buf.appendSlice("],\"requireInteraction\":")) return false;
    if (!buf.appendSlice(if (n.require_interaction) "true" else "false")) return false;
    if (!buf.appendSlice(",\"silent\":")) return false;
    if (!buf.appendSlice(if (n.silent) "true" else "false")) return false;
    return buf.append('}');
}
export fn if_ea_notifications_create(ctx: ?*ExtContext, id: ?CZ, typ: ?CZ, title: ?CZ, message: ?CZ, icon_url: ?CZ, priority: c_int, buttons_csv: ?CZ, require_interaction: bool, silent: bool, out_id: *?Z) callconv(.c) c_int {
    out_id.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (typ) |t| {
        if (!eqAny(sl(t), &.{ "basic", "image", "list", "progress" })) return failInvalid(v, "Invalid argument: type must be basic, image, list or progress");
    }
    if (priority < -2 or priority > 2) return failInvalid(v, "Invalid argument: priority must be between -2 and 2");
    if (sl(title).len > 8192 or sl(message).len > 8192 or sl(icon_url).len > 8192) return failInvalid(v, "Invalid argument: notification text is too long");
    if (sl(id).len > 1024 or sl(buttons_csv).len > 16384) return failInvalid(v, "Invalid argument: notification id or buttons are too long");
    if (v.notification_permission == 0) return abi.ERR_UNSUPPORTED;
    if (v.ui_fn == null) {
        setLastError(v, "notifications are not available: no OS UI host is registered");
        return abi.ERR_UNSUPPORTED;
    }
    var id_buf = Bytes{};
    defer id_buf.deinit();
    if (id) |given| {
        if (sl(given).len > 0) {
            if (!id_buf.appendSlice(sl(given))) return abi.ERR_OOM;
        }
    }
    if (id_buf.len == 0) {
        if (!id_buf.appendSlice("notification-")) return abi.ERR_OOM;
        if (!appendI64(&id_buf, nowMs())) return abi.ERR_OOM;
        if (!id_buf.append('-')) return abi.ERR_OOM;
        if (!appendU64(&id_buf, v.notifications.len + 1)) return abi.ERR_OOM;
    }
    const existing_idx = notificationFind(v, id_buf.slice());
    if (existing_idx == null and v.notifications.len >= 256) return failInvalid(v, "Invalid argument: too many notifications");
    const n_id = dupZ(id_buf.slice()) orelse return abi.ERR_OOM;
    const n_typ = dupZ(if (typ) |t| sl(t) else "basic") orelse {
        freeZ(n_id);
        return abi.ERR_OOM;
    };
    const n_title = dupZ(sl(title)) orelse {
        freeZ(n_id);
        freeZ(n_typ);
        return abi.ERR_OOM;
    };
    const n_message = dupZ(sl(message)) orelse {
        freeZ(n_id);
        freeZ(n_typ);
        freeZ(n_title);
        return abi.ERR_OOM;
    };
    const n_icon = dupZ(sl(icon_url)) orelse {
        freeZ(n_id);
        freeZ(n_typ);
        freeZ(n_title);
        freeZ(n_message);
        return abi.ERR_OOM;
    };
    var n = Notification{
        .id = n_id,
        .typ = n_typ,
        .title = n_title,
        .message = n_message,
        .icon_url = n_icon,
        .priority = priority,
        .require_interaction = require_interaction,
        .silent = silent,
    };
    if (buttons_csv) |b| {
        if (!splitCsv(sl(b), &n.buttons)) {
            freeNotification(&n);
            return abi.ERR_OOM;
        }
        if (n.buttons.len > 2) {
            freeNotification(&n);
            return failInvalid(v, "Invalid argument: at most 2 buttons are supported");
        }
    }
    if (!v.notifications.append(n)) {
        freeNotification(&n);
        return abi.ERR_OOM;
    }
    {
        var ui_payload = Bytes{};
        defer ui_payload.deinit();
        _ = ui_payload.appendSlice("{\"id\":");
        _ = appendJsonStr(&ui_payload, id_buf.slice());
        _ = ui_payload.appendSlice(",\"options\":");
        _ = notificationJson(&v.notifications.slice()[v.notifications.len - 1], &ui_payload);
        _ = ui_payload.append('}');
        const ui_rc = if (ui_payload.failed) abi.ERR_OOM else callUi(v, "notification.show", ui_payload.slice(), null);
        if (ui_rc == abi.OK) {
            v.notifications.items.?[v.notifications.len - 1].shown = true;
        } else {
            var stored = v.notifications.slice()[v.notifications.len - 1];
            freeNotification(&stored);
            v.notifications.removeAt(v.notifications.len - 1);
            setLastError(v, "OS UI host failed to show notification");
            return ui_rc;
        }
    }
    if (existing_idx) |existing| {
        var old = v.notifications.slice()[existing];
        freeNotification(&old);
        v.notifications.removeAt(existing);
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"id\":")) {
        _ = appendJsonStr(&payload, id_buf.slice());
        _ = payload.appendSlice(",\"options\":");
        _ = notificationJson(&v.notifications.slice()[v.notifications.len - 1], &payload);
        _ = payload.append('}');
        emitJson(v, "notifications.onCreated", &payload);
    }
    return setOutZ(out_id, id_buf.slice());
}
export fn if_ea_notifications_update(ctx: ?*ExtContext, id: ?CZ, title: ?CZ, message: ?CZ, priority: c_int, out_updated: *bool) callconv(.c) c_int {
    out_updated.* = false;
    const v = ctx orelse return abi.ERR_INVALID;
    if (priority < -2 or priority > 2) return failInvalid(v, "Invalid argument: priority must be between -2 and 2");
    if (sl(id).len > 1024 or sl(title).len > 8192 or sl(message).len > 8192) return failInvalid(v, "Invalid argument: notification text is too long");
    const idx = notificationFind(v, sl(id)) orelse return abi.OK;
    var n = &v.notifications.items.?[idx];
    var new_title: ?Z = null;
    var new_message: ?Z = null;
    defer freeZ(new_title);
    defer freeZ(new_message);
    if (title) |t| new_title = dupZ(sl(t)) orelse return abi.ERR_OOM;
    if (message) |m| new_message = dupZ(sl(m)) orelse return abi.ERR_OOM;
    if (new_title) |nt| {
        freeZ(n.title);
        n.title = nt;
        new_title = null;
    }
    if (new_message) |nm| {
        freeZ(n.message);
        n.message = nm;
        new_message = null;
    }
    n.priority = priority;
    if (v.ui_fn != null) {
        var ui_payload = Bytes{};
        defer ui_payload.deinit();
        _ = ui_payload.appendSlice("{\"id\":");
        _ = appendJsonStr(&ui_payload, sl(id));
        _ = ui_payload.appendSlice(",\"options\":");
        _ = notificationJson(n, &ui_payload);
        _ = ui_payload.append('}');
        if (ui_payload.failed) return abi.ERR_OOM;
        const ui_rc = callUi(v, "notification.update", ui_payload.slice(), null);
        if (ui_rc != abi.OK) {
            setLastError(v, "OS UI host failed to update notification");
            return ui_rc;
        }
        n.shown = true;
    }
    out_updated.* = true;
    return abi.OK;
}
export fn if_ea_notifications_clear(ctx: ?*ExtContext, id: ?CZ, out_cleared: *bool) callconv(.c) c_int {
    out_cleared.* = false;
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = notificationFind(v, sl(id)) orelse return abi.OK;
    if (v.ui_fn != null) {
        var ui_payload = Bytes{};
        defer ui_payload.deinit();
        _ = ui_payload.appendSlice("{\"id\":");
        _ = appendJsonStr(&ui_payload, sl(id));
        _ = ui_payload.append('}');
        if (ui_payload.failed) return abi.ERR_OOM;
        _ = callUi(v, "notification.clear", ui_payload.slice(), null);
    }
    var n = v.notifications.slice()[idx];
    freeNotification(&n);
    v.notifications.removeAt(idx);
    out_cleared.* = true;
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"id\":")) {
        _ = appendJsonStr(&payload, sl(id));
        _ = payload.appendSlice(",\"byUser\":false}");
        emitJson(v, "notifications.onClosed", &payload);
    }
    return abi.OK;
}
export fn if_ea_notifications_get_all(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('{')) return abi.ERR_OOM;
    for (v.notifications.slice(), 0..) |*n, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!appendJsonStr(&buf, sl(n.id))) return abi.ERR_OOM;
        if (!buf.append(':')) return abi.ERR_OOM;
        if (!notificationJson(n, &buf)) return abi.ERR_OOM;
    }
    if (!buf.append('}')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_notifications_click(ctx: ?*ExtContext, id: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (notificationFind(v, sl(id)) == null) return abi.ERR_NOT_FOUND;
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"id\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, sl(id))) return abi.ERR_OOM;
    if (!payload.append('}')) return abi.ERR_OOM;
    emitJson(v, "notifications.onClicked", &payload);
    return abi.OK;
}
export fn if_ea_notifications_button_click(ctx: ?*ExtContext, id: ?CZ, button_index: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = notificationFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    if (button_index < 0 or @as(usize, @intCast(button_index)) >= v.notifications.slice()[idx].buttons.len) return abi.ERR_INVALID;
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"id\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, sl(id))) return abi.ERR_OOM;
    if (!payload.appendSlice(",\"buttonIndex\":")) return abi.ERR_OOM;
    if (!appendI64(&payload, button_index)) return abi.ERR_OOM;
    if (!payload.append('}')) return abi.ERR_OOM;
    emitJson(v, "notifications.onButtonClicked", &payload);
    return abi.OK;
}
export fn if_ea_notifications_get_permission_level(ctx: ?*const ExtContext, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return setOutZ(out, if (v.notification_permission == 0) "denied" else "granted");
}
export fn if_ea_notifications_set_permission_level(ctx: ?*ExtContext, level: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (eq(sl(level), "granted")) {
        v.notification_permission = 1;
    } else if (eq(sl(level), "denied")) {
        v.notification_permission = 0;
    } else return abi.ERR_INVALID;
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"level\":")) {
        _ = appendJsonStr(&payload, sl(level));
        _ = payload.append('}');
        emitJson(v, "notifications.onPermissionLevelChanged", &payload);
    }
    return abi.OK;
}

fn menuFind(ctx: *ExtContext, id: []const u8) ?usize {
    for (ctx.menus.slice(), 0..) |m, i| {
        if (eq(sl(m.id), id)) return i;
    }
    return null;
}
fn contextBit(name: []const u8) u32 {
    if (eq(name, "all")) return 0xFFFFFFFF;
    if (eq(name, "page")) return 1;
    if (eq(name, "selection")) return 2;
    if (eq(name, "link")) return 4;
    if (eq(name, "editable")) return 8;
    if (eq(name, "image")) return 16;
    if (eq(name, "video")) return 32;
    if (eq(name, "audio")) return 64;
    if (eq(name, "frame")) return 128;
    if (eq(name, "page_action")) return 256;
    if (eq(name, "browser_action")) return 512;
    if (eq(name, "action")) return 1024;
    if (eq(name, "launcher")) return 2048;
    if (eq(name, "tab")) return 4096;
    if (eq(name, "bookmark")) return 8192;
    return 0;
}
export fn if_ea_context_menus_create(ctx: ?*ExtContext, id: ?CZ, title: ?CZ, parent_id: ?CZ, contexts_csv: ?CZ, typ: ?CZ, checked: bool, enabled: bool, document_url_patterns_csv: ?CZ, target_url_patterns_csv: ?CZ, out_id: *?Z) callconv(.c) c_int {
    out_id.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(id).len > 1024 or sl(title).len > 8192 or sl(parent_id).len > 1024) return failInvalid(v, "Invalid argument: menu id, title or parentId is too long");
    if (v.menus.len >= 10000) return failInvalid(v, "Invalid argument: too many context menus");
    var id_buf = Bytes{};
    defer id_buf.deinit();
    if (id) |given| {
        if (sl(given).len > 0) {
            if (!id_buf.appendSlice(sl(given))) return abi.ERR_OOM;
        }
    }
    if (id_buf.len == 0) {
        if (!id_buf.appendSlice("menu-")) return abi.ERR_OOM;
        if (!appendU64(&id_buf, v.menus.len + 1)) return abi.ERR_OOM;
        if (!id_buf.append('-')) return abi.ERR_OOM;
        if (!appendI64(&id_buf, nowMs())) return abi.ERR_OOM;
    }
    if (menuFind(v, id_buf.slice()) != null) {
        setLastError(v, "duplicate id");
        return abi.ERR_INVALID;
    }
    if (parent_id) |p| {
        if (sl(p).len > 0 and menuFind(v, sl(p)) == null) return abi.ERR_NOT_FOUND;
    }
    if (typ) |t| {
        if (!eqAny(sl(t), &.{ "normal", "checkbox", "radio", "separator" })) return failInvalid(v, "Invalid argument: type must be normal, checkbox, radio or separator");
    }
    if (sl(title).len == 0 and (typ == null or !eq(sl(typ), "separator"))) return failInvalid(v, "Invalid argument: title is required");
    var contexts: u32 = 1;
    if (contexts_csv) |csv| {
        if (sl(csv).len > 0) {
            contexts = 0;
            var parts = Vec(Z){};
            defer freeZList(&parts);
            if (!splitCsv(sl(csv), &parts)) return abi.ERR_OOM;
            for (parts.slice()) |part| {
                const bit = contextBit(sl(part));
                if (bit == 0) return failInvalid(v, "Invalid argument: unknown context");
                contexts |= bit;
            }
            if (contexts == 0) contexts = 1;
        }
    }
    const item_id = dupZ(id_buf.slice()) orelse return abi.ERR_OOM;
    const item_title = dupZ(sl(title)) orelse {
        freeZ(item_id);
        return abi.ERR_OOM;
    };
    var item_parent: ?Z = null;
    if (parent_id) |p| {
        if (sl(p).len > 0) {
            item_parent = dupZ(sl(p)) orelse {
                freeZ(item_id);
                freeZ(item_title);
                return abi.ERR_OOM;
            };
        }
    }
    const item_typ = dupZ(if (typ) |t| sl(t) else "normal") orelse {
        freeZ(item_id);
        freeZ(item_title);
        freeZ(item_parent);
        return abi.ERR_OOM;
    };
    var item = MenuItem{
        .id = item_id,
        .title = item_title,
        .parent_id = item_parent,
        .contexts = contexts,
        .typ = item_typ,
        .checked = checked,
        .enabled = enabled,
        .visible = true,
    };
    if (document_url_patterns_csv) |csv| {
        if (!splitCsv(sl(csv), &item.document_url_patterns)) {
            freeMenu(&item);
            return abi.ERR_OOM;
        }
    }
    if (target_url_patterns_csv) |csv| {
        if (!splitCsv(sl(csv), &item.target_url_patterns)) {
            freeMenu(&item);
            return abi.ERR_OOM;
        }
    }
    if (item.document_url_patterns.len > 1024 or item.target_url_patterns.len > 1024) {
        freeMenu(&item);
        return failInvalid(v, "Invalid argument: too many menu url patterns");
    }
    for (item.document_url_patterns.slice()) |pattern| {
        if (!validMatchPattern(sl(pattern))) {
            freeMenu(&item);
            return failInvalid(v, "Invalid argument: menu URL pattern is invalid");
        }
    }
    for (item.target_url_patterns.slice()) |pattern| {
        if (!validMatchPattern(sl(pattern))) {
            freeMenu(&item);
            return failInvalid(v, "Invalid argument: menu URL pattern is invalid");
        }
    }
    if (!v.menus.append(item)) {
        freeMenu(&item);
        return abi.ERR_OOM;
    }
    return setOutZ(out_id, id_buf.slice());
}
export fn if_ea_context_menus_update(ctx: ?*ExtContext, id: ?CZ, title: ?CZ, checked: c_int, enabled: c_int, visible: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(title).len > 8192) return failInvalid(v, "Invalid argument: menu title is too long");
    if (checked < -1 or checked > 1 or enabled < -1 or enabled > 1 or visible < -1 or visible > 1) return failInvalid(v, "Invalid argument: checked, enabled and visible must be true or false");
    const idx = menuFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    var item = &v.menus.items.?[idx];
    if (title) |t| {
        const nt = dupZ(sl(t)) orelse return abi.ERR_OOM;
        freeZ(item.title);
        item.title = nt;
    }
    if (checked == 0) item.checked = false;
    if (checked == 1) item.checked = true;
    if (enabled == 0) item.enabled = false;
    if (enabled == 1) item.enabled = true;
    if (visible == 0) item.visible = false;
    if (visible == 1) item.visible = true;
    return abi.OK;
}
fn menuRemoveTree(ctx: *ExtContext, id: []const u8) c_int {
    var stack = Vec(Z){};
    defer freeZList(&stack);
    const root_id = dupZ(id) orelse return abi.ERR_OOM;
    if (!stack.append(root_id)) {
        freeZ(root_id);
        return abi.ERR_OOM;
    }
    var order = Vec(Z){};
    defer freeZList(&order);
    while (stack.len > 0) {
        if (order.len > ctx.menus.len) return abi.ERR_INVALID;
        const current = stack.slice()[stack.len - 1];
        stack.len -= 1;
        if (!order.append(current)) {
            freeZ(current);
            return abi.ERR_OOM;
        }
        for (ctx.menus.slice()) |m| {
            if (m.parent_id != null and eq(sl(m.parent_id), sl(current))) {
                const child_id = dupZ(sl(m.id)) orelse return abi.ERR_OOM;
                if (!stack.append(child_id)) {
                    freeZ(child_id);
                    return abi.ERR_OOM;
                }
            }
        }
    }
    var i = order.len;
    while (i > 0) {
        i -= 1;
        if (menuFind(ctx, sl(order.slice()[i]))) |idx| {
            var item = ctx.menus.slice()[idx];
            freeMenu(&item);
            ctx.menus.removeAt(idx);
        }
    }
    return abi.OK;
}
export fn if_ea_context_menus_remove(ctx: ?*ExtContext, id: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (menuFind(v, sl(id)) == null) return abi.ERR_NOT_FOUND;
    return menuRemoveTree(v, sl(id));
}
export fn if_ea_context_menus_remove_all(ctx: ?*ExtContext) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    for (v.menus.slice()) |*m| freeMenu(m);
    v.menus.clear();
    return abi.OK;
}
export fn if_ea_context_menus_count(ctx: ?*const ExtContext) callconv(.c) usize {
    const v = ctx orelse return 0;
    return v.menus.len;
}
export fn if_ea_context_menus_visible(ctx: ?*ExtContext, context: ?CZ, page_url: ?CZ, target_url: ?CZ, out_ids: *?Z) callconv(.c) c_int {
    out_ids.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(page_url).len > 16384 or sl(target_url).len > 16384) return failInvalid(v, "Invalid argument: url is too long");
    const bit = contextBit(sl(context));
    var buf = Bytes{};
    defer buf.deinit();
    var first = true;
    for (v.menus.slice()) |m| {
        if (!m.visible) continue;
        if (bit != 0 and (m.contexts & bit) == 0) continue;
        if (m.document_url_patterns.len > 0) {
            var hit = false;
            for (m.document_url_patterns.slice()) |pattern| {
                if (matchPattern(sl(pattern), sl(page_url))) hit = true;
            }
            if (!hit) continue;
        }
        if (m.target_url_patterns.len > 0) {
            var hit = false;
            for (m.target_url_patterns.slice()) |pattern| {
                if (matchPattern(sl(pattern), sl(target_url))) hit = true;
            }
            if (!hit) continue;
        }
        if (!first) {
            if (!buf.append('\n')) return abi.ERR_OOM;
        }
        first = false;
        if (!buf.appendSlice(sl(m.id))) return abi.ERR_OOM;
    }
    out_ids.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_context_menus_click(ctx: ?*ExtContext, id: ?CZ, page_url: ?CZ, selection_text: ?CZ, link_url: ?CZ, tab_id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(page_url).len > 16384 or sl(link_url).len > 16384 or sl(selection_text).len > 262144) return failInvalid(v, "Invalid argument: menu click payload is too large");
    const idx = menuFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    var item = &v.menus.items.?[idx];
    if (!item.enabled) return abi.ERR_INVALID;
    var was_checked = item.checked;
    if (eq(sl(item.typ), "checkbox")) {
        item.checked = !item.checked;
    } else if (eq(sl(item.typ), "radio")) {
        const parent = item.parent_id;
        for (v.menus.slice()) |*other| {
            if (!eq(sl(other.typ), "radio")) continue;
            const same_parent = (parent == null and other.parent_id == null) or (parent != null and other.parent_id != null and eq(sl(parent), sl(other.parent_id)));
            if (same_parent) other.checked = false;
        }
        item = &v.menus.items.?[idx];
        was_checked = item.checked;
        item.checked = true;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"info\":{\"menuItemId\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, sl(id))) return abi.ERR_OOM;
    if (item.parent_id) |p| {
        if (!payload.appendSlice(",\"parentMenuItemId\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&payload, sl(p))) return abi.ERR_OOM;
    }
    if (!payload.appendSlice(",\"pageUrl\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, sl(page_url))) return abi.ERR_OOM;
    if (selection_text) |s| {
        if (sl(s).len > 0) {
            if (!payload.appendSlice(",\"selectionText\":")) return abi.ERR_OOM;
            if (!appendJsonStr(&payload, sl(s))) return abi.ERR_OOM;
        }
    }
    if (link_url) |s| {
        if (sl(s).len > 0) {
            if (!payload.appendSlice(",\"linkUrl\":")) return abi.ERR_OOM;
            if (!appendJsonStr(&payload, sl(s))) return abi.ERR_OOM;
        }
    }
    if (eq(sl(item.typ), "checkbox") or eq(sl(item.typ), "radio")) {
        if (!payload.appendSlice(",\"wasChecked\":")) return abi.ERR_OOM;
        if (!payload.appendSlice(if (was_checked) "true" else "false")) return abi.ERR_OOM;
        if (!payload.appendSlice(",\"checked\":")) return abi.ERR_OOM;
        if (!payload.appendSlice(if (item.checked) "true" else "false")) return abi.ERR_OOM;
    }
    if (!payload.appendSlice("},\"tab\":{\"id\":")) return abi.ERR_OOM;
    if (!appendI64(&payload, tab_id)) return abi.ERR_OOM;
    if (!payload.appendSlice("}}")) return abi.ERR_OOM;
    emitJson(v, "contextMenus.onClicked", &payload);
    return abi.OK;
}
export fn if_ea_context_menus_checked(ctx: ?*ExtContext, id: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return -1;
    const idx = menuFind(v, sl(id)) orelse return -1;
    return if (v.menus.slice()[idx].checked) 1 else 0;
}

export fn if_ea_commands_register(ctx: ?*ExtContext, name: ?CZ, description: ?CZ, shortcut: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(name).len == 0 or sl(name).len > 1024 or sl(description).len > 8192 or sl(shortcut).len > 256) return failInvalid(v, "Invalid argument: command name, description or shortcut is invalid");
    for (v.commands.slice()) |*cmd| {
        if (eq(sl(cmd.name), sl(name))) {
            const nd = dupZ(sl(description)) orelse return abi.ERR_OOM;
            const ns = dupZ(sl(shortcut)) orelse {
                freeZ(nd);
                return abi.ERR_OOM;
            };
            freeZ(cmd.description);
            freeZ(cmd.shortcut);
            cmd.description = nd;
            cmd.shortcut = ns;
            return abi.OK;
        }
    }
    if (v.commands.len >= 1000) return failInvalid(v, "Invalid argument: too many commands");
    const cmd_name = dupZ(sl(name)) orelse return abi.ERR_OOM;
    const cmd_desc = dupZ(sl(description)) orelse {
        freeZ(cmd_name);
        return abi.ERR_OOM;
    };
    const cmd_shortcut = dupZ(sl(shortcut)) orelse {
        freeZ(cmd_name);
        freeZ(cmd_desc);
        return abi.ERR_OOM;
    };
    const cmd = Command{ .name = cmd_name, .description = cmd_desc, .shortcut = cmd_shortcut };
    if (!v.commands.append(cmd)) {
        freeZ(cmd.name);
        freeZ(cmd.description);
        freeZ(cmd.shortcut);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_ea_commands_get_all(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    for (v.commands.slice(), 0..) |cmd, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("{\"name\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(cmd.name))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"description\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(cmd.description))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"shortcut\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(cmd.shortcut))) return abi.ERR_OOM;
        if (!buf.append('}')) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_commands_dispatch_shortcut(ctx: ?*ExtContext, shortcut: ?CZ, tab_id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    for (v.commands.slice()) |cmd| {
        if (ciEq(sl(cmd.shortcut), sl(shortcut))) {
            var payload = Bytes{};
            defer payload.deinit();
            if (!payload.appendSlice("{\"command\":")) return abi.ERR_OOM;
            if (!appendJsonStr(&payload, sl(cmd.name))) return abi.ERR_OOM;
            if (!payload.appendSlice(",\"tab\":{\"id\":")) return abi.ERR_OOM;
            if (!appendI64(&payload, tab_id)) return abi.ERR_OOM;
            if (!payload.appendSlice("}}")) return abi.ERR_OOM;
            emitJson(v, "commands.onCommand", &payload);
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_ea_commands_update_shortcut(ctx: ?*ExtContext, name: ?CZ, shortcut: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(shortcut).len > 256) return failInvalid(v, "Invalid argument: shortcut is too long");
    for (v.commands.slice()) |*cmd| {
        if (eq(sl(cmd.name), sl(name))) {
            const ns = dupZ(sl(shortcut)) orelse return abi.ERR_OOM;
            freeZ(cmd.shortcut);
            cmd.shortcut = ns;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}

export fn if_ea_omnibox_set_default_suggestion(ctx: ?*ExtContext, description: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(description).len > 8192) return failInvalid(v, "Invalid argument: description is too long");
    const nd = dupZ(sl(description)) orelse return abi.ERR_OOM;
    freeZ(v.omnibox_default);
    v.omnibox_default = nd;
    return abi.OK;
}
export fn if_ea_omnibox_set_suggestion_handler(ctx: ?*ExtContext, fn_ptr: ?SuggestionFn, ud: ?*anyopaque) callconv(.c) void {
    const v = ctx orelse return;
    v.suggestion_fn = fn_ptr;
    v.suggestion_ud = ud;
}
export fn if_ea_omnibox_input_started(ctx: ?*ExtContext) callconv(.c) void {
    const v = ctx orelse return;
    emit(v, "omnibox.onInputStarted", "{}");
}
export fn if_ea_omnibox_input_changed(ctx: ?*ExtContext, text: ?CZ, out_suggestions: *?Z) callconv(.c) c_int {
    out_suggestions.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(text).len > 8192) return failInvalid(v, "Invalid argument: omnibox text is too long");
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"text\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, sl(text))) return abi.ERR_OOM;
    if (!payload.append('}')) return abi.ERR_OOM;
    emitJson(v, "omnibox.onInputChanged", &payload);
    if (v.suggestion_fn) |f| {
        var suggestions: ?Z = null;
        const ud = v.suggestion_ud;
        v.callback_depth += 1;
        const rc = f(ud, if (text) |t| t else "", &suggestions);
        v.callback_depth -= 1;
        if (rc != abi.OK) {
            freeZ(suggestions);
            return rc;
        }
        if (sl(suggestions).len > 1024 * 1024 or (sl(suggestions).len > 0 and !validJson(sl(suggestions)))) {
            freeZ(suggestions);
            setLastError(v, "omnibox suggestion handler returned invalid suggestions");
            return abi.ERR_INVALID;
        }
        const ns = dupZ(sl(suggestions)) orelse {
            freeZ(suggestions);
            return abi.ERR_OOM;
        };
        freeZ(v.omnibox_suggestions);
        v.omnibox_suggestions = ns;
        out_suggestions.* = suggestions;
        return abi.OK;
    }
    return setOutZ(out_suggestions, sl(v.omnibox_suggestions));
}
export fn if_ea_omnibox_set_suggestions(ctx: ?*ExtContext, suggestions_json: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(suggestions_json).len > 1024 * 1024 or !validJson(sl(suggestions_json))) return failInvalid(v, "Invalid argument: suggestions must be JSON");
    const ns = dupZ(sl(suggestions_json)) orelse return abi.ERR_OOM;
    freeZ(v.omnibox_suggestions);
    v.omnibox_suggestions = ns;
    return abi.OK;
}
export fn if_ea_omnibox_input_entered(ctx: ?*ExtContext, text: ?CZ, disposition: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(text).len > 8192) return failInvalid(v, "Invalid argument: omnibox text is too long");
    const disp = if (disposition) |d| sl(d) else "currentTab";
    if (!eq(disp, "currentTab") and !eq(disp, "newForegroundTab") and !eq(disp, "newBackgroundTab")) return abi.ERR_INVALID;
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"text\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, sl(text))) return abi.ERR_OOM;
    if (!payload.appendSlice(",\"disposition\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, disp)) return abi.ERR_OOM;
    if (!payload.append('}')) return abi.ERR_OOM;
    emitJson(v, "omnibox.onInputEntered", &payload);
    return abi.OK;
}
export fn if_ea_omnibox_input_cancelled(ctx: ?*ExtContext) callconv(.c) void {
    const v = ctx orelse return;
    emit(v, "omnibox.onInputCancelled", "{}");
}
export fn if_ea_omnibox_default_suggestion(ctx: ?*const ExtContext, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return setOutZ(out, sl(v.omnibox_default));
}

fn sessionJson(s: *const ClosedSession, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"lastModified\":")) return false;
    if (!appendI64(buf, s.last_modified)) return false;
    if (s.is_window) {
        if (!buf.appendSlice(",\"window\":{\"sessionId\":")) return false;
        if (!appendJsonStr(buf, sl(s.session_id))) return false;
        if (!buf.appendSlice(",\"tabs\":[")) return false;
        var i: c_int = 0;
        while (i < s.tab_count) : (i += 1) {
            if (i > 0) {
                if (!buf.append(',')) return false;
            }
            if (!buf.appendSlice("{\"url\":")) return false;
            if (!appendJsonStr(buf, sl(s.url))) return false;
            if (!buf.appendSlice(",\"title\":")) return false;
            if (!appendJsonStr(buf, sl(s.title))) return false;
            if (!buf.appendSlice(",\"sessionId\":")) return false;
            if (!appendJsonStr(buf, sl(s.session_id))) return false;
            if (!buf.append('}')) return false;
        }
        if (!buf.appendSlice("]}}")) return false;
    } else {
        if (!buf.appendSlice(",\"tab\":{\"url\":")) return false;
        if (!appendJsonStr(buf, sl(s.url))) return false;
        if (!buf.appendSlice(",\"title\":")) return false;
        if (!appendJsonStr(buf, sl(s.title))) return false;
        if (!buf.appendSlice(",\"windowId\":")) return false;
        if (!appendI64(buf, s.window_id)) return false;
        if (!buf.appendSlice(",\"sessionId\":")) return false;
        if (!appendJsonStr(buf, sl(s.session_id))) return false;
        if (!buf.appendSlice("}}")) return false;
    }
    return true;
}
fn sessionsRecord(ctx: *ExtContext, is_window: bool, url: []const u8, title: []const u8, window_id: c_int, tab_count: c_int) void {
    var id_buf = Bytes{};
    defer id_buf.deinit();
    if (!id_buf.appendSlice("session-")) return;
    if (!appendI64(&id_buf, ctx.next_session_id)) return;
    if (ctx.next_session_id >= 9007199254740991) return;
    ctx.next_session_id += 1;
    const sess_id = dupZ(id_buf.slice()) orelse return;
    const sess_url = dupZ(url) orelse {
        freeZ(sess_id);
        return;
    };
    const sess_title = dupZ(title) orelse {
        freeZ(sess_id);
        freeZ(sess_url);
        return;
    };
    const entry = ClosedSession{
        .session_id = sess_id,
        .is_window = is_window,
        .url = sess_url,
        .title = sess_title,
        .window_id = window_id,
        .last_modified = nowMs(),
        .tab_count = if (tab_count < 0) 0 else tab_count,
    };
    if (!ctx.closed_sessions.insertAt(0, entry)) {
        freeZ(entry.session_id);
        freeZ(entry.url);
        freeZ(entry.title);
        return;
    }
    while (ctx.closed_sessions.len > 25) {
        const last = ctx.closed_sessions.slice()[ctx.closed_sessions.len - 1];
        freeZ(last.session_id);
        freeZ(last.url);
        freeZ(last.title);
        ctx.closed_sessions.len -= 1;
    }
    emit(ctx, "sessions.onChanged", "{}");
}
export fn if_ea_sessions_get_recently_closed(ctx: ?*ExtContext, max_results: c_int, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (max_results < 0 or max_results > 25) return failInvalid(v, "Invalid argument: maxResults must be between 0 and 25");
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var emitted: usize = 0;
    for (v.closed_sessions.slice()) |*s| {
        if (max_results > 0 and emitted >= @as(usize, @intCast(max_results))) break;
        if (emitted > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!sessionJson(s, &buf)) return abi.ERR_OOM;
        emitted += 1;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_sessions_set_devices(ctx: ?*ExtContext, devices_json: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const text = sl(devices_json);
    if (text.len == 0 or text.len > 1024 * 1024 or text[0] != '[' or !validJson(text)) return failInvalid(v, "Invalid argument: devices must be a JSON array");
    const next = dupZ(text) orelse return abi.ERR_OOM;
    freeZ(v.session_devices_json);
    v.session_devices_json = next;
    emit(v, "sessions.onChanged", "{}");
    return abi.OK;
}
export fn if_ea_sessions_get_devices(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (v.session_devices_json) |json| return setOutZ(out, sl(json));
    return setOutZ(out, "[]");
}
export fn if_ea_sessions_max_results() callconv(.c) c_int {
    return 25;
}

fn windowFind(ctx: *ExtContext, id: c_int) ?usize {
    for (ctx.windows.slice(), 0..) |w, i| {
        if (w.id == id) return i;
    }
    return null;
}
fn tabFind(ctx: *ExtContext, id: c_int) ?usize {
    for (ctx.tabs.slice(), 0..) |t, i| {
        if (t.id == id) return i;
    }
    return null;
}
fn tabJson(t: *const Tab, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"id\":")) return false;
    if (!appendI64(buf, t.id)) return false;
    if (!buf.appendSlice(",\"windowId\":")) return false;
    if (!appendI64(buf, t.window_id)) return false;
    if (!buf.appendSlice(",\"index\":")) return false;
    if (!appendI64(buf, t.index)) return false;
    if (!buf.appendSlice(",\"url\":")) return false;
    if (!appendJsonStr(buf, sl(t.url))) return false;
    if (!buf.appendSlice(",\"title\":")) return false;
    if (!appendJsonStr(buf, sl(t.title))) return false;
    if (!buf.appendSlice(",\"active\":")) return false;
    if (!buf.appendSlice(if (t.active) "true" else "false")) return false;
    if (!buf.appendSlice(",\"highlighted\":")) return false;
    if (!buf.appendSlice(if (t.highlighted) "true" else "false")) return false;
    if (!buf.appendSlice(",\"pinned\":")) return false;
    if (!buf.appendSlice(if (t.pinned) "true" else "false")) return false;
    if (!buf.appendSlice(",\"audible\":")) return false;
    if (!buf.appendSlice(if (t.audible) "true" else "false")) return false;
    if (!buf.appendSlice(",\"mutedInfo\":{\"muted\":")) return false;
    if (!buf.appendSlice(if (t.muted) "true" else "false")) return false;
    if (!buf.appendSlice("},\"incognito\":")) return false;
    if (!buf.appendSlice(if (t.incognito) "true" else "false")) return false;
    if (!buf.appendSlice(",\"status\":")) return false;
    if (!appendJsonStr(buf, sl(t.status))) return false;
    if (!buf.appendSlice(",\"favIconUrl\":")) return false;
    if (!appendJsonStr(buf, sl(t.fav_icon_url))) return false;
    if (!buf.appendSlice(",\"groupId\":")) return false;
    if (!appendI64(buf, t.group_id)) return false;
    if (t.opener_tab_id >= 0) {
        if (!buf.appendSlice(",\"openerTabId\":")) return false;
        if (!appendI64(buf, t.opener_tab_id)) return false;
    }
    if (!buf.appendSlice(",\"lastAccessed\":")) return false;
    if (!appendI64(buf, t.last_accessed)) return false;
    if (!buf.appendSlice(",\"discarded\":")) return false;
    if (!buf.appendSlice(if (t.discarded) "true" else "false")) return false;
    if (!buf.appendSlice(",\"autoDiscardable\":")) return false;
    if (!buf.appendSlice(if (t.auto_discardable) "true" else "false")) return false;
    return buf.append('}');
}
fn windowJson(ctx: *ExtContext, w: *const Window, populate: bool, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"id\":")) return false;
    if (!appendI64(buf, w.id)) return false;
    if (!buf.appendSlice(",\"focused\":")) return false;
    if (!buf.appendSlice(if (w.focused) "true" else "false")) return false;
    if (!buf.appendSlice(",\"top\":")) return false;
    if (!appendI64(buf, w.top)) return false;
    if (!buf.appendSlice(",\"left\":")) return false;
    if (!appendI64(buf, w.left)) return false;
    if (!buf.appendSlice(",\"width\":")) return false;
    if (!appendI64(buf, w.width)) return false;
    if (!buf.appendSlice(",\"height\":")) return false;
    if (!appendI64(buf, w.height)) return false;
    if (!buf.appendSlice(",\"type\":")) return false;
    if (!appendJsonStr(buf, sl(w.typ))) return false;
    if (!buf.appendSlice(",\"state\":")) return false;
    if (!appendJsonStr(buf, sl(w.state))) return false;
    if (!buf.appendSlice(",\"incognito\":")) return false;
    if (!buf.appendSlice(if (w.incognito) "true" else "false")) return false;
    if (!buf.appendSlice(",\"alwaysOnTop\":")) return false;
    if (!buf.appendSlice(if (w.always_on_top) "true" else "false")) return false;
    if (populate) {
        if (!buf.appendSlice(",\"tabs\":[")) return false;
        var first = true;
        for (ctx.tabs.slice()) |*t| {
            if (t.window_id == w.id) {
                if (!first) {
                    if (!buf.append(',')) return false;
                }
                first = false;
                if (!tabJson(t, buf)) return false;
            }
        }
        if (!buf.append(']')) return false;
    }
    return buf.append('}');
}
fn tabsReindex(ctx: *ExtContext, window_id: c_int) void {
    var next: c_int = 0;
    for (ctx.tabs.slice()) |*t| {
        if (t.window_id == window_id) {
            t.index = next;
            next += 1;
        }
    }
}
fn tabsActivate(ctx: *ExtContext, tab_id: c_int) void {
    var window_id: c_int = -1;
    for (ctx.tabs.slice()) |t| {
        if (t.id == tab_id) window_id = t.window_id;
    }
    if (window_id < 0) return;
    for (ctx.tabs.slice()) |*t| {
        if (t.window_id == window_id) {
            t.active = t.id == tab_id;
            t.highlighted = t.id == tab_id;
            if (t.id == tab_id) t.last_accessed = nowMs();
        }
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"tabId\":")) {
        _ = appendI64(&payload, tab_id);
        _ = payload.appendSlice(",\"windowId\":");
        _ = appendI64(&payload, window_id);
        _ = payload.append('}');
        emitJson(ctx, "tabs.onActivated", &payload);
    }
}
export fn if_ea_windows_create(ctx: ?*ExtContext, url: ?CZ, typ: ?CZ, focused: bool, incognito: bool, top: c_int, left: c_int, width: c_int, height: c_int, out_id: *c_int) callconv(.c) c_int {
    out_id.* = -1;
    const v = ctx orelse return abi.ERR_INVALID;
    if (typ) |t| {
        if (!eqAny(sl(t), &.{ "normal", "popup", "panel", "app", "devtools" })) return failInvalid(v, "Invalid argument: type must be normal, popup, panel, app or devtools");
    }
    if (width < 0 or height < 0 or width > 100000 or height > 100000) return failInvalid(v, "Invalid argument: width and height must be non-negative");
    if (top < -100000 or top > 100000 or left < -100000 or left > 100000) return failInvalid(v, "Invalid argument: window position is out of range");
    if (sl(url).len > 16384) return failInvalid(v, "Invalid argument: url is too long");
    if (v.windows.len >= 1000) return failInvalid(v, "Invalid argument: too many windows");
    if (v.next_window_id >= 2147483647) return failInvalid(v, "Invalid argument: window id space exhausted");
    const win_typ = dupZ(if (typ) |t| sl(t) else "normal") orelse return abi.ERR_OOM;
    const win_state = dupZ("normal") orelse {
        freeZ(win_typ);
        return abi.ERR_OOM;
    };
    const w = Window{
        .id = v.next_window_id,
        .focused = focused,
        .top = top,
        .left = left,
        .width = if (width > 0) width else 1280,
        .height = if (height > 0) height else 800,
        .typ = win_typ,
        .state = win_state,
        .incognito = incognito,
    };
    if (!v.windows.append(w)) {
        freeZ(w.typ);
        freeZ(w.state);
        return abi.ERR_OOM;
    }
    v.next_window_id += 1;
    out_id.* = w.id;
    if (focused) {
        for (v.windows.slice()) |*other| other.focused = other.id == w.id;
        v.focused_window_id = w.id;
        var payload = Bytes{};
        defer payload.deinit();
        if (payload.appendSlice("{\"windowId\":")) {
            _ = appendI64(&payload, w.id);
            _ = payload.append('}');
            emitJson(v, "windows.onFocusChanged", &payload);
        }
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (windowJson(v, &v.windows.slice()[v.windows.len - 1], false, &payload)) emitJson(v, "windows.onCreated", &payload);
    var tab_id: c_int = -1;
    const initial_url: CZ = if (url) |u| u else "about:blank";
    const tab_rc = if_ea_tabs_create(ctx, w.id, initial_url, true, false, -1, &tab_id);
    if (tab_rc != abi.OK) {
        if (windowFind(v, w.id)) |widx| {
            var stored = v.windows.slice()[widx];
            freeWindow(&stored);
            v.windows.removeAt(widx);
        }
        if (v.focused_window_id == w.id) v.focused_window_id = -1;
        out_id.* = -1;
        return tab_rc;
    }
    return abi.OK;
}
export fn if_ea_windows_get(ctx: ?*ExtContext, id: c_int, populate: bool, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = windowFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!windowJson(v, &v.windows.slice()[idx], populate, &buf)) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_windows_get_current(ctx: ?*ExtContext, populate: bool, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (v.focused_window_id < 0) return abi.ERR_NOT_FOUND;
    return if_ea_windows_get(ctx, v.focused_window_id, populate, out);
}
export fn if_ea_windows_get_last_focused(ctx: ?*ExtContext, populate: bool, out: *?Z) callconv(.c) c_int {
    return if_ea_windows_get_current(ctx, populate, out);
}
export fn if_ea_windows_get_all(ctx: ?*ExtContext, populate: bool, window_types_csv: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var types = Vec(Z){};
    defer freeZList(&types);
    if (window_types_csv) |csv| {
        if (!splitCsv(sl(csv), &types)) return abi.ERR_OOM;
    }
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var first = true;
    for (v.windows.slice()) |*w| {
        if (types.len > 0) {
            var hit = false;
            for (types.slice()) |t| {
                if (eq(sl(t), sl(w.typ))) hit = true;
            }
            if (!hit) continue;
        }
        if (!first) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!windowJson(v, w, populate, &buf)) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_windows_update(ctx: ?*ExtContext, id: c_int, focused: c_int, state: ?CZ, top: c_int, left: c_int, width: c_int, height: c_int, draw_attention: bool) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (focused < -1 or focused > 1) return failInvalid(v, "Invalid argument: focused must be true or false");
    if (width > 100000 or height > 100000 or top > 100000 or left > 100000) return failInvalid(v, "Invalid argument: window bounds are out of range");
    const idx = windowFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var w = &v.windows.items.?[idx];
    if (state) |s| {
        if (sl(s).len > 0) {
            if (!eq(sl(s), "normal") and !eq(sl(s), "minimized") and !eq(sl(s), "maximized") and !eq(sl(s), "fullscreen") and !eq(sl(s), "docked")) return abi.ERR_INVALID;
            const ns = dupZ(sl(s)) orelse return abi.ERR_OOM;
            freeZ(w.state);
            w.state = ns;
        }
    }
    if (top >= 0) w.top = top;
    if (left >= 0) w.left = left;
    if (width > 0) w.width = width;
    if (height > 0) w.height = height;
    _ = draw_attention;
    if (focused == 1) {
        for (v.windows.slice()) |*other| other.focused = other.id == id;
        v.focused_window_id = id;
        var payload = Bytes{};
        defer payload.deinit();
        if (payload.appendSlice("{\"windowId\":")) {
            _ = appendI64(&payload, id);
            _ = payload.append('}');
            emitJson(v, "windows.onFocusChanged", &payload);
        }
    } else if (focused == 0) {
        w.focused = false;
        if (v.focused_window_id == id) v.focused_window_id = -1;
        emit(v, "windows.onFocusChanged", "{\"windowId\":-1}");
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"windowId\":")) {
        _ = appendI64(&payload, id);
        _ = payload.appendSlice(",\"bounds\":{\"top\":");
        _ = appendI64(&payload, w.top);
        _ = payload.appendSlice(",\"left\":");
        _ = appendI64(&payload, w.left);
        _ = payload.appendSlice(",\"width\":");
        _ = appendI64(&payload, w.width);
        _ = payload.appendSlice(",\"height\":");
        _ = appendI64(&payload, w.height);
        _ = payload.appendSlice("}}");
        emitJson(v, "windows.onBoundsChanged", &payload);
    }
    return abi.OK;
}
export fn if_ea_windows_remove(ctx: ?*ExtContext, id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = windowFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var first_url: ?Z = null;
    var first_title: ?Z = null;
    defer freeZ(first_url);
    defer freeZ(first_title);
    var tab_count: c_int = 0;
    for (v.tabs.slice()) |t| {
        if (t.window_id == id) {
            tab_count += 1;
            if (first_url == null) {
                first_url = dupZ(sl(t.url));
                first_title = dupZ(sl(t.title));
            }
        }
    }
    var write_tabs: usize = 0;
    for (v.tabs.slice()) |t| {
        if (t.window_id == id) {
            var stored = t;
            freeTab(&stored);
        } else {
            v.tabs.items.?[write_tabs] = t;
            write_tabs += 1;
        }
    }
    v.tabs.len = write_tabs;
    var write_groups: usize = 0;
    for (v.groups.slice()) |g| {
        if (g.window_id == id) {
            var stored = g;
            freeGroup(&stored);
        } else {
            v.groups.items.?[write_groups] = g;
            write_groups += 1;
        }
    }
    v.groups.len = write_groups;
    var w = v.windows.slice()[idx];
    freeWindow(&w);
    v.windows.removeAt(idx);
    if (v.focused_window_id == id) v.focused_window_id = -1;
    sessionsRecord(v, true, sl(first_url), sl(first_title), id, tab_count);
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"windowId\":")) {
        _ = appendI64(&payload, id);
        _ = payload.append('}');
        emitJson(v, "windows.onRemoved", &payload);
    }
    return abi.OK;
}
export fn if_ea_tabs_create(ctx: ?*ExtContext, window_id_in: c_int, url: ?CZ, active: bool, pinned: bool, opener_tab_id: c_int, out_id: *c_int) callconv(.c) c_int {
    out_id.* = -1;
    const v = ctx orelse return abi.ERR_INVALID;
    var window_id = window_id_in;
    if (window_id < 0) window_id = v.focused_window_id;
    if (window_id < 0) {
        var new_window: c_int = -1;
        const rc = if_ea_windows_create(ctx, url, "normal", true, false, 0, 0, 0, 0, &new_window);
        if (rc != abi.OK) return rc;
        for (v.tabs.slice()) |t| {
            if (t.window_id == new_window) out_id.* = t.id;
        }
        return abi.OK;
    }
    const widx = windowFind(v, window_id) orelse return abi.ERR_NOT_FOUND;
    if (sl(url).len > 16384) return failInvalid(v, "Invalid argument: url is too long");
    if (v.tabs.len >= 10000) return failInvalid(v, "Invalid argument: too many tabs");
    if (v.next_tab_id >= 2147483647) return failInvalid(v, "Invalid argument: tab id space exhausted");
    if (opener_tab_id < -1 or (opener_tab_id >= 0 and tabFind(v, opener_tab_id) == null)) return failInvalid(v, "Invalid argument: openerTabId does not exist");
    var count: c_int = 0;
    for (v.tabs.slice()) |t| {
        if (t.window_id == window_id) count += 1;
    }
    const tab_url = dupZ(if (url) |u| sl(u) else "about:blank") orelse return abi.ERR_OOM;
    const tab_title = dupZ("") orelse {
        freeZ(tab_url);
        return abi.ERR_OOM;
    };
    const tab_status = dupZ("complete") orelse {
        freeZ(tab_url);
        freeZ(tab_title);
        return abi.ERR_OOM;
    };
    const tab_fav = dupZ("") orelse {
        freeZ(tab_url);
        freeZ(tab_title);
        freeZ(tab_status);
        return abi.ERR_OOM;
    };
    var tab = Tab{
        .id = v.next_tab_id,
        .window_id = window_id,
        .index = count,
        .url = tab_url,
        .title = tab_title,
        .active = false,
        .highlighted = false,
        .pinned = pinned,
        .incognito = v.windows.slice()[widx].incognito,
        .status = tab_status,
        .fav_icon_url = tab_fav,
        .group_id = -1,
        .opener_tab_id = opener_tab_id,
        .last_accessed = nowMs(),
        .discarded = false,
        .auto_discardable = true,
    };
    if (!v.tabs.append(tab)) {
        freeTab(&tab);
        return abi.ERR_OOM;
    }
    v.next_tab_id += 1;
    out_id.* = tab.id;
    var payload = Bytes{};
    defer payload.deinit();
    if (tabJson(&v.tabs.slice()[v.tabs.len - 1], &payload)) emitJson(v, "tabs.onCreated", &payload);
    if (active or count == 0) tabsActivate(v, tab.id);
    _ = if_ea_history_add_url(ctx, tab.url, "", 0, false);
    return abi.OK;
}
export fn if_ea_tabs_get(ctx: ?*ExtContext, id: c_int, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = tabFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!tabJson(&v.tabs.slice()[idx], &buf)) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_tabs_get_current(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    for (v.tabs.slice()) |*t| {
        if (t.active and t.window_id == v.focused_window_id) {
            var buf = Bytes{};
            defer buf.deinit();
            if (!tabJson(t, &buf)) return abi.ERR_OOM;
            out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_ea_tabs_query(ctx: ?*ExtContext, active: c_int, pinned: c_int, highlighted: c_int, window_id: c_int, current_window: bool, url_pattern: ?CZ, title_pattern: ?CZ, status: ?CZ, group_id: c_int, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (active < -1 or active > 1 or pinned < -1 or pinned > 1 or highlighted < -1 or highlighted > 1) return failInvalid(v, "Invalid argument: boolean query fields must be true or false");
    if (status) |st| {
        if (!eqAny(sl(st), &.{ "", "unloaded", "loading", "complete" })) return failInvalid(v, "Invalid argument: status must be unloaded, loading or complete");
    }
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var first = true;
    for (v.tabs.slice()) |*t| {
        if (active == 1 and !t.active) continue;
        if (active == 0 and t.active) continue;
        if (pinned == 1 and !t.pinned) continue;
        if (pinned == 0 and t.pinned) continue;
        if (highlighted == 1 and !t.highlighted) continue;
        if (highlighted == 0 and t.highlighted) continue;
        if (window_id >= 0 and t.window_id != window_id) continue;
        if (current_window and t.window_id != v.focused_window_id) continue;
        if (group_id != -2 and t.group_id != group_id) continue;
        if (status) |s| {
            if (sl(s).len > 0 and !eq(sl(t.status), sl(s))) continue;
        }
        if (url_pattern) |p| {
            if (sl(p).len > 0) {
                var patterns = Vec(Z){};
                defer freeZList(&patterns);
                if (!splitCsv(sl(p), &patterns)) return abi.ERR_OOM;
                var hit = false;
                for (patterns.slice()) |pattern| {
                    if (matchPattern(sl(pattern), sl(t.url)) or containsCi(sl(t.url), sl(pattern))) hit = true;
                }
                if (!hit) continue;
            }
        }
        if (title_pattern) |p| {
            if (sl(p).len > 0 and !globMatch(sl(p), sl(t.title)) and !containsCi(sl(t.title), sl(p))) continue;
        }
        if (!first) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!tabJson(t, &buf)) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_tabs_update(ctx: ?*ExtContext, id: c_int, url: ?CZ, title: ?CZ, active: c_int, pinned: c_int, muted: c_int, highlighted: c_int, auto_discardable: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(url).len > 16384 or sl(title).len > 8192) return failInvalid(v, "Invalid argument: url or title is too long");
    if (active < -1 or active > 1 or pinned < -1 or pinned > 1 or muted < -1 or muted > 1 or highlighted < -1 or highlighted > 1 or auto_discardable < -1 or auto_discardable > 1) return failInvalid(v, "Invalid argument: boolean tab fields must be true or false");
    const idx = tabFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var t = &v.tabs.items.?[idx];
    var changed = Bytes{};
    defer changed.deinit();
    if (!changed.append('{')) return abi.ERR_OOM;
    var first = true;
    if (url) |u| {
        if (sl(u).len > 0) {
            const nu = dupZ(sl(u)) orelse return abi.ERR_OOM;
            const ns = dupZ("loading") orelse {
                freeZ(nu);
                return abi.ERR_OOM;
            };
            freeZ(t.url);
            t.url = nu;
            freeZ(t.status);
            t.status = ns;
            t.discarded = false;
            if (!first) {
                if (!changed.append(',')) return abi.ERR_OOM;
            }
            first = false;
            if (!changed.appendSlice("\"url\":")) return abi.ERR_OOM;
            if (!appendJsonStr(&changed, sl(u))) return abi.ERR_OOM;
            if (!changed.appendSlice(",\"status\":\"loading\"")) return abi.ERR_OOM;
            _ = if_ea_history_add_url(ctx, u, t.title, 0, false);
            t = &v.tabs.items.?[tabFind(v, id).?];
        }
    }
    if (title) |given| {
        const nt = dupZ(sl(given)) orelse return abi.ERR_OOM;
        freeZ(t.title);
        t.title = nt;
        if (!first) {
            if (!changed.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!changed.appendSlice("\"title\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&changed, sl(given))) return abi.ERR_OOM;
    }
    if (pinned == 0 or pinned == 1) {
        t.pinned = pinned == 1;
        if (!first) {
            if (!changed.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!changed.appendSlice("\"pinned\":")) return abi.ERR_OOM;
        if (!changed.appendSlice(if (t.pinned) "true" else "false")) return abi.ERR_OOM;
    }
    if (muted == 0 or muted == 1) {
        t.muted = muted == 1;
        if (!first) {
            if (!changed.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!changed.appendSlice("\"mutedInfo\":{\"muted\":")) return abi.ERR_OOM;
        if (!changed.appendSlice(if (t.muted) "true" else "false")) return abi.ERR_OOM;
        if (!changed.append('}')) return abi.ERR_OOM;
    }
    if (highlighted == 0 or highlighted == 1) t.highlighted = highlighted == 1;
    if (auto_discardable == 0 or auto_discardable == 1) t.auto_discardable = auto_discardable == 1;
    if (!changed.append('}')) return abi.ERR_OOM;
    if (!first) {
        var payload = Bytes{};
        defer payload.deinit();
        if (payload.appendSlice("{\"tabId\":")) {
            _ = appendI64(&payload, id);
            _ = payload.appendSlice(",\"changeInfo\":");
            _ = payload.appendSlice(changed.slice());
            _ = payload.appendSlice(",\"tab\":");
            _ = tabJson(t, &payload);
            _ = payload.append('}');
            emitJson(v, "tabs.onUpdated", &payload);
        }
    }
    if (active == 1) tabsActivate(v, id);
    return abi.OK;
}
export fn if_ea_tabs_set_status(ctx: ?*ExtContext, id: c_int, status: ?CZ, fav_icon_url: ?CZ, audible: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (status) |st| {
        if (!eqAny(sl(st), &.{ "unloaded", "loading", "complete" })) return failInvalid(v, "Invalid argument: status must be unloaded, loading or complete");
    }
    if (audible < -1 or audible > 1) return failInvalid(v, "Invalid argument: audible must be true or false");
    if (sl(fav_icon_url).len > 16384) return failInvalid(v, "Invalid argument: favIconUrl is too long");
    const idx = tabFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var t = &v.tabs.items.?[idx];
    var new_status: ?Z = null;
    var new_fav: ?Z = null;
    defer freeZ(new_status);
    defer freeZ(new_fav);
    if (status) |s| new_status = dupZ(sl(s)) orelse return abi.ERR_OOM;
    if (fav_icon_url) |f| new_fav = dupZ(sl(f)) orelse return abi.ERR_OOM;
    if (new_status) |ns| {
        freeZ(t.status);
        t.status = ns;
        new_status = null;
    }
    if (new_fav) |nf| {
        freeZ(t.fav_icon_url);
        t.fav_icon_url = nf;
        new_fav = null;
    }
    if (audible == 0 or audible == 1) t.audible = audible == 1;
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"tabId\":")) {
        _ = appendI64(&payload, id);
        _ = payload.appendSlice(",\"changeInfo\":{\"status\":");
        _ = appendJsonStr(&payload, sl(t.status));
        _ = payload.appendSlice("},\"tab\":");
        _ = tabJson(t, &payload);
        _ = payload.append('}');
        emitJson(v, "tabs.onUpdated", &payload);
    }
    return abi.OK;
}
export fn if_ea_tabs_move(ctx: ?*ExtContext, id: c_int, window_id_in: c_int, index: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = tabFind(v, id) orelse return abi.ERR_NOT_FOUND;
    const from_window = v.tabs.slice()[idx].window_id;
    const from_index = v.tabs.slice()[idx].index;
    var to_window = window_id_in;
    if (to_window < 0) to_window = from_window;
    if (windowFind(v, to_window) == null) return abi.ERR_NOT_FOUND;
    var tab = v.tabs.slice()[idx];
    v.tabs.removeAt(idx);
    tab.window_id = to_window;
    if (index >= 0) {
        var seen: c_int = 0;
        var insert_pos = v.tabs.len;
        for (v.tabs.slice(), 0..) |t, i| {
            if (t.window_id == to_window) {
                if (seen == index) {
                    insert_pos = i;
                    break;
                }
                seen += 1;
            }
        }
        if (!v.tabs.insertAt(insert_pos, tab)) return abi.ERR_OOM;
    } else {
        if (!v.tabs.append(tab)) return abi.ERR_OOM;
    }
    tabsReindex(v, from_window);
    tabsReindex(v, to_window);
    if (from_window != to_window) {
        var detach = Bytes{};
        defer detach.deinit();
        if (detach.appendSlice("{\"tabId\":")) {
            _ = appendI64(&detach, id);
            _ = detach.appendSlice(",\"oldWindowId\":");
            _ = appendI64(&detach, from_window);
            _ = detach.appendSlice(",\"oldPosition\":");
            _ = appendI64(&detach, from_index);
            _ = detach.append('}');
            emitJson(v, "tabs.onDetached", &detach);
        }
        var attach = Bytes{};
        defer attach.deinit();
        if (attach.appendSlice("{\"tabId\":")) {
            _ = appendI64(&attach, id);
            _ = attach.appendSlice(",\"newWindowId\":");
            _ = appendI64(&attach, to_window);
            _ = attach.appendSlice(",\"newPosition\":");
            _ = appendI64(&attach, index);
            _ = attach.append('}');
            emitJson(v, "tabs.onAttached", &attach);
        }
    } else {
        var payload = Bytes{};
        defer payload.deinit();
        if (payload.appendSlice("{\"tabId\":")) {
            _ = appendI64(&payload, id);
            _ = payload.appendSlice(",\"moveInfo\":{\"windowId\":");
            _ = appendI64(&payload, to_window);
            _ = payload.appendSlice(",\"fromIndex\":");
            _ = appendI64(&payload, from_index);
            _ = payload.appendSlice(",\"toIndex\":");
            _ = appendI64(&payload, index);
            _ = payload.appendSlice("}}");
            emitJson(v, "tabs.onMoved", &payload);
        }
    }
    return abi.OK;
}
export fn if_ea_tabs_remove(ctx: ?*ExtContext, id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = tabFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var tab = v.tabs.slice()[idx];
    const window_id = tab.window_id;
    const was_active = tab.active;
    sessionsRecord(v, false, sl(tab.url), sl(tab.title), window_id, 1);
    freeTab(&tab);
    v.tabs.removeAt(idx);
    tabsReindex(v, window_id);
    var remaining: usize = 0;
    var next_active: c_int = -1;
    for (v.tabs.slice()) |t| {
        if (t.window_id == window_id) {
            remaining += 1;
            if (next_active < 0) next_active = t.id;
        }
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"tabId\":")) {
        _ = appendI64(&payload, id);
        _ = payload.appendSlice(",\"removeInfo\":{\"windowId\":");
        _ = appendI64(&payload, window_id);
        _ = payload.appendSlice(",\"isWindowClosing\":");
        _ = payload.appendSlice(if (remaining == 0) "true" else "false");
        _ = payload.appendSlice("}}");
        emitJson(v, "tabs.onRemoved", &payload);
    }
    if (was_active and next_active >= 0) tabsActivate(v, next_active);
    if (remaining == 0) {
        if (windowFind(v, window_id)) |widx| {
            var w = v.windows.slice()[widx];
            freeWindow(&w);
            v.windows.removeAt(widx);
            if (v.focused_window_id == window_id) v.focused_window_id = -1;
            var wpayload = Bytes{};
            defer wpayload.deinit();
            if (wpayload.appendSlice("{\"windowId\":")) {
                _ = appendI64(&wpayload, window_id);
                _ = wpayload.append('}');
                emitJson(v, "windows.onRemoved", &wpayload);
            }
        }
    }
    return abi.OK;
}
export fn if_ea_tabs_duplicate(ctx: ?*ExtContext, id: c_int, out_id: *c_int) callconv(.c) c_int {
    out_id.* = -1;
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = tabFind(v, id) orelse return abi.ERR_NOT_FOUND;
    const src = v.tabs.slice()[idx];
    const url = dupZ(sl(src.url)) orelse return abi.ERR_OOM;
    defer freeZ(url);
    const title = dupZ(sl(src.title)) orelse return abi.ERR_OOM;
    defer freeZ(title);
    const rc = if_ea_tabs_create(ctx, src.window_id, url, false, src.pinned, id, out_id);
    if (rc != abi.OK) return rc;
    return if_ea_tabs_update(ctx, out_id.*, null, title, -1, -1, if (src.muted) 1 else 0, -1, -1);
}
export fn if_ea_tabs_highlight(ctx: ?*ExtContext, window_id: c_int, tab_ids_csv: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (windowFind(v, window_id) == null) return abi.ERR_NOT_FOUND;
    var parsed_ids = Vec(c_int){};
    defer parsed_ids.deinit();
    if (!parseIdList(sl(tab_ids_csv), &parsed_ids)) return failInvalid(v, "Invalid argument: tabIds must be integers");
    if (parsed_ids.len == 0 or parsed_ids.len > 10000) return failInvalid(v, "Invalid argument: tabIds is empty or too large");
    for (parsed_ids.slice()) |id| {
        const idx = tabFind(v, id) orelse return abi.ERR_NOT_FOUND;
        if (v.tabs.slice()[idx].window_id != window_id) return failInvalid(v, "Invalid argument: tab is not in the given window");
    }
    for (v.tabs.slice()) |*t| {
        if (t.window_id == window_id) t.highlighted = false;
    }
    var first_id: c_int = -1;
    for (parsed_ids.slice()) |id| {
        if (tabFind(v, id)) |idx| {
            v.tabs.items.?[idx].highlighted = true;
            if (first_id < 0) first_id = id;
        }
    }
    if (first_id >= 0) tabsActivate(v, first_id);
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"windowId\":")) {
        _ = appendI64(&payload, window_id);
        _ = payload.appendSlice(",\"tabIds\":[");
        for (parsed_ids.slice(), 0..) |tab_id_value, i| {
            if (i > 0) _ = payload.append(',');
            _ = appendI64(&payload, tab_id_value);
        }
        _ = payload.appendSlice("]}");
        emitJson(v, "tabs.onHighlighted", &payload);
    }
    return abi.OK;
}
export fn if_ea_tabs_reload(ctx: ?*ExtContext, id: c_int, bypass_cache: bool) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = tabFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var t = &v.tabs.items.?[idx];
    const ns = dupZ("loading") orelse return abi.ERR_OOM;
    freeZ(t.status);
    t.status = ns;
    t.discarded = false;
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"tabId\":")) {
        _ = appendI64(&payload, id);
        _ = payload.appendSlice(",\"bypassCache\":");
        _ = payload.appendSlice(if (bypass_cache) "true" else "false");
        _ = payload.append('}');
        emitJson(v, "tabs.onReload", &payload);
    }
    return abi.OK;
}
export fn if_ea_tabs_discard(ctx: ?*ExtContext, id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = tabFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var t = &v.tabs.items.?[idx];
    if (!t.auto_discardable) return abi.ERR_INVALID;
    const ns = dupZ("unloaded") orelse return abi.ERR_OOM;
    t.discarded = true;
    freeZ(t.status);
    t.status = ns;
    return abi.OK;
}
export fn if_ea_tabs_go_back(ctx: ?*ExtContext, id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (tabFind(v, id) == null) return abi.ERR_NOT_FOUND;
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"tabId\":")) {
        _ = appendI64(&payload, id);
        _ = payload.appendSlice(",\"direction\":\"back\"}");
        emitJson(v, "tabs.onNavigation", &payload);
    }
    return abi.OK;
}
export fn if_ea_tabs_go_forward(ctx: ?*ExtContext, id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (tabFind(v, id) == null) return abi.ERR_NOT_FOUND;
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"tabId\":")) {
        _ = appendI64(&payload, id);
        _ = payload.appendSlice(",\"direction\":\"forward\"}");
        emitJson(v, "tabs.onNavigation", &payload);
    }
    return abi.OK;
}
export fn if_ea_tabs_send_message(ctx: ?*ExtContext, id: c_int, message_json: ?CZ, out_response: *?Z) callconv(.c) c_int {
    if (ctx) |v| {
        if (message_json) |mj| {
            if (sl(mj).len > 0 and !validJson(sl(mj))) return failInvalid(v, "Invalid argument: message must be JSON-serializable");
        }
    }
    const v = ctx orelse return abi.ERR_INVALID;
    if (tabFind(v, id) == null) return abi.ERR_NOT_FOUND;
    var sender = Bytes{};
    defer sender.deinit();
    if (!sender.appendSlice("{\"tab\":{\"id\":")) return abi.ERR_OOM;
    if (!appendI64(&sender, id)) return abi.ERR_OOM;
    if (!sender.appendSlice("},\"id\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&sender, sl(v.id))) return abi.ERR_OOM;
    if (!sender.append('}')) return abi.ERR_OOM;
    const sender_z = bytesToZ(&sender) orelse return abi.ERR_OOM;
    defer freeZ(sender_z);
    return if_ea_runtime_send_message(ctx, message_json, sender_z, out_response);
}
export fn if_ea_sessions_restore(ctx: ?*ExtContext, session_id: ?CZ, out_tab_id: *c_int, out_window_id: *c_int) callconv(.c) c_int {
    out_tab_id.* = -1;
    out_window_id.* = -1;
    const v = ctx orelse return abi.ERR_INVALID;
    var idx: ?usize = null;
    if (session_id) |sid| {
        if (sl(sid).len > 0) {
            for (v.closed_sessions.slice(), 0..) |s, i| {
                if (eq(sl(s.session_id), sl(sid))) idx = i;
            }
        }
    }
    const explicit_id = session_id != null and sl(session_id).len > 0;
    if (idx == null and !explicit_id and v.closed_sessions.len > 0) idx = 0;
    const found = idx orelse return abi.ERR_NOT_FOUND;
    const entry = v.closed_sessions.slice()[found];
    const url = dupZ(sl(entry.url)) orelse return abi.ERR_OOM;
    defer freeZ(url);
    const is_window = entry.is_window;
    if (is_window) {
        var window_id: c_int = -1;
        const rc = if_ea_windows_create(ctx, url, "normal", true, false, 0, 0, 0, 0, &window_id);
        if (rc != abi.OK) return rc;
        out_window_id.* = window_id;
        for (v.tabs.slice()) |t| {
            if (t.window_id == window_id) out_tab_id.* = t.id;
        }
    } else {
        var tab_id: c_int = -1;
        const rc = if_ea_tabs_create(ctx, -1, url, true, false, -1, &tab_id);
        if (rc != abi.OK) return rc;
        out_tab_id.* = tab_id;
        if (tabFind(v, tab_id)) |tidx| out_window_id.* = v.tabs.slice()[tidx].window_id;
    }
    if (session_id != null and sl(session_id).len > 0) {
        for (v.closed_sessions.slice(), 0..) |s, i| {
            if (eq(sl(s.session_id), sl(session_id))) {
                const stored = v.closed_sessions.slice()[i];
                freeZ(stored.session_id);
                freeZ(stored.url);
                freeZ(stored.title);
                v.closed_sessions.removeAt(i);
                break;
            }
        }
    } else if (v.closed_sessions.len > 0) {
        const stored = v.closed_sessions.slice()[0];
        freeZ(stored.session_id);
        freeZ(stored.url);
        freeZ(stored.title);
        v.closed_sessions.removeAt(0);
    }
    emit(v, "sessions.onChanged", "{}");
    return abi.OK;
}

fn groupFind(ctx: *ExtContext, id: c_int) ?usize {
    for (ctx.groups.slice(), 0..) |g, i| {
        if (g.id == id) return i;
    }
    return null;
}
fn groupJson(g: *const TabGroup, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"id\":")) return false;
    if (!appendI64(buf, g.id)) return false;
    if (!buf.appendSlice(",\"windowId\":")) return false;
    if (!appendI64(buf, g.window_id)) return false;
    if (!buf.appendSlice(",\"title\":")) return false;
    if (!appendJsonStr(buf, sl(g.title))) return false;
    if (!buf.appendSlice(",\"color\":")) return false;
    if (!appendJsonStr(buf, sl(g.color))) return false;
    if (!buf.appendSlice(",\"collapsed\":")) return false;
    if (!buf.appendSlice(if (g.collapsed) "true" else "false")) return false;
    return buf.append('}');
}
fn parseIdList(csv: []const u8, out: *Vec(c_int)) bool {
    var parts = Vec(Z){};
    defer freeZList(&parts);
    if (!splitCsv(csv, &parts)) return false;
    for (parts.slice()) |part| {
        const text = sl(part);
        if (text.len == 0 or text.len > 11) return false;
        var pos: usize = 0;
        var neg = false;
        if (text[0] == '-') {
            neg = true;
            pos = 1;
        }
        if (pos >= text.len) return false;
        var id: i64 = 0;
        while (pos < text.len) : (pos += 1) {
            const ch = text[pos];
            if (ch < '0' or ch > '9') return false;
            id = id * 10 + (ch - '0');
            if (id > 2147483648) return false;
        }
        const signed: i64 = if (neg) -id else id;
        if (signed > 2147483647 or signed < -2147483648) return false;
        if (!out.append(@intCast(signed))) return false;
    }
    return true;
}
export fn if_ea_tabs_group(ctx: ?*ExtContext, tab_ids_csv: ?CZ, group_id_in: c_int, window_id_in: c_int, out_group_id: *c_int) callconv(.c) c_int {
    out_group_id.* = -1;
    const v = ctx orelse return abi.ERR_INVALID;
    var ids = Vec(c_int){};
    defer ids.deinit();
    if (!parseIdList(sl(tab_ids_csv), &ids)) return failInvalid(v, "Invalid argument: tabIds must be integers");
    if (ids.len == 0 or ids.len > 10000) return failInvalid(v, "Invalid argument: tabIds is empty or too large");
    var window_id = window_id_in;
    for (ids.slice()) |id| {
        const idx = tabFind(v, id) orelse return abi.ERR_NOT_FOUND;
        if (window_id < 0) window_id = v.tabs.slice()[idx].window_id;
        if (v.tabs.slice()[idx].window_id != window_id) return abi.ERR_INVALID;
    }
    var group_id = group_id_in;
    if (group_id >= 0) {
        const gidx = groupFind(v, group_id) orelse return abi.ERR_NOT_FOUND;
        if (v.groups.slice()[gidx].window_id != window_id) return failInvalid(v, "Invalid argument: group is not in the given window");
    } else {
        if (v.groups.len >= 1000) return failInvalid(v, "Invalid argument: too many tab groups");
        if (v.next_group_id >= 2147483647) return failInvalid(v, "Invalid argument: group id space exhausted");
        group_id = v.next_group_id;
        const group_title = dupZ("") orelse return abi.ERR_OOM;
        const group_color = dupZ("grey") orelse {
            freeZ(group_title);
            return abi.ERR_OOM;
        };
        var group = TabGroup{
            .id = group_id,
            .window_id = window_id,
            .title = group_title,
            .color = group_color,
        };
        if (!v.groups.append(group)) {
            freeGroup(&group);
            return abi.ERR_OOM;
        }
        v.next_group_id += 1;
        var payload = Bytes{};
        defer payload.deinit();
        if (groupJson(&v.groups.slice()[v.groups.len - 1], &payload)) emitJson(v, "tabGroups.onCreated", &payload);
    }
    for (ids.slice()) |id| {
        const idx = tabFind(v, id).?;
        v.tabs.items.?[idx].group_id = group_id;
    }
    out_group_id.* = group_id;
    return abi.OK;
}
export fn if_ea_tabs_ungroup(ctx: ?*ExtContext, tab_ids_csv: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    var ids = Vec(c_int){};
    defer ids.deinit();
    if (!parseIdList(sl(tab_ids_csv), &ids)) return failInvalid(v, "Invalid argument: tabIds must be integers");
    if (ids.len > 10000) return failInvalid(v, "Invalid argument: tabIds is too large");
    for (ids.slice()) |id| {
        if (tabFind(v, id) == null) return abi.ERR_NOT_FOUND;
    }
    for (ids.slice()) |id| {
        const idx = tabFind(v, id).?;
        v.tabs.items.?[idx].group_id = -1;
    }
    var write_groups: usize = 0;
    for (v.groups.slice()) |g| {
        var used = false;
        for (v.tabs.slice()) |t| {
            if (t.group_id == g.id) used = true;
        }
        if (!used) {
            var stored = g;
            var payload = Bytes{};
            defer payload.deinit();
            if (groupJson(&stored, &payload)) emitJson(v, "tabGroups.onRemoved", &payload);
            freeGroup(&stored);
        } else {
            v.groups.items.?[write_groups] = g;
            write_groups += 1;
        }
    }
    v.groups.len = write_groups;
    return abi.OK;
}
export fn if_ea_tab_groups_get(ctx: ?*ExtContext, id: c_int, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = groupFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!groupJson(&v.groups.slice()[idx], &buf)) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_tab_groups_query(ctx: ?*ExtContext, window_id: c_int, title: ?CZ, color: ?CZ, collapsed: c_int, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (color) |col| {
        if (!eqAny(sl(col), &.{ "", "grey", "blue", "red", "yellow", "green", "pink", "purple", "cyan", "orange" })) return failInvalid(v, "Invalid argument: unknown color");
    }
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var first = true;
    for (v.groups.slice()) |*g| {
        if (window_id >= 0 and g.window_id != window_id) continue;
        if (title) |t| {
            if (sl(t).len > 0 and !eq(sl(g.title), sl(t))) continue;
        }
        if (color) |col| {
            if (sl(col).len > 0 and !eq(sl(g.color), sl(col))) continue;
        }
        if (collapsed == 1 and !g.collapsed) continue;
        if (collapsed == 0 and g.collapsed) continue;
        if (!first) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!groupJson(g, &buf)) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_tab_groups_update(ctx: ?*ExtContext, id: c_int, title: ?CZ, color: ?CZ, collapsed: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(title).len > 8192) return failInvalid(v, "Invalid argument: group title is too long");
    if (collapsed < -1 or collapsed > 1) return failInvalid(v, "Invalid argument: collapsed must be true or false");
    if (color) |col| {
        if (!eqAny(sl(col), &.{ "grey", "blue", "red", "yellow", "green", "pink", "purple", "cyan", "orange" })) return failInvalid(v, "Invalid argument: unknown color");
    }
    const idx = groupFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var g = &v.groups.items.?[idx];
    var new_title: ?Z = null;
    var new_color: ?Z = null;
    defer freeZ(new_title);
    defer freeZ(new_color);
    if (title) |t| new_title = dupZ(sl(t)) orelse return abi.ERR_OOM;
    if (color) |col| new_color = dupZ(sl(col)) orelse return abi.ERR_OOM;
    if (new_title) |nt| {
        freeZ(g.title);
        g.title = nt;
        new_title = null;
    }
    if (new_color) |nc| {
        freeZ(g.color);
        g.color = nc;
        new_color = null;
    }
    if (collapsed == 0) g.collapsed = false;
    if (collapsed == 1) g.collapsed = true;
    var payload = Bytes{};
    defer payload.deinit();
    if (groupJson(g, &payload)) emitJson(v, "tabGroups.onUpdated", &payload);
    return abi.OK;
}
export fn if_ea_tab_groups_move(ctx: ?*ExtContext, id: c_int, window_id: c_int, index: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = groupFind(v, id) orelse return abi.ERR_NOT_FOUND;
    var target_window = window_id;
    if (target_window < 0) target_window = v.groups.slice()[idx].window_id;
    if (windowFind(v, target_window) == null) return abi.ERR_NOT_FOUND;
    if (index < -1) return failInvalid(v, "Invalid argument: index must be non-negative");
    const source_window = v.groups.slice()[idx].window_id;
    v.groups.items.?[idx].window_id = target_window;
    for (v.tabs.slice()) |*t| {
        if (t.group_id == id) t.window_id = target_window;
    }
    tabsReindex(v, source_window);
    tabsReindex(v, target_window);
    var payload = Bytes{};
    defer payload.deinit();
    if (groupJson(&v.groups.slice()[idx], &payload)) emitJson(v, "tabGroups.onMoved", &payload);
    return abi.OK;
}

fn actionFind(ctx: *ExtContext, tab_id: c_int, create: bool) ?*ActionState {
    if (tab_id < -1) return null;
    for (ctx.actions.slice()) |*a| {
        if (a.tab_id == tab_id) return a;
    }
    if (!create) return null;
    if (ctx.actions.len >= 10001) return null;
    const badge_text = dupZ("") orelse return null;
    const badge_color = dupZ("") orelse {
        freeZ(badge_text);
        return null;
    };
    const action_title = dupZ(sl(ctx.name)) orelse {
        freeZ(badge_text);
        freeZ(badge_color);
        return null;
    };
    const action_icon = dupZ("") orelse {
        freeZ(badge_text);
        freeZ(badge_color);
        freeZ(action_title);
        return null;
    };
    const action_popup = dupZ("") orelse {
        freeZ(badge_text);
        freeZ(badge_color);
        freeZ(action_title);
        freeZ(action_icon);
        return null;
    };
    var state = ActionState{
        .tab_id = tab_id,
        .badge_text = badge_text,
        .badge_color = badge_color,
        .title = action_title,
        .icon = action_icon,
        .popup = action_popup,
        .enabled = true,
    };
    if (!ctx.actions.append(state)) {
        freeAction(&state);
        return null;
    }
    return &ctx.actions.items.?[ctx.actions.len - 1];
}
fn actionEffective(ctx: *ExtContext, tab_id: c_int) ?*ActionState {
    if (tab_id >= 0) {
        if (actionFind(ctx, tab_id, false)) |a| return a;
    }
    return actionFind(ctx, -1, true);
}

fn actionField(ctx: *ExtContext, tab_id: c_int, field: c_int) []const u8 {
    if (tab_id >= 0) {
        if (actionFind(ctx, tab_id, false)) |a| {
            const value: []const u8 = switch (field) {
                0 => sl(a.badge_text),
                1 => sl(a.badge_color),
                2 => sl(a.title),
                3 => sl(a.icon),
                else => sl(a.popup),
            };
            if (value.len > 0) return value;
        }
    }
    const global = actionFind(ctx, -1, false) orelse return if (field == 2) sl(ctx.name) else "";
    return switch (field) {
        0 => sl(global.badge_text),
        1 => sl(global.badge_color),
        2 => sl(global.title),
        3 => sl(global.icon),
        else => sl(global.popup),
    };
}
export fn if_ea_action_set_badge_text(ctx: ?*ExtContext, tab_id: c_int, text: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (tab_id < -1 or sl(text).len > 1024) return failInvalid(v, "Invalid argument: tabId or action value is invalid");
    const a = actionFind(v, tab_id, true) orelse return abi.ERR_OOM;
    const nt = dupZ(sl(text)) orelse return abi.ERR_OOM;
    freeZ(a.badge_text);
    a.badge_text = nt;
    return abi.OK;
}
export fn if_ea_action_get_badge_text(ctx: ?*ExtContext, tab_id: c_int, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return setOutZ(out, actionField(v, tab_id, 0));
}
export fn if_ea_action_set_badge_background_color(ctx: ?*ExtContext, tab_id: c_int, color: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (tab_id < -1 or sl(color).len > 256) return failInvalid(v, "Invalid argument: tabId or action value is invalid");
    const a = actionFind(v, tab_id, true) orelse return abi.ERR_OOM;
    const nc = dupZ(sl(color)) orelse return abi.ERR_OOM;
    freeZ(a.badge_color);
    a.badge_color = nc;
    return abi.OK;
}
export fn if_ea_action_get_badge_background_color(ctx: ?*ExtContext, tab_id: c_int, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return setOutZ(out, actionField(v, tab_id, 1));
}
export fn if_ea_action_set_title(ctx: ?*ExtContext, tab_id: c_int, title: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (tab_id < -1 or sl(title).len > 8192) return failInvalid(v, "Invalid argument: tabId or action value is invalid");
    const a = actionFind(v, tab_id, true) orelse return abi.ERR_OOM;
    const nt = dupZ(sl(title)) orelse return abi.ERR_OOM;
    freeZ(a.title);
    a.title = nt;
    return abi.OK;
}
export fn if_ea_action_get_title(ctx: ?*ExtContext, tab_id: c_int, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return setOutZ(out, actionField(v, tab_id, 2));
}
export fn if_ea_action_set_icon(ctx: ?*ExtContext, tab_id: c_int, icon: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (tab_id < -1 or sl(icon).len > 16384) return failInvalid(v, "Invalid argument: tabId or action value is invalid");
    const a = actionFind(v, tab_id, true) orelse return abi.ERR_OOM;
    const ni = dupZ(sl(icon)) orelse return abi.ERR_OOM;
    freeZ(a.icon);
    a.icon = ni;
    return abi.OK;
}
export fn if_ea_action_get_icon(ctx: ?*ExtContext, tab_id: c_int, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return setOutZ(out, actionField(v, tab_id, 3));
}
export fn if_ea_action_set_popup(ctx: ?*ExtContext, tab_id: c_int, popup: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (tab_id < -1 or sl(popup).len > 16384) return failInvalid(v, "Invalid argument: tabId or action value is invalid");
    const a = actionFind(v, tab_id, true) orelse return abi.ERR_OOM;
    const np = dupZ(sl(popup)) orelse return abi.ERR_OOM;
    freeZ(a.popup);
    a.popup = np;
    return abi.OK;
}
export fn if_ea_action_get_popup(ctx: ?*ExtContext, tab_id: c_int, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return setOutZ(out, actionField(v, tab_id, 4));
}
export fn if_ea_action_enable(ctx: ?*ExtContext, tab_id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (tab_id < -1) return failInvalid(v, "Invalid argument: tabId is invalid");
    const a = actionFind(v, tab_id, true) orelse return abi.ERR_OOM;
    a.enabled = true;
    return abi.OK;
}
export fn if_ea_action_disable(ctx: ?*ExtContext, tab_id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (tab_id < -1) return failInvalid(v, "Invalid argument: tabId is invalid");
    const a = actionFind(v, tab_id, true) orelse return abi.ERR_OOM;
    a.enabled = false;
    return abi.OK;
}
export fn if_ea_action_is_enabled(ctx: ?*ExtContext, tab_id: c_int) callconv(.c) bool {
    const v = ctx orelse return false;
    if (tab_id < -1) return false;
    if (actionFind(v, -1, false)) |global| {
        if (!global.enabled) return false;
    }
    if (tab_id >= 0) {
        if (actionFind(v, tab_id, false)) |a| return a.enabled;
    }
    return true;
}
export fn if_ea_action_click(ctx: ?*ExtContext, tab_id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (!if_ea_action_is_enabled(ctx, tab_id)) return abi.ERR_INVALID;
    var payload = Bytes{};
    defer payload.deinit();
    if (tab_id >= 0) {
        if (tabFind(v, tab_id)) |idx| {
            if (!tabJson(&v.tabs.slice()[idx], &payload)) return abi.ERR_OOM;
            emitJson(v, "action.onClicked", &payload);
            return abi.OK;
        }
    }
    if (!payload.appendSlice("{\"id\":")) return abi.ERR_OOM;
    if (!appendI64(&payload, tab_id)) return abi.ERR_OOM;
    if (!payload.append('}')) return abi.ERR_OOM;
    emitJson(v, "action.onClicked", &payload);
    return abi.OK;
}
export fn if_ea_action_open_popup(ctx: ?*ExtContext, window_id: c_int) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (window_id >= 0 and windowFind(v, window_id) == null) {
        setLastError(v, "No window with id");
        return abi.ERR_NOT_FOUND;
    }
    const global_action = actionFind(v, -1, true);
    const popup = if (global_action) |a| sl(a.popup) else "";
    if (popup.len == 0) {
        setLastError(v, "No popup is set for this extension");
        return abi.ERR_INVALID;
    }
    if (v.ui_fn == null) {
        setLastError(v, "opening a popup requires a UI host");
        return abi.ERR_UNSUPPORTED;
    }
    {
        var ui_payload = Bytes{};
        defer ui_payload.deinit();
        _ = ui_payload.appendSlice("{\"windowId\":");
        _ = appendI64(&ui_payload, window_id);
        _ = ui_payload.appendSlice(",\"popup\":");
        _ = appendJsonStr(&ui_payload, popup);
        _ = ui_payload.append('}');
        const ui_rc = if (ui_payload.failed) abi.ERR_OOM else callUi(v, "action.openPopup", ui_payload.slice(), null);
        if (ui_rc != abi.OK) return ui_rc;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"windowId\":")) return abi.ERR_OOM;
    if (!appendI64(&payload, window_id)) return abi.ERR_OOM;
    if (!payload.append('}')) return abi.ERR_OOM;
    emitJson(v, "action.onPopupOpened", &payload);
    return abi.OK;
}

export fn if_ea_identity_set_accounts(ctx: ?*ExtContext, accounts_csv: ?CZ, profile_email: ?CZ, profile_id: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(profile_email).len > 1024 or sl(profile_id).len > 1024) return failInvalid(v, "Invalid argument: profile email or id is too long");
    var new_accounts = Vec(Z){};
    defer freeZList(&new_accounts);
    if (!splitCsv(sl(accounts_csv), &new_accounts)) return abi.ERR_OOM;
    if (new_accounts.len > 100) return failInvalid(v, "Invalid argument: too many identity accounts");
    for (new_accounts.slice()) |account| {
        if (sl(account).len > 1024) return failInvalid(v, "Invalid argument: identity account is too long");
    }
    var new_email: ?Z = null;
    var new_profile_id: ?Z = null;
    defer freeZ(new_email);
    defer freeZ(new_profile_id);
    if (profile_email) |e| new_email = dupZ(sl(e)) orelse return abi.ERR_OOM;
    if (profile_id) |i| new_profile_id = dupZ(sl(i)) orelse return abi.ERR_OOM;
    freeZList(&v.identity_accounts);
    v.identity_accounts = new_accounts;
    new_accounts = .{};
    if (new_email) |ne| {
        freeZ(v.profile_email);
        v.profile_email = ne;
        new_email = null;
    }
    if (new_profile_id) |ni| {
        freeZ(v.profile_id);
        v.profile_id = ni;
        new_profile_id = null;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"accounts\":[")) {
        for (v.identity_accounts.slice(), 0..) |account, i| {
            if (i > 0) _ = payload.append(',');
            _ = payload.appendSlice("{\"id\":");
            _ = appendJsonStr(&payload, sl(account));
            _ = payload.append('}');
        }
        _ = payload.appendSlice("]}");
        emitJson(v, "identity.onSignInChanged", &payload);
    }
    return abi.OK;
}
export fn if_ea_identity_get_accounts(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    for (v.identity_accounts.slice(), 0..) |account, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("{\"id\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(account))) return abi.ERR_OOM;
        if (!buf.append('}')) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_identity_get_profile_user_info(ctx: ?*const ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("{\"email\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&buf, sl(v.profile_email))) return abi.ERR_OOM;
    if (!buf.appendSlice(",\"id\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&buf, sl(v.profile_id))) return abi.ERR_OOM;
    if (!buf.append('}')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn identityTokenFor(ctx: *ExtContext, account: []const u8, scopes: []const u8, now: i64) ?[]const u8 {
    for (ctx.identity_tokens.slice()) |t| {
        if (eq(sl(t.account), account) and eq(sl(t.scopes), scopes) and t.expires > now) return sl(t.token);
    }
    return null;
}
export fn if_ea_identity_grant_token(ctx: ?*ExtContext, account: ?CZ, scopes_csv: ?CZ, token: ?CZ, expires_ms: i64) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(account).len == 0 or sl(account).len > 1024 or sl(scopes_csv).len > 8192 or sl(token).len == 0 or sl(token).len > 16384) return failInvalid(v, "Invalid argument: account, scopes or token is invalid");
    if (expires_ms < 0) return failInvalid(v, "Invalid argument: expires must be non-negative");
    var existing: ?usize = null;
    for (v.identity_tokens.slice(), 0..) |stored, i| {
        if (eq(sl(stored.account), sl(account)) and eq(sl(stored.scopes), sl(scopes_csv))) existing = i;
    }
    if (existing == null and v.identity_tokens.len >= 1000) return failInvalid(v, "Invalid argument: too many cached auth tokens");
    const entry_account = dupZ(sl(account)) orelse return abi.ERR_OOM;
    const entry_scopes = dupZ(sl(scopes_csv)) orelse {
        freeZ(entry_account);
        return abi.ERR_OOM;
    };
    const entry_token = dupZ(sl(token)) orelse {
        freeZ(entry_account);
        freeZ(entry_scopes);
        return abi.ERR_OOM;
    };
    const entry = IdentityToken{
        .account = entry_account,
        .scopes = entry_scopes,
        .token = entry_token,
        .expires = if (expires_ms > 0) expires_ms else satAddI64(nowMs(), 3600000),
    };
    if (!v.identity_tokens.append(entry)) {
        freeZ(entry.account);
        freeZ(entry.scopes);
        freeZ(entry.token);
        return abi.ERR_OOM;
    }
    if (existing) |idx| {
        const old = v.identity_tokens.slice()[idx];
        freeZ(old.account);
        freeZ(old.scopes);
        freeZ(old.token);
        v.identity_tokens.removeAt(idx);
    }
    return abi.OK;
}
export fn if_ea_identity_get_auth_token(ctx: ?*ExtContext, interactive: bool, account: ?CZ, scopes_csv: ?CZ, now_ms: i64, out_token: *?Z, out_granted_scopes: *?Z) callconv(.c) c_int {
    out_token.* = null;
    out_granted_scopes.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const now = if (now_ms != 0) now_ms else nowMs();
    const account_name = if (account) |a| sl(a) else if (v.identity_accounts.len > 0) sl(v.identity_accounts.slice()[0]) else "";
    if (account_name.len == 0) {
        setLastError(v, "no account signed in");
        return abi.ERR_NOT_FOUND;
    }
    if (identityTokenFor(v, account_name, sl(scopes_csv), now)) |token| {
        var rc = setOutZ(out_token, token);
        if (rc != abi.OK) return rc;
        rc = setOutZ(out_granted_scopes, sl(scopes_csv));
        return rc;
    }
    if (!interactive) {
        setLastError(v, "OAuth2 not granted or revoked");
        return abi.ERR_NOT_FOUND;
    }
    setLastError(v, "interactive OAuth2 requires a host authorization flow");
    return abi.ERR_UNSUPPORTED;
}
export fn if_ea_identity_remove_cached_auth_token(ctx: ?*ExtContext, token: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < v.identity_tokens.len) {
        if (eq(sl(v.identity_tokens.slice()[i].token), sl(token))) {
            freeZ(v.identity_tokens.slice()[i].account);
            freeZ(v.identity_tokens.slice()[i].scopes);
            freeZ(v.identity_tokens.slice()[i].token);
            v.identity_tokens.removeAt(i);
        } else i += 1;
    }
    return abi.OK;
}
export fn if_ea_identity_clear_all_cached_auth_tokens(ctx: ?*ExtContext) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    for (v.identity_tokens.slice()) |t| {
        freeZ(t.account);
        freeZ(t.scopes);
        freeZ(t.token);
    }
    v.identity_tokens.clear();
    return abi.OK;
}
export fn if_ea_identity_launch_web_auth_flow(ctx: ?*ExtContext, url: ?CZ, interactive: bool) callconv(.c) c_int {
    if (ctx) |v| {
        if (sl(url).len == 0) return failInvalid(v, "Invalid argument: url is required");
    }
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(url).len > 16384 or (!startsWith(sl(url), "https://") and !startsWith(sl(url), "http://"))) return failInvalid(v, "Invalid argument: url must be an http or https URL");
    if (v.auth_flow_pending) return abi.ERR_INVALID;
    if (!interactive) {
        setLastError(v, "user interaction required");
        return abi.ERR_UNSUPPORTED;
    }
    const nu = dupZ(sl(url)) orelse return abi.ERR_OOM;
    freeZ(v.auth_flow_url);
    v.auth_flow_url = nu;
    v.auth_flow_pending = true;
    if (v.ui_fn != null) {
        var ui_payload = Bytes{};
        defer ui_payload.deinit();
        _ = ui_payload.appendSlice("{\"url\":");
        _ = appendJsonStr(&ui_payload, sl(url));
        _ = ui_payload.appendSlice(",\"interactive\":true}");
        const ui_rc = if (ui_payload.failed) abi.ERR_OOM else callUi(v, "auth.launch", ui_payload.slice(), null);
        if (ui_rc != abi.OK) {
            v.auth_flow_pending = false;
            setLastError(v, "OS UI host failed to open web auth flow");
            return ui_rc;
        }
    } else {
        v.auth_flow_pending = false;
        setLastError(v, "launching a web auth flow requires a UI host");
        return abi.ERR_UNSUPPORTED;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"url\":")) {
        _ = appendJsonStr(&payload, sl(url));
        _ = payload.appendSlice(",\"interactive\":true}");
        emitJson(v, "identity.onWebAuthFlowStarted", &payload);
    }
    return abi.OK;
}
export fn if_ea_identity_complete_web_auth_flow(ctx: ?*ExtContext, redirect_url: ?CZ, out_token: *?Z) callconv(.c) c_int {
    out_token.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (!v.auth_flow_pending) return abi.ERR_INVALID;
    if (sl(redirect_url).len == 0 or sl(redirect_url).len > 16384) return failInvalid(v, "Invalid argument: redirect url is invalid");
    v.auth_flow_pending = false;
    const url = sl(redirect_url);
    if (indexOf(url, "error=")) |pos| {
        const rest = url[pos + 6 ..];
        var end = rest.len;
        for (rest, 0..) |ch, i| {
            if (ch == '&' or ch == '#') {
                end = i;
                break;
            }
        }
        setLastError(v, rest[0..end]);
        emit(v, "identity.onWebAuthFlowCompleted", "{\"error\":true}");
        return abi.ERR_INVALID;
    }
    const markers = [_][]const u8{ "access_token=", "code=", "token=" };
    for (markers) |marker| {
        var search_from: usize = 0;
        while (indexOfFrom(url, marker, search_from)) |pos| {
            search_from = pos + marker.len;
            if (pos == 0 or (url[pos - 1] != '?' and url[pos - 1] != '&' and url[pos - 1] != '#')) continue;
            const rest = url[pos + marker.len ..];
            var end = rest.len;
            for (rest, 0..) |ch, i| {
                if (ch == '&' or ch == '#') {
                    end = i;
                    break;
                }
            }
            if (end == 0) continue;
            var payload = Bytes{};
            defer payload.deinit();
            if (payload.appendSlice("{\"redirectUrl\":")) {
                _ = appendJsonStr(&payload, url);
                _ = payload.append('}');
                emitJson(v, "identity.onWebAuthFlowCompleted", &payload);
            }
            return setOutZ(out_token, rest[0..end]);
        }
    }
    setLastError(v, "no token in redirect");
    return abi.ERR_PARSE;
}
export fn if_ea_identity_get_redirect_url(ctx: ?*const ExtContext, path: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const raw_path = sl(path);
    if (raw_path.len > 16384) {
        setLastError(@constCast(v), "Invalid argument: path is too long");
        return abi.ERR_INVALID;
    }
    if (indexOf(raw_path, "://") != null or indexOf(raw_path, "\\") != null or indexOf(raw_path, "..") != null) {
        setLastError(@constCast(v), "Invalid argument: path must be a relative path");
        return abi.ERR_INVALID;
    }
    for (raw_path) |ch| {
        if (ch < 0x20 or ch == 0x7F) {
            setLastError(@constCast(v), "Invalid argument: path contains control characters");
            return abi.ERR_INVALID;
        }
    }
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("https://")) return abi.ERR_OOM;
    if (!buf.appendSlice(sl(v.id))) return abi.ERR_OOM;
    if (!buf.appendSlice(".chromiumapp.org")) return abi.ERR_OOM;
    const p = sl(path);
    if (p.len > 0 and p[0] != '/') {
        if (!buf.append('/')) return abi.ERR_OOM;
    }
    if (!buf.appendSlice(p)) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}

fn managedFind(ctx: *ExtContext, id: []const u8) ?usize {
    for (ctx.managed.slice(), 0..) |m, i| {
        if (eq(sl(m.id), id)) return i;
    }
    return null;
}
fn managedJson(m: *const ManagedExt, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"id\":")) return false;
    if (!appendJsonStr(buf, sl(m.id))) return false;
    if (!buf.appendSlice(",\"name\":")) return false;
    if (!appendJsonStr(buf, sl(m.name))) return false;
    if (!buf.appendSlice(",\"version\":")) return false;
    if (!appendJsonStr(buf, sl(m.version))) return false;
    if (!buf.appendSlice(",\"description\":")) return false;
    if (!appendJsonStr(buf, sl(m.description))) return false;
    if (!buf.appendSlice(",\"enabled\":")) return false;
    if (!buf.appendSlice(if (m.enabled) "true" else "false")) return false;
    if (!buf.appendSlice(",\"type\":")) return false;
    if (!appendJsonStr(buf, sl(m.typ))) return false;
    if (!buf.appendSlice(",\"installType\":")) return false;
    if (!appendJsonStr(buf, sl(m.install_type))) return false;
    if (!buf.appendSlice(",\"permissions\":[")) return false;
    for (m.permissions.slice(), 0..) |p, i| {
        if (i > 0) {
            if (!buf.append(',')) return false;
        }
        if (!appendJsonStr(buf, sl(p))) return false;
    }
    if (!buf.appendSlice("],\"hostPermissions\":[")) return false;
    for (m.host_permissions.slice(), 0..) |p, i| {
        if (i > 0) {
            if (!buf.append(',')) return false;
        }
        if (!appendJsonStr(buf, sl(p))) return false;
    }
    if (!buf.appendSlice("],\"mayDisable\":")) return false;
    if (!buf.appendSlice(if (m.may_disable) "true" else "false")) return false;
    if (!buf.appendSlice(",\"mayEnable\":")) return false;
    if (!buf.appendSlice(if (m.may_enable) "true" else "false")) return false;
    if (!buf.appendSlice(",\"offlineEnabled\":")) return false;
    if (!buf.appendSlice(if (m.offline_enabled) "true" else "false")) return false;
    if (!buf.appendSlice(",\"homepageUrl\":")) return false;
    if (!appendJsonStr(buf, sl(m.homepage_url))) return false;
    if (!buf.appendSlice(",\"updateUrl\":")) return false;
    if (!appendJsonStr(buf, sl(m.update_url))) return false;
    return buf.append('}');
}
export fn if_ea_management_install(ctx: ?*ExtContext, id: ?CZ, name: ?CZ, version: ?CZ, description: ?CZ, typ: ?CZ, install_type: ?CZ, permissions_csv: ?CZ, host_permissions_csv: ?CZ, homepage_url: ?CZ, update_url: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(id).len == 0 or sl(id).len > 256) return failInvalid(v, "Invalid argument: id is required");
    if (sl(name).len > 8192 or sl(version).len > 256 or sl(description).len > 8192 or sl(homepage_url).len > 16384 or sl(update_url).len > 16384) return failInvalid(v, "Invalid argument: managed extension field is too long");
    if (typ) |t| {
        if (!eqAny(sl(t), &.{ "extension", "theme", "packaged_app", "hosted_app", "legacy_packaged_app", "login_screen_extension" })) return failInvalid(v, "Invalid argument: unknown extension type");
    }
    if (install_type) |t| {
        if (!eqAny(sl(t), &.{ "admin", "development", "normal", "sideload", "other" })) return failInvalid(v, "Invalid argument: unknown install type");
    }
    const existing_idx = managedFind(v, sl(id));
    if (existing_idx == null and v.managed.len >= 1000) return failInvalid(v, "Invalid argument: too many managed extensions");
    const m_id = dupZ(sl(id)) orelse return abi.ERR_OOM;
    const m_name = dupZ(sl(name)) orelse {
        freeZ(m_id);
        return abi.ERR_OOM;
    };
    const m_version = dupZ(sl(version)) orelse {
        freeZ(m_id);
        freeZ(m_name);
        return abi.ERR_OOM;
    };
    const m_desc = dupZ(sl(description)) orelse {
        freeZ(m_id);
        freeZ(m_name);
        freeZ(m_version);
        return abi.ERR_OOM;
    };
    const m_typ = dupZ(if (typ) |t| sl(t) else "extension") orelse {
        freeZ(m_id);
        freeZ(m_name);
        freeZ(m_version);
        freeZ(m_desc);
        return abi.ERR_OOM;
    };
    const m_install = dupZ(if (install_type) |t| sl(t) else "normal") orelse {
        freeZ(m_id);
        freeZ(m_name);
        freeZ(m_version);
        freeZ(m_desc);
        freeZ(m_typ);
        return abi.ERR_OOM;
    };
    const m_home = dupZ(sl(homepage_url)) orelse {
        freeZ(m_id);
        freeZ(m_name);
        freeZ(m_version);
        freeZ(m_desc);
        freeZ(m_typ);
        freeZ(m_install);
        return abi.ERR_OOM;
    };
    const m_update = dupZ(sl(update_url)) orelse {
        freeZ(m_id);
        freeZ(m_name);
        freeZ(m_version);
        freeZ(m_desc);
        freeZ(m_typ);
        freeZ(m_install);
        freeZ(m_home);
        return abi.ERR_OOM;
    };
    var m = ManagedExt{
        .id = m_id,
        .name = m_name,
        .version = m_version,
        .description = m_desc,
        .enabled = true,
        .typ = m_typ,
        .install_type = m_install,
        .may_disable = true,
        .may_enable = true,
        .offline_enabled = false,
        .homepage_url = m_home,
        .update_url = m_update,
    };
    if (!splitCsv(sl(permissions_csv), &m.permissions)) {
        freeManaged(&m);
        return abi.ERR_OOM;
    }
    if (!splitCsv(sl(host_permissions_csv), &m.host_permissions)) {
        freeManaged(&m);
        return abi.ERR_OOM;
    }
    if (m.permissions.len > 1024 or m.host_permissions.len > 1024) {
        freeManaged(&m);
        return failInvalid(v, "Invalid argument: too many managed permissions");
    }
    if (!v.managed.append(m)) {
        freeManaged(&m);
        return abi.ERR_OOM;
    }
    if (existing_idx) |idx| {
        var old = v.managed.slice()[idx];
        freeManaged(&old);
        v.managed.removeAt(idx);
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (managedJson(&v.managed.slice()[v.managed.len - 1], &payload)) emitJson(v, "management.onInstalled", &payload);
    return abi.OK;
}
export fn if_ea_management_get(ctx: ?*ExtContext, id: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = managedFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    if (!managedJson(&v.managed.slice()[idx], &buf)) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_management_get_all(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    for (v.managed.slice(), 0..) |*m, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!managedJson(m, &buf)) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_management_get_self(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (managedFind(v, sl(v.id))) |_| return if_ea_management_get(ctx, v.id, out);
    out.* = null;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("{\"id\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&buf, sl(v.id))) return abi.ERR_OOM;
    if (!buf.appendSlice(",\"name\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&buf, sl(v.name))) return abi.ERR_OOM;
    if (!buf.appendSlice(",\"version\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&buf, sl(v.version))) return abi.ERR_OOM;
    if (!buf.appendSlice(",\"enabled\":true,\"type\":\"extension\",\"installType\":\"development\",\"permissions\":[],\"hostPermissions\":[],\"mayDisable\":true,\"mayEnable\":true,\"offlineEnabled\":false}")) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_management_set_enabled(ctx: ?*ExtContext, id: ?CZ, enabled: bool) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = managedFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    var m = &v.managed.items.?[idx];
    if (enabled and !m.may_enable) return abi.ERR_INVALID;
    if (!enabled and !m.may_disable) return abi.ERR_INVALID;
    if (m.enabled == enabled) return abi.OK;
    m.enabled = enabled;
    var payload = Bytes{};
    defer payload.deinit();
    if (managedJson(m, &payload)) emitJson(v, if (enabled) "management.onEnabled" else "management.onDisabled", &payload);
    return abi.OK;
}
export fn if_ea_management_uninstall(ctx: ?*ExtContext, id: ?CZ, show_confirm_dialog: bool) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (managedFind(v, sl(id)) == null) return abi.ERR_NOT_FOUND;
    if (show_confirm_dialog) {
        if (v.ui_fn == null) {
            setLastError(v, "uninstall confirmation requires an OS UI host");
            return abi.ERR_UNSUPPORTED;
        }
        var ui_payload = Bytes{};
        defer ui_payload.deinit();
        _ = ui_payload.appendSlice("{\"id\":");
        _ = appendJsonStr(&ui_payload, sl(id));
        _ = ui_payload.append('}');
        var result: ?Z = null;
        const ui_rc = if (ui_payload.failed) abi.ERR_OOM else callUi(v, "confirm.uninstall", ui_payload.slice(), &result);
        defer freeZ(result);
        if (ui_rc != abi.OK) {
            setLastError(v, "OS UI host failed to show uninstall confirmation");
            return ui_rc;
        }
        if (!eq(sl(result), "true")) {
            setLastError(v, "uninstall cancelled by user");
            return abi.ERR_INVALID;
        }
    }
    const idx = managedFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    var m = v.managed.slice()[idx];
    freeManaged(&m);
    v.managed.removeAt(idx);
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"id\":")) {
        _ = appendJsonStr(&payload, sl(id));
        _ = payload.append('}');
        emitJson(v, "management.onUninstalled", &payload);
    }
    return abi.OK;
}
export fn if_ea_management_uninstall_self(ctx: ?*ExtContext, show_confirm_dialog: bool) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    return if_ea_management_uninstall(ctx, v.id, show_confirm_dialog);
}
export fn if_ea_management_create_app_shortcut(ctx: ?*ExtContext, id: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (managedFind(v, sl(id)) == null) return abi.ERR_NOT_FOUND;
    if (v.ui_fn == null) {
        setLastError(v, "creating an OS shortcut requires an OS UI host");
        return abi.ERR_UNSUPPORTED;
    }
    {
        var ui_payload = Bytes{};
        defer ui_payload.deinit();
        _ = ui_payload.appendSlice("{\"id\":");
        _ = appendJsonStr(&ui_payload, sl(id));
        _ = ui_payload.append('}');
        const ui_rc = if (ui_payload.failed) abi.ERR_OOM else callUi(v, "shortcut.create", ui_payload.slice(), null);
        if (ui_rc != abi.OK) return ui_rc;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"id\":")) {
        _ = appendJsonStr(&payload, sl(id));
        _ = payload.append('}');
        emitJson(v, "management.onAppShortcutCreated", &payload);
    }
    return abi.OK;
}
export fn if_ea_management_launch_app(ctx: ?*ExtContext, id: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const idx = managedFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    if (!v.managed.slice()[idx].enabled) return abi.ERR_INVALID;
    if (v.ui_fn == null) {
        setLastError(v, "launching an app requires a UI host");
        return abi.ERR_UNSUPPORTED;
    }
    {
        var ui_payload = Bytes{};
        defer ui_payload.deinit();
        _ = ui_payload.appendSlice("{\"id\":");
        _ = appendJsonStr(&ui_payload, sl(id));
        _ = ui_payload.append('}');
        const ui_rc = if (ui_payload.failed) abi.ERR_OOM else callUi(v, "management.launchApp", ui_payload.slice(), null);
        if (ui_rc != abi.OK) return ui_rc;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"id\":")) {
        _ = appendJsonStr(&payload, sl(id));
        _ = payload.append('}');
        emitJson(v, "management.onAppLaunched", &payload);
    }
    return abi.OK;
}

export fn if_ea_scripting_set_executor(ctx: ?*ExtContext, fn_ptr: ?ExecutorFn, ud: ?*anyopaque) callconv(.c) void {
    const v = ctx orelse return;
    v.executor_fn = fn_ptr;
    v.executor_ud = ud;
}
export fn if_ea_scripting_execute_script(ctx: ?*ExtContext, tab_id: c_int, code: ?CZ, files_csv: ?CZ, world: ?CZ, all_frames: bool, out_results: *?Z) callconv(.c) c_int {
    out_results.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (tab_id < -1) return failInvalid(v, "Invalid argument: tabId is invalid");
    if (tab_id >= 0 and tabFind(v, tab_id) == null) return abi.ERR_NOT_FOUND;
    const world_name = if (world) |w| sl(w) else "ISOLATED";
    if (!eq(world_name, "ISOLATED") and !eq(world_name, "MAIN")) return failInvalid(v, "Invalid argument: world must be ISOLATED or MAIN");
    if (sl(code).len == 0 and sl(files_csv).len == 0) return failInvalid(v, "Invalid argument: code or files is required");
    if (sl(code).len > 0 and sl(files_csv).len > 0) return failInvalid(v, "Invalid argument: code and files are mutually exclusive");
    if (sl(code).len > 16 * 1024 * 1024) return failInvalid(v, "Invalid argument: code is too large");
    if (sl(files_csv).len > 0) {
        var probe = Vec(Z){};
        defer freeZList(&probe);
        if (!splitCsv(sl(files_csv), &probe)) return abi.ERR_OOM;
        if (probe.len > 1024) return failInvalid(v, "Invalid argument: too many files");
        for (probe.slice()) |file| {
            if (!validRelPath(sl(file))) return failInvalid(v, "Invalid argument: files entries must be relative paths");
        }
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (!payload.appendSlice("{\"tabId\":")) return abi.ERR_OOM;
    if (!appendI64(&payload, tab_id)) return abi.ERR_OOM;
    if (!payload.appendSlice(",\"world\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&payload, world_name)) return abi.ERR_OOM;
    if (!payload.appendSlice(",\"allFrames\":")) return abi.ERR_OOM;
    if (!payload.appendSlice(if (all_frames) "true" else "false")) return abi.ERR_OOM;
    if (code) |given| {
        if (!payload.appendSlice(",\"code\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&payload, sl(given))) return abi.ERR_OOM;
    }
    if (files_csv) |files| {
        if (!payload.appendSlice(",\"files\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&payload, sl(files))) return abi.ERR_OOM;
    }
    if (!payload.append('}')) return abi.ERR_OOM;
    emitJson(v, "scripting.onExecuteScript", &payload);
    if (v.executor_fn) |f| {
        var result: ?Z = null;
        const source: CZ = if (code) |given| given else if (files_csv) |files| files else "";
        const world_z = dupZ(world_name) orelse return abi.ERR_OOM;
        defer freeZ(world_z);
        const ud = v.executor_ud;
        v.callback_depth += 1;
        const rc = f(ud, tab_id, source, world_z, &result);
        v.callback_depth -= 1;
        if (rc != abi.OK) {
            freeZ(result);
            setLastError(v, "script execution failed");
            return rc;
        }
        var buf = Bytes{};
        defer buf.deinit();
        if (!buf.appendSlice("[{\"frameId\":0,\"result\":")) {
            freeZ(result);
            return abi.ERR_OOM;
        }
        if (result != null and sl(result).len > 16 * 1024 * 1024) {
            freeZ(result);
            setLastError(v, "script executor returned a result that is too large");
            return abi.ERR_INVALID;
        }
        if (result != null and sl(result).len > 0 and !validJson(sl(result))) {
            freeZ(result);
            setLastError(v, "script executor returned a non-JSON result");
            return abi.ERR_INVALID;
        }
        if (!buf.appendSlice(if (result != null and sl(result).len > 0) sl(result) else "null")) {
            freeZ(result);
            return abi.ERR_OOM;
        }
        if (!buf.appendSlice("}]")) {
            freeZ(result);
            return abi.ERR_OOM;
        }
        freeZ(result);
        out_results.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
        return abi.OK;
    }
    setLastError(v, "script execution is not available: no executor is registered for this extension context");
    return abi.ERR_UNSUPPORTED;
}
export fn if_ea_scripting_insert_css(ctx: ?*ExtContext, tab_id: c_int, css: ?CZ, files_csv: ?CZ, origin: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (origin) |o| {
        if (!eqAny(sl(o), &.{ "AUTHOR", "USER" })) return failInvalid(v, "Invalid argument: origin must be AUTHOR or USER");
    }
    if (sl(css).len == 0 and sl(files_csv).len == 0) return failInvalid(v, "Invalid argument: css or files is required");
    if (tab_id < -1) return failInvalid(v, "Invalid argument: tabId is invalid");
    if (tab_id >= 0 and tabFind(v, tab_id) == null) return abi.ERR_NOT_FOUND;
    if (sl(css).len > 4 * 1024 * 1024) return failInvalid(v, "Invalid argument: css is too large");
    if (sl(css).len > 0 and sl(files_csv).len > 0) return failInvalid(v, "Invalid argument: css and files are mutually exclusive");
    if (sl(files_csv).len > 0) {
        var probe = Vec(Z){};
        defer freeZList(&probe);
        if (!splitCsv(sl(files_csv), &probe)) return abi.ERR_OOM;
        if (probe.len > 1024) return failInvalid(v, "Invalid argument: too many files");
        for (probe.slice()) |file| {
            if (!validRelPath(sl(file))) return failInvalid(v, "Invalid argument: files entries must be relative paths");
        }
        setLastError(v, "CSS file injection is not available: no file loader is registered for this extension context");
        return abi.ERR_UNSUPPORTED;
    }
    var combined = Bytes{};
    defer combined.deinit();
    if (css) |given| {
        if (!combined.appendSlice(sl(given))) return abi.ERR_OOM;
    }
    if (v.css_injections.len >= 4096) return failInvalid(v, "Invalid argument: too many CSS injections");
    {
        var total_css: usize = combined.len;
        for (v.css_injections.slice()) |inj| total_css += sl(inj.css).len;
        if (total_css > 16 * 1024 * 1024) return failInvalid(v, "Invalid argument: total injected CSS is too large");
    }
    const injection_css = dupZ(combined.slice()) orelse return abi.ERR_OOM;
    const injection_origin = dupZ(if (origin) |o| sl(o) else "AUTHOR") orelse {
        freeZ(injection_css);
        return abi.ERR_OOM;
    };
    const injection = CssInjection{
        .tab_id = tab_id,
        .css = injection_css,
        .origin = injection_origin,
    };
    if (!v.css_injections.append(injection)) {
        freeZ(injection.css);
        freeZ(injection.origin);
        return abi.ERR_OOM;
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"tabId\":")) {
        _ = appendI64(&payload, tab_id);
        _ = payload.appendSlice(",\"css\":");
        _ = appendJsonStr(&payload, combined.slice());
        _ = payload.append('}');
        emitJson(v, "scripting.onInsertCss", &payload);
    }
    return abi.OK;
}
export fn if_ea_scripting_remove_css(ctx: ?*ExtContext, tab_id: c_int, css: ?CZ, files_csv: ?CZ, origin: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (origin) |o| {
        if (!eqAny(sl(o), &.{ "AUTHOR", "USER" })) return failInvalid(v, "Invalid argument: origin must be AUTHOR or USER");
    }
    if (sl(css).len == 0 and sl(files_csv).len == 0) return failInvalid(v, "Invalid argument: css or files is required");
    if (sl(css).len > 0 and sl(files_csv).len > 0) return failInvalid(v, "Invalid argument: css and files are mutually exclusive");
    if (sl(css).len > 4 * 1024 * 1024) return failInvalid(v, "Invalid argument: css is too large");
    if (tab_id < -1) return failInvalid(v, "Invalid argument: tabId is invalid");
    if (sl(files_csv).len > 0) {
        setLastError(v, "CSS file removal is not available: no file loader is registered for this extension context");
        return abi.ERR_UNSUPPORTED;
    }
    if (tab_id >= 0 and tabFind(v, tab_id) == null) return abi.ERR_NOT_FOUND;
    const want_origin = if (origin) |o| sl(o) else "AUTHOR";
    var combined = Bytes{};
    defer combined.deinit();
    if (css) |given| {
        if (!combined.appendSlice(sl(given))) return abi.ERR_OOM;
    }
    var i: usize = 0;
    var removed = false;
    while (i < v.css_injections.len) {
        const inj = v.css_injections.slice()[i];
        if (inj.tab_id == tab_id and eq(sl(inj.origin), want_origin) and eq(sl(inj.css), combined.slice())) {
            freeZ(inj.css);
            freeZ(inj.origin);
            v.css_injections.removeAt(i);
            removed = true;
        } else i += 1;
    }
    if (!removed) return abi.ERR_NOT_FOUND;
    emit(v, "scripting.onRemoveCss", "{}");
    return abi.OK;
}
export fn if_ea_scripting_css_count(ctx: ?*const ExtContext, tab_id: c_int) callconv(.c) usize {
    const v = ctx orelse return 0;
    var n: usize = 0;
    for (v.css_injections.slice()) |inj| {
        if (tab_id < 0 or inj.tab_id == tab_id) n += 1;
    }
    return n;
}
fn contentScriptFind(ctx: *ExtContext, id: []const u8) ?usize {
    for (ctx.content_scripts.slice(), 0..) |s, i| {
        if (eq(sl(s.id), id)) return i;
    }
    return null;
}
export fn if_ea_scripting_register_content_scripts(ctx: ?*ExtContext, id: ?CZ, matches_csv: ?CZ, js_csv: ?CZ, css_csv: ?CZ, run_at: ?CZ, all_frames: bool, persist: bool) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(id).len == 0 or sl(id).len > 256) return failInvalid(v, "Invalid argument: id is required");
    if (sl(matches_csv).len == 0) return failInvalid(v, "Invalid argument: matches is required");
    if (sl(js_csv).len == 0 and sl(css_csv).len == 0) return failInvalid(v, "Invalid argument: js or css is required");
    if (run_at) |r| {
        if (!eqAny(sl(r), &.{ "document_start", "document_end", "document_idle" })) return failInvalid(v, "Invalid argument: runAt must be document_start, document_end or document_idle");
    }
    if (contentScriptFind(v, sl(id)) != null) return failInvalid(v, "Duplicate script ID");
    if (v.content_scripts.len >= 1024) return failInvalid(v, "Invalid argument: too many registered content scripts");
    {
        var probe = Vec(Z){};
        defer freeZList(&probe);
        if (!splitCsv(sl(matches_csv), &probe)) return abi.ERR_OOM;
        for (probe.slice()) |pattern| {
            if (!validMatchPattern(sl(pattern))) return failInvalid(v, "Invalid argument: matches must be valid match patterns");
        }
        if (probe.len > 1024) return failInvalid(v, "Invalid argument: too many matches");
        var files_probe = Vec(Z){};
        defer freeZList(&files_probe);
        if (!splitCsv(sl(js_csv), &files_probe)) return abi.ERR_OOM;
        if (!splitCsv(sl(css_csv), &files_probe)) return abi.ERR_OOM;
        if (files_probe.len > 1024) return failInvalid(v, "Invalid argument: too many js or css files");
        for (files_probe.slice()) |file| {
            if (!validRelPath(sl(file))) return failInvalid(v, "Invalid argument: js and css entries must be relative paths");
        }
    }
    const reg_id = dupZ(sl(id)) orelse return abi.ERR_OOM;
    const reg_run_at = dupZ(if (run_at) |r| sl(r) else "document_idle") orelse {
        freeZ(reg_id);
        return abi.ERR_OOM;
    };
    const reg_world = dupZ("ISOLATED") orelse {
        freeZ(reg_id);
        freeZ(reg_run_at);
        return abi.ERR_OOM;
    };
    var reg = ContentScriptReg{
        .id = reg_id,
        .run_at = reg_run_at,
        .world = reg_world,
        .all_frames = all_frames,
        .persist = persist,
    };
    if (!splitCsv(sl(matches_csv), &reg.matches)) {
        freeContentScript(&reg);
        return abi.ERR_OOM;
    }
    if (!splitCsv(sl(js_csv), &reg.js)) {
        freeContentScript(&reg);
        return abi.ERR_OOM;
    }
    if (!splitCsv(sl(css_csv), &reg.css)) {
        freeContentScript(&reg);
        return abi.ERR_OOM;
    }
    if (!v.content_scripts.append(reg)) {
        freeContentScript(&reg);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_ea_scripting_unregister_content_scripts(ctx: ?*ExtContext, ids_csv: ?CZ) callconv(.c) c_int {
    if (sl(ids_csv).len > 262144) return failInvalid(ctx orelse return abi.ERR_INVALID, "Invalid argument: too many content script ids");
    const v = ctx orelse return abi.ERR_INVALID;
    if (ids_csv == null or sl(ids_csv).len == 0) {
        for (v.content_scripts.slice()) |*s| freeContentScript(s);
        v.content_scripts.clear();
        return abi.OK;
    }
    var ids = Vec(Z){};
    defer freeZList(&ids);
    if (!splitCsv(sl(ids_csv), &ids)) return abi.ERR_OOM;
    if (ids.len > 1024) return failInvalid(v, "Invalid argument: too many content script ids");
    for (ids.slice(), 0..) |id, idi| {
        if (contentScriptFind(v, sl(id)) == null) {
            setLastError(v, "No content script with the given id is registered");
            return abi.ERR_NOT_FOUND;
        }
        for (ids.slice()[0..idi]) |prev| {
            if (eq(sl(prev), sl(id))) return failInvalid(v, "Invalid argument: duplicate content script id");
        }
    }
    for (ids.slice()) |id| {
        if (contentScriptFind(v, sl(id))) |idx| {
            var reg = v.content_scripts.slice()[idx];
            freeContentScript(&reg);
            v.content_scripts.removeAt(idx);
        }
    }
    return abi.OK;
}
export fn if_ea_scripting_get_registered_content_scripts(ctx: ?*ExtContext, ids_csv: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var ids = Vec(Z){};
    defer freeZList(&ids);
    if (ids_csv) |csv| {
        if (!splitCsv(sl(csv), &ids)) return abi.ERR_OOM;
    }
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var first = true;
    for (v.content_scripts.slice()) |reg| {
        if (ids.len > 0) {
            var hit = false;
            for (ids.slice()) |id| {
                if (eq(sl(id), sl(reg.id))) hit = true;
            }
            if (!hit) continue;
        }
        if (!first) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!buf.appendSlice("{\"id\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(reg.id))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"matches\":[")) return abi.ERR_OOM;
        for (reg.matches.slice(), 0..) |m, i| {
            if (i > 0) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            if (!appendJsonStr(&buf, sl(m))) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("],\"js\":[")) return abi.ERR_OOM;
        for (reg.js.slice(), 0..) |m, i| {
            if (i > 0) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            if (!appendJsonStr(&buf, sl(m))) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("],\"css\":[")) return abi.ERR_OOM;
        for (reg.css.slice(), 0..) |m, i| {
            if (i > 0) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            if (!appendJsonStr(&buf, sl(m))) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("],\"runAt\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(reg.run_at))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"allFrames\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (reg.all_frames) "true" else "false")) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"persistAcrossSessions\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (reg.persist) "true" else "false")) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"excludeMatches\":[")) return abi.ERR_OOM;
        for (reg.exclude_matches.slice(), 0..) |m, i| {
            if (i > 0) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            if (!appendJsonStr(&buf, sl(m))) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("],\"world\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(reg.world))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"matchOriginAsFallback\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (reg.match_origin_as_fallback) "true" else "false")) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"matchAboutBlank\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (reg.match_about_blank) "true" else "false")) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"includeGlobs\":[")) return abi.ERR_OOM;
        for (reg.include_globs.slice(), 0..) |m, i| {
            if (i > 0) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            if (!appendJsonStr(&buf, sl(m))) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("],\"excludeGlobs\":[")) return abi.ERR_OOM;
        for (reg.exclude_globs.slice(), 0..) |m, i| {
            if (i > 0) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            if (!appendJsonStr(&buf, sl(m))) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("]}")) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_scripting_update_content_scripts(ctx: ?*ExtContext, id: ?CZ, matches_csv: ?CZ, js_csv: ?CZ, css_csv: ?CZ, run_at: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (run_at) |r| {
        if (!eqAny(sl(r), &.{ "document_start", "document_end", "document_idle" })) return failInvalid(v, "Invalid argument: runAt must be document_start, document_end or document_idle");
    }
    if (matches_csv) |csv| {
        if (sl(csv).len == 0) return failInvalid(v, "Invalid argument: matches must not be empty");
    }
    if (matches_csv) |csv| {
        var probe = Vec(Z){};
        defer freeZList(&probe);
        if (!splitCsv(sl(csv), &probe)) return abi.ERR_OOM;
        for (probe.slice()) |pattern| {
            if (!validMatchPattern(sl(pattern))) return failInvalid(v, "Invalid argument: matches must be valid match patterns");
        }
    }
    if (js_csv) |csv| {
        if (sl(csv).len > 0) {
            var probe = Vec(Z){};
            defer freeZList(&probe);
            if (!splitCsv(sl(csv), &probe)) return abi.ERR_OOM;
            for (probe.slice()) |file| {
                if (!validRelPath(sl(file))) return failInvalid(v, "Invalid argument: js entries must be relative paths");
            }
        }
    }
    if (css_csv) |csv| {
        if (sl(csv).len > 0) {
            var probe = Vec(Z){};
            defer freeZList(&probe);
            if (!splitCsv(sl(csv), &probe)) return abi.ERR_OOM;
            for (probe.slice()) |file| {
                if (!validRelPath(sl(file))) return failInvalid(v, "Invalid argument: css entries must be relative paths");
            }
        }
    }
    const idx = contentScriptFind(v, sl(id)) orelse return abi.ERR_NOT_FOUND;
    var new_matches: ?Vec(Z) = null;
    var new_js: ?Vec(Z) = null;
    var new_css: ?Vec(Z) = null;
    defer if (new_matches) |*l| freeZList(l);
    defer if (new_js) |*l| freeZList(l);
    defer if (new_css) |*l| freeZList(l);
    if (matches_csv) |csv| {
        new_matches = Vec(Z){};
        if (!splitCsv(sl(csv), &new_matches.?)) return abi.ERR_OOM;
        if (new_matches.?.len == 0 or new_matches.?.len > 1024) return failInvalid(v, "Invalid argument: matches must not be empty or too large");
    }
    if (js_csv) |csv| {
        new_js = Vec(Z){};
        if (!splitCsv(sl(csv), &new_js.?)) return abi.ERR_OOM;
        if (new_js.?.len > 1024) return failInvalid(v, "Invalid argument: too many js files");
    }
    if (css_csv) |csv| {
        new_css = Vec(Z){};
        if (!splitCsv(sl(csv), &new_css.?)) return abi.ERR_OOM;
        if (new_css.?.len > 1024) return failInvalid(v, "Invalid argument: too many css files");
    }
    {
        const js_len = if (new_js) |l| l.len else v.content_scripts.slice()[idx].js.len;
        const css_len = if (new_css) |l| l.len else v.content_scripts.slice()[idx].css.len;
        if (js_len == 0 and css_len == 0) return failInvalid(v, "Invalid argument: js or css is required");
    }
    var new_run_at: ?Z = null;
    if (run_at) |r| new_run_at = dupZ(sl(r)) orelse return abi.ERR_OOM;
    var reg = &v.content_scripts.items.?[idx];
    if (new_matches) |l| {
        freeZList(&reg.matches);
        reg.matches = l;
        new_matches = null;
    }
    if (new_js) |l| {
        freeZList(&reg.js);
        reg.js = l;
        new_js = null;
    }
    if (new_css) |l| {
        freeZList(&reg.css);
        reg.css = l;
        new_css = null;
    }
    if (new_run_at) |nr| {
        freeZ(reg.run_at);
        reg.run_at = nr;
    }
    return abi.OK;
}
export fn if_ea_scripting_matching_content_scripts(ctx: ?*ExtContext, url: ?CZ, out_ids: *?Z) callconv(.c) c_int {
    out_ids.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(url).len == 0 or sl(url).len > 16384) return failInvalid(v, "Invalid argument: url is invalid");
    var buf = Bytes{};
    defer buf.deinit();
    var first = true;
    for (v.content_scripts.slice()) |reg| {
        var hit = false;
        for (reg.matches.slice()) |pattern| {
            if (matchPattern(sl(pattern), sl(url))) hit = true;
        }
        if (!hit and reg.match_about_blank and (eq(sl(url), "about:blank") or eq(sl(url), "about:srcdoc"))) hit = true;
        for (reg.exclude_matches.slice()) |pattern| {
            if (matchPattern(sl(pattern), sl(url))) hit = false;
        }
        if (hit and reg.include_globs.len > 0) {
            var glob_hit = false;
            for (reg.include_globs.slice()) |pattern| {
                if (globMatch(sl(pattern), sl(url))) glob_hit = true;
            }
            hit = glob_hit;
        }
        if (hit) {
            for (reg.exclude_globs.slice()) |pattern| {
                if (globMatch(sl(pattern), sl(url))) hit = false;
            }
        }
        if (!hit) continue;
        if (!first) {
            if (!buf.append('\n')) return abi.ERR_OOM;
        }
        first = false;
        if (!buf.appendSlice(sl(reg.id))) return abi.ERR_OOM;
    }
    out_ids.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}

const RegexRange = struct { lo: u8, hi: u8 };
const RegexClass = struct {
    ranges: Vec(RegexRange) = .{},
    neg: bool = false,
    flags: u8 = 0,
};
const RegexNodeKind = enum { empty, char, any, class, bol, eol, seq, alt, repeat, group, word_boundary, not_word_boundary };
const RegexNode = struct {
    kind: RegexNodeKind,
    ch: u8 = 0,
    class_idx: usize = 0,
    children: Vec(usize) = .{},
    min: usize = 0,
    max: i64 = -1,
    greedy: bool = true,
    group_idx: usize = 0,
    ci: bool = false,
    dotall: bool = false,
    multi: bool = false,
};
const RegexParser = struct {
    src: []const u8,
    pos: usize = 0,
    nodes: Vec(RegexNode) = .{},
    classes: Vec(RegexClass) = .{},
    group_count: usize = 0,
    failed: bool = false,
    depth: usize = 0,
    ci: bool = false,
    dotall: bool = false,
    multi: bool = false,
    ungreedy: bool = false,
    free_spacing: bool = false,
    fn addNode(self: *RegexParser, node: RegexNode) usize {
        if (!self.nodes.append(node)) {
            self.failed = true;
            return 0;
        }
        return self.nodes.len - 1;
    }
    fn peek(self: *RegexParser) ?u8 {
        if (self.pos >= self.src.len) return null;
        return self.src[self.pos];
    }
    fn parseAlt(self: *RegexParser) usize {
        const first = self.parseSeq();
        if (self.peek() != '|') return first;
        var alt = RegexNode{ .kind = .alt };
        if (!alt.children.append(first)) self.failed = true;
        while (self.peek() == '|') {
            self.pos += 1;
            const branch = self.parseSeq();
            if (!alt.children.append(branch)) self.failed = true;
        }
        return self.addNode(alt);
    }
    fn parseSeq(self: *RegexParser) usize {
        var seq = RegexNode{ .kind = .seq };
        while (self.pos < self.src.len) {
            if (self.nodes.len > 65536) {
                self.failed = true;
                break;
            }
            if (self.free_spacing) {
                const fc = self.src[self.pos];
                if (fc == ' ' or fc == '\t' or fc == '\n' or fc == '\r' or fc == 12) {
                    self.pos += 1;
                    continue;
                }
                if (fc == '#') {
                    while (self.pos < self.src.len and self.src[self.pos] != '\n') self.pos += 1;
                    continue;
                }
            }
            const ch = self.src[self.pos];
            if (ch == '|' or ch == ')') break;
            const atom = self.parseAtom();
            if (self.failed) break;
            const quantified = self.parseQuantifier(atom);
            if (!seq.children.append(quantified)) self.failed = true;
        }
        if (seq.children.len == 1) {
            const only = seq.children.slice()[0];
            seq.children.deinit();
            return only;
        }
        if (seq.children.len == 0) {
            seq.children.deinit();
            return self.addNode(.{ .kind = .empty });
        }
        return self.addNode(seq);
    }
    fn parseQuantifier(self: *RegexParser, atom: usize) usize {
        const ch = self.peek() orelse return atom;
        var min: usize = 0;
        var max: i64 = -1;
        var has = true;
        if (ch == '*') {
            self.pos += 1;
            min = 0;
            max = -1;
        } else if (ch == '+') {
            self.pos += 1;
            min = 1;
            max = -1;
        } else if (ch == '?') {
            self.pos += 1;
            min = 0;
            max = 1;
        } else if (ch == '{') {
            var i = self.pos + 1;
            var min_val: usize = 0;
            var seen_digit = false;
            while (i < self.src.len and self.src[i] >= '0' and self.src[i] <= '9') : (i += 1) {
                min_val = min_val * 10 + (self.src[i] - '0');
                if (min_val > 100000) {
                    self.failed = true;
                    return atom;
                }
                seen_digit = true;
            }
            if (!seen_digit) return atom;
            var max_val: i64 = @intCast(min_val);
            if (i < self.src.len and self.src[i] == ',') {
                i += 1;
                if (i < self.src.len and self.src[i] >= '0' and self.src[i] <= '9') {
                    var mv: usize = 0;
                    while (i < self.src.len and self.src[i] >= '0' and self.src[i] <= '9') : (i += 1) {
                        mv = mv * 10 + (self.src[i] - '0');
                        if (mv > 100000) {
                            self.failed = true;
                            return atom;
                        }
                    }
                    max_val = @intCast(mv);
                } else max_val = -1;
            }
            if (i >= self.src.len or self.src[i] != '}') return atom;
            self.pos = i + 1;
            min = min_val;
            max = max_val;
            if (max >= 0 and @as(i64, @intCast(min)) > max) {
                self.failed = true;
                return atom;
            }
            if (min > 1000 or max > 1000) {
                self.failed = true;
                return atom;
            }
        } else has = false;
        if (!has) return atom;
        var greedy = !self.ungreedy;
        if (self.peek() == '?') {
            greedy = !greedy;
            self.pos += 1;
        }
        if (self.peek() == '+') {
            self.failed = true;
            return atom;
        }
        var node = RegexNode{ .kind = .repeat, .min = min, .max = max, .greedy = greedy };
        if (!node.children.append(atom)) self.failed = true;
        return self.addNode(node);
    }
    fn classForEscape(self: *RegexParser, esc: u8) ?usize {
        var cls = RegexClass{};
        switch (esc) {
            'd' => cls.flags = 1,
            'D' => cls.flags = 2,
            'w' => cls.flags = 4,
            'W' => cls.flags = 8,
            's' => cls.flags = 16,
            'S' => cls.flags = 32,
            else => return null,
        }
        if (!self.classes.append(cls)) {
            self.failed = true;
            return null;
        }
        return self.classes.len - 1;
    }
    fn parseEscapeByte(self: *RegexParser) ?u8 {
        if (self.pos >= self.src.len) {
            self.failed = true;
            return null;
        }
        const esc = self.src[self.pos];
        self.pos += 1;
        switch (esc) {
            'n' => return '\n',
            'r' => return '\r',
            't' => return '\t',
            'f' => return 12,
            'v' => return 11,
            'a' => return 7,
            'x' => {
                if (self.pos < self.src.len and self.src[self.pos] == '{') {
                    var i = self.pos + 1;
                    var value: u32 = 0;
                    var digits: usize = 0;
                    while (i < self.src.len and self.src[i] != '}') : (i += 1) {
                        const d = hexDigit(self.src[i]) orelse {
                            self.failed = true;
                            return null;
                        };
                        value = value * 16 + d;
                        digits += 1;
                        if (value > 255) {
                            self.failed = true;
                            return null;
                        }
                    }
                    if (i >= self.src.len or digits == 0) {
                        self.failed = true;
                        return null;
                    }
                    self.pos = i + 1;
                    return @intCast(value);
                }
                if (self.pos + 2 > self.src.len) {
                    self.failed = true;
                    return null;
                }
                const hi = hexDigit(self.src[self.pos]) orelse {
                    self.failed = true;
                    return null;
                };
                const lo = hexDigit(self.src[self.pos + 1]) orelse {
                    self.failed = true;
                    return null;
                };
                self.pos += 2;
                return @intCast(hi * 16 + lo);
            },
            '0'...'7' => {
                var value: u32 = esc - '0';
                var count: usize = 1;
                while (count < 3 and self.pos < self.src.len and self.src[self.pos] >= '0' and self.src[self.pos] <= '7') : (count += 1) {
                    value = value * 8 + (self.src[self.pos] - '0');
                    self.pos += 1;
                }
                if (value > 255) {
                    self.failed = true;
                    return null;
                }
                return @intCast(value);
            },
            else => {
                const is_alpha = (esc >= 'a' and esc <= 'z') or (esc >= 'A' and esc <= 'Z');
                if (is_alpha) {
                    self.failed = true;
                    return null;
                }
                return esc;
            },
        }
    }
    fn addPosixClass(self: *RegexParser, cls: *RegexClass, name: []const u8) bool {
        const Range = struct { lo: u8, hi: u8 };
        const table = [_]struct { name: []const u8, ranges: []const Range, flags: u8 }{
            .{ .name = "alpha", .ranges = &.{ .{ .lo = 'A', .hi = 'Z' }, .{ .lo = 'a', .hi = 'z' } }, .flags = 0 },
            .{ .name = "alnum", .ranges = &.{ .{ .lo = '0', .hi = '9' }, .{ .lo = 'A', .hi = 'Z' }, .{ .lo = 'a', .hi = 'z' } }, .flags = 0 },
            .{ .name = "digit", .ranges = &.{.{ .lo = '0', .hi = '9' }}, .flags = 0 },
            .{ .name = "xdigit", .ranges = &.{ .{ .lo = '0', .hi = '9' }, .{ .lo = 'A', .hi = 'F' }, .{ .lo = 'a', .hi = 'f' } }, .flags = 0 },
            .{ .name = "upper", .ranges = &.{.{ .lo = 'A', .hi = 'Z' }}, .flags = 0 },
            .{ .name = "lower", .ranges = &.{.{ .lo = 'a', .hi = 'z' }}, .flags = 0 },
            .{ .name = "space", .ranges = &.{}, .flags = 16 },
            .{ .name = "blank", .ranges = &.{ .{ .lo = ' ', .hi = ' ' }, .{ .lo = '\t', .hi = '\t' } }, .flags = 0 },
            .{ .name = "cntrl", .ranges = &.{ .{ .lo = 0, .hi = 31 }, .{ .lo = 127, .hi = 127 } }, .flags = 0 },
            .{ .name = "print", .ranges = &.{.{ .lo = 32, .hi = 126 }}, .flags = 0 },
            .{ .name = "graph", .ranges = &.{.{ .lo = 33, .hi = 126 }}, .flags = 0 },
            .{ .name = "punct", .ranges = &.{ .{ .lo = 33, .hi = 47 }, .{ .lo = 58, .hi = 64 }, .{ .lo = 91, .hi = 96 }, .{ .lo = 123, .hi = 126 } }, .flags = 0 },
            .{ .name = "word", .ranges = &.{}, .flags = 4 },
        };
        for (table) |entry| {
            if (!eq(name, entry.name)) continue;
            cls.flags |= entry.flags;
            for (entry.ranges) |range| {
                if (!cls.ranges.append(.{ .lo = range.lo, .hi = range.hi })) self.failed = true;
            }
            return true;
        }
        return false;
    }
    fn parseClass(self: *RegexParser) usize {
        self.pos += 1;
        var cls = RegexClass{};
        if (self.peek() == '^') {
            cls.neg = true;
            self.pos += 1;
        }
        var first = true;
        while (self.pos < self.src.len) {
            if (self.src[self.pos] == ']' and !first) {
                self.pos += 1;
                if (!self.classes.append(cls)) self.failed = true;
                return self.addNode(.{ .kind = .class, .class_idx = self.classes.len - 1, .ci = self.ci });
            }
            first = false;
            if (self.pos + 1 < self.src.len and self.src[self.pos] == '[' and self.src[self.pos + 1] == ':') {
                var scan = self.pos + 2;
                if (scan < self.src.len and self.src[scan] == '^') {
                    self.failed = true;
                    cls.ranges.deinit();
                    return self.addNode(.{ .kind = .empty });
                }
                while (scan + 1 < self.src.len and !(self.src[scan] == ':' and self.src[scan + 1] == ']')) scan += 1;
                if (scan + 1 >= self.src.len) {
                    self.failed = true;
                    cls.ranges.deinit();
                    return self.addNode(.{ .kind = .empty });
                }
                const name = self.src[self.pos + 2 .. scan];
                if (!self.addPosixClass(&cls, name)) {
                    self.failed = true;
                    cls.ranges.deinit();
                    return self.addNode(.{ .kind = .empty });
                }
                self.pos = scan + 2;
                continue;
            }
            var ch: u8 = 0;
            if (self.src[self.pos] == '\\' and self.pos + 1 < self.src.len) {
                const esc = self.src[self.pos + 1];
                if (esc == 'd' or esc == 'D' or esc == 'w' or esc == 'W' or esc == 's' or esc == 'S') {
                    const flag: u8 = switch (esc) {
                        'd' => 1,
                        'D' => 2,
                        'w' => 4,
                        'W' => 8,
                        's' => 16,
                        else => 32,
                    };
                    cls.flags |= flag;
                    self.pos += 2;
                    continue;
                }
                self.pos += 1;
                ch = self.parseEscapeByte() orelse {
                    cls.ranges.deinit();
                    return self.addNode(.{ .kind = .empty });
                };
            } else {
                ch = self.src[self.pos];
                self.pos += 1;
            }
            if (self.pos + 1 < self.src.len and self.src[self.pos] == '-' and self.src[self.pos + 1] != ']') {
                self.pos += 1;
                var hi: u8 = 0;
                if (self.src[self.pos] == '\\' and self.pos + 1 < self.src.len) {
                    const esc = self.src[self.pos + 1];
                    if (esc == 'd' or esc == 'D' or esc == 'w' or esc == 'W' or esc == 's' or esc == 'S') {
                        self.failed = true;
                        cls.ranges.deinit();
                        return self.addNode(.{ .kind = .empty });
                    }
                    self.pos += 1;
                    hi = self.parseEscapeByte() orelse {
                        cls.ranges.deinit();
                        return self.addNode(.{ .kind = .empty });
                    };
                } else {
                    hi = self.src[self.pos];
                    self.pos += 1;
                }
                if (ch > hi) {
                    self.failed = true;
                    cls.ranges.deinit();
                    return self.addNode(.{ .kind = .empty });
                }
                if (!cls.ranges.append(.{ .lo = ch, .hi = hi })) self.failed = true;
            } else {
                if (!cls.ranges.append(.{ .lo = ch, .hi = ch })) self.failed = true;
            }
            if (cls.ranges.len > 4096) {
                self.failed = true;
                cls.ranges.deinit();
                return self.addNode(.{ .kind = .empty });
            }
        }
        self.failed = true;
        cls.ranges.deinit();
        return self.addNode(.{ .kind = .empty });
    }
    fn applyFlags(self: *RegexParser, flags: []const u8, negate: bool) bool {
        for (flags) |flag| {
            const value = !negate;
            switch (flag) {
                'i' => self.ci = value,
                'm' => self.multi = value,
                's' => self.dotall = value,
                'U' => self.ungreedy = value,
                'x' => self.free_spacing = value,
                else => return false,
            }
        }
        return true;
    }
    fn parseAtom(self: *RegexParser) usize {
        const ch = self.peek() orelse {
            self.failed = true;
            return self.addNode(.{ .kind = .empty });
        };
        if (ch == '(') {
            if (self.depth >= 128) {
                self.failed = true;
                return self.addNode(.{ .kind = .empty });
            }
            self.pos += 1;
            var capturing = true;
            const saved_ci = self.ci;
            const saved_dotall = self.dotall;
            const saved_multi = self.multi;
            const saved_ungreedy = self.ungreedy;
            const saved_spacing = self.free_spacing;
            if (self.peek() == '?') {
                self.pos += 1;
                const next = self.peek() orelse {
                    self.failed = true;
                    return self.addNode(.{ .kind = .empty });
                };
                if (next == ':' ) {
                    capturing = false;
                    self.pos += 1;
                } else if (next == '=' or next == '!' or next == '>' or next == '~') {
                    self.failed = true;
                    return self.addNode(.{ .kind = .empty });
                } else if (next == 'P' or next == '<') {
                    var scan = self.pos + 1;
                    if (next == 'P') {
                        if (scan >= self.src.len or self.src[scan] != '<') {
                            self.failed = true;
                            return self.addNode(.{ .kind = .empty });
                        }
                        scan += 1;
                    }
                    if (scan < self.src.len and (self.src[scan] == '=' or self.src[scan] == '!')) {
                        self.failed = true;
                        return self.addNode(.{ .kind = .empty });
                    }
                    const name_start = scan;
                    while (scan < self.src.len and self.src[scan] != '>') scan += 1;
                    if (scan >= self.src.len or scan == name_start) {
                        self.failed = true;
                        return self.addNode(.{ .kind = .empty });
                    }
                    for (self.src[name_start..scan]) |nc| {
                        const ok = (nc >= 'a' and nc <= 'z') or (nc >= 'A' and nc <= 'Z') or (nc >= '0' and nc <= '9') or nc == '_' or nc == '.';
                        if (!ok) {
                            self.failed = true;
                            return self.addNode(.{ .kind = .empty });
                        }
                    }
                    self.pos = scan + 1;
                } else {
                    capturing = false;
                    var scan = self.pos;
                    while (scan < self.src.len and self.src[scan] != ':' and self.src[scan] != ')' and self.src[scan] != '-') scan += 1;
                    if (scan >= self.src.len or scan == self.pos) {
                        self.failed = true;
                        return self.addNode(.{ .kind = .empty });
                    }
                    if (!self.applyFlags(self.src[self.pos..scan], false)) {
                        self.failed = true;
                        return self.addNode(.{ .kind = .empty });
                    }
                    if (self.src[scan] == '-') {
                        var end = scan + 1;
                        while (end < self.src.len and self.src[end] != ':' and self.src[end] != ')') end += 1;
                        if (end >= self.src.len or end == scan + 1) {
                            self.failed = true;
                            return self.addNode(.{ .kind = .empty });
                        }
                        if (!self.applyFlags(self.src[scan + 1 .. end], true)) {
                            self.failed = true;
                            return self.addNode(.{ .kind = .empty });
                        }
                        scan = end;
                    }
                    if (self.src[scan] == ')') {
                        self.pos = scan + 1;
                        return self.addNode(.{ .kind = .empty });
                    }
                    self.pos = scan + 1;
                }
            }
            var group_idx: usize = 0;
            if (capturing) {
                self.group_count += 1;
                group_idx = self.group_count;
                if (group_idx > 9) self.failed = true;
            }
            self.depth += 1;
            const inner = self.parseAlt();
            self.depth -= 1;
            self.ci = saved_ci;
            self.dotall = saved_dotall;
            self.multi = saved_multi;
            self.ungreedy = saved_ungreedy;
            self.free_spacing = saved_spacing;
            if (self.peek() != ')') {
                self.failed = true;
                return inner;
            }
            self.pos += 1;
            if (!capturing) return inner;
            var node = RegexNode{ .kind = .group, .group_idx = group_idx };
            if (!node.children.append(inner)) self.failed = true;
            return self.addNode(node);
        }
        if (ch == '[') return self.parseClass();
        if (ch == '.') {
            self.pos += 1;
            return self.addNode(.{ .kind = .any, .dotall = self.dotall });
        }
        if (ch == '^') {
            self.pos += 1;
            return self.addNode(.{ .kind = .bol, .multi = self.multi });
        }
        if (ch == '$') {
            self.pos += 1;
            return self.addNode(.{ .kind = .eol, .multi = self.multi });
        }
        if (ch == '\\') {
            if (self.pos + 1 >= self.src.len) {
                self.failed = true;
                self.pos += 1;
                return self.addNode(.{ .kind = .empty });
            }
            const esc = self.src[self.pos + 1];
            if (esc == 'Q') {
                self.pos += 2;
                var seq = RegexNode{ .kind = .seq };
                while (self.pos < self.src.len) {
                    if (self.src[self.pos] == '\\' and self.pos + 1 < self.src.len and self.src[self.pos + 1] == 'E') {
                        self.pos += 2;
                        break;
                    }
                    const literal = self.addNode(.{ .kind = .char, .ch = self.src[self.pos], .ci = self.ci });
                    if (!seq.children.append(literal)) self.failed = true;
                    self.pos += 1;
                }
                if (seq.children.len == 0) {
                    seq.children.deinit();
                    return self.addNode(.{ .kind = .empty });
                }
                if (seq.children.len == 1) {
                    const only = seq.children.slice()[0];
                    seq.children.deinit();
                    return only;
                }
                return self.addNode(seq);
            }
            self.pos += 1;
            if (self.classForEscape(esc)) |class_idx| {
                self.pos += 1;
                return self.addNode(.{ .kind = .class, .class_idx = class_idx, .ci = self.ci });
            }
            if (esc == 'b' or esc == 'B' or esc == 'A' or esc == 'z') {
                self.pos += 1;
                return switch (esc) {
                    'b' => self.addNode(.{ .kind = .word_boundary }),
                    'B' => self.addNode(.{ .kind = .not_word_boundary }),
                    'A' => self.addNode(.{ .kind = .bol }),
                    else => self.addNode(.{ .kind = .eol }),
                };
            }
            const byte = self.parseEscapeByte() orelse return self.addNode(.{ .kind = .empty });
            return self.addNode(.{ .kind = .char, .ch = byte, .ci = self.ci });
        }
        if (ch == '*' or ch == '+' or ch == '?') {
            self.failed = true;
            self.pos += 1;
            return self.addNode(.{ .kind = .empty });
        }
        self.pos += 1;
        return self.addNode(.{ .kind = .char, .ch = ch, .ci = self.ci });
    }
    fn deinit(self: *RegexParser) void {
        for (self.nodes.slice()) |*n| n.children.deinit();
        self.nodes.deinit();
        for (self.classes.slice()) |*cls| cls.ranges.deinit();
        self.classes.deinit();
    }
};
fn escapeChar(esc: u8) u8 {
    return switch (esc) {
        'n' => '\n',
        'r' => '\r',
        't' => '\t',
        'f' => 12,
        'v' => 11,
        '0' => 0,
        else => esc,
    };
}
const RegexInstKind = enum { char, any, class, split, jmp, save, bol, eol, match, word_boundary, not_word_boundary };
const RegexInst = struct {
    kind: RegexInstKind,
    ch: u8 = 0,
    class_idx: usize = 0,
    x: usize = 0,
    y: usize = 0,
    slot: usize = 0,
    ci: bool = false,
    dotall: bool = false,
    multi: bool = false,
};
const RegexProgram = struct {
    insts: Vec(RegexInst) = .{},
    classes: Vec(RegexClass) = .{},
    group_count: usize = 0,
    case_sensitive: bool = true,
    fn deinit(self: *RegexProgram) void {
        self.insts.deinit();
        for (self.classes.slice()) |*cls| cls.ranges.deinit();
        self.classes.deinit();
    }
};
const RegexCompiler = struct {
    parser: *RegexParser,
    prog: *RegexProgram,
    failed: bool = false,
    memory_failed: bool = false,
    calls: usize = 0,
    fn emit(self: *RegexCompiler, inst: RegexInst) usize {
        if (self.prog.insts.len > 100000) {
            self.failed = true;
            self.memory_failed = true;
            return 0;
        }
        if (!self.prog.insts.append(inst)) {
            self.failed = true;
            return 0;
        }
        return self.prog.insts.len - 1;
    }
    fn compileNode(self: *RegexCompiler, idx: usize) void {
        if (self.failed) return;
        self.calls += 1;
        if (self.calls > 200000) {
            self.failed = true;
            self.memory_failed = true;
            return;
        }
        const node = self.parser.nodes.slice()[idx];
        switch (node.kind) {
            .empty => {},
            .char => _ = self.emit(.{ .kind = .char, .ch = node.ch, .ci = node.ci }),
            .any => _ = self.emit(.{ .kind = .any, .dotall = node.dotall }),
            .class => _ = self.emit(.{ .kind = .class, .class_idx = node.class_idx, .ci = node.ci }),
            .bol => _ = self.emit(.{ .kind = .bol, .multi = node.multi }),
            .eol => _ = self.emit(.{ .kind = .eol, .multi = node.multi }),
            .word_boundary => _ = self.emit(.{ .kind = .word_boundary }),
            .not_word_boundary => _ = self.emit(.{ .kind = .not_word_boundary }),
            .seq => {
                for (node.children.slice()) |child| self.compileNode(child);
            },
            .group => {
                _ = self.emit(.{ .kind = .save, .slot = node.group_idx * 2 });
                self.compileNode(node.children.slice()[0]);
                _ = self.emit(.{ .kind = .save, .slot = node.group_idx * 2 + 1 });
            },
            .alt => {
                var jmp_fixups = Vec(usize){};
                defer jmp_fixups.deinit();
                for (node.children.slice(), 0..) |child, i| {
                    if (i + 1 < node.children.len) {
                        const split_pc = self.emit(.{ .kind = .split });
                        self.prog.insts.items.?[split_pc].x = self.prog.insts.len;
                        self.compileNode(child);
                        const jmp_pc = self.emit(.{ .kind = .jmp });
                        if (!jmp_fixups.append(jmp_pc)) self.failed = true;
                        self.prog.insts.items.?[split_pc].y = self.prog.insts.len;
                    } else {
                        self.compileNode(child);
                    }
                }
                for (jmp_fixups.slice()) |pc| {
                    self.prog.insts.items.?[pc].x = self.prog.insts.len;
                }
            },
            .repeat => {
                const child = node.children.slice()[0];
                var i: usize = 0;
                while (i < node.min) : (i += 1) self.compileNode(child);
                if (node.max < 0) {
                    if (node.min == 0) {
                        const split_pc = self.emit(.{ .kind = .split });
                        const body_start = self.prog.insts.len;
                        self.compileNode(child);
                        _ = self.emit(.{ .kind = .jmp, .x = split_pc });
                        const after = self.prog.insts.len;
                        if (node.greedy) {
                            self.prog.insts.items.?[split_pc].x = body_start;
                            self.prog.insts.items.?[split_pc].y = after;
                        } else {
                            self.prog.insts.items.?[split_pc].x = after;
                            self.prog.insts.items.?[split_pc].y = body_start;
                        }
                    } else {
                        const split_pc = self.emit(.{ .kind = .split });
                        const body_start = self.prog.insts.len;
                        self.compileNode(child);
                        _ = self.emit(.{ .kind = .jmp, .x = split_pc });
                        const after = self.prog.insts.len;
                        if (node.greedy) {
                            self.prog.insts.items.?[split_pc].x = body_start;
                            self.prog.insts.items.?[split_pc].y = after;
                        } else {
                            self.prog.insts.items.?[split_pc].x = after;
                            self.prog.insts.items.?[split_pc].y = body_start;
                        }
                    }
                } else {
                    const extra: usize = @intCast(node.max - @as(i64, @intCast(node.min)));
                    var splits = Vec(usize){};
                    defer splits.deinit();
                    var j: usize = 0;
                    while (j < extra) : (j += 1) {
                        const split_pc = self.emit(.{ .kind = .split });
                        if (!splits.append(split_pc)) self.failed = true;
                        const body_start = self.prog.insts.len;
                        if (node.greedy) {
                            self.prog.insts.items.?[split_pc].x = body_start;
                        } else {
                            self.prog.insts.items.?[split_pc].y = body_start;
                        }
                        self.compileNode(child);
                    }
                    const after = self.prog.insts.len;
                    for (splits.slice()) |pc| {
                        if (node.greedy) {
                            self.prog.insts.items.?[pc].y = after;
                        } else {
                            self.prog.insts.items.?[pc].x = after;
                        }
                    }
                }
            },
        }
    }
};
fn regexCompile(pattern: []const u8, case_sensitive: bool, prog: *RegexProgram, reason: *[]const u8) bool {
    reason.* = "syntaxError";
    if (pattern.len > 16384) {
        reason.* = "memoryLimitExceeded";
        return false;
    }
    var parser = RegexParser{ .src = pattern, .ci = !case_sensitive };
    defer parser.deinit();
    const root = parser.parseAlt();
    if (parser.failed or parser.pos != pattern.len) return false;
    prog.case_sensitive = case_sensitive;
    prog.group_count = parser.group_count;
    for (parser.classes.slice()) |cls| {
        var copy = RegexClass{ .neg = cls.neg, .flags = cls.flags };
        if (!copy.ranges.appendSlice(cls.ranges.slice())) {
            copy.ranges.deinit();
            reason.* = "memoryLimitExceeded";
            return false;
        }
        if (!prog.classes.append(copy)) {
            copy.ranges.deinit();
            reason.* = "memoryLimitExceeded";
            return false;
        }
    }
    var compiler = RegexCompiler{ .parser = &parser, .prog = prog };
    _ = compiler.emit(.{ .kind = .save, .slot = 0 });
    compiler.compileNode(root);
    _ = compiler.emit(.{ .kind = .save, .slot = 1 });
    _ = compiler.emit(.{ .kind = .match });
    if (compiler.failed) {
        if (compiler.memory_failed) reason.* = "memoryLimitExceeded";
        return false;
    }
    return true;
}
fn regexClassMatches(cls: *const RegexClass, ch_in: u8, case_sensitive: bool) bool {
    var matched = false;
    const candidates = [_]u8{ ch_in, if (ch_in >= 'a' and ch_in <= 'z') ch_in - 32 else if (ch_in >= 'A' and ch_in <= 'Z') ch_in + 32 else ch_in };
    const count: usize = if (case_sensitive) 1 else 2;
    var ci: usize = 0;
    while (ci < count) : (ci += 1) {
        const ch = candidates[ci];
        for (cls.ranges.slice()) |range| {
            if (ch >= range.lo and ch <= range.hi) matched = true;
        }
    }
    const is_digit = ch_in >= '0' and ch_in <= '9';
    const is_word = is_digit or (ch_in >= 'a' and ch_in <= 'z') or (ch_in >= 'A' and ch_in <= 'Z') or ch_in == '_';
    const is_space = ch_in == ' ' or ch_in == '\t' or ch_in == '\n' or ch_in == '\r' or ch_in == 12 or ch_in == 11;
    if ((cls.flags & 1) != 0 and is_digit) matched = true;
    if ((cls.flags & 2) != 0 and !is_digit) matched = true;
    if ((cls.flags & 4) != 0 and is_word) matched = true;
    if ((cls.flags & 8) != 0 and !is_word) matched = true;
    if ((cls.flags & 16) != 0 and is_space) matched = true;
    if ((cls.flags & 32) != 0 and !is_space) matched = true;
    if (cls.neg) return !matched;
    return matched;
}
const RegexThread = struct {
    pc: usize,
    caps: [20]i64,
};

fn isWordByte(ch: u8) bool {
    return (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '_';
}
fn regexAddThread(prog: *const RegexProgram, list: *Vec(RegexThread), visited: *Vec(bool), pc_in: usize, pos: usize, text: []const u8, caps_in: [20]i64) bool {
    var stack = Vec(RegexThread){};
    defer stack.deinit();
    if (!stack.append(.{ .pc = pc_in, .caps = caps_in })) return false;
    while (stack.len > 0) {
        const thread = stack.slice()[stack.len - 1];
        stack.len -= 1;
        if (thread.pc >= prog.insts.len) continue;
        if (visited.slice()[thread.pc]) continue;
        visited.items.?[thread.pc] = true;
        const inst = prog.insts.slice()[thread.pc];
        switch (inst.kind) {
            .jmp => {
                if (!stack.append(.{ .pc = inst.x, .caps = thread.caps })) return false;
            },
            .split => {
                if (!stack.append(.{ .pc = inst.y, .caps = thread.caps })) return false;
                if (!stack.append(.{ .pc = inst.x, .caps = thread.caps })) return false;
            },
            .save => {
                var caps = thread.caps;
                if (inst.slot < 20) caps[inst.slot] = @intCast(pos);
                visited.items.?[thread.pc] = false;
                if (!stack.append(.{ .pc = thread.pc + 1, .caps = caps })) return false;
            },
            .bol => {
                if (pos == 0 or (inst.multi and pos > 0 and text[pos - 1] == '\n')) {
                    if (!stack.append(.{ .pc = thread.pc + 1, .caps = thread.caps })) return false;
                }
            },
            .eol => {
                if (pos == text.len or (inst.multi and pos < text.len and text[pos] == '\n')) {
                    if (!stack.append(.{ .pc = thread.pc + 1, .caps = thread.caps })) return false;
                }
            },
            .word_boundary, .not_word_boundary => {
                const before_word = pos > 0 and isWordByte(text[pos - 1]);
                const after_word = pos < text.len and isWordByte(text[pos]);
                const boundary = before_word != after_word;
                if (boundary == (inst.kind == .word_boundary)) {
                    if (!stack.append(.{ .pc = thread.pc + 1, .caps = thread.caps })) return false;
                }
            },
            else => {
                if (!list.append(thread)) return false;
            },
        }
    }
    return true;
}
fn regexSearch(prog: *const RegexProgram, text: []const u8, out_caps: *[20]i64) bool {
    if (text.len > 16384) return false;
    for (out_caps) |*cap| cap.* = -1;
    var clist = Vec(RegexThread){};
    defer clist.deinit();
    var nlist = Vec(RegexThread){};
    defer nlist.deinit();
    var matched = false;
    var match_caps: [20]i64 = @splat(-1);
    var visited = Vec(bool){};
    defer visited.deinit();
    var visited_next = Vec(bool){};
    defer visited_next.deinit();
    {
        var i: usize = 0;
        while (i < prog.insts.len) : (i += 1) {
            if (!visited.append(false)) return false;
            if (!visited_next.append(false)) return false;
        }
    }
    var pos: usize = 0;
    while (pos <= text.len) : (pos += 1) {
        if (!matched) {
            for (visited.slice()) |*flag| flag.* = false;
            for (clist.slice()) |thread| visited.items.?[thread.pc] = true;
            const caps: [20]i64 = @splat(-1);
            if (!regexAddThread(prog, &clist, &visited, 0, pos, text, caps)) return false;
        }
        for (visited_next.slice()) |*flag| flag.* = false;
        nlist.clear();
        var thread_idx: usize = 0;
        while (thread_idx < clist.len) : (thread_idx += 1) {
            const thread = clist.slice()[thread_idx];
            const inst = prog.insts.slice()[thread.pc];
            if (inst.kind == .match) {
                matched = true;
                match_caps = thread.caps;
                break;
            }
            if (pos >= text.len) continue;
            const ch = text[pos];
            var hit = false;
            if (inst.kind == .char) {
                hit = if (!inst.ci) ch == inst.ch else lowerCh(ch) == lowerCh(inst.ch);
            } else if (inst.kind == .any) {
                hit = inst.dotall or ch != '\n';
            } else if (inst.kind == .class) {
                hit = regexClassMatches(&prog.classes.slice()[inst.class_idx], ch, !inst.ci);
            }
            if (hit) {
                if (!regexAddThread(prog, &nlist, &visited_next, thread.pc + 1, pos + 1, text, thread.caps)) return false;
            }
        }
        const tmp = clist;
        clist = nlist;
        nlist = tmp;
        if (matched and clist.len == 0) break;
        if (!matched and clist.len == 0 and pos == text.len) break;
    }
    if (matched) {
        out_caps.* = match_caps;
        return true;
    }
    return false;
}
fn regexMatchesText(pattern: []const u8, text: []const u8, case_sensitive: bool, out_caps: ?*[20]i64) bool {
    var prog = RegexProgram{};
    defer prog.deinit();
    var reason: []const u8 = "syntaxError";
    if (!regexCompile(pattern, case_sensitive, &prog, &reason)) return false;
    var caps: [20]i64 = @splat(-1);
    const hit = regexSearch(&prog, text, &caps);
    if (hit) {
        if (out_caps) |oc| oc.* = caps;
    }
    return hit;
}
export fn if_ea_dnr_is_regex_supported(regex: ?CZ, case_sensitive: bool, out_supported: *bool, out_reason: *?Z) callconv(.c) c_int {
    out_supported.* = false;
    out_reason.* = null;
    var prog = RegexProgram{};
    defer prog.deinit();
    var reason: []const u8 = "syntaxError";
    if (regexCompile(sl(regex), case_sensitive, &prog, &reason)) {
        out_supported.* = true;
        return abi.OK;
    }
    return setOutZ(out_reason, reason);
}
export fn if_ea_dnr_regex_matches(regex: ?CZ, text: ?CZ, case_sensitive: bool) callconv(.c) bool {
    return regexMatchesText(sl(regex), sl(text), case_sensitive, null);
}
fn urlFilterMatchFrom(filter: []const u8, url: []const u8, start: usize, right_anchor: bool, case_sensitive: bool, steps: *usize) bool {
    var pi: usize = 0;
    var ti: usize = start;
    var star_p: ?usize = null;
    var star_t: usize = start;
    while (ti < url.len) {
        steps.* += 1;
        if (steps.* > 200000) return false;
        if (pi >= filter.len) {
            return !right_anchor;
        }
        const fc = filter[pi];
        if (fc == '*') {
            while (pi < filter.len and filter[pi] == '*') pi += 1;
            if (pi >= filter.len) return true;
            star_p = pi;
            star_t = ti;
            continue;
        }
        var hit = false;
        if (fc == '^') {
            const ch = url[ti];
            hit = !((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '_' or ch == '-' or ch == '.' or ch == '%');
        } else {
            hit = if (case_sensitive) url[ti] == fc else lowerCh(url[ti]) == lowerCh(fc);
        }
        if (hit) {
            pi += 1;
            ti += 1;
            continue;
        }
        if (star_p) |sp| {
            pi = sp;
            star_t += 1;
            ti = star_t;
            continue;
        }
        return false;
    }
    while (pi < filter.len and filter[pi] == '*') pi += 1;
    if (pi < filter.len and filter[pi] == '^' and pi == filter.len - 1) pi += 1;
    if (pi < filter.len) {
        var rest_all_star = true;
        var q = pi;
        while (q < filter.len) : (q += 1) {
            if (filter[q] != '*') rest_all_star = false;
        }
        if (!rest_all_star) return false;
        pi = filter.len;
    }
    if (right_anchor) return pi >= filter.len and ti >= url.len;
    return pi >= filter.len;
}
fn urlHostRange(url: []const u8) struct { start: usize, end: usize } {
    var start: usize = 0;
    if (indexOf(url, "://")) |p| start = p + 3;
    var auth_end = url.len;
    var i = start;
    while (i < url.len) : (i += 1) {
        if (url[i] == '/' or url[i] == '?' or url[i] == '#') {
            auth_end = i;
            break;
        }
    }
    var host_start = start;
    i = start;
    while (i < auth_end) : (i += 1) {
        if (url[i] == '@') host_start = i + 1;
    }
    if (host_start < auth_end and url[host_start] == '[') {
        var j = host_start + 1;
        while (j < auth_end and url[j] != ']') j += 1;
        if (j < auth_end) return .{ .start = host_start, .end = j + 1 };
        return .{ .start = host_start, .end = auth_end };
    }
    var end = auth_end;
    i = host_start;
    while (i < auth_end) : (i += 1) {
        if (url[i] == ':') {
            end = i;
            break;
        }
    }
    return .{ .start = host_start, .end = end };
}
fn urlFilterMatches(filter_in: []const u8, url: []const u8, case_sensitive: bool) bool {
    if (filter_in.len > 2048 or url.len > 16384) return false;
    var filter = filter_in;
    var left_anchor = false;
    var domain_anchor = false;
    var right_anchor = false;
    if (startsWith(filter, "||")) {
        domain_anchor = true;
        filter = filter[2..];
    } else if (startsWith(filter, "|")) {
        left_anchor = true;
        filter = filter[1..];
    }
    if (filter.len > 0 and filter[filter.len - 1] == '|') {
        right_anchor = true;
        filter = filter[0 .. filter.len - 1];
    }
    var steps: usize = 0;
    if (domain_anchor) {
        const host = urlHostRange(url);
        if (urlFilterMatchFrom(filter, url, host.start, right_anchor, case_sensitive, &steps)) return true;
        var i = host.start;
        while (i < host.end) : (i += 1) {
            if (url[i] == '.') {
                if (urlFilterMatchFrom(filter, url, i + 1, right_anchor, case_sensitive, &steps)) return true;
            }
        }
        return false;
    }
    if (left_anchor) {
        return urlFilterMatchFrom(filter, url, 0, right_anchor, case_sensitive, &steps);
    }
    var start: usize = 0;
    while (start <= url.len) : (start += 1) {
        if (steps > 200000) return false;
        if (urlFilterMatchFrom(filter, url, start, right_anchor, case_sensitive, &steps)) return true;
    }
    return false;
}
export fn if_ea_dnr_url_filter_matches(filter: ?CZ, url: ?CZ, case_sensitive: bool) callconv(.c) bool {
    return urlFilterMatches(sl(filter), sl(url), case_sensitive);
}
fn hostOf(url: []const u8) []const u8 {
    const range = urlHostRange(url);
    return url[range.start..range.end];
}
fn domainInList(host: []const u8, list: *const Vec(Z)) bool {
    for (list.slice()) |domain| {
        const d = sl(domain);
        if (ciEq(host, d)) return true;
        if (host.len > d.len and ciEq(host[host.len - d.len ..], d) and host[host.len - d.len - 1] == '.') return true;
    }
    return false;
}
const multi_suffixes = [_][]const u8{
        "ac.ae", "ac.cn", "ac.cr", "ac.cy", "ac.fj", "ac.id",
        "ac.il", "ac.in", "ac.ir", "ac.jp", "ac.ke", "ac.kr",
        "ac.ma", "ac.mz", "ac.ni", "ac.nz", "ac.pa", "ac.ru",
        "ac.th", "ac.tz", "ac.ug", "ac.uk", "ac.za", "ac.zm",
        "ac.zw", "ad.jp", "aero.mv", "afraid.org", "ah.cn", "alwaysdata.net",
        "appspot.com", "art.br", "art.dz", "arts.ro", "asn.au", "azurewebsites.net",
        "bel.tr", "bitbucket.io", "biz.cy", "biz.mv", "biz.pl", "biz.tr",
        "biz.vn", "bj.cn", "blogspot.com", "busan.kr", "chungbuk.kr", "chungnam.kr",
        "cloudfront.net", "club.tw", "co.ao", "co.at", "co.cr", "co.gy",
        "co.hu", "co.id", "co.il", "co.in", "co.ir", "co.jp",
        "co.ke", "co.kr", "co.ma", "co.mz", "co.nz", "co.th",
        "co.tt", "co.tz", "co.ug", "co.uk", "co.za", "co.zm",
        "co.zw", "codepen.io", "codesandbox.io", "com.ae", "com.af", "com.am",
        "com.ar", "com.at", "com.au", "com.az", "com.bd", "com.be",
        "com.bg", "com.bn", "com.bo", "com.br", "com.bs", "com.bt",
        "com.by", "com.bz", "com.ch", "com.cn", "com.co", "com.cu",
        "com.cy", "com.cz", "com.dk", "com.do", "com.dz", "com.ec",
        "com.ee", "com.eg", "com.es", "com.et", "com.fi", "com.fj",
        "com.ge", "com.gh", "com.gr", "com.gt", "com.gu", "com.gy",
        "com.hk", "com.hn", "com.hr", "com.hu", "com.ie", "com.iq",
        "com.is", "com.jm", "com.jo", "com.kh", "com.kw", "com.kz",
        "com.la", "com.lb", "com.lk", "com.lt", "com.lv", "com.ly",
        "com.md", "com.mm", "com.mt", "com.mv", "com.mx", "com.my",
        "com.nc", "com.ng", "com.ni", "com.nl", "com.no", "com.np",
        "com.pa", "com.pe", "com.pf", "com.pg", "com.ph", "com.pk",
        "com.pl", "com.pr", "com.pt", "com.py", "com.qa", "com.ro",
        "com.rs", "com.ru", "com.sa", "com.sb", "com.sd", "com.se",
        "com.sg", "com.sk", "com.sr", "com.sv", "com.tn", "com.tr",
        "com.tt", "com.tw", "com.ua", "com.uy", "com.uz", "com.ve",
        "com.vn", "com.vu", "com.zm", "cq.cn", "daegu.kr", "daejeon.kr",
        "deno.dev", "desa.id", "dreamwidth.org", "duckdns.org", "dyndns.org", "ebiz.tw",
        "eco.br", "ed.ao", "ed.cr", "ed.jp", "edu.af", "edu.am",
        "edu.ar", "edu.au", "edu.az", "edu.bd", "edu.bn", "edu.bo",
        "edu.br", "edu.bs", "edu.bt", "edu.by", "edu.bz", "edu.cn",
        "edu.co", "edu.cu", "edu.do", "edu.dz", "edu.ec", "edu.eg",
        "edu.es", "edu.et", "edu.fj", "edu.ge", "edu.gh", "edu.gr",
        "edu.gt", "edu.gu", "edu.gy", "edu.hk", "edu.hn", "edu.in",
        "edu.iq", "edu.jm", "edu.jo", "edu.kh", "edu.kw", "edu.kz",
        "edu.la", "edu.lb", "edu.lk", "edu.ly", "edu.md", "edu.mm",
        "edu.mt", "edu.mv", "edu.mx", "edu.my", "edu.mz", "edu.ng",
        "edu.ni", "edu.np", "edu.pa", "edu.pe", "edu.pf", "edu.pg",
        "edu.ph", "edu.pk", "edu.pl", "edu.pr", "edu.pt", "edu.py",
        "edu.qa", "edu.ru", "edu.sa", "edu.sb", "edu.sd", "edu.sg",
        "edu.sr", "edu.sv", "edu.tn", "edu.tr", "edu.tt", "edu.tw",
        "edu.ua", "edu.uy", "edu.uz", "edu.ve", "edu.vn", "edu.vu",
        "edu.za", "edu.zm", "ekloges.cy", "emp.br", "eng.br", "es.kr",
        "esp.br", "etc.br", "far.br", "fi.cr", "firebaseapp.com", "firm.in",
        "firm.ro", "fj.cn", "fly.dev", "fm.br", "framer.website", "g12.br",
        "game.tw", "gangwon.kr", "gc.ca", "gd.cn", "geek.nz", "gen.in",
        "gen.nz", "gg.br", "gitbook.io", "github.io", "gitlab.io", "glitch.me",
        "go.cr", "go.id", "go.jp", "go.ke", "go.kr", "go.th",
        "go.tz", "go.ug", "gob.ar", "gob.bo", "gob.cl", "gob.do",
        "gob.ec", "gob.es", "gob.gt", "gob.hn", "gob.mx", "gob.ni",
        "gob.pa", "gob.pe", "gob.sv", "gob.ve", "gov.ae", "gov.af",
        "gov.am", "gov.ar", "gov.au", "gov.az", "gov.bd", "gov.bn",
        "gov.br", "gov.bs", "gov.bt", "gov.by", "gov.bz", "gov.ca",
        "gov.cl", "gov.cn", "gov.co", "gov.cu", "gov.cy", "gov.do",
        "gov.dz", "gov.eg", "gov.et", "gov.fj", "gov.ge", "gov.gh",
        "gov.gr", "gov.gu", "gov.gy", "gov.hk", "gov.il", "gov.in",
        "gov.iq", "gov.ir", "gov.jm", "gov.jo", "gov.kh", "gov.kw",
        "gov.kz", "gov.la", "gov.lb", "gov.lk", "gov.ly", "gov.ma",
        "gov.md", "gov.mm", "gov.mt", "gov.mv", "gov.my", "gov.mz",
        "gov.ng", "gov.np", "gov.pf", "gov.pg", "gov.ph", "gov.pk",
        "gov.pl", "gov.pr", "gov.pt", "gov.py", "gov.qa", "gov.ru",
        "gov.sa", "gov.sb", "gov.sd", "gov.sg", "gov.sr", "gov.tn",
        "gov.tr", "gov.tt", "gov.tw", "gov.ua", "gov.uk", "gov.uz",
        "gov.vn", "gov.vu", "gov.za", "gov.zm", "gov.zw", "gr.jp",
        "gradio.app", "gs.cn", "gub.uy", "gv.ao", "gwangju.kr", "gx.cn",
        "gyeongbuk.kr", "gyeonggi.kr", "gyeongnam.kr", "gz.cn", "ha.cn", "hb.cn",
        "he.cn", "health.vn", "herokuapp.com", "hf.space", "hi.cn", "hk.cn",
        "hl.cn", "hn.cn", "hopto.org", "hotel.tz", "hs.kr", "i.ph",
        "id.au", "id.ir", "idf.il", "idv.hk", "idv.tw", "imb.br",
        "in.th", "in.ua", "incheon.kr", "ind.br", "ind.in", "ind.tn",
        "inf.br", "inf.cu", "info.az", "info.hu", "info.ke", "info.md",
        "info.mv", "info.pl", "info.ro", "info.sd", "info.tr", "info.tz",
        "info.vn", "int.ar", "int.pt", "int.ru", "intl.tn", "isla.pr",
        "it.ao", "jeju.kr", "jeonbuk.kr", "jeonnam.kr", "jl.cn", "jor.br",
        "js.cn", "jsfiddle.net", "jus.br", "jx.cn", "k12.il",
        "k12.jp", "k12.tr", "kg.kr", "kiwi.nz", "leg.br", "lel.br",
        "lg.jp", "livejournal.com", "ln.cn", "ltd.cy", "ltd.uk", "maori.nz",
        "mat.br", "me.ke", "me.tz", "me.uk", "med.br", "med.ly",
        "med.sa", "med.sd", "mi.th", "mil.ae", "mil.ar", "mil.az",
        "mil.bo", "mil.br", "mil.by", "mil.cl", "mil.cn", "mil.co",
        "mil.do", "mil.ec", "mil.eg", "mil.et", "mil.fj", "mil.gh",
        "mil.gt", "mil.id", "mil.in", "mil.iq", "mil.jm", "mil.jo",
        "mil.kh", "mil.kr", "mil.kz", "mil.mv", "mil.my", "mil.nz",
        "mil.pe", "mil.pg", "mil.ph", "mil.py", "mil.qa", "mil.ru",
        "mil.tn", "mil.tr", "mil.tt", "mil.tw", "mil.tz", "mil.uy",
        "mil.ve", "mil.za", "mil.zw", "mo.cn", "mobi.ke", "mobi.tz",
        "mod.uk", "ms.kr", "muni.il", "mus.br", "museum.mv", "my.id",
        "myftp.org", "myshopify.com", "name.az", "name.cy", "name.fj", "name.mv",
        "name.my", "name.vn", "nat.tn", "ne.jp", "ne.ke", "ne.kr",
        "ne.tz", "ne.ug", "neocities.org", "net.ae", "net.af", "net.am",
        "net.ar", "net.au", "net.az", "net.bd", "net.bn", "net.bo",
        "net.br", "net.bs", "net.bt", "net.by", "net.bz", "net.cn",
        "net.co", "net.cu", "net.cy", "net.do", "net.dz", "net.ec",
        "net.eg", "net.et", "net.fj", "net.ge", "net.gh", "net.gr",
        "net.gt", "net.gu", "net.gy", "net.hk", "net.hn", "net.id",
        "net.il", "net.in", "net.iq", "net.ir", "net.jm", "net.jo",
        "net.kh", "net.kw", "net.kz", "net.la", "net.lb", "net.lk",
        "net.ly", "net.ma", "net.md", "net.mm", "net.mt", "net.mv",
        "net.mx", "net.my", "net.ng", "net.ni", "net.np", "net.nz",
        "net.pa", "net.pe", "net.pf", "net.pg", "net.ph", "net.pk",
        "net.pl", "net.pr", "net.pt", "net.py", "net.qa", "net.ru",
        "net.sa", "net.sb", "net.sd", "net.sg", "net.sr", "net.th",
        "net.tn", "net.tr", "net.tt", "net.tw", "net.ua", "net.uk",
        "net.uy", "net.uz", "net.ve", "net.vn", "net.vu", "net.za",
        "net.zm", "netlify.app", "nhs.uk", "nic.in", "nm.cn", "no-ip.org",
        "nom.co", "nom.es", "nom.ni", "nom.pe", "nom.ro", "nome.pt",
        "not.br", "notion.site", "nt.ro", "nts.br", "nx.cn", "observablehq.com",
        "odo.br", "og.ao", "onrender.com", "or.cr", "or.id", "or.jp",
        "or.ke", "or.kr", "or.th", "or.tz", "or.ug", "org.ae",
        "org.af", "org.am", "org.ar", "org.au", "org.az", "org.bd",
        "org.bn", "org.bo", "org.br", "org.bs", "org.bt", "org.by",
        "org.bz", "org.cn", "org.co", "org.cu", "org.cy", "org.do",
        "org.dz", "org.ec", "org.eg", "org.es", "org.et", "org.fj",
        "org.ge", "org.gh", "org.gr", "org.gt", "org.gu", "org.gy",
        "org.hk", "org.hn", "org.hu", "org.il", "org.in", "org.iq",
        "org.ir", "org.jm", "org.jo", "org.kh", "org.kw", "org.kz",
        "org.la", "org.lb", "org.lk", "org.ly", "org.ma", "org.md",
        "org.mm", "org.mt", "org.mv", "org.mx", "org.my", "org.mz",
        "org.ng", "org.ni", "org.np", "org.nz", "org.pa", "org.pe",
        "org.pf", "org.pg", "org.ph", "org.pk", "org.pl", "org.pr",
        "org.pt", "org.py", "org.qa", "org.ro", "org.ru", "org.sa",
        "org.sb", "org.sd", "org.sg", "org.sr", "org.sv", "org.tn",
        "org.tr", "org.tt", "org.tw", "org.ua", "org.uk", "org.uy",
        "org.uz", "org.ve", "org.vn", "org.vu", "org.za", "org.zm",
        "org.zw", "pages.dev", "parliament.cy", "pb.ao", "pe.kr", "per.kh",
        "per.sg", "plc.ly", "plc.uk", "police.uk", "ponpes.id", "pp.az",
        "pp.ru", "ppg.br", "press.cy", "press.ma", "priv.hu", "pro.az",
        "pro.br", "pro.cy", "pro.ec", "pro.mv", "pro.vn", "prof.pr",
        "psc.br", "psi.br", "pub.sa", "publ.pt", "pythonanywhere.com", "qh.cn",
        "qsl.br", "r2.dev", "railway.app", "re.kr", "readthedocs.io", "rec.br",
        "rec.ro", "red.sv", "repl.co", "replit.dev", "res.in",
        "sa.cr", "sc.cn", "sc.ke", "sc.kr", "sc.ug", "sch.ae",
        "sch.id", "sch.ir", "sch.jo", "sch.lk", "sch.ly", "sch.ng",
        "sch.qa", "sch.sa", "sch.uk", "sch.zm", "school.fj", "school.nz",
        "sci.eg", "sd.cn", "sejong.kr", "seoul.kr", "servegame.com", "sh.cn",
        "sld.pa", "slg.br", "sn.cn", "soc.dz", "sourceforge.io", "sport.hu",
        "squarespace.com", "srv.br", "stackblitz.io", "store.ro", "streamlit.app", "surge.sh",
        "sx.cn", "tj.cn", "tm.hu", "tm.ro", "tmp.br", "trd.br",
        "tumblr.com", "tur.ar", "tur.br", "tv.br", "tv.sd", "tv.tz",
        "tw.cn", "typepad.com", "ulsan.kr", "vercel.app", "vet.br", "vlog.br",
        "web.app", "web.do", "web.id", "web.za", "webflow.io", "wiki.br",
        "wixsite.com", "wordpress.com", "workers.dev", "www.ro", "xj.cn", "xz.cn",
        "yn.cn", "zapto.org", "zj.cn", "zlg.br",
};
const extra_suffixes = [_][]const u8{ "de.com", "dreamhosters.com", "eu.org", "pantheonsite.io", "uk.com", "us.com" };
fn isMultiSuffix(suffix2: []const u8) bool {
    for (extra_suffixes) |cand| {
        if (ciEq(suffix2, cand)) return true;
    }
    var lo: usize = 0;
    var hi: usize = multi_suffixes.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        var cmp: i32 = 0;
        const cand = multi_suffixes[mid];
        const n = @min(cand.len, suffix2.len);
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const a = lowerCh(suffix2[i]);
            const b = cand[i];
            if (a != b) {
                cmp = if (a < b) -1 else 1;
                break;
            }
        }
        if (cmp == 0) {
            if (suffix2.len == cand.len) return true;
            cmp = if (suffix2.len < cand.len) -1 else 1;
        }
        if (cmp < 0) {
            hi = mid;
        } else {
            lo = mid + 1;
        }
    }
    return false;
}
fn labelCount(host: []const u8) usize {
    var n: usize = 1;
    for (host) |ch| {
        if (ch == '.') n += 1;
    }
    return n;
}
fn suffixLabels(host: []const u8, count: usize) []const u8 {
    var seen: usize = 0;
    var i = host.len;
    while (i > 0) {
        i -= 1;
        if (host[i] == '.') {
            seen += 1;
            if (seen == count) return host[i + 1 ..];
        }
    }
    return host;
}
fn isWildcardSuffixBase(base: []const u8) bool {
    const bases = [_][]const u8{ "bd", "ck", "er", "fk", "jm", "kh", "mm", "np", "pg", "sch.uk", "kawasaki.jp", "kitakyushu.jp", "kobe.jp", "nagoya.jp", "sapporo.jp", "sendai.jp", "yokohama.jp" };
    for (bases) |b| {
        if (ciEq(base, b)) return true;
    }
    return false;
}
fn suffixExceptionLabels(host: []const u8) usize {
    if (labelCount(host) >= 2 and ciEq(suffixLabels(host, 2), "www.ck")) return 1;
    const exceptions = [_][]const u8{ "city.kawasaki.jp", "city.kitakyushu.jp", "city.kobe.jp", "city.nagoya.jp", "city.sapporo.jp", "city.sendai.jp", "city.yokohama.jp" };
    if (labelCount(host) >= 3) {
        for (exceptions) |e| {
            if (ciEq(suffixLabels(host, 3), e)) return 2;
        }
    }
    return 0;
}
fn isThreeLabelSuffix(suffix3: []const u8) bool {
    const table = [_][]const u8{ "s3.amazonaws.com" };
    for (table) |t| {
        if (ciEq(suffix3, t)) return true;
    }
    if (ciEq(suffixLabels(suffix3, 1), "us")) {
        const first = suffix3[0 .. suffix3.len - suffixLabels(suffix3, 2).len - 1];
        if (ciEq(first, "k12") or ciEq(first, "lib") or ciEq(first, "cc") or ciEq(first, "pvt")) return true;
    }
    return false;
}
fn publicSuffixLabels(host: []const u8) usize {
    const labels = labelCount(host);
    if (labels <= 1) return labels;
    const exception_labels = suffixExceptionLabels(host);
    if (exception_labels != 0) return exception_labels;
    if (labels >= 3 and isThreeLabelSuffix(suffixLabels(host, 3))) return 3;
    if (labels >= 3 and isWildcardSuffixBase(suffixLabels(host, 2))) return 3;
    if (labels >= 2 and isWildcardSuffixBase(suffixLabels(host, 1))) return 2;
    if (labels >= 2 and isMultiSuffix(suffixLabels(host, 2))) return 2;
    return 1;
}
fn registrableDomain(host_in: []const u8) []const u8 {
    var host = host_in;
    if (host.len > 0 and host[host.len - 1] == '.') host = host[0 .. host.len - 1];
    if (host.len == 0) return host;
    if (host[0] == '[') return host;
    if (ciEq(host, "localhost")) return host;
    var ip_like = true;
    var has_digit = false;
    for (host) |ch| {
        if (ch >= '0' and ch <= '9') {
            has_digit = true;
        } else if (ch != '.') ip_like = false;
    }
    if (ip_like and has_digit) return host;
    if (indexOf(host, "..") != null or host[0] == '.') return host;
    const labels = labelCount(host);
    if (labels <= 1) return host;
    const suffix_len = publicSuffixLabels(host);
    if (labels <= suffix_len) return host;
    return suffixLabels(host, suffix_len + 1);
}
fn validHostForSuffix(h: []const u8) bool {
    if (h.len == 0 or h.len > 253) return false;
    if (h[0] == '[') return h[h.len - 1] == ']';
    var label_len: usize = 0;
    var label_first: u8 = 0;
    var label_last: u8 = 0;
    for (h, 0..) |ch, i| {
        if (ch <= 0x20 or ch == 0x7f or ch == ':' or ch == '/' or ch == '?' or ch == '#' or ch == '@' or ch == '[' or ch == ']' or ch == '_' or ch == '*') return false;
        if (ch == '.') {
            if (label_len == 0 and i != h.len - 1) return false;
            if (label_len > 0 and label_first < 0x80 and !((label_first >= 'a' and label_first <= 'z') or (label_first >= 'A' and label_first <= 'Z') or (label_first >= '0' and label_first <= '9'))) return false;
            if (label_len > 0 and label_last < 0x80 and !((label_last >= 'a' and label_last <= 'z') or (label_last >= 'A' and label_last <= 'Z') or (label_last >= '0' and label_last <= '9'))) return false;
            label_len = 0;
        } else {
            if (label_len == 0) label_first = ch;
            label_last = ch;
            label_len += 1;
            if (label_len > 63) return false;
        }
    }
    if (label_len > 0 and label_first < 0x80 and !((label_first >= 'a' and label_first <= 'z') or (label_first >= 'A' and label_first <= 'Z') or (label_first >= '0' and label_first <= '9'))) return false;
    if (label_len > 0 and label_last < 0x80 and !((label_last >= 'a' and label_last <= 'z') or (label_last >= 'A' and label_last <= 'Z') or (label_last >= '0' and label_last <= '9'))) return false;
    return true;
}
fn sameSite(a: []const u8, b: []const u8) bool {
    if (a.len == 0 or b.len == 0) return false;
    return ciEq(registrableDomain(a), registrableDomain(b));
}
const dnr_resource_type_names = [_][]const u8{ "main_frame", "sub_frame", "stylesheet", "script", "image", "font", "object", "xmlhttprequest", "ping", "csp_report", "media", "websocket", "webtransport", "webbundle", "other" };
const dnr_method_names = [_][]const u8{ "connect", "delete", "get", "head", "options", "patch", "post", "put", "other" };
fn dnrNameBit(names: []const []const u8, value: []const u8, case_insensitive: bool) u32 {
    for (names, 0..) |name, i| {
        const hit = if (case_insensitive) ciEq(name, value) else eq(name, value);
        if (hit) return @as(u32, 1) << @intCast(i);
    }
    return 0;
}
fn dnrListMask(names: []const []const u8, list: *const Vec(Z), case_insensitive: bool, fallback: *bool) u32 {
    var mask: u32 = 0;
    for (list.slice()) |entry| {
        const bit = dnrNameBit(names, sl(entry), case_insensitive);
        if (bit == 0) fallback.* = true;
        mask |= bit;
    }
    return mask;
}
fn dnrFilterLiteral(filter_in: []const u8) []const u8 {
    var filter = filter_in;
    if (startsWith(filter, "||")) {
        filter = filter[2..];
    } else if (startsWith(filter, "|")) {
        filter = filter[1..];
    }
    if (filter.len > 0 and filter[filter.len - 1] == '|') filter = filter[0 .. filter.len - 1];
    var best: []const u8 = "";
    var start: usize = 0;
    var i: usize = 0;
    while (i <= filter.len) : (i += 1) {
        if (i == filter.len or filter[i] == '*' or filter[i] == '^') {
            if (i - start > best.len) best = filter[start..i];
            start = i + 1;
        }
    }
    return best;
}

fn ciCompare(a: []const u8, b: []const u8) i32 {
    const n = @min(a.len, b.len);
    var i: usize = 0;
    while (i < n) : (i += 1) {
        const ca = lowerCh(a[i]);
        const cb = lowerCh(b[i]);
        if (ca != cb) return if (ca < cb) -1 else 1;
    }
    if (a.len == b.len) return 0;
    return if (a.len < b.len) -1 else 1;
}
fn sortedIdCopy(src: *const Vec(c_int), dst: *Vec(c_int)) bool {
    if (!dst.ensure(src.len)) return false;
    for (src.slice()) |id| {
        dst.items.?[dst.len] = id;
        dst.len += 1;
    }
    var gap: usize = dst.len / 2;
    while (gap > 0) : (gap /= 2) {
        var i: usize = gap;
        while (i < dst.len) : (i += 1) {
            const tmp = dst.slice()[i];
            var j = i;
            while (j >= gap and dst.slice()[j - gap] > tmp) : (j -= gap) dst.items.?[j] = dst.slice()[j - gap];
            dst.items.?[j] = tmp;
        }
    }
    return true;
}
fn sortedDomainCopy(src: *const Vec(Z), dst: *Vec(Z)) bool {
    if (!dst.ensure(src.len)) return false;
    for (src.slice()) |domain| {
        dst.items.?[dst.len] = domain;
        dst.len += 1;
    }
    var gap: usize = dst.len / 2;
    while (gap > 0) : (gap /= 2) {
        var i: usize = gap;
        while (i < dst.len) : (i += 1) {
            const tmp = dst.slice()[i];
            var j = i;
            while (j >= gap and ciCompare(sl(dst.slice()[j - gap]), sl(tmp)) > 0) : (j -= gap) dst.items.?[j] = dst.slice()[j - gap];
            dst.items.?[j] = tmp;
        }
    }
    return true;
}
fn idInSorted(list: *const Vec(c_int), id: c_int) bool {
    var lo: usize = 0;
    var hi: usize = list.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        const value = list.slice()[mid];
        if (value == id) return true;
        if (value < id) lo = mid + 1 else hi = mid;
    }
    return false;
}
fn domainInSorted(host: []const u8, list: *const Vec(Z)) bool {
    if (host.len == 0 or list.len == 0) return false;
    var start: usize = 0;
    while (true) {
        const suffix = host[start..];
        var lo: usize = 0;
        var hi: usize = list.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const cmp = ciCompare(sl(list.slice()[mid]), suffix);
            if (cmp == 0) return true;
            if (cmp < 0) lo = mid + 1 else hi = mid;
        }
        const dot = indexOfFrom(host, ".", start) orelse return false;
        start = dot + 1;
        if (start >= host.len) return false;
    }
}
fn regexLiteralRun(pattern: []const u8, buf: *[256]u8) []const u8 {
    if (indexOf(pattern, "(?") != null or indexOf(pattern, "\\Q") != null) return "";
    var best_start: usize = 0;
    var best_len: usize = 0;
    var run_len: usize = 0;
    var out_len: usize = 0;
    var i: usize = 0;
    while (i < pattern.len) {
        const ch = pattern[i];
        if (ch == '|') return "";
        if (ch == '(') {
            if (run_len > best_len) {
                best_start = out_len - run_len;
                best_len = run_len;
            }
            run_len = 0;
            var depth: usize = 0;
            while (i < pattern.len) {
                if (pattern[i] == '\\' and i + 1 < pattern.len) {
                    i += 2;
                    continue;
                }
                if (pattern[i] == '[') {
                    i += 1;
                    if (i < pattern.len and pattern[i] == '^') i += 1;
                    if (i < pattern.len and pattern[i] == ']') i += 1;
                    while (i < pattern.len and pattern[i] != ']') {
                        if (pattern[i] == '\\' and i + 1 < pattern.len) i += 1;
                        i += 1;
                    }
                    if (i < pattern.len) i += 1;
                    continue;
                }
                if (pattern[i] == '(') depth += 1;
                if (pattern[i] == ')') {
                    depth -= 1;
                    i += 1;
                    if (depth == 0) break;
                    continue;
                }
                i += 1;
            }
            if (depth != 0) return "";
            if (i < pattern.len and (pattern[i] == '*' or pattern[i] == '?' or pattern[i] == '+' or pattern[i] == '{')) {
                if (pattern[i] == '{') {
                    while (i < pattern.len and pattern[i] != '}') i += 1;
                    if (i < pattern.len) i += 1;
                } else i += 1;
            }
            continue;
        }
        if (ch == '[' or ch == '.' or ch == '^' or ch == '$' or ch == ')') {
            if (run_len > best_len) {
                best_start = out_len - run_len;
                best_len = run_len;
            }
            run_len = 0;
            if (ch == '[') {
                i += 1;
                if (i < pattern.len and pattern[i] == '^') i += 1;
                if (i < pattern.len and pattern[i] == ']') i += 1;
                while (i < pattern.len and pattern[i] != ']') {
                    if (pattern[i] == '\\' and i + 1 < pattern.len) i += 1;
                    i += 1;
                }
                if (i >= pattern.len) return "";
                i += 1;
                if (i < pattern.len and (pattern[i] == '*' or pattern[i] == '?' or pattern[i] == '+' or pattern[i] == '{')) {
                    if (pattern[i] == '{') {
                        while (i < pattern.len and pattern[i] != '}') i += 1;
                        if (i < pattern.len) i += 1;
                    } else i += 1;
                }
            } else {
                i += 1;
                if (ch == '.' and i < pattern.len and (pattern[i] == '*' or pattern[i] == '?' or pattern[i] == '+' or pattern[i] == '{')) {
                    if (pattern[i] == '{') {
                        while (i < pattern.len and pattern[i] != '}') i += 1;
                        if (i < pattern.len) i += 1;
                    } else i += 1;
                }
            }
            continue;
        }
        var literal: u8 = ch;
        var advance: usize = 1;
        if (ch == '\\') {
            if (i + 1 >= pattern.len) return "";
            const esc = pattern[i + 1];
            const is_literal = !((esc >= 'a' and esc <= 'z') or (esc >= 'A' and esc <= 'Z') or (esc >= '0' and esc <= '9'));
            if (!is_literal) {
                if (run_len > best_len) {
                    best_start = out_len - run_len;
                    best_len = run_len;
                }
                run_len = 0;
                i += 2;
                continue;
            }
            literal = esc;
            advance = 2;
        } else if (ch == '*' or ch == '?' or ch == '+' or ch == '{' or ch == '}') {
            return "";
        }
        const next = i + advance;
        var optional = false;
        var quantified = false;
        var quant_end = next;
        if (next < pattern.len and (pattern[next] == '*' or pattern[next] == '?')) {
            optional = true;
            quantified = true;
            quant_end = next + 1;
        } else if (next < pattern.len and pattern[next] == '+') {
            quantified = true;
            quant_end = next + 1;
        } else if (next < pattern.len and pattern[next] == '{') {
            var j = next + 1;
            var min_value: usize = 0;
            var digits: usize = 0;
            while (j < pattern.len and pattern[j] >= '0' and pattern[j] <= '9') : (j += 1) {
                min_value = min_value * 10 + (pattern[j] - '0');
                digits += 1;
                if (digits > 6) return "";
            }
            if (digits == 0) return "";
            while (j < pattern.len and pattern[j] != '}') j += 1;
            if (j >= pattern.len) return "";
            optional = min_value == 0;
            quantified = true;
            quant_end = j + 1;
        }
        if (quantified and quant_end < pattern.len and pattern[quant_end] == '?') quant_end += 1;
        if (optional) {
            if (run_len > best_len) {
                best_start = out_len - run_len;
                best_len = run_len;
            }
            run_len = 0;
            i = quant_end;
            continue;
        }
        if (out_len >= buf.len) {
            if (run_len > best_len) {
                best_start = out_len - run_len;
                best_len = run_len;
            }
            return buf[best_start .. best_start + best_len];
        }
        buf[out_len] = literal;
        out_len += 1;
        run_len += 1;
        i = quant_end;
        if (quantified) {
            if (run_len > best_len) {
                best_start = out_len - run_len;
                best_len = run_len;
            }
            run_len = 0;
        }
    }
    if (run_len > best_len) {
        best_start = out_len - run_len;
        best_len = run_len;
    }
    if (best_len < 3) return "";
    return buf[best_start .. best_start + best_len];
}
fn literalPresent(url: []const u8, needle: []const u8, case_sensitive: bool) bool {
    if (needle.len == 0) return true;
    return if (case_sensitive) indexOf(url, needle) != null else containsCi(url, needle);
}
export fn if_ea_dnr_url_filter_maybe_matches(filter: ?CZ, url: ?CZ, case_sensitive: bool) callconv(.c) bool {
    const literal = dnrFilterLiteral(sl(filter));
    if (literal.len < 2) return true;
    return literalPresent(sl(url), literal, case_sensitive);
}
export fn if_ea_dnr_regex_maybe_matches(regex: ?CZ, url: ?CZ, case_sensitive: bool) callconv(.c) bool {
    var buf: [256]u8 = undefined;
    const literal = regexLiteralRun(sl(regex), &buf);
    return literalPresent(sl(url), literal, case_sensitive);
}
fn dnrRuleIndex(rule: *DnrRule) void {
    if (rule.index_ready) return;
    var fallback = false;
    if (rule.url_filter) |filter| {
        const literal = dnrFilterLiteral(sl(filter));
        if (literal.len >= 2) rule.filter_literal = dupZ(literal);
    }
    if (rule.regex_filter) |regex| {
        var buf: [256]u8 = undefined;
        const literal = regexLiteralRun(sl(regex), &buf);
        if (literal.len >= 3) rule.regex_literal = dupZ(literal);
    }
    rule.aux_index_ready = sortedIdCopy(&rule.tab_ids, &rule.tab_index) and sortedIdCopy(&rule.excluded_tab_ids, &rule.excl_tab_index) and sortedDomainCopy(&rule.request_domains, &rule.req_dom_index) and sortedDomainCopy(&rule.excluded_request_domains, &rule.excl_req_dom_index) and sortedDomainCopy(&rule.initiator_domains, &rule.ini_dom_index) and sortedDomainCopy(&rule.excluded_initiator_domains, &rule.excl_ini_dom_index);
    if (!rule.aux_index_ready) {
        rule.tab_index.clear();
        rule.excl_tab_index.clear();
        rule.req_dom_index.clear();
        rule.excl_req_dom_index.clear();
        rule.ini_dom_index.clear();
        rule.excl_ini_dom_index.clear();
    }
    rule.rt_mask = dnrListMask(&dnr_resource_type_names, &rule.resource_types, false, &fallback);
    rule.rt_excl_mask = dnrListMask(&dnr_resource_type_names, &rule.excluded_resource_types, false, &fallback);
    rule.method_mask = dnrListMask(&dnr_method_names, &rule.request_methods, true, &fallback);
    rule.method_excl_mask = dnrListMask(&dnr_method_names, &rule.excluded_request_methods, true, &fallback);
    rule.index_fallback = fallback;
    rule.index_ready = true;
}
fn dnrRuleMatches(rule: *const DnrRule, url: []const u8, resource_type: []const u8, method: []const u8, initiator_url: []const u8, host: []const u8, initiator_host: []const u8, tab_id: c_int, out_caps: *[20]i64) bool {
    if (rule.index_ready and !rule.index_fallback) {
        const rt_bit = dnrNameBit(&dnr_resource_type_names, resource_type, false);
        if (rule.resource_types.len > 0 and (rt_bit == 0 or rule.rt_mask & rt_bit == 0)) return false;
        if (rt_bit != 0 and rule.rt_excl_mask & rt_bit != 0) return false;
        const method_bit = dnrNameBit(&dnr_method_names, method, true);
        if (rule.request_methods.len > 0 and (method_bit == 0 or rule.method_mask & method_bit == 0)) return false;
        if (method_bit != 0 and rule.method_excl_mask & method_bit != 0) return false;
    } else {
        if (rule.resource_types.len > 0) {
            var hit = false;
            for (rule.resource_types.slice()) |rt| {
                if (eq(sl(rt), resource_type)) {
                    hit = true;
                    break;
                }
            }
            if (!hit) return false;
        }
        for (rule.excluded_resource_types.slice()) |rt| {
            if (eq(sl(rt), resource_type)) return false;
        }
        if (rule.request_methods.len > 0) {
            var hit = false;
            for (rule.request_methods.slice()) |m| {
                if (ciEq(sl(m), method)) {
                    hit = true;
                    break;
                }
            }
            if (!hit) return false;
        }
        for (rule.excluded_request_methods.slice()) |m| {
            if (ciEq(sl(m), method)) return false;
        }
    }
    if (rule.filter_literal) |literal| {
        if (!literalPresent(url, sl(literal), rule.case_sensitive)) return false;
    }
    if (rule.regex_literal) |literal| {
        if (!literalPresent(url, sl(literal), rule.case_sensitive)) return false;
    }
    if (rule.tab_ids.len > 0) {
        if (rule.aux_index_ready) {
            if (!idInSorted(&rule.tab_index, tab_id)) return false;
        } else {
            var hit = false;
            for (rule.tab_ids.slice()) |id| {
                if (id == tab_id) {
                    hit = true;
                    break;
                }
            }
            if (!hit) return false;
        }
    }
    if (rule.aux_index_ready) {
        if (idInSorted(&rule.excl_tab_index, tab_id)) return false;
    } else {
        for (rule.excluded_tab_ids.slice()) |id| {
            if (id == tab_id) return false;
        }
    }
    if (eq(sl(rule.action), "allowAllRequests")) {
        if (!eq(resource_type, "main_frame") and !eq(resource_type, "sub_frame")) return false;
    }
    if (rule.aux_index_ready) {
        if (rule.request_domains.len > 0 and !domainInSorted(host, &rule.req_dom_index)) return false;
        if (domainInSorted(host, &rule.excl_req_dom_index)) return false;
        if (rule.initiator_domains.len > 0) {
            if (initiator_url.len == 0) return false;
            if (!domainInSorted(initiator_host, &rule.ini_dom_index)) return false;
        }
        if (rule.excluded_initiator_domains.len > 0) {
            if (initiator_url.len == 0) return false;
            if (domainInSorted(initiator_host, &rule.excl_ini_dom_index)) return false;
        }
    } else {
        if (rule.request_domains.len > 0 and !domainInList(host, &rule.request_domains)) return false;
        if (domainInList(host, &rule.excluded_request_domains)) return false;
        if (rule.initiator_domains.len > 0) {
            if (initiator_url.len == 0) return false;
            if (!domainInList(initiator_host, &rule.initiator_domains)) return false;
        }
        if (rule.excluded_initiator_domains.len > 0) {
            if (initiator_url.len == 0) return false;
            if (domainInList(initiator_host, &rule.excluded_initiator_domains)) return false;
        }
    }
    if (sl(rule.domain_type).len > 0) {
        if (initiator_url.len == 0) return false;
        const first_party = sameSite(initiator_host, host);
        if (eq(sl(rule.domain_type), "firstParty")) {
            if (!first_party) return false;
        } else if (eq(sl(rule.domain_type), "thirdParty")) {
            if (first_party) return false;
        } else return false;
    }
    if (rule.url_filter) |filter| {
        if (!urlFilterMatches(sl(filter), url, rule.case_sensitive)) return false;
    }
    if (rule.regex_filter) |regex| {
        if (!regexMatchesText(sl(regex), url, rule.case_sensitive, out_caps)) return false;
    }
    return true;
}
fn validDomainName(d: []const u8) bool {
    if (d.len == 0 or d.len > 253) return false;
    if (d[0] == '.' or d[d.len - 1] == '.') return false;
    var label_start: usize = 0;
    var i: usize = 0;
    while (i <= d.len) : (i += 1) {
        if (i == d.len or d[i] == '.') {
            const label = d[label_start..i];
            if (label.len == 0 or label.len > 63) return false;
            if (label[0] == '-' or label[label.len - 1] == '-') return false;
            label_start = i + 1;
        } else {
            const ch = d[i];
            const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-';
            if (!ok) return false;
        }
    }
    return true;
}
fn validDomainCsv(csv: ?CZ) bool {
    if (csv == null or sl(csv).len == 0) return true;
    var parts = Vec(Z){};
    defer freeZList(&parts);
    if (!splitCsv(sl(csv), &parts)) return false;
    for (parts.slice()) |part| {
        if (!validDomainName(sl(part))) return false;
    }
    return true;
}

fn validHeaderName(name: []const u8) bool {
    if (name.len == 0 or name.len > 256) return false;
    for (name) |ch| {
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '_' or ch == '.' or ch == '!' or ch == '#' or ch == '$' or ch == '%' or ch == '&' or ch == '\'' or ch == '*' or ch == '+' or ch == '^' or ch == '`' or ch == '~';
        if (!ok) return false;
    }
    return true;
}
fn validHeaderValue(value: []const u8) bool {
    if (value.len > 8192) return false;
    for (value) |ch| {
        if ((ch < 0x20 and ch != '\t') or ch == 0x7f) return false;
    }
    return true;
}
fn splitHeaderOps(ops: []const u8, out: *Vec(Z)) bool {
    if (ops.len > 4 * 1024 * 1024) return false;
    var cur = Bytes{};
    defer cur.deinit();
    var i: usize = 0;
    while (true) {
        if (i >= ops.len or ops[i] == '|') {
            var part = cur.slice();
            while (part.len > 0 and (part[0] == ' ' or part[0] == '\t')) part = part[1..];
            if (part.len == 0) return false;
            if (out.len >= 256) return false;
            const z = dupZ(part) orelse return false;
            if (!out.append(z)) {
                freeZ(z);
                return false;
            }
            cur.clear();
            if (i >= ops.len) break;
            i += 1;
            continue;
        }
        if (cur.len > 16384) return false;
        if (ops[i] == '\\' and i + 1 < ops.len and (ops[i + 1] == '|' or ops[i + 1] == '\\')) {
            if (!cur.append(ops[i + 1])) return false;
            i += 2;
            continue;
        }
        if (!cur.append(ops[i])) return false;
        i += 1;
    }
    return true;
}
fn validateHeaderOpPart(part: []const u8) bool {
    const colon = indexOf(part, ":") orelse return false;
    const side = part[0..colon];
    if (!eq(side, "request") and !eq(side, "response")) return false;
    const after = part[colon + 1 ..];
    const colon2 = indexOf(after, ":") orelse return false;
    const op = after[0..colon2];
    if (!eq(op, "append") and !eq(op, "set") and !eq(op, "remove")) return false;
    const hname = after[colon2 + 1 ..];
    const colon3 = indexOf(hname, ":");
    const name_only = if (colon3) |c3| hname[0..c3] else hname;
    if (!validHeaderName(name_only)) return false;
    if (eq(op, "remove")) return colon3 == null;
    const c3 = colon3 orelse return false;
    return validHeaderValue(hname[c3 + 1 ..]);
}
export fn if_ea_dnr_add_rule(ctx: ?*ExtContext, session: bool, id: c_int, priority: c_int, action: ?CZ, redirect_url: ?CZ, regex_substitution: ?CZ, url_filter: ?CZ, regex_filter: ?CZ, case_sensitive: bool, resource_types_csv: ?CZ, excluded_resource_types_csv: ?CZ, request_domains_csv: ?CZ, excluded_request_domains_csv: ?CZ, initiator_domains_csv: ?CZ, request_methods_csv: ?CZ, tab_ids_csv: ?CZ, header_ops: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (id <= 0) return failInvalid(v, "Invalid argument: rule id must be a positive integer");
    if (priority < 1) return failInvalid(v, "Invalid argument: priority must be at least 1");
    if (sl(url_filter).len > 0 and sl(regex_filter).len > 0) return failInvalid(v, "Invalid argument: urlFilter and regexFilter are mutually exclusive");
    if (eq(sl(action), "redirect") and sl(redirect_url).len == 0 and sl(regex_substitution).len == 0) return failInvalid(v, "Invalid argument: redirect requires a url or regexSubstitution");
    if (eq(sl(action), "modifyHeaders") and sl(header_ops).len == 0) return failInvalid(v, "Invalid argument: modifyHeaders requires header operations");
    if (!eq(sl(action), "redirect") and (sl(redirect_url).len > 0 or sl(regex_substitution).len > 0)) return failInvalid(v, "Invalid argument: redirect fields require a redirect action");
    if (!eq(sl(action), "modifyHeaders") and sl(header_ops).len > 0) return failInvalid(v, "Invalid argument: header operations require a modifyHeaders action");
    if (resource_types_csv) |csv| {
        if (sl(csv).len > 0 and !csvAllIn(sl(csv), &.{ "main_frame", "sub_frame", "stylesheet", "script", "image", "font", "object", "xmlhttprequest", "ping", "csp_report", "media", "websocket", "webtransport", "webbundle", "other" }, false)) return failInvalid(v, "Invalid argument: unknown resource type");
    }
    if (excluded_resource_types_csv) |csv| {
        if (sl(csv).len > 0 and !csvAllIn(sl(csv), &.{ "main_frame", "sub_frame", "stylesheet", "script", "image", "font", "object", "xmlhttprequest", "ping", "csp_report", "media", "websocket", "webtransport", "webbundle", "other" }, false)) return failInvalid(v, "Invalid argument: unknown resource type");
    }
    if (request_methods_csv) |csv| {
        if (sl(csv).len > 0 and !csvAllIn(sl(csv), &.{ "connect", "delete", "get", "head", "options", "patch", "post", "put", "other" }, true)) return failInvalid(v, "Invalid argument: unknown request method");
    }
    const action_name = sl(action);
    const valid_actions = [_][]const u8{ "block", "redirect", "allow", "upgradeScheme", "modifyHeaders", "allowAllRequests" };
    var action_ok = false;
    for (valid_actions) |name| {
        if (eq(action_name, name)) action_ok = true;
    }
    if (!action_ok) return failInvalid(v, "Invalid argument: unknown rule action");
    if (!validDomainCsv(request_domains_csv) or !validDomainCsv(excluded_request_domains_csv) or !validDomainCsv(initiator_domains_csv)) {
        return failInvalid(v, "Invalid argument: domain conditions must be domain names");
    }
    if (sl(url_filter).len > 0) {
        if (sl(url_filter).len > 2048) return failInvalid(v, "Invalid argument: urlFilter is too long");
        for (sl(url_filter)) |ch| {
            if (ch < 0x20 or ch > 0x7e) return failInvalid(v, "Invalid argument: urlFilter must be ASCII");
        }
        if (eq(sl(url_filter), "|") or eq(sl(url_filter), "||")) return failInvalid(v, "Invalid argument: urlFilter is empty");
    }
    if (sl(redirect_url).len > 0) {
        const ru = sl(redirect_url);
        const scheme_ok = startsWith(ru, "http://") or startsWith(ru, "https://") or startsWith(ru, "chrome-extension://") or startsWith(ru, "moz-extension://") or startsWith(ru, "data:");
        if (!scheme_ok or ru.len > 16384) return failInvalid(v, "Invalid argument: redirect url scheme is not allowed");
        for (ru) |ch| {
            if (ch <= 0x20 or ch == 0x7f) return failInvalid(v, "Invalid argument: redirect url contains invalid characters");
        }
    }
    if (sl(regex_substitution).len > 8192) return failInvalid(v, "Invalid argument: regexSubstitution is too long");
    if (sl(header_ops).len > 2 * 1024 * 1024) return failInvalid(v, "Invalid argument: header operations are too large");
    if (sl(header_ops).len > 0) {
        var op_parts = Vec(Z){};
        defer freeZList(&op_parts);
        if (!splitHeaderOps(sl(header_ops), &op_parts) or op_parts.len == 0) return failInvalid(v, "Invalid argument: header operations are invalid");
        for (op_parts.slice()) |part| {
            if (!validateHeaderOpPart(sl(part))) return failInvalid(v, "Invalid argument: header operation is invalid");
        }
    }
    var regex_group_count: usize = 0;
    if (regex_filter) |regex| {
        if (sl(regex).len > 0) {
            var prog = RegexProgram{};
            defer prog.deinit();
            var reason: []const u8 = "syntaxError";
            if (!regexCompile(sl(regex), case_sensitive, &prog, &reason)) {
                var buf = Bytes{};
                defer buf.deinit();
                if (buf.appendSlice("Invalid rule with id ") and appendI64(&buf, id) and
                    buf.appendSlice(": regexFilter is not a valid RE2 regular expression (") and
                    buf.appendSlice(reason) and buf.appendSlice(")."))
                {
                    setLastError(v, buf.slice());
                } else {
                    setLastError(v, "Invalid argument: regexFilter is not a valid RE2 regular expression.");
                }
                return abi.ERR_INVALID;
            }
            regex_group_count = prog.group_count;
        }
    }
    if (sl(regex_substitution).len > 0 and sl(regex_filter).len == 0) {
        return failInvalid(v, "Invalid argument: regexSubstitution requires a regexFilter");
    }
    if (sl(regex_substitution).len > 0) {
        const sub = sl(regex_substitution);
        var si: usize = 0;
        while (si < sub.len) : (si += 1) {
            if (sub[si] == '\\' and si + 1 < sub.len) {
                const next = sub[si + 1];
                if (next >= '0' and next <= '9') {
                    if (@as(usize, next - '0') > regex_group_count) {
                        return failInvalid(v, "Invalid argument: regexSubstitution references a capture group that does not exist in regexFilter");
                    }
                    si += 1;
                } else if (next == '\\') {
                    si += 1;
                } else {
                    return failInvalid(v, "Invalid argument: regexSubstitution contains an invalid escape sequence");
                }
            }
        }
    }
    if (eq(action_name, "allowAllRequests") and resource_types_csv != null and sl(resource_types_csv).len > 0) {
        if (!csvAllIn(sl(resource_types_csv), &.{ "main_frame", "sub_frame" }, false)) {
            return failInvalid(v, "Invalid argument: allowAllRequests is only supported for main_frame and sub_frame resource types");
        }
    }
    {
        if (session and v.dnr_session_count >= 5000) return failInvalid(v, "Invalid argument: session rule count limit exceeded");
        if (!session and v.dnr_dynamic_count >= 30000) return failInvalid(v, "Invalid argument: dynamic rule count limit exceeded");
        if (sl(regex_filter).len > 0 and v.dnr_regex_count >= 1000) return failInvalid(v, "Invalid argument: regex rule count limit exceeded");
    }
    for (v.dnr_rules.slice()) |rule| {
        if (rule.session == session and rule.id == id) return failInvalid(v, "Invalid argument: duplicate rule id");
    }
    var rule = DnrRule{
        .id = id,
        .priority = if (priority > 0) priority else 1,
        .action = undefined,
        .domain_type = undefined,
        .session = session,
        .source = if (session) 2 else 1,
        .case_sensitive = case_sensitive,
    };
    rule.action = dupZ(action_name) orelse return abi.ERR_OOM;
    rule.domain_type = dupZ("") orelse {
        freeZ(rule.action);
        return abi.ERR_OOM;
    };
    const rule_string_fields = [_]struct { target: *?Z, value: ?CZ }{
        .{ .target = &rule.redirect_url, .value = redirect_url },
        .{ .target = &rule.regex_substitution, .value = regex_substitution },
        .{ .target = &rule.url_filter, .value = url_filter },
        .{ .target = &rule.regex_filter, .value = regex_filter },
    };
    for (rule_string_fields) |field| {
        if (field.value) |value| {
            if (sl(value).len > 0) {
                field.target.* = dupZ(sl(value)) orelse {
                    freeDnrRule(&rule);
                    return abi.ERR_OOM;
                };
            }
        }
    }
    const csv_fields = [_]struct { list: *Vec(Z), csv: ?CZ }{
        .{ .list = &rule.resource_types, .csv = resource_types_csv },
        .{ .list = &rule.excluded_resource_types, .csv = excluded_resource_types_csv },
        .{ .list = &rule.request_domains, .csv = request_domains_csv },
        .{ .list = &rule.excluded_request_domains, .csv = excluded_request_domains_csv },
        .{ .list = &rule.initiator_domains, .csv = initiator_domains_csv },
        .{ .list = &rule.request_methods, .csv = request_methods_csv },
    };
    for (csv_fields) |field| {
        if (field.csv) |csv| {
            if (!splitCsv(sl(csv), field.list)) {
                freeDnrRule(&rule);
                return abi.ERR_OOM;
            }
        }
    }
    if (tab_ids_csv) |csv| {
        if (!parseIdList(sl(csv), &rule.tab_ids)) {
            freeDnrRule(&rule);
            return abi.ERR_OOM;
        }
    }
    if (header_ops) |ops| {
        var op_parts = Vec(Z){};
        defer freeZList(&op_parts);
        if (!splitHeaderOps(sl(ops), &op_parts)) {
            freeDnrRule(&rule);
            return abi.ERR_OOM;
        }
        for (op_parts.slice()) |part| {
            const nz = dupZ(sl(part)) orelse {
                freeDnrRule(&rule);
                return abi.ERR_OOM;
            };
            const vz = dupZ(sl(part)) orelse {
                freeZ(nz);
                freeDnrRule(&rule);
                return abi.ERR_OOM;
            };
            if (!rule.header_ops.append(.{ .name = nz, .value = vz })) {
                freeZ(nz);
                freeZ(vz);
                freeDnrRule(&rule);
                return abi.ERR_OOM;
            }
        }
    }
    if (!v.dnr_rules.append(rule)) {
        freeDnrRule(&rule);
        return abi.ERR_OOM;
    }
    if (session) {
        v.dnr_session_count += 1;
    } else {
        v.dnr_dynamic_count += 1;
    }
    if (rule.regex_filter != null) v.dnr_regex_count += 1;
    return abi.OK;
}
export fn if_ea_dnr_add_rule_ex(ctx: ?*ExtContext, session: bool, id: c_int, priority: c_int, action: ?CZ, redirect_url: ?CZ, regex_substitution: ?CZ, extension_path: ?CZ, url_filter: ?CZ, regex_filter: ?CZ, case_sensitive: bool, resource_types_csv: ?CZ, excluded_resource_types_csv: ?CZ, request_domains_csv: ?CZ, excluded_request_domains_csv: ?CZ, initiator_domains_csv: ?CZ, excluded_initiator_domains_csv: ?CZ, request_methods_csv: ?CZ, excluded_request_methods_csv: ?CZ, tab_ids_csv: ?CZ, excluded_tab_ids_csv: ?CZ, domain_type: ?CZ, header_ops: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    if (domain_type) |dt| {
        if (sl(dt).len > 0 and !eq(sl(dt), "firstParty") and !eq(sl(dt), "thirdParty")) return failInvalid(v, "Invalid argument: domainType must be firstParty or thirdParty");
    }
    if (!validDomainCsv(excluded_initiator_domains_csv)) return failInvalid(v, "Invalid argument: domain conditions must be domain names");
    if (sl(excluded_tab_ids_csv).len > 0) {
        var probe_ids = Vec(c_int){};
        defer probe_ids.deinit();
        if (!parseIdList(sl(excluded_tab_ids_csv), &probe_ids)) return failInvalid(v, "Invalid argument: excludedTabIds must be integers");
        if (probe_ids.len > 4096) return failInvalid(v, "Invalid argument: too many excludedTabIds");
    }
    if (excluded_request_methods_csv) |csv| {
        if (sl(csv).len > 0 and !csvAllIn(sl(csv), &.{ "connect", "delete", "get", "head", "options", "patch", "post", "put", "other" }, true)) return failInvalid(v, "Invalid argument: unknown request method");
    }
    if (sl(extension_path).len > 0) {
        if (!eq(sl(action), "redirect")) return failInvalid(v, "Invalid argument: extensionPath requires a redirect action");
        if (!validRelPath(sl(extension_path))) return failInvalid(v, "Invalid argument: extensionPath must be a relative path");
        if (sl(redirect_url).len > 0 or sl(regex_substitution).len > 0) return failInvalid(v, "Invalid argument: redirect url, regexSubstitution and extensionPath are mutually exclusive");
    }
    const effective_redirect: ?CZ = if (sl(extension_path).len > 0) "chrome-extension://extension-path.invalid/" else redirect_url;
    const rc = if_ea_dnr_add_rule(ctx, session, id, priority, action, effective_redirect, regex_substitution, url_filter, regex_filter, case_sensitive, resource_types_csv, excluded_resource_types_csv, request_domains_csv, excluded_request_domains_csv, initiator_domains_csv, request_methods_csv, tab_ids_csv, header_ops);
    if (rc != abi.OK) return rc;
    if (v.dnr_rules.len == 0) return abi.ERR_NOT_FOUND;
    const i = v.dnr_rules.len - 1;
    if (v.dnr_rules.slice()[i].session != session or v.dnr_rules.slice()[i].id != id) return abi.ERR_NOT_FOUND;
    var rule = &v.dnr_rules.items.?[i];
    var ok = true;
    if (sl(excluded_initiator_domains_csv).len > 0 and !splitCsv(sl(excluded_initiator_domains_csv), &rule.excluded_initiator_domains)) ok = false;
    if (ok and sl(excluded_request_methods_csv).len > 0 and !splitCsv(sl(excluded_request_methods_csv), &rule.excluded_request_methods)) ok = false;
    if (ok and sl(excluded_tab_ids_csv).len > 0 and !parseIdList(sl(excluded_tab_ids_csv), &rule.excluded_tab_ids)) ok = false;
    if (ok and sl(domain_type).len > 0) {
        if (dupZ(sl(domain_type))) |nd| {
            freeZ(rule.domain_type);
            rule.domain_type = nd;
        } else ok = false;
    }
    if (ok and sl(extension_path).len > 0) {
        if (dupZ(sl(extension_path))) |ep| {
            rule.extension_path = ep;
            freeZ(rule.redirect_url);
            rule.redirect_url = null;
        } else ok = false;
    }
    if (!ok) {
        var tmp = v.dnr_rules.slice()[i];
        const was_regex = tmp.regex_filter != null;
        freeDnrRule(&tmp);
        v.dnr_rules.removeAt(i);
        if (session) {
            if (v.dnr_session_count > 0) v.dnr_session_count -= 1;
        } else if (v.dnr_dynamic_count > 0) v.dnr_dynamic_count -= 1;
        if (was_regex and v.dnr_regex_count > 0) v.dnr_regex_count -= 1;
        return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_ea_dnr_remove_rules(ctx: ?*ExtContext, session: bool, ids_csv: ?CZ, out_removed: *c_int) callconv(.c) c_int {
    out_removed.* = 0;
    const v = ctx orelse return abi.ERR_INVALID;
    var ids = Vec(c_int){};
    defer ids.deinit();
    if (!parseIdList(sl(ids_csv), &ids)) return abi.ERR_OOM;
    if (ids.len == 0) return abi.OK;
    {
        var gap: usize = ids.len / 2;
        while (gap > 0) : (gap /= 2) {
            var a: usize = gap;
            while (a < ids.len) : (a += 1) {
                const tmp = ids.slice()[a];
                var b = a;
                while (b >= gap and ids.slice()[b - gap] > tmp) : (b -= gap) {
                    ids.items.?[b] = ids.slice()[b - gap];
                }
                ids.items.?[b] = tmp;
            }
        }
    }
    var write: usize = 0;
    var read: usize = 0;
    while (read < v.dnr_rules.len) : (read += 1) {
        var rule = v.dnr_rules.slice()[read];
        var drop = false;
        if (rule.session == session) {
            var lo: usize = 0;
            var hi: usize = ids.len;
            while (lo < hi) {
                const mid = lo + (hi - lo) / 2;
                if (ids.slice()[mid] == rule.id) {
                    drop = true;
                    break;
                } else if (ids.slice()[mid] < rule.id) {
                    lo = mid + 1;
                } else hi = mid;
            }
        }
        if (drop) {
            const was_regex = rule.regex_filter != null;
            freeDnrRule(&rule);
            if (session) {
                if (v.dnr_session_count > 0) v.dnr_session_count -= 1;
            } else if (v.dnr_dynamic_count > 0) v.dnr_dynamic_count -= 1;
            if (was_regex and v.dnr_regex_count > 0) v.dnr_regex_count -= 1;
            out_removed.* += 1;
        } else {
            v.dnr_rules.items.?[write] = rule;
            write += 1;
        }
    }
    v.dnr_rules.len = write;
    return abi.OK;
}
export fn if_ea_dnr_update_rules(ctx: ?*ExtContext, session: bool, remove_ids_csv: ?CZ) callconv(.c) c_int {
    var removed: c_int = 0;
    return if_ea_dnr_remove_rules(ctx, session, remove_ids_csv, &removed);
}
fn appendHeaderOpJson(buf: *Bytes, op_text: []const u8, include_side: bool) bool {
    const colon1 = indexOf(op_text, ":") orelse return false;
    const side = op_text[0..colon1];
    const rest = op_text[colon1 + 1 ..];
    const colon2 = indexOf(rest, ":") orelse return false;
    const operation = rest[0..colon2];
    const after = rest[colon2 + 1 ..];
    const colon3 = indexOf(after, ":");
    const header = if (colon3) |c3| after[0..c3] else after;
    if (!buf.append('{')) return false;
    if (include_side) {
        if (!buf.appendSlice("\"side\":")) return false;
        if (!appendJsonStr(buf, side)) return false;
        if (!buf.append(',')) return false;
    }
    if (!buf.appendSlice("\"header\":")) return false;
    if (!appendJsonStr(buf, header)) return false;
    if (!buf.appendSlice(",\"operation\":")) return false;
    if (!appendJsonStr(buf, operation)) return false;
    if (colon3) |c3| {
        if (!buf.appendSlice(",\"value\":")) return false;
        if (!appendJsonStr(buf, after[c3 + 1 ..])) return false;
    }
    return buf.append('}');
}
fn dnrRuleJson(rule: *const DnrRule, buf: *Bytes) bool {
    if (!buf.appendSlice("{\"id\":")) return false;
    if (!appendI64(buf, rule.id)) return false;
    if (!buf.appendSlice(",\"priority\":")) return false;
    if (!appendI64(buf, rule.priority)) return false;
    if (!buf.appendSlice(",\"action\":{\"type\":")) return false;
    if (!appendJsonStr(buf, sl(rule.action))) return false;
    if (rule.transform_json) |tj| {
        if (!buf.appendSlice(",\"redirect\":{\"transform\":")) return false;
        if (!buf.appendSlice(sl(tj))) return false;
        if (!buf.append('}')) return false;
    } else if (rule.extension_path) |r| {
        if (!buf.appendSlice(",\"redirect\":{\"extensionPath\":")) return false;
        if (!appendJsonStr(buf, sl(r))) return false;
        if (!buf.append('}')) return false;
    } else if (rule.regex_substitution) |r| {
        if (!buf.appendSlice(",\"redirect\":{\"regexSubstitution\":")) return false;
        if (!appendJsonStr(buf, sl(r))) return false;
        if (!buf.append('}')) return false;
    } else if (rule.redirect_url) |r| {
        if (!buf.appendSlice(",\"redirect\":{\"url\":")) return false;
        if (!appendJsonStr(buf, sl(r))) return false;
        if (!buf.append('}')) return false;
    }
    if (rule.header_ops.len > 0) {
        const sides = [_]struct { prefix: []const u8, key: []const u8 }{
            .{ .prefix = "request:", .key = ",\"requestHeaders\":[" },
            .{ .prefix = "response:", .key = ",\"responseHeaders\":[" },
        };
        for (sides) |side| {
            var side_count: usize = 0;
            for (rule.header_ops.slice()) |op| {
                if (startsWith(sl(op.name), side.prefix)) side_count += 1;
            }
            if (side_count == 0) continue;
            if (!buf.appendSlice(side.key)) return false;
            var first_h = true;
            for (rule.header_ops.slice()) |op| {
                if (!startsWith(sl(op.name), side.prefix)) continue;
                if (!first_h) {
                    if (!buf.append(',')) return false;
                }
                first_h = false;
                if (!appendHeaderOpJson(buf, sl(op.name), false)) return false;
            }
            if (!buf.append(']')) return false;
        }
    }
    if (!buf.appendSlice("},\"condition\":{")) return false;
    var first = true;
    if (rule.url_filter) |f| {
        if (!buf.appendSlice("\"urlFilter\":")) return false;
        if (!appendJsonStr(buf, sl(f))) return false;
        first = false;
    }
    if (rule.regex_filter) |f| {
        if (!first) {
            if (!buf.append(',')) return false;
        }
        if (!buf.appendSlice("\"regexFilter\":")) return false;
        if (!appendJsonStr(buf, sl(f))) return false;
        first = false;
    }
    if (!dnrAppendStringList(buf, "resourceTypes", &rule.resource_types, &first)) return false;
    if (!dnrAppendStringList(buf, "excludedResourceTypes", &rule.excluded_resource_types, &first)) return false;
    if (!dnrAppendStringList(buf, "requestDomains", &rule.request_domains, &first)) return false;
    if (!dnrAppendStringList(buf, "excludedRequestDomains", &rule.excluded_request_domains, &first)) return false;
    if (!dnrAppendStringList(buf, "initiatorDomains", &rule.initiator_domains, &first)) return false;
    if (!dnrAppendStringList(buf, "excludedInitiatorDomains", &rule.excluded_initiator_domains, &first)) return false;
    if (!dnrAppendStringList(buf, "requestMethods", &rule.request_methods, &first)) return false;
    if (!dnrAppendStringList(buf, "excludedRequestMethods", &rule.excluded_request_methods, &first)) return false;
    if (!dnrAppendIdList(buf, "tabIds", &rule.tab_ids, &first)) return false;
    if (!dnrAppendIdList(buf, "excludedTabIds", &rule.excluded_tab_ids, &first)) return false;
    if (sl(rule.domain_type).len > 0) {
        if (!first) {
            if (!buf.append(',')) return false;
        }
        first = false;
        if (!buf.appendSlice("\"domainType\":")) return false;
        if (!appendJsonStr(buf, sl(rule.domain_type))) return false;
    }
    if (!first) {
        if (!buf.append(',')) return false;
    }
    if (!buf.appendSlice("\"isUrlFilterCaseSensitive\":")) return false;
    if (!buf.appendSlice(if (rule.case_sensitive) "true" else "false")) return false;
    if (!buf.appendSlice("}}")) return false;
    return true;
}
export fn if_ea_dnr_get_rules(ctx: ?*ExtContext, session: bool, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('[')) return abi.ERR_OOM;
    var first = true;
    for (v.dnr_rules.slice()) |*rule| {
        if (rule.session != session) continue;
        if (!first) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!dnrRuleJson(rule, &buf)) return abi.ERR_OOM;
    }
    if (!buf.append(']')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_dnr_rule_count(ctx: ?*const ExtContext, session: bool) callconv(.c) usize {
    const v = ctx orelse return 0;
    var n: usize = 0;
    for (v.dnr_rules.slice()) |rule| {
        if (rule.session == session) n += 1;
    }
    return n;
}
fn dnrActionCode(action: []const u8) c_int {
    if (eq(action, "block")) return 1;
    if (eq(action, "redirect")) return 2;
    if (eq(action, "allow")) return 3;
    if (eq(action, "upgradeScheme")) return 4;
    if (eq(action, "modifyHeaders")) return 5;
    if (eq(action, "allowAllRequests")) return 6;
    return 0;
}
fn dnrActionRank(action: []const u8) c_int {
    if (eq(action, "allowAllRequests")) return 6;
    if (eq(action, "allow")) return 5;
    if (eq(action, "block")) return 4;
    if (eq(action, "upgradeScheme")) return 3;
    if (eq(action, "redirect")) return 2;
    if (eq(action, "modifyHeaders")) return 1;
    return 0;
}
fn dnrAppendStringList(buf: *Bytes, name: []const u8, list: *const Vec(Z), first: *bool) bool {
    if (list.len == 0) return true;
    if (!first.*) {
        if (!buf.append(',')) return false;
    }
    first.* = false;
    if (!appendJsonStr(buf, name)) return false;
    if (!buf.appendSlice(":[")) return false;
    for (list.slice(), 0..) |item, i| {
        if (i > 0) {
            if (!buf.append(',')) return false;
        }
        if (!appendJsonStr(buf, sl(item))) return false;
    }
    return buf.append(']');
}
fn dnrAppendIdList(buf: *Bytes, name: []const u8, list: *const Vec(c_int), first: *bool) bool {
    if (list.len == 0) return true;
    if (!first.*) {
        if (!buf.append(',')) return false;
    }
    first.* = false;
    if (!appendJsonStr(buf, name)) return false;
    if (!buf.appendSlice(":[")) return false;
    for (list.slice(), 0..) |item, i| {
        if (i > 0) {
            if (!buf.append(',')) return false;
        }
        if (!appendI64(buf, item)) return false;
    }
    return buf.append(']');
}
fn dnrRecordMatched(v: *ExtContext, rule: *const DnrRule, url: []const u8, tab_id: c_int) bool {
    if (url.len > 8192) return false;
    const live = v.matched_rules.len - v.matched_head;
    if (live >= 1000) {
        var drop: usize = live - 999;
        if (drop < 128) drop = 128;
        if (drop > live) drop = live;
        var i: usize = 0;
        while (i < drop) : (i += 1) {
            freeZ(v.matched_rules.slice()[v.matched_head + i].url);
            freeZ(v.matched_rules.slice()[v.matched_head + i].ruleset_id);
        }
        v.matched_head += drop;
        if (v.matched_head >= 1024) {
            var j: usize = 0;
            while (v.matched_head + j < v.matched_rules.len) : (j += 1) {
                v.matched_rules.items.?[j] = v.matched_rules.slice()[v.matched_head + j];
            }
            v.matched_rules.len = j;
            v.matched_head = 0;
        }
    }
    const url_z = dupZ(url) orelse return false;
    var ruleset_z: ?Z = null;
    if (rule.ruleset_id) |rid| {
        ruleset_z = dupZ(sl(rid)) orelse {
            freeZ(url_z);
            return false;
        };
    }
    const matched = MatchedRule{
        .rule_id = rule.id,
        .url = url_z,
        .time = nowMs(),
        .tab_id = tab_id,
        .session = rule.session,
        .ruleset_id = ruleset_z,
    };
    if (!v.matched_rules.append(matched)) {
        freeZ(matched.url);
        freeZ(matched.ruleset_id);
        return false;
    }
    return true;
}
export fn if_ea_dnr_regex_substitute(regex: ?CZ, text: ?CZ, case_sensitive: bool, substitution: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    var caps: [20]i64 = @splat(-1);
    if (!regexMatchesText(sl(regex), sl(text), case_sensitive, &caps)) return abi.ERR_NOT_FOUND;
    var buf = Bytes{};
    defer buf.deinit();
    const sub = sl(substitution);
    var i: usize = 0;
    while (i < sub.len) {
        if (sub[i] == '\\' and i + 1 < sub.len and sub[i + 1] >= '0' and sub[i + 1] <= '9') {
            const group: usize = sub[i + 1] - '0';
            const start_cap = caps[group * 2];
            const end_cap = caps[group * 2 + 1];
            if (start_cap >= 0 and end_cap >= start_cap) {
                if (!buf.appendSlice(sl(text)[@intCast(start_cap)..@intCast(end_cap)])) return abi.ERR_OOM;
            }
            i += 2;
        } else if (sub[i] == '\\' and i + 1 < sub.len and sub[i + 1] == '\\') {
            if (!buf.append('\\')) return abi.ERR_OOM;
            i += 2;
        } else {
            if (!buf.append(sub[i])) return abi.ERR_OOM;
            i += 1;
        }
    }
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}

fn jsonRawInt(raw: []const u8) ?i64 {
    const t = trim(raw);
    if (t.len == 0) return null;
    var i: usize = 0;
    var neg = false;
    if (t[0] == '-') {
        neg = true;
        i = 1;
    }
    if (i >= t.len) return null;
    var value: i64 = 0;
    while (i < t.len) : (i += 1) {
        if (t[i] < '0' or t[i] > '9') return null;
        value = value * 10 + (t[i] - '0');
        if (value > 2147483647) return null;
    }
    return if (neg) -value else value;
}
fn jsonRawString(raw: []const u8, out: *Bytes) bool {
    var wrapped = Bytes{};
    defer wrapped.deinit();
    if (!wrapped.append('[')) return false;
    if (!wrapped.appendSlice(trim(raw))) return false;
    if (!wrapped.append(']')) return false;
    var list = Vec(Z){};
    defer freeZList(&list);
    if (parseJsonStringArray(wrapped.slice(), &list) != abi.OK) return false;
    if (list.len != 1) return false;
    return out.appendSlice(sl(list.slice()[0]));
}
fn jsonRawIntArray(raw: []const u8, out: *Vec(c_int)) bool {
    const t = trim(raw);
    if (t.len < 2 or t[0] != '[' or t[t.len - 1] != ']') return false;
    const inner = trim(t[1 .. t.len - 1]);
    if (inner.len == 0) return true;
    var rest = inner;
    while (rest.len > 0) {
        const comma = indexOf(rest, ",");
        const part = if (comma) |ci| rest[0..ci] else rest;
        const value = jsonRawInt(part) orelse return false;
        if (out.len >= 4096) return false;
        if (!out.append(@intCast(value))) return false;
        rest = if (comma) |ci| rest[ci + 1 ..] else "";
    }
    return true;
}
fn splitJsonObjectArray(json: []const u8, out: *Vec(Z)) c_int {
    var i: usize = 0;
    while (i < json.len and isWs(json[i])) i += 1;
    if (i >= json.len or json[i] != '[') return abi.ERR_PARSE;
    i += 1;
    while (i < json.len and isWs(json[i])) i += 1;
    if (i < json.len and json[i] == ']') {
        i += 1;
        while (i < json.len and isWs(json[i])) i += 1;
        return if (i == json.len) abi.OK else abi.ERR_PARSE;
    }
    while (i < json.len) {
        while (i < json.len and isWs(json[i])) i += 1;
        if (i >= json.len or json[i] != '{') return abi.ERR_PARSE;
        const start = i;
        var depth: i32 = 0;
        var in_str = false;
        while (i < json.len) {
            const ch = json[i];
            if (in_str) {
                if (ch == '\\') {
                    i += 1;
                } else if (ch == '"') in_str = false;
            } else if (ch == '"') {
                in_str = true;
            } else if (ch == '{' or ch == '[') {
                depth += 1;
            } else if (ch == '}' or ch == ']') {
                depth -= 1;
                if (depth == 0) {
                    i += 1;
                    break;
                }
                if (depth < 0) return abi.ERR_PARSE;
            }
            i += 1;
        }
        if (depth != 0) return abi.ERR_PARSE;
        if (out.len >= 30000) return abi.ERR_PARSE;
        const z = dupZ(json[start..i]) orelse return abi.ERR_OOM;
        if (!out.append(z)) {
            freeZ(z);
            return abi.ERR_OOM;
        }
        while (i < json.len and isWs(json[i])) i += 1;
        if (i < json.len and json[i] == ',') {
            i += 1;
            continue;
        }
        if (i < json.len and json[i] == ']') {
            i += 1;
            while (i < json.len and isWs(json[i])) i += 1;
            return if (i == json.len) abi.OK else abi.ERR_PARSE;
        }
        return abi.ERR_PARSE;
    }
    return abi.ERR_PARSE;
}
fn pairsHasOnlyKeys(pairs: *Vec(Pair), allowed: []const []const u8) bool {
    if (pairs.len > allowed.len) return false;
    for (pairs.slice()) |pr| {
        var ok = false;
        for (allowed) |name| {
            if (eq(sl(pr.name), name)) ok = true;
        }
        if (!ok) return false;
    }
    return true;
}

fn transformFieldString(pairs: *Vec(Pair), key: []const u8, out: *Bytes, present: *bool) bool {
    present.* = false;
    const raw = pairsGet(pairs, key) orelse return true;
    present.* = true;
    return jsonRawString(raw, out);
}
fn validTransformText(text: []const u8, allow_empty: bool) bool {
    if (text.len == 0) return allow_empty;
    if (text.len > 8192) return false;
    for (text) |ch| {
        if (ch <= 0x20 or ch == 0x7f) return false;
    }
    return true;
}
fn validateUrlTransform(json: []const u8) bool {
    if (json.len == 0 or json.len > 16384) return false;
    var pairs = Vec(Pair){};
    defer freePairs(&pairs);
    if (parseFlatJsonObject(json, &pairs) != abi.OK) return false;
    if (!pairsHasOnlyKeys(&pairs, &.{ "scheme", "host", "port", "path", "query", "fragment", "username", "password", "queryTransform" })) return false;
    if (pairs.len == 0) return false;
    const fields = [_]struct { key: []const u8, allow_empty: bool }{
        .{ .key = "scheme", .allow_empty = false },
        .{ .key = "host", .allow_empty = false },
        .{ .key = "port", .allow_empty = true },
        .{ .key = "path", .allow_empty = true },
        .{ .key = "query", .allow_empty = true },
        .{ .key = "fragment", .allow_empty = true },
        .{ .key = "username", .allow_empty = true },
        .{ .key = "password", .allow_empty = true },
    };
    for (fields) |field| {
        var buf = Bytes{};
        defer buf.deinit();
        var present = false;
        if (!transformFieldString(&pairs, field.key, &buf, &present)) return false;
        if (!present) continue;
        if (!validTransformText(buf.slice(), field.allow_empty)) return false;
        if (eq(field.key, "scheme")) {
            if (!eq(buf.slice(), "http") and !eq(buf.slice(), "https") and !eq(buf.slice(), "ws") and !eq(buf.slice(), "wss") and !eq(buf.slice(), "ftp")) return false;
        }
        if (eq(field.key, "host")) {
            if (buf.slice()[0] == '[') {
                if (buf.len < 3 or buf.slice()[buf.len - 1] != ']') return false;
            } else if (!validDomainName(buf.slice())) return false;
        }
        if (eq(field.key, "port") and buf.len > 0) {
            var value: u32 = 0;
            for (buf.slice()) |ch| {
                if (ch < '0' or ch > '9') return false;
                value = value * 10 + (ch - '0');
                if (value > 65535) return false;
            }
        }
        if (eq(field.key, "path") and buf.len > 0 and buf.slice()[0] != '/') return false;
        if (eq(field.key, "query") and indexOf(buf.slice(), "#") != null) return false;
        if (eq(field.key, "username") and (indexOf(buf.slice(), "@") != null or indexOf(buf.slice(), ":") != null or indexOf(buf.slice(), "/") != null)) return false;
        if (eq(field.key, "password") and (indexOf(buf.slice(), "@") != null or indexOf(buf.slice(), "/") != null or indexOf(buf.slice(), "?") != null or indexOf(buf.slice(), "#") != null)) return false;
    }
    if (pairsGet(&pairs, "queryTransform")) |qt_raw| {
        if (pairsGet(&pairs, "query") != null) return false;
        var qt = Vec(Pair){};
        defer freePairs(&qt);
        if (parseFlatJsonObject(qt_raw, &qt) != abi.OK) return false;
        if (!pairsHasOnlyKeys(&qt, &.{ "addOrReplaceParams", "removeParams" })) return false;
        if (qt.len == 0) return false;
        if (pairsGet(&qt, "removeParams")) |raw| {
            var list = Vec(Z){};
            defer freeZList(&list);
            if (parseJsonStringArray(raw, &list) != abi.OK) return false;
            for (list.slice()) |item| {
                if (sl(item).len == 0 or sl(item).len > 1024) return false;
                for (sl(item)) |ch| {
                    if (ch <= 0x20 or ch == 0x7f or ch == '&' or ch == '=' or ch == '#') return false;
                }
            }
        }
        if (pairsGet(&qt, "addOrReplaceParams")) |raw| {
            var objects = Vec(Z){};
            defer freeZList(&objects);
            if (splitJsonObjectArray(raw, &objects) != abi.OK) return false;
            if (objects.len > 256) return false;
            for (objects.slice()) |object_text| {
                var op = Vec(Pair){};
                defer freePairs(&op);
                if (parseFlatJsonObject(sl(object_text), &op) != abi.OK) return false;
                if (!pairsHasOnlyKeys(&op, &.{ "key", "value", "replaceOnly" })) return false;
                var key_buf = Bytes{};
                defer key_buf.deinit();
                var value_buf = Bytes{};
                defer value_buf.deinit();
                var present = false;
                if (!transformFieldString(&op, "key", &key_buf, &present) or !present) return false;
                if (key_buf.len == 0 or key_buf.len > 1024) return false;
                for (key_buf.slice()) |ch| {
                    if (ch <= 0x20 or ch == 0x7f or ch == '&' or ch == '=' or ch == '#') return false;
                }
                if (!transformFieldString(&op, "value", &value_buf, &present) or !present) return false;
                if (!validTransformText(value_buf.slice(), true)) return false;
                if (indexOf(value_buf.slice(), "&") != null or indexOf(value_buf.slice(), "#") != null) return false;
                if (pairsGet(&op, "replaceOnly")) |ro| {
                    if (!eq(trim(ro), "true") and !eq(trim(ro), "false")) return false;
                }
            }
        }
    }
    return true;
}
export fn if_ea_dnr_validate_transform(transform_json: ?CZ) callconv(.c) bool {
    return validateUrlTransform(sl(transform_json));
}
fn applyQueryTransform(query: []const u8, qt_raw: []const u8, out: *Bytes) bool {
    var qt = Vec(Pair){};
    defer freePairs(&qt);
    if (parseFlatJsonObject(qt_raw, &qt) != abi.OK) return false;
    var remove_list = Vec(Z){};
    defer freeZList(&remove_list);
    if (pairsGet(&qt, "removeParams")) |raw| {
        if (parseJsonStringArray(raw, &remove_list) != abi.OK) return false;
    }
    const Param = struct { key: Z, value: Z, replace_only: bool };
    var params = Vec(Param){};
    defer {
        for (params.slice()) |param| {
            freeZ(param.key);
            freeZ(param.value);
        }
        params.deinit();
    }
    if (pairsGet(&qt, "addOrReplaceParams")) |raw| {
        var objects = Vec(Z){};
        defer freeZList(&objects);
        if (splitJsonObjectArray(raw, &objects) != abi.OK) return false;
        for (objects.slice()) |object_text| {
            var op = Vec(Pair){};
            defer freePairs(&op);
            if (parseFlatJsonObject(sl(object_text), &op) != abi.OK) return false;
            var key_buf = Bytes{};
            defer key_buf.deinit();
            var value_buf = Bytes{};
            defer value_buf.deinit();
            var present = false;
            if (!transformFieldString(&op, "key", &key_buf, &present) or !present) return false;
            if (!transformFieldString(&op, "value", &value_buf, &present) or !present) return false;
            const replace_only = if (pairsGet(&op, "replaceOnly")) |ro| eq(trim(ro), "true") else false;
            const kz = dupZ(key_buf.slice()) orelse return false;
            const vz = dupZ(value_buf.slice()) orelse {
                freeZ(kz);
                return false;
            };
            if (!params.append(.{ .key = kz, .value = vz, .replace_only = replace_only })) {
                freeZ(kz);
                freeZ(vz);
                return false;
            }
        }
    }
    var used = Vec(bool){};
    defer used.deinit();
    for (params.slice()) |_| {
        if (!used.append(false)) return false;
    }
    var first = true;
    var rest = query;
    while (rest.len > 0) {
        const amp = indexOf(rest, "&");
        const part = if (amp) |a| rest[0..a] else rest;
        rest = if (amp) |a| rest[a + 1 ..] else "";
        if (part.len == 0) continue;
        const eq_pos = indexOf(part, "=");
        const key = if (eq_pos) |e| part[0..e] else part;
        var removed = false;
        for (remove_list.slice()) |item| {
            if (eq(sl(item), key)) removed = true;
        }
        if (removed) continue;
        var replaced: ?usize = null;
        for (params.slice(), 0..) |param, pi| {
            if (eq(sl(param.key), key)) replaced = pi;
        }
        if (replaced) |pi| {
            if (used.slice()[pi]) continue;
            used.items.?[pi] = true;
            if (!first) {
                if (!out.append('&')) return false;
            }
            first = false;
            if (!out.appendSlice(sl(params.slice()[pi].key))) return false;
            if (!out.append('=')) return false;
            if (!out.appendSlice(sl(params.slice()[pi].value))) return false;
        } else {
            if (!first) {
                if (!out.append('&')) return false;
            }
            first = false;
            if (!out.appendSlice(part)) return false;
        }
    }
    for (params.slice(), 0..) |param, pi| {
        if (used.slice()[pi] or param.replace_only) continue;
        if (!first) {
            if (!out.append('&')) return false;
        }
        first = false;
        if (!out.appendSlice(sl(param.key))) return false;
        if (!out.append('=')) return false;
        if (!out.appendSlice(sl(param.value))) return false;
    }
    return true;
}
export fn if_ea_dnr_transform_url(url: ?CZ, transform_json: ?CZ, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const u = sl(url);
    const tj = sl(transform_json);
    if (u.len == 0 or u.len > 16384) return abi.ERR_INVALID;
    if (!validateUrlTransform(tj)) return abi.ERR_INVALID;
    const scheme_end = indexOf(u, "://") orelse return abi.ERR_INVALID;
    var scheme: []const u8 = u[0..scheme_end];
    const after_scheme = u[scheme_end + 3 ..];
    var auth_end = after_scheme.len;
    var i: usize = 0;
    while (i < after_scheme.len) : (i += 1) {
        if (after_scheme[i] == '/' or after_scheme[i] == '?' or after_scheme[i] == '#') {
            auth_end = i;
            break;
        }
    }
    const authority = after_scheme[0..auth_end];
    var tail = after_scheme[auth_end..];
    var fragment: []const u8 = "";
    var has_fragment = false;
    if (indexOf(tail, "#")) |hash_pos| {
        fragment = tail[hash_pos + 1 ..];
        has_fragment = true;
        tail = tail[0..hash_pos];
    }
    var query: []const u8 = "";
    var has_query = false;
    if (indexOf(tail, "?")) |q_pos| {
        query = tail[q_pos + 1 ..];
        has_query = true;
        tail = tail[0..q_pos];
    }
    var path: []const u8 = tail;
    var userinfo: []const u8 = "";
    var has_userinfo = false;
    var hostport = authority;
    var at_pos: ?usize = null;
    i = 0;
    while (i < authority.len) : (i += 1) {
        if (authority[i] == '@') at_pos = i;
    }
    if (at_pos) |at| {
        userinfo = authority[0..at];
        has_userinfo = true;
        hostport = authority[at + 1 ..];
    }
    var host: []const u8 = hostport;
    var port: []const u8 = "";
    var has_port = false;
    if (hostport.len > 0 and hostport[0] == '[') {
        if (indexOf(hostport, "]")) |close| {
            host = hostport[0 .. close + 1];
            if (close + 1 < hostport.len and hostport[close + 1] == ':') {
                port = hostport[close + 2 ..];
                has_port = true;
            }
        }
    } else if (indexOf(hostport, ":")) |colon| {
        host = hostport[0..colon];
        port = hostport[colon + 1 ..];
        has_port = true;
    }
    var username: []const u8 = "";
    var password: []const u8 = "";
    var has_password = false;
    if (has_userinfo) {
        if (indexOf(userinfo, ":")) |colon| {
            username = userinfo[0..colon];
            password = userinfo[colon + 1 ..];
            has_password = true;
        } else {
            username = userinfo;
        }
    }
    var pairs = Vec(Pair){};
    defer freePairs(&pairs);
    if (parseFlatJsonObject(tj, &pairs) != abi.OK) return abi.ERR_INVALID;
    var bufs = [_]Bytes{ .{}, .{}, .{}, .{}, .{}, .{}, .{}, .{} };
    defer {
        for (&bufs) |*b| b.deinit();
    }
    const keys = [_][]const u8{ "scheme", "host", "port", "path", "query", "fragment", "username", "password" };
    var presents: [8]bool = @splat(false);
    for (keys, 0..) |key, ki| {
        if (!transformFieldString(&pairs, key, &bufs[ki], &presents[ki])) return abi.ERR_INVALID;
    }
    if (presents[0]) scheme = bufs[0].slice();
    if (presents[1]) host = bufs[1].slice();
    if (presents[2]) {
        port = bufs[2].slice();
        has_port = port.len > 0;
    }
    if (presents[3]) path = bufs[3].slice();
    if (presents[4]) {
        query = bufs[4].slice();
        has_query = query.len > 0;
    }
    if (presents[5]) {
        fragment = bufs[5].slice();
        has_fragment = fragment.len > 0;
    }
    if (presents[6]) {
        username = bufs[6].slice();
        has_userinfo = username.len > 0 or presents[7];
    }
    if (presents[7]) {
        password = bufs[7].slice();
        has_password = password.len > 0;
        if (has_password) has_userinfo = true;
    }
    var query_buf = Bytes{};
    defer query_buf.deinit();
    if (pairsGet(&pairs, "queryTransform")) |qt_raw| {
        if (!applyQueryTransform(query, qt_raw, &query_buf)) return abi.ERR_OOM;
        query = query_buf.slice();
        has_query = query.len > 0;
    }
    var result = Bytes{};
    defer result.deinit();
    if (!result.appendSlice(scheme)) return abi.ERR_OOM;
    if (!result.appendSlice("://")) return abi.ERR_OOM;
    if (has_userinfo) {
        if (!result.appendSlice(username)) return abi.ERR_OOM;
        if (has_password) {
            if (!result.append(':')) return abi.ERR_OOM;
            if (!result.appendSlice(password)) return abi.ERR_OOM;
        }
        if (!result.append('@')) return abi.ERR_OOM;
    }
    if (!result.appendSlice(host)) return abi.ERR_OOM;
    if (has_port) {
        if (!result.append(':')) return abi.ERR_OOM;
        if (!result.appendSlice(port)) return abi.ERR_OOM;
    }
    if (!result.appendSlice(path)) return abi.ERR_OOM;
    if (has_query) {
        if (!result.append('?')) return abi.ERR_OOM;
        if (!result.appendSlice(query)) return abi.ERR_OOM;
    }
    if (has_fragment) {
        if (!result.append('#')) return abi.ERR_OOM;
        if (!result.appendSlice(fragment)) return abi.ERR_OOM;
    }
    if (result.len > 16384) return abi.ERR_INVALID;
    out.* = bytesToZ(&result) orelse return abi.ERR_OOM;
    return abi.OK;
}

fn dnrRuleFromJson(v: *ExtContext, text: []const u8, ruleset_id: []const u8, enabled: bool, out_rule: *DnrRule) c_int {
    var root = Vec(Pair){};
    defer freePairs(&root);
    if (parseFlatJsonObject(text, &root) != abi.OK) return failInvalid(v, "Invalid static rule: rule must be an object");
    if (!pairsHasOnlyKeys(&root, &.{ "id", "priority", "action", "condition" })) return failInvalid(v, "Invalid static rule: unknown rule field");
    const id_raw = pairsGet(&root, "id") orelse return failInvalid(v, "Invalid static rule: id is required");
    const id_value = jsonRawInt(id_raw) orelse return failInvalid(v, "Invalid static rule: id must be a positive integer");
    if (id_value < 1) return failInvalid(v, "Invalid static rule: id must be a positive integer");
    var priority: i64 = 1;
    if (pairsGet(&root, "priority")) |raw| {
        priority = jsonRawInt(raw) orelse return failInvalid(v, "Invalid static rule: priority must be at least 1");
        if (priority < 1) return failInvalid(v, "Invalid static rule: priority must be at least 1");
    }
    const action_raw = pairsGet(&root, "action") orelse return failInvalid(v, "Invalid static rule: action is required");
    const cond_raw = pairsGet(&root, "condition") orelse return failInvalid(v, "Invalid static rule: condition is required");
    var action_pairs = Vec(Pair){};
    defer freePairs(&action_pairs);
    var cond_pairs = Vec(Pair){};
    defer freePairs(&cond_pairs);
    if (parseFlatJsonObject(action_raw, &action_pairs) != abi.OK) return failInvalid(v, "Invalid static rule: action must be an object");
    if (parseFlatJsonObject(cond_raw, &cond_pairs) != abi.OK) return failInvalid(v, "Invalid static rule: condition must be an object");
    if (!pairsHasOnlyKeys(&action_pairs, &.{ "type", "redirect", "requestHeaders", "responseHeaders" })) return failInvalid(v, "Invalid static rule: unknown action field");
    if (!pairsHasOnlyKeys(&cond_pairs, &.{ "urlFilter", "regexFilter", "isUrlFilterCaseSensitive", "resourceTypes", "excludedResourceTypes", "requestDomains", "excludedRequestDomains", "initiatorDomains", "excludedInitiatorDomains", "requestMethods", "excludedRequestMethods", "tabIds", "excludedTabIds", "domainType" })) return failInvalid(v, "Invalid static rule: unknown condition field");
    var type_buf = Bytes{};
    defer type_buf.deinit();
    const type_raw = pairsGet(&action_pairs, "type") orelse return failInvalid(v, "Invalid static rule: action type is required");
    if (!jsonRawString(type_raw, &type_buf)) return failInvalid(v, "Invalid static rule: action type must be a string");
    const valid_actions = [_][]const u8{ "block", "redirect", "allow", "upgradeScheme", "modifyHeaders", "allowAllRequests" };
    var action_ok = false;
    for (valid_actions) |name| {
        if (eq(type_buf.slice(), name)) action_ok = true;
    }
    if (!action_ok) return failInvalid(v, "Invalid static rule: unknown action type");
    var rule = DnrRule{
        .id = @intCast(id_value),
        .priority = @intCast(priority),
        .action = dupZ(type_buf.slice()) orelse return abi.ERR_OOM,
        .domain_type = dupZ("") orelse return abi.ERR_OOM,
        .source = 0,
        .ruleset_id = dupZ(ruleset_id) orelse return abi.ERR_OOM,
        .enabled = enabled,
    };
    var rule_done = false;
    defer {
        if (!rule_done) freeDnrRule(&rule);
    }
    const string_fields = [_]struct { key: []const u8, target: *?Z }{
        .{ .key = "urlFilter", .target = &rule.url_filter },
        .{ .key = "regexFilter", .target = &rule.regex_filter },
    };
    for (string_fields) |field| {
        if (pairsGet(&cond_pairs, field.key)) |raw| {
            var buf = Bytes{};
            defer buf.deinit();
            if (!jsonRawString(raw, &buf) or buf.len == 0) return failInvalid(v, "Invalid static rule: filter must be a non-empty string");
            field.target.* = dupZ(buf.slice()) orelse return abi.ERR_OOM;
        }
    }
    if (rule.url_filter != null and rule.regex_filter != null) return failInvalid(v, "Invalid static rule: urlFilter and regexFilter are mutually exclusive");
    if (pairsGet(&cond_pairs, "isUrlFilterCaseSensitive")) |raw| {
        if (eq(trim(raw), "true")) {
            rule.case_sensitive = true;
        } else if (!eq(trim(raw), "false")) return failInvalid(v, "Invalid static rule: isUrlFilterCaseSensitive must be a boolean");
    }
    if (pairsGet(&cond_pairs, "domainType")) |raw| {
        var buf = Bytes{};
        defer buf.deinit();
        if (!jsonRawString(raw, &buf)) return failInvalid(v, "Invalid static rule: domainType must be a string");
        if (!eq(buf.slice(), "firstParty") and !eq(buf.slice(), "thirdParty")) return failInvalid(v, "Invalid static rule: domainType must be firstParty or thirdParty");
        freeZ(rule.domain_type);
        rule.domain_type = dupZ(buf.slice()) orelse return abi.ERR_OOM;
    }
    const list_fields = [_]struct { key: []const u8, list: *Vec(Z) }{
        .{ .key = "resourceTypes", .list = &rule.resource_types },
        .{ .key = "excludedResourceTypes", .list = &rule.excluded_resource_types },
        .{ .key = "requestDomains", .list = &rule.request_domains },
        .{ .key = "excludedRequestDomains", .list = &rule.excluded_request_domains },
        .{ .key = "initiatorDomains", .list = &rule.initiator_domains },
        .{ .key = "excludedInitiatorDomains", .list = &rule.excluded_initiator_domains },
        .{ .key = "requestMethods", .list = &rule.request_methods },
        .{ .key = "excludedRequestMethods", .list = &rule.excluded_request_methods },
    };
    for (list_fields) |field| {
        if (pairsGet(&cond_pairs, field.key)) |raw| {
            if (parseJsonStringArray(raw, field.list) != abi.OK or field.list.len == 0 or field.list.len > 4096) return failInvalid(v, "Invalid static rule: condition list must be a non-empty string array");
        }
    }
    if (pairsGet(&cond_pairs, "tabIds")) |raw| {
        if (!jsonRawIntArray(raw, &rule.tab_ids) or rule.tab_ids.len == 0) return failInvalid(v, "Invalid static rule: tabIds must be a non-empty integer array");
    }
    if (pairsGet(&cond_pairs, "excludedTabIds")) |raw| {
        if (!jsonRawIntArray(raw, &rule.excluded_tab_ids) or rule.excluded_tab_ids.len == 0) return failInvalid(v, "Invalid static rule: excludedTabIds must be a non-empty integer array");
    }
    const resource_types = [_][]const u8{ "main_frame", "sub_frame", "stylesheet", "script", "image", "font", "object", "xmlhttprequest", "ping", "csp_report", "media", "websocket", "webtransport", "webbundle", "other" };
    for ([_]*Vec(Z){ &rule.resource_types, &rule.excluded_resource_types }) |list| {
        for (list.slice()) |item| {
            var ok = false;
            for (resource_types) |name| {
                if (eq(sl(item), name)) ok = true;
            }
            if (!ok) return failInvalid(v, "Invalid static rule: unknown resource type");
        }
    }
    const methods = [_][]const u8{ "connect", "delete", "get", "head", "options", "patch", "post", "put", "other" };
    for ([_]*Vec(Z){ &rule.request_methods, &rule.excluded_request_methods }) |list| {
        for (list.slice()) |item| {
            var ok = false;
            for (methods) |name| {
                if (ciEq(sl(item), name)) ok = true;
            }
            if (!ok) return failInvalid(v, "Invalid static rule: unknown request method");
        }
    }
    for ([_]*Vec(Z){ &rule.request_domains, &rule.excluded_request_domains, &rule.initiator_domains, &rule.excluded_initiator_domains }) |list| {
        for (list.slice()) |item| {
            if (!validDomainName(sl(item))) return failInvalid(v, "Invalid static rule: domain conditions must be domain names");
        }
    }
    if (eq(type_buf.slice(), "allowAllRequests")) {
        for (rule.resource_types.slice()) |item| {
            if (!eq(sl(item), "main_frame") and !eq(sl(item), "sub_frame")) return failInvalid(v, "Invalid static rule: allowAllRequests is only supported for main_frame and sub_frame");
        }
    }
    if (rule.url_filter) |filter| {
        if (sl(filter).len > 2048) return failInvalid(v, "Invalid static rule: urlFilter is too long");
        for (sl(filter)) |ch| {
            if (ch < 0x20 or ch > 0x7e) return failInvalid(v, "Invalid static rule: urlFilter must be ASCII");
        }
    }
    var regex_group_count: usize = 0;
    if (rule.regex_filter) |regex| {
        var prog = RegexProgram{};
        defer prog.deinit();
        var reason: []const u8 = "syntaxError";
        if (!regexCompile(sl(regex), rule.case_sensitive, &prog, &reason)) return failInvalid(v, "Invalid static rule: regexFilter is not a valid RE2 regular expression");
        regex_group_count = prog.group_count;
    }
    if (pairsGet(&action_pairs, "redirect")) |redirect_raw| {
        if (!eq(type_buf.slice(), "redirect")) return failInvalid(v, "Invalid static rule: redirect requires a redirect action");
        var redirect_pairs = Vec(Pair){};
        defer freePairs(&redirect_pairs);
        if (parseFlatJsonObject(redirect_raw, &redirect_pairs) != abi.OK) return failInvalid(v, "Invalid static rule: redirect must be an object");
        if (!pairsHasOnlyKeys(&redirect_pairs, &.{ "url", "regexSubstitution", "extensionPath", "transform" })) return failInvalid(v, "Invalid static rule: unknown redirect field");
        var kinds: usize = 0;
        if (pairsGet(&redirect_pairs, "transform")) |transform_raw| {
            kinds += 1;
            if (!validateUrlTransform(transform_raw)) return failInvalid(v, "Invalid static rule: redirect transform is invalid");
            rule.transform_json = dupZ(transform_raw) orelse return abi.ERR_OOM;
        }
        const redirect_fields = [_]struct { key: []const u8, target: *?Z }{
            .{ .key = "url", .target = &rule.redirect_url },
            .{ .key = "regexSubstitution", .target = &rule.regex_substitution },
            .{ .key = "extensionPath", .target = &rule.extension_path },
        };
        for (redirect_fields) |field| {
            if (pairsGet(&redirect_pairs, field.key)) |raw| {
                kinds += 1;
                var buf = Bytes{};
                defer buf.deinit();
                if (!jsonRawString(raw, &buf) or buf.len == 0) return failInvalid(v, "Invalid static rule: redirect target must be a non-empty string");
                field.target.* = dupZ(buf.slice()) orelse return abi.ERR_OOM;
            }
        }
        if (kinds != 1) return failInvalid(v, "Invalid static rule: redirect requires exactly one target");
    }
    if (eq(type_buf.slice(), "redirect") and rule.redirect_url == null and rule.regex_substitution == null and rule.extension_path == null and rule.transform_json == null) {
        return failInvalid(v, "Invalid static rule: redirect requires a target");
    }
    if (rule.redirect_url) |ru| {
        const ru_text = sl(ru);
        const scheme_ok = startsWith(ru_text, "http://") or startsWith(ru_text, "https://") or startsWith(ru_text, "chrome-extension://") or startsWith(ru_text, "moz-extension://") or startsWith(ru_text, "data:");
        if (!scheme_ok or ru_text.len > 16384) return failInvalid(v, "Invalid static rule: redirect url scheme is not allowed");
    }
    if (rule.extension_path) |ep| {
        if (!validRelPath(sl(ep))) return failInvalid(v, "Invalid static rule: extensionPath must be a relative path");
    }
    if (rule.regex_substitution) |sub| {
        if (sl(sub).len > 8192) return failInvalid(v, "Invalid static rule: regexSubstitution is too long");
        if (rule.regex_filter == null) return failInvalid(v, "Invalid static rule: regexSubstitution requires a regexFilter");
        const sub_text = sl(sub);
        var si: usize = 0;
        while (si < sub_text.len) : (si += 1) {
            if (sub_text[si] == '\\' and si + 1 < sub_text.len) {
                const next = sub_text[si + 1];
                if (next >= '0' and next <= '9') {
                    if (@as(usize, next - '0') > regex_group_count) return failInvalid(v, "Invalid static rule: regexSubstitution references a capture group that does not exist");
                    si += 1;
                } else if (next == '\\') {
                    si += 1;
                } else return failInvalid(v, "Invalid static rule: regexSubstitution contains an invalid escape sequence");
            }
        }
    }
    const header_sides = [_]struct { key: []const u8, side: []const u8 }{
        .{ .key = "requestHeaders", .side = "request" },
        .{ .key = "responseHeaders", .side = "response" },
    };
    for (header_sides) |side| {
        if (pairsGet(&action_pairs, side.key)) |raw| {
            if (!eq(type_buf.slice(), "modifyHeaders")) return failInvalid(v, "Invalid static rule: header operations require a modifyHeaders action");
            var ops = Vec(Z){};
            defer freeZList(&ops);
            if (splitJsonObjectArray(raw, &ops) != abi.OK) return failInvalid(v, "Invalid static rule: header operations must be an array");
            for (ops.slice()) |op_text| {
                var op_pairs = Vec(Pair){};
                defer freePairs(&op_pairs);
                if (parseFlatJsonObject(sl(op_text), &op_pairs) != abi.OK) return failInvalid(v, "Invalid static rule: header operation must be an object");
                if (!pairsHasOnlyKeys(&op_pairs, &.{ "header", "operation", "value" })) return failInvalid(v, "Invalid static rule: unknown header operation field");
                var header_buf = Bytes{};
                defer header_buf.deinit();
                var operation_buf = Bytes{};
                defer operation_buf.deinit();
                var value_buf = Bytes{};
                defer value_buf.deinit();
                const header_raw = pairsGet(&op_pairs, "header") orelse return failInvalid(v, "Invalid static rule: header operation requires a header name");
                const operation_raw = pairsGet(&op_pairs, "operation") orelse return failInvalid(v, "Invalid static rule: header operation requires an operation");
                if (!jsonRawString(header_raw, &header_buf) or !validHeaderName(header_buf.slice())) return failInvalid(v, "Invalid static rule: header name is invalid");
                if (!jsonRawString(operation_raw, &operation_buf)) return failInvalid(v, "Invalid static rule: header operation is invalid");
                if (!eq(operation_buf.slice(), "append") and !eq(operation_buf.slice(), "set") and !eq(operation_buf.slice(), "remove")) return failInvalid(v, "Invalid static rule: header operation must be append, set or remove");
                if (pairsGet(&op_pairs, "value")) |value_raw| {
                    if (eq(operation_buf.slice(), "remove")) return failInvalid(v, "Invalid static rule: header remove operation must not have a value");
                    if (!jsonRawString(value_raw, &value_buf)) return failInvalid(v, "Invalid static rule: header value must be a string");
                    if (!validHeaderValue(value_buf.slice())) return failInvalid(v, "Invalid static rule: header value is invalid");
                } else if (!eq(operation_buf.slice(), "remove")) return failInvalid(v, "Invalid static rule: header operation requires a value");
                if (rule.header_ops.len >= 256) return failInvalid(v, "Invalid static rule: too many header operations");
                var op_name = Bytes{};
                defer op_name.deinit();
                if (!op_name.appendSlice(side.side) or !op_name.append(':') or !op_name.appendSlice(operation_buf.slice()) or !op_name.append(':') or !op_name.appendSlice(header_buf.slice())) return abi.ERR_OOM;
                if (!eq(operation_buf.slice(), "remove")) {
                    if (!op_name.append(':') or !op_name.appendSlice(value_buf.slice())) return abi.ERR_OOM;
                }
                {
                    const nz = dupZ(op_name.slice()) orelse return abi.ERR_OOM;
                    const vz = dupZ(op_name.slice()) orelse {
                        freeZ(nz);
                        return abi.ERR_OOM;
                    };
                    if (!rule.header_ops.append(.{ .name = nz, .value = vz })) {
                        freeZ(nz);
                        freeZ(vz);
                        return abi.ERR_OOM;
                    }
                }
            }
        }
    }
    if (eq(type_buf.slice(), "modifyHeaders") and rule.header_ops.len == 0) return failInvalid(v, "Invalid static rule: modifyHeaders requires header operations");
    out_rule.* = rule;
    rule_done = true;
    return abi.OK;
}
export fn if_ea_dnr_load_static_ruleset(ctx: ?*ExtContext, ruleset_id: ?CZ, enabled: bool, rules_json: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const id = sl(ruleset_id);
    if (id.len == 0 or id.len > 256 or eq(id, "_dynamic") or eq(id, "_session")) return failInvalid(v, "Invalid argument: ruleset id is invalid");
    for (id) |ch| {
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '_';
        if (!ok) return failInvalid(v, "Invalid argument: ruleset id is invalid");
    }
    if (sl(rules_json).len > 64 * 1024 * 1024) return failInvalid(v, "Invalid argument: static ruleset is too large");
    var existing_idx: ?usize = null;
    var enabled_count: usize = 0;
    for (v.dnr_static_sets.slice(), 0..) |set, i| {
        if (set.enabled) enabled_count += 1;
        if (eq(sl(set.id), id)) existing_idx = i;
    }
    if (existing_idx == null and v.dnr_static_sets.len >= 100) return failInvalid(v, "Invalid argument: static ruleset count limit exceeded");
    const was_enabled = if (existing_idx) |i| v.dnr_static_sets.slice()[i].enabled else false;
    if (enabled and !was_enabled and enabled_count >= 50) return failInvalid(v, "Invalid argument: enabled static ruleset count limit exceeded");
    var objects = Vec(Z){};
    defer freeZList(&objects);
    const split_rc = splitJsonObjectArray(sl(rules_json), &objects);
    if (split_rc != abi.OK) return failInvalid(v, "Invalid argument: static rules must be a JSON array of rule objects");
    const old_count = if (existing_idx) |i| v.dnr_static_sets.slice()[i].rule_count else 0;
    if (v.dnr_static_rules.len - old_count + objects.len > 30000) return failInvalid(v, "Invalid argument: static rule count limit exceeded");
    var parsed = Vec(DnrRule){};
    defer {
        for (parsed.slice()) |*r| freeDnrRule(r);
        parsed.deinit();
    }
    var regex_count: usize = 0;
    for (objects.slice()) |object_text| {
        var rule: DnrRule = undefined;
        const rc = dnrRuleFromJson(v, sl(object_text), id, enabled, &rule);
        if (rc != abi.OK) return rc;
        if (rule.regex_filter != null) regex_count += 1;
        if (!parsed.append(rule)) {
            freeDnrRule(&rule);
            return abi.ERR_OOM;
        }
    }
    {
        var ids = Vec(c_int){};
        defer ids.deinit();
        if (!ids.ensure(parsed.len)) return abi.ERR_OOM;
        for (parsed.slice()) |rule| {
            if (!ids.append(rule.id)) return abi.ERR_OOM;
        }
        var gap: usize = ids.len / 2;
        while (gap > 0) : (gap /= 2) {
            var a: usize = gap;
            while (a < ids.len) : (a += 1) {
                const tmp = ids.slice()[a];
                var b = a;
                while (b >= gap and ids.slice()[b - gap] > tmp) : (b -= gap) {
                    ids.items.?[b] = ids.slice()[b - gap];
                }
                ids.items.?[b] = tmp;
            }
        }
        var a: usize = 1;
        while (a < ids.len) : (a += 1) {
            if (ids.slice()[a] == ids.slice()[a - 1]) return failInvalid(v, "Invalid static rule: duplicate rule id in ruleset");
        }
    }
    var old_regex: usize = 0;
    for (v.dnr_static_rules.slice()) |rule| {
        if (rule.ruleset_id != null and eq(sl(rule.ruleset_id), id) and rule.regex_filter != null) old_regex += 1;
    }
    if (v.dnr_static_regex_count - old_regex + regex_count > 1000) return failInvalid(v, "Invalid argument: static regex rule count limit exceeded");
    if (!v.dnr_static_rules.ensure(v.dnr_static_rules.len + parsed.len)) return abi.ERR_OOM;
    var new_set_id: ?Z = null;
    defer freeZ(new_set_id);
    if (existing_idx == null) {
        if (!v.dnr_static_sets.ensure(v.dnr_static_sets.len + 1)) return abi.ERR_OOM;
        new_set_id = dupZ(id) orelse return abi.ERR_OOM;
    }
    var write: usize = 0;
    var read: usize = 0;
    while (read < v.dnr_static_rules.len) : (read += 1) {
        var rule = v.dnr_static_rules.slice()[read];
        if (rule.ruleset_id != null and eq(sl(rule.ruleset_id), id)) {
            freeDnrRule(&rule);
        } else {
            v.dnr_static_rules.items.?[write] = rule;
            write += 1;
        }
    }
    v.dnr_static_rules.len = write;
    for (parsed.slice()) |rule| {
        v.dnr_static_rules.items.?[v.dnr_static_rules.len] = rule;
        v.dnr_static_rules.len += 1;
    }
    parsed.len = 0;
    v.dnr_static_regex_count = v.dnr_static_regex_count - old_regex + regex_count;
    if (existing_idx) |i| {
        v.dnr_static_sets.items.?[i].enabled = enabled;
        v.dnr_static_sets.items.?[i].rule_count = objects.len;
    } else {
        v.dnr_static_sets.items.?[v.dnr_static_sets.len] = .{ .id = new_set_id.?, .enabled = enabled, .rule_count = objects.len };
        v.dnr_static_sets.len += 1;
        new_set_id = null;
    }
    return abi.OK;
}
export fn if_ea_dnr_evaluate(ctx: ?*ExtContext, url: ?CZ, resource_type: ?CZ, method: ?CZ, initiator_url: ?CZ, tab_id: c_int, out_action: *c_int, out_rule_id: *c_int, out_redirect: *?Z, out_headers: *?Z) callconv(.c) c_int {
    return dnrEvaluateInternal(ctx, url, resource_type, method, initiator_url, tab_id, -1, -1, out_action, out_rule_id, out_redirect, out_headers);
}
fn dnrEvaluateInternal(ctx: ?*ExtContext, url: ?CZ, resource_type: ?CZ, method: ?CZ, initiator_url: ?CZ, tab_id: c_int, frame_id: c_int, parent_frame_id: c_int, out_action: *c_int, out_rule_id: *c_int, out_redirect: *?Z, out_headers: *?Z) c_int {
    out_action.* = 0;
    out_rule_id.* = -1;
    out_redirect.* = null;
    out_headers.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    if (sl(url).len == 0 or sl(url).len > 16384) return abi.ERR_INVALID;
    v.matched_record_failed = false;
    var best_rule: ?*const DnrRule = null;
    var best_caps: [20]i64 = @splat(-1);
    const HeaderRuleEntry = struct { rule: *const DnrRule, seq: usize };
    var header_rules = Vec(HeaderRuleEntry){};
    defer header_rules.deinit();
    var header_seq: usize = 0;
    const request_host = hostOf(sl(url));
    const initiator_host = hostOf(sl(initiator_url));
    const rule_lists = [_]*Vec(DnrRule){ &v.dnr_static_rules, &v.dnr_rules };
    for (rule_lists) |list| {
        for (list.slice()) |*rule| {
            if (!rule.enabled) continue;
            dnrRuleIndex(rule);
            var caps: [20]i64 = @splat(-1);
            if (!dnrRuleMatches(rule, sl(url), if (sl(resource_type).len > 0) sl(resource_type) else "other", if (method != null and sl(method).len > 0) sl(method) else "GET", sl(initiator_url), request_host, initiator_host, tab_id, &caps)) continue;
            if (eq(sl(rule.action), "upgradeScheme") and !startsWith(sl(url), "http://") and !startsWith(sl(url), "ws://")) continue;
            if (v.matched_recording and !dnrRecordMatched(v, rule, sl(url), tab_id)) v.matched_record_failed = true;
            if (eq(sl(rule.action), "modifyHeaders")) {
                if (!header_rules.append(.{ .rule = rule, .seq = header_seq })) return abi.ERR_OOM;
                header_seq += 1;
                continue;
            }
            if (best_rule) |current_best| {
                if (rule.priority < current_best.priority) continue;
                if (rule.priority == current_best.priority) {
                    const rank = dnrActionRank(sl(rule.action));
                    const best_rank = dnrActionRank(sl(current_best.action));
                    if (rank < best_rank) continue;
                    if (rank == best_rank and rule.source <= current_best.source) continue;
                }
            }
            best_rule = rule;
            best_caps = caps;
        }
    }
    var frame_priority: c_int = -1;
    var frame_rule_id: c_int = -1;
    for (v.allowed_frames.slice()) |frame| {
        if (frame.tab_id != tab_id or tab_id < 0) continue;
        const applies = frame.is_main or (frame_id >= 0 and frame.frame_id == frame_id) or (parent_frame_id >= 0 and frame.frame_id == parent_frame_id);
        if (!applies) continue;
        if (frame.priority > frame_priority) {
            frame_priority = frame.priority;
            frame_rule_id = frame.rule_id;
        }
    }
    const is_frame = eq(sl(resource_type), "main_frame") or eq(sl(resource_type), "sub_frame");
    var frame_allow_applied = false;
    if (!is_frame and frame_priority >= 0) {
        if (best_rule) |br| {
            if (frame_priority > br.priority or (frame_priority == br.priority and dnrActionRank("allowAllRequests") > dnrActionRank(sl(br.action)))) {
                best_rule = null;
                frame_allow_applied = true;
            }
        } else {
            frame_allow_applied = true;
        }
    }
    {
        var gap: usize = header_rules.len / 2;
        while (gap > 0) : (gap /= 2) {
            var a: usize = gap;
            while (a < header_rules.len) : (a += 1) {
                const tmp = header_rules.slice()[a];
                var b = a;
                while (b >= gap and (header_rules.slice()[b - gap].rule.priority > tmp.rule.priority or (header_rules.slice()[b - gap].rule.priority == tmp.rule.priority and (header_rules.slice()[b - gap].rule.source > tmp.rule.source or (header_rules.slice()[b - gap].rule.source == tmp.rule.source and header_rules.slice()[b - gap].seq > tmp.seq))))) : (b -= gap) {
                    header_rules.items.?[b] = header_rules.slice()[b - gap];
                }
                header_rules.items.?[b] = tmp;
            }
        }
    }
    var headers_buf = Bytes{};
    defer headers_buf.deinit();
    if (!headers_buf.append('[')) return abi.ERR_OOM;
    const action_name: []const u8 = if (best_rule) |b| sl(b.action) else "";
    const headers_apply = best_rule == null or eq(action_name, "allow") or eq(action_name, "allowAllRequests") or eq(action_name, "upgradeScheme");
    if (headers_apply) {
        var first = true;
        for (header_rules.slice()) |entry| {
            const candidate = entry.rule;
            for (candidate.header_ops.slice()) |op| {
                if (headers_buf.len > 1024 * 1024) return abi.ERR_OOM;
                if (!first) {
                    if (!headers_buf.append(',')) return abi.ERR_OOM;
                }
                first = false;
                if (!appendHeaderOpJson(&headers_buf, sl(op.name), true)) return abi.ERR_OOM;
                if (headers_buf.len > 1024 * 1024) return abi.ERR_OOM;
            }
        }
    }
    if (!headers_buf.append(']')) return abi.ERR_OOM;
    out_headers.* = bytesToZ(&headers_buf) orelse return abi.ERR_OOM;
    var outputs_committed = false;
    defer {
        if (!outputs_committed) {
            freeZ(out_headers.*);
            out_headers.* = null;
            freeZ(out_redirect.*);
            out_redirect.* = null;
        }
    }
    if (best_rule == null and frame_allow_applied) {
        out_action.* = 6;
        out_rule_id.* = frame_rule_id;
        outputs_committed = true;
        return abi.OK;
    }
    if (best_rule == null and header_rules.len > 0) {
        var header_best: ?*const DnrRule = null;
        for (header_rules.slice()) |entry| {
            const candidate = entry.rule;
            if (header_best == null or candidate.priority > header_best.?.priority or (candidate.priority == header_best.?.priority and candidate.source > header_best.?.source)) header_best = candidate;
        }
        out_action.* = 5;
        out_rule_id.* = if (header_best) |hb| hb.id else -1;
        outputs_committed = true;
        return abi.OK;
    }
    const rule = best_rule orelse {
        outputs_committed = true;
        return abi.OK;
    };
    out_action.* = dnrActionCode(sl(rule.action));
    out_rule_id.* = rule.id;
    if (eq(sl(rule.action), "allowAllRequests") and tab_id >= 0 and frame_id >= 0) {
        v.allowed_frame_seq += 1;
        var found = false;
        for (v.allowed_frames.slice()) |*frame| {
            if (frame.tab_id == tab_id and frame.frame_id == frame_id) {
                frame.priority = rule.priority;
                frame.rule_id = rule.id;
                frame.parent_frame_id = parent_frame_id;
                frame.is_main = eq(sl(resource_type), "main_frame");
                frame.seq = v.allowed_frame_seq;
                found = true;
            }
        }
        if (!found) {
            if (v.allowed_frames.len >= 1024) {
                var oldest: usize = 0;
                for (v.allowed_frames.slice(), 0..) |frame, fi| {
                    if (frame.seq < v.allowed_frames.slice()[oldest].seq) oldest = fi;
                }
                v.allowed_frames.removeAt(oldest);
            }
            if (!v.allowed_frames.append(.{ .tab_id = tab_id, .frame_id = frame_id, .parent_frame_id = parent_frame_id, .is_main = eq(sl(resource_type), "main_frame"), .priority = rule.priority, .rule_id = rule.id, .seq = v.allowed_frame_seq })) return abi.ERR_OOM;
        }
    }
    if (eq(sl(rule.action), "redirect")) {
        if (rule.transform_json) |tj| {
            const trc = if_ea_dnr_transform_url(url, tj, out_redirect);
            if (trc != abi.OK) {
                freeZ(out_redirect.*);
                out_redirect.* = null;
                freeZ(out_headers.*);
                out_headers.* = dupZ("[]") orelse return abi.ERR_OOM;
                out_action.* = 1;
                outputs_committed = true;
                return abi.OK;
            }
        } else if (rule.extension_path) |ep| {
            var buf = Bytes{};
            defer buf.deinit();
            if (!buf.appendSlice("chrome-extension://")) return abi.ERR_OOM;
            if (!buf.appendSlice(sl(v.id))) return abi.ERR_OOM;
            if (!buf.append('/')) return abi.ERR_OOM;
            if (!buf.appendSlice(sl(ep))) return abi.ERR_OOM;
            out_redirect.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
        } else if (rule.regex_substitution) |sub| {
            var buf = Bytes{};
            defer buf.deinit();
            const text = sl(sub);
            var i: usize = 0;
            while (i < text.len) {
                if (text[i] == '\\' and i + 1 < text.len and text[i + 1] >= '0' and text[i + 1] <= '9') {
                    const group: usize = text[i + 1] - '0';
                    const start_cap = best_caps[group * 2];
                    const end_cap = best_caps[group * 2 + 1];
                    if (start_cap >= 0 and end_cap >= start_cap) {
                        if (buf.len + @as(usize, @intCast(end_cap - start_cap)) > 16384) {
                            freeZ(out_headers.*);
                            out_headers.* = dupZ("[]") orelse return abi.ERR_OOM;
                            out_action.* = 1;
                            outputs_committed = true;
                            return abi.OK;
                        }
                        if (!buf.appendSlice(sl(url)[@intCast(start_cap)..@intCast(end_cap)])) return abi.ERR_OOM;
                    }
                    i += 2;
                } else if (text[i] == '\\' and i + 1 < text.len and text[i + 1] == '\\') {
                    if (!buf.append('\\')) return abi.ERR_OOM;
                    i += 2;
                } else {
                    if (!buf.append(text[i])) return abi.ERR_OOM;
                    i += 1;
                }
            }
            out_redirect.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
        } else if (rule.redirect_url) |r| {
            out_redirect.* = dupZ(sl(r)) orelse return abi.ERR_OOM;
        }
    }
    if (eq(sl(rule.action), "upgradeScheme")) {
        var buf = Bytes{};
        defer buf.deinit();
        const u = sl(url);
        if (startsWith(u, "http://")) {
            if (!buf.appendSlice("https://")) return abi.ERR_OOM;
            if (!buf.appendSlice(u[7..])) return abi.ERR_OOM;
        } else if (startsWith(u, "ws://")) {
            if (!buf.appendSlice("wss://")) return abi.ERR_OOM;
            if (!buf.appendSlice(u[5..])) return abi.ERR_OOM;
        } else {
            if (!buf.appendSlice(u)) return abi.ERR_OOM;
        }
        out_redirect.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    }
    if (out_redirect.*) |redirect_z| {
        if (sl(redirect_z).len > 16384) {
            freeZ(out_redirect.*);
            out_redirect.* = null;
            freeZ(out_headers.*);
            out_headers.* = dupZ("[]") orelse return abi.ERR_OOM;
            out_action.* = 1;
            outputs_committed = true;
            return abi.OK;
        }
    }
    var payload = Bytes{};
    defer payload.deinit();
    if (payload.appendSlice("{\"ruleId\":")) {
        _ = appendI64(&payload, rule.id);
        _ = payload.appendSlice(",\"action\":");
        _ = appendJsonStr(&payload, sl(rule.action));
        _ = payload.appendSlice(",\"url\":");
        _ = appendJsonStr(&payload, sl(url));
        _ = payload.append('}');
        emitJson(v, "declarativeNetRequest.onRuleMatchedDebug", &payload);
    }
    outputs_committed = true;
    return abi.OK;
}
export fn if_ea_dnr_get_matched_rules(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    return if_ea_dnr_get_matched_rules_filtered(ctx, -2, 0, out);
}
export fn if_ea_dnr_get_matched_rules_filtered(ctx: ?*ExtContext, tab_id: c_int, min_time_stamp: i64, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.appendSlice("{\"rulesMatchedInfo\":[")) return abi.ERR_OOM;
    var first = true;
    for (v.matched_rules.slice()[v.matched_head..]) |m| {
        if (tab_id != -2 and m.tab_id != tab_id) continue;
        if (min_time_stamp > 0 and m.time < min_time_stamp) continue;
        if (!first) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        first = false;
        if (!buf.appendSlice("{\"rule\":{\"ruleId\":")) return abi.ERR_OOM;
        if (!appendI64(&buf, m.rule_id)) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"rulesetId\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, if (m.ruleset_id) |rid| sl(rid) else if (m.session) "_session" else "_dynamic")) return abi.ERR_OOM;
        if (!buf.appendSlice("},\"tabId\":")) return abi.ERR_OOM;
        if (!appendI64(&buf, m.tab_id)) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"timeStamp\":")) return abi.ERR_OOM;
        if (!appendI64(&buf, m.time)) return abi.ERR_OOM;
        if (!buf.append('}')) return abi.ERR_OOM;
    }
    if (!buf.appendSlice("]}")) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ea_dnr_clear_matched_rules(ctx: ?*ExtContext) callconv(.c) void {
    const v = ctx orelse return;
    for (v.matched_rules.slice()[v.matched_head..]) |m| {
        freeZ(m.url);
        freeZ(m.ruleset_id);
    }
    v.matched_rules.clear();
    v.matched_head = 0;
}
export fn if_ea_dnr_set_extension_action_options(ctx: ?*ExtContext, display_action_count_as_badge_text: bool) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    v.dnr_action_options_display = display_action_count_as_badge_text;
    if (display_action_count_as_badge_text) {
        var count_buf = Bytes{};
        defer count_buf.deinit();
        if (!appendU64(&count_buf, v.matched_rules.len - v.matched_head)) return abi.ERR_OOM;
        const text = bytesToZ(&count_buf) orelse return abi.ERR_OOM;
        defer freeZ(text);
        return if_ea_action_set_badge_text(ctx, -1, text);
    }
    return if_ea_action_set_badge_text(ctx, -1, "");
}


fn appendStorageObject(buf: *Bytes, area: *const StorageAreaExt) bool {
    if (!buf.append('{')) return false;
    for (area.pairs.slice(), 0..) |pr, i| {
        if (i > 0) {
            if (!buf.append(',')) return false;
        }
        if (!appendJsonStr(buf, sl(pr.name))) return false;
        if (!buf.append(':')) return false;
        if (!buf.appendSlice(sl(pr.value))) return false;
    }
    return buf.append('}');
}
fn appendStringArrayJson(buf: *Bytes, list: *const Vec(Z)) bool {
    if (!buf.append('[')) return false;
    for (list.slice(), 0..) |item, i| {
        if (i > 0) {
            if (!buf.append(',')) return false;
        }
        if (!appendJsonStr(buf, sl(item))) return false;
    }
    return buf.append(']');
}
fn contextNamesJson(buf: *Bytes, contexts: u32) bool {
    const names = [_]struct { bit: u32, name: []const u8 }{
        .{ .bit = 1, .name = "page" },
        .{ .bit = 2, .name = "selection" },
        .{ .bit = 4, .name = "link" },
        .{ .bit = 8, .name = "editable" },
        .{ .bit = 16, .name = "image" },
        .{ .bit = 32, .name = "video" },
        .{ .bit = 64, .name = "audio" },
        .{ .bit = 128, .name = "frame" },
        .{ .bit = 256, .name = "page_action" },
        .{ .bit = 512, .name = "browser_action" },
        .{ .bit = 1024, .name = "action" },
        .{ .bit = 2048, .name = "launcher" },
        .{ .bit = 4096, .name = "tab" },
        .{ .bit = 8192, .name = "bookmark" },
    };
    if (!buf.append('[')) return false;
    var first = true;
    if (contexts == 0xFFFFFFFF) {
        if (!appendJsonStr(buf, "all")) return false;
        return buf.append(']');
    }
    for (names) |entry| {
        if ((contexts & entry.bit) == 0) continue;
        if (!first) {
            if (!buf.append(',')) return false;
        }
        first = false;
        if (!appendJsonStr(buf, entry.name)) return false;
    }
    return buf.append(']');
}
export fn if_ea_state_snapshot(ctx: ?*ExtContext, out: *?Z) callconv(.c) c_int {
    out.* = null;
    const v = ctx orelse return abi.ERR_INVALID;
    var buf = Bytes{};
    defer buf.deinit();
    if (!buf.append('{')) return abi.ERR_OOM;
    if (!buf.appendSlice("\"storageSync\":")) return abi.ERR_OOM;
    if (!appendStorageObject(&buf, &v.storage_sync)) return abi.ERR_OOM;
    if (!buf.appendSlice(",\"storageSession\":")) return abi.ERR_OOM;
    if (!appendStorageObject(&buf, &v.storage_session)) return abi.ERR_OOM;
    if (!buf.appendSlice(",\"permissions\":{\"permissions\":")) return abi.ERR_OOM;
    if (!appendStringArrayJson(&buf, &v.granted_permissions)) return abi.ERR_OOM;
    if (!buf.appendSlice(",\"origins\":")) return abi.ERR_OOM;
    if (!appendStringArrayJson(&buf, &v.granted_origins)) return abi.ERR_OOM;
    if (!buf.append('}')) return abi.ERR_OOM;
    const dnr_slots = [_]struct { key: []const u8, session: bool }{
        .{ .key = ",\"dnrDynamic\":", .session = false },
        .{ .key = ",\"dnrSession\":", .session = true },
    };
    for (dnr_slots) |slot| {
        if (!buf.appendSlice(slot.key)) return abi.ERR_OOM;
        if (!buf.append('[')) return abi.ERR_OOM;
        var first = true;
        for (v.dnr_rules.slice()) |*rule| {
            if (rule.session != slot.session) continue;
            if (!first) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            first = false;
            if (!dnrRuleJson(rule, &buf)) return abi.ERR_OOM;
        }
        if (!buf.append(']')) return abi.ERR_OOM;
    }
    if (!buf.appendSlice(",\"dnrStatic\":{")) return abi.ERR_OOM;
    for (v.dnr_static_sets.slice(), 0..) |set, si| {
        if (si > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!appendJsonStr(&buf, sl(set.id))) return abi.ERR_OOM;
        if (!buf.appendSlice(":[")) return abi.ERR_OOM;
        var first = true;
        for (v.dnr_static_rules.slice()) |*rule| {
            if (rule.ruleset_id == null or !eq(sl(rule.ruleset_id), sl(set.id))) continue;
            if (!first) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            first = false;
            if (!dnrRuleJson(rule, &buf)) return abi.ERR_OOM;
        }
        if (!buf.append(']')) return abi.ERR_OOM;
    }
    if (!buf.appendSlice("},\"dnrEnabled\":[")) return abi.ERR_OOM;
    {
        var first = true;
        for (v.dnr_static_sets.slice()) |set| {
            if (!set.enabled) continue;
            if (!first) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            first = false;
            if (!appendJsonStr(&buf, sl(set.id))) return abi.ERR_OOM;
        }
    }
    if (!buf.appendSlice("],\"dnrMatched\":[")) return abi.ERR_OOM;
    for (v.matched_rules.slice()[v.matched_head..], 0..) |m, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("{\"rule\":{\"ruleId\":")) return abi.ERR_OOM;
        if (!appendI64(&buf, m.rule_id)) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"rulesetId\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, if (m.ruleset_id) |rid| sl(rid) else if (m.session) "_session" else "_dynamic")) return abi.ERR_OOM;
        if (!buf.appendSlice("},\"tabId\":")) return abi.ERR_OOM;
        if (!appendI64(&buf, m.tab_id)) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"timeStamp\":")) return abi.ERR_OOM;
        if (!appendI64(&buf, m.time)) return abi.ERR_OOM;
        if (!buf.append('}')) return abi.ERR_OOM;
    }
    if (!buf.appendSlice("],\"alarms\":{")) return abi.ERR_OOM;
    for (v.alarms.slice(), 0..) |*a, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!appendJsonStr(&buf, sl(a.name))) return abi.ERR_OOM;
        if (!buf.append(':')) return abi.ERR_OOM;
        if (!alarmJson(a, &buf)) return abi.ERR_OOM;
    }
    if (!buf.appendSlice("},\"menus\":{")) return abi.ERR_OOM;
    for (v.menus.slice(), 0..) |*m, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!appendJsonStr(&buf, sl(m.id))) return abi.ERR_OOM;
        if (!buf.appendSlice(":{\"id\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(m.id))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"title\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(m.title))) return abi.ERR_OOM;
        if (m.parent_id) |parent| {
            if (!buf.appendSlice(",\"parentId\":")) return abi.ERR_OOM;
            if (!appendJsonStr(&buf, sl(parent))) return abi.ERR_OOM;
        }
        if (!buf.appendSlice(",\"contexts\":")) return abi.ERR_OOM;
        if (!contextNamesJson(&buf, m.contexts)) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"type\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(m.typ))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"checked\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (m.checked) "true" else "false")) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"enabled\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (m.enabled) "true" else "false")) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"visible\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (m.visible) "true" else "false")) return abi.ERR_OOM;
        if (m.document_url_patterns.len > 0) {
            if (!buf.appendSlice(",\"documentUrlPatterns\":")) return abi.ERR_OOM;
            if (!appendStringArrayJson(&buf, &m.document_url_patterns)) return abi.ERR_OOM;
        }
        if (m.target_url_patterns.len > 0) {
            if (!buf.appendSlice(",\"targetUrlPatterns\":")) return abi.ERR_OOM;
            if (!appendStringArrayJson(&buf, &m.target_url_patterns)) return abi.ERR_OOM;
        }
        if (!buf.append('}')) return abi.ERR_OOM;
    }
    if (!buf.appendSlice("},\"action\":{\"global\":")) return abi.ERR_OOM;
    {
        var global_written = false;
        for (v.actions.slice()) |*a| {
            if (a.tab_id != -1 or global_written) continue;
            if (!appendActionBucket(&buf, a)) return abi.ERR_OOM;
            global_written = true;
        }
        if (!global_written) {
            if (!buf.appendSlice("{}")) return abi.ERR_OOM;
        }
    }
    if (!buf.appendSlice(",\"tabs\":{")) return abi.ERR_OOM;
    {
        var first = true;
        for (v.actions.slice()) |*a| {
            if (a.tab_id < 0) continue;
            if (!first) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            first = false;
            var key_buf = Bytes{};
            defer key_buf.deinit();
            if (!appendI64(&key_buf, a.tab_id)) return abi.ERR_OOM;
            if (!appendJsonStr(&buf, key_buf.slice())) return abi.ERR_OOM;
            if (!buf.append(':')) return abi.ERR_OOM;
            if (!appendActionBucket(&buf, a)) return abi.ERR_OOM;
        }
    }
    if (!buf.appendSlice("}},\"commands\":[")) return abi.ERR_OOM;
    for (v.commands.slice(), 0..) |cmd, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("{\"name\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(cmd.name))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"shortcut\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(cmd.shortcut))) return abi.ERR_OOM;
        if (!buf.append('}')) return abi.ERR_OOM;
    }
    if (!buf.appendSlice("],\"omnibox\":{\"defaultSuggestion\":")) return abi.ERR_OOM;
    if (!appendJsonStr(&buf, sl(v.omnibox_default))) return abi.ERR_OOM;
    if (!buf.appendSlice("},\"notifications\":{")) return abi.ERR_OOM;
    for (v.notifications.slice(), 0..) |*n, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!appendJsonStr(&buf, sl(n.id))) return abi.ERR_OOM;
        if (!buf.appendSlice(":{\"type\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(n.typ))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"title\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(n.title))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"message\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(n.message))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"iconUrl\":")) return abi.ERR_OOM;
        if (!appendJsonStr(&buf, sl(n.icon_url))) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"priority\":")) return abi.ERR_OOM;
        if (!appendI64(&buf, n.priority)) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"buttons\":[")) return abi.ERR_OOM;
        for (n.buttons.slice(), 0..) |button, bi| {
            if (bi > 0) {
                if (!buf.append(',')) return abi.ERR_OOM;
            }
            if (!buf.appendSlice("{\"title\":")) return abi.ERR_OOM;
            if (!appendJsonStr(&buf, sl(button))) return abi.ERR_OOM;
            if (!buf.append('}')) return abi.ERR_OOM;
        }
        if (!buf.appendSlice("],\"requireInteraction\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (n.require_interaction) "true" else "false")) return abi.ERR_OOM;
        if (!buf.appendSlice(",\"silent\":")) return abi.ERR_OOM;
        if (!buf.appendSlice(if (n.silent) "true" else "false")) return abi.ERR_OOM;
        if (!buf.append('}')) return abi.ERR_OOM;
    }
    if (!buf.appendSlice("},\"storageSyncMeta\":{\"times\":[")) return abi.ERR_OOM;
    for (v.sync_write_times.slice(), 0..) |t, i| {
        if (i > 0) {
            if (!buf.append(',')) return abi.ERR_OOM;
        }
        if (!appendI64(&buf, t)) return abi.ERR_OOM;
    }
    if (!buf.appendSlice("]},\"sidePanel\":")) return abi.ERR_OOM;
    if (!buf.appendSlice(if (v.side_panel_json) |sp| sl(sp) else "{}")) return abi.ERR_OOM;
    if (!buf.appendSlice(",\"dnrActionOptions\":{\"displayActionCountAsBadgeText\":")) return abi.ERR_OOM;
    if (!buf.appendSlice(if (v.dnr_action_options_display) "true" else "false")) return abi.ERR_OOM;
    if (!buf.appendSlice("},\"contentScripts\":")) return abi.ERR_OOM;
    {
        var scripts_json: ?Z = null;
        const src = if_ea_scripting_get_registered_content_scripts(v, null, &scripts_json);
        if (src != abi.OK) return src;
        defer freeZ(scripts_json);
        if (!buf.appendSlice(if (scripts_json) |sj| sl(sj) else "[]")) return abi.ERR_OOM;
    }
    if (!buf.append('}')) return abi.ERR_OOM;
    out.* = bytesToZ(&buf) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn appendActionBucket(buf: *Bytes, a: *const ActionState) bool {
    if (!buf.append('{')) return false;
    var first = true;
    const fields = [_]struct { key: []const u8, value: []const u8 }{
        .{ .key = "badgeText", .value = sl(a.badge_text) },
        .{ .key = "title", .value = sl(a.title) },
        .{ .key = "popup", .value = sl(a.popup) },
    };
    for (fields) |field| {
        if (field.value.len == 0) continue;
        if (!first) {
            if (!buf.append(',')) return false;
        }
        first = false;
        if (!appendJsonStr(buf, field.key)) return false;
        if (!buf.append(':')) return false;
        if (!appendJsonStr(buf, field.value)) return false;
    }
    if (sl(a.badge_color).len > 0) {
        if (!first) {
            if (!buf.append(',')) return false;
        }
        first = false;
        if (!buf.appendSlice("\"badgeColor\":")) return false;
        if (validJson(sl(a.badge_color))) {
            if (!buf.appendSlice(sl(a.badge_color))) return false;
        } else if (!appendJsonStr(buf, sl(a.badge_color))) return false;
    }
    if (sl(a.icon).len > 0) {
        if (!first) {
            if (!buf.append(',')) return false;
        }
        first = false;
        if (!buf.appendSlice("\"icon\":")) return false;
        if (validJson(sl(a.icon))) {
            if (!buf.appendSlice(sl(a.icon))) return false;
        } else if (!appendJsonStr(buf, sl(a.icon))) return false;
    }
    if (!first) {
        if (!buf.append(',')) return false;
    }
    if (!buf.appendSlice("\"enabled\":")) return false;
    if (!buf.appendSlice(if (a.enabled) "true" else "false")) return false;
    return buf.append('}');
}
fn jsonRawI64(raw: []const u8) ?i64 {
    const t = trim(raw);
    if (t.len == 0) return null;
    var i: usize = 0;
    var neg = false;
    if (t[0] == '-') {
        neg = true;
        i = 1;
    }
    if (i >= t.len) return null;
    var value: i64 = 0;
    while (i < t.len) : (i += 1) {
        if (t[i] < '0' or t[i] > '9') return null;
        if (value > 900719925474099) return null;
        value = value * 10 + (t[i] - '0');
    }
    return if (neg) -value else value;
}
fn jsonRawF64(raw: []const u8) ?f64 {
    const t = trim(raw);
    if (t.len == 0 or t.len > 64) return null;
    var buf: [65]u8 = undefined;
    _ = c.memcpy(&buf, t.ptr, t.len);
    buf[t.len] = 0;
    var end: [*]u8 = undefined;
    const value = c.strtod(@ptrCast(&buf), &end);
    if (@intFromPtr(end) != @intFromPtr(&buf) + t.len) return null;
    if (value != value) return null;
    return value;
}
fn stateReplaceStorage(v: *ExtContext, kind: c_int, json: []const u8) c_int {
    const area = storageAreaByKind(v, kind) orelse return abi.ERR_INVALID;
    var items = Vec(Pair){};
    defer freePairs(&items);
    var items_index = PairIndex{};
    defer pairIndexDeinit(&items_index);
    if (parseFlatJsonObjectIndexed(json, &items, &items_index) != abi.OK) return failInvalid(v, "Invalid argument: storage state must be an object");
    var total: usize = 0;
    for (items.slice()) |pr| {
        if (sl(pr.name).len == 0 or sl(pr.name).len > 8192) return failInvalid(v, "Invalid argument: storage key is invalid");
        const item_size = sl(pr.name).len + sl(pr.value).len;
        if (item_size > area.quota_item) return failInvalid(v, "QUOTA_BYTES_PER_ITEM quota exceeded");
        total += item_size;
    }
    if (total > area.quota_total or items.len > area.max_items) return failInvalid(v, "QUOTA_BYTES quota exceeded");
    var backup = area.pairs;
    area.pairs = items;
    items = .{};
    pairIndexInvalidate(&area.index);
    if (kind != 2 and v.storage_path != null) {
        if (extStorageSave(v) != abi.OK) {
            var failed = area.pairs;
            area.pairs = backup;
            freePairs(&failed);
            pairIndexInvalidate(&area.index);
            setLastError(v, "storage write failed");
            return abi.ERR_IO;
        }
    }
    freePairs(&backup);
    area.total_bytes = total;
    return abi.OK;
}
fn stateReplacePermissions(v: *ExtContext, json: []const u8) c_int {
    var pairs = Vec(Pair){};
    defer freePairs(&pairs);
    if (parseFlatJsonObject(json, &pairs) != abi.OK) return failInvalid(v, "Invalid argument: permissions state must be an object");
    if (!pairsHasOnlyKeys(&pairs, &.{ "permissions", "origins" })) return failInvalid(v, "Invalid argument: unknown permissions field");
    var perms = Vec(Z){};
    defer freeZList(&perms);
    var origins = Vec(Z){};
    defer freeZList(&origins);
    if (pairsGet(&pairs, "permissions")) |raw| {
        if (parseJsonStringArray(raw, &perms) != abi.OK) return failInvalid(v, "Invalid argument: permissions must be a string array");
    }
    if (pairsGet(&pairs, "origins")) |raw| {
        if (parseJsonStringArray(raw, &origins) != abi.OK) return failInvalid(v, "Invalid argument: origins must be a string array");
    }
    const validate_rc = validatePermissionLists(v, &perms, &origins);
    if (validate_rc != abi.OK) return validate_rc;
    freeZList(&v.granted_permissions);
    freeZList(&v.granted_origins);
    v.granted_permissions = perms;
    v.granted_origins = origins;
    perms = .{};
    origins = .{};
    return abi.OK;
}
fn stateReplaceDnrRules(v: *ExtContext, session: bool, json: []const u8) c_int {
    var objects = Vec(Z){};
    defer freeZList(&objects);
    if (splitJsonObjectArray(json, &objects) != abi.OK) return failInvalid(v, "Invalid argument: DNR state must be an array of rule objects");
    const limit: usize = if (session) 5000 else 30000;
    if (objects.len > limit) return failInvalid(v, "Invalid argument: DNR rule count limit exceeded");
    var parsed = Vec(DnrRule){};
    defer {
        for (parsed.slice()) |*r| freeDnrRule(r);
        parsed.deinit();
    }
    var regex_count: usize = 0;
    for (objects.slice()) |object_text| {
        var rule: DnrRule = undefined;
        const rc = dnrRuleFromJson(v, sl(object_text), if (session) "_session" else "_dynamic", true, &rule);
        if (rc != abi.OK) return rc;
        freeZ(rule.ruleset_id);
        rule.ruleset_id = null;
        rule.session = session;
        rule.source = if (session) 2 else 1;
        if (rule.regex_filter != null) regex_count += 1;
        if (!parsed.append(rule)) {
            freeDnrRule(&rule);
            return abi.ERR_OOM;
        }
    }
    {
        var ids = Vec(c_int){};
        defer ids.deinit();
        if (!ids.ensure(parsed.len)) return abi.ERR_OOM;
        for (parsed.slice()) |rule| {
            if (!ids.append(rule.id)) return abi.ERR_OOM;
        }
        var gap: usize = ids.len / 2;
        while (gap > 0) : (gap /= 2) {
            var a: usize = gap;
            while (a < ids.len) : (a += 1) {
                const tmp = ids.slice()[a];
                var b = a;
                while (b >= gap and ids.slice()[b - gap] > tmp) : (b -= gap) {
                    ids.items.?[b] = ids.slice()[b - gap];
                }
                ids.items.?[b] = tmp;
            }
        }
        var a: usize = 1;
        while (a < ids.len) : (a += 1) {
            if (ids.slice()[a] == ids.slice()[a - 1]) return failInvalid(v, "Invalid argument: duplicate DNR rule id");
        }
    }
    var other_regex: usize = 0;
    for (v.dnr_rules.slice()) |rule| {
        if (rule.session != session and rule.regex_filter != null) other_regex += 1;
    }
    if (other_regex + regex_count > 1000) return failInvalid(v, "Invalid argument: regex rule count limit exceeded");
    if (!v.dnr_rules.ensure(v.dnr_rules.len + parsed.len)) return abi.ERR_OOM;
    var write: usize = 0;
    var read: usize = 0;
    while (read < v.dnr_rules.len) : (read += 1) {
        var rule = v.dnr_rules.slice()[read];
        if (rule.session == session) {
            freeDnrRule(&rule);
        } else {
            v.dnr_rules.items.?[write] = rule;
            write += 1;
        }
    }
    v.dnr_rules.len = write;
    for (parsed.slice()) |rule| {
        v.dnr_rules.items.?[v.dnr_rules.len] = rule;
        v.dnr_rules.len += 1;
    }
    parsed.len = 0;
    if (session) {
        v.dnr_session_count = objects.len;
    } else {
        v.dnr_dynamic_count = objects.len;
    }
    v.dnr_regex_count = other_regex + regex_count;
    return abi.OK;
}
fn stateReplaceAlarms(v: *ExtContext, json: []const u8) c_int {
    var pairs = Vec(Pair){};
    defer freePairs(&pairs);
    var pairs_index = PairIndex{};
    defer pairIndexDeinit(&pairs_index);
    if (parseFlatJsonObjectIndexed(json, &pairs, &pairs_index) != abi.OK) return failInvalid(v, "Invalid argument: alarms state must be an object");
    if (pairs.len > 500) return failInvalid(v, "Invalid argument: too many alarms");
    var alarms = Vec(Alarm){};
    defer {
        for (alarms.slice()) |a| freeZ(a.name);
        alarms.deinit();
    }
    for (pairs.slice()) |pr| {
        if (sl(pr.name).len > 1024) return failInvalid(v, "Invalid argument: alarm name is too long");
        var fields = Vec(Pair){};
        defer freePairs(&fields);
        if (parseFlatJsonObject(sl(pr.value), &fields) != abi.OK) return failInvalid(v, "Invalid argument: alarm must be an object");
        if (!pairsHasOnlyKeys(&fields, &.{ "name", "scheduledTime", "periodInMinutes" })) return failInvalid(v, "Invalid argument: unknown alarm field");
        const scheduled_raw = pairsGet(&fields, "scheduledTime") orelse return failInvalid(v, "Invalid argument: alarm scheduledTime is required");
        const scheduled = jsonRawI64(scheduled_raw) orelse return failInvalid(v, "Invalid argument: alarm scheduledTime is invalid");
        if (scheduled < 0) return failInvalid(v, "Invalid argument: alarm scheduledTime is invalid");
        var period: f64 = 0;
        if (pairsGet(&fields, "periodInMinutes")) |raw| {
            period = jsonRawF64(raw) orelse return failInvalid(v, "Invalid argument: alarm periodInMinutes is invalid");
            if (period < 0 or period > 52560000) return failInvalid(v, "Invalid argument: alarm periodInMinutes is invalid");
            if (period > 0 and period < 0.5) period = 0.5;
        }
        const name_z = dupZ(sl(pr.name)) orelse return abi.ERR_OOM;
        if (!alarms.append(.{ .name = name_z, .scheduled_time = scheduled, .period_minutes = period })) {
            freeZ(name_z);
            return abi.ERR_OOM;
        }
    }
    for (v.alarms.slice()) |a| freeZ(a.name);
    v.alarms.deinit();
    v.alarms = alarms;
    alarms = .{};
    return abi.OK;
}

fn stateParseActionBucket(v: *ExtContext, json: []const u8, tab_id: c_int, actions: *Vec(ActionState)) c_int {
    var fields = Vec(Pair){};
    defer freePairs(&fields);
    if (parseFlatJsonObject(json, &fields) != abi.OK) return failInvalid(v, "Invalid argument: action bucket must be an object");
    var state = ActionState{
        .tab_id = tab_id,
        .badge_text = undefined,
        .badge_color = undefined,
        .title = undefined,
        .icon = undefined,
        .popup = undefined,
        .enabled = true,
    };
    var done = false;
    var stage: usize = 0;
    defer {
        if (!done) {
            if (stage > 0) freeZ(state.badge_text);
            if (stage > 1) freeZ(state.badge_color);
            if (stage > 2) freeZ(state.title);
            if (stage > 3) freeZ(state.icon);
            if (stage > 4) freeZ(state.popup);
        }
    }
    state.badge_text = dupZ("") orelse return abi.ERR_OOM;
    stage = 1;
    state.badge_color = dupZ("") orelse return abi.ERR_OOM;
    stage = 2;
    state.title = dupZ("") orelse return abi.ERR_OOM;
    stage = 3;
    state.icon = dupZ("") orelse return abi.ERR_OOM;
    stage = 4;
    state.popup = dupZ("") orelse return abi.ERR_OOM;
    stage = 5;
    const string_fields = [_]struct { key: []const u8, target: *Z, cap: usize }{
        .{ .key = "badgeText", .target = &state.badge_text, .cap = 1024 },
        .{ .key = "title", .target = &state.title, .cap = 8192 },
        .{ .key = "popup", .target = &state.popup, .cap = 16384 },
    };
    for (string_fields) |field| {
        var buf = Bytes{};
        defer buf.deinit();
        var present = false;
        if (!transformFieldString(&fields, field.key, &buf, &present)) return failInvalid(v, "Invalid argument: action field must be a string");
        if (buf.len > field.cap) return failInvalid(v, "Invalid argument: action field is too long");
        if (present) {
            const nz = dupZ(buf.slice()) orelse return abi.ERR_OOM;
            freeZ(field.target.*);
            field.target.* = nz;
        }
    }
    const raw_fields = [_]struct { key: []const u8, target: *Z, cap: usize }{
        .{ .key = "badgeColor", .target = &state.badge_color, .cap = 256 },
        .{ .key = "icon", .target = &state.icon, .cap = 16384 },
    };
    for (raw_fields) |field| {
        if (pairsGet(&fields, field.key)) |raw| {
            var buf = Bytes{};
            defer buf.deinit();
            var present = false;
            if (transformFieldString(&fields, field.key, &buf, &present)) {
                if (buf.len > field.cap) return failInvalid(v, "Invalid argument: action field is too long");
                const nz = dupZ(buf.slice()) orelse return abi.ERR_OOM;
                freeZ(field.target.*);
                field.target.* = nz;
            } else {
                if (trim(raw).len > field.cap) return failInvalid(v, "Invalid argument: action field is too long");
                const nz = dupZ(trim(raw)) orelse return abi.ERR_OOM;
                freeZ(field.target.*);
                field.target.* = nz;
            }
        }
    }
    if (pairsGet(&fields, "enabled")) |raw| state.enabled = !eq(trim(raw), "false");
    if (!actions.append(state)) return abi.ERR_OOM;
    done = true;
    return abi.OK;
}
export fn if_ea_state_replace(ctx: ?*ExtContext, slot_name: ?CZ, json_text: ?CZ) callconv(.c) c_int {
    const v = ctx orelse return abi.ERR_INVALID;
    const slot = sl(slot_name);
    const json = sl(json_text);
    if (json.len == 0 or json.len > 64 * 1024 * 1024) return failInvalid(v, "Invalid argument: state JSON is invalid");
    if (eq(slot, "storageSync")) return stateReplaceStorage(v, 1, json);
    if (eq(slot, "storageSession")) return stateReplaceStorage(v, 2, json);
    if (eq(slot, "permissions")) return stateReplacePermissions(v, json);
    if (eq(slot, "dnrDynamic")) return stateReplaceDnrRules(v, false, json);
    if (eq(slot, "dnrSession")) return stateReplaceDnrRules(v, true, json);
    if (eq(slot, "alarms")) return stateReplaceAlarms(v, json);
    if (eq(slot, "dnrEnabled")) {
        var ids = Vec(Z){};
        defer freeZList(&ids);
        if (parseJsonStringArray(json, &ids) != abi.OK) return failInvalid(v, "Invalid argument: dnrEnabled must be a string array");
        if (ids.len > 50) return failInvalid(v, "Invalid argument: enabled static ruleset count limit exceeded");
        for (ids.slice()) |id| {
            var found = false;
            for (v.dnr_static_sets.slice()) |set| {
                if (eq(sl(set.id), sl(id))) found = true;
            }
            if (!found) return failInvalid(v, "Invalid argument: unknown ruleset id");
        }
        for (v.dnr_static_sets.slice()) |*set| {
            set.enabled = listContains(&ids, sl(set.id));
        }
        for (v.dnr_static_rules.slice()) |*rule| {
            if (rule.ruleset_id) |rid| rule.enabled = listContains(&ids, sl(rid));
        }
        return abi.OK;
    }
    if (eq(slot, "dnrStatic")) {
        var pairs = Vec(Pair){};
        defer freePairs(&pairs);
        if (parseFlatJsonObject(json, &pairs) != abi.OK) return failInvalid(v, "Invalid argument: dnrStatic must be an object");
        if (pairs.len > 100) return failInvalid(v, "Invalid argument: static ruleset count limit exceeded");
        const tmp = if_ea_context_new(v.id, "", "") orelse return abi.ERR_OOM;
        defer if_ea_context_destroy(tmp);
        for (pairs.slice()) |pr| {
            var enabled = false;
            for (v.dnr_static_sets.slice()) |set| {
                if (eq(sl(set.id), sl(pr.name))) enabled = set.enabled;
            }
            const rules_z = dupZ(sl(pr.value)) orelse return abi.ERR_OOM;
            const rc = if_ea_dnr_load_static_ruleset(tmp, pr.name, enabled, rules_z);
            freeZ(rules_z);
            if (rc != abi.OK) {
                if (tmp.last_error) |e| setLastError(v, sl(e));
                return rc;
            }
        }
        for (v.dnr_static_rules.slice()) |*rule| freeDnrRule(rule);
        v.dnr_static_rules.deinit();
        for (v.dnr_static_sets.slice()) |set| freeZ(set.id);
        v.dnr_static_sets.deinit();
        v.dnr_static_rules = tmp.dnr_static_rules;
        v.dnr_static_sets = tmp.dnr_static_sets;
        v.dnr_static_regex_count = tmp.dnr_static_regex_count;
        tmp.dnr_static_rules = .{};
        tmp.dnr_static_sets = .{};
        tmp.dnr_static_regex_count = 0;
        return abi.OK;
    }
    if (eq(slot, "omnibox")) {
        var pairs = Vec(Pair){};
        defer freePairs(&pairs);
        if (parseFlatJsonObject(json, &pairs) != abi.OK) return failInvalid(v, "Invalid argument: omnibox state must be an object");
        var buf = Bytes{};
        defer buf.deinit();
        var present = false;
        if (!transformFieldString(&pairs, "defaultSuggestion", &buf, &present)) return failInvalid(v, "Invalid argument: defaultSuggestion must be a string");
        if (buf.len > 8192) return failInvalid(v, "Invalid argument: defaultSuggestion is too long");
        const nd = dupZ(buf.slice()) orelse return abi.ERR_OOM;
        freeZ(v.omnibox_default);
        v.omnibox_default = nd;
        return abi.OK;
    }
    if (eq(slot, "commands")) {
        var objects = Vec(Z){};
        defer freeZList(&objects);
        if (splitJsonObjectArray(json, &objects) != abi.OK) return failInvalid(v, "Invalid argument: commands state must be an array");
        if (objects.len > 1000) return failInvalid(v, "Invalid argument: too many commands");
        var updates = Vec(Command){};
        defer {
            for (updates.slice()) |cmd| {
                freeZ(cmd.name);
                freeZ(cmd.description);
                freeZ(cmd.shortcut);
            }
            updates.deinit();
        }
        for (objects.slice()) |object_text| {
            var fields = Vec(Pair){};
            defer freePairs(&fields);
            if (parseFlatJsonObject(sl(object_text), &fields) != abi.OK) return failInvalid(v, "Invalid argument: command must be an object");
            var name_buf = Bytes{};
            defer name_buf.deinit();
            var shortcut_buf = Bytes{};
            defer shortcut_buf.deinit();
            var present = false;
            if (!transformFieldString(&fields, "name", &name_buf, &present) or !present or name_buf.len == 0 or name_buf.len > 1024) return failInvalid(v, "Invalid argument: command name is required");
            if (!transformFieldString(&fields, "shortcut", &shortcut_buf, &present) or shortcut_buf.len > 256) return failInvalid(v, "Invalid argument: command shortcut must be a string");
            for (updates.slice()) |cmd| {
                if (eq(sl(cmd.name), name_buf.slice())) return failInvalid(v, "Invalid argument: duplicate command name");
            }
            var cmd = Command{ .name = undefined, .description = undefined, .shortcut = undefined };
            var cmd_done = false;
            var cmd_stage: usize = 0;
            defer {
                if (!cmd_done) {
                    if (cmd_stage > 0) freeZ(cmd.name);
                    if (cmd_stage > 1) freeZ(cmd.description);
                    if (cmd_stage > 2) freeZ(cmd.shortcut);
                }
            }
            cmd.name = dupZ(name_buf.slice()) orelse return abi.ERR_OOM;
            cmd_stage = 1;
            cmd.description = dupZ("") orelse return abi.ERR_OOM;
            cmd_stage = 2;
            cmd.shortcut = dupZ(shortcut_buf.slice()) orelse return abi.ERR_OOM;
            cmd_stage = 3;
            if (!updates.append(cmd)) return abi.ERR_OOM;
            cmd_done = true;
        }
        var next = Vec(Command){};
        defer {
            for (next.slice()) |cmd| {
                freeZ(cmd.name);
                freeZ(cmd.description);
                freeZ(cmd.shortcut);
            }
            next.deinit();
        }
        for (if (v.state_exact_commands) v.commands.slice()[0..0] else v.commands.slice()) |existing| {
            var cmd = Command{ .name = undefined, .description = undefined, .shortcut = undefined };
            var cmd_done = false;
            var cmd_stage: usize = 0;
            defer {
                if (!cmd_done) {
                    if (cmd_stage > 0) freeZ(cmd.name);
                    if (cmd_stage > 1) freeZ(cmd.description);
                    if (cmd_stage > 2) freeZ(cmd.shortcut);
                }
            }
            cmd.name = dupZ(sl(existing.name)) orelse return abi.ERR_OOM;
            cmd_stage = 1;
            cmd.description = dupZ(sl(existing.description)) orelse return abi.ERR_OOM;
            cmd_stage = 2;
            var shortcut_text = sl(existing.shortcut);
            for (updates.slice()) |update| {
                if (eq(sl(update.name), sl(existing.name))) shortcut_text = sl(update.shortcut);
            }
            cmd.shortcut = dupZ(shortcut_text) orelse return abi.ERR_OOM;
            cmd_stage = 3;
            if (!next.append(cmd)) return abi.ERR_OOM;
            cmd_done = true;
        }
        for (updates.slice()) |update| {
            var found = false;
            for (next.slice()) |cmd| {
                if (eq(sl(cmd.name), sl(update.name))) found = true;
            }
            if (found) continue;
            var cmd = Command{ .name = undefined, .description = undefined, .shortcut = undefined };
            var cmd_done = false;
            var cmd_stage: usize = 0;
            defer {
                if (!cmd_done) {
                    if (cmd_stage > 0) freeZ(cmd.name);
                    if (cmd_stage > 1) freeZ(cmd.description);
                    if (cmd_stage > 2) freeZ(cmd.shortcut);
                }
            }
            cmd.name = dupZ(sl(update.name)) orelse return abi.ERR_OOM;
            cmd_stage = 1;
            cmd.description = dupZ("") orelse return abi.ERR_OOM;
            cmd_stage = 2;
            cmd.shortcut = dupZ(sl(update.shortcut)) orelse return abi.ERR_OOM;
            cmd_stage = 3;
            if (!next.append(cmd)) return abi.ERR_OOM;
            cmd_done = true;
        }
        if (next.len > 1000) return failInvalid(v, "Invalid argument: too many commands");
        for (v.commands.slice()) |cmd| {
            freeZ(cmd.name);
            freeZ(cmd.description);
            freeZ(cmd.shortcut);
        }
        v.commands.deinit();
        v.commands = next;
        next = .{};
        return abi.OK;
    }
    if (eq(slot, "menus")) {
        var pairs = Vec(Pair){};
        defer freePairs(&pairs);
        var pairs_index = PairIndex{};
        defer pairIndexDeinit(&pairs_index);
        if (parseFlatJsonObjectIndexed(json, &pairs, &pairs_index) != abi.OK) return failInvalid(v, "Invalid argument: menus state must be an object");
        if (pairs.len > 10000) return failInvalid(v, "Invalid argument: too many menus");
        var menus = Vec(MenuItem){};
        defer {
            for (menus.slice()) |*m| freeMenu(m);
            menus.deinit();
        }
        for (pairs.slice()) |pr| {
            var fields = Vec(Pair){};
            defer freePairs(&fields);
            if (parseFlatJsonObject(sl(pr.value), &fields) != abi.OK) return failInvalid(v, "Invalid argument: menu must be an object");
            var title_buf = Bytes{};
            defer title_buf.deinit();
            var type_buf = Bytes{};
            defer type_buf.deinit();
            var parent_buf = Bytes{};
            defer parent_buf.deinit();
            var present = false;
            if (sl(pr.name).len == 0 or sl(pr.name).len > 1024) return failInvalid(v, "Invalid argument: menu id is invalid");
            if (!transformFieldString(&fields, "title", &title_buf, &present) or title_buf.len > 8192) return failInvalid(v, "Invalid argument: menu title must be a string");
            if (!transformFieldString(&fields, "type", &type_buf, &present)) return failInvalid(v, "Invalid argument: menu type must be a string");
            if (type_buf.len == 0) {
                if (!type_buf.appendSlice("normal")) return abi.ERR_OOM;
            }
            if (!eq(type_buf.slice(), "normal") and !eq(type_buf.slice(), "checkbox") and !eq(type_buf.slice(), "radio") and !eq(type_buf.slice(), "separator")) return failInvalid(v, "Invalid argument: menu type is invalid");
            const has_parent = transformFieldString(&fields, "parentId", &parent_buf, &present);
            if (!has_parent or parent_buf.len > 1024) return failInvalid(v, "Invalid argument: menu parentId must be a string");
            if (present and eq(parent_buf.slice(), sl(pr.name))) return failInvalid(v, "Invalid argument: menu parentId is cyclic");
            var contexts: u32 = 1;
            if (pairsGet(&fields, "contexts")) |raw| {
                var list = Vec(Z){};
                defer freeZList(&list);
                if (parseJsonStringArray(raw, &list) != abi.OK or list.len == 0 or list.len > 64) return failInvalid(v, "Invalid argument: menu contexts must be a non-empty string array");
                contexts = 0;
                for (list.slice()) |item| {
                    const bit = contextBit(sl(item));
                    if (bit == 0) return failInvalid(v, "Invalid argument: unknown menu context");
                    contexts |= bit;
                }
            }
            var item = MenuItem{
                .id = undefined,
                .title = undefined,
                .parent_id = null,
                .contexts = contexts,
                .typ = undefined,
            };
            var item_done = false;
            var item_stage: usize = 0;
            defer {
                if (!item_done) {
                    if (item_stage > 0) freeZ(item.id);
                    if (item_stage > 1) freeZ(item.title);
                    freeZ(item.parent_id);
                    if (item_stage > 2) freeZ(item.typ);
                    freeZList(&item.document_url_patterns);
                    freeZList(&item.target_url_patterns);
                }
            }
            item.id = dupZ(sl(pr.name)) orelse return abi.ERR_OOM;
            item_stage = 1;
            item.title = dupZ(title_buf.slice()) orelse return abi.ERR_OOM;
            item_stage = 2;
            if (present and parent_buf.len > 0) {
                item.parent_id = dupZ(parent_buf.slice()) orelse return abi.ERR_OOM;
            }
            item.typ = dupZ(type_buf.slice()) orelse return abi.ERR_OOM;
            item_stage = 3;
            if (pairsGet(&fields, "checked")) |raw| item.checked = eq(trim(raw), "true");
            if (pairsGet(&fields, "enabled")) |raw| item.enabled = !eq(trim(raw), "false");
            if (pairsGet(&fields, "visible")) |raw| item.visible = !eq(trim(raw), "false");
            const pattern_fields = [_]struct { key: []const u8, list: *Vec(Z) }{
                .{ .key = "documentUrlPatterns", .list = &item.document_url_patterns },
                .{ .key = "targetUrlPatterns", .list = &item.target_url_patterns },
            };
            for (pattern_fields) |field| {
                if (pairsGet(&fields, field.key)) |raw| {
                    if (parseJsonStringArray(raw, field.list) != abi.OK or field.list.len > 1024) return failInvalid(v, "Invalid argument: menu URL patterns must be a string array");
                    for (field.list.slice()) |pattern| {
                        if (!validMatchPattern(sl(pattern))) return failInvalid(v, "Invalid argument: menu URL pattern is invalid");
                    }
                }
            }
            if (!menus.append(item)) return abi.ERR_OOM;
            item_done = true;
        }
        for (menus.slice()) |m| {
            if (m.parent_id) |parent| {
                if (pairIndexFind(&pairs_index, &pairs, sl(parent)) == null) return failInvalid(v, "Invalid argument: menu parentId is unknown");
                var cursor: []const u8 = sl(parent);
                var hops: usize = 0;
                while (hops <= menus.len) : (hops += 1) {
                    const at = pairIndexFind(&pairs_index, &pairs, cursor) orelse break;
                    const ancestor = menus.slice()[at];
                    if (ancestor.parent_id == null) break;
                    cursor = sl(ancestor.parent_id);
                    if (eq(cursor, sl(m.id))) return failInvalid(v, "Invalid argument: menu parentId is cyclic");
                }
                if (hops > menus.len) return failInvalid(v, "Invalid argument: menu parentId is cyclic");
            }
        }
        for (v.menus.slice()) |*m| freeMenu(m);
        v.menus.deinit();
        v.menus = menus;
        menus = .{};
        return abi.OK;
    }
    if (eq(slot, "action")) {
        var pairs = Vec(Pair){};
        defer freePairs(&pairs);
        if (parseFlatJsonObject(json, &pairs) != abi.OK) return failInvalid(v, "Invalid argument: action state must be an object");
        var actions = Vec(ActionState){};
        defer {
            for (actions.slice()) |*a| freeAction(a);
            actions.deinit();
        }
        const buckets = [_]struct { key: []const u8, tab_id: c_int }{
            .{ .key = "global", .tab_id = -1 },
        };
        for (buckets) |bucket| {
            const raw = pairsGet(&pairs, bucket.key) orelse continue;
            const rc = stateParseActionBucket(v, raw, bucket.tab_id, &actions);
            if (rc != abi.OK) return rc;
        }
        if (pairsGet(&pairs, "tabs")) |tabs_raw| {
            var tab_pairs = Vec(Pair){};
            defer freePairs(&tab_pairs);
            if (parseFlatJsonObject(tabs_raw, &tab_pairs) != abi.OK) return failInvalid(v, "Invalid argument: action tabs must be an object");
            if (tab_pairs.len > 10000) return failInvalid(v, "Invalid argument: too many action tab states");
            for (tab_pairs.slice()) |pr| {
                const tab_id = jsonRawInt(sl(pr.name)) orelse return failInvalid(v, "Invalid argument: action tab id is invalid");
                if (tab_id < 0) return failInvalid(v, "Invalid argument: action tab id is invalid");
                const rc = stateParseActionBucket(v, sl(pr.value), @intCast(tab_id), &actions);
                if (rc != abi.OK) return rc;
            }
        }
        for (v.actions.slice()) |*a| freeAction(a);
        v.actions.deinit();
        v.actions = actions;
        actions = .{};
        return abi.OK;
    }
    if (eq(slot, "notifications")) {
        var pairs = Vec(Pair){};
        defer freePairs(&pairs);
        var pairs_index = PairIndex{};
        defer pairIndexDeinit(&pairs_index);
        if (parseFlatJsonObjectIndexed(json, &pairs, &pairs_index) != abi.OK) return failInvalid(v, "Invalid argument: notifications state must be an object");
        if (pairs.len > 256) return failInvalid(v, "Invalid argument: too many notifications");
        var notifs = Vec(Notification){};
        defer {
            for (notifs.slice()) |*n| freeNotification(n);
            notifs.deinit();
        }
        for (pairs.slice()) |pr| {
            var fields = Vec(Pair){};
            defer freePairs(&fields);
            if (parseFlatJsonObject(sl(pr.value), &fields) != abi.OK) return failInvalid(v, "Invalid argument: notification must be an object");
            var bufs = [_]Bytes{ .{}, .{}, .{}, .{} };
            defer {
                for (&bufs) |*b| b.deinit();
            }
            const keys = [_][]const u8{ "type", "title", "message", "iconUrl" };
            for (keys, 0..) |key, ki| {
                var present = false;
                if (!transformFieldString(&fields, key, &bufs[ki], &present)) return failInvalid(v, "Invalid argument: notification field must be a string");
            }
            if (sl(pr.name).len == 0 or sl(pr.name).len > 1024) return failInvalid(v, "Invalid argument: notification id is invalid");
            if (bufs[1].len > 8192 or bufs[2].len > 8192 or bufs[3].len > 8192) return failInvalid(v, "Invalid argument: notification text is too long");
            if (bufs[0].len == 0) {
                if (!bufs[0].appendSlice("basic")) return abi.ERR_OOM;
            }
            if (!eqAny(bufs[0].slice(), &.{ "basic", "image", "list", "progress" })) return failInvalid(v, "Invalid argument: notification type is invalid");
            var priority: c_int = 0;
            if (pairsGet(&fields, "priority")) |raw| {
                const pv = jsonRawInt(raw) orelse return failInvalid(v, "Invalid argument: notification priority is invalid");
                if (pv < -2 or pv > 2) return failInvalid(v, "Invalid argument: notification priority is invalid");
                priority = @intCast(pv);
            }
            var notif = Notification{
                .id = undefined,
                .typ = undefined,
                .title = undefined,
                .message = undefined,
                .icon_url = undefined,
                .priority = priority,
            };
            var notif_done = false;
            var notif_stage: usize = 0;
            defer {
                if (!notif_done) {
                    if (notif_stage > 0) freeZ(notif.id);
                    if (notif_stage > 1) freeZ(notif.typ);
                    if (notif_stage > 2) freeZ(notif.title);
                    if (notif_stage > 3) freeZ(notif.message);
                    if (notif_stage > 4) freeZ(notif.icon_url);
                    freeZList(&notif.buttons);
                }
            }
            notif.id = dupZ(sl(pr.name)) orelse return abi.ERR_OOM;
            notif_stage = 1;
            notif.typ = dupZ(bufs[0].slice()) orelse return abi.ERR_OOM;
            notif_stage = 2;
            notif.title = dupZ(bufs[1].slice()) orelse return abi.ERR_OOM;
            notif_stage = 3;
            notif.message = dupZ(bufs[2].slice()) orelse return abi.ERR_OOM;
            notif_stage = 4;
            notif.icon_url = dupZ(bufs[3].slice()) orelse return abi.ERR_OOM;
            notif_stage = 5;
            if (pairsGet(&fields, "buttons")) |raw| {
                var objects = Vec(Z){};
                defer freeZList(&objects);
                if (splitJsonObjectArray(raw, &objects) != abi.OK or objects.len > 2) return failInvalid(v, "Invalid argument: notification buttons are invalid");
                for (objects.slice()) |object_text| {
                    var button_fields = Vec(Pair){};
                    defer freePairs(&button_fields);
                    if (parseFlatJsonObject(sl(object_text), &button_fields) != abi.OK) return failInvalid(v, "Invalid argument: notification button must be an object");
                    var title_buf = Bytes{};
                    defer title_buf.deinit();
                    var present = false;
                    if (!transformFieldString(&button_fields, "title", &title_buf, &present) or !present or title_buf.len > 8192) return failInvalid(v, "Invalid argument: notification button title is required");
                    const title_z = dupZ(title_buf.slice()) orelse return abi.ERR_OOM;
                    if (!notif.buttons.append(title_z)) {
                        freeZ(title_z);
                        return abi.ERR_OOM;
                    }
                }
            }
            if (pairsGet(&fields, "requireInteraction")) |raw| notif.require_interaction = eq(trim(raw), "true");
            if (pairsGet(&fields, "silent")) |raw| notif.silent = eq(trim(raw), "true");
            if (!notifs.append(notif)) return abi.ERR_OOM;
            notif_done = true;
        }
        for (v.notifications.slice()) |*n| freeNotification(n);
        v.notifications.deinit();
        v.notifications = notifs;
        notifs = .{};
        return abi.OK;
    }
    if (eq(slot, "dnrMatched")) {
        var objects = Vec(Z){};
        defer freeZList(&objects);
        if (splitJsonObjectArray(json, &objects) != abi.OK) return failInvalid(v, "Invalid argument: dnrMatched must be an array");
        if (objects.len > 1000) return failInvalid(v, "Invalid argument: too many matched rules");
        var next = Vec(MatchedRule){};
        defer {
            for (next.slice()) |m| {
                freeZ(m.url);
                freeZ(m.ruleset_id);
            }
            next.deinit();
        }
        for (objects.slice()) |object_text| {
            var fields = Vec(Pair){};
            defer freePairs(&fields);
            if (parseFlatJsonObject(sl(object_text), &fields) != abi.OK) return failInvalid(v, "Invalid argument: matched rule must be an object");
            var rule_id: i64 = 0;
            var ruleset_buf = Bytes{};
            defer ruleset_buf.deinit();
            if (pairsGet(&fields, "rule")) |rule_raw| {
                var rule_fields = Vec(Pair){};
                defer freePairs(&rule_fields);
                if (parseFlatJsonObject(rule_raw, &rule_fields) != abi.OK) return failInvalid(v, "Invalid argument: matched rule.rule must be an object");
                const rid_raw = pairsGet(&rule_fields, "ruleId") orelse return failInvalid(v, "Invalid argument: matched ruleId is required");
                rule_id = jsonRawInt(rid_raw) orelse return failInvalid(v, "Invalid argument: matched ruleId is invalid");
                var present = false;
                if (!transformFieldString(&rule_fields, "rulesetId", &ruleset_buf, &present)) return failInvalid(v, "Invalid argument: matched rulesetId must be a string");
            } else {
                return failInvalid(v, "Invalid argument: matched rule.rule is required");
            }
            if (rule_id < 1 or rule_id > 2147483647) return failInvalid(v, "Invalid argument: matched ruleId is invalid");
            if (ruleset_buf.len > 256) return failInvalid(v, "Invalid argument: matched rulesetId is too long");
            var tab_id: i64 = -1;
            if (pairsGet(&fields, "tabId")) |raw| {
                tab_id = jsonRawInt(raw) orelse return failInvalid(v, "Invalid argument: matched tabId is invalid");
            }
            var time_stamp: i64 = 0;
            if (pairsGet(&fields, "timeStamp")) |raw| {
                time_stamp = jsonRawI64(raw) orelse return failInvalid(v, "Invalid argument: matched timeStamp is invalid");
            }
            if (tab_id < -1 or tab_id > 2147483647) return failInvalid(v, "Invalid argument: matched tabId is invalid");
            if (time_stamp < 0) return failInvalid(v, "Invalid argument: matched timeStamp is invalid");
            var matched = MatchedRule{
                .rule_id = @intCast(rule_id),
                .url = undefined,
                .time = time_stamp,
                .tab_id = @intCast(tab_id),
                .session = eq(ruleset_buf.slice(), "_session"),
                .ruleset_id = null,
            };
            var matched_done = false;
            var matched_stage: usize = 0;
            defer {
                if (!matched_done) {
                    if (matched_stage > 0) freeZ(matched.url);
                    freeZ(matched.ruleset_id);
                }
            }
            matched.url = dupZ("") orelse return abi.ERR_OOM;
            matched_stage = 1;
            if (ruleset_buf.len > 0 and !eq(ruleset_buf.slice(), "_dynamic") and !eq(ruleset_buf.slice(), "_session")) {
                matched.ruleset_id = dupZ(ruleset_buf.slice()) orelse return abi.ERR_OOM;
            }
            if (!next.append(matched)) return abi.ERR_OOM;
            matched_done = true;
        }
        for (v.matched_rules.slice()[v.matched_head..]) |m| {
            freeZ(m.url);
            freeZ(m.ruleset_id);
        }
        v.matched_rules.deinit();
        v.matched_rules = next;
        v.matched_head = 0;
        next = .{};
        return abi.OK;
    }
    if (eq(slot, "storageSyncMeta")) {
        var pairs = Vec(Pair){};
        defer freePairs(&pairs);
        if (parseFlatJsonObject(json, &pairs) != abi.OK) return failInvalid(v, "Invalid argument: storageSyncMeta must be an object");
        const times_raw = pairsGet(&pairs, "times") orelse return failInvalid(v, "Invalid argument: storageSyncMeta.times is required");
        const times_z = dupZ(times_raw) orelse return abi.ERR_OOM;
        defer freeZ(times_z);
        return if_ea_storage_restore_sync_write_times(ctx, times_z);
    }
    if (eq(slot, "sidePanel")) {
        if (json.len > 262144) return failInvalid(v, "Invalid argument: sidePanel state is too large");
        var pairs = Vec(Pair){};
        defer freePairs(&pairs);
        if (parseFlatJsonObject(json, &pairs) != abi.OK) return failInvalid(v, "Invalid argument: sidePanel state must be an object");
        const nz = dupZ(trim(json)) orelse return abi.ERR_OOM;
        freeZ(v.side_panel_json);
        v.side_panel_json = nz;
        return abi.OK;
    }
    if (eq(slot, "contentScripts")) {
        var objects = Vec(Z){};
        defer freeZList(&objects);
        if (splitJsonObjectArray(json, &objects) != abi.OK) return failInvalid(v, "Invalid argument: contentScripts state must be an array");
        if (objects.len > 1024) return failInvalid(v, "Invalid argument: too many registered content scripts");
        var next = Vec(ContentScriptReg){};
        var next_done = false;
        defer {
            if (!next_done) {
                for (next.slice()) |*reg| freeContentScript(reg);
                next.deinit();
            }
        }
        for (objects.slice()) |object_text| {
            var fields = Vec(Pair){};
            defer freePairs(&fields);
            if (parseFlatJsonObject(sl(object_text), &fields) != abi.OK) return failInvalid(v, "Invalid argument: content script must be an object");
            if (!pairsHasOnlyKeys(&fields, &.{ "id", "matches", "excludeMatches", "includeGlobs", "excludeGlobs", "js", "css", "runAt", "world", "allFrames", "matchAboutBlank", "matchOriginAsFallback", "persistAcrossSessions" })) return failInvalid(v, "Invalid argument: unknown content script field");
            var id_buf = Bytes{};
            defer id_buf.deinit();
            var run_buf = Bytes{};
            defer run_buf.deinit();
            var world_buf = Bytes{};
            defer world_buf.deinit();
            var present = false;
            if (!transformFieldString(&fields, "id", &id_buf, &present) or !present or id_buf.len == 0 or id_buf.len > 256) return failInvalid(v, "Invalid argument: content script id is required");
            for (next.slice()) |reg| {
                if (eq(sl(reg.id), id_buf.slice())) return failInvalid(v, "Invalid argument: duplicate content script id");
            }
            if (!transformFieldString(&fields, "runAt", &run_buf, &present)) return failInvalid(v, "Invalid argument: runAt must be a string");
            const run_at_text = if (run_buf.len > 0) run_buf.slice() else "document_idle";
            if (!eqAny(run_at_text, &.{ "document_start", "document_end", "document_idle" })) return failInvalid(v, "Invalid argument: runAt is invalid");
            if (!transformFieldString(&fields, "world", &world_buf, &present)) return failInvalid(v, "Invalid argument: world must be a string");
            const world_text = if (world_buf.len > 0) world_buf.slice() else "ISOLATED";
            if (!eq(world_text, "ISOLATED") and !eq(world_text, "MAIN")) return failInvalid(v, "Invalid argument: world is invalid");
            const reg_id2 = dupZ(id_buf.slice()) orelse return abi.ERR_OOM;
            const reg_run2 = dupZ(run_at_text) orelse {
                freeZ(reg_id2);
                return abi.ERR_OOM;
            };
            const reg_world2 = dupZ(world_text) orelse {
                freeZ(reg_id2);
                freeZ(reg_run2);
                return abi.ERR_OOM;
            };
            var reg = ContentScriptReg{
                .id = reg_id2,
                .run_at = reg_run2,
                .world = reg_world2,
            };
            var reg_done = false;
            defer {
                if (!reg_done) freeContentScript(&reg);
            }
            const list_fields = [_]struct { key: []const u8, target: *Vec(Z) }{
                .{ .key = "matches", .target = &reg.matches },
                .{ .key = "excludeMatches", .target = &reg.exclude_matches },
                .{ .key = "includeGlobs", .target = &reg.include_globs },
                .{ .key = "excludeGlobs", .target = &reg.exclude_globs },
                .{ .key = "js", .target = &reg.js },
                .{ .key = "css", .target = &reg.css },
            };
            for (list_fields) |lf| {
                if (pairsGet(&fields, lf.key)) |raw| {
                    if (parseJsonStringArray(trim(raw), lf.target) != abi.OK) return failInvalid(v, "Invalid argument: content script list fields must be string arrays");
                    if (lf.target.len > 1024) return failInvalid(v, "Invalid argument: content script list is too long");
                }
            }
            if (reg.matches.len == 0) return failInvalid(v, "Invalid argument: content script matches is required");
            for (reg.matches.slice()) |pattern| {
                if (!validMatchPattern(sl(pattern))) return failInvalid(v, "Invalid argument: content script matches must be valid match patterns");
            }
            for (reg.exclude_matches.slice()) |pattern| {
                if (!validMatchPattern(sl(pattern))) return failInvalid(v, "Invalid argument: content script excludeMatches must be valid match patterns");
            }
            if (reg.js.len == 0 and reg.css.len == 0) return failInvalid(v, "Invalid argument: content script js or css is required");
            for (reg.include_globs.slice()) |pattern| {
                if (sl(pattern).len == 0 or sl(pattern).len > 2048) return failInvalid(v, "Invalid argument: content script includeGlobs entries are invalid");
            }
            for (reg.exclude_globs.slice()) |pattern| {
                if (sl(pattern).len == 0 or sl(pattern).len > 2048) return failInvalid(v, "Invalid argument: content script excludeGlobs entries are invalid");
            }
            for (reg.js.slice()) |file| {
                if (!validRelPath(sl(file))) return failInvalid(v, "Invalid argument: content script js entries must be relative paths");
            }
            for (reg.css.slice()) |file| {
                if (!validRelPath(sl(file))) return failInvalid(v, "Invalid argument: content script css entries must be relative paths");
            }
            const bool_fields = [_]struct { key: []const u8, target: *bool }{
                .{ .key = "allFrames", .target = &reg.all_frames },
                .{ .key = "matchAboutBlank", .target = &reg.match_about_blank },
                .{ .key = "matchOriginAsFallback", .target = &reg.match_origin_as_fallback },
                .{ .key = "persistAcrossSessions", .target = &reg.persist },
            };
            for (bool_fields) |bf| {
                if (pairsGet(&fields, bf.key)) |raw| {
                    const value = trim(raw);
                    if (eq(value, "true")) {
                        bf.target.* = true;
                    } else if (eq(value, "false")) {
                        bf.target.* = false;
                    } else return failInvalid(v, "Invalid argument: content script boolean fields must be booleans");
                }
            }
            if (!next.append(reg)) return abi.ERR_OOM;
            reg_done = true;
        }
        for (v.content_scripts.slice()) |*reg| freeContentScript(reg);
        v.content_scripts.deinit();
        v.content_scripts = next;
        next_done = true;
        return abi.OK;
    }
    if (eq(slot, "dnrActionOptions")) {
        var pairs = Vec(Pair){};
        defer freePairs(&pairs);
        if (parseFlatJsonObject(json, &pairs) != abi.OK) return failInvalid(v, "Invalid argument: dnrActionOptions state must be an object");
        if (!pairsHasOnlyKeys(&pairs, &.{"displayActionCountAsBadgeText"})) return failInvalid(v, "Invalid argument: unknown dnrActionOptions field");
        if (pairsGet(&pairs, "displayActionCountAsBadgeText")) |raw| {
            const trimmed = trim(raw);
            if (eq(trimmed, "true")) {
                v.dnr_action_options_display = true;
            } else if (eq(trimmed, "false")) {
                v.dnr_action_options_display = false;
            } else return failInvalid(v, "Invalid argument: displayActionCountAsBadgeText must be a boolean");
        } else {
            v.dnr_action_options_display = false;
        }
        return abi.OK;
    }
    setLastError(v, "Invalid argument: unknown or unsupported state slot");
    return abi.ERR_UNSUPPORTED;
}
export fn if_ea_background_idle_ms(ctx: ?*const ExtContext, now_ms: i64) callconv(.c) i64 {
    const v = ctx orelse return -1;
    if (v.bg_last_activity_ms == 0) return -1;
    const now = if (now_ms != 0) now_ms else nowMs();
    if (now < v.bg_last_activity_ms) return 0;
    return now - v.bg_last_activity_ms;
}
export fn if_ea_background_should_stop(ctx: ?*const ExtContext, now_ms: i64, idle_limit_ms: i64) callconv(.c) bool {
    const v = ctx orelse return false;
    if (v.bg_persistent or v.bg_kind == 0 or v.bg_kind == 3) return false;
    const limit = if (idle_limit_ms > 0) idle_limit_ms else 30000;
    const idle = if_ea_background_idle_ms(ctx, now_ms);
    return idle >= limit;
}

fn requestFieldString(pairs: *Vec(Pair), key: []const u8, buf: *Bytes, present: *bool) bool {
    present.* = false;
    const raw = pairsGet(pairs, key) orelse return true;
    present.* = true;
    return jsonRawString(raw, buf);
}
fn requestFieldInt(pairs: *Vec(Pair), key: []const u8, default_value: i64, present: *bool) ?i64 {
    present.* = false;
    const raw = pairsGet(pairs, key) orelse return default_value;
    present.* = true;
    const text = trim(raw);
    if (text.len == 0 or text.len > 18) return null;
    var i: usize = 0;
    var neg = false;
    if (text[0] == '-') {
        neg = true;
        i = 1;
    }
    if (i >= text.len) return null;
    var value: i64 = 0;
    while (i < text.len) : (i += 1) {
        if (text[i] < '0' or text[i] > '9') return null;
        value = value * 10 + (text[i] - '0');
    }
    return if (neg) -value else value;
}
