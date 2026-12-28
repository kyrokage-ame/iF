const abi = @import("abi.zig");
extern "c" fn nanosleep(req: *const abi.c.Timespec, rem: ?*abi.c.Timespec) c_int;
const c = abi.c;
const Writer = struct {
    out: ?[*]u8,
    cap: usize,
    len: usize = 0,
    fn byte(self: *Writer, b: u8) void {
        if (self.out) |o| {
            if (self.len < self.cap) o[self.len] = b;
        }
        self.len +|= 1;
    }
    fn bytes(self: *Writer, data: [*]const u8, n: usize) void {
        if (self.out) |o| {
            if (self.len < self.cap and n > 0) {
                const room = self.cap - self.len;
                _ = c.memmove(o + self.len, data, @min(room, n));
            }
        }
        self.len +|= n;
    }
    fn finish(self: *Writer, out_len: ?*usize) c_int {
        if (out_len) |p| p.* = self.len;
        if (self.out == null and self.len > 0) return abi.ERR_INVALID;
        if (self.len > self.cap) return abi.ERR_INVALID;
        return abi.OK;
    }
};
fn setLen(out_len: ?*usize, v: usize) void {
    if (out_len) |p| p.* = v;
}
fn readU24(data: [*]const u8) u32 {
    return (@as(u32, data[0]) << 16) | (@as(u32, data[1]) << 8) | data[2];
}
fn readU32(data: [*]const u8) u32 {
    return (@as(u32, data[0]) << 24) | (@as(u32, data[1]) << 16) | (@as(u32, data[2]) << 8) | data[3];
}
fn writeU32(w: *Writer, v: u32) void {
    w.byte(@truncate(v >> 24));
    w.byte(@truncate(v >> 16));
    w.byte(@truncate(v >> 8));
    w.byte(@truncate(v));
}
const preface = "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n";
export fn if_h2_client_preface(out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    var w = Writer{ .out = out, .cap = cap };
    w.bytes(preface.ptr, preface.len);
    return w.finish(out_len);
}
export fn if_h2_is_client_preface(data: ?[*]const u8, len: usize) callconv(.c) bool {
    const d = data orelse return false;
    if (len < preface.len) return false;
    return c.memcmp(d, preface.ptr, preface.len) == 0;
}
pub const H2Frame = extern struct { length: u32, type: u8, flags: u8, stream_id: u32, header_len: usize, payload: ?[*]const u8 };
export fn if_h2_frame_encode(frame_type: u8, flags: u8, stream_id: u32, payload: ?[*]const u8, payload_len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (payload_len > 0xffffff) return abi.ERR_INVALID;
    if (payload_len > 0 and payload == null) return abi.ERR_INVALID;
    if (stream_id & 0x80000000 != 0) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    w.byte(@truncate(payload_len >> 16));
    w.byte(@truncate(payload_len >> 8));
    w.byte(@truncate(payload_len));
    w.byte(frame_type);
    w.byte(flags);
    writeU32(&w, stream_id);
    if (payload_len > 0) w.bytes(payload.?, payload_len);
    return w.finish(out_len);
}
export fn if_h2_frame_parse(data: ?[*]const u8, len: usize, out: ?*H2Frame, consumed: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (len < 9) return 1;
    const length = readU24(d);
    if (len < 9 + @as(usize, length)) return 1;
    o.length = length;
    o.type = d[3];
    o.flags = d[4];
    o.stream_id = readU32(d + 5) & 0x7fffffff;
    o.header_len = 9;
    o.payload = d + 9;
    setLen(consumed, 9 + @as(usize, length));
    return abi.OK;
}
fn validSetting(id: u16, value: u32) bool {
    return switch (id) {
        0 => false,
        2, 8, 9 => value <= 1,
        4 => value <= 0x7fffffff,
        5 => value >= 16384 and value <= 16777215,
        else => true,
    };
}
export fn if_h2_settings_encode(ids: ?[*]const u16, values: ?[*]const u32, count: usize, ack: bool, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (ack and count != 0) return abi.ERR_INVALID;
    if (count > 64) return abi.ERR_INVALID;
    if (count > 0 and (ids == null or values == null)) return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        if (!validSetting(ids.?[i], values.?[i])) return abi.ERR_INVALID;
        var j: usize = 0;
        while (j < i) : (j += 1) if (ids.?[j] == ids.?[i]) return abi.ERR_INVALID;
    }
    var payload: [6 * 64]u8 = undefined;
    i = 0;
    while (i < count) : (i += 1) {
        payload[i * 6] = @truncate(ids.?[i] >> 8);
        payload[i * 6 + 1] = @truncate(ids.?[i]);
        payload[i * 6 + 2] = @truncate(values.?[i] >> 24);
        payload[i * 6 + 3] = @truncate(values.?[i] >> 16);
        payload[i * 6 + 4] = @truncate(values.?[i] >> 8);
        payload[i * 6 + 5] = @truncate(values.?[i]);
    }
    return if_h2_frame_encode(4, if (ack) 1 else 0, 0, &payload, count * 6, out, cap, out_len);
}
export fn if_h2_settings_parse(payload: ?[*]const u8, len: usize, flags: u8, ids: ?[*]u16, values: ?[*]u32, cap: usize, out_count: ?*usize) callconv(.c) c_int {
    if (flags & 1 != 0) {
        if (len != 0) return abi.ERR_PARSE;
        setLen(out_count, 0);
        return abi.OK;
    }
    if (len % 6 != 0) return abi.ERR_PARSE;
    const count = len / 6;
    if (count > cap) return abi.ERR_INVALID;
    if (count > 0 and (payload == null or ids == null or values == null)) return abi.ERR_INVALID;
    var seen: [8192]u8 = @splat(0);
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const id = (@as(u16, payload.?[i * 6]) << 8) | payload.?[i * 6 + 1];
        const value = readU32(payload.? + i * 6 + 2);
        if (!validSetting(id, value)) return abi.ERR_PARSE;
        const bit: u8 = @as(u8, 1) << @intCast(id & 7);
        if (seen[id >> 3] & bit != 0) return abi.ERR_PARSE;
        seen[id >> 3] |= bit;
    }
    i = 0;
    while (i < count) : (i += 1) {
        ids.?[i] = (@as(u16, payload.?[i * 6]) << 8) | payload.?[i * 6 + 1];
        values.?[i] = readU32(payload.? + i * 6 + 2);
    }
    setLen(out_count, count);
    return abi.OK;
}
export fn if_h2_ping_encode(opaque_data: ?[*]const u8, ack: bool, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const d = opaque_data orelse return abi.ERR_INVALID;
    return if_h2_frame_encode(6, if (ack) 1 else 0, 0, d, 8, out, cap, out_len);
}
export fn if_h2_ping_parse(payload: ?[*]const u8, len: usize, opaque_out: ?[*]u8) callconv(.c) c_int {
    const d = payload orelse return abi.ERR_INVALID;
    const o = opaque_out orelse return abi.ERR_INVALID;
    if (len != 8) return abi.ERR_PARSE;
    _ = c.memcpy(o, d, 8);
    return abi.OK;
}
export fn if_h2_goaway_encode(last_stream_id: u32, error_code: u32, debug_data: ?[*]const u8, debug_len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (last_stream_id & 0x80000000 != 0) return abi.ERR_INVALID;
    if (debug_len > 0 and debug_data == null) return abi.ERR_INVALID;
    if (debug_len > 0xfffff7) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    const total = 8 + debug_len;
    w.byte(@truncate(total >> 16));
    w.byte(@truncate(total >> 8));
    w.byte(@truncate(total));
    w.byte(7);
    w.byte(0);
    writeU32(&w, 0);
    writeU32(&w, last_stream_id);
    writeU32(&w, error_code);
    if (debug_len > 0) w.bytes(debug_data.?, debug_len);
    return w.finish(out_len);
}
export fn if_h2_goaway_parse(payload: ?[*]const u8, len: usize, last_stream_id: ?*u32, error_code: ?*u32, debug_data: ?*?[*]const u8, debug_len: ?*usize) callconv(.c) c_int {
    const d = payload orelse return abi.ERR_INVALID;
    if (len < 8) return abi.ERR_PARSE;
    if (last_stream_id) |p| p.* = readU32(d) & 0x7fffffff;
    if (error_code) |p| p.* = readU32(d + 4);
    if (debug_data) |p| p.* = d + 8;
    setLen(debug_len, len - 8);
    return abi.OK;
}
export fn if_h2_rst_stream_encode(stream_id: u32, error_code: u32, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (stream_id == 0) return abi.ERR_INVALID;
    var payload: [4]u8 = undefined;
    payload[0] = @truncate(error_code >> 24);
    payload[1] = @truncate(error_code >> 16);
    payload[2] = @truncate(error_code >> 8);
    payload[3] = @truncate(error_code);
    return if_h2_frame_encode(3, 0, stream_id, &payload, 4, out, cap, out_len);
}
export fn if_h2_rst_stream_parse(payload: ?[*]const u8, len: usize, error_code: ?*u32) callconv(.c) c_int {
    const d = payload orelse return abi.ERR_INVALID;
    if (len != 4) return abi.ERR_PARSE;
    if (error_code) |p| p.* = readU32(d);
    return abi.OK;
}
export fn if_h2_window_update_encode(stream_id: u32, increment: u32, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (increment == 0 or increment > 0x7fffffff) return abi.ERR_INVALID;
    var payload: [4]u8 = undefined;
    payload[0] = @truncate(increment >> 24);
    payload[1] = @truncate(increment >> 16);
    payload[2] = @truncate(increment >> 8);
    payload[3] = @truncate(increment);
    return if_h2_frame_encode(8, 0, stream_id, &payload, 4, out, cap, out_len);
}
export fn if_h2_window_update_parse(payload: ?[*]const u8, len: usize, increment: ?*u32) callconv(.c) c_int {
    const d = payload orelse return abi.ERR_INVALID;
    if (len != 4) return abi.ERR_PARSE;
    const v = readU32(d) & 0x7fffffff;
    if (v == 0) return abi.ERR_PARSE;
    if (increment) |p| p.* = v;
    return abi.OK;
}
export fn if_h2_priority_encode(stream_id: u32, dependency: u32, weight: u8, exclusive: bool, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (stream_id == 0 or stream_id & 0x80000000 != 0 or dependency & 0x80000000 != 0 or dependency == stream_id) return abi.ERR_INVALID;
    var payload: [5]u8 = undefined;
    const dep = dependency | (if (exclusive) @as(u32, 0x80000000) else 0);
    payload[0] = @truncate(dep >> 24);
    payload[1] = @truncate(dep >> 16);
    payload[2] = @truncate(dep >> 8);
    payload[3] = @truncate(dep);
    payload[4] = weight;
    return if_h2_frame_encode(2, 0, stream_id, &payload, 5, out, cap, out_len);
}
export fn if_h2_priority_parse(payload: ?[*]const u8, len: usize, dependency: ?*u32, weight: ?*u8, exclusive: ?*bool) callconv(.c) c_int {
    const d = payload orelse return abi.ERR_INVALID;
    if (len != 5) return abi.ERR_PARSE;
    const dep = readU32(d);
    if (dependency) |p| p.* = dep & 0x7fffffff;
    if (weight) |p| p.* = d[4];
    if (exclusive) |p| p.* = dep & 0x80000000 != 0;
    return abi.OK;
}
export fn if_h2_headers_block(payload: ?[*]const u8, len: usize, flags: u8, block: ?*?[*]const u8, block_len: ?*usize, dependency: ?*u32, weight: ?*u8, exclusive: ?*bool) callconv(.c) c_int {
    const d = payload orelse return abi.ERR_INVALID;
    var off: usize = 0;
    var pad: usize = 0;
    if (flags & 0x8 != 0) {
        if (len < 1) return abi.ERR_PARSE;
        pad = d[0];
        off = 1;
    }
    if (dependency) |p| p.* = 0;
    if (weight) |p| p.* = 15;
    if (exclusive) |p| p.* = false;
    if (flags & 0x20 != 0) {
        if (len < off + 5 + pad) return abi.ERR_PARSE;
        var dep: u32 = 0;
        var wgt: u8 = 15;
        var excl = false;
        _ = if_h2_priority_parse(d + off, 5, &dep, &wgt, &excl);
        if (dependency) |p| p.* = dep;
        if (weight) |p| p.* = wgt;
        if (exclusive) |p| p.* = excl;
        off += 5;
    }
    if (len < off + pad) return abi.ERR_PARSE;
    if (block) |p| p.* = d + off;
    setLen(block_len, len - off - pad);
    return abi.OK;
}
export fn if_h2_data_payload(payload: ?[*]const u8, len: usize, flags: u8, data: ?*?[*]const u8, data_len: ?*usize) callconv(.c) c_int {
    const d = payload orelse return abi.ERR_INVALID;
    var off: usize = 0;
    var pad: usize = 0;
    if (flags & 0x8 != 0) {
        if (len < 1) return abi.ERR_PARSE;
        pad = d[0];
        off = 1;
    }
    if (len < off + pad) return abi.ERR_PARSE;
    if (data) |p| p.* = d + off;
    setLen(data_len, len - off - pad);
    return abi.OK;
}
export fn if_h2_priority_share(weight: u8, total_weight: u32) callconv(.c) f64 {
    if (total_weight == 0) return 0;
    return @as(f64, @floatFromInt(@as(u32, weight) + 1)) / @as(f64, @floatFromInt(total_weight));
}
const huff_codes = [_]u32{
8184,8388568,268435426,268435427,268435428,268435429,268435430,268435431,268435432,16777194,1073741820,268435433,
268435434,1073741821,268435435,268435436,268435437,268435438,268435439,268435440,268435441,268435442,1073741822,268435443,
268435444,268435445,268435446,268435447,268435448,268435449,268435450,268435451,20,1016,1017,4090,
8185,21,248,2042,1018,1019,249,2043,250,22,23,24,
0,1,2,25,26,27,28,29,30,31,92,251,
32764,32,4091,1020,8186,33,93,94,95,96,97,98,
99,100,101,102,103,104,105,106,107,108,109,110,
111,112,113,114,252,115,253,8187,524272,8188,16380,34,
32765,3,35,4,36,5,37,38,39,6,116,117,
40,41,42,7,43,118,44,8,9,45,119,120,
121,122,123,32766,2044,16381,8189,268435452,1048550,4194258,1048551,1048552,
4194259,4194260,4194261,8388569,4194262,8388570,8388571,8388572,8388573,8388574,16777195,8388575,
16777196,16777197,4194263,8388576,16777198,8388577,8388578,8388579,8388580,2097116,4194264,8388581,
4194265,8388582,8388583,16777199,4194266,2097117,1048553,4194267,4194268,8388584,8388585,2097118,
8388586,4194269,4194270,16777200,2097119,4194271,8388587,8388588,2097120,2097121,4194272,2097122,
8388589,4194273,8388590,8388591,1048554,4194274,4194275,4194276,8388592,4194277,4194278,8388593,
67108832,67108833,1048555,524273,4194279,8388594,4194280,33554412,67108834,67108835,67108836,134217694,
134217695,67108837,16777201,33554413,524274,2097123,67108838,134217696,134217697,67108839,134217698,16777202,
2097124,2097125,67108840,67108841,268435453,134217699,134217700,134217701,1048556,16777203,1048557,2097126,
4194281,2097127,2097128,8388595,4194282,4194283,33554414,33554415,16777204,16777205,67108842,8388596,
67108843,134217702,67108844,67108845,134217703,134217704,134217705,134217706,134217707,268435454,134217708,134217709,
134217710,134217711,134217712,67108846,1073741823,
};
const huff_lens = [_]u8{
13,23,28,28,28,28,28,28,28,24,30,28,
28,30,28,28,28,28,28,28,28,28,30,28,
28,28,28,28,28,28,28,28,6,10,10,12,
13,6,8,11,10,10,8,11,8,6,6,6,
5,5,5,6,6,6,6,6,6,6,7,8,
15,6,12,10,13,6,7,7,7,7,7,7,
7,7,7,7,7,7,7,7,7,7,7,7,
7,7,7,7,8,7,8,13,19,13,14,6,
15,5,6,5,6,5,6,6,6,5,7,7,
6,6,6,5,6,7,6,5,5,6,7,7,
7,7,7,15,11,14,13,28,20,22,20,20,
22,22,22,23,22,23,23,23,23,23,24,23,
24,24,22,23,24,23,23,23,23,21,22,23,
22,23,23,24,22,21,20,22,22,23,23,21,
23,22,22,24,21,22,23,23,21,21,22,21,
23,22,23,23,20,22,22,22,23,22,22,23,
26,26,20,19,22,23,22,25,26,26,26,27,
27,26,24,25,19,21,26,27,27,26,27,24,
21,21,26,26,28,27,27,27,20,24,20,21,
22,21,21,23,22,22,25,25,24,24,26,23,
26,27,26,26,27,27,27,27,27,28,27,27,
27,27,27,26,30,
};
const StaticEntry = struct { name: [*:0]const u8, value: [*:0]const u8 };
const static_table = [_]StaticEntry{
    .{ .name = ":authority", .value = "" },
    .{ .name = ":method", .value = "GET" },
    .{ .name = ":method", .value = "POST" },
    .{ .name = ":path", .value = "/" },
    .{ .name = ":path", .value = "/index.html" },
    .{ .name = ":scheme", .value = "http" },
    .{ .name = ":scheme", .value = "https" },
    .{ .name = ":status", .value = "200" },
    .{ .name = ":status", .value = "204" },
    .{ .name = ":status", .value = "206" },
    .{ .name = ":status", .value = "304" },
    .{ .name = ":status", .value = "400" },
    .{ .name = ":status", .value = "404" },
    .{ .name = ":status", .value = "500" },
    .{ .name = "accept-charset", .value = "" },
    .{ .name = "accept-encoding", .value = "gzip, deflate" },
    .{ .name = "accept-language", .value = "" },
    .{ .name = "accept-ranges", .value = "" },
    .{ .name = "accept", .value = "" },
    .{ .name = "access-control-allow-origin", .value = "" },
    .{ .name = "age", .value = "" },
    .{ .name = "allow", .value = "" },
    .{ .name = "authorization", .value = "" },
    .{ .name = "cache-control", .value = "" },
    .{ .name = "content-disposition", .value = "" },
    .{ .name = "content-encoding", .value = "" },
    .{ .name = "content-language", .value = "" },
    .{ .name = "content-length", .value = "" },
    .{ .name = "content-location", .value = "" },
    .{ .name = "content-range", .value = "" },
    .{ .name = "content-type", .value = "" },
    .{ .name = "cookie", .value = "" },
    .{ .name = "date", .value = "" },
    .{ .name = "etag", .value = "" },
    .{ .name = "expect", .value = "" },
    .{ .name = "expires", .value = "" },
    .{ .name = "from", .value = "" },
    .{ .name = "host", .value = "" },
    .{ .name = "if-match", .value = "" },
    .{ .name = "if-modified-since", .value = "" },
    .{ .name = "if-none-match", .value = "" },
    .{ .name = "if-range", .value = "" },
    .{ .name = "if-unmodified-since", .value = "" },
    .{ .name = "last-modified", .value = "" },
    .{ .name = "link", .value = "" },
    .{ .name = "location", .value = "" },
    .{ .name = "max-forwards", .value = "" },
    .{ .name = "proxy-authenticate", .value = "" },
    .{ .name = "proxy-authorization", .value = "" },
    .{ .name = "range", .value = "" },
    .{ .name = "referer", .value = "" },
    .{ .name = "refresh", .value = "" },
    .{ .name = "retry-after", .value = "" },
    .{ .name = "server", .value = "" },
    .{ .name = "set-cookie", .value = "" },
    .{ .name = "strict-transport-security", .value = "" },
    .{ .name = "transfer-encoding", .value = "" },
    .{ .name = "user-agent", .value = "" },
    .{ .name = "vary", .value = "" },
    .{ .name = "via", .value = "" },
    .{ .name = "www-authenticate", .value = "" },
};
export fn if_hpack_static_entry(index: usize, name: ?*?[*:0]const u8, value: ?*?[*:0]const u8) callconv(.c) c_int {
    if (index < 1 or index > static_table.len) return abi.ERR_INVALID;
    if (name) |p| p.* = static_table[index - 1].name;
    if (value) |p| p.* = static_table[index - 1].value;
    return abi.OK;
}
fn encodeInt(w: *Writer, value: u64, prefix_bits: u8, prefix_value: u8) void {
    const max_prefix: u64 = (@as(u64, 1) << @intCast(prefix_bits)) - 1;
    if (value < max_prefix) {
        w.byte(prefix_value | @as(u8, @truncate(value)));
        return;
    }
    w.byte(prefix_value | @as(u8, @truncate(max_prefix)));
    var rest = value - max_prefix;
    while (rest >= 128) {
        w.byte(@as(u8, @truncate(rest & 0x7f)) | 0x80);
        rest >>= 7;
    }
    w.byte(@truncate(rest));
}
export fn if_hpack_encode_integer(value: u64, prefix_bits: u8, prefix_value: u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (prefix_bits == 0 or prefix_bits > 8) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    encodeInt(&w, value, prefix_bits, prefix_value);
    return w.finish(out_len);
}
fn decodeInt(data: [*]const u8, len: usize, prefix_bits: u8, value: *u64, consumed: *usize) c_int {
    if (len == 0 or prefix_bits == 0 or prefix_bits > 8) return abi.ERR_PARSE;
    const max_prefix: u64 = (@as(u64, 1) << @intCast(prefix_bits)) - 1;
    var result: u64 = data[0] & @as(u8, @truncate(max_prefix));
    if (result < max_prefix) {
        value.* = result;
        consumed.* = 1;
        return abi.OK;
    }
    var shift: u6 = 0;
    var i: usize = 1;
    while (true) {
        if (i >= len or i > 10) return abi.ERR_PARSE;
        const b = data[i];
        i += 1;
        const part: u64 = b & 0x7f;
        if (shift >= 63 and part != 0) return abi.ERR_PARSE;
        if (part > (@as(u64, 0xffffffffffffffff) >> shift)) return abi.ERR_PARSE;
        const add = part << shift;
        if (result > 0xffffffffffffffff - add) return abi.ERR_PARSE;
        result += add;
        if (b & 0x80 == 0) break;
        if (shift > 56) return abi.ERR_PARSE;
        shift += 7;
    }
    value.* = result;
    consumed.* = i;
    return abi.OK;
}
export fn if_hpack_decode_integer(data: ?[*]const u8, len: usize, prefix_bits: u8, value: ?*u64, consumed: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    var v: u64 = 0;
    var used: usize = 0;
    const rc = decodeInt(d, len, prefix_bits, &v, &used);
    if (rc != abi.OK) return rc;
    if (value) |p| p.* = v;
    setLen(consumed, used);
    return abi.OK;
}
fn huffmanEncodedLen(data: [*]const u8, len: usize) usize {
    var bits: usize = 0;
    var i: usize = 0;
    while (i < len) : (i += 1) bits += huff_lens[data[i]];
    return (bits + 7) / 8;
}
fn huffmanWrite(w: *Writer, data: [*]const u8, len: usize) void {
    var acc: u64 = 0;
    var nbits: u6 = 0;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        const code = huff_codes[data[i]];
        const clen = huff_lens[data[i]];
        acc = (acc << @intCast(clen)) | code;
        nbits += @intCast(clen);
        while (nbits >= 8) {
            nbits -= 8;
            w.byte(@truncate(acc >> @intCast(nbits)));
        }
        if (nbits == 0) {
            acc = 0;
        } else {
            acc &= (@as(u64, 1) << @intCast(nbits)) - 1;
        }
    }
    if (nbits > 0) {
        const pad: u6 = 8 - nbits;
        w.byte(@truncate((acc << @intCast(pad)) | ((@as(u64, 1) << @intCast(pad)) - 1)));
    }
}
export fn if_hpack_huffman_encode(data: ?[*]const u8, len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (len > 0 and data == null) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    if (len > 0) huffmanWrite(&w, data.?, len);
    return w.finish(out_len);
}
fn huffmanDecode(data: [*]const u8, len: usize, out: ?[*]u8, cap: usize, out_len: *usize) c_int {
    var code: u32 = 0;
    var clen: u8 = 0;
    var produced: usize = 0;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        var bit: u3 = 7;
        while (true) {
            const b: u32 = (data[i] >> bit) & 1;
            code = (code << 1) | b;
            clen += 1;
            if (clen > 30) return abi.ERR_PARSE;
            if (clen >= 5) {
                var sym: usize = 0;
                var found = false;
                while (sym < 257) : (sym += 1) {
                    if (huff_lens[sym] == clen and huff_codes[sym] == code) {
                        found = true;
                        break;
                    }
                }
                if (found) {
                    if (sym == 256) return abi.ERR_PARSE;
                    if (out) |o| {
                        if (produced < cap) o[produced] = @truncate(sym);
                    }
                    produced += 1;
                    code = 0;
                    clen = 0;
                }
            }
            if (bit == 0) break;
            bit -= 1;
        }
    }
    if (clen > 0) {
        if (clen >= 8) return abi.ERR_PARSE;
        if (code != (@as(u32, 1) << @intCast(clen)) - 1) return abi.ERR_PARSE;
    }
    out_len.* = produced;
    if (produced > cap) return abi.ERR_INVALID;
    if (out == null and produced > 0) return abi.ERR_INVALID;
    return abi.OK;
}
export fn if_hpack_huffman_decode(data: ?[*]const u8, len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (len > 0 and data == null) return abi.ERR_INVALID;
    var produced: usize = 0;
    const rc = huffmanDecode(if (data) |d| d else &[_]u8{0}, len, out, cap, &produced);
    setLen(out_len, produced);
    return rc;
}
fn stringWrite(w: *Writer, data: [*]const u8, len: usize, use_huffman: bool) void {
    if (use_huffman) {
        const encoded = huffmanEncodedLen(data, len);
        if (encoded < len) {
            encodeInt(w, encoded, 7, 0x80);
            huffmanWrite(w, data, len);
            return;
        }
    }
    encodeInt(w, len, 7, 0);
    w.bytes(data, len);
}
export fn if_hpack_string_encode(data: ?[*]const u8, len: usize, use_huffman: bool, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (len > 0 and data == null) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    stringWrite(&w, if (data) |d| d else &[_]u8{0}, len, use_huffman);
    return w.finish(out_len);
}
fn stringDecode(data: [*]const u8, len: usize, out: ?[*]u8, cap: usize, out_len: *usize, consumed: *usize) c_int {
    if (len == 0) return abi.ERR_PARSE;
    const is_huffman = data[0] & 0x80 != 0;
    var slen: u64 = 0;
    var used: usize = 0;
    const rc = decodeInt(data, len, 7, &slen, &used);
    if (rc != abi.OK) return rc;
    if (slen > len - used) return abi.ERR_PARSE;
    const n: usize = @intCast(slen);
    if (is_huffman) {
        const hrc = huffmanDecode(data + used, n, out, cap, out_len);
        consumed.* = used + n;
        return hrc;
    }
    if (out) |o| {
        const copy_len = if (n < cap) n else cap;
        if (copy_len > 0) _ = c.memcpy(o, data + used, copy_len);
    }
    out_len.* = n;
    consumed.* = used + n;
    if (n > cap) return abi.ERR_INVALID;
    if (out == null and n > 0) return abi.ERR_INVALID;
    return abi.OK;
}
export fn if_hpack_string_decode(data: ?[*]const u8, len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize, consumed: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    var produced: usize = 0;
    var used: usize = 0;
    const rc = stringDecode(d, len, out, cap, &produced, &used);
    setLen(out_len, produced);
    setLen(consumed, used);
    return rc;
}
pub const Net2Header = extern struct { name: ?[*:0]const u8, value: ?[*:0]const u8, never_index: bool };
pub const Net2OwnedHeader = extern struct { name: ?[*:0]u8, value: ?[*:0]u8 };
export fn if_net2_headers_free(headers: ?[*]Net2OwnedHeader, count: usize) callconv(.c) void {
    const h = headers orelse return;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        c.free(h[i].name);
        c.free(h[i].value);
    }
    c.free(h);
}
const DynEntry = struct { name: [*:0]u8, value: [*:0]u8, size: usize };
const Table = struct {
    entries: ?[*]DynEntry = null,
    count: usize = 0,
    cap: usize = 0,
    size: usize = 0,
    max_size: usize = 4096,
    allowed_max: usize = 4096,
};
fn tableClear(t: *Table) void {
    var i: usize = 0;
    while (i < t.count) : (i += 1) {
        c.free(t.entries.?[i].name);
        c.free(t.entries.?[i].value);
    }
    c.free(t.entries);
    t.entries = null;
    t.count = 0;
    t.cap = 0;
    t.size = 0;
}
fn tableEvict(t: *Table, incoming: usize) void {
    var evict_n: usize = 0;
    while (evict_n < t.count and t.size +| incoming > t.max_size) {
        const e = t.entries.?[evict_n];
        t.size -= @min(t.size, e.size);
        c.free(e.name);
        c.free(e.value);
        evict_n += 1;
    }
    if (evict_n > 0) {
        const remain = t.count - evict_n;
        if (remain > 0) {
            var i: usize = 0;
            while (i < remain) : (i += 1) t.entries.?[i] = t.entries.?[evict_n + i];
        }
        t.count = remain;
    }
}
const hpack_table_max_cap: usize = 262144;
fn hpackClampTableSize(size: usize) usize {
    return @min(size, hpack_table_max_cap);
}
fn tableInsert(t: *Table, name: [*]const u8, name_len: usize, value: [*]const u8, value_len: usize) c_int {
    if (name_len > 1048576 or value_len > 1048576) return abi.OK;
    const entry_size = name_len +| value_len +| 32;
    tableEvict(t, entry_size);
    if (entry_size > t.max_size) return abi.OK;
    if (t.count == t.cap) {
        if (t.cap >= 16384) return abi.ERR_OOM;
        const new_cap = if (t.cap == 0) 16 else t.cap * 2;
        const raw = c.realloc(t.entries, new_cap * @sizeOf(DynEntry)) orelse return abi.ERR_OOM;
        t.entries = @ptrCast(@alignCast(raw));
        t.cap = new_cap;
    }
    const name_copy = abi.dupeZN(name, name_len) orelse return abi.ERR_OOM;
    const value_copy = abi.dupeZN(value, value_len) orelse {
        c.free(name_copy);
        return abi.ERR_OOM;
    };
    t.entries.?[t.count] = .{ .name = name_copy, .value = value_copy, .size = entry_size };
    t.count += 1;
    t.size += entry_size;
    return abi.OK;
}
fn tableClone(t: *const Table, out: *Table) c_int {
    out.* = .{ .entries = null, .count = 0, .cap = 0, .size = t.size, .max_size = t.max_size, .allowed_max = t.allowed_max };
    if (t.count == 0) return abi.OK;
    const raw = c.malloc(t.count * @sizeOf(DynEntry)) orelse return abi.ERR_OOM;
    out.entries = @ptrCast(@alignCast(raw));
    out.cap = t.count;
    var i: usize = 0;
    while (i < t.count) : (i += 1) {
        const name_copy = abi.dupeZ(t.entries.?[i].name) orelse {
            out.count = i;
            tableClear(out);
            return abi.ERR_OOM;
        };
        const value_copy = abi.dupeZ(t.entries.?[i].value) orelse {
            c.free(name_copy);
            out.count = i;
            tableClear(out);
            return abi.ERR_OOM;
        };
        out.entries.?[i] = .{ .name = name_copy, .value = value_copy, .size = t.entries.?[i].size };
    }
    out.count = t.count;
    return abi.OK;
}
fn tableLookup(t: *const Table, index: u64, name: *[*:0]const u8, value: *[*:0]const u8) bool {
    if (index == 0) return false;
    if (index <= static_table.len) {
        name.* = static_table[@intCast(index - 1)].name;
        value.* = static_table[@intCast(index - 1)].value;
        return true;
    }
    const dyn_index = index - static_table.len - 1;
    if (dyn_index >= t.count) return false;
    const phys = t.count - 1 - @as(usize, @intCast(dyn_index));
    name.* = t.entries.?[phys].name;
    value.* = t.entries.?[phys].value;
    return true;
}
fn findExact(t: *const Table, name: [*:0]const u8, value: [*:0]const u8) u64 {
    var i: usize = 0;
    while (i < static_table.len) : (i += 1) {
        if (c.strcmp(static_table[i].name, name) == 0 and c.strcmp(static_table[i].value, value) == 0) return i + 1;
    }
    i = t.count;
    while (i > 0) {
        i -= 1;
        if (c.strcmp(t.entries.?[i].name, name) == 0 and c.strcmp(t.entries.?[i].value, value) == 0) return static_table.len + 1 + (t.count - 1 - i);
    }
    return 0;
}
fn findName(t: *const Table, name: [*:0]const u8) u64 {
    var i: usize = 0;
    while (i < static_table.len) : (i += 1) {
        if (c.strcmp(static_table[i].name, name) == 0) return i + 1;
    }
    i = t.count;
    while (i > 0) {
        i -= 1;
        if (c.strcmp(t.entries.?[i].name, name) == 0) return static_table.len + 1 + (t.count - 1 - i);
    }
    return 0;
}
const Encoder = struct { table: Table };
const Decoder = struct { table: Table };
export fn if_hpack_encoder_new(max_table_size: usize) callconv(.c) ?*Encoder {
    const e = abi.create(Encoder) orelse return null;
    e.table = .{ .max_size = hpackClampTableSize(max_table_size), .allowed_max = hpackClampTableSize(max_table_size) };
    return e;
}
export fn if_hpack_encoder_destroy(e: ?*Encoder) callconv(.c) void {
    const enc = e orelse return;
    tableClear(&enc.table);
    c.free(enc);
}
export fn if_hpack_decoder_new(max_table_size: usize) callconv(.c) ?*Decoder {
    const d = abi.create(Decoder) orelse return null;
    d.table = .{ .max_size = hpackClampTableSize(max_table_size), .allowed_max = hpackClampTableSize(max_table_size) };
    return d;
}
export fn if_hpack_decoder_destroy(d: ?*Decoder) callconv(.c) void {
    const dec = d orelse return;
    tableClear(&dec.table);
    c.free(dec);
}
export fn if_hpack_encoder_set_table_size(e: ?*Encoder, size: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const enc = e orelse return abi.ERR_INVALID;
    const clamped = hpackClampTableSize(size);
    var w = Writer{ .out = out, .cap = cap };
    encodeInt(&w, clamped, 5, 0x20);
    const rc = w.finish(out_len);
    if (rc != abi.OK) return rc;
    enc.table.max_size = clamped;
    tableEvict(&enc.table, 0);
    return abi.OK;
}
export fn if_hpack_decoder_set_max_table_size(d: ?*Decoder, size: usize) callconv(.c) c_int {
    const dec = d orelse return abi.ERR_INVALID;
    dec.table.allowed_max = hpackClampTableSize(size);
    if (dec.table.max_size > dec.table.allowed_max) {
        dec.table.max_size = dec.table.allowed_max;
        tableEvict(&dec.table, 0);
    }
    return abi.OK;
}
export fn if_hpack_encoder_dynamic_count(e: ?*const Encoder) callconv(.c) usize {
    const enc = e orelse return 0;
    return enc.table.count;
}
export fn if_hpack_decoder_dynamic_count(d: ?*const Decoder) callconv(.c) usize {
    const dec = d orelse return 0;
    return dec.table.count;
}
export fn if_hpack_encoder_dynamic_size(e: ?*const Encoder) callconv(.c) usize {
    const enc = e orelse return 0;
    return enc.table.size;
}
export fn if_hpack_decoder_dynamic_size(d: ?*const Decoder) callconv(.c) usize {
    const dec = d orelse return 0;
    return dec.table.size;
}
fn validField(name: [*:0]const u8, value: [*:0]const u8) bool {
    const nlen = c.strlen(name);
    if (nlen == 0) return false;
    var i: usize = 0;
    while (i < nlen) : (i += 1) {
        const ch = name[i];
        if (ch >= 'A' and ch <= 'Z') return false;
        if (i == 0 and ch == ':') continue;
        const token_ok = (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') or ch == '!' or ch == '#' or ch == '$' or ch == '%' or ch == '&' or ch == 39 or ch == '*' or ch == '+' or ch == '-' or ch == '.' or ch == '^' or ch == '_' or ch == '`' or ch == '|' or ch == '~';
        if (!token_ok) return false;
    }
    if (nlen == 1 and name[0] == ':') return false;
    const vlen = c.strlen(value);
    i = 0;
    while (i < vlen) : (i += 1) {
        const ch = value[i];
        if ((ch < 0x20 and ch != '\t') or ch == 0x7f) return false;
    }
    return true;
}
export fn if_hpack_encode(e: ?*Encoder, headers: ?[*]const Net2Header, count: usize, use_huffman: bool, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const enc = e orelse return abi.ERR_INVALID;
    if (count > 0 and headers == null) return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const name = headers.?[i].name orelse return abi.ERR_INVALID;
        const value = headers.?[i].value orelse return abi.ERR_INVALID;
        if (!validField(name, value)) return abi.ERR_INVALID;
    }
    var backup: Table = .{};
    const clone_rc = tableClone(&enc.table, &backup);
    if (clone_rc != abi.OK) return clone_rc;
    var w = Writer{ .out = out, .cap = cap };
    i = 0;
    while (i < count) : (i += 1) {
        const name = headers.?[i].name.?;
        const value = headers.?[i].value.?;
        const name_len = c.strlen(name);
        const value_len = c.strlen(value);
        if (!headers.?[i].never_index) {
            const exact = findExact(&enc.table, name, value);
            if (exact != 0) {
                encodeInt(&w, exact, 7, 0x80);
                continue;
            }
        }
        const name_index = findName(&enc.table, name);
        if (headers.?[i].never_index) {
            encodeInt(&w, name_index, 4, 0x10);
            if (name_index == 0) stringWrite(&w, name, name_len, use_huffman);
            stringWrite(&w, value, value_len, use_huffman);
        } else {
            encodeInt(&w, name_index, 6, 0x40);
            if (name_index == 0) stringWrite(&w, name, name_len, use_huffman);
            stringWrite(&w, value, value_len, use_huffman);
            const rc = tableInsert(&enc.table, name, name_len, value, value_len);
            if (rc != abi.OK) {
                tableClear(&enc.table);
                enc.table = backup;
                return rc;
            }
        }
    }
    const finish_rc = w.finish(out_len);
    if (finish_rc != abi.OK) {
        tableClear(&enc.table);
        enc.table = backup;
        return finish_rc;
    }
    tableClear(&backup);
    return abi.OK;
}
fn decodeStringOwned(data: [*]const u8, len: usize, consumed: *usize) ?[*:0]u8 {
    var produced: usize = 0;
    var used: usize = 0;
    var probe_rc = stringDecode(data, len, null, 0, &produced, &used);
    if (produced > 1048576) return null;
    if (probe_rc != abi.OK and probe_rc != abi.ERR_INVALID) return null;
    const buf = abi.allocBytes(produced + 1) orelse return null;
    var produced2: usize = 0;
    var used2: usize = 0;
    probe_rc = stringDecode(data, len, buf, produced, &produced2, &used2);
    if (probe_rc != abi.OK) {
        c.free(buf);
        return null;
    }
    buf[produced] = 0;
    consumed.* = used2;
    return @ptrCast(buf);
}
fn hpackDecodeInner(d: ?*Decoder, data: ?[*]const u8, len: usize, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize) c_int {
    const dec = d orelse return abi.ERR_INVALID;
    const bytes = data orelse return abi.ERR_INVALID;
    const out_ptr = out_headers orelse return abi.ERR_INVALID;
    out_ptr.* = null;
    setLen(out_count, 0);
    var headers: ?[*]Net2OwnedHeader = null;
    var count: usize = 0;
    var cap: usize = 0;
    var off: usize = 0;
    var seen_field = false;
    var field_bytes: usize = 0;
    while (off < len) {
        const first = bytes[off];
        var name_owned: ?[*:0]u8 = null;
        var value_owned: ?[*:0]u8 = null;
        var insert = false;
        if (first & 0xe0 == 0x20) {
            if (seen_field) {
                if_net2_headers_free(headers, count);
                return abi.ERR_PARSE;
            }
            var new_size: u64 = 0;
            var used: usize = 0;
            if (decodeInt(bytes + off, len - off, 5, &new_size, &used) != abi.OK) {
                if_net2_headers_free(headers, count);
                return abi.ERR_PARSE;
            }
            if (new_size > dec.table.allowed_max) {
                if_net2_headers_free(headers, count);
                return abi.ERR_PARSE;
            }
            dec.table.max_size = @intCast(new_size);
            tableEvict(&dec.table, 0);
            off += used;
            continue;
        }
        seen_field = true;
        if (first & 0x80 != 0) {
            var index: u64 = 0;
            var used: usize = 0;
            if (decodeInt(bytes + off, len - off, 7, &index, &used) != abi.OK or index == 0) {
                if_net2_headers_free(headers, count);
                return abi.ERR_PARSE;
            }
            var name: [*:0]const u8 = "";
            var value: [*:0]const u8 = "";
            if (!tableLookup(&dec.table, index, &name, &value)) {
                if_net2_headers_free(headers, count);
                return abi.ERR_PARSE;
            }
            name_owned = abi.dupeZ(name);
            value_owned = abi.dupeZ(value);
            off += used;
        } else {
            const incremental = first & 0xc0 == 0x40;
            const prefix_bits: u8 = if (incremental) 6 else 4;
            var name_index: u64 = 0;
            var used: usize = 0;
            if (decodeInt(bytes + off, len - off, prefix_bits, &name_index, &used) != abi.OK) {
                if_net2_headers_free(headers, count);
                return abi.ERR_PARSE;
            }
            off += used;
            if (name_index == 0) {
                var name_used: usize = 0;
                name_owned = decodeStringOwned(bytes + off, len - off, &name_used);
                if (name_owned == null) {
                    if_net2_headers_free(headers, count);
                    return abi.ERR_PARSE;
                }
                off += name_used;
            } else {
                var name: [*:0]const u8 = "";
                var ignored: [*:0]const u8 = "";
                if (!tableLookup(&dec.table, name_index, &name, &ignored)) {
                    if_net2_headers_free(headers, count);
                    return abi.ERR_PARSE;
                }
                name_owned = abi.dupeZ(name);
            }
            var value_used: usize = 0;
            value_owned = decodeStringOwned(bytes + off, len - off, &value_used);
            if (value_owned == null) {
                c.free(name_owned);
                if_net2_headers_free(headers, count);
                return abi.ERR_PARSE;
            }
            off += value_used;
            insert = incremental;
        }
        if (name_owned == null or value_owned == null) {
            c.free(name_owned);
            c.free(value_owned);
            if_net2_headers_free(headers, count);
            return abi.ERR_OOM;
        }
        if (!validField(name_owned.?, value_owned.?)) {
            c.free(name_owned);
            c.free(value_owned);
            if_net2_headers_free(headers, count);
            return abi.ERR_PARSE;
        }
        field_bytes += c.strlen(name_owned.?) + c.strlen(value_owned.?) + 32;
        if (count >= 1024 or field_bytes > 1048576) {
            c.free(name_owned);
            c.free(value_owned);
            if_net2_headers_free(headers, count);
            return abi.ERR_PARSE;
        }
        if (count == cap) {
            const new_cap = if (cap == 0) 16 else cap * 2;
            const raw = c.realloc(headers, new_cap * @sizeOf(Net2OwnedHeader)) orelse {
                c.free(name_owned);
                c.free(value_owned);
                if_net2_headers_free(headers, count);
                return abi.ERR_OOM;
            };
            headers = @ptrCast(@alignCast(raw));
            cap = new_cap;
        }
        headers.?[count] = .{ .name = name_owned, .value = value_owned };
        count += 1;
        if (insert) {
            const rc = tableInsert(&dec.table, name_owned.?, c.strlen(name_owned.?), value_owned.?, c.strlen(value_owned.?));
            if (rc != abi.OK) {
                if_net2_headers_free(headers, count);
                return rc;
            }
        }
    }
    out_ptr.* = headers;
    setLen(out_count, count);
    return abi.OK;
}
export fn if_hpack_decode(d: ?*Decoder, data: ?[*]const u8, len: usize, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize) callconv(.c) c_int {
    const dec = d orelse return abi.ERR_INVALID;
    var backup: Table = .{};
    if (tableClone(&dec.table, &backup) != abi.OK) return abi.ERR_OOM;
    const rc = hpackDecodeInner(d, data, len, out_headers, out_count);
    if (rc != abi.OK) {
        tableClear(&dec.table);
        dec.table = backup;
    } else {
        tableClear(&backup);
    }
    return rc;
}
pub const H2Stream = extern struct { id: u32, state: c_int, send_window: i64, recv_window: i64, dependency: u32, weight: u8, exclusive: bool };
pub const H2Flow = extern struct { send_window: i64, recv_window: i64, initial_send_window: i64, initial_recv_window: i64 };
export fn if_h2_flow_init(flow: ?*H2Flow, initial_window: i64) callconv(.c) void {
    const f = flow orelse return;
    const w = if (initial_window < 0) 65535 else @min(initial_window, 0x7fffffff);
    f.send_window = w;
    f.recv_window = w;
    f.initial_send_window = w;
    f.initial_recv_window = w;
}
export fn if_h2_stream_init(stream: ?*H2Stream, id: u32, flow: ?*const H2Flow) callconv(.c) void {
    const s = stream orelse return;
    s.id = id;
    s.state = 0;
    s.send_window = if (flow) |f| f.initial_send_window else 65535;
    s.recv_window = if (flow) |f| f.initial_recv_window else 65535;
    s.dependency = 0;
    s.weight = 15;
    s.exclusive = false;
}
export fn if_h2_stream_send_headers(stream: ?*H2Stream, end_stream: bool) callconv(.c) c_int {
    const s = stream orelse return abi.ERR_INVALID;
    switch (s.state) {
        0 => s.state = if (end_stream) 4 else 3,
        1 => s.state = 5,
        3 => {
            if (end_stream) s.state = 4;
        },
        5 => {
            if (end_stream) s.state = 6;
        },
        else => return abi.ERR_INVALID,
    }
    return abi.OK;
}
export fn if_h2_stream_recv_headers(stream: ?*H2Stream, end_stream: bool) callconv(.c) c_int {
    const s = stream orelse return abi.ERR_INVALID;
    switch (s.state) {
        0 => s.state = if (end_stream) 5 else 3,
        2 => s.state = 4,
        3 => {
            if (end_stream) s.state = 5;
        },
        4 => {
            if (end_stream) s.state = 6;
        },
        else => return abi.ERR_INVALID,
    }
    return abi.OK;
}
export fn if_h2_stream_send_data(stream: ?*H2Stream, flow: ?*H2Flow, len: usize, end_stream: bool) callconv(.c) c_int {
    const s = stream orelse return abi.ERR_INVALID;
    const f = flow orelse return abi.ERR_INVALID;
    if (s.state != 3 and s.state != 5) return abi.ERR_INVALID;
    if (len > 0x7fffffff) return abi.ERR_INVALID;
    const amount: i64 = @intCast(len);
    if (amount > s.send_window or amount > f.send_window) return abi.ERR_INVALID;
    s.send_window -= amount;
    f.send_window -= amount;
    if (end_stream) s.state = if (s.state == 3) 4 else 6;
    return abi.OK;
}
export fn if_h2_stream_recv_data(stream: ?*H2Stream, flow: ?*H2Flow, len: usize, end_stream: bool) callconv(.c) c_int {
    const s = stream orelse return abi.ERR_INVALID;
    const f = flow orelse return abi.ERR_INVALID;
    if (s.state != 3 and s.state != 4) return abi.ERR_INVALID;
    if (len > 0x7fffffff) return abi.ERR_INVALID;
    const amount: i64 = @intCast(len);
    if (amount > s.recv_window or amount > f.recv_window) return abi.ERR_INVALID;
    s.recv_window -= amount;
    f.recv_window -= amount;
    if (end_stream) s.state = if (s.state == 3) 5 else 6;
    return abi.OK;
}
export fn if_h2_stream_send_rst(stream: ?*H2Stream) callconv(.c) c_int {
    const s = stream orelse return abi.ERR_INVALID;
    if (s.state == 0 or s.state == 6) return abi.ERR_INVALID;
    s.state = 6;
    return abi.OK;
}
export fn if_h2_stream_recv_rst(stream: ?*H2Stream) callconv(.c) c_int {
    const s = stream orelse return abi.ERR_INVALID;
    if (s.state == 0 or s.state == 6) return abi.ERR_INVALID;
    s.state = 6;
    return abi.OK;
}
export fn if_h2_stream_window_update(stream: ?*H2Stream, increment: u32) callconv(.c) c_int {
    const s = stream orelse return abi.ERR_INVALID;
    if (increment == 0 or increment > 0x7fffffff) return abi.ERR_INVALID;
    if (s.state == 0 or s.state == 6) return abi.ERR_INVALID;
    if (s.send_window > 0x7fffffff - @as(i64, increment)) return abi.ERR_INVALID;
    s.send_window += increment;
    return abi.OK;
}
export fn if_h2_flow_window_update(flow: ?*H2Flow, increment: u32) callconv(.c) c_int {
    const f = flow orelse return abi.ERR_INVALID;
    if (increment == 0 or increment > 0x7fffffff) return abi.ERR_INVALID;
    if (f.send_window > 0x7fffffff - @as(i64, increment)) return abi.ERR_INVALID;
    f.send_window += increment;
    return abi.OK;
}
export fn if_h2_flow_set_initial_send_window(flow: ?*H2Flow, streams: ?[*]H2Stream, count: usize, new_initial: i64) callconv(.c) c_int {
    const f = flow orelse return abi.ERR_INVALID;
    if (new_initial < 0 or new_initial > 0x7fffffff) return abi.ERR_INVALID;
    if (f.initial_send_window < 0 or f.initial_send_window > 0x7fffffff) return abi.ERR_INVALID;
    if (count > 0 and streams == null) return abi.ERR_INVALID;
    const delta = new_initial - f.initial_send_window;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        if (streams.?[i].state != 0 and streams.?[i].state != 6 and streams.?[i].send_window > 0x7fffffff - delta) return abi.ERR_INVALID;
    }
    i = 0;
    while (i < count) : (i += 1) {
        if (streams.?[i].state != 0 and streams.?[i].state != 6) streams.?[i].send_window += delta;
    }
    f.initial_send_window = new_initial;
    return abi.OK;
}

fn appendRaw(ptr: *?[*]u8, len: *usize, cap: *usize, data: [*]const u8, n: usize, max: usize) bool {
    if (n > max or len.* > max - n) return false;
    if (len.* + n > cap.*) {
        var new_cap: usize = if (cap.* == 0) 4096 else cap.*;
        while (new_cap < len.* + n) {
            if (new_cap > max / 2) {
                new_cap = max;
                break;
            }
            new_cap *= 2;
        }
        const raw = c.realloc(ptr.*, new_cap) orelse return false;
        ptr.* = @ptrCast(raw);
        cap.* = new_cap;
    }
    if (n > 0) _ = c.memcpy(ptr.*.? + len.*, data, n);
    len.* += n;
    return true;
}
pub const HeaderBlockState = struct {
    active: bool = false,
    stream_id: u32 = 0,
    kind: u8 = 0,
    end_stream: bool = false,
    promised_id: u32 = 0,
    buf: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    max: usize = 262144,
    fn reset(self: *HeaderBlockState) void {
        self.active = false;
        self.stream_id = 0;
        self.kind = 0;
        self.end_stream = false;
        self.promised_id = 0;
        self.len = 0;
    }
    fn deinit(self: *HeaderBlockState) void {
        c.free(self.buf);
        self.buf = null;
        self.cap = 0;
        self.reset();
    }
};
fn headerBlockFeed(state: *HeaderBlockState, frame_type: u8, flags: u8, stream_id: u32, payload: [*]const u8, payload_len: usize) c_int {
    if (state.active) {
        if (frame_type != 9 or stream_id != state.stream_id) return abi.ERR_PARSE;
        if (!appendRaw(&state.buf, &state.len, &state.cap, payload, payload_len, state.max)) return abi.ERR_PARSE;
        if (flags & 0x4 == 0) return 0;
        state.active = false;
        return 1;
    }
    if (frame_type == 9) return abi.ERR_PARSE;
    if (frame_type != 1 and frame_type != 5) return abi.ERR_INVALID;
    if (stream_id == 0 or stream_id % 2 == 0) return abi.ERR_PARSE;
    var fragment: ?[*]const u8 = null;
    var fragment_len: usize = 0;
    state.stream_id = stream_id;
    state.kind = frame_type;
    state.end_stream = flags & 0x1 != 0;
    state.promised_id = 0;
    state.len = 0;
    if (frame_type == 1) {
        if (if_h2_headers_block(payload, payload_len, flags, &fragment, &fragment_len, null, null, null) != abi.OK) {
            state.reset();
            return abi.ERR_PARSE;
        }
    } else {
        var off: usize = 0;
        var pad: usize = 0;
        if (flags & 0x8 != 0) {
            if (payload_len < 1) {
                state.reset();
                return abi.ERR_PARSE;
            }
            pad = payload[0];
            off = 1;
        }
        if (payload_len < off + 4 + pad) {
            state.reset();
            return abi.ERR_PARSE;
        }
        state.promised_id = readU32(payload + off) & 0x7fffffff;
        if (state.promised_id == 0 or state.promised_id % 2 != 0) {
            state.reset();
            return abi.ERR_PARSE;
        }
        fragment = payload + off + 4;
        fragment_len = payload_len - off - 4 - pad;
        state.end_stream = false;
    }
    if (!appendRaw(&state.buf, &state.len, &state.cap, fragment.?, fragment_len, state.max)) {
        state.reset();
        return abi.ERR_PARSE;
    }
    if (flags & 0x4 == 0) {
        state.active = true;
        return 0;
    }
    return 1;
}
export fn if_h2_header_block_new(max_block: usize) callconv(.c) ?*HeaderBlockState {
    const state = abi.create(HeaderBlockState) orelse return null;
    state.* = .{};
    state.max = if (max_block == 0) 262144 else @min(max_block, 16777216);
    return state;
}
export fn if_h2_header_block_destroy(state: ?*HeaderBlockState) callconv(.c) void {
    const s = state orelse return;
    s.deinit();
    c.free(s);
}
export fn if_h2_header_block_feed(state: ?*HeaderBlockState, frame_type: u8, flags: u8, stream_id: u32, payload: ?[*]const u8, payload_len: usize, out_block: ?*?[*]const u8, out_len: ?*usize, out_stream_id: ?*u32, out_end_stream: ?*bool, out_promised_id: ?*u32) callconv(.c) c_int {
    const s = state orelse return abi.ERR_INVALID;
    const p: [*]const u8 = if (payload_len == 0) @ptrCast(&[_]u8{0}) else (payload orelse return abi.ERR_INVALID);
    const rc = headerBlockFeed(s, frame_type, flags, stream_id, p, payload_len);
    if (rc == 1) {
        if (out_block) |o| o.* = s.buf;
        setLen(out_len, s.len);
        if (out_stream_id) |o| o.* = s.stream_id;
        if (out_end_stream) |o| o.* = s.end_stream;
        if (out_promised_id) |o| o.* = s.promised_id;
    }
    return rc;
}
pub const ClientStream = struct {
    id: u32 = 0,
    status: c_int = 0,
    headers: ?[*]Net2OwnedHeader = null,
    header_len: usize = 0,
    body: ?[*]u8 = null,
    body_len: usize = 0,
    body_cap: usize = 0,
    ended: bool = false,
    reset_error: i64 = -1,
    headers_received: bool = false,
    send_window: i64 = 65535,
    recv_window: i64 = 1048576,
    pending: ?[*]u8 = null,
    discard_body: bool = false,
    pending_len: usize = 0,
    pending_pos: usize = 0,
    pending_end_stream: bool = false,
    pending_window: u64 = 0,
    on_headers: ?*const fn (?*anyopaque, u32, c_int, ?[*]const Net2OwnedHeader, usize) callconv(.c) c_int = null,
    on_data: ?*const fn (?*anyopaque, u32, [*]const u8, usize) callconv(.c) c_int = null,
    cb_ctx: ?*anyopaque = null,
    cb_error: c_int = 0,
    manual_window: bool = false,
    fn clear(self: *ClientStream) void {
        if (self.headers) |h| if_net2_headers_free(h, self.header_len);
        c.free(self.body);
        c.free(self.pending);
        self.* = .{};
    }
};
pub const Client = struct {
    encoder: ?*Encoder = null,
    decoder: ?*Decoder = null,
    in_buf: ?[*]u8 = null,
    in_len: usize = 0,
    in_cap: usize = 0,
    out_buf: ?[*]u8 = null,
    out_len: usize = 0,
    out_cap: usize = 0,
    next_id: u32 = 1,
    peer_initial_window: i64 = 65535,
    peer_max_frame: usize = 16384,
    peer_max_concurrent: u32 = 0xffffffff,
    conn_send_window: i64 = 65535,
    conn_recv_window: i64 = 1048576,
    streams: [64]ClientStream = @splat(.{}),
    block: HeaderBlockState = .{},
    pending_table_update: [16]u8 = @splat(0),
    pending_table_update_len: usize = 0,
    goaway_received: bool = false,
    goaway_last_stream: u32 = 0,
    goaway_error: u32 = 0,
    settings_received: bool = false,
    max_body: usize = 67108864,
    started: bool = false,
    on_headers: ?*const fn (?*anyopaque, u32, c_int, ?[*]const Net2OwnedHeader, usize) callconv(.c) c_int = null,
    on_data: ?*const fn (?*anyopaque, u32, [*]const u8, usize) callconv(.c) c_int = null,
    cb_ctx: ?*anyopaque = null,
    cb_error: c_int = 0,
    ref_count: u32 = 1,
    io_lock: u32 = 0,
    feed_broken: bool = false,
    flush_cursor: usize = 0,
    pending_conn_window: u64 = 0,
    pending_settings_ack: bool = false,
    pending_pongs: [8][8]u8 = @splat(@splat(0)),
    pending_pong_head: usize = 0,
    pending_pong_count: usize = 0,
    buffered_body_total: usize = 0,
    pending_body_total: usize = 0,
    pending_rst_ids: [16]u32 = @splat(0),
    pending_rst_head: usize = 0,
    pending_rst_count: usize = 0,
    pending_rst_dropped: u64 = 0,
    pending_pong_dropped: u64 = 0,
};
pub fn clientCreate(max_body: usize) ?*Client {
    const client = abi.create(Client) orelse return null;
    client.* = .{};
    client.encoder = if_hpack_encoder_new(4096);
    client.decoder = if_hpack_decoder_new(4096);
    if (client.encoder == null or client.decoder == null) {
        clientDestroy(client);
        return null;
    }
    client.max_body = if (max_body == 0) 67108864 else max_body;
    client.block.max = 262144;
    return client;
}
pub fn clientRetain(client: *Client) *Client {
    _ = @atomicRmw(u32, &client.ref_count, .Add, 1, .acq_rel);
    return client;
}
pub fn clientRelease(client: ?*Client) void {
    clientDestroy(client);
}
fn clientNoteStreamBodyFreed(client: *Client, stream: *ClientStream) void {
    if (stream.body != null) {
        client.buffered_body_total -= @min(client.buffered_body_total, stream.body_len);
    }
    if (stream.pending_len > stream.pending_pos) {
        client.pending_body_total -= @min(client.pending_body_total, stream.pending_len - stream.pending_pos);
    }
}
fn clientDropPending(client: *Client, stream: *ClientStream) void {
    if (stream.pending_len > stream.pending_pos) {
        client.pending_body_total -= @min(client.pending_body_total, stream.pending_len - stream.pending_pos);
    }
    c.free(stream.pending);
    stream.pending = null;
    stream.pending_len = 0;
    stream.pending_pos = 0;
    stream.pending_end_stream = false;
}
pub fn clientCancelStream(client: *Client, id: u32) void {
    const stream = clientFindStream(client, id) orelse return;
    if (stream.ended and stream.reset_error >= 0) {
        clientDropPending(client, stream);
        return;
    }
    var rst: [16]u8 = undefined;
    var rst_len: usize = 0;
    var rst_queued = false;
    if (if_h2_rst_stream_encode(id, 8, &rst, rst.len, &rst_len) == abi.OK) {
        rst_queued = appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &rst, rst_len, 16777216);
    }
    if (!rst_queued) {
        var already_pending = false;
        for (0..client.pending_rst_count) |pi| {
            if (client.pending_rst_ids[(client.pending_rst_head + pi) % client.pending_rst_ids.len] == id) already_pending = true;
        }
        if (already_pending) {
        } else if (client.pending_rst_count < client.pending_rst_ids.len) {
            client.pending_rst_ids[(client.pending_rst_head + client.pending_rst_count) % client.pending_rst_ids.len] = id;
            client.pending_rst_count += 1;
        } else {
            client.pending_rst_dropped += 1;
        }
    }
    stream.ended = true;
    stream.reset_error = 8;
    stream.discard_body = true;
    clientDropPending(client, stream);
}
pub fn clientLock(client: *Client) void {
    while (@atomicRmw(u32, &client.io_lock, .Xchg, 1, .acquire) != 0) {
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 100000 };
        _ = nanosleep(&ts, null);
    }
}
pub fn clientUnlock(client: *Client) void {
    @atomicStore(u32, &client.io_lock, 0, .release);
}
pub fn clientAggregateCheck(client: *Client, buffered_out: ?*usize, pending_out: ?*usize) bool {
    var buffered: usize = 0;
    var pending: usize = 0;
    for (0..64) |i| {
        const stream = &client.streams[i];
        if (stream.body != null) buffered += stream.body_len;
        if (stream.pending_len > stream.pending_pos) pending += stream.pending_len - stream.pending_pos;
    }
    if (buffered_out) |o| o.* = buffered;
    if (pending_out) |o| o.* = pending;
    return buffered == client.buffered_body_total and pending == client.pending_body_total;
}
pub fn clientActiveStreams(client: *Client) u32 {
    var active: u32 = 0;
    for (0..64) |i| {
        if (client.streams[i].id != 0 and !client.streams[i].ended) active += 1;
    }
    return active;
}
pub fn clientFailAllStreams(client: *Client, code: i64) void {
    for (0..64) |i| {
        const stream = &client.streams[i];
        if (stream.id == 0) continue;
        if (!stream.ended) {
            stream.ended = true;
            stream.reset_error = code;
            stream.discard_body = true;
        }
        clientDropPending(client, stream);
    }
}
pub const DetachedStream = struct {
    status: c_int = 0,
    headers: ?[*]Net2OwnedHeader = null,
    header_len: usize = 0,
    body: ?[*]u8 = null,
    body_len: usize = 0,
    reset_error: i64 = -1,
};
pub fn clientDetachStream(client: *Client, id: u32) ?DetachedStream {
    for (0..64) |i| {
        const stream = &client.streams[i];
        if (stream.id != id or !stream.ended) continue;
        const out = DetachedStream{
            .status = stream.status,
            .headers = stream.headers,
            .header_len = stream.header_len,
            .body = stream.body,
            .body_len = if (stream.body != null) stream.body_len else 0,
            .reset_error = stream.reset_error,
        };
        stream.headers = null;
        stream.header_len = 0;
        if (stream.body != null) {
            client.buffered_body_total -= @min(client.buffered_body_total, stream.body_len);
        }
        if (stream.pending_len > stream.pending_pos) {
            client.pending_body_total -= @min(client.pending_body_total, stream.pending_len - stream.pending_pos);
        }
        stream.body = null;
        stream.body_len = 0;
        stream.body_cap = 0;
        stream.clear();
        return out;
    }
    return null;
}
pub fn clientStreamWindowUpdate(client: *Client, id: u32, increment: usize) void {
    if (increment == 0) return;
    const stream = clientFindStream(client, id) orelse return;
    if (stream.ended) return;
    var update: [16]u8 = undefined;
    var update_len: usize = 0;
    const inc: u32 = @intCast(@min(increment, 0x7fffffff));
    if (if_h2_window_update_encode(id, inc, &update, update.len, &update_len) == abi.OK) {
        if (appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &update, update_len, 16777216)) {
            stream.recv_window += inc;
        } else {
            stream.pending_window = clientPendingWindowAdd(stream.pending_window, inc);
        }
    }
}
pub fn clientReleaseStream(client: *Client, id: u32) void {
    for (0..64) |i| {
        if (client.streams[i].id == id and client.streams[i].ended) {
            clientNoteStreamBodyFreed(client, &client.streams[i]);
            client.streams[i].clear();
        }
    }
}
pub fn clientDestroy(client: ?*Client) void {
    const cl = client orelse return;
    if (@atomicRmw(u32, &cl.ref_count, .Sub, 1, .acq_rel) != 1) return;
    for (0..64) |i| cl.streams[i].clear();
    cl.block.deinit();
    if (cl.encoder) |e| if_hpack_encoder_destroy(e);
    if (cl.decoder) |d| if_hpack_decoder_destroy(d);
    c.free(cl.in_buf);
    c.free(cl.out_buf);
    c.free(cl);
}
fn clientQueueFrame(client: *Client, frame_type: u8, flags: u8, stream_id: u32, payload: [*]const u8, payload_len: usize) bool {
    var header: [9]u8 = undefined;
    var header_len: usize = 0;
    if (if_h2_frame_encode(frame_type, flags, stream_id, payload, 0, &header, 9, &header_len) != abi.OK) return false;
    header[0] = @truncate(payload_len >> 16);
    header[1] = @truncate(payload_len >> 8);
    header[2] = @truncate(payload_len);
    if (payload_len > 16777216 - 9 or client.out_len > 16777216 - 9 - payload_len) return false;
    const saved_len = client.out_len;
    if (!appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &header, 9, 16777216)) return false;
    if (payload_len > 0 and !appendRaw(&client.out_buf, &client.out_len, &client.out_cap, payload, payload_len, 16777216)) {
        client.out_len = saved_len;
        return false;
    }
    return true;
}
pub fn clientStart(client: *Client) bool {
    if (client.started) return true;
    const saved_len = client.out_len;
    const fail = struct {
        fn run(cl: *Client, saved: usize) bool {
            cl.out_len = saved;
            return false;
        }
    }.run;
    if (!appendRaw(&client.out_buf, &client.out_len, &client.out_cap, preface.ptr, preface.len, 16777216)) return fail(client, saved_len);
    const ids = [7]u16{ 1, 2, 3, 4, 5, 6, 9 };
    const values = [7]u32{ 4096, 0, 100, 1048576, 16384, 262144, 1 };
    var settings: [64]u8 = undefined;
    var settings_len: usize = 0;
    if (if_h2_settings_encode(&ids, &values, 7, false, &settings, settings.len, &settings_len) != abi.OK) return fail(client, saved_len);
    if (!appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &settings, settings_len, 16777216)) return fail(client, saved_len);
    var update: [16]u8 = undefined;
    var update_len: usize = 0;
    if (if_h2_window_update_encode(0, 1048576 - 65535, &update, update.len, &update_len) != abi.OK) return fail(client, saved_len);
    if (!appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &update, update_len, 16777216)) return fail(client, saved_len);
    client.started = true;
    return true;
}
pub fn clientOutput(client: *Client, out_data: *?[*]const u8, out_len: *usize) void {
    out_data.* = client.out_buf;
    out_len.* = client.out_len;
}
pub fn clientDetachOutput(client: *Client, out_data: *?[*]u8, out_len: *usize, out_cap: *usize) void {
    out_data.* = client.out_buf;
    out_len.* = client.out_len;
    out_cap.* = client.out_cap;
    client.out_buf = null;
    client.out_len = 0;
    client.out_cap = 0;
}
pub fn clientRestoreOutputBuffer(client: *Client, buf: ?[*]u8, cap: usize) void {
    if (buf == null) return;
    if (client.out_buf == null and cap <= 1048576) {
        client.out_buf = buf;
        client.out_len = 0;
        client.out_cap = cap;
    } else {
        c.free(buf);
    }
}
pub fn clientClearOutput(client: *Client) void {
    client.out_len = 0;
    if (client.out_cap > 1048576) {
        c.free(client.out_buf);
        client.out_buf = null;
        client.out_cap = 0;
    }
}
fn clientFindStream(client: *Client, id: u32) ?*ClientStream {
    for (0..64) |i| {
        if (client.streams[i].id == id) return &client.streams[i];
    }
    return null;
}
pub fn clientStream(client: *Client, id: u32) ?*ClientStream {
    return clientFindStream(client, id);
}
fn clientAllocStream(client: *Client, id: u32) ?*ClientStream {
    for (0..64) |i| {
        if (client.streams[i].id == 0) {
            client.streams[i] = .{ .id = id, .send_window = client.peer_initial_window };
            return &client.streams[i];
        }
    }
    for (0..64) |i| {
        if (client.streams[i].ended) {
            clientNoteStreamBodyFreed(client, &client.streams[i]);
            client.streams[i].clear();
            client.streams[i] = .{ .id = id, .send_window = client.peer_initial_window };
            return &client.streams[i];
        }
    }
    return null;
}
fn clientQueueWindowUpdate(client: *Client, stream_id: u32, increment: u64) u64 {
    var left = increment;
    while (left > 0) {
        const inc: u32 = @intCast(@min(left, 0x7fffffff));
        var update: [16]u8 = undefined;
        var update_len: usize = 0;
        if (if_h2_window_update_encode(stream_id, inc, &update, update.len, &update_len) != abi.OK) break;
        if (!appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &update, update_len, 16777216)) break;
        left -= inc;
    }
    return increment - left;
}
fn clientPendingWindowAdd(current: u64, add: u64) u64 {
    const cap: u64 = 16777216;
    if (current >= cap) return cap;
    return @min(cap, current + @min(add, cap));
}
fn clientDrainPendingControl(client: *Client) void {
    while (client.pending_rst_count > 0) {
        const rst_id = client.pending_rst_ids[client.pending_rst_head];
        var rst: [16]u8 = undefined;
        var rst_len: usize = 0;
        if (if_h2_rst_stream_encode(rst_id, 8, &rst, rst.len, &rst_len) != abi.OK) {
            client.pending_rst_dropped += 1;
            client.pending_rst_head = (client.pending_rst_head + 1) % client.pending_rst_ids.len;
            client.pending_rst_count -= 1;
            continue;
        }
        if (!appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &rst, rst_len, 16777216)) break;
        client.pending_rst_head = (client.pending_rst_head + 1) % client.pending_rst_ids.len;
        client.pending_rst_count -= 1;
    }
    if (client.pending_settings_ack) {
        var ack: [16]u8 = undefined;
        var ack_len: usize = 0;
        if (if_h2_settings_encode(null, null, 0, true, &ack, ack.len, &ack_len) == abi.OK and appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &ack, ack_len, 16777216)) {
            client.pending_settings_ack = false;
        }
    }
    while (client.pending_pong_count > 0) {
        var pong: [24]u8 = undefined;
        var pong_len: usize = 0;
        if (if_h2_ping_encode(&client.pending_pongs[client.pending_pong_head], true, &pong, pong.len, &pong_len) != abi.OK) break;
        if (!appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &pong, pong_len, 16777216)) break;
        client.pending_pong_head = (client.pending_pong_head + 1) % 8;
        client.pending_pong_count -= 1;
    }
    if (client.pending_conn_window > 0) {
        const queued = clientQueueWindowUpdate(client, 0, client.pending_conn_window);
        client.conn_recv_window += @intCast(@min(queued, 0x7fffffff));
        client.pending_conn_window -= queued;
    }
    for (0..64) |i| {
        const stream = &client.streams[i];
        if (stream.id == 0 or stream.pending_window == 0) continue;
        if (stream.ended) {
            stream.pending_window = 0;
            continue;
        }
        const queued = clientQueueWindowUpdate(client, stream.id, stream.pending_window);
        stream.recv_window += @intCast(@min(queued, 0x7fffffff));
        stream.pending_window -= queued;
    }
}
fn clientReturnConnWindow(client: *Client, amount: usize) void {
    if (amount == 0) return;
    const queued = clientQueueWindowUpdate(client, 0, amount);
    client.conn_recv_window += @intCast(@min(queued, 0x7fffffff));
    if (queued < amount) client.pending_conn_window = clientPendingWindowAdd(client.pending_conn_window, amount - queued);
}
fn clientReturnStreamWindow(client: *Client, stream: *ClientStream, amount: usize) void {
    if (amount == 0 or stream.manual_window or stream.ended) return;
    const queued = clientQueueWindowUpdate(client, stream.id, amount);
    stream.recv_window += @intCast(@min(queued, 0x7fffffff));
    if (queued < amount) stream.pending_window = clientPendingWindowAdd(stream.pending_window, amount - queued);
}
fn clientFlushPending(client: *Client, stream: *ClientStream) bool {
    return clientFlushPendingN(client, stream, 0);
}
pub fn clientHasPendingControl(client: *Client) bool {
    if (client.pending_rst_count > 0 or client.pending_pong_count > 0 or client.pending_settings_ack or client.pending_table_update_len > 0 or client.pending_conn_window > 0) return true;
    for (&client.streams) |*stream| {
        if (stream.id != 0 and stream.pending_window > 0) return true;
    }
    return false;
}
pub fn clientFlushAllPending(client: *Client) void {
    clientDrainPendingControl(client);
    var progress = true;
    while (progress) {
        progress = false;
        const start = client.flush_cursor % 64;
        for (0..64) |k| {
            const stream = &client.streams[(start + k) % 64];
            if (stream.id == 0) continue;
            if (stream.ended) {
                if (stream.pending_len > 0) clientDropPending(client, stream);
                continue;
            }
            if (stream.pending_pos >= stream.pending_len) continue;
            const before = stream.pending_pos;
            _ = clientFlushPendingN(client, stream, 1);
            if (stream.pending_pos > before) {
                progress = true;
                client.flush_cursor = (start + k + 1) % 64;
            }
            if (client.out_len >= 4194304) break;
        }
        if (client.conn_send_window <= 0) break;
    }
}
fn clientFlushPendingN(client: *Client, stream: *ClientStream, max_frames: usize) bool {
    var frames: usize = 0;
    while (stream.pending_pos < stream.pending_len) {
        if (client.out_len >= 4194304) return true;
        if (max_frames > 0 and frames >= max_frames) return true;
        frames += 1;
        const remaining = stream.pending_len - stream.pending_pos;
        var allowed: i64 = @min(client.conn_send_window, stream.send_window);
        if (allowed <= 0) return true;
        if (allowed > @as(i64, @intCast(client.peer_max_frame))) allowed = @intCast(client.peer_max_frame);
        if (allowed > 65536) allowed = 65536;
        const take: usize = @min(remaining, @as(usize, @intCast(allowed)));
        const last = stream.pending_pos + take == stream.pending_len;
        const flags: u8 = if (last and stream.pending_end_stream) 0x1 else 0;
        if (!clientQueueFrame(client, 0, flags, stream.id, stream.pending.? + stream.pending_pos, take)) return false;
        stream.pending_pos += take;
        client.pending_body_total -= @min(client.pending_body_total, take);
        client.conn_send_window -= @intCast(take);
        stream.send_window -= @intCast(take);
    }
    if (stream.pending_len == 0 and stream.pending_end_stream) {
        if (!clientQueueFrame(client, 0, 0x1, stream.id, @ptrCast(&[_]u8{0}), 0)) return false;
        stream.pending_end_stream = false;
    }
    if (stream.pending_pos >= stream.pending_len) {
        c.free(stream.pending);
        stream.pending = null;
        stream.pending_len = 0;
        stream.pending_pos = 0;
        stream.pending_end_stream = false;
    }
    return true;
}
pub fn clientRequest(client: *Client, headers: [*]const Net2Header, header_count: usize, body: ?[*]const u8, body_len: usize) u32 {
    return clientRequestEx(client, headers, header_count, body, body_len, null, null, null, false);
}
pub fn clientRequestEx(client: *Client, headers: [*]const Net2Header, header_count: usize, body: ?[*]const u8, body_len: usize, on_headers: ?*const fn (?*anyopaque, u32, c_int, ?[*]const Net2OwnedHeader, usize) callconv(.c) c_int, on_data: ?*const fn (?*anyopaque, u32, [*]const u8, usize) callconv(.c) c_int, cb_ctx: ?*anyopaque, manual_window: bool) u32 {
    if (body_len > 0 and body == null) return 0;
    if (!clientStart(client)) return 0;
    if (client.goaway_received) return 0;
    var active_streams: u32 = 0;
    for (0..64) |i| {
        if (client.streams[i].id != 0 and !client.streams[i].ended) active_streams += 1;
    }
    if (active_streams >= client.peer_max_concurrent or active_streams >= 32) return 0;
    if (body_len > 67108864) return 0;
    if (client.pending_body_total > 67108864 or body_len > 67108864 - client.pending_body_total) return 0;
    const id = client.next_id;
    if (id > 0x7fffffff) return 0;
    if (header_count > 256) return 0;
    var estimate: usize = 1024 + client.pending_table_update_len;
    for (0..header_count) |i| {
        const name = headers[i].name orelse return 0;
        const value = headers[i].value orelse return 0;
        if (!validField(name, value)) return 0;
        estimate +|= c.strlen(name) +| c.strlen(value) +| 16;
        if (estimate > 262144) return 0;
    }
    var enc_backup: Table = .{};
    if (tableClone(&client.encoder.?.table, &enc_backup) != abi.OK) return 0;
    var enc_committed = false;
    defer {
        if (enc_committed) {
            tableClear(&enc_backup);
        } else {
            tableClear(&client.encoder.?.table);
            client.encoder.?.table = enc_backup;
        }
    }
    var block: ?[*]u8 = null;
    var block_len: usize = 0;
    var cap = estimate;
    while (true) {
        const raw = c.malloc(cap) orelse return 0;
        block = @ptrCast(raw);
        if (client.pending_table_update_len > 0) _ = c.memcpy(block.?, &client.pending_table_update, client.pending_table_update_len);
        var encoded_len: usize = 0;
        const rc = if_hpack_encode(client.encoder, headers, header_count, true, block.? + client.pending_table_update_len, cap - client.pending_table_update_len, &encoded_len);
        if (rc == abi.OK) {
            block_len = client.pending_table_update_len + encoded_len;
            break;
        }
        c.free(block);
        block = null;
        if (cap > 1048576) return 0;
        cap *= 2;
    }
    defer c.free(block);
    const stream = clientAllocStream(client, id) orelse return 0;
    stream.on_headers = on_headers;
    stream.on_data = on_data;
    stream.cb_ctx = cb_ctx;
    stream.manual_window = manual_window;
    const saved_out_len = client.out_len;
    const saved_table_update_len = client.pending_table_update_len;
    client.next_id += 2;
    client.pending_table_update_len = 0;
    var pos: usize = 0;
    var first = true;
    while (true) {
        const remaining = block_len - pos;
        const take = @min(remaining, client.peer_max_frame);
        const last = pos + take == block_len;
        var flags: u8 = 0;
        if (last) flags |= 0x4;
        if (first and body_len == 0) flags |= 0x1;
        const frame_type: u8 = if (first) 1 else 9;
        if (take == 0 or !clientQueueFrame(client, frame_type, flags, id, block.? + pos, take)) {
            client.out_len = saved_out_len;
            client.pending_table_update_len = saved_table_update_len;
            client.next_id = id;
            stream.clear();
            stream.* = .{};
            return 0;
        }
        pos += take;
        first = false;
        if (last) break;
    }
    enc_committed = true;
    if (body_len > 0) {
        const raw = c.malloc(body_len) orelse {
            clientCancelStream(client, id);
            return 0;
        };
        stream.pending = @ptrCast(raw);
        _ = c.memcpy(stream.pending.?, body.?, body_len);
        stream.pending_len = body_len;
        stream.pending_pos = 0;
        stream.pending_end_stream = true;
        client.pending_body_total += body_len;
        if (!clientFlushPending(client, stream)) {
            clientCancelStream(client, id);
            return 0;
        }
    }
    return id;
}
fn clientProcessHeaders(client: *Client) c_int {
    const state = &client.block;
    var headers: ?[*]Net2OwnedHeader = null;
    var count: usize = 0;
    const rc = if_hpack_decode(client.decoder, state.buf, state.len, &headers, &count);
    if (rc != abi.OK) return abi.ERR_PARSE;
    if (state.kind == 5) {
        if_net2_headers_free(headers, count);
        var rst: [16]u8 = undefined;
        var rst_len: usize = 0;
        if (if_h2_rst_stream_encode(state.promised_id, 8, &rst, rst.len, &rst_len) == abi.OK) {
            _ = appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &rst, rst_len, 16777216);
        }
        state.reset();
        return abi.OK;
    }
    const stream = clientFindStream(client, state.stream_id) orelse {
        if_net2_headers_free(headers, count);
        if (state.stream_id < client.next_id) {
            state.reset();
            return abi.OK;
        }
        return abi.ERR_PARSE;
    };
    if (stream.ended) {
        if_net2_headers_free(headers, count);
        state.reset();
        return abi.OK;
    }
    if (count > 512 or stream.header_len + count > 512) {
        if_net2_headers_free(headers, count);
        return abi.ERR_PARSE;
    }
    var status: c_int = 0;
    var status_seen: usize = 0;
    var regular_seen = false;
    for (0..count) |i| {
        const name = headers.?[i].name orelse continue;
        const value = headers.?[i].value orelse continue;
        if (name[0] == ':') {
            if (regular_seen or c.strcmp(name, ":status") != 0) {
                if_net2_headers_free(headers, count);
                return abi.ERR_PARSE;
            }
            status_seen += 1;
            var v: c_int = 0;
            var j: usize = 0;
            while (value[j] >= '0' and value[j] <= '9') : (j += 1) v = v * 10 + (value[j] - '0');
            if (j != 3 or value[j] != 0) {
                if_net2_headers_free(headers, count);
                return abi.ERR_PARSE;
            }
            status = v;
        } else {
            regular_seen = true;
        }
    }
    if (status_seen > 1) {
        if_net2_headers_free(headers, count);
        return abi.ERR_PARSE;
    }
    const end_stream = state.end_stream;
    const cb_stream_id = state.stream_id;
    state.reset();
    if (status >= 100 and status < 200 and status != 101) {
        if_net2_headers_free(headers, count);
        if (end_stream) return abi.ERR_PARSE;
        return abi.OK;
    }
    if (!stream.headers_received) {
        if (status == 0) {
            if_net2_headers_free(headers, count);
            return abi.ERR_PARSE;
        }
        stream.status = status;
        stream.headers = headers;
        stream.header_len = count;
        stream.headers_received = true;
    } else {
        for (0..count) |i| {
            const name = headers.?[i].name orelse continue;
            if (name[0] == ':') {
                if_net2_headers_free(headers, count);
                return abi.ERR_PARSE;
            }
        }
        const raw = c.realloc(stream.headers, (stream.header_len + count) * @sizeOf(Net2OwnedHeader)) orelse {
            if_net2_headers_free(headers, count);
            return abi.ERR_OOM;
        };
        stream.headers = @ptrCast(@alignCast(raw));
        if (count > 0) _ = c.memcpy(stream.headers.? + stream.header_len, headers.?, count * @sizeOf(Net2OwnedHeader));
        stream.header_len += count;
        c.free(headers);
    }
    const headers_cb = stream.on_headers orelse client.on_headers;
    if (headers_cb) |cb| {
        const cb_ctx = if (stream.on_headers != null) stream.cb_ctx else client.cb_ctx;
        const cb_rc = cb(cb_ctx, cb_stream_id, stream.status, stream.headers, stream.header_len);
        if (cb_rc == 2) {
            stream.discard_body = true;
        } else if (cb_rc != 0) {
            stream.cb_error = cb_rc;
            client.cb_error = cb_rc;
            clientCancelStream(client, cb_stream_id);
            return abi.OK;
        }
    }
    if (end_stream) stream.ended = true;
    return abi.OK;
}
fn clientHandleFrame(client: *Client, frame: *const H2Frame) c_int {
    const payload: [*]const u8 = frame.payload orelse @ptrCast(&[_]u8{0});
    const payload_len: usize = frame.length;
    if (client.block.active or frame.type == 1 or frame.type == 5 or frame.type == 9) {
        const rc = headerBlockFeed(&client.block, frame.type, frame.flags, frame.stream_id, payload, payload_len);
        if (rc < 0) return rc;
        if (rc == 0) return abi.OK;
        return clientProcessHeaders(client);
    }
    switch (frame.type) {
        0 => {
            if (frame.stream_id == 0 or frame.stream_id % 2 == 0) return abi.ERR_PARSE;
            var data: ?[*]const u8 = null;
            var data_len: usize = 0;
            if (if_h2_data_payload(payload, payload_len, frame.flags, &data, &data_len) != abi.OK) return abi.ERR_PARSE;
            client.conn_recv_window -= @intCast(payload_len);
            if (client.conn_recv_window < 0) return abi.ERR_PARSE;
            const maybe_stream = clientFindStream(client, frame.stream_id);
            if (maybe_stream == null and frame.stream_id >= client.next_id) return abi.ERR_PARSE;
            if (maybe_stream == null or maybe_stream.?.ended) {
                if (payload_len > 0) {
                    clientReturnConnWindow(client, payload_len);
                }
                return abi.OK;
            }
            const stream = maybe_stream.?;
            if (!stream.headers_received) return abi.ERR_PARSE;
            stream.recv_window -= @intCast(payload_len);
            if (stream.recv_window < 0) return abi.ERR_PARSE;
            const data_cb = stream.on_data orelse client.on_data;
            if (data_cb != null or stream.discard_body) {
                if (stream.body_len < client.max_body) {
                    stream.body_len = @min(client.max_body, stream.body_len + data_len);
                }
                if (!stream.discard_body and data_len > 0) {
                    const cb_ctx = if (stream.on_data != null) stream.cb_ctx else client.cb_ctx;
                    const cb_rc = data_cb.?(cb_ctx, frame.stream_id, data.?, data_len);
                    if (cb_rc != 0) {
                        stream.cb_error = cb_rc;
                        client.cb_error = cb_rc;
                        clientCancelStream(client, frame.stream_id);
                        if (payload_len > 0) {
                            clientReturnConnWindow(client, payload_len);
                        }
                        return abi.OK;
                    }
                }
            } else {
                const aggregate_cap: usize = client.max_body;
                if (data_len > aggregate_cap or client.buffered_body_total > aggregate_cap - data_len or !appendRaw(&stream.body, &stream.body_len, &stream.body_cap, data.?, data_len, client.max_body)) {
                    clientCancelStream(client, frame.stream_id);
                    if (payload_len > 0) {
                        clientReturnConnWindow(client, payload_len);
                    }
                    return abi.OK;
                }
                client.buffered_body_total += data_len;
            }
            if (payload_len > 0) {
                clientReturnConnWindow(client, payload_len);
                clientReturnStreamWindow(client, stream, payload_len);
            }
            if (frame.flags & 0x1 != 0) stream.ended = true;
            return abi.OK;
        },
        2 => {
            if (payload_len != 5 or frame.stream_id == 0) return abi.ERR_PARSE;
            return abi.OK;
        },
        3 => {
            if (frame.stream_id == 0 or frame.stream_id % 2 == 0 or payload_len != 4) return abi.ERR_PARSE;
            var code: u32 = 0;
            if (if_h2_rst_stream_parse(payload, payload_len, &code) != abi.OK) return abi.ERR_PARSE;
            if (clientFindStream(client, frame.stream_id)) |stream| {
                stream.reset_error = code;
                stream.ended = true;
                stream.discard_body = true;
                clientDropPending(client, stream);
            } else if (frame.stream_id >= client.next_id) {
                return abi.ERR_PARSE;
            }
            return abi.OK;
        },
        4 => {
            if (frame.stream_id != 0) return abi.ERR_PARSE;
            if (frame.flags & 0x1 != 0) {
                if (payload_len != 0) return abi.ERR_PARSE;
                return abi.OK;
            }
            if (payload_len % 6 != 0) return abi.ERR_PARSE;
            const count = payload_len / 6;
            var seen: [8192]u8 = @splat(0);
            for (0..count) |i| {
                const id = (@as(u16, payload[i * 6]) << 8) | payload[i * 6 + 1];
                const value = readU32(payload + i * 6 + 2);
                if (!validSetting(id, value)) return abi.ERR_PARSE;
                const bit: u8 = @as(u8, 1) << @intCast(id & 7);
                if (seen[id >> 3] & bit != 0) return abi.ERR_PARSE;
                seen[id >> 3] |= bit;
                if (id == 4) {
                    const delta_check: i64 = @as(i64, value) - client.peer_initial_window;
                    for (0..64) |j| {
                        if (client.streams[j].id != 0 and !client.streams[j].ended and client.streams[j].send_window + delta_check > 0x7fffffff) return abi.ERR_PARSE;
                    }
                }
            }
            for (0..count) |i| {
                const id = (@as(u16, payload[i * 6]) << 8) | payload[i * 6 + 1];
                const value = readU32(payload + i * 6 + 2);
                switch (id) {
                    1 => {
                        var update_len: usize = 0;
                        if (if_hpack_encoder_set_table_size(client.encoder, value, &client.pending_table_update, client.pending_table_update.len, &update_len) == abi.OK) {
                            client.pending_table_update_len = update_len;
                        }
                    },
                    3 => client.peer_max_concurrent = value,
                    4 => {
                        const delta: i64 = @as(i64, value) - client.peer_initial_window;
                        client.peer_initial_window = value;
                        for (0..64) |j| {
                            if (client.streams[j].id != 0 and !client.streams[j].ended) {
                                client.streams[j].send_window += delta;
                                if (client.streams[j].send_window > 0x7fffffff) return abi.ERR_PARSE;
                            }
                        }
                        clientFlushAllPending(client);
                    },
                    5 => client.peer_max_frame = value,
                    else => {},
                }
            }
            client.settings_received = true;
            var ack: [16]u8 = undefined;
            var ack_len: usize = 0;
            if (if_h2_settings_encode(null, null, 0, true, &ack, ack.len, &ack_len) != abi.OK or !appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &ack, ack_len, 16777216)) {
                client.pending_settings_ack = true;
            }
            return abi.OK;
        },
        6 => {
            if (frame.stream_id != 0 or payload_len != 8) return abi.ERR_PARSE;
            if (frame.flags & 0x1 == 0) {
                var pong: [24]u8 = undefined;
                var pong_len: usize = 0;
                if (client.out_len > 1048576 or if_h2_ping_encode(payload, true, &pong, pong.len, &pong_len) != abi.OK or !appendRaw(&client.out_buf, &client.out_len, &client.out_cap, &pong, pong_len, 16777216)) {
                    if (client.pending_pong_count < 8) {
                        _ = c.memcpy(&client.pending_pongs[(client.pending_pong_head + client.pending_pong_count) % 8], payload, 8);
                        client.pending_pong_count += 1;
                    } else {
                        client.pending_pong_dropped += 1;
                    }
                }
            }
            return abi.OK;
        },
        7 => {
            if (frame.stream_id != 0 or payload_len < 8) return abi.ERR_PARSE;
            var last: u32 = 0;
            var code: u32 = 0;
            if (if_h2_goaway_parse(payload, payload_len, &last, &code, null, null) != abi.OK) return abi.ERR_PARSE;
            client.goaway_received = true;
            client.goaway_last_stream = last;
            client.goaway_error = code;
            for (0..64) |i| {
                if (client.streams[i].id > last and client.streams[i].id != 0) {
                    if (!client.streams[i].ended) {
                        client.streams[i].reset_error = 7;
                        client.streams[i].ended = true;
                        client.streams[i].discard_body = true;
                    }
                    clientDropPending(client, &client.streams[i]);
                }
            }
            return abi.OK;
        },
        8 => {
            var increment: u32 = 0;
            if (if_h2_window_update_parse(payload, payload_len, &increment) != abi.OK) return abi.ERR_PARSE;
            if (increment == 0) return abi.ERR_PARSE;
            if (frame.stream_id != 0 and frame.stream_id % 2 == 0) return abi.ERR_PARSE;
            if (frame.stream_id != 0 and frame.stream_id >= client.next_id and clientFindStream(client, frame.stream_id) == null) return abi.ERR_PARSE;
            if (frame.stream_id == 0) {
                if (client.conn_send_window + increment > 0x7fffffff) return abi.ERR_PARSE;
                client.conn_send_window += increment;
                clientFlushAllPending(client);
            } else if (clientFindStream(client, frame.stream_id)) |stream| {
                if (stream.ended) return abi.OK;
                if (stream.send_window + increment > 0x7fffffff) return abi.ERR_PARSE;
                stream.send_window += increment;
                _ = clientFlushPending(client, stream);
            }
            return abi.OK;
        },
        0x10 => {
            if (frame.stream_id != 0 or payload_len < 4) return abi.ERR_PARSE;
            const prioritized = readU32(payload) & 0x7fffffff;
            if (prioritized == 0) return abi.ERR_PARSE;
            return abi.OK;
        },
        else => return abi.OK,
    }
}
pub fn clientQueuePriorityUpdate(client: *Client, stream_id: u32, urgency: u8, incremental: bool) bool {
    if (stream_id == 0 or urgency > 7) return false;
    var payload: [16]u8 = undefined;
    payload[0] = @truncate(stream_id >> 24);
    payload[1] = @truncate(stream_id >> 16);
    payload[2] = @truncate(stream_id >> 8);
    payload[3] = @truncate(stream_id);
    var text: [8]u8 = undefined;
    const rendered = c.snprintf(&text, text.len, if (incremental) "u=%u, i" else "u=%u", @as(c_uint, urgency));
    if (rendered <= 0) return false;
    const text_len: usize = @intCast(rendered);
    _ = c.memcpy(payload[4..].ptr, &text, text_len);
    return clientQueueFrame(client, 0x10, 0, 0, &payload, 4 + text_len);
}
pub fn clientFeed(client: *Client, data: [*]const u8, len: usize) c_int {
    var offset: usize = 0;
    while (offset < len) {
        const take = @min(len - offset, 262144);
        const rc = clientFeedInner(client, data + offset, take);
        if (rc != abi.OK) return rc;
        offset += take;
    }
    if (len == 0) return clientFeedInner(client, data, 0);
    return abi.OK;
}
fn clientFeedInner(client: *Client, data: [*]const u8, len: usize) c_int {
    if (client.feed_broken) return abi.ERR_PARSE;
    if (!appendRaw(&client.in_buf, &client.in_len, &client.in_cap, data, len, 16777216)) {
        client.feed_broken = true;
        return abi.ERR_OOM;
    }
    var pos: usize = 0;
    while (client.in_len - pos >= 9) {
        const frame_len = readU24(client.in_buf.? + pos);
        if (frame_len > 16384) {
            client.feed_broken = true;
            return abi.ERR_PARSE;
        }
        if (client.in_len - pos < 9 + @as(usize, frame_len)) break;
        var frame: H2Frame = undefined;
        var consumed: usize = 0;
        const rc = if_h2_frame_parse(client.in_buf.? + pos, client.in_len - pos, &frame, &consumed);
        if (rc != abi.OK) {
            client.feed_broken = true;
            return abi.ERR_PARSE;
        }
        if (!client.settings_received and frame.type != 4) {
            client.feed_broken = true;
            return abi.ERR_PARSE;
        }
        const handle_rc = clientHandleFrame(client, &frame);
        if (handle_rc != abi.OK) {
            client.feed_broken = true;
            return handle_rc;
        }
        pos += consumed;
    }
    if (pos > 0) {
        const remaining = client.in_len - pos;
        if (remaining > 0) _ = c.memmove(client.in_buf.?, client.in_buf.? + pos, remaining);
        client.in_len = remaining;
    }
    if (client.in_len <= 16393 and client.in_cap > 262144) {
        if (client.in_len == 0) {
            c.free(client.in_buf);
            client.in_buf = null;
            client.in_cap = 0;
        } else if (c.realloc(client.in_buf, 262144)) |np| {
            client.in_buf = @ptrCast(np);
            client.in_cap = 262144;
        }
    }
    return abi.OK;
}
export fn if_h2_priority_update_encode(stream_id: u32, priority: ?[*]const u8, priority_len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (stream_id == 0 or stream_id > 0x7fffffff) return abi.ERR_INVALID;
    if (priority_len > 0xfffffb) return abi.ERR_INVALID;
    if (priority_len > 0 and priority == null) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    w.byte(0);
    w.byte(0);
    w.byte(0);
    w.byte(0x10);
    w.byte(0);
    writeU32(&w, 0);
    writeU32(&w, stream_id);
    if (priority_len > 0) w.bytes(priority.?, priority_len);
    const total = 9 + 4 + priority_len;
    if (w.out) |o| {
        if (total - 9 <= cap) {
            o[0] = @truncate((total - 9) >> 16);
            o[1] = @truncate((total - 9) >> 8);
            o[2] = @truncate(total - 9);
        }
    }
    return w.finish(out_len);
}
export fn if_h2_priority_update_parse(payload: ?[*]const u8, payload_len: usize, stream_id_out: ?*u32, priority_out: ?[*]u8, priority_cap: usize, priority_len_out: ?*usize) callconv(.c) c_int {
    const data = payload orelse return abi.ERR_INVALID;
    if (payload_len < 4) return abi.ERR_PARSE;
    const stream_id = readU32(data) & 0x7fffffff;
    if (stream_id == 0) return abi.ERR_PARSE;
    if (stream_id_out) |p| p.* = stream_id;
    const priority_len = payload_len - 4;
    if (priority_len_out) |p| p.* = priority_len;
    if (priority_len > 0) {
        const out_buf = priority_out orelse return abi.ERR_INVALID;
        if (priority_len > priority_cap) return abi.ERR_INVALID;
        _ = c.memcpy(out_buf, data + 4, priority_len);
    }
    return abi.OK;
}
