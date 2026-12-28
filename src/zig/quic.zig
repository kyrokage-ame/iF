const abi = @import("abi.zig");
const crypto = @import("crypto.zig");
const tls = @import("tls.zig");
const net = @import("net.zig");
const builtin = @import("builtin");
const c = abi.c;

const os_tag = builtin.os.tag;
const os_is_apple = os_tag == .macos or os_tag == .ios or os_tag == .tvos or os_tag == .watchos or os_tag == .visionos;
const os_is_bsd = os_tag == .freebsd or os_tag == .netbsd or os_tag == .openbsd or os_tag == .dragonfly;
const os_is_linux = os_tag == .linux;
const sol_socket_c: c_int = if (os_is_linux) 1 else 0xffff;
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
    if (os_is_linux and (sol_socket_c != 1 or af_inet6_c != 10)) @compileError("socket constants");
    if (os_is_apple and (sol_socket_c != 0xffff or af_inet6_c != 30)) @compileError("socket constants");
}
extern fn if_mobile_user_agent() [*:0]const u8;
extern fn if_http_cancel_requested() bool;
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
export fn if_quic_varint_len(value: u64) callconv(.c) usize {
    if (value < 64) return 1;
    if (value < 16384) return 2;
    if (value < 1073741824) return 4;
    if (value < 4611686018427387904) return 8;
    return 0;
}
fn varintWrite(w: *Writer, value: u64) bool {
    const n = if_quic_varint_len(value);
    if (n == 0) return false;
    const prefix: u64 = switch (n) {
        1 => 0,
        2 => 1,
        4 => 2,
        else => 3,
    };
    var shift: u6 = @intCast((n - 1) * 8);
    var first = true;
    while (true) {
        var b: u8 = @truncate(value >> shift);
        if (first) {
            b |= @as(u8, @truncate(prefix << 6));
            first = false;
        }
        w.byte(b);
        if (shift == 0) break;
        shift -= 8;
    }
    return true;
}
export fn if_quic_varint_encode(value: u64, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    var w = Writer{ .out = out, .cap = cap };
    if (!varintWrite(&w, value)) return abi.ERR_INVALID;
    return w.finish(out_len);
}
fn varintDecode(data: [*]const u8, len: usize, value: *u64, consumed: *usize) c_int {
    if (len == 0) return 1;
    const n: usize = @as(usize, 1) << @intCast(data[0] >> 6);
    if (len < n) return 1;
    var v: u64 = data[0] & 0x3f;
    var i: usize = 1;
    while (i < n) : (i += 1) v = (v << 8) | data[i];
    value.* = v;
    consumed.* = n;
    return abi.OK;
}
export fn if_quic_varint_decode(data: ?[*]const u8, len: usize, value: ?*u64, consumed: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    var v: u64 = 0;
    var used: usize = 0;
    const rc = varintDecode(d, len, &v, &used);
    if (rc != abi.OK) return rc;
    if (value) |p| p.* = v;
    if (consumed) |p| p.* = used;
    return abi.OK;
}
export fn if_quic_packet_number_encode(packet_number: u64, largest_acked: u64, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (packet_number >= (1 << 62) or largest_acked >= (1 << 62)) return abi.ERR_INVALID;
    const num_unacked = if (packet_number > largest_acked) packet_number - largest_acked else 1;
    var pn_len: usize = 1;
    if (num_unacked >= 1 << 23) {
        pn_len = 4;
    } else if (num_unacked >= 1 << 15) {
        pn_len = 3;
    } else if (num_unacked >= 1 << 7) {
        pn_len = 2;
    }
    var w = Writer{ .out = out, .cap = cap };
    var shift: u6 = @intCast((pn_len - 1) * 8);
    while (true) {
        w.byte(@truncate(packet_number >> shift));
        if (shift == 0) break;
        shift -= 8;
    }
    return w.finish(out_len);
}
export fn if_quic_packet_number_decode(truncated: u64, pn_len: usize, largest_received: u64, packet_number: ?*u64) callconv(.c) c_int {
    if (pn_len == 0 or pn_len > 4) return abi.ERR_INVALID;
    if (largest_received >= (1 << 62)) return abi.ERR_INVALID;
    const out = packet_number orelse return abi.ERR_INVALID;
    const pn_nbits: u6 = @intCast(pn_len * 8);
    const expected = largest_received + 1;
    const pn_win: u64 = @as(u64, 1) << pn_nbits;
    const pn_hwin = pn_win / 2;
    const pn_mask = pn_win - 1;
    var candidate = (expected & ~pn_mask) | (truncated & pn_mask);
    if (candidate + pn_hwin <= expected and candidate < (1 << 62) - pn_win) {
        candidate += pn_win;
    } else if (candidate > expected + pn_hwin and candidate >= pn_win) {
        candidate -= pn_win;
    }
    out.* = candidate;
    return abi.OK;
}
pub const QuicPacketHeader = extern struct { long_header: bool, packet_type: u8, version: u32, dcid: [20]u8, dcid_len: u8, scid: [20]u8, scid_len: u8, token: ?[*]const u8, token_len: usize, length: u64, packet_number_len: u8, spin_bit: bool, key_phase: bool, header_len: usize };
export fn if_quic_long_header_encode(packet_type: u8, version: u32, dcid: ?[*]const u8, dcid_len: usize, scid: ?[*]const u8, scid_len: usize, token: ?[*]const u8, token_len: usize, length: u64, packet_number_len: u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (packet_type > 3) return abi.ERR_INVALID;
    if (dcid_len > 20 or scid_len > 20) return abi.ERR_INVALID;
    if (dcid_len > 0 and dcid == null) return abi.ERR_INVALID;
    if (scid_len > 0 and scid == null) return abi.ERR_INVALID;
    if (token_len > 0 and token == null) return abi.ERR_INVALID;
    if (packet_type != 0 and packet_type != 3 and token_len > 0) return abi.ERR_INVALID;
    if (packet_type == 3) return abi.ERR_UNSUPPORTED;
    if (packet_number_len == 0 or packet_number_len > 4) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    const first: u8 = 0xc0 | (packet_type << 4) | (packet_number_len - 1);
    w.byte(first);
    w.byte(@truncate(version >> 24));
    w.byte(@truncate(version >> 16));
    w.byte(@truncate(version >> 8));
    w.byte(@truncate(version));
    w.byte(@truncate(dcid_len));
    if (dcid_len > 0) w.bytes(dcid.?, dcid_len);
    w.byte(@truncate(scid_len));
    if (scid_len > 0) w.bytes(scid.?, scid_len);
    if (packet_type == 0) {
        if (!varintWrite(&w, token_len)) return abi.ERR_INVALID;
        if (token_len > 0) w.bytes(token.?, token_len);
    }
    if (!varintWrite(&w, length)) return abi.ERR_INVALID;
    return w.finish(out_len);
}
export fn if_quic_short_header_encode(dcid: ?[*]const u8, dcid_len: usize, packet_number_len: u8, spin_bit: bool, key_phase: bool, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (dcid_len > 20) return abi.ERR_INVALID;
    if (dcid_len > 0 and dcid == null) return abi.ERR_INVALID;
    if (packet_number_len == 0 or packet_number_len > 4) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    var first: u8 = 0x40 | (packet_number_len - 1);
    if (spin_bit) first |= 0x20;
    if (key_phase) first |= 0x04;
    w.byte(first);
    if (dcid_len > 0) w.bytes(dcid.?, dcid_len);
    return w.finish(out_len);
}
export fn if_quic_header_parse(data: ?[*]const u8, len: usize, short_dcid_len: usize, out: ?*QuicPacketHeader) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (len == 0) return 1;
    o.dcid = @splat(0);
    o.scid = @splat(0);
    o.token = null;
    o.token_len = 0;
    o.length = 0;
    o.version = 0;
    o.spin_bit = false;
    o.key_phase = false;
    if (d[0] & 0x80 != 0) {
        if (d[0] & 0x40 == 0) return abi.ERR_PARSE;
        o.long_header = true;
        o.packet_type = (d[0] >> 4) & 3;
        o.packet_number_len = (d[0] & 3) + 1;
        if (len < 7) return 1;
        o.version = (@as(u32, d[1]) << 24) | (@as(u32, d[2]) << 16) | (@as(u32, d[3]) << 8) | d[4];
        var off: usize = 5;
        o.dcid_len = d[off];
        off += 1;
        if (o.dcid_len > 20) return abi.ERR_PARSE;
        if (len < off + o.dcid_len + 1) return 1;
        if (o.dcid_len > 0) _ = c.memcpy(&o.dcid, d + off, o.dcid_len);
        off += o.dcid_len;
        o.scid_len = d[off];
        off += 1;
        if (o.scid_len > 20) return abi.ERR_PARSE;
        if (len < off + o.scid_len) return 1;
        if (o.scid_len > 0) _ = c.memcpy(&o.scid, d + off, o.scid_len);
        off += o.scid_len;
        if (o.version == 0) {
            o.header_len = off;
            return abi.OK;
        }
        if (o.packet_type == 0) {
            var token_len: u64 = 0;
            var used: usize = 0;
            const rc = varintDecode(d + off, len - off, &token_len, &used);
            if (rc != abi.OK) return rc;
            off += used;
            if (token_len > len - off) return 1;
            o.token = d + off;
            o.token_len = @intCast(token_len);
            off += o.token_len;
        }
        if (o.packet_type == 3) {
            if (len < off + 16) return abi.ERR_PARSE;
            o.token = d + off;
            o.token_len = len - off - 16;
        }
        if (o.packet_type != 3) {
            var length: u64 = 0;
            var used: usize = 0;
            const rc = varintDecode(d + off, len - off, &length, &used);
            if (rc != abi.OK) return rc;
            o.length = length;
            off += used;
        }
        o.header_len = off;
        return abi.OK;
    }
    if (d[0] & 0x40 == 0) return abi.ERR_PARSE;
    if (short_dcid_len > 20) return abi.ERR_INVALID;
    if (len < 1 + short_dcid_len) return 1;
    o.long_header = false;
    o.packet_type = 4;
    o.spin_bit = d[0] & 0x20 != 0;
    o.key_phase = d[0] & 0x04 != 0;
    o.packet_number_len = (d[0] & 3) + 1;
    o.dcid_len = @truncate(short_dcid_len);
    o.scid_len = 0;
    if (short_dcid_len > 0) _ = c.memcpy(&o.dcid, d + 1, short_dcid_len);
    o.header_len = 1 + short_dcid_len;
    return abi.OK;
}
pub const QuicFrame = extern struct { type: u64, stream_id: u64, offset: u64, error_code: u64, value: u64, largest_ack: u64, ack_delay: u64, range_count: usize, ranges: [32]u64, fin: bool, data: ?[*]const u8, data_len: usize };
fn frameTypeIsStream(t: u64) bool {
    return t >= 0x08 and t <= 0x0f;
}
export fn if_quic_frame_encode_simple(frame_type: u64, a: u64, b: u64, cc: u64, data: ?[*]const u8, data_len: usize, fin: bool, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (data_len > 0 and data == null) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    if (frameTypeIsStream(frame_type)) {
        var t: u64 = 0x08;
        if (fin) t |= 0x01;
        if (b != 0 or data_len == 0) t |= 0x04;
        t |= 0x02;
        if (!varintWrite(&w, t)) return abi.ERR_INVALID;
        if (!varintWrite(&w, a)) return abi.ERR_INVALID;
        if (t & 0x04 != 0) {
            if (!varintWrite(&w, b)) return abi.ERR_INVALID;
        }
        if (!varintWrite(&w, data_len)) return abi.ERR_INVALID;
        if (data_len > 0) w.bytes(data.?, data_len);
        return w.finish(out_len);
    }
    if (!varintWrite(&w, frame_type)) return abi.ERR_INVALID;
    switch (frame_type) {
        0x00, 0x01, 0x1e => {},
        0x04 => {
            if (!varintWrite(&w, a)) return abi.ERR_INVALID;
            if (!varintWrite(&w, b)) return abi.ERR_INVALID;
            if (!varintWrite(&w, cc)) return abi.ERR_INVALID;
        },
        0x05 => {
            if (!varintWrite(&w, a)) return abi.ERR_INVALID;
            if (!varintWrite(&w, b)) return abi.ERR_INVALID;
        },
        0x06, 0x07 => {
            if (frame_type == 0x06) {
                if (!varintWrite(&w, a)) return abi.ERR_INVALID;
            }
            if (!varintWrite(&w, data_len)) return abi.ERR_INVALID;
            if (data_len > 0) w.bytes(data.?, data_len);
        },
        0x10, 0x12, 0x13, 0x14, 0x16, 0x17, 0x19, 0x1d => {
            if (!varintWrite(&w, a)) return abi.ERR_INVALID;
        },
        0x11, 0x15 => {
            if (!varintWrite(&w, a)) return abi.ERR_INVALID;
            if (!varintWrite(&w, b)) return abi.ERR_INVALID;
        },
        0x18 => {
            if (!varintWrite(&w, a)) return abi.ERR_INVALID;
            if (!varintWrite(&w, b)) return abi.ERR_INVALID;
            if (cc > 20) return abi.ERR_INVALID;
            w.byte(@truncate(cc));
            if (cc > 0) {
                if (data == null or data_len < cc + 16) return abi.ERR_INVALID;
                w.bytes(data.?, @intCast(cc));
                w.bytes(data.? + @as(usize, @intCast(cc)), 16);
            } else {
                if (data == null or data_len < 16) return abi.ERR_INVALID;
                w.bytes(data.?, 16);
            }
        },
        0x1a, 0x1b => {
            if (data_len != 8) return abi.ERR_INVALID;
            w.bytes(data.?, 8);
        },
        0x1c => {
            if (!varintWrite(&w, a)) return abi.ERR_INVALID;
            if (!varintWrite(&w, b)) return abi.ERR_INVALID;
            if (!varintWrite(&w, data_len)) return abi.ERR_INVALID;
            if (data_len > 0) w.bytes(data.?, data_len);
        },
        0x1f => {
            if (!varintWrite(&w, a)) return abi.ERR_INVALID;
            if (!varintWrite(&w, data_len)) return abi.ERR_INVALID;
            if (data_len > 0) w.bytes(data.?, data_len);
        },
        0x30, 0x31 => {
            if (frame_type == 0x31) {
                if (!varintWrite(&w, data_len)) return abi.ERR_INVALID;
            }
            if (data_len > 0) w.bytes(data.?, data_len);
        },
        else => return abi.ERR_UNSUPPORTED,
    }
    return w.finish(out_len);
}
export fn if_quic_ack_encode(largest_ack: u64, ack_delay: u64, ranges: ?[*]const u64, range_count: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (range_count == 0 or range_count > 16) return abi.ERR_INVALID;
    const r = ranges orelse return abi.ERR_INVALID;
    if (largest_ack >= (1 << 62) or ack_delay >= (1 << 62)) return abi.ERR_INVALID;
    {
        var remaining = largest_ack;
        var vi: usize = 0;
        while (vi < range_count) : (vi += 1) {
            if (r[vi * 2] > remaining) return abi.ERR_INVALID;
            remaining -= r[vi * 2];
            if (vi + 1 < range_count) {
                if (remaining < 2 or r[vi * 2 + 1] > remaining - 2) return abi.ERR_INVALID;
                remaining -= r[vi * 2 + 1] + 2;
            }
        }
    }
    var w = Writer{ .out = out, .cap = cap };
    if (!varintWrite(&w, 0x02)) return abi.ERR_INVALID;
    if (!varintWrite(&w, largest_ack)) return abi.ERR_INVALID;
    if (!varintWrite(&w, ack_delay)) return abi.ERR_INVALID;
    if (!varintWrite(&w, range_count - 1)) return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < range_count) : (i += 1) {
        if (!varintWrite(&w, r[i * 2])) return abi.ERR_INVALID;
        if (i + 1 < range_count) {
            if (!varintWrite(&w, r[i * 2 + 1])) return abi.ERR_INVALID;
        }
    }
    return w.finish(out_len);
}
fn readVarintField(data: [*]const u8, len: usize, off: *usize, value: *u64) c_int {
    var used: usize = 0;
    const rc = varintDecode(data + off.*, len - off.*, value, &used);
    if (rc != abi.OK) return if (rc == 1) abi.ERR_PARSE else rc;
    off.* += used;
    return abi.OK;
}
export fn if_quic_frame_parse(data: ?[*]const u8, len: usize, out: ?*QuicFrame, consumed: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.type = 0;
    o.stream_id = 0;
    o.offset = 0;
    o.error_code = 0;
    o.value = 0;
    o.largest_ack = 0;
    o.ack_delay = 0;
    o.range_count = 0;
    o.ranges = @splat(0);
    o.fin = false;
    o.data = null;
    o.data_len = 0;
    var off: usize = 0;
    var t: u64 = 0;
    var rc = readVarintField(d, len, &off, &t);
    if (rc != abi.OK) return rc;
    o.type = t;
    if (frameTypeIsStream(t)) {
        o.fin = t & 0x01 != 0;
        rc = readVarintField(d, len, &off, &o.stream_id);
        if (rc != abi.OK) return rc;
        if (t & 0x04 != 0) {
            rc = readVarintField(d, len, &off, &o.offset);
            if (rc != abi.OK) return rc;
        }
        if (t & 0x02 != 0) {
            var data_len: u64 = 0;
            rc = readVarintField(d, len, &off, &data_len);
            if (rc != abi.OK) return rc;
            if (data_len > len - off) return abi.ERR_PARSE;
            o.data = d + off;
            o.data_len = @intCast(data_len);
            off += o.data_len;
        } else {
            o.data = d + off;
            o.data_len = len - off;
            off = len;
        }
        if (consumed) |p| p.* = off;
        return abi.OK;
    }
    switch (t) {
        0x00, 0x01, 0x1e => {},
        0x02, 0x03 => {
            rc = readVarintField(d, len, &off, &o.largest_ack);
            if (rc != abi.OK) return rc;
            rc = readVarintField(d, len, &off, &o.ack_delay);
            if (rc != abi.OK) return rc;
            var range_count: u64 = 0;
            rc = readVarintField(d, len, &off, &range_count);
            if (rc != abi.OK) return rc;
            if (range_count >= 16) return abi.ERR_PARSE;
            o.range_count = @intCast(range_count + 1);
            var i: usize = 0;
            while (i < o.range_count) : (i += 1) {
                rc = readVarintField(d, len, &off, &o.ranges[i * 2]);
                if (rc != abi.OK) return rc;
                if (i + 1 < o.range_count) {
                    rc = readVarintField(d, len, &off, &o.ranges[i * 2 + 1]);
                    if (rc != abi.OK) return rc;
                }
            }
            {
                if (o.largest_ack >= (1 << 62)) return abi.ERR_PARSE;
                var remaining = o.largest_ack;
                var vi: usize = 0;
                while (vi < o.range_count) : (vi += 1) {
                    if (o.ranges[vi * 2] > remaining) return abi.ERR_PARSE;
                    remaining -= o.ranges[vi * 2];
                    if (vi + 1 < o.range_count) {
                        if (remaining < 2 or o.ranges[vi * 2 + 1] > remaining - 2) return abi.ERR_PARSE;
                        remaining -= o.ranges[vi * 2 + 1] + 2;
                    }
                }
            }
            if (t == 0x03) {
                var ect0: u64 = 0;
                var ect1: u64 = 0;
                var ecn_ce: u64 = 0;
                rc = readVarintField(d, len, &off, &ect0);
                if (rc != abi.OK) return rc;
                rc = readVarintField(d, len, &off, &ect1);
                if (rc != abi.OK) return rc;
                rc = readVarintField(d, len, &off, &ecn_ce);
                if (rc != abi.OK) return rc;
                o.value = ect0;
                o.offset = ect1;
                o.stream_id = ecn_ce;
            }
        },
        0x04 => {
            rc = readVarintField(d, len, &off, &o.stream_id);
            if (rc != abi.OK) return rc;
            rc = readVarintField(d, len, &off, &o.error_code);
            if (rc != abi.OK) return rc;
            rc = readVarintField(d, len, &off, &o.value);
            if (rc != abi.OK) return rc;
        },
        0x05 => {
            rc = readVarintField(d, len, &off, &o.stream_id);
            if (rc != abi.OK) return rc;
            rc = readVarintField(d, len, &off, &o.error_code);
            if (rc != abi.OK) return rc;
        },
        0x06, 0x07 => {
            if (t == 0x06) {
                rc = readVarintField(d, len, &off, &o.offset);
                if (rc != abi.OK) return rc;
            }
            var data_len: u64 = 0;
            rc = readVarintField(d, len, &off, &data_len);
            if (rc != abi.OK) return rc;
            if (data_len > len - off) return abi.ERR_PARSE;
            o.data = d + off;
            o.data_len = @intCast(data_len);
            off += o.data_len;
        },
        0x10, 0x12, 0x13, 0x14, 0x16, 0x17, 0x19, 0x1d => {
            rc = readVarintField(d, len, &off, &o.value);
            if (rc != abi.OK) return rc;
        },
        0x11, 0x15 => {
            rc = readVarintField(d, len, &off, &o.stream_id);
            if (rc != abi.OK) return rc;
            rc = readVarintField(d, len, &off, &o.value);
            if (rc != abi.OK) return rc;
        },
        0x18 => {
            rc = readVarintField(d, len, &off, &o.value);
            if (rc != abi.OK) return rc;
            rc = readVarintField(d, len, &off, &o.offset);
            if (rc != abi.OK) return rc;
            if (off >= len) return abi.ERR_PARSE;
            const cid_len = d[off];
            off += 1;
            if (cid_len > 20) return abi.ERR_PARSE;
            if (len < off + cid_len + 16) return abi.ERR_PARSE;
            o.data = d + off;
            o.data_len = cid_len + 16;
            o.stream_id = cid_len;
            off += cid_len + 16;
        },
        0x1a, 0x1b => {
            if (len < off + 8) return abi.ERR_PARSE;
            o.data = d + off;
            o.data_len = 8;
            off += 8;
        },
        0x1c => {
            rc = readVarintField(d, len, &off, &o.error_code);
            if (rc != abi.OK) return rc;
            rc = readVarintField(d, len, &off, &o.value);
            if (rc != abi.OK) return rc;
            var data_len: u64 = 0;
            rc = readVarintField(d, len, &off, &data_len);
            if (rc != abi.OK) return rc;
            if (data_len > len - off) return abi.ERR_PARSE;
            o.data = d + off;
            o.data_len = @intCast(data_len);
            off += o.data_len;
        },
        0x1f => {
            rc = readVarintField(d, len, &off, &o.error_code);
            if (rc != abi.OK) return rc;
            var data_len: u64 = 0;
            rc = readVarintField(d, len, &off, &data_len);
            if (rc != abi.OK) return rc;
            if (data_len > len - off) return abi.ERR_PARSE;
            o.data = d + off;
            o.data_len = @intCast(data_len);
            off += o.data_len;
        },
        0x30 => {
            o.data = d + off;
            o.data_len = len - off;
            off = len;
        },
        0x31 => {
            var data_len: u64 = 0;
            rc = readVarintField(d, len, &off, &data_len);
            if (rc != abi.OK) return rc;
            if (data_len > len - off) return abi.ERR_PARSE;
            o.data = d + off;
            o.data_len = @intCast(data_len);
            off += o.data_len;
        },
        else => return abi.ERR_UNSUPPORTED,
    }
    if (consumed) |p| p.* = off;
    return abi.OK;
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
fn encodePrefixInt(w: *Writer, value: u64, prefix_bits: u8, prefix_value: u8) void {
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
export fn if_qpack_prefix_int_encode(value: u64, prefix_bits: u8, prefix_value: u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (prefix_bits == 0 or prefix_bits > 8) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    encodePrefixInt(&w, value, prefix_bits, prefix_value);
    return w.finish(out_len);
}
fn decodePrefixInt(data: [*]const u8, len: usize, prefix_bits: u8, value: *u64, consumed: *usize) c_int {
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
export fn if_qpack_prefix_int_decode(data: ?[*]const u8, len: usize, prefix_bits: u8, value: ?*u64, consumed: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    var v: u64 = 0;
    var used: usize = 0;
    const rc = decodePrefixInt(d, len, prefix_bits, &v, &used);
    if (rc != abi.OK) return rc;
    if (value) |p| p.* = v;
    if (consumed) |p| p.* = used;
    return abi.OK;
}
const QpackEntry = struct { name: [*:0]const u8, value: [*:0]const u8 };
const qpack_static = [_]QpackEntry{
    .{ .name = ":authority", .value = "" },
    .{ .name = ":path", .value = "/" },
    .{ .name = "age", .value = "0" },
    .{ .name = "content-disposition", .value = "" },
    .{ .name = "content-length", .value = "0" },
    .{ .name = "cookie", .value = "" },
    .{ .name = "date", .value = "" },
    .{ .name = "etag", .value = "" },
    .{ .name = "if-modified-since", .value = "" },
    .{ .name = "if-none-match", .value = "" },
    .{ .name = "last-modified", .value = "" },
    .{ .name = "link", .value = "" },
    .{ .name = "location", .value = "" },
    .{ .name = "referer", .value = "" },
    .{ .name = "set-cookie", .value = "" },
    .{ .name = ":method", .value = "CONNECT" },
    .{ .name = ":method", .value = "DELETE" },
    .{ .name = ":method", .value = "GET" },
    .{ .name = ":method", .value = "HEAD" },
    .{ .name = ":method", .value = "OPTIONS" },
    .{ .name = ":method", .value = "POST" },
    .{ .name = ":method", .value = "PUT" },
    .{ .name = ":scheme", .value = "http" },
    .{ .name = ":scheme", .value = "https" },
    .{ .name = ":status", .value = "103" },
    .{ .name = ":status", .value = "200" },
    .{ .name = ":status", .value = "304" },
    .{ .name = ":status", .value = "404" },
    .{ .name = ":status", .value = "503" },
    .{ .name = "accept", .value = "*/*" },
    .{ .name = "accept", .value = "application/dns-message" },
    .{ .name = "accept-encoding", .value = "gzip, deflate, br" },
    .{ .name = "accept-ranges", .value = "bytes" },
    .{ .name = "access-control-allow-headers", .value = "cache-control" },
    .{ .name = "access-control-allow-headers", .value = "content-type" },
    .{ .name = "access-control-allow-origin", .value = "*" },
    .{ .name = "cache-control", .value = "max-age=0" },
    .{ .name = "cache-control", .value = "max-age=2592000" },
    .{ .name = "cache-control", .value = "max-age=604800" },
    .{ .name = "cache-control", .value = "no-cache" },
    .{ .name = "cache-control", .value = "no-store" },
    .{ .name = "cache-control", .value = "public, max-age=31536000" },
    .{ .name = "content-encoding", .value = "br" },
    .{ .name = "content-encoding", .value = "gzip" },
    .{ .name = "content-type", .value = "application/dns-message" },
    .{ .name = "content-type", .value = "application/javascript" },
    .{ .name = "content-type", .value = "application/json" },
    .{ .name = "content-type", .value = "application/x-www-form-urlencoded" },
    .{ .name = "content-type", .value = "image/gif" },
    .{ .name = "content-type", .value = "image/jpeg" },
    .{ .name = "content-type", .value = "image/png" },
    .{ .name = "content-type", .value = "text/css" },
    .{ .name = "content-type", .value = "text/html; charset=utf-8" },
    .{ .name = "content-type", .value = "text/plain" },
    .{ .name = "content-type", .value = "text/plain;charset=utf-8" },
    .{ .name = "range", .value = "bytes=0-" },
    .{ .name = "strict-transport-security", .value = "max-age=31536000" },
    .{ .name = "strict-transport-security", .value = "max-age=31536000; includesubdomains" },
    .{ .name = "strict-transport-security", .value = "max-age=31536000; includesubdomains; preload" },
    .{ .name = "vary", .value = "accept-encoding" },
    .{ .name = "vary", .value = "origin" },
    .{ .name = "x-content-type-options", .value = "nosniff" },
    .{ .name = "x-xss-protection", .value = "1; mode=block" },
    .{ .name = ":status", .value = "100" },
    .{ .name = ":status", .value = "204" },
    .{ .name = ":status", .value = "206" },
    .{ .name = ":status", .value = "302" },
    .{ .name = ":status", .value = "400" },
    .{ .name = ":status", .value = "403" },
    .{ .name = ":status", .value = "421" },
    .{ .name = ":status", .value = "425" },
    .{ .name = ":status", .value = "500" },
    .{ .name = "accept-language", .value = "" },
    .{ .name = "access-control-allow-credentials", .value = "FALSE" },
    .{ .name = "access-control-allow-credentials", .value = "TRUE" },
    .{ .name = "access-control-allow-headers", .value = "*" },
    .{ .name = "access-control-allow-methods", .value = "get" },
    .{ .name = "access-control-allow-methods", .value = "get, post, options" },
    .{ .name = "access-control-allow-methods", .value = "options" },
    .{ .name = "access-control-expose-headers", .value = "content-length" },
    .{ .name = "access-control-request-headers", .value = "content-type" },
    .{ .name = "access-control-request-method", .value = "get" },
    .{ .name = "access-control-request-method", .value = "post" },
    .{ .name = "alt-svc", .value = "clear" },
    .{ .name = "authorization", .value = "" },
    .{ .name = "content-security-policy", .value = "script-src 'none'; object-src 'none'; base-uri 'none'" },
    .{ .name = "early-data", .value = "1" },
    .{ .name = "expect-ct", .value = "" },
    .{ .name = "forwarded", .value = "" },
    .{ .name = "if-range", .value = "" },
    .{ .name = "origin", .value = "" },
    .{ .name = "purpose", .value = "prefetch" },
    .{ .name = "server", .value = "" },
    .{ .name = "timing-allow-origin", .value = "*" },
    .{ .name = "upgrade-insecure-requests", .value = "1" },
    .{ .name = "user-agent", .value = "" },
    .{ .name = "x-forwarded-for", .value = "" },
    .{ .name = "x-frame-options", .value = "deny" },
    .{ .name = "x-frame-options", .value = "sameorigin" },
};
export fn if_qpack_static_entry(index: usize, name: ?*?[*:0]const u8, value: ?*?[*:0]const u8) callconv(.c) c_int {
    if (index >= qpack_static.len) return abi.ERR_INVALID;
    if (name) |p| p.* = qpack_static[index].name;
    if (value) |p| p.* = qpack_static[index].value;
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
        acc = (acc << @intCast(huff_lens[data[i]])) | huff_codes[data[i]];
        nbits += @intCast(huff_lens[data[i]]);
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
fn huffmanDecode(data: [*]const u8, len: usize, out: ?[*]u8, cap: usize, out_len: *usize) c_int {
    var code: u32 = 0;
    var clen: u8 = 0;
    var produced: usize = 0;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        var bit: u3 = 7;
        while (true) {
            code = (code << 1) | ((data[i] >> bit) & 1);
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
fn qpackStringWrite(w: *Writer, data: [*]const u8, len: usize, use_huffman: bool, prefix_bits: u8, prefix_base: u8) void {
    const h_bit: u8 = @as(u8, 1) << @intCast(prefix_bits);
    if (use_huffman) {
        const encoded = huffmanEncodedLen(data, len);
        if (encoded < len) {
            encodePrefixInt(w, encoded, prefix_bits, prefix_base | h_bit);
            huffmanWrite(w, data, len);
            return;
        }
    }
    encodePrefixInt(w, len, prefix_bits, prefix_base);
    w.bytes(data, len);
}
fn qpackStringDecode(data: [*]const u8, len: usize, prefix_bits: u8, out: ?[*]u8, cap: usize, out_len: *usize, consumed: *usize) c_int {
    if (len == 0) return abi.ERR_PARSE;
    const h_bit: u8 = @as(u8, 1) << @intCast(prefix_bits);
    const is_huffman = data[0] & h_bit != 0;
    var slen: u64 = 0;
    var used: usize = 0;
    const rc = decodePrefixInt(data, len, prefix_bits, &slen, &used);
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
pub const Net2Header = extern struct { name: ?[*:0]const u8, value: ?[*:0]const u8, never_index: bool };
pub const Net2OwnedHeader = extern struct { name: ?[*:0]u8, value: ?[*:0]u8 };
fn validField(name: [*:0]const u8, value: [*:0]const u8) bool {
    const nlen = c.strlen(name);
    if (nlen == 0) return false;
    var i: usize = 0;
    while (i < nlen) : (i += 1) {
        const ch = name[i];
        if (ch >= 'A' and ch <= 'Z') return false;
        if (ch <= 32 or ch == 127 or ch == ':') {
            if (!(i == 0 and ch == ':')) return false;
        }
    }
    const vlen = c.strlen(value);
    i = 0;
    while (i < vlen) : (i += 1) {
        if ((value[i] < 0x20 and value[i] != '\t') or value[i] == 0x7f) return false;
    }
    return true;
}
fn qpackEncodeInto(w: *Writer, headers: [*]const Net2Header, count: usize, use_huffman: bool) c_int {
    w.byte(0);
    w.byte(0);
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const name = headers[i].name orelse return abi.ERR_INVALID;
        const value = headers[i].value orelse return abi.ERR_INVALID;
        if (!validField(name, value)) return abi.ERR_INVALID;
        var exact: i64 = -1;
        var name_index: i64 = -1;
        var j: usize = 0;
        while (j < qpack_static.len) : (j += 1) {
            if (c.strcmp(qpack_static[j].name, name) == 0) {
                if (name_index < 0) name_index = @intCast(j);
                if (c.strcmp(qpack_static[j].value, value) == 0) {
                    exact = @intCast(j);
                    break;
                }
            }
        }
        if (exact >= 0 and !headers[i].never_index) {
            encodePrefixInt(w, @intCast(exact), 6, 0xc0);
        } else if (name_index >= 0) {
            const base: u8 = 0x50 | (if (headers[i].never_index) @as(u8, 0x20) else 0);
            encodePrefixInt(w, @intCast(name_index), 4, base);
            qpackStringWrite(w, value, c.strlen(value), use_huffman, 7, 0);
        } else {
            const base: u8 = 0x20 | (if (headers[i].never_index) @as(u8, 0x10) else 0);
            qpackStringWrite(w, name, c.strlen(name), use_huffman, 3, base);
            qpackStringWrite(w, value, c.strlen(value), use_huffman, 7, 0);
        }
    }
    return abi.OK;
}
export fn if_qpack_encode(headers: ?[*]const Net2Header, count: usize, use_huffman: bool, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (count > 0 and headers == null) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    const rc = qpackEncodeInto(&w, if (headers) |h| h else &[_]Net2Header{}, count, use_huffman);
    if (rc != abi.OK) return rc;
    return w.finish(out_len);
}
fn freeOwned(headers: ?[*]Net2OwnedHeader, count: usize) void {
    const h = headers orelse return;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        c.free(h[i].name);
        c.free(h[i].value);
    }
    c.free(h);
}
fn decodeStringOwned(data: [*]const u8, len: usize, prefix_bits: u8, consumed: *usize) ?[*:0]u8 {
    var produced: usize = 0;
    var used: usize = 0;
    var rc = qpackStringDecode(data, len, prefix_bits, null, 0, &produced, &used);
    if (produced > 1048576) return null;
    if (rc != abi.OK and rc != abi.ERR_INVALID) return null;
    const buf = abi.allocBytes(produced + 1) orelse return null;
    var produced2: usize = 0;
    var used2: usize = 0;
    rc = qpackStringDecode(data, len, prefix_bits, buf, produced, &produced2, &used2);
    if (rc != abi.OK) {
        c.free(buf);
        return null;
    }
    buf[produced] = 0;
    consumed.* = used2;
    return @ptrCast(buf);
}
export fn if_qpack_decode(data: ?[*]const u8, len: usize, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize) callconv(.c) c_int {
    const bytes = data orelse return abi.ERR_INVALID;
    const out_ptr = out_headers orelse return abi.ERR_INVALID;
    out_ptr.* = null;
    if (out_count) |p| p.* = 0;
    var off: usize = 0;
    var ric: u64 = 0;
    var used: usize = 0;
    if (decodePrefixInt(bytes, len, 8, &ric, &used) != abi.OK) return abi.ERR_PARSE;
    off += used;
    if (off >= len) return abi.ERR_PARSE;
    const sign = bytes[off] & 0x80 != 0;
    var delta: u64 = 0;
    if (decodePrefixInt(bytes + off, len - off, 7, &delta, &used) != abi.OK) return abi.ERR_PARSE;
    off += used;
    if (sign and (delta >= ric)) return abi.ERR_PARSE;
    if (!sign and delta > 18446744073709551615 - ric) return abi.ERR_PARSE;
    if (ric != 0) return abi.ERR_UNSUPPORTED;
    var headers: ?[*]Net2OwnedHeader = null;
    var count: usize = 0;
    var cap: usize = 0;
    var field_bytes: usize = 0;
    while (off < len) {
        const first = bytes[off];
        var name_owned: ?[*:0]u8 = null;
        var value_owned: ?[*:0]u8 = null;
        if (first & 0x80 != 0) {
            if (first & 0x40 == 0) {
                freeOwned(headers, count);
                return abi.ERR_UNSUPPORTED;
            }
            var index: u64 = 0;
            if (decodePrefixInt(bytes + off, len - off, 6, &index, &used) != abi.OK) {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += used;
            if (index >= qpack_static.len) {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            name_owned = abi.dupeZ(qpack_static[@intCast(index)].name);
            value_owned = abi.dupeZ(qpack_static[@intCast(index)].value);
        } else if (first & 0xc0 == 0x40) {
            if (first & 0x10 == 0) {
                freeOwned(headers, count);
                return abi.ERR_UNSUPPORTED;
            }
            var index: u64 = 0;
            if (decodePrefixInt(bytes + off, len - off, 4, &index, &used) != abi.OK) {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += used;
            if (index >= qpack_static.len) {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            name_owned = abi.dupeZ(qpack_static[@intCast(index)].name);
            var value_used: usize = 0;
            value_owned = decodeStringOwned(bytes + off, len - off, 7, &value_used);
            if (value_owned == null) {
                c.free(name_owned);
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += value_used;
        } else if (first & 0xe0 == 0x20) {
            var name_used: usize = 0;
            name_owned = decodeStringOwned(bytes + off, len - off, 3, &name_used);
            if (name_owned == null) {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += name_used;
            var value_used: usize = 0;
            value_owned = decodeStringOwned(bytes + off, len - off, 7, &value_used);
            if (value_owned == null) {
                c.free(name_owned);
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += value_used;
        } else {
            freeOwned(headers, count);
            return abi.ERR_UNSUPPORTED;
        }
        if (name_owned == null or value_owned == null) {
            c.free(name_owned);
            c.free(value_owned);
            freeOwned(headers, count);
            return abi.ERR_OOM;
        }
        if (!validField(name_owned.?, value_owned.?)) {
            c.free(name_owned);
            c.free(value_owned);
            freeOwned(headers, count);
            return abi.ERR_PARSE;
        }
        field_bytes += c.strlen(name_owned.?) + c.strlen(value_owned.?) + 32;
        if (count >= 1024 or field_bytes > 1048576) {
            c.free(name_owned);
            c.free(value_owned);
            freeOwned(headers, count);
            return abi.ERR_PARSE;
        }
        if (count == cap) {
            const new_cap = if (cap == 0) 16 else cap * 2;
            const raw = c.realloc(headers, new_cap * @sizeOf(Net2OwnedHeader)) orelse {
                c.free(name_owned);
                c.free(value_owned);
                freeOwned(headers, count);
                return abi.ERR_OOM;
            };
            headers = @ptrCast(@alignCast(raw));
            cap = new_cap;
        }
        headers.?[count] = .{ .name = name_owned, .value = value_owned };
        count += 1;
    }
    out_ptr.* = headers;
    if (out_count) |p| p.* = count;
    return abi.OK;
}
export fn if_h3_frame_encode(frame_type: u64, payload: ?[*]const u8, payload_len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (payload_len > 0 and payload == null) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    if (!varintWrite(&w, frame_type)) return abi.ERR_INVALID;
    if (!varintWrite(&w, payload_len)) return abi.ERR_INVALID;
    if (payload_len > 0) w.bytes(payload.?, payload_len);
    return w.finish(out_len);
}
export fn if_h3_frame_parse(data: ?[*]const u8, len: usize, frame_type: ?*u64, payload: ?*?[*]const u8, payload_len: ?*usize, consumed: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    var off: usize = 0;
    var t: u64 = 0;
    var plen: u64 = 0;
    var rc = readVarintField(d, len, &off, &t);
    if (rc != abi.OK) return if (off == 0 and len == 0) 1 else rc;
    rc = readVarintField(d, len, &off, &plen);
    if (rc != abi.OK) return rc;
    if (plen > len - off) return 1;
    if (frame_type) |p| p.* = t;
    if (payload) |p| p.* = d + off;
    if (payload_len) |p| p.* = @intCast(plen);
    if (consumed) |p| p.* = off + @as(usize, @intCast(plen));
    return abi.OK;
}
export fn if_h3_settings_encode(ids: ?[*]const u64, values: ?[*]const u64, count: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (count > 64) return abi.ERR_INVALID;
    if (count > 0 and (ids == null or values == null)) return abi.ERR_INVALID;
    var measure = Writer{ .out = null, .cap = 0 };
    var i: usize = 0;
    while (i < count) : (i += 1) {
        if (ids.?[i] == 0x02 or ids.?[i] == 0x03 or ids.?[i] == 0x04 or ids.?[i] == 0x05) return abi.ERR_INVALID;
        if ((ids.?[i] == 0x08 or ids.?[i] == 0x33) and values.?[i] > 1) return abi.ERR_INVALID;
        var j: usize = 0;
        while (j < i) : (j += 1) if (ids.?[j] == ids.?[i]) return abi.ERR_INVALID;
        if (!varintWrite(&measure, ids.?[i])) return abi.ERR_INVALID;
        if (!varintWrite(&measure, values.?[i])) return abi.ERR_INVALID;
    }
    var w = Writer{ .out = out, .cap = cap };
    if (!varintWrite(&w, 0x04)) return abi.ERR_INVALID;
    if (!varintWrite(&w, measure.len)) return abi.ERR_INVALID;
    i = 0;
    while (i < count) : (i += 1) {
        _ = varintWrite(&w, ids.?[i]);
        _ = varintWrite(&w, values.?[i]);
    }
    return w.finish(out_len);
}
export fn if_h3_settings_parse(payload: ?[*]const u8, len: usize, ids: ?[*]u64, values: ?[*]u64, cap: usize, out_count: ?*usize) callconv(.c) c_int {
    const d = payload orelse return abi.ERR_INVALID;
    var off: usize = 0;
    var count: usize = 0;
    while (off < len) {
        var id: u64 = 0;
        var value: u64 = 0;
        var rc = readVarintField(d, len, &off, &id);
        if (rc != abi.OK) return rc;
        rc = readVarintField(d, len, &off, &value);
        if (rc != abi.OK) return rc;
        if (id == 0x02 or id == 0x03 or id == 0x04 or id == 0x05) return abi.ERR_PARSE;
        if ((id == 0x08 or id == 0x33) and value > 1) return abi.ERR_PARSE;
        if (count >= cap) return abi.ERR_INVALID;
        if (ids == null or values == null) return abi.ERR_INVALID;
        var j: usize = 0;
        while (j < count) : (j += 1) if (ids.?[j] == id) return abi.ERR_PARSE;
        ids.?[count] = id;
        values.?[count] = value;
        count += 1;
    }
    if (out_count) |p| p.* = count;
    return abi.OK;
}
export fn if_h3_headers_frame_encode(headers: ?[*]const Net2Header, count: usize, use_huffman: bool, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (count > 0 and headers == null) return abi.ERR_INVALID;
    var measure = Writer{ .out = null, .cap = 0 };
    var rc = qpackEncodeInto(&measure, if (headers) |h| h else &[_]Net2Header{}, count, use_huffman);
    if (rc != abi.OK) return rc;
    var w = Writer{ .out = out, .cap = cap };
    if (!varintWrite(&w, 0x01)) return abi.ERR_INVALID;
    if (!varintWrite(&w, measure.len)) return abi.ERR_INVALID;
    rc = qpackEncodeInto(&w, if (headers) |h| h else &[_]Net2Header{}, count, use_huffman);
    if (rc != abi.OK) return rc;
    return w.finish(out_len);
}
export fn if_h3_headers_frame_decode(payload: ?[*]const u8, len: usize, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize) callconv(.c) c_int {
    return if_qpack_decode(payload, len, out_headers, out_count);
}
export fn if_h3_goaway_encode(stream_id: u64, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    var payload: [8]u8 = undefined;
    var pw = Writer{ .out = &payload, .cap = payload.len };
    if (!varintWrite(&pw, stream_id)) return abi.ERR_INVALID;
    return if_h3_frame_encode(0x07, &payload, pw.len, out, cap, out_len);
}
export fn if_h3_push_promise_encode(push_id: u64, headers: ?[*]const Net2Header, count: usize, use_huffman: bool, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (count > 0 and headers == null) return abi.ERR_INVALID;
    var measure = Writer{ .out = null, .cap = 0 };
    if (!varintWrite(&measure, push_id)) return abi.ERR_INVALID;
    var rc = qpackEncodeInto(&measure, if (headers) |h| h else &[_]Net2Header{}, count, use_huffman);
    if (rc != abi.OK) return rc;
    var w = Writer{ .out = out, .cap = cap };
    if (!varintWrite(&w, 0x05)) return abi.ERR_INVALID;
    if (!varintWrite(&w, measure.len)) return abi.ERR_INVALID;
    _ = varintWrite(&w, push_id);
    rc = qpackEncodeInto(&w, if (headers) |h| h else &[_]Net2Header{}, count, use_huffman);
    if (rc != abi.OK) return rc;
    return w.finish(out_len);
}
pub const QuicCryptoFn = *const fn (?*anyopaque, ?[*]const u8, usize, ?[*]const u8, usize, ?[*]u8, usize, ?*usize) callconv(.c) c_int;
pub const QuicCryptoOps = extern struct { ud: ?*anyopaque, encrypt: ?QuicCryptoFn, decrypt: ?QuicCryptoFn, header_protect: ?QuicCryptoFn };
export fn if_quic_protect_packet(ops: ?*const QuicCryptoOps, header: ?[*]const u8, header_len: usize, payload: ?[*]const u8, payload_len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const o = ops orelse return abi.ERR_UNSUPPORTED;
    const encrypt = o.encrypt orelse return abi.ERR_UNSUPPORTED;
    return encrypt(o.ud, header, header_len, payload, payload_len, out, cap, out_len);
}
export fn if_quic_unprotect_packet(ops: ?*const QuicCryptoOps, header: ?[*]const u8, header_len: usize, payload: ?[*]const u8, payload_len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const o = ops orelse return abi.ERR_UNSUPPORTED;
    const decrypt = o.decrypt orelse return abi.ERR_UNSUPPORTED;
    return decrypt(o.ud, header, header_len, payload, payload_len, out, cap, out_len);
}

pub const QuicKeys = extern struct {
    kind: c_int,
    key: [32]u8,
    key_len: usize,
    iv: [12]u8,
    hp_key: [32]u8,
    hp_key_len: usize,
};
fn quicKeysFromSecret(secret: [*]const u8, secret_len: usize, kind: u8, out: *QuicKeys) bool {
    const hash_alg: u8 = if (kind == 1) crypto.HASH_SHA384 else crypto.HASH_SHA256;
    if (secret_len != crypto.hashLen(hash_alg)) return false;
    out.kind = kind;
    out.key_len = crypto.aeadKeyLen(kind);
    out.hp_key_len = out.key_len;
    out.key = @splat(0);
    out.hp_key = @splat(0);
    out.iv = @splat(0);
    if (!crypto.hkdfExpandLabel(hash_alg, secret, "quic key", @ptrCast(&[_]u8{0}), 0, &out.key, out.key_len)) return false;
    if (!crypto.hkdfExpandLabel(hash_alg, secret, "quic iv", @ptrCast(&[_]u8{0}), 0, &out.iv, 12)) return false;
    if (!crypto.hkdfExpandLabel(hash_alg, secret, "quic hp", @ptrCast(&[_]u8{0}), 0, &out.hp_key, out.hp_key_len)) return false;
    return true;
}
export fn if_quic_keys_from_secret(secret: ?[*]const u8, secret_len: usize, kind: c_int, out: ?*QuicKeys) callconv(.c) c_int {
    const s = secret orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (kind < 0 or kind > 2) return abi.ERR_INVALID;
    return if (quicKeysFromSecret(s, secret_len, @intCast(kind), o)) abi.OK else abi.ERR_INVALID;
}
export fn if_quic_initial_keys(dcid: ?[*]const u8, dcid_len: usize, client_keys: ?*QuicKeys, server_keys: ?*QuicKeys) callconv(.c) c_int {
    const d = dcid orelse return abi.ERR_INVALID;
    if (dcid_len == 0 or dcid_len > 20) return abi.ERR_INVALID;
    const salt = [20]u8{ 0x38, 0x76, 0x2c, 0xf7, 0xf5, 0x59, 0x34, 0xb3, 0x4d, 0x17, 0x9a, 0xe6, 0xa4, 0xc8, 0x0c, 0xad, 0xcc, 0xbb, 0x7f, 0x0a };
    var initial_secret: [32]u8 = undefined;
    crypto.hkdfExtract(crypto.HASH_SHA256, &salt, salt.len, d, dcid_len, &initial_secret);
    var ok = true;
    if (client_keys) |keys| {
        var secret: [32]u8 = undefined;
        ok = crypto.hkdfExpandLabel(crypto.HASH_SHA256, &initial_secret, "client in", @ptrCast(&[_]u8{0}), 0, &secret, 32) and quicKeysFromSecret(&secret, 32, crypto.AEAD_AES128_GCM, keys);
        crypto.secureZero(&secret, 32);
    }
    if (ok and server_keys != null) {
        var secret: [32]u8 = undefined;
        ok = crypto.hkdfExpandLabel(crypto.HASH_SHA256, &initial_secret, "server in", @ptrCast(&[_]u8{0}), 0, &secret, 32) and quicKeysFromSecret(&secret, 32, crypto.AEAD_AES128_GCM, server_keys.?);
        crypto.secureZero(&secret, 32);
    }
    crypto.secureZero(&initial_secret, 32);
    return if (ok) abi.OK else abi.ERR_INVALID;
}
fn quicNonce(iv: *const [12]u8, packet_number: u64, out: *[12]u8) void {
    out.* = iv.*;
    var i: usize = 0;
    while (i < 8) : (i += 1) out[11 - i] ^= @truncate(packet_number >> @intCast(i * 8));
}
fn quicHeaderMask(keys: *const QuicKeys, sample: [*]const u8, mask: *[5]u8) bool {
    if (keys.kind == 2) {
        var block: [64]u8 = undefined;
        const counter = crypto.load32le(sample);
        crypto.chacha20Block(&keys.hp_key, sample + 4, counter, &block);
        _ = c.memcpy(mask, &block, 5);
        crypto.secureZero(&block, 64);
        return true;
    }
    var block: [16]u8 = undefined;
    if (!crypto.aesEncryptBlock(&keys.hp_key, keys.hp_key_len, sample, &block)) return false;
    _ = c.memcpy(mask, &block, 5);
    return true;
}
export fn if_quic_packet_protect(keys_in: ?*const QuicKeys, header: ?[*]const u8, header_len: usize, pn_offset: usize, packet_number: u64, payload: ?[*]const u8, payload_len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const keys = keys_in orelse return abi.ERR_INVALID;
    const h = header orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (keys.kind < 0 or keys.kind > 2 or header_len == 0 or pn_offset >= header_len) return abi.ERR_INVALID;
    const pn_len = header_len - pn_offset;
    if (pn_len > 4) return abi.ERR_INVALID;
    if (payload_len > 0 and payload == null) return abi.ERR_INVALID;
    var padded_len = payload_len;
    const min_payload: usize = if (pn_offset + 4 > header_len) pn_offset + 4 - header_len else 0;
    if (padded_len < min_payload) padded_len = min_payload;
    const total = header_len + padded_len + 16;
    if (out_len) |p| p.* = total;
    if (total > cap) return abi.ERR_INVALID;
    _ = c.memcpy(o, h, header_len);
    var i: usize = 0;
    while (i < pn_len) : (i += 1) {
        o[pn_offset + i] = @truncate(packet_number >> @intCast((pn_len - 1 - i) * 8));
    }
    var plain: ?[*]u8 = null;
    if (padded_len > payload_len) {
        const raw = c.malloc(padded_len) orelse return abi.ERR_OOM;
        plain = @ptrCast(raw);
        _ = c.memset(plain.?, 0, padded_len);
        if (payload_len > 0) _ = c.memcpy(plain.?, payload.?, payload_len);
    }
    const plain_ptr: [*]const u8 = if (plain) |p| p else if (payload_len > 0) payload.? else @ptrCast(&[_]u8{0});
    var nonce: [12]u8 = undefined;
    quicNonce(&keys.iv, packet_number, &nonce);
    const sealed = crypto.aeadSeal(@intCast(keys.kind), &keys.key, &nonce, o, header_len, plain_ptr, padded_len, o + header_len);
    c.free(plain);
    if (!sealed) return abi.ERR_INVALID;
    var mask: [5]u8 = undefined;
    if (!quicHeaderMask(keys, o + pn_offset + 4, &mask)) return abi.ERR_INVALID;
    if (o[0] & 0x80 != 0) {
        o[0] ^= mask[0] & 0x0f;
    } else {
        o[0] ^= mask[0] & 0x1f;
    }
    i = 0;
    while (i < pn_len) : (i += 1) o[pn_offset + i] ^= mask[1 + i];
    return abi.OK;
}
export fn if_quic_packet_unprotect(keys_in: ?*const QuicKeys, packet: ?[*]const u8, packet_len: usize, pn_offset: usize, largest_received: u64, have_largest: bool, out_payload: ?[*]u8, cap: usize, out_len: ?*usize, out_packet_number: ?*u64, out_header_len: ?*usize) callconv(.c) c_int {
    const keys = keys_in orelse return abi.ERR_INVALID;
    const p = packet orelse return abi.ERR_INVALID;
    const o = out_payload orelse return abi.ERR_INVALID;
    if (keys.kind < 0 or keys.kind > 2 or pn_offset + 20 > packet_len) return abi.ERR_INVALID;
    var header: [256]u8 = undefined;
    if (pn_offset + 4 > header.len) return abi.ERR_INVALID;
    var mask: [5]u8 = undefined;
    if (!quicHeaderMask(keys, p + pn_offset + 4, &mask)) return abi.ERR_INVALID;
    var first = p[0];
    if (first & 0x80 != 0) {
        first ^= mask[0] & 0x0f;
    } else {
        first ^= mask[0] & 0x1f;
    }
    const pn_len: usize = @as(usize, first & 0x03) + 1;
    const header_len = pn_offset + pn_len;
    if (header_len > header.len or header_len + 16 > packet_len) return abi.ERR_PARSE;
    _ = c.memcpy(&header, p, header_len);
    header[0] = first;
    var truncated: u64 = 0;
    var i: usize = 0;
    while (i < pn_len) : (i += 1) {
        header[pn_offset + i] = p[pn_offset + i] ^ mask[1 + i];
        truncated = (truncated << 8) | header[pn_offset + i];
    }
    var packet_number: u64 = truncated;
    if (have_largest) {
        if (if_quic_packet_number_decode(truncated, pn_len, largest_received, &packet_number) != abi.OK) return abi.ERR_PARSE;
    }
    const ct_len = packet_len - header_len;
    const plain_len = ct_len - 16;
    if (out_len) |v| v.* = plain_len;
    if (plain_len > cap) return abi.ERR_INVALID;
    var nonce: [12]u8 = undefined;
    quicNonce(&keys.iv, packet_number, &nonce);
    if (!crypto.aeadOpen(@intCast(keys.kind), &keys.key, &nonce, &header, header_len, p + header_len, ct_len, o)) return abi.ERR_PARSE;
    if (out_packet_number) |v| v.* = packet_number;
    if (out_header_len) |v| v.* = header_len;
    return abi.OK;
}
const SentPacket = struct {
    pn: u64 = 0,
    sent_time_us: u64 = 0,
    bytes: usize = 0,
    ack_eliciting: bool = false,
    in_flight: bool = false,
    active: bool = false,
};
const QuicSender = struct {
    sent: ?[*]SentPacket = null,
    sent_len: usize = 0,
    sent_cap: usize = 0,
    cwnd: u64 = 12000,
    ssthresh: u64 = 0xffffffffffffffff,
    bytes_in_flight: u64 = 0,
    max_datagram: u64 = 1200,
    smoothed_rtt_us: u64 = 333000,
    rttvar_us: u64 = 166500,
    min_rtt_us: u64 = 0,
    latest_rtt_us: u64 = 0,
    have_rtt: bool = false,
    max_ack_delay_us: u64 = 25000,
    recovery_start_us: u64 = 0,
    in_recovery: bool = false,
    pto_count: u32 = 0,
    largest_acked: i64 = -1,
    loss_time_us: u64 = 0,
    acked_packets: u64 = 0,
    lost_packets: u64 = 0,
    acked_bytes: u64 = 0,
    lost_bytes: u64 = 0,
};
pub const QuicSenderStats = extern struct {
    cwnd: u64,
    ssthresh: u64,
    bytes_in_flight: u64,
    smoothed_rtt_us: u64,
    rttvar_us: u64,
    min_rtt_us: u64,
    latest_rtt_us: u64,
    pto_us: u64,
    pacing_rate_bytes_per_sec: u64,
    largest_acked: i64,
    acked_packets: u64,
    lost_packets: u64,
    acked_bytes: u64,
    lost_bytes: u64,
    in_recovery: bool,
};
fn senderPto(sender: *const QuicSender) u64 {
    const base = sender.smoothed_rtt_us +| @max(@as(u64, 4) *| sender.rttvar_us, @as(u64, 1000)) +| sender.max_ack_delay_us;
    const shift: u6 = @intCast(@min(sender.pto_count, 10));
    if (base > (@as(u64, 0xffffffffffffffff) >> shift)) return 0xffffffffffffffff;
    return base << shift;
}
export fn if_quic_sender_new(max_datagram: u64) callconv(.c) ?*QuicSender {
    const sender = abi.create(QuicSender) orelse return null;
    sender.* = .{};
    if (max_datagram >= 256) sender.max_datagram = max_datagram;
    sender.cwnd = @min(@as(u64, 10) * sender.max_datagram, @max(@as(u64, 2) * sender.max_datagram, 14720));
    return sender;
}
export fn if_quic_sender_destroy(sender: ?*QuicSender) callconv(.c) void {
    const s = sender orelse return;
    c.free(s.sent);
    c.free(s);
}
export fn if_quic_sender_on_sent(sender: ?*QuicSender, pn: u64, bytes: usize, ack_eliciting: bool, in_flight: bool, now_us: u64) callconv(.c) c_int {
    const s = sender orelse return abi.ERR_INVALID;
    if (pn >= (1 << 62)) return abi.ERR_INVALID;
    if (s.sent_len == s.sent_cap) {
        const new_cap: usize = if (s.sent_cap == 0) 128 else s.sent_cap * 2;
        if (new_cap > 1048576) return abi.ERR_OOM;
        const raw = c.realloc(s.sent, new_cap * @sizeOf(SentPacket)) orelse return abi.ERR_OOM;
        s.sent = @ptrCast(@alignCast(raw));
        s.sent_cap = new_cap;
    }
    s.sent.?[s.sent_len] = .{ .pn = pn, .sent_time_us = now_us, .bytes = bytes, .ack_eliciting = ack_eliciting, .in_flight = in_flight, .active = true };
    s.sent_len += 1;
    if (in_flight) s.bytes_in_flight +|= bytes;
    return abi.OK;
}
fn senderRemoveAt(s: *QuicSender, index: usize) void {
    const packet = s.sent.?[index];
    if (packet.in_flight and s.bytes_in_flight >= packet.bytes) {
        s.bytes_in_flight -= packet.bytes;
    } else if (packet.in_flight) {
        s.bytes_in_flight = 0;
    }
    s.sent_len -= 1;
    if (index < s.sent_len) s.sent.?[index] = s.sent.?[s.sent_len];
}
fn senderOnCongestionEvent(s: *QuicSender, largest_lost_sent_time: u64, now_us: u64) void {
    if (s.in_recovery and largest_lost_sent_time <= s.recovery_start_us) return;
    s.in_recovery = true;
    s.recovery_start_us = now_us;
    s.ssthresh = @max(s.cwnd / 2, 2 * s.max_datagram);
    s.cwnd = s.ssthresh;
}
fn senderDetectLoss(s: *QuicSender, now_us: u64, out_lost: ?*u64) u64 {
    var lost: u64 = 0;
    var largest_lost_sent: u64 = 0;
    const rtt_ref = @max(s.latest_rtt_us, s.smoothed_rtt_us);
    const loss_delay = @max(rtt_ref / 8 * 9 +| (rtt_ref % 8) * 9 / 8, @as(u64, 1000));
    s.loss_time_us = 0;
    var i: usize = 0;
    while (i < s.sent_len) {
        const packet = s.sent.?[i];
        if (!packet.ack_eliciting or s.largest_acked < 0 or packet.pn > @as(u64, @intCast(s.largest_acked))) {
            i += 1;
            continue;
        }
        const packet_threshold_lost = @as(u64, @intCast(s.largest_acked)) >= packet.pn +| 3;
        const time_threshold_lost = packet.sent_time_us +| loss_delay <= now_us;
        if (packet_threshold_lost or time_threshold_lost) {
            lost += 1;
            s.lost_packets +|= 1;
            s.lost_bytes +|= packet.bytes;
            if (packet.sent_time_us > largest_lost_sent) largest_lost_sent = packet.sent_time_us;
            senderRemoveAt(s, i);
        } else {
            const deadline = packet.sent_time_us +| loss_delay;
            if (s.loss_time_us == 0 or deadline < s.loss_time_us) s.loss_time_us = deadline;
            i += 1;
        }
    }
    if (lost > 0) senderOnCongestionEvent(s, largest_lost_sent, now_us);
    if (out_lost) |p| p.* = lost;
    return lost;
}
fn senderUpdateRtt(s: *QuicSender, latest_rtt: u64, ack_delay: u64) void {
    s.latest_rtt_us = latest_rtt;
    if (!s.have_rtt) {
        s.have_rtt = true;
        s.min_rtt_us = latest_rtt;
        s.smoothed_rtt_us = latest_rtt;
        s.rttvar_us = latest_rtt / 2;
        return;
    }
    if (latest_rtt < s.min_rtt_us) s.min_rtt_us = latest_rtt;
    var adjusted = latest_rtt;
    const capped_delay = @min(ack_delay, s.max_ack_delay_us);
    if (latest_rtt > s.min_rtt_us +| capped_delay) adjusted = latest_rtt - capped_delay;
    const diff = if (s.smoothed_rtt_us > adjusted) s.smoothed_rtt_us - adjusted else adjusted - s.smoothed_rtt_us;
    s.rttvar_us = (3 *| s.rttvar_us +| diff) / 4;
    s.smoothed_rtt_us = (7 *| s.smoothed_rtt_us +| adjusted) / 8;
    if (s.smoothed_rtt_us == 0) s.smoothed_rtt_us = 1000;
}
export fn if_quic_sender_on_ack(sender: ?*QuicSender, largest_ack: u64, ack_delay_us: u64, ranges: ?[*]const u64, range_count: usize, now_us: u64, out_acked: ?*u64, out_lost: ?*u64) callconv(.c) c_int {
    const s = sender orelse return abi.ERR_INVALID;
    if (range_count == 0 or range_count > 16 or ranges == null) return abi.ERR_INVALID;
    if (largest_ack >= (1 << 62)) return abi.ERR_PARSE;
    {
        var remaining = largest_ack;
        var vi: usize = 0;
        while (vi < range_count) : (vi += 1) {
            if (ranges.?[vi * 2] > remaining) return abi.ERR_PARSE;
            remaining -= ranges.?[vi * 2];
            if (vi + 1 < range_count) {
                if (remaining < 2 or ranges.?[vi * 2 + 1] > remaining - 2) return abi.ERR_PARSE;
                remaining -= ranges.?[vi * 2 + 1] + 2;
            }
        }
    }
    var acked: u64 = 0;
    var acked_bytes: u64 = 0;
    var largest_newly_acked_sent: u64 = 0;
    var have_largest_newly = false;
    var range_lows: [16]u64 = @splat(0);
    var range_highs: [16]u64 = @splat(0);
    {
        var range_high = largest_ack;
        var r: usize = 0;
        while (r < range_count) : (r += 1) {
            range_highs[r] = range_high;
            range_lows[r] = range_high - ranges.?[r * 2];
            if (r + 1 < range_count) range_high = range_lows[r] - ranges.?[r * 2 + 1] - 2;
        }
    }
    var i: usize = 0;
    while (i < s.sent_len) {
        const packet = s.sent.?[i];
        var in_range = false;
        var r: usize = 0;
        while (r < range_count) : (r += 1) {
            if (packet.pn >= range_lows[r] and packet.pn <= range_highs[r]) {
                in_range = true;
                break;
            }
        }
        if (in_range) {
            acked += 1;
            acked_bytes +|= packet.bytes;
            s.acked_packets +|= 1;
            s.acked_bytes +|= packet.bytes;
            if (packet.pn == largest_ack) {
                largest_newly_acked_sent = packet.sent_time_us;
                have_largest_newly = true;
            }
            senderRemoveAt(s, i);
        } else {
            i += 1;
        }
    }
    if (largest_ack <= 0x7fffffffffffffff and @as(i64, @intCast(largest_ack)) > s.largest_acked) s.largest_acked = @intCast(largest_ack);
    if (have_largest_newly and now_us >= largest_newly_acked_sent) {
        senderUpdateRtt(s, now_us - largest_newly_acked_sent, ack_delay_us);
    }
    if (acked > 0) {
        s.pto_count = 0;
        if (s.in_recovery and largest_newly_acked_sent > s.recovery_start_us) s.in_recovery = false;
        if (!s.in_recovery) {
            if (s.cwnd < s.ssthresh) {
                s.cwnd +|= acked_bytes;
            } else if (s.cwnd > 0) {
                s.cwnd +|= @max(@as(u64, 1), s.max_datagram *| acked_bytes / s.cwnd);
            }
        }
    }
    const lost = senderDetectLoss(s, now_us, null);
    if (out_acked) |p| p.* = acked;
    if (out_lost) |p| p.* = lost;
    return abi.OK;
}
export fn if_quic_sender_on_loss_timeout(sender: ?*QuicSender, now_us: u64, out_lost: ?*u64) callconv(.c) c_int {
    const s = sender orelse return abi.ERR_INVALID;
    const lost = senderDetectLoss(s, now_us, null);
    if (out_lost) |p| p.* = lost;
    return abi.OK;
}
export fn if_quic_sender_on_pto(sender: ?*QuicSender) callconv(.c) void {
    const s = sender orelse return;
    s.pto_count +|= 1;
}
export fn if_quic_sender_reset_path(sender: ?*QuicSender) callconv(.c) void {
    const s = sender orelse return;
    s.cwnd = @min(@as(u64, 10) * s.max_datagram, @max(@as(u64, 2) * s.max_datagram, 14720));
    s.ssthresh = @as(u64, 1) << 62;
    s.bytes_in_flight = 0;
    s.have_rtt = false;
    s.smoothed_rtt_us = 0;
    s.rttvar_us = 0;
    s.min_rtt_us = 0;
    s.latest_rtt_us = 0;
    s.in_recovery = false;
    s.pto_count = 0;
    s.loss_time_us = 0;
}
export fn if_quic_sender_on_ecn_ce(sender: ?*QuicSender, now_us: u64) callconv(.c) void {
    const s = sender orelse return;
    senderOnCongestionEvent(s, now_us, now_us);
}
export fn if_quic_sender_can_send(sender: ?*const QuicSender, bytes: usize) callconv(.c) bool {
    const s = sender orelse return false;
    if (s.bytes_in_flight >= s.cwnd) return bytes == 0 and s.bytes_in_flight == s.cwnd;
    return bytes <= s.cwnd - s.bytes_in_flight;
}
export fn if_quic_sender_loss_time(sender: ?*const QuicSender) callconv(.c) u64 {
    const s = sender orelse return 0;
    return s.loss_time_us;
}
export fn if_quic_sender_stats(sender: ?*const QuicSender, out: ?*QuicSenderStats) callconv(.c) c_int {
    const s = sender orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const pacing = if (s.smoothed_rtt_us > 0) s.cwnd *| 1250000 / s.smoothed_rtt_us else 0;
    o.* = .{
        .cwnd = s.cwnd,
        .ssthresh = s.ssthresh,
        .bytes_in_flight = s.bytes_in_flight,
        .smoothed_rtt_us = s.smoothed_rtt_us,
        .rttvar_us = s.rttvar_us,
        .min_rtt_us = s.min_rtt_us,
        .latest_rtt_us = s.latest_rtt_us,
        .pto_us = senderPto(s),
        .pacing_rate_bytes_per_sec = pacing,
        .largest_acked = s.largest_acked,
        .acked_packets = s.acked_packets,
        .lost_packets = s.lost_packets,
        .acked_bytes = s.acked_bytes,
        .lost_bytes = s.lost_bytes,
        .in_recovery = s.in_recovery,
    };
    return abi.OK;
}
const QuicAckTracker = struct {
    received: [1024]u64 = @splat(0),
    count: usize = 0,
    largest: u64 = 0,
    have_any: bool = false,
    largest_time_us: u64 = 0,
    ack_eliciting_since_ack: u32 = 0,
};
export fn if_quic_ack_tracker_new() callconv(.c) ?*QuicAckTracker {
    const tracker = abi.create(QuicAckTracker) orelse return null;
    tracker.* = .{};
    return tracker;
}
export fn if_quic_ack_tracker_destroy(tracker: ?*QuicAckTracker) callconv(.c) void {
    c.free(tracker);
}
export fn if_quic_ack_tracker_on_packet(tracker: ?*QuicAckTracker, pn: u64, ack_eliciting: bool, now_us: u64) callconv(.c) bool {
    const t = tracker orelse return false;
    if (pn >= (1 << 62)) return false;
    var lo: usize = 0;
    var hi: usize = t.count;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (t.received[mid] < pn) {
            lo = mid + 1;
        } else if (t.received[mid] > pn) {
            hi = mid;
        } else {
            if (ack_eliciting) t.ack_eliciting_since_ack +|= 1;
            return false;
        }
    }
    var insert_at = lo;
    if (t.count == t.received.len) {
        if (pn < t.received[0]) {
            if (ack_eliciting) t.ack_eliciting_since_ack +|= 1;
            return false;
        }
        _ = c.memmove(&t.received, t.received[1..].ptr, (t.count - 1) * 8);
        t.count -= 1;
        insert_at -= 1;
    }
    var j = t.count;
    while (j > insert_at) : (j -= 1) t.received[j] = t.received[j - 1];
    t.received[insert_at] = pn;
    t.count += 1;
    if (!t.have_any or pn > t.largest) {
        t.largest = pn;
        t.largest_time_us = now_us;
    }
    t.have_any = true;
    if (ack_eliciting) t.ack_eliciting_since_ack +|= 1;
    return true;
}
export fn if_quic_ack_tracker_should_ack(tracker: ?*const QuicAckTracker, now_us: u64, max_ack_delay_us: u64) callconv(.c) bool {
    const t = tracker orelse return false;
    if (t.ack_eliciting_since_ack == 0) return false;
    if (t.ack_eliciting_since_ack >= 2) return true;
    return now_us >= t.largest_time_us +| max_ack_delay_us;
}
export fn if_quic_ack_tracker_encode(tracker: ?*QuicAckTracker, now_us: u64, ack_delay_exponent: u64, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const t = tracker orelse return abi.ERR_INVALID;
    if (!t.have_any or t.count == 0) return abi.ERR_INVALID;
    var sorted: [1024]u64 = undefined;
    var i: usize = 0;
    while (i < t.count) : (i += 1) sorted[i] = t.received[t.count - 1 - i];
    var ranges: [32]u64 = @splat(0);
    var range_count: usize = 0;
    var idx: usize = 0;
    while (idx < t.count and range_count < 16) {
        const high = sorted[idx];
        var low = high;
        idx += 1;
        while (idx < t.count and sorted[idx] + 1 == low) {
            low = sorted[idx];
            idx += 1;
        }
        ranges[range_count * 2] = high - low;
        range_count += 1;
        if (idx < t.count) ranges[(range_count - 1) * 2 + 1] = low - sorted[idx] - 2;
    }
    const delay_us = if (now_us > t.largest_time_us) now_us - t.largest_time_us else 0;
    const exponent: u6 = @intCast(@min(ack_delay_exponent, 20));
    const ack_delay = delay_us >> exponent;
    const rc = if_quic_ack_encode(t.largest, ack_delay, &ranges, range_count, out, cap, out_len);
    if (rc == abi.OK) {
        t.count -= idx;
        t.ack_eliciting_since_ack = if (t.count > 0) 2 else 0;
    }
    return rc;
}
const QuicRecvStream = struct {
    data: ?[*]u8 = null,
    present: ?[*]u8 = null,
    cap: usize = 0,
    highest: usize = 0,
    read_pos: usize = 0,
    fin_offset: i64 = -1,
    max_data: usize = 1048576,
};
export fn if_quic_recv_stream_new(max_data: usize) callconv(.c) ?*QuicRecvStream {
    const stream = abi.create(QuicRecvStream) orelse return null;
    stream.* = .{};
    stream.max_data = if (max_data == 0) 1048576 else @min(max_data, 268435456);
    return stream;
}
export fn if_quic_recv_stream_destroy(stream: ?*QuicRecvStream) callconv(.c) void {
    const s = stream orelse return;
    c.free(s.data);
    c.free(s.present);
    c.free(s);
}
export fn if_quic_recv_stream_insert(stream: ?*QuicRecvStream, offset: u64, data: ?[*]const u8, len: usize, fin: bool) callconv(.c) c_int {
    const s = stream orelse return abi.ERR_INVALID;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    if (offset > s.max_data or len > s.max_data - @as(usize, @intCast(offset))) return abi.ERR_PARSE;
    const end: usize = @intCast(offset + len);
    if (s.fin_offset >= 0 and end > @as(usize, @intCast(s.fin_offset))) return abi.ERR_PARSE;
    if (fin and s.fin_offset >= 0 and s.fin_offset != @as(i64, @intCast(end))) return abi.ERR_PARSE;
    if (end > s.cap) {
        var new_cap: usize = if (s.cap == 0) 4096 else s.cap;
        while (new_cap < end) new_cap *= 2;
        const raw_data = c.realloc(s.data, new_cap) orelse return abi.ERR_OOM;
        s.data = @ptrCast(raw_data);
        const raw_present = c.realloc(s.present, new_cap) orelse return abi.ERR_OOM;
        s.present = @ptrCast(raw_present);
        _ = c.memset(s.present.? + s.cap, 0, new_cap - s.cap);
        s.cap = new_cap;
    }
    var i: usize = 0;
    while (i < len) : (i += 1) {
        const pos: usize = @intCast(offset + i);
        if (pos < s.cap and s.present.?[pos] != 0 and s.data.?[pos] != data.?[i]) return abi.ERR_PARSE;
    }
    if (fin) s.fin_offset = @intCast(end);
    i = 0;
    while (i < len) : (i += 1) {
        const pos: usize = @intCast(offset + i);
        s.data.?[pos] = data.?[i];
        s.present.?[pos] = 1;
    }
    if (end > s.highest) s.highest = end;
    return abi.OK;
}
export fn if_quic_recv_stream_read(stream: ?*QuicRecvStream, out: ?[*]u8, cap: usize, out_len: ?*usize, out_fin: ?*bool) callconv(.c) c_int {
    const s = stream orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var available: usize = 0;
    while (s.read_pos + available < s.highest and s.present.?[s.read_pos + available] != 0) available += 1;
    const take = @min(available, cap);
    if (take > 0) _ = c.memcpy(o, s.data.? + s.read_pos, take);
    s.read_pos += take;
    if (out_len) |p| p.* = take;
    if (out_fin) |p| p.* = s.fin_offset >= 0 and s.read_pos >= @as(usize, @intCast(s.fin_offset));
    return abi.OK;
}
export fn if_quic_recv_stream_contiguous(stream: ?*const QuicRecvStream) callconv(.c) usize {
    const s = stream orelse return 0;
    var n: usize = 0;
    while (s.read_pos + n < s.highest and s.present.?[s.read_pos + n] != 0) n += 1;
    return n;
}

const QpackDynEntry = struct {
    name: ?[*:0]u8 = null,
    value: ?[*:0]u8 = null,
    size: usize = 0,
};
const QpackTable = struct {
    entries: [256]QpackDynEntry = @splat(.{}),
    insert_count: u64 = 0,
    dropped_count: u64 = 0,
    size: usize = 0,
    capacity: usize = 0,
    max_capacity: usize = 0,
    fn deinit(self: *QpackTable) void {
        for (0..256) |i| {
            c.free(self.entries[i].name);
            c.free(self.entries[i].value);
            self.entries[i] = .{};
        }
    }
    fn entryAt(self: *QpackTable, abs_index: u64) ?*QpackDynEntry {
        if (abs_index < self.dropped_count or abs_index >= self.insert_count) return null;
        return &self.entries[@intCast(abs_index % 256)];
    }
    fn evict(self: *QpackTable) void {
        while (self.size > self.capacity and self.dropped_count < self.insert_count) {
            const entry = &self.entries[@intCast(self.dropped_count % 256)];
            self.size -= entry.size;
            c.free(entry.name);
            c.free(entry.value);
            entry.* = .{};
            self.dropped_count += 1;
        }
    }
    fn insert(self: *QpackTable, name: [*:0]const u8, value: [*:0]const u8) bool {
        const entry_size = c.strlen(name) +| c.strlen(value) +| 32;
        if (entry_size > self.capacity) return false;
        while (self.size + entry_size > self.capacity and self.dropped_count < self.insert_count) {
            const old = &self.entries[@intCast(self.dropped_count % 256)];
            self.size -= old.size;
            c.free(old.name);
            c.free(old.value);
            old.* = .{};
            self.dropped_count += 1;
        }
        if (self.insert_count - self.dropped_count >= 256) return false;
        const slot = &self.entries[@intCast(self.insert_count % 256)];
        slot.name = abi.dupeZ(name) orelse return false;
        slot.value = abi.dupeZ(value) orelse {
            c.free(slot.name);
            slot.* = .{};
            return false;
        };
        slot.size = entry_size;
        self.size += entry_size;
        self.insert_count += 1;
        return true;
    }
};
fn qpackTableClone(src: *const QpackTable, out: *QpackTable) bool {
    out.* = .{ .insert_count = src.insert_count, .dropped_count = src.dropped_count, .size = src.size, .capacity = src.capacity, .max_capacity = src.max_capacity };
    for (0..256) |i| {
        if (src.entries[i].name) |name| {
            out.entries[i].name = abi.dupeZ(name) orelse {
                out.deinit();
                return false;
            };
        }
        if (src.entries[i].value) |value| {
            out.entries[i].value = abi.dupeZ(value) orelse {
                out.deinit();
                return false;
            };
        }
        out.entries[i].size = src.entries[i].size;
    }
    return true;
}
const QpackDecoder = struct {
    table: QpackTable = .{},
};
export fn if_qpack_decoder_new(capacity: usize) callconv(.c) ?*QpackDecoder {
    const dec = abi.create(QpackDecoder) orelse return null;
    dec.* = .{};
    dec.table.capacity = @min(capacity, 262144);
    dec.table.max_capacity = @min(capacity, 262144);
    return dec;
}
export fn if_qpack_decoder_destroy(dec: ?*QpackDecoder) callconv(.c) void {
    const d = dec orelse return;
    d.table.deinit();
    c.free(d);
}
export fn if_qpack_decoder_insert_count(dec: ?*const QpackDecoder) callconv(.c) u64 {
    const d = dec orelse return 0;
    return d.table.insert_count;
}
fn qpackDecoderOnEncoderDataInner(dec: ?*QpackDecoder, data: ?[*]const u8, len: usize) c_int {
    const d = dec orelse return abi.ERR_INVALID;
    const bytes = data orelse return if (len == 0) abi.OK else abi.ERR_INVALID;
    var off: usize = 0;
    while (off < len) {
        const first = bytes[off];
        var used: usize = 0;
        if (first & 0xe0 == 0x20) {
            var capacity: u64 = 0;
            if (decodePrefixInt(bytes + off, len - off, 5, &capacity, &used) != abi.OK) return abi.ERR_PARSE;
            off += used;
            if (capacity > d.table.max_capacity) return abi.ERR_PARSE;
            d.table.capacity = @intCast(capacity);
            d.table.evict();
        } else if (first & 0x80 != 0) {
            const is_static = first & 0x40 != 0;
            var index: u64 = 0;
            if (decodePrefixInt(bytes + off, len - off, 6, &index, &used) != abi.OK) return abi.ERR_PARSE;
            off += used;
            var name_copy: ?[*:0]u8 = null;
            if (is_static) {
                if (index >= qpack_static.len) return abi.ERR_PARSE;
                name_copy = abi.dupeZ(qpack_static[@intCast(index)].name);
            } else {
                if (index >= d.table.insert_count - d.table.dropped_count) return abi.ERR_PARSE;
                const entry = d.table.entryAt(d.table.insert_count - 1 - index) orelse return abi.ERR_PARSE;
                name_copy = abi.dupeZ(entry.name.?);
            }
            const name = name_copy orelse return abi.ERR_OOM;
            defer c.free(name);
            var value_used: usize = 0;
            const value = decodeStringOwned(bytes + off, len - off, 7, &value_used) orelse return abi.ERR_PARSE;
            defer c.free(value);
            off += value_used;
            if (!validField(name, value)) return abi.ERR_PARSE;
            if (!d.table.insert(name, value)) return abi.ERR_PARSE;
        } else if (first & 0xc0 == 0x40) {
            var name_used: usize = 0;
            const name = decodeStringOwned(bytes + off, len - off, 5, &name_used) orelse return abi.ERR_PARSE;
            defer c.free(name);
            off += name_used;
            var value_used: usize = 0;
            const value = decodeStringOwned(bytes + off, len - off, 7, &value_used) orelse return abi.ERR_PARSE;
            defer c.free(value);
            off += value_used;
            if (!validField(name, value)) return abi.ERR_PARSE;
            if (!d.table.insert(name, value)) return abi.ERR_PARSE;
        } else if (first & 0xe0 == 0x00) {
            var index: u64 = 0;
            if (decodePrefixInt(bytes + off, len - off, 5, &index, &used) != abi.OK) return abi.ERR_PARSE;
            off += used;
            if (index >= d.table.insert_count - d.table.dropped_count) return abi.ERR_PARSE;
            const entry = d.table.entryAt(d.table.insert_count - 1 - index) orelse return abi.ERR_PARSE;
            const name_copy = abi.dupeZ(entry.name.?) orelse return abi.ERR_OOM;
            defer c.free(name_copy);
            const value_copy = abi.dupeZ(entry.value.?) orelse return abi.ERR_OOM;
            defer c.free(value_copy);
            if (!d.table.insert(name_copy, value_copy)) return abi.ERR_PARSE;
        } else {
            return abi.ERR_PARSE;
        }
    }
    return abi.OK;
}
export fn if_qpack_decoder_on_encoder_data(dec: ?*QpackDecoder, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const d = dec orelse return abi.ERR_INVALID;
    var backup = QpackTable{};
    if (!qpackTableClone(&d.table, &backup)) return abi.ERR_OOM;
    const rc = qpackDecoderOnEncoderDataInner(dec, data, len);
    if (rc != abi.OK) {
        d.table.deinit();
        d.table = backup;
    } else {
        backup.deinit();
    }
    return rc;
}
fn qpackDecodeRequiredInsertCount(encoded: u64, capacity: usize, insert_count: u64) ?u64 {
    if (encoded == 0) return 0;
    const max_entries: u64 = @intCast(capacity / 32);
    if (max_entries == 0) return null;
    const full_range = 2 * max_entries;
    if (encoded > full_range) return null;
    const max_value = insert_count + full_range - 1;
    const max_wrapped = @divTrunc(max_value, full_range) * full_range;
    var ric = max_wrapped + encoded - 1;
    if (ric > max_value) {
        if (ric <= full_range) return null;
        ric -= full_range;
    }
    if (ric == 0) return null;
    return ric;
}
fn qpackDecodeStateInner(dec: ?*QpackDecoder, data: ?[*]const u8, len: usize, stream_id: u64, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize, ack_out: ?[*]u8, ack_cap: usize, ack_len: ?*usize) c_int {
    const d = dec orelse return abi.ERR_INVALID;
    const bytes = data orelse return abi.ERR_INVALID;
    const out_ptr = out_headers orelse return abi.ERR_INVALID;
    out_ptr.* = null;
    if (out_count) |p| p.* = 0;
    if (ack_len) |p| p.* = 0;
    var off: usize = 0;
    var encoded_ric: u64 = 0;
    var used: usize = 0;
    if (decodePrefixInt(bytes, len, 8, &encoded_ric, &used) != abi.OK) return abi.ERR_PARSE;
    off += used;
    if (off >= len) return abi.ERR_PARSE;
    const ric = qpackDecodeRequiredInsertCount(encoded_ric, d.table.max_capacity, d.table.insert_count) orelse return abi.ERR_PARSE;
    if (ric > d.table.insert_count) return abi.ERR_UNSUPPORTED;
    const sign = bytes[off] & 0x80 != 0;
    var delta: u64 = 0;
    if (decodePrefixInt(bytes + off, len - off, 7, &delta, &used) != abi.OK) return abi.ERR_PARSE;
    off += used;
    var base: u64 = 0;
    if (sign) {
        if (delta >= ric) return abi.ERR_PARSE;
        base = ric - delta - 1;
    } else {
        if (delta > 18446744073709551615 - ric) return abi.ERR_PARSE;
        base = ric + delta;
    }
    var headers: ?[*]Net2OwnedHeader = null;
    var count: usize = 0;
    var cap: usize = 0;
    var field_bytes: usize = 0;
    while (off < len) {
        const first = bytes[off];
        var name_owned: ?[*:0]u8 = null;
        var value_owned: ?[*:0]u8 = null;
        if (first & 0x80 != 0) {
            const is_static = first & 0x40 != 0;
            var index: u64 = 0;
            if (decodePrefixInt(bytes + off, len - off, 6, &index, &used) != abi.OK) {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += used;
            if (is_static) {
                if (index >= qpack_static.len) {
                    freeOwned(headers, count);
                    return abi.ERR_PARSE;
                }
                name_owned = abi.dupeZ(qpack_static[@intCast(index)].name);
                value_owned = abi.dupeZ(qpack_static[@intCast(index)].value);
            } else {
                if (index >= base) {
                    freeOwned(headers, count);
                    return abi.ERR_PARSE;
                }
                const entry = d.table.entryAt(base - 1 - index) orelse {
                    freeOwned(headers, count);
                    return abi.ERR_PARSE;
                };
                name_owned = abi.dupeZ(entry.name.?);
                value_owned = abi.dupeZ(entry.value.?);
            }
        } else if (first & 0xc0 == 0x40) {
            const is_static = first & 0x10 != 0;
            var index: u64 = 0;
            if (decodePrefixInt(bytes + off, len - off, 4, &index, &used) != abi.OK) {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += used;
            if (is_static) {
                if (index >= qpack_static.len) {
                    freeOwned(headers, count);
                    return abi.ERR_PARSE;
                }
                name_owned = abi.dupeZ(qpack_static[@intCast(index)].name);
            } else {
                if (index >= base) {
                    freeOwned(headers, count);
                    return abi.ERR_PARSE;
                }
                const entry = d.table.entryAt(base - 1 - index) orelse {
                    freeOwned(headers, count);
                    return abi.ERR_PARSE;
                };
                name_owned = abi.dupeZ(entry.name.?);
            }
            var value_used: usize = 0;
            value_owned = decodeStringOwned(bytes + off, len - off, 7, &value_used);
            if (value_owned == null) {
                c.free(name_owned);
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += value_used;
        } else if (first & 0xe0 == 0x20) {
            var name_used: usize = 0;
            name_owned = decodeStringOwned(bytes + off, len - off, 3, &name_used);
            if (name_owned == null) {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += name_used;
            var value_used: usize = 0;
            value_owned = decodeStringOwned(bytes + off, len - off, 7, &value_used);
            if (value_owned == null) {
                c.free(name_owned);
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += value_used;
        } else if (first & 0xf0 == 0x10) {
            var index: u64 = 0;
            if (decodePrefixInt(bytes + off, len - off, 4, &index, &used) != abi.OK) {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += used;
            const entry = d.table.entryAt(base + index) orelse {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            };
            name_owned = abi.dupeZ(entry.name.?);
            value_owned = abi.dupeZ(entry.value.?);
        } else if (first & 0xf0 == 0x00) {
            var index: u64 = 0;
            if (decodePrefixInt(bytes + off, len - off, 3, &index, &used) != abi.OK) {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += used;
            const entry = d.table.entryAt(base + index) orelse {
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            };
            name_owned = abi.dupeZ(entry.name.?);
            var value_used: usize = 0;
            value_owned = decodeStringOwned(bytes + off, len - off, 7, &value_used);
            if (value_owned == null) {
                c.free(name_owned);
                freeOwned(headers, count);
                return abi.ERR_PARSE;
            }
            off += value_used;
        } else {
            freeOwned(headers, count);
            return abi.ERR_PARSE;
        }
        if (name_owned == null or value_owned == null) {
            c.free(name_owned);
            c.free(value_owned);
            freeOwned(headers, count);
            return abi.ERR_OOM;
        }
        if (!validField(name_owned.?, value_owned.?)) {
            c.free(name_owned);
            c.free(value_owned);
            freeOwned(headers, count);
            return abi.ERR_PARSE;
        }
        field_bytes += c.strlen(name_owned.?) + c.strlen(value_owned.?) + 32;
        if (count >= 1024 or field_bytes > 1048576) {
            c.free(name_owned);
            c.free(value_owned);
            freeOwned(headers, count);
            return abi.ERR_PARSE;
        }
        if (count == cap) {
            const new_cap = if (cap == 0) 16 else cap * 2;
            const raw = c.realloc(headers, new_cap * @sizeOf(Net2OwnedHeader)) orelse {
                c.free(name_owned);
                c.free(value_owned);
                freeOwned(headers, count);
                return abi.ERR_OOM;
            };
            headers = @ptrCast(@alignCast(raw));
            cap = new_cap;
        }
        headers.?[count] = .{ .name = name_owned, .value = value_owned };
        count += 1;
    }
    out_ptr.* = headers;
    if (out_count) |p| p.* = count;
    if (ric > 0 and ack_out != null) {
        var w = Writer{ .out = ack_out, .cap = ack_cap };
        encodePrefixInt(&w, stream_id, 7, 0x80);
        var written: usize = 0;
        if (w.finish(&written) != abi.OK) return abi.ERR_INVALID;
        if (ack_len) |p| p.* = written;
    }
    return abi.OK;
}
export fn if_qpack_decode_state(dec: ?*QpackDecoder, data: ?[*]const u8, len: usize, stream_id: u64, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize, ack_out: ?[*]u8, ack_cap: usize, ack_len: ?*usize) callconv(.c) c_int {
    const d = dec orelse return abi.ERR_INVALID;
    var backup = QpackTable{};
    if (!qpackTableClone(&d.table, &backup)) return abi.ERR_OOM;
    const rc = qpackDecodeStateInner(dec, data, len, stream_id, out_headers, out_count, ack_out, ack_cap, ack_len);
    if (rc != abi.OK) {
        d.table.deinit();
        d.table = backup;
    } else {
        backup.deinit();
    }
    return rc;
}
const QpackBlockedStream = struct { id: u64 = 0, ric: u64 = 0, used: bool = false };
const QpackEncoder = struct {
    table: QpackTable = .{},
    known_received: u64 = 0,
    capacity_sent: bool = false,
    blocked_limit: u64 = 18446744073709551615,
    blocked_encodes: u64 = 0,
    blocked_streams: [64]QpackBlockedStream = @splat(.{}),
};
fn qpackBlockedPrune(e: *QpackEncoder) void {
    for (&e.blocked_streams) |*b| {
        if (b.used and b.ric <= e.known_received) b.used = false;
    }
}
fn qpackBlockedCount(e: *QpackEncoder) u64 {
    qpackBlockedPrune(e);
    var n: u64 = e.blocked_encodes;
    for (&e.blocked_streams) |*b| {
        if (b.used) n +|= 1;
    }
    return n;
}
fn qpackBlockedAtLimit(e: *QpackEncoder, stream_id: u64, has_stream: bool) bool {
    if (has_stream) {
        qpackBlockedPrune(e);
        for (&e.blocked_streams) |*b| {
            if (b.used and b.id == stream_id) return false;
        }
    }
    return qpackBlockedCount(e) >= e.blocked_limit;
}
fn qpackBlockedRecord(e: *QpackEncoder, stream_id: u64, has_stream: bool, ric: u64) void {
    if (!has_stream) {
        e.blocked_encodes +|= 1;
        return;
    }
    qpackBlockedPrune(e);
    var free_slot: ?*QpackBlockedStream = null;
    for (&e.blocked_streams) |*b| {
        if (b.used and b.id == stream_id) {
            b.ric = @max(b.ric, ric);
            return;
        }
        if (!b.used and free_slot == null) free_slot = b;
    }
    if (free_slot) |b| {
        b.* = .{ .id = stream_id, .ric = ric, .used = true };
    } else {
        e.blocked_encodes +|= 1;
    }
}
export fn if_qpack_encoder_new(capacity: usize) callconv(.c) ?*QpackEncoder {
    const enc = abi.create(QpackEncoder) orelse return null;
    enc.* = .{};
    enc.table.capacity = @min(capacity, 262144);
    enc.table.max_capacity = capacity;
    return enc;
}
export fn if_qpack_encoder_set_capacity(enc: ?*QpackEncoder, peer_capacity: usize, use_capacity: usize) callconv(.c) c_int {
    const e = enc orelse return abi.ERR_INVALID;
    const next_capacity = @min(peer_capacity, @min(use_capacity, 262144));
    if (e.table.max_capacity == peer_capacity and e.table.capacity == next_capacity) return abi.OK;
    e.table.max_capacity = peer_capacity;
    e.table.capacity = next_capacity;
    e.table.evict();
    e.capacity_sent = false;
    return abi.OK;
}
export fn if_qpack_encoder_set_blocked_limit(enc: ?*QpackEncoder, limit: u64) callconv(.c) c_int {
    const e = enc orelse return abi.ERR_INVALID;
    e.blocked_limit = limit;
    return abi.OK;
}
export fn if_qpack_encoder_destroy(enc: ?*QpackEncoder) callconv(.c) void {
    const e = enc orelse return;
    e.table.deinit();
    c.free(e);
}
fn qpackEncoderOnDecoderDataInner(enc: ?*QpackEncoder, data: ?[*]const u8, len: usize) c_int {
    const e = enc orelse return abi.ERR_INVALID;
    const bytes = data orelse return if (len == 0) abi.OK else abi.ERR_INVALID;
    var off: usize = 0;
    while (off < len) {
        const first = bytes[off];
        var value: u64 = 0;
        var used: usize = 0;
        if (first & 0x80 != 0) {
            if (decodePrefixInt(bytes + off, len - off, 7, &value, &used) != abi.OK) return abi.ERR_PARSE;
            for (&e.blocked_streams) |*b| {
                if (b.used and b.id == value) b.used = false;
            }
            e.known_received = e.table.insert_count;
        } else if (first & 0xc0 == 0x40) {
            if (decodePrefixInt(bytes + off, len - off, 6, &value, &used) != abi.OK) return abi.ERR_PARSE;
        } else if (first & 0xc0 == 0x00) {
            if (decodePrefixInt(bytes + off, len - off, 6, &value, &used) != abi.OK) return abi.ERR_PARSE;
            if (value == 0) return abi.ERR_PARSE;
            e.known_received = @min(e.table.insert_count, e.known_received +| value);
        } else {
            return abi.ERR_PARSE;
        }
        off += used;
    }
    return abi.OK;
}
export fn if_qpack_encoder_on_decoder_data(enc: ?*QpackEncoder, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const e = enc orelse return abi.ERR_INVALID;
    const saved_known = e.known_received;
    const saved_blocked = e.blocked_streams;
    const rc = qpackEncoderOnDecoderDataInner(enc, data, len);
    if (rc != abi.OK) {
        e.known_received = saved_known;
        e.blocked_streams = saved_blocked;
    } else {
        qpackBlockedPrune(e);
        if (e.known_received >= e.table.insert_count) {
            e.blocked_encodes = 0;
            e.blocked_streams = @splat(.{});
        }
    }
    return rc;
}
fn qpackEncodeStateInner(enc: ?*QpackEncoder, headers: ?[*]const Net2Header, count: usize, use_huffman: bool, out: ?[*]u8, cap: usize, out_len: ?*usize, stream_out: ?[*]u8, stream_cap: usize, stream_len: ?*usize, stream_id: u64, has_stream: bool) callconv(.c) c_int {
    const e = enc orelse return abi.ERR_INVALID;
    if (count > 0 and headers == null) return abi.ERR_INVALID;
    const hs = if (headers) |h| h else &[_]Net2Header{};
    var stream_writer = Writer{ .out = stream_out, .cap = stream_cap };
    if (!e.capacity_sent) {
        encodePrefixInt(&stream_writer, e.table.capacity, 5, 0x20);
        e.capacity_sent = true;
    }
    var referenced: [256]i64 = @splat(-1);
    var name_referenced: [256]i64 = @splat(-1);
    var static_exact: [256]i64 = @splat(-1);
    var static_name: [256]i64 = @splat(-1);
    if (count > 256) return abi.ERR_INVALID;
    for (0..count) |i| {
        const name = hs[i].name orelse return abi.ERR_INVALID;
        const value = hs[i].value orelse return abi.ERR_INVALID;
        if (!validField(name, value)) return abi.ERR_INVALID;
        var j: usize = 0;
        while (j < qpack_static.len) : (j += 1) {
            if (c.strcmp(qpack_static[j].name, name) == 0) {
                if (static_name[i] < 0) static_name[i] = @intCast(j);
                if (c.strcmp(qpack_static[j].value, value) == 0) {
                    static_exact[i] = @intCast(j);
                    break;
                }
            }
        }
        if (static_exact[i] >= 0 and !hs[i].never_index) continue;
        var abs = e.table.dropped_count;
        while (abs < e.table.insert_count) : (abs += 1) {
            const entry = e.table.entryAt(abs) orelse continue;
            if (c.strcmp(entry.name.?, name) == 0) {
                if (name_referenced[i] < 0) name_referenced[i] = @intCast(abs);
                if (c.strcmp(entry.value.?, value) == 0) {
                    referenced[i] = @intCast(abs);
                    break;
                }
            }
        }
        if (qpackBlockedAtLimit(e, stream_id, has_stream)) {
            if (referenced[i] >= 0 and @as(u64, @intCast(referenced[i])) >= e.known_received) referenced[i] = -1;
            if (name_referenced[i] >= 0 and @as(u64, @intCast(name_referenced[i])) >= e.known_received) name_referenced[i] = -1;
        }
        if (referenced[i] >= 0) continue;
        if (hs[i].never_index) continue;
        if (!qpackBlockedAtLimit(e, stream_id, has_stream) and e.table.insert(name, value)) {
            referenced[i] = @intCast(e.table.insert_count - 1);
            if (static_name[i] >= 0) {
                encodePrefixInt(&stream_writer, @intCast(static_name[i]), 6, 0xc0);
                qpackStringWrite(&stream_writer, value, c.strlen(value), use_huffman, 7, 0);
            } else if (name_referenced[i] >= 0) {
                const rel = e.table.insert_count - 2 - @as(u64, @intCast(name_referenced[i]));
                encodePrefixInt(&stream_writer, rel, 6, 0x80);
                qpackStringWrite(&stream_writer, value, c.strlen(value), use_huffman, 7, 0);
            } else {
                qpackStringWrite(&stream_writer, name, c.strlen(name), use_huffman, 5, 0x40);
                qpackStringWrite(&stream_writer, value, c.strlen(value), use_huffman, 7, 0);
            }
        }
    }
    var ric: u64 = 0;
    for (0..count) |i| {
        if (referenced[i] >= 0) ric = @max(ric, @as(u64, @intCast(referenced[i])) + 1);
        if (referenced[i] < 0 and name_referenced[i] >= 0 and static_name[i] < 0) ric = @max(ric, @as(u64, @intCast(name_referenced[i])) + 1);
    }
    const base = ric;
    var w = Writer{ .out = out, .cap = cap };
    const max_entries: u64 = @intCast(e.table.max_capacity / 32);
    const encoded_ric: u64 = if (ric == 0 or max_entries == 0) 0 else (ric % (2 * max_entries)) + 1;
    encodePrefixInt(&w, encoded_ric, 8, 0);
    encodePrefixInt(&w, 0, 7, 0);
    for (0..count) |i| {
        const name = hs[i].name.?;
        const value = hs[i].value.?;
        if (referenced[i] >= 0 and @as(u64, @intCast(referenced[i])) < e.table.dropped_count) referenced[i] = -1;
        if (name_referenced[i] >= 0 and @as(u64, @intCast(name_referenced[i])) < e.table.dropped_count) name_referenced[i] = -1;
        if (static_exact[i] >= 0 and !hs[i].never_index) {
            encodePrefixInt(&w, @intCast(static_exact[i]), 6, 0xc0);
        } else if (referenced[i] >= 0) {
            const rel = base - 1 - @as(u64, @intCast(referenced[i]));
            encodePrefixInt(&w, rel, 6, 0x80);
        } else if (static_name[i] >= 0) {
            const prefix_base: u8 = 0x50 | (if (hs[i].never_index) @as(u8, 0x20) else 0);
            encodePrefixInt(&w, @intCast(static_name[i]), 4, prefix_base);
            qpackStringWrite(&w, value, c.strlen(value), use_huffman, 7, 0);
        } else if (name_referenced[i] >= 0) {
            const rel = base - 1 - @as(u64, @intCast(name_referenced[i]));
            const prefix_base: u8 = 0x40 | (if (hs[i].never_index) @as(u8, 0x20) else 0);
            encodePrefixInt(&w, rel, 4, prefix_base);
            qpackStringWrite(&w, value, c.strlen(value), use_huffman, 7, 0);
        } else {
            const prefix_base: u8 = 0x20 | (if (hs[i].never_index) @as(u8, 0x10) else 0);
            qpackStringWrite(&w, name, c.strlen(name), use_huffman, 3, prefix_base);
            qpackStringWrite(&w, value, c.strlen(value), use_huffman, 7, 0);
        }
    }
    if (ric > e.known_received) qpackBlockedRecord(e, stream_id, has_stream, ric);
    var stream_written: usize = 0;
    if (stream_writer.finish(&stream_written) != abi.OK) return abi.ERR_INVALID;
    if (stream_len) |p| p.* = stream_written;
    return w.finish(out_len);
}

fn qpackEncodeStateCommon(enc: ?*QpackEncoder, headers: ?[*]const Net2Header, count: usize, use_huffman: bool, out: ?[*]u8, cap: usize, out_len: ?*usize, stream_out: ?[*]u8, stream_cap: usize, stream_len: ?*usize, stream_id: u64, has_stream: bool) c_int {
    const e = enc orelse return abi.ERR_INVALID;
    var backup = QpackTable{};
    if (!qpackTableClone(&e.table, &backup)) return abi.ERR_OOM;
    const saved_capacity_sent = e.capacity_sent;
    const saved_blocked_encodes = e.blocked_encodes;
    const saved_blocked_streams = e.blocked_streams;
    const rc = qpackEncodeStateInner(enc, headers, count, use_huffman, out, cap, out_len, stream_out, stream_cap, stream_len, stream_id, has_stream);
    if (rc != abi.OK) {
        e.table.deinit();
        e.table = backup;
        e.capacity_sent = saved_capacity_sent;
        e.blocked_encodes = saved_blocked_encodes;
        e.blocked_streams = saved_blocked_streams;
        if (out_len) |p| p.* = 0;
        if (stream_len) |p| p.* = 0;
    } else {
        backup.deinit();
    }
    return rc;
}
export fn if_qpack_encode_state(enc: ?*QpackEncoder, headers: ?[*]const Net2Header, count: usize, use_huffman: bool, out: ?[*]u8, cap: usize, out_len: ?*usize, stream_out: ?[*]u8, stream_cap: usize, stream_len: ?*usize) callconv(.c) c_int {
    return qpackEncodeStateCommon(enc, headers, count, use_huffman, out, cap, out_len, stream_out, stream_cap, stream_len, 0, false);
}
export fn if_qpack_encode_state_stream(enc: ?*QpackEncoder, headers: ?[*]const Net2Header, count: usize, use_huffman: bool, out: ?[*]u8, cap: usize, out_len: ?*usize, stream_out: ?[*]u8, stream_cap: usize, stream_len: ?*usize, stream_id: u64) callconv(.c) c_int {
    return qpackEncodeStateCommon(enc, headers, count, use_huffman, out, cap, out_len, stream_out, stream_cap, stream_len, stream_id, true);
}
const DynBuf = struct {
    ptr: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    fn appendCapped(self: *DynBuf, data: [*]const u8, n: usize, max_len: usize) bool {
        if (n > max_len or self.len > max_len - n) return false;
        return self.append(data, n);
    }
    fn append(self: *DynBuf, data: [*]const u8, n: usize) bool {
        if (n == 0) return true;
        if (n > 268435456 or self.len > 268435456 - n) return false;
        if (self.len + n > self.cap) {
            var new_cap: usize = if (self.cap == 0) 4096 else self.cap;
            while (new_cap < self.len + n) new_cap *= 2;
            const raw = c.realloc(self.ptr, new_cap) orelse return false;
            self.ptr = @ptrCast(raw);
            self.cap = new_cap;
        }
        _ = c.memcpy(self.ptr.? + self.len, data, n);
        self.len += n;
        return true;
    }
    fn appendByte(self: *DynBuf, b: u8) bool {
        return self.append(@ptrCast(&b), 1);
    }
    fn deinit(self: *DynBuf) void {
        c.free(self.ptr);
        self.* = .{};
    }
    fn compact(self: *DynBuf) void {
        if (self.cap <= 65536) return;
        if (self.len == 0) {
            c.free(self.ptr);
            self.ptr = null;
            self.cap = 0;
            return;
        }
        if (self.len > self.cap / 4) return;
        var new_cap: usize = 4096;
        while (new_cap < self.len) new_cap *= 2;
        if (new_cap >= self.cap) return;
        const raw = c.realloc(self.ptr, new_cap) orelse return;
        self.ptr = @ptrCast(raw);
        self.cap = new_cap;
    }
};
fn nowUs() u64 {
    var ts: c.Timespec = undefined;
    _ = c.clock_gettime(1, &ts);
    return @as(u64, @intCast(ts.sec)) * 1000000 + @as(u64, @intCast(@divTrunc(ts.nsec, 1000)));
}
const TransportParams = struct {
    original_dcid: [20]u8 = @splat(0),
    original_dcid_len: usize = 0,
    has_original_dcid: bool = false,
    initial_scid: [20]u8 = @splat(0),
    initial_scid_len: usize = 0,
    has_initial_scid: bool = false,
    retry_scid: [20]u8 = @splat(0),
    retry_scid_len: usize = 0,
    has_retry_scid: bool = false,
    max_idle_timeout_ms: u64 = 0,
    max_udp_payload: u64 = 65527,
    initial_max_data: u64 = 0,
    initial_max_stream_data_bidi_local: u64 = 0,
    initial_max_stream_data_bidi_remote: u64 = 0,
    initial_max_stream_data_uni: u64 = 0,
    initial_max_streams_bidi: u64 = 0,
    initial_max_streams_uni: u64 = 0,
    ack_delay_exponent: u64 = 3,
    max_ack_delay_ms: u64 = 25,
    active_cid_limit: u64 = 2,
    max_datagram_frame_size: u64 = 0,
    disable_active_migration: bool = false,
    stateless_reset_token: [16]u8 = @splat(0),
    has_stateless_reset_token: bool = false,
    preferred_ipv4: [4]u8 = @splat(0),
    preferred_ipv4_port: u16 = 0,
    preferred_ipv6: [16]u8 = @splat(0),
    preferred_ipv6_port: u16 = 0,
    preferred_cid: [20]u8 = @splat(0),
    preferred_cid_len: usize = 0,
    preferred_reset_token: [16]u8 = @splat(0),
    has_preferred_address: bool = false,
    chosen_version: u32 = 0,
    has_version_info: bool = false,
};
fn tpWriteVarint(buf: *DynBuf, id: u64, value: u64) bool {
    var tmp: [16]u8 = undefined;
    var w = Writer{ .out = &tmp, .cap = tmp.len };
    if (!varintWrite(&w, id)) return false;
    var vtmp: [8]u8 = undefined;
    var vw = Writer{ .out = &vtmp, .cap = vtmp.len };
    if (!varintWrite(&vw, value)) return false;
    if (!varintWrite(&w, vw.len)) return false;
    return buf.append(&tmp, w.len) and buf.append(&vtmp, vw.len);
}
fn tpWriteBytes(buf: *DynBuf, id: u64, data: [*]const u8, len: usize) bool {
    var tmp: [16]u8 = undefined;
    var w = Writer{ .out = &tmp, .cap = tmp.len };
    if (!varintWrite(&w, id)) return false;
    if (!varintWrite(&w, len)) return false;
    return buf.append(&tmp, w.len) and buf.append(data, len);
}
fn encodeTransportParams(params: *const TransportParams, is_server: bool, out: *DynBuf) bool {
    if (is_server and params.has_original_dcid) {
        if (!tpWriteBytes(out, 0x00, &params.original_dcid, params.original_dcid_len)) return false;
    }
    if (!tpWriteVarint(out, 0x01, params.max_idle_timeout_ms)) return false;
    if (!tpWriteVarint(out, 0x03, params.max_udp_payload)) return false;
    if (!tpWriteVarint(out, 0x04, params.initial_max_data)) return false;
    if (!tpWriteVarint(out, 0x05, params.initial_max_stream_data_bidi_local)) return false;
    if (!tpWriteVarint(out, 0x06, params.initial_max_stream_data_bidi_remote)) return false;
    if (!tpWriteVarint(out, 0x07, params.initial_max_stream_data_uni)) return false;
    if (!tpWriteVarint(out, 0x08, params.initial_max_streams_bidi)) return false;
    if (!tpWriteVarint(out, 0x09, params.initial_max_streams_uni)) return false;
    if (!tpWriteVarint(out, 0x0a, params.ack_delay_exponent)) return false;
    if (!tpWriteVarint(out, 0x0b, params.max_ack_delay_ms)) return false;
    if (is_server and params.has_stateless_reset_token) {
        if (!tpWriteBytes(out, 0x02, &params.stateless_reset_token, 16)) return false;
    }
    if (params.disable_active_migration) {
        if (!tpWriteBytes(out, 0x0c, @ptrCast(&[_]u8{0}), 0)) return false;
    }
    if (is_server and params.has_preferred_address) {
        var pref: [4 + 2 + 16 + 2 + 1 + 20 + 16]u8 = undefined;
        var pp: usize = 0;
        _ = c.memcpy(pref[pp..].ptr, &params.preferred_ipv4, 4);
        pp += 4;
        pref[pp] = @truncate(params.preferred_ipv4_port >> 8);
        pref[pp + 1] = @truncate(params.preferred_ipv4_port);
        pp += 2;
        _ = c.memcpy(pref[pp..].ptr, &params.preferred_ipv6, 16);
        pp += 16;
        pref[pp] = @truncate(params.preferred_ipv6_port >> 8);
        pref[pp + 1] = @truncate(params.preferred_ipv6_port);
        pp += 2;
        pref[pp] = @truncate(params.preferred_cid_len);
        pp += 1;
        if (params.preferred_cid_len > 0) _ = c.memcpy(pref[pp..].ptr, &params.preferred_cid, params.preferred_cid_len);
        pp += params.preferred_cid_len;
        _ = c.memcpy(pref[pp..].ptr, &params.preferred_reset_token, 16);
        pp += 16;
        if (!tpWriteBytes(out, 0x0d, &pref, pp)) return false;
    }
    if (!tpWriteVarint(out, 0x0e, params.active_cid_limit)) return false;
    if (params.has_initial_scid) {
        if (!tpWriteBytes(out, 0x0f, &params.initial_scid, params.initial_scid_len)) return false;
    }
    if (is_server and params.has_retry_scid) {
        if (!tpWriteBytes(out, 0x10, &params.retry_scid, params.retry_scid_len)) return false;
    }
    if (params.max_datagram_frame_size > 0) {
        if (!tpWriteVarint(out, 0x20, params.max_datagram_frame_size)) return false;
    }
    const version_info = [12]u8{ 0, 0, 0, 1, 0, 0, 0, 1, 0x1a, 0x2a, 0x3a, 0x4a };
    if (!tpWriteBytes(out, 0x11, &version_info, version_info.len)) return false;
    if (!tpWriteBytes(out, 27, @ptrCast(&[_]u8{0}), 1)) return false;
    return true;
}
fn parseTransportParams(data: [*]const u8, len: usize, params: *TransportParams) bool {
    params.* = .{};
    var pos: usize = 0;
    var seen: [64]bool = @splat(false);
    while (pos < len) {
        var id: u64 = 0;
        var used: usize = 0;
        if (varintDecode(data + pos, len - pos, &id, &used) != abi.OK) return false;
        pos += used;
        var value_len: u64 = 0;
        if (varintDecode(data + pos, len - pos, &value_len, &used) != abi.OK) return false;
        pos += used;
        if (value_len > len - pos) return false;
        const value = data + pos;
        const vlen: usize = @intCast(value_len);
        if (id < 64) {
            if (seen[@intCast(id)]) return false;
            seen[@intCast(id)] = true;
        }
        const read_varint = struct {
            fn f(v: [*]const u8, n: usize, out: *u64) bool {
                var u: usize = 0;
                if (varintDecode(v, n, out, &u) != abi.OK) return false;
                return u == n;
            }
        }.f;
        switch (id) {
            0x00 => {
                if (vlen > 20) return false;
                _ = c.memcpy(&params.original_dcid, value, vlen);
                params.original_dcid_len = vlen;
                params.has_original_dcid = true;
            },
            0x01 => if (!read_varint(value, vlen, &params.max_idle_timeout_ms)) return false,
            0x02 => {
                if (vlen != 16) return false;
                _ = c.memcpy(&params.stateless_reset_token, value, 16);
                params.has_stateless_reset_token = true;
            },
            0x03 => {
                if (!read_varint(value, vlen, &params.max_udp_payload)) return false;
                if (params.max_udp_payload < 1200) return false;
            },
            0x04 => if (!read_varint(value, vlen, &params.initial_max_data)) return false,
            0x05 => if (!read_varint(value, vlen, &params.initial_max_stream_data_bidi_local)) return false,
            0x06 => if (!read_varint(value, vlen, &params.initial_max_stream_data_bidi_remote)) return false,
            0x07 => if (!read_varint(value, vlen, &params.initial_max_stream_data_uni)) return false,
            0x08 => if (!read_varint(value, vlen, &params.initial_max_streams_bidi)) return false,
            0x09 => if (!read_varint(value, vlen, &params.initial_max_streams_uni)) return false,
            0x0a => {
                if (!read_varint(value, vlen, &params.ack_delay_exponent)) return false;
                if (params.ack_delay_exponent > 20) return false;
            },
            0x0b => {
                if (!read_varint(value, vlen, &params.max_ack_delay_ms)) return false;
                if (params.max_ack_delay_ms >= 16384) return false;
            },
            0x0c => {
                if (vlen != 0) return false;
                params.disable_active_migration = true;
            },
            0x0d => {
                if (vlen < 4 + 2 + 16 + 2 + 1 + 16) return false;
                _ = c.memcpy(&params.preferred_ipv4, value, 4);
                params.preferred_ipv4_port = (@as(u16, value[4]) << 8) | value[5];
                _ = c.memcpy(&params.preferred_ipv6, value + 6, 16);
                params.preferred_ipv6_port = (@as(u16, value[22]) << 8) | value[23];
                const cid_len = value[24];
                if (cid_len > 20 or vlen != 25 + cid_len + 16) return false;
                if (cid_len > 0) _ = c.memcpy(&params.preferred_cid, value + 25, cid_len);
                params.preferred_cid_len = cid_len;
                _ = c.memcpy(&params.preferred_reset_token, value + 25 + cid_len, 16);
                params.has_preferred_address = true;
            },
            0x0e => {
                if (!read_varint(value, vlen, &params.active_cid_limit)) return false;
                if (params.active_cid_limit < 2) return false;
            },
            0x0f => {
                if (vlen > 20) return false;
                _ = c.memcpy(&params.initial_scid, value, vlen);
                params.initial_scid_len = vlen;
                params.has_initial_scid = true;
            },
            0x10 => {
                if (vlen > 20) return false;
                _ = c.memcpy(&params.retry_scid, value, vlen);
                params.retry_scid_len = vlen;
                params.has_retry_scid = true;
            },
            0x20 => if (!read_varint(value, vlen, &params.max_datagram_frame_size)) return false,
            0x11 => {
                if (vlen < 4 or vlen % 4 != 0) return false;
                params.chosen_version = (@as(u32, value[0]) << 24) | (@as(u32, value[1]) << 16) | (@as(u32, value[2]) << 8) | value[3];
                params.has_version_info = true;
            },
            else => {},
        }
        pos += vlen;
    }
    return pos == len;
}
const SentItem = struct {
    kind: u8 = 0,
    stream_id: u64 = 0,
    offset: u64 = 0,
    len: usize = 0,
    fin: bool = false,
};
const SentRecord = struct {
    level: u8 = 0,
    pn: u64 = 0,
    sent_us: u64 = 0,
    bytes: usize = 0,
    ack_eliciting: bool = false,
    items: [16]SentItem = @splat(.{}),
    item_count: usize = 0,
    active: bool = false,
    early: bool = false,
};
const QuicStreamState = struct {
    id: u64 = 0,
    used: bool = false,
    send_buf: DynBuf = .{},
    send_next: usize = 0,
    send_high_water: usize = 0,
    send_base: u64 = 0,
    send_acked: u64 = 0,
    send_acked_ranges: [32][2]u64 = @splat(@splat(0)),
    send_fin: bool = false,
    send_fin_sent: bool = false,
    send_fin_acked: bool = false,
    send_window: u64 = 0,
    send_blocked_sent: bool = false,
    recv: ?*QuicRecvStream = null,
    recv_window: u64 = 1048576,
    recv_advertised: u64 = 1048576,
    reset_sent: bool = false,
    reset_recv: bool = false,
    stop_sending_sent: bool = false,
    h3_kind: u8 = 0,
    h3_buf: DynBuf = .{},
    h3_pos: usize = 0,
    h3_headers: ?[*]Net2OwnedHeader = null,
    h3_header_count: usize = 0,
    h3_trailers: ?[*]Net2OwnedHeader = null,
    h3_trailer_count: usize = 0,
    h3_body: DynBuf = .{},
    h3_headers_done: bool = false,
    h3_done: bool = false,
    h3_blocked_payload: DynBuf = .{},
    h3_push_id: u64 = 0,
    h3_info_headers: ?[*]Net2OwnedHeader = null,
    h3_info_header_count: usize = 0,
    h3_request_taken: bool = false,
    h3_data_remaining: u64 = 0,
    h3_data_active: bool = false,
    h3_discard_body: bool = false,
    early_sent_upto: usize = 0,
    early_fin_sent: bool = false,
};
const CidEntry = struct {
    seq: u64 = 0,
    cid: [20]u8 = @splat(0),
    cid_len: usize = 0,
    reset_token: [16]u8 = @splat(0),
    active: bool = false,
    retired: bool = false,
    pending_send: bool = false,
    retire_prior_to: u64 = 0,
};
const PathState = struct {
    addr: [128]u8 = @splat(0),
    addr_len: usize = 0,
    has_addr: bool = false,
    validated: bool = false,
    bytes_received: u64 = 0,
    bytes_sent: u64 = 0,
    challenge_data: [8]u8 = @splat(0),
    challenge_pending: bool = false,
    challenge_outstanding: bool = false,
    challenge_sent_us: u64 = 0,
    challenge_attempts: u32 = 0,
    response_pending: bool = false,
    response_data: [8]u8 = @splat(0),
    peer_cid_seq: u64 = 0,
    has_peer_cid_seq: bool = false,
    passive: bool = false,
};
pub const QuicConn = struct {
    is_server: bool = false,
    dcid: [20]u8 = @splat(0),
    dcid_len: usize = 0,
    scid: [20]u8 = @splat(0),
    scid_len: usize = 0,
    original_dcid: [20]u8 = @splat(0),
    original_dcid_len: usize = 0,
    peer_scid: [20]u8 = @splat(0),
    peer_scid_len: usize = 0,
    token: DynBuf = .{},
    require_retry: bool = false,
    retry_sent: bool = false,
    retry_token_expected: [32]u8 = @splat(0),
    address_validated: bool = false,
    bytes_received: u64 = 0,
    bytes_sent: u64 = 0,
    tls_client: ?*tls.QuicTlsClient = null,
    tls_server: ?*tls.TlsServerCore = null,
    local_tp: TransportParams = .{},
    peer_tp: TransportParams = .{},
    have_peer_tp: bool = false,
    send_keys: [3]QuicKeys = undefined,
    recv_keys: [3]QuicKeys = undefined,
    have_send_keys: [3]bool = @splat(false),
    have_recv_keys: [3]bool = @splat(false),
    send_secret_app: [64]u8 = @splat(0),
    recv_secret_app: [64]u8 = @splat(0),
    next_send_secret_app: [64]u8 = @splat(0),
    next_recv_secret_app: [64]u8 = @splat(0),
    app_hash_alg: u8 = 0,
    app_aead_kind: u8 = 0,
    key_phase: bool = false,
    recv_key_phase: bool = false,
    pn_next: [3]u64 = @splat(0),
    largest_recv: [3]u64 = @splat(0),
    have_largest_recv: [3]bool = @splat(false),
    ack_trackers: [3]?*QuicAckTracker = @splat(null),
    sender: ?*QuicSender = null,
    crypto_send: [3]DynBuf = @splat(.{}),
    crypto_send_next: [3]usize = @splat(0),
    crypto_send_base: [3]u64 = @splat(0),
    crypto_send_acked: [3]u64 = @splat(0),
    crypto_acked_ranges: [3][32][2]u64 = @splat(@splat(@splat(0))),
    crypto_recv: [3]?*QuicRecvStream = @splat(null),
    crypto_processed: [3]usize = @splat(0),
    streams: [128]QuicStreamState = @splat(.{}),
    next_bidi_stream: u64 = 0,
    next_uni_stream: u64 = 2,
    peer_max_data: u64 = 0,
    conn_send_used: u64 = 0,
    conn_recv_advertised: u64 = 16777216,
    conn_recv_consumed: u64 = 0,
    max_data_pending: bool = false,
    max_streams_bidi_pending: bool = false,
    max_streams_uni_pending: bool = false,
    peer_max_streams_bidi: u64 = 0,
    peer_max_streams_uni: u64 = 0,
    sent_records: [512]SentRecord = @splat(.{}),
    sent_record_dropped: u64 = 0,
    handshake_done: bool = false,
    handshake_done_pending: bool = false,
    handshake_done_acked: bool = false,
    ping_pending: bool = false,
    close_pending: bool = false,
    close_sent: bool = false,
    closed: bool = false,
    close_error: u64 = 0,
    close_reason: [128]u8 = @splat(0),
    close_reason_len: usize = 0,
    path_challenge_pending: bool = false,
    path_challenge_data: [8]u8 = @splat(0),
    path_response_pending: bool = false,
    path_response_data: [8]u8 = @splat(0),
    new_cid_pending: bool = false,
    new_cid_seq: u64 = 1,
    extra_cid: [20]u8 = @splat(0),
    extra_cid_len: usize = 0,
    pending_frames: DynBuf = .{},
    pending_frames_dropped: u64 = 0,
    ack_range_dropped: u64 = 0,
    pending_datagram: DynBuf = .{},
    datagram_send: DynBuf = .{},
    datagram_send_lens: [64]usize = @splat(0),
    datagram_send_count: usize = 0,
    datagram_recv: DynBuf = .{},
    datagram_recv_lens: [64]usize = @splat(0),
    datagram_recv_count: usize = 0,
    last_activity_us: u64 = 0,
    created_us: u64 = 0,
    app_crypto_nst_count: u64 = 0,
    early_send_keys: QuicKeys = undefined,
    early_recv_keys: QuicKeys = undefined,
    have_early_send_keys: bool = false,
    have_early_recv_keys: bool = false,
    early_data_state: u8 = 0,
    early_bytes_sent: u64 = 0,
    early_bytes_received: u64 = 0,
    resumed: bool = false,
    pending_early: DynBuf = .{},
    pending_early_lens: [16]usize = @splat(0),
    pending_early_count: usize = 0,
    pending_packets: DynBuf = .{},
    pending_packet_lens: [16]usize = @splat(0),
    pending_packet_count: usize = 0,
    replaying_pending: bool = false,
    local_cids: [16]CidEntry = @splat(.{}),
    peer_cids: [16]CidEntry = @splat(.{}),
    next_local_cid_seq: u64 = 1,
    retire_cid_pending: [16]u64 = @splat(0),
    retire_cid_count: usize = 0,
    peer_cid_retire_prior_to: u64 = 0,
    current_path: PathState = .{ .validated = true },
    candidate_path: PathState = .{},
    has_candidate_path: bool = false,
    migration_state: u8 = 0,
    spin_bit: bool = false,
    peer_spin_bit: bool = false,
    largest_recv_spin_pn: u64 = 0,
    stateless_reset_received: bool = false,
    server_flags: u32 = 0,
    ech_config_list: ?[*]u8 = null,
    ech_config_list_len: usize = 0,
    ech_priv: [32]u8 = @splat(0),
    have_ech_priv: bool = false,
    ech_retry_configs: ?[*]u8 = null,
    ech_retry_configs_len: usize = 0,
    current_feed_path: u8 = 0,
    early_reject_handled: bool = false,
    fn streamById(self: *QuicConn, id: u64, create: bool) ?*QuicStreamState {
        for (0..self.streams.len) |i| {
            if (self.streams[i].used and self.streams[i].id == id) return &self.streams[i];
        }
        if (!create) return null;
        for (0..self.streams.len) |i| {
            if (!self.streams[i].used) {
                self.streams[i] = .{};
                self.streams[i].used = true;
                self.streams[i].id = id;
                self.streams[i].recv = if_quic_recv_stream_new(16777216);
                self.streams[i].send_window = self.initialSendWindow(id);
                return &self.streams[i];
            }
        }
        return null;
    }
    fn initialSendWindow(self: *const QuicConn, id: u64) u64 {
        if (!self.have_peer_tp) return 0;
        const initiator_client = id & 1 == 0;
        const is_uni = id & 2 != 0;
        if (is_uni) return self.peer_tp.initial_max_stream_data_uni;
        const local_initiated = initiator_client != self.is_server;
        if (local_initiated) return self.peer_tp.initial_max_stream_data_bidi_remote;
        return self.peer_tp.initial_max_stream_data_bidi_local;
    }
};
fn connAddLocalCid(conn: *QuicConn, seq: u64, cid: [*]const u8, cid_len: usize, pending_send: bool) ?*CidEntry {
    for (0..conn.local_cids.len) |i| {
        if (conn.local_cids[i].active and conn.local_cids[i].seq == seq) return &conn.local_cids[i];
    }
    for (0..conn.local_cids.len) |i| {
        if (!conn.local_cids[i].active or conn.local_cids[i].retired) {
            conn.local_cids[i] = .{};
            conn.local_cids[i].seq = seq;
            _ = c.memcpy(&conn.local_cids[i].cid, cid, cid_len);
            conn.local_cids[i].cid_len = cid_len;
            _ = crypto.randomBytes(&conn.local_cids[i].reset_token, 16);
            conn.local_cids[i].active = true;
            conn.local_cids[i].pending_send = pending_send;
            return &conn.local_cids[i];
        }
    }
    return null;
}
fn connAddPeerCid(conn: *QuicConn, seq: u64, cid: [*]const u8, cid_len: usize, reset_token: ?[*]const u8) ?*CidEntry {
    for (0..conn.peer_cids.len) |i| {
        if (conn.peer_cids[i].active and conn.peer_cids[i].seq == seq) return &conn.peer_cids[i];
    }
    for (0..conn.peer_cids.len) |i| {
        if (!conn.peer_cids[i].active or conn.peer_cids[i].retired) {
            conn.peer_cids[i] = .{};
            conn.peer_cids[i].seq = seq;
            _ = c.memcpy(&conn.peer_cids[i].cid, cid, cid_len);
            conn.peer_cids[i].cid_len = cid_len;
            if (reset_token) |tok| _ = c.memcpy(&conn.peer_cids[i].reset_token, tok, 16);
            conn.peer_cids[i].active = true;
            return &conn.peer_cids[i];
        }
    }
    return null;
}
fn connActiveLocalCids(conn: *const QuicConn) usize {
    var n: usize = 0;
    for (0..conn.local_cids.len) |i| if (conn.local_cids[i].active and !conn.local_cids[i].retired) {
        n += 1;
    };
    return n;
}
fn connActivePeerCids(conn: *const QuicConn) usize {
    var n: usize = 0;
    for (0..conn.peer_cids.len) |i| if (conn.peer_cids[i].active and !conn.peer_cids[i].retired) {
        n += 1;
    };
    return n;
}
fn connIssueLocalCids(conn: *QuicConn) void {
    const limit: usize = if (conn.have_peer_tp) @intCast(@min(conn.peer_tp.active_cid_limit, 16)) else 2;
    while (connActiveLocalCids(conn) < limit) {
        var cid: [8]u8 = undefined;
        if (!crypto.randomBytes(&cid, 8)) return;
        const seq = conn.next_local_cid_seq;
        conn.next_local_cid_seq += 1;
        if (connAddLocalCid(conn, seq, &cid, 8, true) == null) return;
    }
}
fn connQueueRetirePeerCid(conn: *QuicConn, seq: u64) void {
    for (0..conn.retire_cid_count) |i| if (conn.retire_cid_pending[i] == seq) return;
    if (conn.retire_cid_count < conn.retire_cid_pending.len) {
        conn.retire_cid_pending[conn.retire_cid_count] = seq;
        conn.retire_cid_count += 1;
    }
}
fn connRejectEarlyData(conn: *QuicConn) void {
    if (conn.early_reject_handled) return;
    conn.early_reject_handled = true;
    conn.have_early_send_keys = false;
    for (0..conn.streams.len) |i| {
        const stream = &conn.streams[i];
        if (!stream.used) continue;
        if (stream.early_sent_upto > 0) {
            if (conn.conn_send_used >= stream.early_sent_upto) {
                conn.conn_send_used -= stream.early_sent_upto;
            } else {
                conn.conn_send_used = 0;
            }
            stream.send_next = 0;
            stream.send_high_water = 0;
            stream.early_sent_upto = 0;
        }
        if (stream.early_fin_sent) {
            stream.send_fin_sent = false;
            stream.early_fin_sent = false;
        }
    }
    for (0..conn.sent_records.len) |i| {
        if (conn.sent_records[i].active and conn.sent_records[i].early) conn.sent_records[i].active = false;
    }
}
fn defaultLocalTp(scid: [*]const u8, scid_len: usize) TransportParams {
    var params = TransportParams{};
    params.max_idle_timeout_ms = 30000;
    params.max_udp_payload = 1472;
    params.initial_max_data = 16777216;
    params.initial_max_stream_data_bidi_local = 1048576;
    params.initial_max_stream_data_bidi_remote = 1048576;
    params.initial_max_stream_data_uni = 1048576;
    params.initial_max_streams_bidi = 100;
    params.initial_max_streams_uni = 100;
    params.ack_delay_exponent = 3;
    params.max_ack_delay_ms = 25;
    params.active_cid_limit = 4;
    params.max_datagram_frame_size = 1200;
    _ = c.memcpy(&params.initial_scid, scid, scid_len);
    params.initial_scid_len = scid_len;
    params.has_initial_scid = true;
    return params;
}
fn quicConnInitCommon(conn: *QuicConn) bool {
    conn.sender = if_quic_sender_new(1200);
    if (conn.sender == null) return false;
    for (0..3) |i| {
        conn.ack_trackers[i] = if_quic_ack_tracker_new();
        conn.crypto_recv[i] = if_quic_recv_stream_new(1048576);
        if (conn.ack_trackers[i] == null or conn.crypto_recv[i] == null) return false;
    }
    conn.created_us = nowUs();
    conn.last_activity_us = conn.created_us;
    return true;
}
export fn if_quic_conn_client_new(hostname: ?[*:0]const u8, alpn: ?[*:0]const u8, opts: ?*const tls.TlsOptions) callconv(.c) ?*QuicConn {
    const host = hostname orelse return null;
    const alpn_z = alpn orelse return null;
    const conn = abi.create(QuicConn) orelse return null;
    conn.* = .{};
    conn.is_server = false;
    conn.dcid_len = 8;
    conn.scid_len = 8;
    if (!crypto.randomBytes(&conn.dcid, 8) or !crypto.randomBytes(&conn.scid, 8)) {
        if_quic_conn_destroy(conn);
        return null;
    }
    _ = c.memcpy(&conn.original_dcid, &conn.dcid, 8);
    conn.original_dcid_len = 8;
    conn.local_tp = defaultLocalTp(&conn.scid, 8);
    if (opts) |o| {
        if (o.flags & tls.FLAG_DISABLE_MIGRATION != 0) conn.local_tp.disable_active_migration = true;
    }
    _ = connAddLocalCid(conn, 0, &conn.scid, 8, false);
    conn.next_bidi_stream = 0;
    conn.next_uni_stream = 2;
    if (!quicConnInitCommon(conn)) {
        if_quic_conn_destroy(conn);
        return null;
    }
    var tp_buf = DynBuf{};
    defer tp_buf.deinit();
    if (!encodeTransportParams(&conn.local_tp, false, &tp_buf)) {
        if_quic_conn_destroy(conn);
        return null;
    }
    conn.tls_client = tls.quicTlsClientNew(host, c.strlen(host), alpn_z, c.strlen(alpn_z), tp_buf.ptr.?, tp_buf.len, opts);
    if (conn.tls_client == null) {
        if_quic_conn_destroy(conn);
        return null;
    }
    var client_keys: QuicKeys = undefined;
    var server_keys: QuicKeys = undefined;
    if (if_quic_initial_keys(&conn.dcid, conn.dcid_len, &client_keys, &server_keys) != abi.OK) {
        if_quic_conn_destroy(conn);
        return null;
    }
    conn.send_keys[0] = client_keys;
    conn.recv_keys[0] = server_keys;
    conn.have_send_keys[0] = true;
    conn.have_recv_keys[0] = true;
    conn.early_data_state = conn.tls_client.?.early_data_state;
    if (conn.tls_client.?.have_ticket and conn.tls_client.?.ticket.quic_tp_len > 0) {
        var remembered: TransportParams = undefined;
        if (parseTransportParams(conn.tls_client.?.ticket.quic_tp.?, conn.tls_client.?.ticket.quic_tp_len, &remembered)) {
            conn.peer_tp = remembered;
            conn.have_peer_tp = true;
            conn.peer_max_data = remembered.initial_max_data;
            conn.peer_max_streams_bidi = remembered.initial_max_streams_bidi;
            conn.peer_max_streams_uni = remembered.initial_max_streams_uni;
            if (remembered.has_preferred_address) {
                _ = connAddPeerCid(conn, 1, &remembered.preferred_cid, remembered.preferred_cid_len, &remembered.preferred_reset_token);
            }
        }
    }
    if (conn.early_data_state == 1) {
        const secret_len: usize = if (conn.tls_client.?.ticket.hash_alg == 1) 48 else 32;
        const kind: u8 = if (conn.tls_client.?.ticket.suite == 0x1301) 0 else if (conn.tls_client.?.ticket.suite == 0x1302) 1 else 2;
        if (if_quic_keys_from_secret(&conn.tls_client.?.client_early_secret, secret_len, kind, &conn.early_send_keys) == abi.OK) {
            conn.have_early_send_keys = true;
        } else {
            conn.early_data_state = 3;
        }
    }
    if (!conn.crypto_send[0].appendCapped(&conn.tls_client.?.initial_out, conn.tls_client.?.initial_out_len, 1048576)) {
        if_quic_conn_destroy(conn);
        return null;
    }
    return conn;
}
fn quicConnServerNewInternal(cert_der: ?[*]const u8, cert_len: usize, priv: ?[*]const u8, alpn: ?[*:0]const u8, flags: u32, ech_config_list: ?[*]const u8, ech_config_list_len: usize, ech_priv: ?[*]const u8, retry_configs: ?[*]const u8, retry_configs_len: usize) ?*QuicConn {
    const cert = cert_der orelse return null;
    const priv_key = priv orelse return null;
    const conn = abi.create(QuicConn) orelse return null;
    conn.* = .{};
    conn.is_server = true;
    conn.scid_len = 8;
    if (!crypto.randomBytes(&conn.scid, 8)) {
        if_quic_conn_destroy(conn);
        return null;
    }
    conn.local_tp = defaultLocalTp(&conn.scid, 8);
    if (flags & 16 != 0) conn.local_tp.disable_active_migration = true;
    const local0 = connAddLocalCid(conn, 0, &conn.scid, 8, false);
    if (local0) |entry| {
        _ = c.memcpy(&conn.local_tp.stateless_reset_token, &entry.reset_token, 16);
        conn.local_tp.has_stateless_reset_token = true;
    }
    conn.next_bidi_stream = 1;
    conn.next_uni_stream = 3;
    conn.require_retry = (flags & 1) != 0;
    conn.server_flags = flags;
    if (!quicConnInitCommon(conn)) {
        if_quic_conn_destroy(conn);
        return null;
    }
    conn.tls_server = tls.tlsServerCoreNew(cert, cert_len, priv_key, if (alpn) |a| a else null, if (alpn) |a| c.strlen(a) else 0, null, 0, ech_config_list, ech_config_list_len, ech_priv, retry_configs, retry_configs_len, flags >> 1);
    if (conn.tls_server == null) {
        if_quic_conn_destroy(conn);
        return null;
    }
    return conn;
}
export fn if_quic_conn_server_new(cert_der: ?[*]const u8, cert_len: usize, priv: ?[*]const u8, alpn: ?[*:0]const u8, flags: u32) callconv(.c) ?*QuicConn {
    return quicConnServerNewInternal(cert_der, cert_len, priv, alpn, flags, null, 0, null, null, 0);
}
export fn if_quic_conn_server_new_ech(cert_der: ?[*]const u8, cert_len: usize, priv: ?[*]const u8, alpn: ?[*:0]const u8, flags: u32, ech_config_list: ?[*]const u8, ech_config_list_len: usize, ech_priv: ?[*]const u8, retry_configs: ?[*]const u8, retry_configs_len: usize) callconv(.c) ?*QuicConn {
    return quicConnServerNewInternal(cert_der, cert_len, priv, alpn, flags, ech_config_list, ech_config_list_len, ech_priv, retry_configs, retry_configs_len);
}
export fn if_quic_conn_destroy(conn_in: ?*QuicConn) callconv(.c) void {
    const conn = conn_in orelse return;
    if (conn.tls_client) |client| tls.quicTlsClientDestroy(client);
    if (conn.tls_server) |server| tls.tlsServerCoreDestroy(server);
    for (0..3) |i| {
        if_quic_ack_tracker_destroy(conn.ack_trackers[i]);
        if_quic_recv_stream_destroy(conn.crypto_recv[i]);
        conn.crypto_send[i].deinit();
    }
    if_quic_sender_destroy(conn.sender);
    conn.token.deinit();
    conn.pending_early.deinit();
    conn.pending_packets.deinit();
    c.free(conn.ech_config_list);
    c.free(conn.ech_retry_configs);
    conn.pending_frames.deinit();
    conn.pending_datagram.deinit();
    conn.datagram_send.deinit();
    conn.datagram_recv.deinit();
    for (0..conn.streams.len) |i| {
        if (conn.streams[i].used) {
            conn.streams[i].send_buf.deinit();
            conn.streams[i].h3_buf.deinit();
            conn.streams[i].h3_body.deinit();
            conn.streams[i].h3_blocked_payload.deinit();
            freeOwned(conn.streams[i].h3_headers, conn.streams[i].h3_header_count);
            freeOwned(conn.streams[i].h3_trailers, conn.streams[i].h3_trailer_count);
            freeOwned(conn.streams[i].h3_info_headers, conn.streams[i].h3_info_header_count);
            if_quic_recv_stream_destroy(conn.streams[i].recv);
        }
    }
    crypto.secureZero(@ptrCast(conn), @sizeOf(QuicConn));
    c.free(conn);
}

fn frameAppend(buf: *DynBuf, frame_type: u64, a: u64, b: u64, cc: u64, data: ?[*]const u8, data_len: usize, fin: bool) bool {
    var tmp: [4096]u8 = undefined;
    if (data_len > 3000) return false;
    var out_len: usize = 0;
    if (if_quic_frame_encode_simple(frame_type, a, b, cc, data, data_len, fin, &tmp, tmp.len, &out_len) != abi.OK) return false;
    return buf.append(&tmp, out_len);
}
fn connRecordSent(conn: *QuicConn, level: u8, pn: u64, bytes: usize, ack_eliciting: bool, items: []const SentItem, now_us: u64) void {
    connRecordSentEarly(conn, level, pn, bytes, ack_eliciting, items, now_us, false);
}
fn connRecordSentEarly(conn: *QuicConn, level: u8, pn: u64, bytes: usize, ack_eliciting: bool, items: []const SentItem, now_us: u64, early: bool) void {
    var slot: ?*SentRecord = null;
    for (0..conn.sent_records.len) |i| {
        if (!conn.sent_records[i].active) {
            slot = &conn.sent_records[i];
            break;
        }
    }
    const record = slot orelse blk: {
        var oldest: ?*SentRecord = null;
        for (0..conn.sent_records.len) |i| {
            const cand = &conn.sent_records[i];
            if (!cand.active) continue;
            if (oldest == null or cand.sent_us < oldest.?.sent_us) oldest = cand;
        }
        const evicted = oldest orelse {
            conn.sent_record_dropped += 1;
            return;
        };
        for (0..evicted.item_count) |j| connRequeueItem(conn, evicted.items[j]);
        conn.sent_record_dropped += 1;
        break :blk evicted;
    };
    record.* = .{};
    record.level = level;
    record.pn = pn;
    record.sent_us = now_us;
    record.bytes = bytes;
    record.ack_eliciting = ack_eliciting;
    record.early = early;
    record.item_count = @min(items.len, 16);
    for (0..record.item_count) |i| record.items[i] = items[i];
    record.active = true;
    _ = if_quic_sender_on_sent(conn.sender, pn, bytes, ack_eliciting, ack_eliciting, now_us);
}
fn noteAckedRange(acked: *u64, ranges: [][2]u64, start_in: u64, end_in: u64, dropped: *u64) bool {
    if (end_in <= start_in or end_in <= acked.*) return false;
    var start = @max(start_in, acked.*);
    var end = end_in;
    var merged = true;
    while (merged) {
        merged = false;
        for (ranges) |*range| {
            if (range[1] <= range[0]) continue;
            if (range[1] <= acked.*) {
                range.* = .{ 0, 0 };
                continue;
            }
            if (start <= range[1] and range[0] <= end) {
                start = @min(start, range[0]);
                end = @max(end, range[1]);
                range.* = .{ 0, 0 };
                merged = true;
            }
        }
    }
    if (start <= acked.*) {
        acked.* = end;
        var advanced = true;
        while (advanced) {
            advanced = false;
            for (ranges) |*range| {
                if (range[1] <= range[0]) continue;
                if (range[1] <= acked.*) {
                    range.* = .{ 0, 0 };
                    continue;
                }
                if (range[0] <= acked.*) {
                    acked.* = range[1];
                    range.* = .{ 0, 0 };
                    advanced = true;
                }
            }
        }
        return false;
    }
    for (ranges) |*range| {
        if (range[1] <= range[0]) {
            range.* = .{ start, end };
            return false;
        }
    }
    var farthest: ?* [2]u64 = null;
    for (ranges) |*range| {
        if (farthest == null or range[0] > farthest.?[0]) farthest = range;
    }
    if (farthest) |victim| {
        if (start < victim[0]) {
            victim.* = .{ start, end };
            dropped.* +|= 1;
            return true;
        }
    }
    dropped.* +|= 1;
    return true;
}
fn connNoteCryptoAcked(conn: *QuicConn, level: usize, start_in: u64, end_in: u64) bool {
    if (level >= 3) return false;
    return noteAckedRange(&conn.crypto_send_acked[level], &conn.crypto_acked_ranges[level], start_in, end_in, &conn.ack_range_dropped);
}
fn connRequeueItem(conn: *QuicConn, item: SentItem) void {
    switch (item.kind) {
        1 => {
            const level: usize = @intCast(item.stream_id);
            if (level >= 3) return;
            if (item.offset +| item.len > conn.crypto_send_base[level]) {
                const local: usize = if (item.offset >= conn.crypto_send_base[level]) @intCast(item.offset - conn.crypto_send_base[level]) else 0;
                if (local < conn.crypto_send_next[level]) conn.crypto_send_next[level] = local;
            }
        },
        2 => {
            if (conn.streamById(item.stream_id, false)) |stream| {
                if (item.offset +| item.len > stream.send_base) {
                    const local: usize = if (item.offset >= stream.send_base) @intCast(item.offset - stream.send_base) else 0;
                    if (local < stream.send_next) stream.send_next = local;
                }
                if (item.fin and !stream.send_fin_acked) stream.send_fin_sent = false;
            }
        },
        3 => {
            if (!conn.handshake_done_acked) conn.handshake_done_pending = true;
        },
        4 => {
            conn.ping_pending = true;
        },
        else => {},
    }
}
fn connOnAck(conn: *QuicConn, level: u8, frame: *const QuicFrame, now_us: u64) void {
    const ack_delay_shift: u6 = @intCast(@min(conn.peer_tp.ack_delay_exponent, 20));
    const ack_delay_us: u64 = if (frame.ack_delay > (@as(u64, 1) << 62) >> ack_delay_shift) @as(u64, 1) << 62 else frame.ack_delay << ack_delay_shift;
    var acked: u64 = 0;
    var lost: u64 = 0;
    _ = if_quic_sender_on_ack(conn.sender, frame.largest_ack, ack_delay_us, &frame.ranges, frame.range_count, now_us, &acked, &lost);
    var range_high = frame.largest_ack;
    for (0..frame.range_count) |r| {
        const range_len = frame.ranges[r * 2];
        if (range_len > range_high) break;
        const range_low = range_high - range_len;
        for (0..conn.sent_records.len) |i| {
            const record = &conn.sent_records[i];
            if (record.active and record.level == level and record.pn >= range_low and record.pn <= range_high) {
                for (0..record.item_count) |j| {
                    if (record.items[j].kind == 1) {
                        const lv: usize = @intCast(record.items[j].stream_id);
                        const end_off = record.items[j].offset +| record.items[j].len;
                        if (connNoteCryptoAcked(conn, lv, record.items[j].offset, end_off)) connRequeueItem(conn, record.items[j]);
                    }
                    if (record.items[j].kind == 3) conn.handshake_done_acked = true;
                    if (record.items[j].kind == 2) {
                        if (conn.streamById(record.items[j].stream_id, false)) |stream| {
                            var range_dropped = false;
                            if (record.items[j].len > 0) {
                                range_dropped = noteAckedRange(&stream.send_acked, &stream.send_acked_ranges, record.items[j].offset, record.items[j].offset +| record.items[j].len, &conn.ack_range_dropped);
                            }
                            if (record.items[j].fin) stream.send_fin_acked = true;
                            if (range_dropped) connRequeueItem(conn, record.items[j]);
                        }
                    }
                }
                record.active = false;
            }
        }
        if (r + 1 < frame.range_count) {
            const gap = frame.ranges[r * 2 + 1];
            if (range_low < 2 or gap > range_low - 2) break;
            range_high = range_low - gap - 2;
        }
    }
    for (0..conn.sent_records.len) |i| {
        const record = &conn.sent_records[i];
        if (record.active and record.level == level and record.ack_eliciting and frame.largest_ack >= record.pn and frame.largest_ack - record.pn >= 3) {
            for (0..record.item_count) |j| connRequeueItem(conn, record.items[j]);
            record.active = false;
        }
    }
    if (frame.type == 0x03 and frame.stream_id > 0) {
        if_quic_sender_on_ecn_ce(conn.sender, now_us);
    }
    for (0..3) |lv| {
        if (conn.crypto_send_acked[lv] <= conn.crypto_send_base[lv]) continue;
        const acked_local: usize = @intCast(@min(conn.crypto_send_acked[lv] - conn.crypto_send_base[lv], conn.crypto_send[lv].len));
        const drop = @min(acked_local, conn.crypto_send_next[lv]);
        if (drop < 65536 and drop < conn.crypto_send[lv].len) continue;
        if (drop == 0) continue;
        const remain = conn.crypto_send[lv].len - drop;
        if (remain > 0) _ = c.memmove(conn.crypto_send[lv].ptr.?, conn.crypto_send[lv].ptr.? + drop, remain);
        conn.crypto_send[lv].len = remain;
        conn.crypto_send_next[lv] -= drop;
        conn.crypto_send_base[lv] += drop;
        conn.crypto_send[lv].compact();
    }
    for (0..conn.streams.len) |si| {
        const stream = &conn.streams[si];
        if (!stream.used) continue;
        if (stream.send_acked > stream.send_base and (conn.handshake_done or stream.early_sent_upto == 0)) {
            const acked_local: usize = @intCast(@min(stream.send_acked - stream.send_base, @as(u64, @intCast(stream.send_buf.len))));
            const drop = @min(acked_local, stream.send_next);
            if (drop > 0 and (drop >= 65536 or drop == stream.send_buf.len)) {
                const remain = stream.send_buf.len - drop;
                if (remain > 0) _ = c.memmove(stream.send_buf.ptr.?, stream.send_buf.ptr.? + drop, remain);
                stream.send_buf.len = remain;
                stream.send_next -= drop;
                stream.send_high_water -= @min(stream.send_high_water, drop);
                stream.early_sent_upto -= @min(stream.early_sent_upto, drop);
                stream.send_base += drop;
                stream.send_buf.compact();
            }
        }
        if (stream.send_fin_acked) stream.send_buf.compact();
        if (stream.h3_body.len == 0) stream.h3_body.compact();
        if (stream.h3_buf.len == 0) stream.h3_buf.compact();
        if (stream.h3_blocked_payload.len == 0) stream.h3_blocked_payload.compact();
    }
}
export fn if_quic_conn_on_timeout(conn_in: ?*QuicConn, now_us_in: u64) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const now_us = if (now_us_in == 0) nowUs() else now_us_in;
    var stats: QuicSenderStats = undefined;
    if (if_quic_sender_stats(conn.sender, &stats) != abi.OK) return abi.ERR_INVALID;
    var requeued: usize = 0;
    for (0..conn.sent_records.len) |i| {
        const record = &conn.sent_records[i];
        if (record.active and record.ack_eliciting and now_us > record.sent_us + stats.pto_us) {
            for (0..record.item_count) |j| connRequeueItem(conn, record.items[j]);
            record.active = false;
            requeued += 1;
        }
    }
    if (requeued > 0) if_quic_sender_on_pto(conn.sender);
    if (conn.peer_tp.max_idle_timeout_ms > 0 and conn.handshake_done and now_us > conn.last_activity_us + conn.peer_tp.max_idle_timeout_ms * 1000) {
        conn.closed = true;
    }
    const challenge_wait: u64 = @max(stats.pto_us, 1000000);
    if (conn.has_candidate_path and conn.candidate_path.challenge_outstanding and now_us > conn.candidate_path.challenge_sent_us + challenge_wait) {
        if (conn.candidate_path.challenge_attempts >= 3) {
            conn.has_candidate_path = false;
            conn.candidate_path = .{};
            if (conn.migration_state == 1) conn.migration_state = 0;
        } else {
            conn.candidate_path.challenge_outstanding = false;
            conn.candidate_path.challenge_pending = true;
        }
    }
    if (conn.current_path.challenge_outstanding and now_us > conn.current_path.challenge_sent_us + challenge_wait) {
        if (conn.current_path.challenge_attempts >= 3) {
            conn.current_path.challenge_outstanding = false;
            conn.current_path.challenge_attempts = 0;
        } else {
            conn.current_path.challenge_outstanding = false;
            conn.path_challenge_data = conn.current_path.challenge_data;
            conn.path_challenge_pending = true;
            conn.current_path.challenge_attempts += 1;
        }
    }
    return @intCast(requeued);
}
fn buildPacketRollback(conn: *QuicConn, level: u8, items: []const SentItem, ack_counter_before: u32, early_bytes_before: u64) void {
    for (items) |item| connRequeueItem(conn, item);
    if (conn.ack_trackers[level]) |tracker| {
        if (tracker.ack_eliciting_since_ack < ack_counter_before) tracker.ack_eliciting_since_ack = ack_counter_before;
    }
    conn.early_bytes_sent = early_bytes_before;
}
fn buildPacket(conn: *QuicConn, level_in: u8, out: [*]u8, cap: usize, now_us: u64, force: bool) usize {
    return buildPacketPath(conn, level_in, out, cap, now_us, force, 0);
}
fn buildPacketPath(conn: *QuicConn, level_in: u8, out: [*]u8, cap: usize, now_us: u64, force: bool, path_id: u8) usize {
    const is_early = level_in == 3;
    const level: u8 = if (is_early) 2 else level_in;
    if (is_early) {
        if (!conn.have_early_send_keys or conn.handshake_done) return 0;
    } else if (!conn.have_send_keys[level]) return 0;
    const path: *PathState = if (path_id == 1) &conn.candidate_path else &conn.current_path;
    if (path_id == 1 and !conn.has_candidate_path) return 0;
    var payload = DynBuf{};
    defer payload.deinit();
    var items: [16]SentItem = @splat(.{});
    var item_count: usize = 0;
    var ack_eliciting = false;
    const tracker = conn.ack_trackers[level].?;
    const ack_counter_before = tracker.ack_eliciting_since_ack;
    const early_bytes_before = conn.early_bytes_sent;
    var commit_close = false;
    var commit_handshake_done = false;
    var commit_path_response = false;
    var commit_conn_path_response = false;
    var commit_path_challenge = false;
    var commit_conn_path_challenge = false;
    var commit_max_data = false;
    var commit_max_streams_bidi = false;
    var commit_max_streams_uni = false;
    var commit_ping = false;
    var commit_new_cids: [16]bool = @splat(false);
    var commit_retire_count: usize = 0;
    var commit_pending_frames_len: usize = 0;
    var commit_datagram_len: usize = 0;
    var commit_datagram_index: usize = 0;
    var commit_datagram_offset: usize = 0;
    var commit_datagram: bool = false;
    var commit_blocked: [128]bool = @splat(false);
    if (!is_early and path_id == 0 and tracker.ack_eliciting_since_ack > 0) {
        var ack_buf: [256]u8 = undefined;
        var ack_len: usize = 0;
        if (if_quic_ack_tracker_encode(tracker, now_us, conn.local_tp.ack_delay_exponent, &ack_buf, ack_buf.len, &ack_len) == abi.OK) {
            if (!payload.append(&ack_buf, ack_len)) tracker.ack_eliciting_since_ack = ack_counter_before;
        }
    }
    if (!is_early and path_id == 0 and conn.close_pending and level == 2) {
        if (frameAppend(&payload, 0x1c, conn.close_error, 0, 0, &conn.close_reason, conn.close_reason_len, false)) {
            ack_eliciting = true;
            commit_close = true;
        }
    }
    if (!is_early and path_id == 0 and level == 2 and conn.handshake_done_pending and item_count < 16) {
        if (frameAppend(&payload, 0x1e, 0, 0, 0, null, 0, false)) {
            ack_eliciting = true;
            commit_handshake_done = true;
            items[item_count] = .{ .kind = 3 };
            item_count += 1;
        }
    }
    if (!is_early and level == 2 and path.response_pending) {
        if (frameAppend(&payload, 0x1b, 0, 0, 0, &path.response_data, 8, false)) {
            ack_eliciting = true;
            commit_path_response = true;
        }
    }
    if (!is_early and path_id == 0 and level == 2 and conn.path_response_pending) {
        if (frameAppend(&payload, 0x1b, 0, 0, 0, &conn.path_response_data, 8, false)) {
            ack_eliciting = true;
            commit_conn_path_response = true;
        }
    }
    if (level == 2 and path.challenge_pending) {
        if (frameAppend(&payload, 0x1a, 0, 0, 0, &path.challenge_data, 8, false)) {
            ack_eliciting = true;
            commit_path_challenge = true;
        }
    }
    if (!is_early and path_id == 0 and level == 2 and conn.path_challenge_pending) {
        if (frameAppend(&payload, 0x1a, 0, 0, 0, &conn.path_challenge_data, 8, false)) {
            ack_eliciting = true;
            commit_conn_path_challenge = true;
        }
    }
    if (!is_early and path_id == 0 and level == 2) {
        for (0..conn.local_cids.len) |ci| {
            const entry = &conn.local_cids[ci];
            if (!entry.active or entry.retired or !entry.pending_send) continue;
            var cid_data: [36]u8 = undefined;
            _ = c.memcpy(&cid_data, &entry.cid, entry.cid_len);
            _ = c.memcpy(cid_data[entry.cid_len..].ptr, &entry.reset_token, 16);
            if (frameAppend(&payload, 0x18, entry.seq, entry.retire_prior_to, entry.cid_len, &cid_data, entry.cid_len + 16, false)) {
                ack_eliciting = true;
                commit_new_cids[ci] = true;
            }
        }
        while (commit_retire_count < conn.retire_cid_count) {
            const seq = conn.retire_cid_pending[commit_retire_count];
            if (!frameAppend(&payload, 0x19, seq, 0, 0, null, 0, false)) break;
            ack_eliciting = true;
            commit_retire_count += 1;
        }
    }
    if (path_id == 0 and level == 2 and conn.max_data_pending) {
        if (frameAppend(&payload, 0x10, conn.conn_recv_advertised, 0, 0, null, 0, false)) {
            ack_eliciting = true;
            commit_max_data = true;
        }
    }
    if (path_id == 0 and level == 2 and conn.max_streams_bidi_pending) {
        if (frameAppend(&payload, 0x12, conn.local_tp.initial_max_streams_bidi, 0, 0, null, 0, false)) {
            ack_eliciting = true;
            commit_max_streams_bidi = true;
        }
    }
    if (path_id == 0 and level == 2 and conn.max_streams_uni_pending) {
        if (frameAppend(&payload, 0x13, conn.local_tp.initial_max_streams_uni, 0, 0, null, 0, false)) {
            ack_eliciting = true;
            commit_max_streams_uni = true;
        }
    }
    if (!is_early and path_id == 0 and item_count < 16 and conn.crypto_send_next[level] < conn.crypto_send[level].len) {
        const offset = conn.crypto_send_next[level];
        const abs_offset = conn.crypto_send_base[level] + offset;
        const available = conn.crypto_send[level].len - offset;
        const room: usize = if (payload.len < 900) 900 - payload.len else 0;
        const take = @min(available, room);
        if (take > 0) {
            if (frameAppend(&payload, 0x06, abs_offset, 0, 0, conn.crypto_send[level].ptr.? + offset, take, false)) {
                conn.crypto_send_next[level] += take;
                ack_eliciting = true;
                if (item_count < 16) {
                    items[item_count] = .{ .kind = 1, .stream_id = level, .offset = abs_offset, .len = take };
                    item_count += 1;
                }
            }
        }
    }
    if (!is_early and path_id == 0 and level == 2 and conn.pending_frames.len > 0) {
        var take_frames: usize = 0;
        while (take_frames < conn.pending_frames.len) {
            var parsed_frame: QuicFrame = undefined;
            var consumed: usize = 0;
            const remain_frames = conn.pending_frames.len - take_frames;
            if (if_quic_frame_parse(conn.pending_frames.ptr.? + take_frames, remain_frames, &parsed_frame, &consumed) != abi.OK or consumed == 0 or consumed > remain_frames) {
                conn.pending_frames_dropped += 1;
                conn.pending_frames.len = take_frames;
                break;
            }
            if (payload.len + take_frames + consumed > 1000 and !(payload.len == 0 and take_frames == 0 and consumed <= 1200)) break;
            take_frames += consumed;
        }
        if (take_frames > 0 and payload.append(conn.pending_frames.ptr.?, take_frames)) {
            commit_pending_frames_len = take_frames;
            ack_eliciting = true;
        }
    }
    if (path_id == 0 and level == 2) {
        for (0..conn.streams.len) |si| {
            const stream = &conn.streams[si];
            if (!stream.used or stream.reset_sent) continue;
            if (payload.len >= 1000 or item_count >= 16) break;
            const has_data = stream.send_next < stream.send_buf.len;
            const has_fin = stream.send_fin and !stream.send_fin_sent;
            if (!has_data and !has_fin) continue;
            if (stream.send_window == 0) stream.send_window = conn.initialSendWindow(stream.id);
            const wire_next: u64 = stream.send_base + @as(u64, @intCast(stream.send_next));
            const stream_room: u64 = if (stream.send_window > wire_next) stream.send_window - wire_next else 0;
            const conn_room: u64 = if (conn.peer_max_data > conn.conn_send_used) conn.peer_max_data - conn.conn_send_used else 0;
            const retransmit_len: usize = if (stream.send_high_water > stream.send_next) stream.send_high_water - stream.send_next else 0;
            const room: usize = if (payload.len < 1000) 1000 - payload.len else 0;
            var take: usize = 0;
            if (has_data) {
                take = @min(stream.send_buf.len - stream.send_next, room);
                take = @min(take, @as(usize, @intCast(@min(stream_room, 1048576))));
                take = @min(take, retransmit_len + @as(usize, @intCast(@min(conn_room, 1048576))));
            }
            const fin_now = has_fin and stream.send_next + take >= stream.send_buf.len;
            if (take == 0 and !fin_now) {
                if (!stream.send_blocked_sent and has_data) {
                    var blocked_appended = false;
                    if (stream_room == 0) {
                        blocked_appended = frameAppend(&payload, 0x15, stream.id, stream.send_window, 0, null, 0, false);
                    } else if (conn_room == 0) {
                        blocked_appended = frameAppend(&payload, 0x14, conn.peer_max_data, 0, 0, null, 0, false);
                    }
                    if (blocked_appended) {
                        commit_blocked[si] = true;
                        ack_eliciting = true;
                    }
                }
                continue;
            }
            const data_ptr: ?[*]const u8 = if (take > 0) stream.send_buf.ptr.? + stream.send_next else null;
            if (item_count < 16 and frameAppend(&payload, 0x08, stream.id, wire_next, 0, data_ptr, take, fin_now)) {
                stream.send_next += take;
                if (stream.send_next > stream.send_high_water) {
                    conn.conn_send_used += stream.send_next - stream.send_high_water;
                    stream.send_high_water = stream.send_next;
                }
                if (is_early) {
                    if (stream.send_next > stream.early_sent_upto) stream.early_sent_upto = stream.send_next;
                    if (fin_now) stream.early_fin_sent = true;
                    conn.early_bytes_sent += take;
                }
                stream.send_blocked_sent = false;
                if (fin_now) stream.send_fin_sent = true;
                ack_eliciting = true;
                if (item_count < 16) {
                    items[item_count] = .{ .kind = 2, .stream_id = stream.id, .offset = wire_next, .len = take, .fin = fin_now };
                    item_count += 1;
                }
            }
        }
        if (conn.datagram_send_count > 0) {
            var datagram_offset: usize = 0;
            for (0..conn.datagram_send_count) |di| {
                const dlen = conn.datagram_send_lens[di];
                const frame_room: usize = if (payload.len < 1000) 1000 - payload.len else 0;
                const large_room: usize = if (payload.len == 0) @min(cap -| 64, @as(usize, @intCast(@min(conn.peer_tp.max_udp_payload, 1472))) -| 64) else 0;
                const room = @max(frame_room, large_room);
                if (dlen + 9 <= room) {
                    var appended = false;
                    if (dlen <= 3000) {
                        appended = frameAppend(&payload, 0x31, 0, 0, 0, conn.datagram_send.ptr.? + datagram_offset, dlen, false);
                    } else if (c.malloc(dlen + 16)) |raw| {
                        const tmp: [*]u8 = @ptrCast(raw);
                        var frame_len: usize = 0;
                        if (if_quic_frame_encode_simple(0x31, 0, 0, 0, conn.datagram_send.ptr.? + datagram_offset, dlen, false, tmp, dlen + 16, &frame_len) == abi.OK) {
                            appended = payload.append(tmp, frame_len);
                        }
                        c.free(raw);
                    }
                    if (appended) {
                        ack_eliciting = true;
                        commit_datagram = true;
                        commit_datagram_len = dlen;
                        commit_datagram_index = di;
                        commit_datagram_offset = datagram_offset;
                    }
                    break;
                }
                datagram_offset += dlen;
            }
        }
        if (conn.ping_pending and item_count < 16) {
            if (frameAppend(&payload, 0x01, 0, 0, 0, null, 0, false)) {
                ack_eliciting = true;
                commit_ping = true;
                items[item_count] = .{ .kind = 4 };
                item_count += 1;
            }
        }
    }
    if (payload.len == 0 and !force) return 0;
    if (payload.len == 0) {
        _ = frameAppend(&payload, 0x01, 0, 0, 0, null, 0, false);
        ack_eliciting = true;
    }
    if (!conn.is_server and level == 0 and payload.len < 1100) {
        const pad = 1100 - payload.len;
        for (0..pad) |_| _ = payload.appendByte(0);
    }
    if (path_id == 1 and path.passive and !path.validated and path.bytes_sent + payload.len + 64 > path.bytes_received * 3 and path.bytes_received > 0) {
        buildPacketRollback(conn, level, items[0..item_count], ack_counter_before, early_bytes_before);
        return 0;
    }
    if (conn.is_server and !conn.address_validated and conn.bytes_sent + payload.len + 64 > conn.bytes_received * 3 and conn.bytes_received > 0) {
        buildPacketRollback(conn, level, items[0..item_count], ack_counter_before, early_bytes_before);
        return 0;
    }
    var header: [128]u8 = undefined;
    var header_len: usize = 0;
    const pn = conn.pn_next[level];
    const pn_len: usize = 2;
    if (is_early or level < 2) {
        const packet_type: u8 = if (is_early) 1 else if (level == 0) 0 else 2;
        const length_value = pn_len + payload.len + 16;
        var out_len: usize = 0;
        const token_ptr: ?[*]const u8 = if (!is_early and level == 0 and conn.token.len > 0) conn.token.ptr else null;
        var header_dcid: [*]const u8 = &conn.dcid;
        var header_dcid_len: usize = conn.dcid_len;
        if (path_id == 1 and path.has_peer_cid_seq) {
            for (0..conn.peer_cids.len) |ci| {
                if (conn.peer_cids[ci].active and conn.peer_cids[ci].seq == path.peer_cid_seq) {
                    header_dcid = &conn.peer_cids[ci].cid;
                    header_dcid_len = conn.peer_cids[ci].cid_len;
                }
            }
        }
        if (if_quic_long_header_encode(packet_type, 1, header_dcid, header_dcid_len, &conn.scid, conn.scid_len, token_ptr, if (!is_early and level == 0) conn.token.len else 0, length_value, pn_len, &header, header.len, &out_len) != abi.OK) {
            buildPacketRollback(conn, level, items[0..item_count], ack_counter_before, early_bytes_before);
            return 0;
        }
        header_len = out_len;
    } else {
        var out_len: usize = 0;
        var header_dcid: [*]const u8 = &conn.dcid;
        var header_dcid_len: usize = conn.dcid_len;
        if (path_id == 1 and path.has_peer_cid_seq) {
            for (0..conn.peer_cids.len) |ci| {
                if (conn.peer_cids[ci].active and conn.peer_cids[ci].seq == path.peer_cid_seq) {
                    header_dcid = &conn.peer_cids[ci].cid;
                    header_dcid_len = conn.peer_cids[ci].cid_len;
                }
            }
        }
        if (if_quic_short_header_encode(header_dcid, header_dcid_len, pn_len, conn.spin_bit, conn.key_phase, &header, header.len, &out_len) != abi.OK) {
            buildPacketRollback(conn, level, items[0..item_count], ack_counter_before, early_bytes_before);
            return 0;
        }
        header_len = out_len;
    }
    const pn_offset = header_len;
    header_len += pn_len;
    if (header_len + payload.len + 16 > cap) {
        buildPacketRollback(conn, level, items[0..item_count], ack_counter_before, early_bytes_before);
        return 0;
    }
    var packet_len: usize = 0;
    const send_keys: *const QuicKeys = if (is_early) &conn.early_send_keys else &conn.send_keys[level];
    if (if_quic_packet_protect(send_keys, &header, header_len, pn_offset, pn, payload.ptr, payload.len, out, cap, &packet_len) != abi.OK) {
        buildPacketRollback(conn, level, items[0..item_count], ack_counter_before, early_bytes_before);
        return 0;
    }
    if (commit_close) {
        conn.close_pending = false;
        conn.close_sent = true;
    }
    if (commit_handshake_done) conn.handshake_done_pending = false;
    if (commit_path_response) path.response_pending = false;
    if (commit_conn_path_response) conn.path_response_pending = false;
    if (commit_path_challenge) {
        path.challenge_pending = false;
        path.challenge_outstanding = true;
        path.challenge_sent_us = now_us;
        path.challenge_attempts += 1;
    }
    if (commit_conn_path_challenge) {
        conn.path_challenge_pending = false;
        conn.current_path.challenge_data = conn.path_challenge_data;
        conn.current_path.challenge_outstanding = true;
        conn.current_path.challenge_sent_us = now_us;
    }
    for (0..commit_new_cids.len) |ci| {
        if (commit_new_cids[ci]) conn.local_cids[ci].pending_send = false;
    }
    if (commit_retire_count > 0) {
        const remain_retire = conn.retire_cid_count - commit_retire_count;
        for (0..remain_retire) |ri| conn.retire_cid_pending[ri] = conn.retire_cid_pending[commit_retire_count + ri];
        conn.retire_cid_count = remain_retire;
    }
    if (commit_max_data) conn.max_data_pending = false;
    if (commit_max_streams_bidi) conn.max_streams_bidi_pending = false;
    if (commit_max_streams_uni) conn.max_streams_uni_pending = false;
    if (commit_pending_frames_len > 0) {
        if (conn.pending_frames.len <= commit_pending_frames_len) {
            conn.pending_frames.len = 0;
        } else {
            const remain_frames = conn.pending_frames.len - commit_pending_frames_len;
            _ = c.memmove(conn.pending_frames.ptr.?, conn.pending_frames.ptr.? + commit_pending_frames_len, remain_frames);
            conn.pending_frames.len = remain_frames;
        }
        conn.pending_frames.compact();
    }
    for (0..commit_blocked.len) |si| {
        if (commit_blocked[si]) conn.streams[si].send_blocked_sent = true;
    }
    if (commit_datagram and conn.datagram_send_count > commit_datagram_index) {
        const tail_start = commit_datagram_offset + commit_datagram_len;
        const remaining = conn.datagram_send.len - tail_start;
        if (remaining > 0) _ = c.memmove(conn.datagram_send.ptr.? + commit_datagram_offset, conn.datagram_send.ptr.? + tail_start, remaining);
        conn.datagram_send.len -= commit_datagram_len;
        for (commit_datagram_index + 1..conn.datagram_send_count) |i| conn.datagram_send_lens[i - 1] = conn.datagram_send_lens[i];
        conn.datagram_send_count -= 1;
        conn.datagram_send.compact();
    }
    if (commit_ping) conn.ping_pending = false;
    conn.pn_next[level] += 1;
    conn.bytes_sent += packet_len;
    path.bytes_sent += packet_len;
    connRecordSentEarly(conn, level, pn, packet_len, ack_eliciting, items[0..item_count], now_us, is_early);
    return packet_len;
}
export fn if_quic_conn_poll(conn_in: ?*QuicConn, out: ?[*]u8, cap: usize, out_len: ?*usize, now_us_in: u64) callconv(.c) c_int {
    return if_quic_conn_poll_to(conn_in, out, cap, out_len, now_us_in, null, 0, null);
}
export fn if_quic_conn_poll_to(conn_in: ?*QuicConn, out: ?[*]u8, cap: usize, out_len: ?*usize, now_us_in: u64, addr_out: ?[*]u8, addr_cap: usize, addr_len_out: ?*usize) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const buffer = out orelse return abi.ERR_INVALID;
    if (out_len) |p| p.* = 0;
    if (addr_len_out) |p| p.* = 0;
    if (cap < 256) return abi.ERR_INVALID;
    const now_us = if (now_us_in == 0) nowUs() else now_us_in;
    if (conn.pending_datagram.len > 0) {
        if (conn.pending_datagram.len > cap) return abi.ERR_INVALID;
        _ = c.memcpy(buffer, conn.pending_datagram.ptr, conn.pending_datagram.len);
        if (out_len) |p| p.* = conn.pending_datagram.len;
        conn.pending_datagram.len = 0;
        if (conn.current_path.has_addr and addr_out != null and addr_cap >= conn.current_path.addr_len) {
            _ = c.memcpy(addr_out.?, &conn.current_path.addr, conn.current_path.addr_len);
            if (addr_len_out) |p| p.* = conn.current_path.addr_len;
        }
        return 1;
    }
    _ = if_quic_conn_on_timeout(conn, now_us);
    if (conn.has_candidate_path and (conn.candidate_path.challenge_pending or conn.candidate_path.response_pending)) {
        const packet_len = buildPacketPath(conn, 2, buffer, @min(cap, 1472), now_us, true, 1);
        if (packet_len > 0) {
            if (out_len) |p| p.* = packet_len;
            if (conn.candidate_path.has_addr and addr_out != null and addr_cap >= conn.candidate_path.addr_len) {
                _ = c.memcpy(addr_out.?, &conn.candidate_path.addr, conn.candidate_path.addr_len);
                if (addr_len_out) |p| p.* = conn.candidate_path.addr_len;
            }
            return 1;
        }
    }
    var total: usize = 0;
    var sent_initial = false;
    const max_datagram: usize = @min(cap, @as(usize, @intCast(@min(conn.peer_tp.max_udp_payload, 1472))));
    const levels = [_]u8{ 0, 3, 1, 2 };
    for (levels) |level| {
        if (total >= max_datagram) break;
        const packet_len = buildPacket(conn, level, buffer + total, max_datagram - total, now_us, false);
        if (level == 0 and packet_len > 0) sent_initial = true;
        total += packet_len;
    }
    if (total == 0) return 0;
    if (!conn.is_server and sent_initial and total < 1200) {
        const pad = @min(1200 - total, cap - total);
        _ = c.memset(buffer + total, 0, pad);
        total += pad;
    }
    if (out_len) |p| p.* = total;
    if (conn.current_path.has_addr and addr_out != null and addr_cap >= conn.current_path.addr_len) {
        _ = c.memcpy(addr_out.?, &conn.current_path.addr, conn.current_path.addr_len);
        if (addr_len_out) |p| p.* = conn.current_path.addr_len;
    }
    return 1;
}

fn connInstallKeys(conn: *QuicConn, level: usize, send_secret: [*]const u8, recv_secret: [*]const u8, secret_len: usize, kind: u8) bool {
    var send_keys: QuicKeys = undefined;
    var recv_keys: QuicKeys = undefined;
    if (if_quic_keys_from_secret(send_secret, secret_len, kind, &send_keys) != abi.OK) return false;
    if (if_quic_keys_from_secret(recv_secret, secret_len, kind, &recv_keys) != abi.OK) return false;
    conn.send_keys[level] = send_keys;
    conn.recv_keys[level] = recv_keys;
    conn.have_send_keys[level] = true;
    conn.have_recv_keys[level] = true;
    return true;
}
fn connApplyPeerTp(conn: *QuicConn, data: [*]const u8, len: usize) bool {
    var params: TransportParams = undefined;
    if (!parseTransportParams(data, len, &params)) return false;
    if (!params.has_initial_scid) return false;
    if (params.has_version_info and params.chosen_version != 1) return false;
    if (params.initial_scid_len != conn.peer_scid_len or c.memcmp(&params.initial_scid, &conn.peer_scid, conn.peer_scid_len) != 0) return false;
    if (!conn.is_server) {
        if (!params.has_original_dcid) return false;
        if (params.original_dcid_len != conn.original_dcid_len or c.memcmp(&params.original_dcid, &conn.original_dcid, conn.original_dcid_len) != 0) return false;
        if (conn.retry_sent) {
            if (!params.has_retry_scid) return false;
            if (params.retry_scid_len != conn.dcid_len or c.memcmp(&params.retry_scid, &conn.dcid, conn.dcid_len) != 0) return false;
        }
    }
    const old_max_data = conn.peer_max_data;
    conn.peer_tp = params;
    conn.have_peer_tp = true;
    conn.peer_max_data = @max(old_max_data, params.initial_max_data);
    conn.peer_max_streams_bidi = @max(conn.peer_max_streams_bidi, params.initial_max_streams_bidi);
    conn.peer_max_streams_uni = @max(conn.peer_max_streams_uni, params.initial_max_streams_uni);
    if (params.has_preferred_address) {
        _ = connAddPeerCid(conn, 1, &params.preferred_cid, params.preferred_cid_len, &params.preferred_reset_token);
    }
    if (params.has_stateless_reset_token and conn.peer_scid_len > 0) {
        if (connAddPeerCid(conn, 0, &conn.peer_scid, conn.peer_scid_len, &params.stateless_reset_token)) |entry| {
            _ = c.memcpy(&entry.reset_token, &params.stateless_reset_token, 16);
        }
    }
    for (0..conn.streams.len) |i| {
        if (conn.streams[i].used) conn.streams[i].send_window = conn.initialSendWindow(conn.streams[i].id);
    }
    return true;
}
fn connProcessCrypto(conn: *QuicConn, level: usize) c_int {
    const recv = conn.crypto_recv[level].?;
    const available = if_quic_recv_stream_contiguous(recv);
    if (available == 0) return abi.OK;
    if (level < 2) {
        const peek = recv.data.? + recv.read_pos;
        var pos: usize = 0;
        var complete = false;
        while (pos + 4 <= available) {
            const msg_len = (@as(usize, peek[pos + 1]) << 16) | (@as(usize, peek[pos + 2]) << 8) | peek[pos + 3];
            if (pos + 4 + msg_len > available) break;
            if (level == 0) complete = true;
            if (level == 1 and peek[pos] == 20) complete = true;
            pos += 4 + msg_len;
            if (level == 0) break;
        }
        if (!complete) return abi.OK;
    }
    var buf: [65536]u8 = undefined;
    if (available > buf.len) return abi.ERR_PARSE;
    var read_len: usize = 0;
    var fin = false;
    if (if_quic_recv_stream_read(recv, &buf, available, &read_len, &fin) != abi.OK) return abi.ERR_PARSE;
    if (read_len != available) return abi.ERR_PARSE;
    if (level == 0) {
        if (conn.is_server) {
            const core = conn.tls_server.?;
            if (core.tp_len == 0) {
                conn.local_tp.original_dcid = conn.original_dcid;
                conn.local_tp.original_dcid_len = conn.original_dcid_len;
                conn.local_tp.has_original_dcid = true;
                if (conn.retry_sent) {
                    _ = c.memcpy(&conn.local_tp.retry_scid, &conn.scid, conn.scid_len);
                    conn.local_tp.retry_scid_len = conn.scid_len;
                    conn.local_tp.has_retry_scid = true;
                }
                var tp_buf = DynBuf{};
                defer tp_buf.deinit();
                if (!encodeTransportParams(&conn.local_tp, true, &tp_buf)) return abi.ERR_OOM;
                const raw = c.malloc(tp_buf.len) orelse return abi.ERR_OOM;
                core.tp = @ptrCast(raw);
                _ = c.memcpy(core.tp, tp_buf.ptr, tp_buf.len);
                core.tp_len = tp_buf.len;
                core.has_tp = true;
            }
            const rc = tls.tlsServerCoreFeedInitial(core, &buf, read_len);
            if (rc and core.state == 1) {
                conn.crypto_processed[level] += read_len;
                if (!conn.crypto_send[0].appendCapped(&core.initial_out, core.initial_out_len, 1048576)) return abi.ERR_OOM;
                return abi.OK;
            }
            if (!rc) return abi.ERR_PARSE;
            conn.crypto_processed[level] += read_len;
            if (!connApplyPeerTp(conn, &core.peer_tp, core.peer_tp_len)) return abi.ERR_PARSE;
            if (!conn.crypto_send[0].appendCapped(&core.initial_out, core.initial_out_len, 1048576)) return abi.ERR_OOM;
            if (!conn.crypto_send[1].appendCapped(&core.handshake_out, core.handshake_out_len, 1048576)) return abi.ERR_OOM;
            const secret_len: usize = if (core.hash_alg == 1) 48 else 32;
            const kind: u8 = if (core.suite == 0x1301) 0 else if (core.suite == 0x1302) 1 else 2;
            if (!connInstallKeys(conn, 1, &core.server_hs_secret, &core.client_hs_secret, secret_len, kind)) return abi.ERR_PARSE;
            if (!connInstallKeys(conn, 2, &core.server_app_secret, &core.client_app_secret, secret_len, kind)) return abi.ERR_PARSE;
            _ = c.memcpy(&conn.send_secret_app, &core.server_app_secret, secret_len);
            _ = c.memcpy(&conn.recv_secret_app, &core.client_app_secret, secret_len);
            conn.app_hash_alg = core.hash_alg;
            conn.app_aead_kind = kind;
            conn.resumed = core.psk_selected;
            if (core.early_data_accepted) {
                conn.early_data_state = 2;
                if (if_quic_keys_from_secret(&core.client_early_secret, secret_len, kind, &conn.early_recv_keys) == abi.OK) {
                    conn.have_early_recv_keys = true;
                }
            } else if (core.early_data_offered) {
                conn.early_data_state = 3;
            }
            if (conn.have_early_recv_keys and conn.pending_early_count > 0) {
                var replay = DynBuf{};
                defer replay.deinit();
                _ = replay.append(conn.pending_early.ptr.?, conn.pending_early.len);
                const lens: [16]usize = conn.pending_early_lens;
                const count = conn.pending_early_count;
                conn.pending_early.len = 0;
                conn.pending_early_count = 0;
                var off: usize = 0;
                for (0..count) |ri| {
                    const plen = lens[ri];
                    if (off + plen <= replay.len) {
                        _ = if_quic_conn_feed(conn, replay.ptr.? + off, plen, conn.last_activity_us);
                    }
                    off += plen;
                }
            } else if (conn.pending_early_count > 0) {
                conn.pending_early.len = 0;
                conn.pending_early_count = 0;
            }
            return abi.OK;
        } else {
            const client = conn.tls_client.?;
            const rc = tls.quicTlsClientFeedInitial(client, &buf, read_len);
            conn.resumed = client.resumed;
            if (client.early_data_state == 3 and conn.early_data_state == 1) {
                conn.early_data_state = 3;
                connRejectEarlyData(conn);
            }
            if (rc and client.state == 1) {
                conn.crypto_processed[level] += read_len;
                if (!conn.crypto_send[0].appendCapped(&client.initial_out, client.initial_out_len, 1048576)) return abi.ERR_OOM;
                return abi.OK;
            }
            if (!rc) return abi.ERR_PARSE;
            conn.crypto_processed[level] += read_len;
            const secret_len: usize = if (client.hash_alg == 1) 48 else 32;
            const kind: u8 = if (client.suite == 0x1301) 0 else if (client.suite == 0x1302) 1 else 2;
            if (!connInstallKeys(conn, 1, &client.client_hs_secret, &client.server_hs_secret, secret_len, kind)) return abi.ERR_PARSE;
            return abi.OK;
        }
    }
    if (level == 1) {
        if (conn.is_server) {
            const core = conn.tls_server.?;
            const rc = tls.tlsServerCoreFeedHandshake(core, &buf, read_len);
            if (!rc) return abi.ERR_PARSE;
            conn.crypto_processed[level] += read_len;
            conn.handshake_done = true;
            conn.handshake_done_pending = true;
            conn.address_validated = true;
            conn.have_send_keys[0] = false;
            conn.have_recv_keys[0] = false;
            conn.have_send_keys[1] = false;
            conn.have_recv_keys[1] = false;
            if (core.app_out_len > 0) {
                if (!conn.crypto_send[2].appendCapped(&core.app_out, core.app_out_len, 1048576)) return abi.ERR_OOM;
            }
            connIssueLocalCids(conn);
            return abi.OK;
        } else {
            const client = conn.tls_client.?;
            const rc = tls.quicTlsClientFeedHandshake(client, &buf, read_len);
            if (!rc) return abi.ERR_PARSE;
            conn.crypto_processed[level] += read_len;
            if (!connApplyPeerTp(conn, &client.peer_tp, client.peer_tp_len)) return abi.ERR_PARSE;
            const secret_len: usize = if (client.hash_alg == 1) 48 else 32;
            const kind: u8 = if (client.suite == 0x1301) 0 else if (client.suite == 0x1302) 1 else 2;
            if (!connInstallKeys(conn, 2, &client.client_app_secret, &client.server_app_secret, secret_len, kind)) return abi.ERR_PARSE;
            _ = c.memcpy(&conn.send_secret_app, &client.client_app_secret, secret_len);
            _ = c.memcpy(&conn.recv_secret_app, &client.server_app_secret, secret_len);
            conn.app_hash_alg = client.hash_alg;
            conn.app_aead_kind = kind;
            if (!conn.crypto_send[1].appendCapped(&client.handshake_out, client.handshake_out_len, 1048576)) return abi.ERR_OOM;
            conn.have_send_keys[0] = false;
            conn.have_recv_keys[0] = false;
            conn.handshake_done = true;
            conn.address_validated = true;
            conn.resumed = client.resumed;
            if (client.early_data_state == 2) {
                conn.early_data_state = 2;
                conn.have_early_send_keys = false;
            } else if (client.early_data_state == 3 and conn.early_data_state == 1) {
                conn.early_data_state = 3;
                connRejectEarlyData(conn);
            }
            connIssueLocalCids(conn);
            return abi.OK;
        }
    }
    var pos: usize = 0;
    while (pos + 4 <= read_len) {
        const msg_len = (@as(usize, buf[pos + 1]) << 16) | (@as(usize, buf[pos + 2]) << 8) | buf[pos + 3];
        if (pos + 4 + msg_len > read_len) break;
        if (buf[pos] == 4) {
            conn.app_crypto_nst_count += 1;
            if (!conn.is_server and conn.tls_client != null) {
                _ = tls.quicTlsClientStoreTicket(conn.tls_client.?, buf[pos..].ptr, 4 + msg_len);
            }
        }
        pos += 4 + msg_len;
    }
    if (pos < read_len) {
        if (if_quic_recv_stream_insert(recv, conn.crypto_processed[level] + pos, buf[pos..].ptr, read_len - pos, false) != abi.OK) return abi.ERR_PARSE;
        recv.read_pos = conn.crypto_processed[level] + pos;
    }
    conn.crypto_processed[level] += pos;
    return abi.OK;
}
fn connProcessFrames(conn: *QuicConn, level: u8, payload: [*]const u8, payload_len: usize, now_us: u64) c_int {
    return connProcessFramesEarly(conn, level, payload, payload_len, now_us, false);
}
fn connProcessFramesEarly(conn: *QuicConn, level: u8, payload: [*]const u8, payload_len: usize, now_us: u64, is_early: bool) c_int {
    var pos: usize = 0;
    var ack_eliciting = false;
    while (pos < payload_len) {
        var frame: QuicFrame = undefined;
        var consumed: usize = 0;
        if (if_quic_frame_parse(payload + pos, payload_len - pos, &frame, &consumed) != abi.OK) return abi.ERR_PARSE;
        pos += consumed;
        const frame_type = frame.type;
        if (frame_type != 0x00 and frame_type != 0x02 and frame_type != 0x03 and frame_type != 0x1c and frame_type != 0x1d) ack_eliciting = true;
        if (level == 0 and !(frame_type == 0x00 or frame_type == 0x01 or frame_type == 0x02 or frame_type == 0x03 or frame_type == 0x06 or frame_type == 0x1c)) return abi.ERR_PARSE;
        if (level == 1 and !(frame_type == 0x00 or frame_type == 0x01 or frame_type == 0x02 or frame_type == 0x03 or frame_type == 0x06 or frame_type == 0x1c)) return abi.ERR_PARSE;
        if (is_early and (frame_type == 0x02 or frame_type == 0x03 or frame_type == 0x06 or frame_type == 0x07 or frame_type == 0x19 or frame_type == 0x1b or frame_type == 0x1c or frame_type == 0x1d or frame_type == 0x1e)) return abi.ERR_PARSE;
        switch (frame_type) {
            0x00, 0x01 => {},
            0x02, 0x03 => connOnAck(conn, level, &frame, now_us),
            0x04 => {
                if (conn.streamById(frame.stream_id, true)) |stream| stream.reset_recv = true;
            },
            0x05 => {
                if (conn.streamById(frame.stream_id, true)) |stream| stream.reset_sent = true;
            },
            0x06 => {
                const recv = conn.crypto_recv[level].?;
                if (if_quic_recv_stream_insert(recv, frame.offset, frame.data, frame.data_len, false) != abi.OK) return abi.ERR_PARSE;
                const rc = connProcessCrypto(conn, level);
                if (rc != abi.OK) return rc;
            },
            0x07 => {},
            0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f => {
                const stream = conn.streamById(frame.stream_id, true) orelse return abi.ERR_OOM;
                if (frame.offset > stream.recv_advertised or frame.data_len > stream.recv_advertised - frame.offset) return abi.ERR_PARSE;
                if (if_quic_recv_stream_insert(stream.recv, frame.offset, frame.data, frame.data_len, frame.fin) != abi.OK) return abi.ERR_PARSE;
            },
            0x10 => {
                if (frame.value > conn.peer_max_data) conn.peer_max_data = frame.value;
                for (0..conn.streams.len) |i| {
                    if (conn.streams[i].used) conn.streams[i].send_blocked_sent = false;
                }
            },
            0x11 => {
                if (conn.streamById(frame.stream_id, true)) |stream| {
                    if (frame.value > stream.send_window) stream.send_window = frame.value;
                    stream.send_blocked_sent = false;
                }
            },
            0x12 => {
                if (frame.value > (1 << 60)) return abi.ERR_PARSE;
                if (frame.value > conn.peer_max_streams_bidi) conn.peer_max_streams_bidi = frame.value;
            },
            0x13 => {
                if (frame.value > (1 << 60)) return abi.ERR_PARSE;
                if (frame.value > conn.peer_max_streams_uni) conn.peer_max_streams_uni = frame.value;
            },
            0x14, 0x15, 0x16, 0x17 => {},
            0x18 => {
                const seq = frame.value;
                const retire_prior_to = frame.offset;
                const cid_len: usize = @intCast(frame.stream_id);
                if (cid_len == 0 or cid_len > 20) return abi.ERR_PARSE;
                if (retire_prior_to > seq) return abi.ERR_PARSE;
                if (retire_prior_to > conn.peer_cid_retire_prior_to) conn.peer_cid_retire_prior_to = retire_prior_to;
                var already_retired = false;
                for (0..conn.peer_cids.len) |ci| {
                    const entry = &conn.peer_cids[ci];
                    if (entry.active and entry.retired and entry.seq == seq) already_retired = true;
                }
                if (seq < conn.peer_cid_retire_prior_to or already_retired) {
                    connQueueRetirePeerCid(conn, seq);
                } else {
                for (0..conn.peer_cids.len) |ci| {
                    const entry = &conn.peer_cids[ci];
                    if (entry.active and entry.seq == seq) {
                        if (entry.cid_len != cid_len or c.memcmp(&entry.cid, frame.data, cid_len) != 0 or c.memcmp(&entry.reset_token, frame.data.? + cid_len, 16) != 0) return abi.ERR_PARSE;
                    }
                }
                const entry = connAddPeerCid(conn, seq, frame.data.?, cid_len, frame.data.? + cid_len) orelse return abi.ERR_OOM;
                _ = entry;
                if (conn.have_peer_tp and connActivePeerCids(conn) > conn.peer_tp.active_cid_limit + retire_prior_to) return abi.ERR_PARSE;
                for (0..conn.peer_cids.len) |ci| {
                    const old = &conn.peer_cids[ci];
                    if (old.active and !old.retired and old.seq < retire_prior_to) {
                        old.retired = true;
                        connQueueRetirePeerCid(conn, old.seq);
                    }
                }
                }
            },
            0x19 => {
                for (0..conn.local_cids.len) |ci| {
                    const entry = &conn.local_cids[ci];
                    if (entry.active and entry.seq == frame.value) entry.retired = true;
                }
                if (conn.handshake_done) connIssueLocalCids(conn);
            },
            0x1a => {
                const path: *PathState = if (conn.current_feed_path == 1) &conn.candidate_path else &conn.current_path;
                _ = c.memcpy(&path.response_data, frame.data, 8);
                path.response_pending = true;
            },
            0x1b => {
                if (conn.has_candidate_path and conn.candidate_path.challenge_outstanding and c.memcmp(&conn.candidate_path.challenge_data, frame.data, 8) == 0) {
                    conn.candidate_path.challenge_outstanding = false;
                    conn.candidate_path.validated = true;
                    if (conn.candidate_path.has_peer_cid_seq) {
                        for (0..conn.peer_cids.len) |ci| {
                            const entry = &conn.peer_cids[ci];
                            if (entry.active and entry.seq == conn.candidate_path.peer_cid_seq and !entry.retired) {
                                const old_dcid_len = conn.dcid_len;
                                var old_dcid: [20]u8 = conn.dcid;
                                _ = c.memcpy(&conn.dcid, &entry.cid, entry.cid_len);
                                conn.dcid_len = entry.cid_len;
                                for (0..conn.peer_cids.len) |oi| {
                                    const old = &conn.peer_cids[oi];
                                    if (old.active and !old.retired and old.cid_len == old_dcid_len and c.memcmp(&old.cid, &old_dcid, old_dcid_len) == 0 and old.seq != entry.seq) {
                                        old.retired = true;
                                        connQueueRetirePeerCid(conn, old.seq);
                                    }
                                }
                            }
                        }
                    }
                    conn.current_path = conn.candidate_path;
                    conn.has_candidate_path = false;
                    conn.candidate_path = .{};
                    conn.migration_state = 2;
                    conn.address_validated = true;
                    if_quic_sender_reset_path(conn.sender);
                } else if (conn.current_path.challenge_outstanding and c.memcmp(&conn.current_path.challenge_data, frame.data, 8) == 0) {
                    conn.current_path.challenge_outstanding = false;
                    conn.current_path.validated = true;
                }
            },
            0x1c, 0x1d => {
                conn.closed = true;
                conn.close_error = frame.error_code;
                const take = @min(frame.data_len, conn.close_reason.len);
                _ = c.memcpy(&conn.close_reason, frame.data, take);
                conn.close_reason_len = take;
            },
            0x1e => {
                if (!conn.is_server) {
                    conn.have_send_keys[1] = false;
                    conn.have_recv_keys[1] = false;
                }
            },
            0x30, 0x31 => {
                if (conn.datagram_recv_count < 64 and frame.data_len <= 1048576) {
                    if (conn.datagram_recv.appendCapped(frame.data.?, frame.data_len, 1048576)) {
                        conn.datagram_recv_lens[conn.datagram_recv_count] = frame.data_len;
                        conn.datagram_recv_count += 1;
                    }
                }
            },
            else => return abi.ERR_PARSE,
        }
    }
    if (ack_eliciting) {}
    return abi.OK;
}
fn retryIntegrityTag(original_dcid: [*]const u8, original_dcid_len: usize, retry_packet_without_tag: [*]const u8, retry_len: usize, tag_out: [*]u8) bool {
    const key = [_]u8{ 0xbe, 0x0c, 0x69, 0x0b, 0x9f, 0x66, 0x57, 0x5a, 0x1d, 0x76, 0x6b, 0x54, 0xe3, 0x68, 0xc8, 0x4e };
    const nonce = [_]u8{ 0x46, 0x15, 0x99, 0xd3, 0x5d, 0x63, 0x2b, 0xf2, 0x23, 0x98, 0x25, 0xbb };
    var pseudo: [1024]u8 = undefined;
    if (1 + original_dcid_len + retry_len > pseudo.len) return false;
    pseudo[0] = @intCast(original_dcid_len);
    _ = c.memcpy(pseudo[1..].ptr, original_dcid, original_dcid_len);
    _ = c.memcpy(pseudo[1 + original_dcid_len ..].ptr, retry_packet_without_tag, retry_len);
    const dummy = [_]u8{0};
    return crypto.aesGcmSeal(&key, 16, &nonce, &pseudo, 1 + original_dcid_len + retry_len, &dummy, 0, tag_out);
}
fn connSendRetry(conn: *QuicConn, client_scid: [*]const u8, client_scid_len: usize, out: [*]u8, cap: usize) usize {
    if (client_scid_len > 20 or conn.scid_len > 20) return 0;
    if (1 + 4 + 1 + client_scid_len + 1 + conn.scid_len + 32 + 16 > cap) return 0;
    var token: [32]u8 = undefined;
    if (!crypto.randomBytes(&token, 32)) return 0;
    var header: [128]u8 = undefined;
    var header_len: usize = 0;
    header[header_len] = 0xf0;
    header_len += 1;
    header[header_len] = 0;
    header[header_len + 1] = 0;
    header[header_len + 2] = 0;
    header[header_len + 3] = 1;
    header_len += 4;
    header[header_len] = @truncate(client_scid_len);
    header_len += 1;
    _ = c.memcpy(header[header_len..].ptr, client_scid, client_scid_len);
    header_len += client_scid_len;
    header[header_len] = @truncate(conn.scid_len);
    header_len += 1;
    _ = c.memcpy(header[header_len..].ptr, &conn.scid, conn.scid_len);
    header_len += conn.scid_len;
    _ = c.memcpy(header[header_len..].ptr, &token, token.len);
    header_len += token.len;
    if (header_len + 16 > cap) return 0;
    _ = c.memcpy(out, &header, header_len);
    var tag: [16]u8 = undefined;
    if (!retryIntegrityTag(&conn.original_dcid, conn.original_dcid_len, out, header_len, &tag)) return 0;
    _ = c.memcpy(out + header_len, &tag, 16);
    conn.retry_token_expected = token;
    conn.retry_sent = true;
    conn.bytes_sent += header_len + 16;
    return header_len + 16;
}
export fn if_quic_retry_packet_encode(version: u32, dcid: ?[*]const u8, dcid_len: usize, scid: ?[*]const u8, scid_len: usize, token: ?[*]const u8, token_len: usize, original_dcid: ?[*]const u8, original_dcid_len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (out_len) |p| p.* = 0;
    if (version != 1) return abi.ERR_UNSUPPORTED;
    if (dcid_len > 20 or scid_len > 20 or original_dcid_len > 20 or token_len == 0 or token_len > 512) return abi.ERR_INVALID;
    if ((dcid_len > 0 and dcid == null) or (scid_len > 0 and scid == null) or token == null or (original_dcid_len > 0 and original_dcid == null)) return abi.ERR_INVALID;
    const buf = out orelse return abi.ERR_INVALID;
    if (1 + original_dcid_len + 1 + 4 + 1 + dcid_len + 1 + scid_len + token_len > 1024) return abi.ERR_INVALID;
    const total = 1 + 4 + 1 + dcid_len + 1 + scid_len + token_len + 16;
    if (cap < total) return abi.ERR_INVALID;
    var pos: usize = 0;
    buf[pos] = 0xf0;
    pos += 1;
    buf[pos] = @truncate(version >> 24);
    buf[pos + 1] = @truncate(version >> 16);
    buf[pos + 2] = @truncate(version >> 8);
    buf[pos + 3] = @truncate(version);
    pos += 4;
    buf[pos] = @intCast(dcid_len);
    pos += 1;
    if (dcid_len > 0) _ = c.memcpy(buf + pos, dcid.?, dcid_len);
    pos += dcid_len;
    buf[pos] = @intCast(scid_len);
    pos += 1;
    if (scid_len > 0) _ = c.memcpy(buf + pos, scid.?, scid_len);
    pos += scid_len;
    _ = c.memcpy(buf + pos, token.?, token_len);
    pos += token_len;
    var tag: [16]u8 = undefined;
    const odcid: [*]const u8 = if (original_dcid) |p| p else "";
    if (!retryIntegrityTag(odcid, original_dcid_len, buf, pos, &tag)) return abi.ERR_INVALID;
    _ = c.memcpy(buf + pos, &tag, 16);
    pos += 16;
    if (out_len) |p| p.* = pos;
    return abi.OK;
}
export fn if_quic_conn_feed(conn_in: ?*QuicConn, data: ?[*]const u8, len: usize, now_us_in: u64) callconv(.c) c_int {
    return if_quic_conn_feed_from(conn_in, data, len, now_us_in, null, 0);
}
fn pathAddrFamily(addr: [*]const u8, addr_len: usize) c_int {
    if (addr_len < 2) return -1;
    if (comptime os_is_apple or os_is_bsd) return addr[1];
    return @as(c_int, addr[0]) | (@as(c_int, addr[1]) << 8);
}
fn pathAddrEq(a: [*]const u8, a_len: usize, b: [*]const u8, b_len: usize) bool {
    const fa = pathAddrFamily(a, a_len);
    const fb = pathAddrFamily(b, b_len);
    if (fa < 0 or fa != fb) return false;
    if (fa == 2) {
        if (a_len < 8 or b_len < 8) return false;
        return c.memcmp(a + 2, b + 2, 6) == 0;
    }
    if (fa == af_inet6_c) {
        if (a_len < 28 or b_len < 28) return false;
        return c.memcmp(a + 2, b + 2, 26) == 0;
    }
    return a_len == b_len and c.memcmp(a, b, a_len) == 0;
}
export fn if_quic_conn_feed_from(conn_in: ?*QuicConn, data: ?[*]const u8, len: usize, now_us_in: u64, addr: ?[*]const u8, addr_len: usize) callconv(.c) c_int {
    const conn0 = conn_in orelse return abi.ERR_INVALID;
    conn0.current_feed_path = 0;
    var action: u8 = 0;
    if (addr != null and addr_len > 0 and addr_len <= 128) {
        if (!conn0.current_path.has_addr) {
            action = 1;
        } else if (pathAddrEq(&conn0.current_path.addr, conn0.current_path.addr_len, addr.?, addr_len)) {
            action = 2;
        } else if (conn0.has_candidate_path and conn0.candidate_path.has_addr and pathAddrEq(&conn0.candidate_path.addr, conn0.candidate_path.addr_len, addr.?, addr_len)) {
            conn0.current_feed_path = 1;
            action = 3;
        } else if (conn0.handshake_done and !conn0.local_tp.disable_active_migration) {
            conn0.current_feed_path = 1;
            action = 4;
        } else {
            action = 2;
        }
    }
    const rc = connFeedInternal(conn_in, data, len, now_us_in);
    if (rc != abi.OK or action == 0) return rc;
    switch (action) {
        1 => {
            _ = c.memcpy(&conn0.current_path.addr, addr.?, addr_len);
            conn0.current_path.addr_len = addr_len;
            conn0.current_path.has_addr = true;
            conn0.current_path.bytes_received += len;
        },
        2 => conn0.current_path.bytes_received += len,
        3 => conn0.candidate_path.bytes_received += len,
        4 => {
            conn0.candidate_path = .{};
            _ = c.memcpy(&conn0.candidate_path.addr, addr.?, addr_len);
            conn0.candidate_path.addr_len = addr_len;
            conn0.candidate_path.has_addr = true;
            conn0.candidate_path.passive = true;
            conn0.candidate_path.bytes_received = len;
            _ = crypto.randomBytes(&conn0.candidate_path.challenge_data, 8);
            conn0.candidate_path.challenge_pending = true;
            for (0..conn0.peer_cids.len) |ci| {
                const entry = &conn0.peer_cids[ci];
                if (entry.active and !entry.retired and !(entry.cid_len == conn0.dcid_len and c.memcmp(&entry.cid, &conn0.dcid, conn0.dcid_len) == 0)) {
                    conn0.candidate_path.peer_cid_seq = entry.seq;
                    conn0.candidate_path.has_peer_cid_seq = true;
                    break;
                }
            }
            conn0.has_candidate_path = true;
            conn0.migration_state = 1;
        },
        else => {},
    }
    return rc;
}
fn connBufferPendingPacket(conn: *QuicConn, data: [*]const u8, len: usize) void {
    if (len == 0 or len > 4096 or conn.pending_packet_count >= 16) return;
    if (conn.pending_packets.len + len > 65536) return;
    if (conn.pending_packets.appendCapped(data, len, 262144)) {
        conn.pending_packet_lens[conn.pending_packet_count] = len;
        conn.pending_packet_count += 1;
    }
}
fn connReplayPendingPackets(conn: *QuicConn, now_us: u64) void {
    if (conn.replaying_pending or conn.pending_packet_count == 0) return;
    if (!conn.have_recv_keys[1] and !conn.have_recv_keys[2]) return;
    var replay = DynBuf{};
    defer replay.deinit();
    if (!replay.append(conn.pending_packets.ptr.?, conn.pending_packets.len)) return;
    const lens: [16]usize = conn.pending_packet_lens;
    const count = conn.pending_packet_count;
    conn.pending_packets.len = 0;
    conn.pending_packet_count = 0;
    conn.replaying_pending = true;
    var off: usize = 0;
    for (0..count) |i| {
        _ = connFeedInternal(conn, replay.ptr.? + off, lens[i], now_us);
        off += lens[i];
    }
    conn.replaying_pending = false;
    if (conn.pending_packet_count > 0 and conn.pending_packet_count < count) connReplayPendingPackets(conn, now_us);
}
fn connFeedInternal(conn_in: ?*QuicConn, data: ?[*]const u8, len: usize, now_us_in: u64) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const bytes = data orelse return abi.ERR_INVALID;
    const now_us = if (now_us_in == 0) nowUs() else now_us_in;
    conn.last_activity_us = now_us;
    conn.bytes_received += len;
    var pos: usize = 0;
    while (pos < len) {
        if (bytes[pos] & 0x80 == 0) {
            if (!conn.have_recv_keys[2]) {
                connBufferPendingPacket(conn, bytes + pos, len - pos);
                return abi.OK;
            }
            const packet = bytes + pos;
            const packet_len = len - pos;
            const dcid_len = conn.scid_len;
            if (packet_len < 1 + dcid_len + 1 + 16) return abi.ERR_PARSE;
            const pn_offset = 1 + dcid_len;
            var payload: [4096]u8 = undefined;
            var payload_len: usize = 0;
            var pn: u64 = 0;
            var header_len: usize = 0;
            var rc = if_quic_packet_unprotect(&conn.recv_keys[2], packet, packet_len, pn_offset, conn.largest_recv[2], conn.have_largest_recv[2], &payload, payload.len, &payload_len, &pn, &header_len);
            if (rc != abi.OK) {
                const secret_len: usize = if (conn.app_hash_alg == 1) 48 else 32;
                if (crypto.hkdfExpandLabel(conn.app_hash_alg, &conn.recv_secret_app, "quic ku", @ptrCast(&[_]u8{0}), 0, &conn.next_recv_secret_app, secret_len)) {
                    var next_keys: QuicKeys = undefined;
                    if (if_quic_keys_from_secret(&conn.next_recv_secret_app, secret_len, conn.app_aead_kind, &next_keys) == abi.OK) {
                        rc = if_quic_packet_unprotect(&next_keys, packet, packet_len, pn_offset, conn.largest_recv[2], conn.have_largest_recv[2], &payload, payload.len, &payload_len, &pn, &header_len);
                        if (rc == abi.OK) {
                            conn.recv_keys[2] = next_keys;
                            _ = c.memcpy(&conn.recv_secret_app, &conn.next_recv_secret_app, secret_len);
                            conn.recv_key_phase = !conn.recv_key_phase;
                            if (conn.key_phase == conn.recv_key_phase) {
                                if (crypto.hkdfExpandLabel(conn.app_hash_alg, &conn.send_secret_app, "quic ku", @ptrCast(&[_]u8{0}), 0, &conn.next_send_secret_app, secret_len)) {
                                    var next_send: QuicKeys = undefined;
                                    if (if_quic_keys_from_secret(&conn.next_send_secret_app, secret_len, conn.app_aead_kind, &next_send) == abi.OK) {
                                        conn.send_keys[2] = next_send;
                                        _ = c.memcpy(&conn.send_secret_app, &conn.next_send_secret_app, secret_len);
                                        conn.key_phase = !conn.key_phase;
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if (rc != abi.OK) {
                if (packet_len >= 22) {
                    const token = packet + packet_len - 16;
                    var is_reset = false;
                    if (conn.peer_tp.has_stateless_reset_token and c.memcmp(&conn.peer_tp.stateless_reset_token, token, 16) == 0) is_reset = true;
                    for (0..conn.peer_cids.len) |ci| {
                        const entry = &conn.peer_cids[ci];
                        if (entry.active and c.memcmp(&entry.reset_token, token, 16) == 0) is_reset = true;
                    }
                    if (is_reset) {
                        conn.closed = true;
                        conn.stateless_reset_received = true;
                        return abi.OK;
                    }
                }
                return abi.ERR_PARSE;
            }
            const peer_spin = (packet[0] & 0x20) != 0;
            if (conn.is_server) {
                conn.spin_bit = peer_spin;
            } else if (!conn.have_largest_recv[2] or pn > conn.largest_recv[2]) {
                if (peer_spin != conn.peer_spin_bit) conn.spin_bit = !conn.spin_bit;
                conn.peer_spin_bit = peer_spin;
            }
            _ = if_quic_ack_tracker_on_packet(conn.ack_trackers[2], pn, true, now_us);
            if (!conn.have_largest_recv[2] or pn > conn.largest_recv[2]) conn.largest_recv[2] = pn;
            conn.have_largest_recv[2] = true;
            const frc = connProcessFrames(conn, 2, &payload, payload_len, now_us);
            if (frc != abi.OK) return frc;
            pos = len;
            break;
        }
        var header: QuicPacketHeader = undefined;
        if (if_quic_header_parse(bytes + pos, len - pos, conn.scid_len, &header) != abi.OK) return abi.ERR_PARSE;
        if (header.version == 0) {
            if (conn.is_server or conn.handshake_done) return abi.OK;
            if (header.dcid_len != conn.scid_len or c.memcmp(&header.dcid, &conn.scid, conn.scid_len) != 0) return abi.OK;
            if (header.scid_len != conn.original_dcid_len or c.memcmp(&header.scid, &conn.original_dcid, conn.original_dcid_len) != 0) return abi.OK;
            var vpos = pos + header.header_len;
            if (vpos >= len or (len - vpos) % 4 != 0) return abi.OK;
            while (vpos + 4 <= len) {
                const version = (@as(u32, bytes[vpos]) << 24) | (@as(u32, bytes[vpos + 1]) << 16) | (@as(u32, bytes[vpos + 2]) << 8) | bytes[vpos + 3];
                if (version == 1) return abi.OK;
                vpos += 4;
            }
            conn.closed = true;
            return abi.ERR_UNSUPPORTED;
        }
        if (header.version != 1) {
            if (conn.is_server and !conn.handshake_done and conn.dcid_len == 0) {
                var vn: [128]u8 = undefined;
                var vn_len: usize = 0;
                if (if_quic_version_negotiation_encode(&header.scid, header.scid_len, &header.dcid, header.dcid_len, &vn, vn.len, &vn_len) == abi.OK and vn_len <= 3 * (len - pos)) {
                    conn.pending_datagram.len = 0;
                    _ = conn.pending_datagram.appendCapped(&vn, vn_len, 65536);
                }
                return abi.OK;
            }
            return abi.ERR_UNSUPPORTED;
        }
        const packet_type = header.packet_type;
        if (packet_type == 3) {
            if (conn.is_server) return abi.ERR_PARSE;
            const packet_len = len - pos;
            if (packet_len < header.header_len + 16) return abi.ERR_PARSE;
            var tag: [16]u8 = undefined;
            if (!retryIntegrityTag(&conn.original_dcid, conn.original_dcid_len, bytes + pos, packet_len - 16, &tag)) return abi.ERR_PARSE;
            if (c.memcmp(&tag, bytes + pos + packet_len - 16, 16) != 0) return abi.ERR_PARSE;
            _ = c.memcpy(&conn.peer_scid, &header.scid, header.scid_len);
            conn.peer_scid_len = header.scid_len;
            _ = c.memcpy(&conn.dcid, &header.scid, header.scid_len);
            conn.dcid_len = header.scid_len;
            conn.token.len = 0;
            if (!conn.token.appendCapped(header.token.?, header.token_len, 4096)) return abi.ERR_OOM;
            conn.retry_sent = true;
            var client_keys: QuicKeys = undefined;
            var server_keys: QuicKeys = undefined;
            if (if_quic_initial_keys(&conn.dcid, conn.dcid_len, &client_keys, &server_keys) != abi.OK) return abi.ERR_PARSE;
            conn.send_keys[0] = client_keys;
            conn.recv_keys[0] = server_keys;
            conn.have_send_keys[0] = true;
            conn.have_recv_keys[0] = true;
            conn.crypto_send_next[0] = 0;
            conn.crypto_send_base[0] = 0;
            conn.crypto_send_acked[0] = 0;
            conn.crypto_acked_ranges[0] = @splat(@splat(0));
            for (0..conn.sent_records.len) |i| {
                if (conn.sent_records[i].active and conn.sent_records[i].level == 0) conn.sent_records[i].active = false;
            }
            return abi.OK;
        }
        const is_early_packet = packet_type == 1;
        const level: usize = if (packet_type == 0) 0 else if (packet_type == 2) 1 else if (is_early_packet) 2 else return abi.ERR_PARSE;
        const total_packet_len = header.header_len + @as(usize, @intCast(header.length));
        if (total_packet_len > len - pos) return abi.ERR_PARSE;
        if (conn.is_server and level == 0 and conn.dcid_len == 0) {
            _ = c.memcpy(&conn.original_dcid, &header.dcid, header.dcid_len);
            conn.original_dcid_len = header.dcid_len;
            _ = c.memcpy(&conn.peer_scid, &header.scid, header.scid_len);
            conn.peer_scid_len = header.scid_len;
            _ = c.memcpy(&conn.dcid, &header.scid, header.scid_len);
            conn.dcid_len = header.scid_len;
            _ = connAddPeerCid(conn, 0, &header.scid, header.scid_len, null);
            var client_keys: QuicKeys = undefined;
            var server_keys: QuicKeys = undefined;
            if (if_quic_initial_keys(&header.dcid, header.dcid_len, &client_keys, &server_keys) != abi.OK) return abi.ERR_PARSE;
            conn.recv_keys[0] = client_keys;
            conn.send_keys[0] = server_keys;
            conn.have_recv_keys[0] = true;
            conn.have_send_keys[0] = true;
            if (conn.require_retry and header.token_len == 0) {
                var retry_buf: [256]u8 = undefined;
                const retry_len = connSendRetry(conn, &header.scid, header.scid_len, &retry_buf, retry_buf.len);
                if (retry_len == 0) return abi.ERR_OOM;
                conn.pending_datagram.len = 0;
                _ = conn.pending_datagram.appendCapped(&retry_buf, retry_len, 65536);
                return abi.OK;
            }
            if (conn.require_retry and header.token_len > 0) {
                conn.address_validated = true;
            }
        }
        if (conn.is_server and level == 0 and conn.retry_sent and !conn.address_validated and header.token_len > 0) {
            if (header.token_len != conn.retry_token_expected.len or c.memcmp(header.token.?, &conn.retry_token_expected, header.token_len) != 0) return abi.ERR_PARSE;
            var client_keys: QuicKeys = undefined;
            var server_keys: QuicKeys = undefined;
            if (if_quic_initial_keys(&header.dcid, header.dcid_len, &client_keys, &server_keys) != abi.OK) return abi.ERR_PARSE;
            conn.recv_keys[0] = client_keys;
            conn.send_keys[0] = server_keys;
            conn.have_recv_keys[0] = true;
            conn.have_send_keys[0] = true;
            conn.address_validated = true;
        }
        if (!conn.is_server and conn.peer_scid_len == 0) {
            _ = c.memcpy(&conn.peer_scid, &header.scid, header.scid_len);
            conn.peer_scid_len = header.scid_len;
            if (!conn.retry_sent) {
                _ = c.memcpy(&conn.dcid, &header.scid, header.scid_len);
                conn.dcid_len = header.scid_len;
            }
            _ = connAddPeerCid(conn, 0, &header.scid, header.scid_len, null);
        }
        if (is_early_packet) {
            if (!conn.is_server) return abi.ERR_PARSE;
            if (!conn.have_early_recv_keys) {
                if (conn.early_data_state != 3 and conn.pending_early_count < 16 and total_packet_len <= 4096) {
                    if (conn.pending_early.appendCapped(bytes + pos, total_packet_len, 65536)) {
                        conn.pending_early_lens[conn.pending_early_count] = total_packet_len;
                        conn.pending_early_count += 1;
                    }
                }
                pos += total_packet_len;
                continue;
            }
        } else if (!conn.have_recv_keys[level]) {
            connBufferPendingPacket(conn, bytes + pos, total_packet_len);
            pos += total_packet_len;
            continue;
        }
        const pn_offset = header.header_len;
        var payload: [8192]u8 = undefined;
        var payload_len: usize = 0;
        var pn: u64 = 0;
        var parsed_header_len: usize = 0;
        const recv_keys: *const QuicKeys = if (is_early_packet) &conn.early_recv_keys else &conn.recv_keys[level];
        const rc = if_quic_packet_unprotect(recv_keys, bytes + pos, total_packet_len, pn_offset, conn.largest_recv[level], conn.have_largest_recv[level], &payload, payload.len, &payload_len, &pn, &parsed_header_len);
        if (rc != abi.OK) return abi.ERR_PARSE;
        _ = if_quic_ack_tracker_on_packet(conn.ack_trackers[level], pn, true, now_us);
        if (!conn.have_largest_recv[level] or pn > conn.largest_recv[level]) conn.largest_recv[level] = pn;
        conn.have_largest_recv[level] = true;
        if (is_early_packet) conn.early_bytes_received += payload_len;
        const frc = connProcessFramesEarly(conn, @intCast(level), &payload, payload_len, now_us, is_early_packet);
        if (frc != abi.OK) return frc;
        pos += total_packet_len;
        if (pos < len and bytes[pos] == 0) break;
    }
    connReplayPendingPackets(conn, now_us);
    return abi.OK;
}
export fn if_quic_conn_handshake_done(conn: ?*const QuicConn) callconv(.c) bool {
    return if (conn) |value| value.handshake_done else false;
}
export fn if_quic_conn_closed(conn: ?*const QuicConn) callconv(.c) bool {
    return if (conn) |value| value.closed else true;
}
export fn if_quic_conn_close(conn_in: ?*QuicConn, error_code: u64, reason: ?[*:0]const u8) callconv(.c) void {
    const conn = conn_in orelse return;
    conn.close_error = error_code;
    conn.close_reason_len = 0;
    if (reason) |text| {
        const take = @min(c.strlen(text), conn.close_reason.len);
        _ = c.memcpy(&conn.close_reason, text, take);
        conn.close_reason_len = take;
    }
    if (conn.have_send_keys[2]) {
        conn.close_pending = true;
    } else {
        conn.closed = true;
    }
}
export fn if_quic_conn_ping(conn_in: ?*QuicConn) callconv(.c) void {
    if (conn_in) |conn| conn.ping_pending = true;
}
export fn if_quic_conn_key_update(conn_in: ?*QuicConn) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    if (!conn.handshake_done) return abi.ERR_INVALID;
    const secret_len: usize = if (conn.app_hash_alg == 1) 48 else 32;
    if (crypto.hkdfExpandLabel(conn.app_hash_alg, &conn.send_secret_app, "quic ku", @ptrCast(&[_]u8{0}), 0, &conn.next_send_secret_app, secret_len) == false) return abi.ERR_PARSE;
    var next_keys: QuicKeys = undefined;
    if (if_quic_keys_from_secret(&conn.next_send_secret_app, secret_len, conn.app_aead_kind, &next_keys) != abi.OK) return abi.ERR_PARSE;
    conn.send_keys[2] = next_keys;
    _ = c.memcpy(&conn.send_secret_app, &conn.next_send_secret_app, secret_len);
    conn.key_phase = !conn.key_phase;
    conn.ping_pending = true;
    return abi.OK;
}
export fn if_quic_conn_path_challenge(conn_in: ?*QuicConn) callconv(.c) void {
    const conn = conn_in orelse return;
    _ = crypto.randomBytes(&conn.path_challenge_data, 8);
    conn.path_challenge_pending = true;
}
export fn if_quic_conn_resumed(conn: ?*const QuicConn) callconv(.c) bool {
    return if (conn) |value| value.resumed else false;
}
export fn if_quic_conn_early_data_state(conn: ?*const QuicConn) callconv(.c) c_int {
    return if (conn) |value| @intCast(value.early_data_state) else -1;
}
export fn if_quic_conn_early_data_accepted(conn: ?*const QuicConn) callconv(.c) c_int {
    const value = conn orelse return -1;
    return switch (value.early_data_state) { 2 => 1, 3 => 0, else => -1 };
}
export fn if_quic_conn_early_bytes_sent(conn: ?*const QuicConn) callconv(.c) u64 {
    return if (conn) |value| value.early_bytes_sent else 0;
}
export fn if_quic_conn_early_bytes_received(conn: ?*const QuicConn) callconv(.c) u64 {
    return if (conn) |value| value.early_bytes_received else 0;
}
export fn if_quic_conn_ech_state(conn: ?*const QuicConn) callconv(.c) c_int {
    const value = conn orelse return -1;
    if (value.tls_client) |client| return @intCast(client.ech_state);
    if (value.tls_server) |server| return if (server.ech_accepted) 1 else if (server.ech_rejected) 2 else 0;
    return 0;
}
export fn if_quic_conn_migration_state(conn: ?*const QuicConn) callconv(.c) c_int {
    return if (conn) |value| @intCast(value.migration_state) else -1;
}
export fn if_quic_conn_path_validated(conn: ?*const QuicConn) callconv(.c) bool {
    const value = conn orelse return false;
    if (value.has_candidate_path) return value.candidate_path.validated;
    return value.current_path.validated;
}
export fn if_quic_conn_stateless_reset_received(conn: ?*const QuicConn) callconv(.c) bool {
    return if (conn) |value| value.stateless_reset_received else false;
}
export fn if_quic_conn_active_local_cid_count(conn: ?*const QuicConn) callconv(.c) usize {
    return if (conn) |value| connActiveLocalCids(value) else 0;
}
export fn if_quic_conn_active_peer_cid_count(conn: ?*const QuicConn) callconv(.c) usize {
    return if (conn) |value| connActivePeerCids(value) else 0;
}
export fn if_quic_conn_issue_connection_id(conn_in: ?*QuicConn) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const before = connActiveLocalCids(conn);
    connIssueLocalCids(conn);
    return if (connActiveLocalCids(conn) > before) abi.OK else abi.ERR_UNSUPPORTED;
}
export fn if_quic_conn_rotate_connection_id(conn_in: ?*QuicConn, retire_prior_to: u64) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    if (!conn.handshake_done) return abi.ERR_UNSUPPORTED;
    if (retire_prior_to > conn.next_local_cid_seq) return abi.ERR_INVALID;
    const limit: u64 = if (conn.have_peer_tp) conn.peer_tp.active_cid_limit else 2;
    if (connActiveLocalCids(conn) >= limit + retire_prior_to) return abi.ERR_UNSUPPORTED;
    var cid: [8]u8 = undefined;
    if (!crypto.randomBytes(&cid, 8)) return abi.ERR_OOM;
    const seq = conn.next_local_cid_seq;
    conn.next_local_cid_seq += 1;
    const entry = connAddLocalCid(conn, seq, &cid, 8, true) orelse return abi.ERR_OOM;
    entry.retire_prior_to = retire_prior_to;
    for (0..conn.local_cids.len) |i| {
        const old = &conn.local_cids[i];
        if (old.active and old.seq < retire_prior_to) old.retired = true;
    }
    return abi.OK;
}
export fn if_quic_conn_retire_peer_connection_id(conn_in: ?*QuicConn, sequence: u64) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    var target: ?*CidEntry = null;
    for (0..conn.peer_cids.len) |i| {
        const entry = &conn.peer_cids[i];
        if (entry.active and !entry.retired and entry.seq == sequence) target = entry;
    }
    const entry = target orelse return abi.ERR_NOT_FOUND;
    const is_current = entry.cid_len == conn.dcid_len and c.memcmp(&entry.cid, &conn.dcid, conn.dcid_len) == 0;
    if (is_current) {
        var replacement: ?*CidEntry = null;
        for (0..conn.peer_cids.len) |i| {
            const candidate = &conn.peer_cids[i];
            if (candidate.active and !candidate.retired and candidate.seq != sequence) {
                replacement = candidate;
                break;
            }
        }
        const next = replacement orelse return abi.ERR_UNSUPPORTED;
        _ = c.memcpy(&conn.dcid, &next.cid, next.cid_len);
        conn.dcid_len = next.cid_len;
    }
    entry.retired = true;
    connQueueRetirePeerCid(conn, sequence);
    return abi.OK;
}
export fn if_quic_conn_set_disable_active_migration(conn_in: ?*QuicConn, disabled: bool) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    if (conn.handshake_done) return abi.ERR_UNSUPPORTED;
    if (!conn.is_server) return abi.ERR_UNSUPPORTED;
    conn.local_tp.disable_active_migration = disabled;
    return abi.OK;
}
export fn if_quic_conn_server_set_preferred_address(conn_in: ?*QuicConn, ipv4: ?[*]const u8, ipv4_port: u16, ipv6: ?[*]const u8, ipv6_port: u16) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    if (!conn.is_server or conn.handshake_done or conn.dcid_len != 0) return abi.ERR_UNSUPPORTED;
    if (ipv4) |a| _ = c.memcpy(&conn.local_tp.preferred_ipv4, a, 4);
    conn.local_tp.preferred_ipv4_port = ipv4_port;
    if (ipv6) |a| _ = c.memcpy(&conn.local_tp.preferred_ipv6, a, 16);
    conn.local_tp.preferred_ipv6_port = ipv6_port;
    var cid: [8]u8 = undefined;
    if (!crypto.randomBytes(&cid, 8)) return abi.ERR_OOM;
    _ = c.memcpy(&conn.local_tp.preferred_cid, &cid, 8);
    conn.local_tp.preferred_cid_len = 8;
    const entry = connAddLocalCid(conn, 1, &cid, 8, false) orelse return abi.ERR_OOM;
    _ = c.memcpy(&conn.local_tp.preferred_reset_token, &entry.reset_token, 16);
    conn.local_tp.has_preferred_address = true;
    if (conn.next_local_cid_seq < 2) conn.next_local_cid_seq = 2;
    return abi.OK;
}
export fn if_quic_conn_preferred_address(conn: ?*const QuicConn, ipv4_out: ?[*]u8, ipv4_port_out: ?*u16, ipv6_out: ?[*]u8, ipv6_port_out: ?*u16) callconv(.c) c_int {
    const value = conn orelse return abi.ERR_INVALID;
    if (!value.peer_tp.has_preferred_address) return abi.ERR_NOT_FOUND;
    if (ipv4_out) |p| _ = c.memcpy(p, &value.peer_tp.preferred_ipv4, 4);
    if (ipv4_port_out) |p| p.* = value.peer_tp.preferred_ipv4_port;
    if (ipv6_out) |p| _ = c.memcpy(p, &value.peer_tp.preferred_ipv6, 16);
    if (ipv6_port_out) |p| p.* = value.peer_tp.preferred_ipv6_port;
    return abi.OK;
}
fn connMigrateInternal(conn: *QuicConn, addr: [*]const u8, addr_len: usize, preferred: bool) c_int {
    if (!conn.handshake_done) return abi.ERR_UNSUPPORTED;
    if (conn.peer_tp.disable_active_migration and !preferred) return abi.ERR_UNSUPPORTED;
    if (addr_len == 0 or addr_len > 128) return abi.ERR_INVALID;
    var chosen: ?*CidEntry = null;
    if (preferred) {
        for (0..conn.peer_cids.len) |i| {
            const entry = &conn.peer_cids[i];
            if (entry.active and !entry.retired and entry.seq == 1) chosen = entry;
        }
    } else {
        for (0..conn.peer_cids.len) |i| {
            const entry = &conn.peer_cids[i];
            if (entry.active and !entry.retired and !(entry.cid_len == conn.dcid_len and c.memcmp(&entry.cid, &conn.dcid, conn.dcid_len) == 0)) {
                chosen = entry;
                break;
            }
        }
    }
    const entry = chosen orelse return abi.ERR_UNSUPPORTED;
    conn.candidate_path = .{};
    _ = c.memcpy(&conn.candidate_path.addr, addr, addr_len);
    conn.candidate_path.addr_len = addr_len;
    conn.candidate_path.has_addr = true;
    conn.candidate_path.passive = false;
    conn.candidate_path.peer_cid_seq = entry.seq;
    conn.candidate_path.has_peer_cid_seq = true;
    if (!crypto.randomBytes(&conn.candidate_path.challenge_data, 8)) return abi.ERR_OOM;
    conn.candidate_path.challenge_pending = true;
    conn.has_candidate_path = true;
    conn.migration_state = 1;
    conn.ping_pending = true;
    return abi.OK;
}
export fn if_quic_conn_migrate_to(conn_in: ?*QuicConn, addr: ?[*]const u8, addr_len: usize) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const a = addr orelse return abi.ERR_INVALID;
    return connMigrateInternal(conn, a, addr_len, false);
}
export fn if_quic_conn_migrate(conn_in: ?*QuicConn) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    if (conn.peer_tp.has_preferred_address) return if_quic_conn_migrate_to_preferred(conn);
    if (!conn.current_path.has_addr) return abi.ERR_UNSUPPORTED;
    var addr: [128]u8 = conn.current_path.addr;
    return connMigrateInternal(conn, &addr, conn.current_path.addr_len, false);
}
export fn if_quic_conn_migrate_to_preferred(conn_in: ?*QuicConn) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    if (!conn.peer_tp.has_preferred_address) return abi.ERR_NOT_FOUND;
    var addr: [28]u8 = @splat(0);
    var addr_len: usize = 16;
    const use_v6 = conn.peer_tp.preferred_ipv6_port != 0 and conn.peer_tp.preferred_ipv4_port == 0;
    if (use_v6) {
        const family: u16 = switch (builtin.os.tag) {
            .windows => 23,
            .macos, .ios, .tvos, .watchos, .visionos => 30,
            else => 10,
        };
        addr[0] = @truncate(family);
        addr[1] = @truncate(family >> 8);
        addr[2] = @truncate(conn.peer_tp.preferred_ipv6_port >> 8);
        addr[3] = @truncate(conn.peer_tp.preferred_ipv6_port);
        _ = c.memcpy(addr[8..].ptr, &conn.peer_tp.preferred_ipv6, 16);
        addr_len = 28;
    } else {
        addr[0] = 2;
        addr[1] = 0;
        addr[2] = @truncate(conn.peer_tp.preferred_ipv4_port >> 8);
        addr[3] = @truncate(conn.peer_tp.preferred_ipv4_port);
        _ = c.memcpy(addr[4..].ptr, &conn.peer_tp.preferred_ipv4, 4);
        addr_len = 16;
    }
    return connMigrateInternal(conn, &addr, addr_len, true);
}
export fn if_quic_stateless_reset(token: ?[*]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const tok = token orelse return abi.ERR_INVALID;
    const buffer = out orelse return abi.ERR_INVALID;
    if (cap < 21) return abi.ERR_INVALID;
    const total: usize = @min(cap, 32);
    if (!crypto.randomBytes(buffer, total - 16)) return abi.ERR_OOM;
    buffer[0] = (buffer[0] & 0x3f) | 0x40;
    _ = c.memcpy(buffer + total - 16, tok, 16);
    if (out_len) |p| p.* = total;
    return abi.OK;
}
export fn if_quic_conn_open_stream(conn_in: ?*QuicConn, bidi: bool, out_id: ?*u64) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const id = if (bidi) conn.next_bidi_stream else conn.next_uni_stream;
    const limit = if (bidi) conn.peer_max_streams_bidi else conn.peer_max_streams_uni;
    const index = id >> 2;
    if (conn.have_peer_tp and index >= limit) return abi.ERR_UNSUPPORTED;
    if (bidi) {
        conn.next_bidi_stream += 4;
    } else {
        conn.next_uni_stream += 4;
    }
    _ = conn.streamById(id, true) orelse return abi.ERR_OOM;
    if (out_id) |p| p.* = id;
    return abi.OK;
}
export fn if_quic_conn_stream_send(conn_in: ?*QuicConn, stream_id: u64, data: ?[*]const u8, len: usize, fin: bool) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const stream = conn.streamById(stream_id, true) orelse return abi.ERR_OOM;
    if (len > 0 and (stream.reset_sent or stream.send_fin)) return abi.ERR_INVALID;
    if (len > 0) {
        const bytes = data orelse return abi.ERR_INVALID;
        if (len > 67108864 or stream.send_buf.len > 67108864 - len) return abi.ERR_OOM;
        var send_total: usize = 0;
        for (0..conn.streams.len) |si| {
            if (conn.streams[si].used) send_total += conn.streams[si].send_buf.len;
        }
        if (send_total > 67108864 or len > 67108864 - send_total) return abi.ERR_OOM;
        if (!stream.send_buf.append(bytes, len)) return abi.ERR_OOM;
    }
    if (fin) stream.send_fin = true;
    return abi.OK;
}
export fn if_quic_conn_stream_recv(conn_in: ?*QuicConn, stream_id: u64, out: ?[*]u8, cap: usize, out_len: ?*usize, out_fin: ?*bool) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const buffer = out orelse return abi.ERR_INVALID;
    const stream = conn.streamById(stream_id, false) orelse return abi.ERR_NOT_FOUND;
    const contiguous = if_quic_recv_stream_contiguous(stream.recv);
    if (contiguous == 0) {
        if (out_len) |p| p.* = 0;
        if (out_fin) |p| p.* = stream.recv.?.fin_offset >= 0 and stream.h3_pos >= @as(usize, @intCast(stream.recv.?.fin_offset));
        return abi.OK;
    }
    const take = @min(cap, contiguous);
    var read_len: usize = 0;
    var fin = false;
    if (if_quic_recv_stream_read(stream.recv, buffer, take, &read_len, &fin) != abi.OK) return abi.ERR_PARSE;
    stream.h3_pos += read_len;
    conn.conn_recv_consumed += read_len;
    if (conn.conn_recv_consumed + 8388608 > conn.conn_recv_advertised) {
        conn.conn_recv_advertised += 16777216;
        conn.max_data_pending = true;
    }
    if (stream.h3_pos + 524288 > stream.recv_advertised) {
        const next_advertised = stream.recv_advertised + 1048576;
        var tmp: [64]u8 = undefined;
        var frame_len: usize = 0;
        if (if_quic_frame_encode_simple(0x11, stream_id, next_advertised, 0, null, 0, false, &tmp, tmp.len, &frame_len) == abi.OK and conn.pending_frames.appendCapped(&tmp, frame_len, 262144)) {
            stream.recv_advertised = next_advertised;
        }
    }
    if (out_len) |p| p.* = read_len;
    if (out_fin) |p| p.* = stream.recv.?.fin_offset >= 0 and stream.h3_pos >= @as(usize,@intCast(stream.recv.?.fin_offset));
    return abi.OK;
}
export fn if_quic_conn_stream_reset(conn_in: ?*QuicConn, stream_id: u64, error_code: u64) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const stream = conn.streamById(stream_id, true) orelse return abi.ERR_OOM;
    if (stream.reset_sent) return abi.OK;
    var tmp: [64]u8 = undefined;
    var frame_len: usize = 0;
    if (if_quic_frame_encode_simple(0x04, stream_id, error_code, stream.send_base + @as(u64, @intCast(stream.send_buf.len)), null, 0, false, &tmp, tmp.len, &frame_len) != abi.OK) return abi.ERR_PARSE;
    if (!conn.pending_frames.appendCapped(&tmp, frame_len, 262144)) return abi.ERR_OOM;
    stream.reset_sent = true;
    return abi.OK;
}
export fn if_quic_conn_stop_sending(conn_in: ?*QuicConn, stream_id: u64, error_code: u64) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    var tmp: [64]u8 = undefined;
    var frame_len: usize = 0;
    if (if_quic_frame_encode_simple(0x05, stream_id, error_code, 0, null, 0, false, &tmp, tmp.len, &frame_len) != abi.OK) return abi.ERR_PARSE;
    if (!conn.pending_frames.appendCapped(&tmp, frame_len, 262144)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_quic_conn_send_datagram(conn_in: ?*QuicConn, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const bytes = data orelse return abi.ERR_INVALID;
    if (!conn.have_peer_tp or conn.peer_tp.max_datagram_frame_size == 0) return abi.ERR_UNSUPPORTED;
    if (len > conn.peer_tp.max_datagram_frame_size) return abi.ERR_INVALID;
    if (conn.datagram_send_count >= 64) return abi.ERR_OOM;
    if (!conn.datagram_send.appendCapped(bytes, len, 1048576)) return abi.ERR_OOM;
    conn.datagram_send_lens[conn.datagram_send_count] = len;
    conn.datagram_send_count += 1;
    return abi.OK;
}
export fn if_quic_conn_recv_datagram(conn_in: ?*QuicConn, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const buffer = out orelse return abi.ERR_INVALID;
    if (conn.datagram_recv_count == 0) {
        if (out_len) |p| p.* = 0;
        return 0;
    }
    const len = conn.datagram_recv_lens[0];
    if (len > cap) return abi.ERR_INVALID;
    _ = c.memcpy(buffer, conn.datagram_recv.ptr, len);
    const remaining = conn.datagram_recv.len - len;
    if (remaining > 0) _ = c.memmove(conn.datagram_recv.ptr.?, conn.datagram_recv.ptr.? + len, remaining);
    conn.datagram_recv.len = remaining;
    for (1..conn.datagram_recv_count) |i| conn.datagram_recv_lens[i - 1] = conn.datagram_recv_lens[i];
    conn.datagram_recv_count -= 1;
    conn.datagram_recv.compact();
    if (out_len) |p| p.* = len;
    return 1;
}

pub const H3HeadersFn = *const fn (?*anyopaque, u64, ?[*]const Net2OwnedHeader, usize) callconv(.c) c_int;
pub const H3DataFn = *const fn (?*anyopaque, u64, [*]const u8, usize) callconv(.c) c_int;
pub const H3Session = struct {
    conn: ?*QuicConn = null,
    on_headers: ?H3HeadersFn = null,
    on_data: ?H3DataFn = null,
    cb_ctx: ?*anyopaque = null,
    discard_body: bool = false,
    is_server: bool = false,
    qpack_enc: ?*QpackEncoder = null,
    qpack_dec: ?*QpackDecoder = null,
    control_stream: u64 = 0,
    qpack_enc_stream: u64 = 0,
    qpack_dec_stream: u64 = 0,
    started: bool = false,
    start_stage: u8 = 0,
    peer_settings_received: bool = false,
    peer_qpack_max_capacity: u64 = 0,
    peer_qpack_blocked_streams: u64 = 0,
    peer_max_field_section_size: u64 = 0,
    goaway_received: bool = false,
    goaway_id: u64 = 0,
    next_push_id: u64 = 0,
    max_push_id: u64 = 0,
    has_max_push_id: bool = false,
};
fn h3SendFrame(session: *H3Session, stream_id: u64, frame_type: u64, payload: ?[*]const u8, payload_len: usize, fin: bool) c_int {
    var buf = DynBuf{};
    defer buf.deinit();
    var header: [16]u8 = undefined;
    var w = Writer{ .out = &header, .cap = header.len };
    if (!varintWrite(&w, frame_type)) return abi.ERR_PARSE;
    if (!varintWrite(&w, payload_len)) return abi.ERR_PARSE;
    if (!buf.append(&header, w.len)) return abi.ERR_OOM;
    if (payload_len > 0) {
        if (!buf.append(payload.?, payload_len)) return abi.ERR_OOM;
    }
    return if_quic_conn_stream_send(session.conn, stream_id, buf.ptr, buf.len, fin);
}
fn h3Start(session: *H3Session) c_int {
    if (session.started) return abi.OK;
    if (session.start_stage == 0) {
        var id: u64 = 0;
        if (if_quic_conn_open_stream(session.conn, false, &id) != abi.OK) return abi.ERR_OOM;
        session.control_stream = id;
        if (if_quic_conn_open_stream(session.conn, false, &id) != abi.OK) return abi.ERR_OOM;
        session.qpack_enc_stream = id;
        if (if_quic_conn_open_stream(session.conn, false, &id) != abi.OK) return abi.ERR_OOM;
        session.qpack_dec_stream = id;
        session.start_stage = 1;
    }
    const type_streams = [_]u64{ session.control_stream, session.qpack_enc_stream, session.qpack_dec_stream };
    const type_bytes = [_]u8{ 0, 2, 3 };
    while (session.start_stage >= 1 and session.start_stage <= 3) {
        const at = session.start_stage - 1;
        var type_byte: [1]u8 = .{type_bytes[at]};
        const rc = if_quic_conn_stream_send(session.conn, type_streams[at], &type_byte, 1, false);
        if (rc != abi.OK) return rc;
        session.start_stage += 1;
    }
    if (session.start_stage == 4) {
        const ids = [_]u64{ 0x01, 0x06, 0x07, 0x08, 0x33 };
        const values = [_]u64{ 4096, 1048576, 16, 1, 1 };
        var settings: [128]u8 = undefined;
        var settings_len: usize = 0;
        if (if_h3_settings_encode(&ids, &values, ids.len, &settings, settings.len, &settings_len) != abi.OK) return abi.ERR_PARSE;
        const rc = if_quic_conn_stream_send(session.conn, session.control_stream, &settings, settings_len, false);
        if (rc != abi.OK) return rc;
        session.start_stage = 5;
    }
    if (session.start_stage == 5) {
        if (!session.is_server) {
            var payload: [8]u8 = undefined;
            var w = Writer{ .out = &payload, .cap = payload.len };
            _ = varintWrite(&w, 16);
            const rc = h3SendFrame(session, session.control_stream, 0x0d, &payload, w.len, false);
            if (rc != abi.OK) return rc;
            session.max_push_id = 16;
            session.has_max_push_id = true;
        }
        session.start_stage = 6;
    }
    session.started = true;
    return abi.OK;
}
export fn if_h3_session_new(conn_in: ?*QuicConn) callconv(.c) ?*H3Session {
    const conn = conn_in orelse return null;
    const session = abi.create(H3Session) orelse return null;
    session.* = .{};
    session.conn = conn;
    session.is_server = conn.is_server;
    session.qpack_enc = if_qpack_encoder_new(0);
    _ = if_qpack_encoder_set_blocked_limit(session.qpack_enc, 0);
    session.qpack_dec = if_qpack_decoder_new(4096);
    if (session.qpack_enc == null or session.qpack_dec == null) {
        if_h3_session_destroy(session);
        return null;
    }
    if (h3Start(session) != abi.OK) {
        if_h3_session_destroy(session);
        return null;
    }
    return session;
}
export fn if_h3_session_destroy(session_in: ?*H3Session) callconv(.c) void {
    const session = session_in orelse return;
    if_qpack_encoder_destroy(session.qpack_enc);
    if_qpack_decoder_destroy(session.qpack_dec);
    c.free(session);
}
fn h3EncodeHeaders(session: *H3Session, stream_id: u64, headers: [*]const Net2Header, count: usize, out: *DynBuf) c_int {
    var block: [65536]u8 = undefined;
    var block_len: usize = 0;
    var stream_data: [65536]u8 = undefined;
    var stream_len: usize = 0;
    const enc = session.qpack_enc orelse return abi.ERR_INVALID;
    var backup = QpackTable{};
    if (!qpackTableClone(&enc.table, &backup)) return abi.ERR_OOM;
    const saved_known = enc.known_received;
    const saved_capacity_sent = enc.capacity_sent;
    const saved_blocked_encodes = enc.blocked_encodes;
    const saved_blocked_streams = enc.blocked_streams;
    const rc = if_qpack_encode_state_stream(enc, headers, count, true, &block, block.len, &block_len, &stream_data, stream_data.len, &stream_len, stream_id);
    if (rc != abi.OK) {
        backup.deinit();
        return rc;
    }
    if (stream_len > 0) {
        const send_rc = if_quic_conn_stream_send(session.conn, session.qpack_enc_stream, &stream_data, stream_len, false);
        if (send_rc != abi.OK) {
            enc.table.deinit();
            enc.table = backup;
            enc.known_received = saved_known;
            enc.capacity_sent = saved_capacity_sent;
            enc.blocked_encodes = saved_blocked_encodes;
            enc.blocked_streams = saved_blocked_streams;
            return send_rc;
        }
    }
    backup.deinit();
    if (!out.append(&block, block_len)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_h3_client_request(session_in: ?*H3Session, headers: ?[*]const Net2Header, count: usize, body: ?[*]const u8, body_len: usize, out_stream_id: ?*u64) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    if (session.is_server) return abi.ERR_INVALID;
    const header_list = headers orelse return abi.ERR_INVALID;
    var stream_id: u64 = 0;
    const open_rc = if_quic_conn_open_stream(session.conn, true, &stream_id);
    if (open_rc != abi.OK) return open_rc;
    var block = DynBuf{};
    defer block.deinit();
    const enc_rc = h3EncodeHeaders(session, stream_id, header_list, count, &block);
    if (enc_rc != abi.OK) return enc_rc;
    var rc = h3SendFrame(session, stream_id, 0x01, block.ptr, block.len, body_len == 0);
    if (rc != abi.OK) return rc;
    if (body_len > 0) {
        rc = h3SendFrame(session, stream_id, 0x00, body, body_len, true);
        if (rc != abi.OK) return rc;
    }
    if (out_stream_id) |p| p.* = stream_id;
    return abi.OK;
}
export fn if_h3_server_respond(session_in: ?*H3Session, stream_id: u64, headers: ?[*]const Net2Header, count: usize, body: ?[*]const u8, body_len: usize) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    if (!session.is_server) return abi.ERR_INVALID;
    const header_list = headers orelse return abi.ERR_INVALID;
    var block = DynBuf{};
    defer block.deinit();
    const enc_rc = h3EncodeHeaders(session, stream_id, header_list, count, &block);
    if (enc_rc != abi.OK) return enc_rc;
    var rc = h3SendFrame(session, stream_id, 0x01, block.ptr, block.len, body_len == 0);
    if (rc != abi.OK) return rc;
    if (body_len > 0) {
        rc = h3SendFrame(session, stream_id, 0x00, body, body_len, true);
    }
    return rc;
}
fn h3ValidateTrailers(headers: [*]const Net2Header, count: usize) bool {
    const forbidden = [_][]const u8{ "content-length", "trailer", "te", "host", "connection", "keep-alive", "proxy-connection", "transfer-encoding", "upgrade" };
    for (0..count) |i| {
        const name = headers[i].name orelse return false;
        const value = headers[i].value orelse return false;
        const nlen = c.strlen(name);
        if (nlen == 0 or name[0] == ':') return false;
        for (0..nlen) |j| {
            const ch = name[j];
            if (ch >= 'A' and ch <= 'Z') return false;
            if (ch <= ' ' or ch == ':' or ch == 0x7f) return false;
        }
        const vlen = c.strlen(value);
        for (0..vlen) |j| {
            if (value[j] == '\r' or value[j] == '\n' or value[j] == 0) return false;
        }
        for (forbidden) |bad| {
            if (nlen == bad.len and c.memcmp(name, bad.ptr, nlen) == 0) return false;
        }
    }
    return true;
}
fn h3SendHeadersBodyTrailers(session: *H3Session, stream_id: u64, headers: [*]const Net2Header, count: usize, body: ?[*]const u8, body_len: usize, trailers: ?[*]const Net2Header, trailer_count: usize) c_int {
    if (trailer_count > 0) {
        const trailer_list = trailers orelse return abi.ERR_INVALID;
        if (!h3ValidateTrailers(trailer_list, trailer_count)) return abi.ERR_INVALID;
    }
    var block = DynBuf{};
    defer block.deinit();
    var rc = h3EncodeHeaders(session, stream_id, headers, count, &block);
    if (rc != abi.OK) return rc;
    rc = h3SendFrame(session, stream_id, 0x01, block.ptr, block.len, body_len == 0 and trailer_count == 0);
    if (rc != abi.OK) return rc;
    if (body_len > 0) {
        rc = h3SendFrame(session, stream_id, 0x00, body, body_len, trailer_count == 0);
        if (rc != abi.OK) return rc;
    }
    if (trailer_count > 0) {
        var trailer_block = DynBuf{};
        defer trailer_block.deinit();
        rc = h3EncodeHeaders(session, stream_id, trailers.?, trailer_count, &trailer_block);
        if (rc != abi.OK) return rc;
        rc = h3SendFrame(session, stream_id, 0x01, trailer_block.ptr, trailer_block.len, true);
    }
    return rc;
}
export fn if_h3_client_request_trailers(session_in: ?*H3Session, headers: ?[*]const Net2Header, count: usize, body: ?[*]const u8, body_len: usize, trailers: ?[*]const Net2Header, trailer_count: usize, out_stream_id: ?*u64) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    if (session.is_server) return abi.ERR_INVALID;
    const header_list = headers orelse return abi.ERR_INVALID;
    if (trailer_count > 0 and (trailers == null or !h3ValidateTrailers(trailers.?, trailer_count))) return abi.ERR_INVALID;
    var stream_id: u64 = 0;
    const open_rc = if_quic_conn_open_stream(session.conn, true, &stream_id);
    if (open_rc != abi.OK) return open_rc;
    const rc = h3SendHeadersBodyTrailers(session, stream_id, header_list, count, body, body_len, trailers, trailer_count);
    if (rc != abi.OK) return rc;
    if (out_stream_id) |p| p.* = stream_id;
    return abi.OK;
}
export fn if_h3_server_respond_trailers(session_in: ?*H3Session, stream_id: u64, headers: ?[*]const Net2Header, count: usize, body: ?[*]const u8, body_len: usize, trailers: ?[*]const Net2Header, trailer_count: usize) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    if (!session.is_server) return abi.ERR_INVALID;
    const header_list = headers orelse return abi.ERR_INVALID;
    return h3SendHeadersBodyTrailers(session, stream_id, header_list, count, body, body_len, trailers, trailer_count);
}
export fn if_h3_server_push(session_in: ?*H3Session, request_stream_id: u64, headers: ?[*]const Net2Header, count: usize, body: ?[*]const u8, body_len: usize, out_push_id: ?*u64) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    if (!session.is_server) return abi.ERR_INVALID;
    const header_list = headers orelse return abi.ERR_INVALID;
    const push_id = session.next_push_id;
    session.next_push_id += 1;
    var block = DynBuf{};
    defer block.deinit();
    const enc_rc = h3EncodeHeaders(session, request_stream_id, header_list, count, &block);
    if (enc_rc != abi.OK) return enc_rc;
    var promise = DynBuf{};
    defer promise.deinit();
    var id_buf: [8]u8 = undefined;
    var w = Writer{ .out = &id_buf, .cap = id_buf.len };
    _ = varintWrite(&w, push_id);
    _ = promise.append(&id_buf, w.len);
    _ = promise.append(block.ptr.?, block.len);
    var rc = h3SendFrame(session, request_stream_id, 0x05, promise.ptr, promise.len, false);
    if (rc != abi.OK) return rc;
    var push_stream: u64 = 0;
    rc = if_quic_conn_open_stream(session.conn, false, &push_stream);
    if (rc != abi.OK) return rc;
    var prefix: [16]u8 = undefined;
    var pw = Writer{ .out = &prefix, .cap = prefix.len };
    _ = varintWrite(&pw, 1);
    _ = varintWrite(&pw, push_id);
    _ = if_quic_conn_stream_send(session.conn, push_stream, &prefix, pw.len, false);
    rc = h3SendFrame(session, push_stream, 0x01, block.ptr, block.len, body_len == 0);
    if (rc != abi.OK) return rc;
    if (body_len > 0) rc = h3SendFrame(session, push_stream, 0x00, body, body_len, true);
    if (out_push_id) |p| p.* = push_id;
    return rc;
}
export fn if_h3_goaway(session_in: ?*H3Session, id: u64) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    var payload: [8]u8 = undefined;
    var w = Writer{ .out = &payload, .cap = payload.len };
    _ = varintWrite(&w, id);
    return h3SendFrame(session, session.control_stream, 0x07, &payload, w.len, false);
}
export fn if_h3_cancel_push(session_in: ?*H3Session, push_id: u64) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    var payload: [8]u8 = undefined;
    var w = Writer{ .out = &payload, .cap = payload.len };
    _ = varintWrite(&w, push_id);
    return h3SendFrame(session, session.control_stream, 0x03, &payload, w.len, false);
}
fn h3StoreHeaders(session: *H3Session, stream: *QuicStreamState, headers: ?[*]Net2OwnedHeader, count: usize) c_int {
    var informational = false;
    if (!stream.h3_headers_done and headers != null) {
        for (0..count) |i| {
            if (c.strcmp(headers.?[i].name.?, ":status") == 0) {
                const status = c.strtol(headers.?[i].value.?, null, 10);
                if (status >= 100 and status < 200 and status != 101) informational = true;
            }
        }
    }
    if (informational) {
        freeOwned(stream.h3_info_headers, stream.h3_info_header_count);
        stream.h3_info_headers = headers;
        stream.h3_info_header_count = count;
    } else if (stream.h3_headers_done) {
        freeOwned(stream.h3_trailers, stream.h3_trailer_count);
        stream.h3_trailers = headers;
        stream.h3_trailer_count = count;
    } else {
        stream.h3_headers = headers;
        stream.h3_header_count = count;
        stream.h3_headers_done = true;
    }
    if (session.on_headers) |cb| {
        const rc = cb(session.cb_ctx, stream.id, headers, count);
        if (rc == 2) {
            stream.h3_discard_body = true;
            return abi.OK;
        }
        return rc;
    }
    return abi.OK;
}
fn h3DeliverData(session: *H3Session, stream: *QuicStreamState, data: [*]const u8, len: usize) c_int {
    if (len == 0 or stream.h3_discard_body or session.discard_body) return abi.OK;
    if (session.on_data) |cb| return cb(session.cb_ctx, stream.id, data, len);
    if (len > 67108864 or stream.h3_body.len > 67108864 - len) return abi.ERR_PARSE;
    if (session.conn) |conn| {
        var total: usize = 0;
        for (0..conn.streams.len) |i| {
            if (conn.streams[i].used) total += conn.streams[i].h3_body.len;
        }
        if (len > 67108864 or total > 67108864 - len) return abi.ERR_PARSE;
    }
    if (!stream.h3_body.append(data, len)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_h3_session_set_callbacks(session_in: ?*H3Session, on_headers: ?H3HeadersFn, on_data: ?H3DataFn, ctx: ?*anyopaque, discard_body: bool) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    session.on_headers = on_headers;
    session.on_data = on_data;
    session.cb_ctx = ctx;
    session.discard_body = discard_body;
    return abi.OK;
}
fn h3ProcessBuffered(session: *H3Session, stream: *QuicStreamState) c_int {
    const is_uni = stream.id & 2 != 0;
    const peer_initiated = ((stream.id & 1) == 1) == !session.is_server or ((stream.id & 1) == 0) == session.is_server;
    if (is_uni and peer_initiated and stream.h3_kind == 0) {
        if (stream.h3_buf.len == 0) return abi.OK;
        var stream_type: u64 = 0;
        var used: usize = 0;
        if (varintDecode(stream.h3_buf.ptr.?, stream.h3_buf.len, &stream_type, &used) != abi.OK) return abi.OK;
        stream.h3_kind = switch (stream_type) {
            0 => 1,
            1 => 5,
            2 => 2,
            3 => 3,
            else => 6,
        };
        const remaining = stream.h3_buf.len - used;
        if (remaining > 0) _ = c.memmove(stream.h3_buf.ptr.?, stream.h3_buf.ptr.? + used, remaining);
        stream.h3_buf.len = remaining;
        if (stream.h3_kind == 5) {
            var push_id: u64 = 0;
            var push_used: usize = 0;
            if (stream.h3_buf.len > 0 and varintDecode(stream.h3_buf.ptr.?, stream.h3_buf.len, &push_id, &push_used) == abi.OK) {
                stream.h3_push_id = push_id;
                const rem2 = stream.h3_buf.len - push_used;
                if (rem2 > 0) _ = c.memmove(stream.h3_buf.ptr.?, stream.h3_buf.ptr.? + push_used, rem2);
                stream.h3_buf.len = rem2;
            }
        }
    }
    if (stream.h3_kind == 2) {
        if (stream.h3_buf.len > 0) {
            const rc = if_qpack_decoder_on_encoder_data(session.qpack_dec, stream.h3_buf.ptr, stream.h3_buf.len);
            if (rc != abi.OK) return rc;
            stream.h3_buf.len = 0;
            for (0..session.conn.?.streams.len) |i| {
                const other = &session.conn.?.streams[i];
                if (other.used and other.h3_blocked_payload.len > 0) {
                    _ = h3ProcessStream(session, other);
                }
            }
        }
        return abi.OK;
    }
    if (stream.h3_kind == 3) {
        if (stream.h3_buf.len > 0) {
            const rc = if_qpack_encoder_on_decoder_data(session.qpack_enc, stream.h3_buf.ptr, stream.h3_buf.len);
            if (rc != abi.OK) return rc;
            stream.h3_buf.len = 0;
        }
        return abi.OK;
    }
    if (stream.h3_kind == 6) {
        stream.h3_buf.len = 0;
        return abi.OK;
    }
    if (!is_uni and stream.h3_kind == 0) stream.h3_kind = 4;
    if (stream.h3_blocked_payload.len > 0) {
        var headers: ?[*]Net2OwnedHeader = null;
        var count: usize = 0;
        var ack: [64]u8 = undefined;
        var ack_len: usize = 0;
        const rc = if_qpack_decode_state(session.qpack_dec, stream.h3_blocked_payload.ptr, stream.h3_blocked_payload.len, stream.id, &headers, &count, &ack, ack.len, &ack_len);
        if (rc == abi.OK) {
            { const store_rc = h3StoreHeaders(session, stream, headers, count); if (store_rc != abi.OK) return store_rc; }
            if (ack_len > 0) _ = if_quic_conn_stream_send(session.conn, session.qpack_dec_stream, &ack, ack_len, false);
            stream.h3_blocked_payload.len = 0;
        } else if (rc != abi.ERR_UNSUPPORTED) {
            return rc;
        } else {
            return abi.OK;
        }
    }
    while (stream.h3_buf.len > 0) {
        if (stream.h3_data_active) {
            const take: usize = @intCast(@min(stream.h3_data_remaining, @as(u64, @intCast(stream.h3_buf.len))));
            const drc = h3DeliverData(session, stream, stream.h3_buf.ptr.?, take);
            if (drc != abi.OK) return drc;
            const remaining = stream.h3_buf.len - take;
            if (remaining > 0) _ = c.memmove(stream.h3_buf.ptr.?, stream.h3_buf.ptr.? + take, remaining);
            stream.h3_buf.len = remaining;
            stream.h3_data_remaining -= take;
            if (stream.h3_data_remaining == 0) stream.h3_data_active = false;
            continue;
        }
        var frame_type: u64 = 0;
        var payload: ?[*]const u8 = null;
        var payload_len: usize = 0;
        var consumed: usize = 0;
        if (stream.h3_kind == 4 or stream.h3_kind == 5) {
            var type_used: usize = 0;
            if (varintDecode(stream.h3_buf.ptr.?, stream.h3_buf.len, &frame_type, &type_used) != abi.OK) break;
            if (frame_type == 0) {
                var frame_len: u64 = 0;
                var len_used: usize = 0;
                if (varintDecode(stream.h3_buf.ptr.? + type_used, stream.h3_buf.len - type_used, &frame_len, &len_used) != abi.OK) break;
                const header_len = type_used + len_used;
                const avail = stream.h3_buf.len - header_len;
                const take: usize = @intCast(@min(frame_len, @as(u64, @intCast(avail))));
                const drc = h3DeliverData(session, stream, stream.h3_buf.ptr.? + header_len, take);
                if (drc != abi.OK) return drc;
                const remaining = stream.h3_buf.len - header_len - take;
                if (remaining > 0) _ = c.memmove(stream.h3_buf.ptr.?, stream.h3_buf.ptr.? + header_len + take, remaining);
                stream.h3_buf.len = remaining;
                if (take < frame_len) {
                    stream.h3_data_remaining = frame_len - take;
                    stream.h3_data_active = true;
                }
                continue;
            }
        }
        const parse_rc = if_h3_frame_parse(stream.h3_buf.ptr, stream.h3_buf.len, &frame_type, &payload, &payload_len, &consumed);
        if (parse_rc != abi.OK) break;
        if (stream.h3_kind == 1) {
            if (frame_type == 0x04) {
                var ids: [32]u64 = undefined;
                var values: [32]u64 = undefined;
                var count: usize = 0;
                if (if_h3_settings_parse(payload, payload_len, &ids, &values, 32, &count) != abi.OK) return abi.ERR_PARSE;
                for (0..count) |i| {
                    switch (ids[i]) {
                        0x01 => {
                            session.peer_qpack_max_capacity = values[i];
                            _ = if_qpack_encoder_set_capacity(session.qpack_enc, @intCast(@min(values[i], 4294967295)), 4096);
                        },
                        0x06 => session.peer_max_field_section_size = values[i],
                        0x07 => {
                            session.peer_qpack_blocked_streams = values[i];
                            _ = if_qpack_encoder_set_blocked_limit(session.qpack_enc, values[i]);
                        },
                        else => {},
                    }
                }
                session.peer_settings_received = true;
            } else if (frame_type == 0x07) {
                var id: u64 = 0;
                var used: usize = 0;
                if (payload_len > 0 and varintDecode(payload.?, payload_len, &id, &used) == abi.OK) {
                    session.goaway_received = true;
                    session.goaway_id = id;
                }
            } else if (frame_type == 0x0d) {
                var id: u64 = 0;
                var used: usize = 0;
                if (payload_len > 0 and varintDecode(payload.?, payload_len, &id, &used) == abi.OK) {
                    session.max_push_id = id;
                    session.has_max_push_id = true;
                }
            }
        } else if (stream.h3_kind == 4 or stream.h3_kind == 5) {
            if (frame_type == 0x01) {
                var headers: ?[*]Net2OwnedHeader = null;
                var count: usize = 0;
                var ack: [64]u8 = undefined;
                var ack_len: usize = 0;
                const rc = if_qpack_decode_state(session.qpack_dec, payload, payload_len, stream.id, &headers, &count, &ack, ack.len, &ack_len);
                if (rc == abi.ERR_UNSUPPORTED) {
                    var blocked_total: usize = 0;
                    if (session.conn) |bconn| {
                        for (0..bconn.streams.len) |bi| {
                            if (bconn.streams[bi].used) blocked_total += bconn.streams[bi].h3_blocked_payload.len;
                        }
                    }
                    var blocked_streams: usize = 0;
                    if (session.conn) |bconn| {
                        for (0..bconn.streams.len) |bi| {
                            if (bconn.streams[bi].used and bconn.streams[bi].h3_blocked_payload.len > 0) blocked_streams += 1;
                        }
                    }
                    if (stream.h3_blocked_payload.len == 0 and blocked_streams >= 16) return abi.ERR_PARSE;
                    if (payload_len > 8388608 or blocked_total > 8388608 - payload_len) return abi.ERR_OOM;
                    stream.h3_blocked_payload.len = 0;
                    if (!stream.h3_blocked_payload.appendCapped(payload.?, payload_len, 2097152)) return abi.ERR_OOM;
                    const remaining = stream.h3_buf.len - consumed;
                    if (remaining > 0) _ = c.memmove(stream.h3_buf.ptr.?, stream.h3_buf.ptr.? + consumed, remaining);
                    stream.h3_buf.len = remaining;
                    return abi.OK;
                }
                if (rc != abi.OK) return rc;
                { const store_rc = h3StoreHeaders(session, stream, headers, count); if (store_rc != abi.OK) return store_rc; }
                if (ack_len > 0) _ = if_quic_conn_stream_send(session.conn, session.qpack_dec_stream, &ack, ack_len, false);
            } else if (frame_type == 0x00) {
                const drc = h3DeliverData(session, stream, payload.?, payload_len);
                if (drc != abi.OK) return drc;
            } else if (frame_type == 0x05) {
                var push_id: u64 = 0;
                var used: usize = 0;
                if (payload_len > 0 and varintDecode(payload.?, payload_len, &push_id, &used) == abi.OK) {
                    var headers: ?[*]Net2OwnedHeader = null;
                    var count: usize = 0;
                    var ack: [64]u8 = undefined;
                    var ack_len: usize = 0;
                    const rc = if_qpack_decode_state(session.qpack_dec, payload.? + used, payload_len - used, stream.id, &headers, &count, &ack, ack.len, &ack_len);
                    if (rc == abi.OK) {
                        freeOwned(headers, count);
                        if (ack_len > 0) _ = if_quic_conn_stream_send(session.conn, session.qpack_dec_stream, &ack, ack_len, false);
                    }
                }
            }
        }
        const remaining = stream.h3_buf.len - consumed;
        if (remaining > 0) _ = c.memmove(stream.h3_buf.ptr.?, stream.h3_buf.ptr.? + consumed, remaining);
        stream.h3_buf.len = remaining;
    }
    return abi.OK;
}
fn h3ProcessStream(session: *H3Session, stream: *QuicStreamState) c_int {
    var tmp: [16384]u8 = undefined;
    while (true) {
        var read_len: usize = 0;
        var fin = false;
        const rc = if_quic_conn_stream_recv(session.conn, stream.id, &tmp, tmp.len, &read_len, &fin);
        if (rc != abi.OK) return rc;
        if (read_len > 0) {
            if (stream.h3_buf.len > 2097152 or read_len > 2097152 - stream.h3_buf.len) return abi.ERR_PARSE;
            if (!stream.h3_buf.append(&tmp, read_len)) return abi.ERR_OOM;
            const prc = h3ProcessBuffered(session, stream);
            if (prc != abi.OK) return prc;
        }
        if (read_len < tmp.len) break;
    }
    if (stream.h3_buf.len > 0 or stream.h3_data_active) {
        const prc = h3ProcessBuffered(session, stream);
        if (prc != abi.OK) return prc;
    }
    if (stream.recv.?.fin_offset >= 0 and stream.h3_pos >= @as(usize, @intCast(stream.recv.?.fin_offset)) and stream.h3_buf.len == 0 and !stream.h3_data_active and stream.h3_blocked_payload.len == 0) {
        stream.h3_done = true;
    }
    return abi.OK;
}
export fn if_h3_session_process(session_in: ?*H3Session) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    const conn = session.conn.?;
    for (0..conn.streams.len) |i| {
        const stream = &conn.streams[i];
        if (!stream.used) continue;
        const peer_initiated = ((stream.id & 1) == 1) != conn.is_server;
        const is_bidi = stream.id & 2 == 0;
        if (!peer_initiated and !is_bidi) continue;
        const rc = h3ProcessStream(session, stream);
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
export fn if_h3_stream_result(session_in: ?*H3Session, stream_id: u64, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize, out_body: ?*?[*]u8, out_body_len: ?*usize) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    _ = if_h3_session_process(session);
    const stream = session.conn.?.streamById(stream_id, false) orelse return abi.ERR_NOT_FOUND;
    if (!stream.h3_done) return 1;
    if (out_headers) |p| {
        p.* = stream.h3_headers;
        stream.h3_headers = null;
    }
    if (out_count) |p| p.* = stream.h3_header_count;
    stream.h3_header_count = 0;
    if (out_body) |p| {
        p.* = stream.h3_body.ptr;
        stream.h3_body.ptr = null;
    }
    if (out_body_len) |p| p.* = stream.h3_body.len;
    stream.h3_body.len = 0;
    stream.h3_body.cap = 0;
    return abi.OK;
}
export fn if_h3_server_next_request(session_in: ?*H3Session, out_stream_id: ?*u64, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize, out_body: ?*?[*]u8, out_body_len: ?*usize) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    if (!session.is_server) return abi.ERR_INVALID;
    _ = if_h3_session_process(session);
    const conn = session.conn.?;
    for (0..conn.streams.len) |i| {
        const stream = &conn.streams[i];
        if (!stream.used or stream.id & 3 != 0) continue;
        if (!stream.h3_done or !stream.h3_headers_done or stream.h3_request_taken) continue;
        if (out_stream_id) |p| p.* = stream.id;
        const rc = if_h3_stream_result(session, stream.id, out_headers, out_count, out_body, out_body_len);
        stream.h3_request_taken = true;
        return rc;
    }
    return 1;
}
export fn if_h3_stream_trailers(session_in: ?*H3Session, stream_id: u64, out_trailers: ?*?[*]Net2OwnedHeader, out_count: ?*usize) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    _ = if_h3_session_process(session);
    const stream = session.conn.?.streamById(stream_id, false) orelse return abi.ERR_NOT_FOUND;
    if (!stream.h3_done) return 1;
    if (out_trailers) |p| {
        p.* = stream.h3_trailers;
        stream.h3_trailers = null;
    }
    if (out_count) |p| p.* = stream.h3_trailer_count;
    stream.h3_trailer_count = 0;
    return abi.OK;
}
export fn if_h3_stream_informational_headers(session_in: ?*H3Session, stream_id: u64, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    _ = if_h3_session_process(session);
    const stream = session.conn.?.streamById(stream_id, false) orelse return abi.ERR_NOT_FOUND;
    if (stream.h3_info_headers == null and !stream.h3_done) return 1;
    if (out_headers) |p| {
        p.* = stream.h3_info_headers;
        stream.h3_info_headers = null;
    }
    if (out_count) |p| p.* = stream.h3_info_header_count;
    stream.h3_info_header_count = 0;
    return abi.OK;
}
export fn if_h3_stream_result_trailers(session_in: ?*H3Session, stream_id: u64, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize, out_body: ?*?[*]u8, out_body_len: ?*usize, out_trailers: ?*?[*]Net2OwnedHeader, out_trailer_count: ?*usize) callconv(.c) c_int {
    const rc = if_h3_stream_result(session_in, stream_id, out_headers, out_count, out_body, out_body_len);
    if (rc != abi.OK) return rc;
    return if_h3_stream_trailers(session_in, stream_id, out_trailers, out_trailer_count);
}
export fn if_h3_server_next_request_trailers(session_in: ?*H3Session, out_stream_id: ?*u64, out_headers: ?*?[*]Net2OwnedHeader, out_count: ?*usize, out_body: ?*?[*]u8, out_body_len: ?*usize, out_trailers: ?*?[*]Net2OwnedHeader, out_trailer_count: ?*usize) callconv(.c) c_int {
    const session = session_in orelse return abi.ERR_INVALID;
    if (!session.is_server) return abi.ERR_INVALID;
    _ = if_h3_session_process(session);
    const conn = session.conn.?;
    for (0..conn.streams.len) |i| {
        const stream = &conn.streams[i];
        if (!stream.used or stream.id & 3 != 0) continue;
        if (!stream.h3_done or !stream.h3_headers_done or stream.h3_request_taken) continue;
        if (out_stream_id) |p| p.* = stream.id;
        const rc = if_h3_stream_result_trailers(session, stream.id, out_headers, out_count, out_body, out_body_len, out_trailers, out_trailer_count);
        stream.h3_request_taken = true;
        return rc;
    }
    return 1;
}
export fn if_h3_peer_settings_received(session: ?*const H3Session) callconv(.c) bool {
    return if (session) |value| value.peer_settings_received else false;
}

const UdpAddr = extern struct {
    family: u16 = 0,
    port: u16 = 0,
    addr: [4]u8 = @splat(0),
    zero: [8]u8 = @splat(0),
};
const UdpAddr6 = extern struct {
    family: u16 = 0,
    port: u16 = 0,
    flowinfo: u32 = 0,
    addr: [16]u8 = @splat(0),
    scope_id: u32 = 0,
};
const UdpAddrInfo = if (builtin.os.tag == .windows) extern struct {
    flags: c_int = 0,
    family: c_int = 0,
    socktype: c_int = 0,
    protocol: c_int = 0,
    addrlen: usize = 0,
    canonname: ?[*:0]u8 = null,
    addr: ?*anyopaque = null,
    next: ?*UdpAddrInfo = null,
} else if (os_is_apple or os_is_bsd or os_tag == .illumos) extern struct {
    flags: c_int = 0,
    family: c_int = 0,
    socktype: c_int = 0,
    protocol: c_int = 0,
    addrlen: u32 = 0,
    canonname: ?[*:0]u8 = null,
    addr: ?*anyopaque = null,
    next: ?*UdpAddrInfo = null,
} else extern struct {
    flags: c_int = 0,
    family: c_int = 0,
    socktype: c_int = 0,
    protocol: c_int = 0,
    addrlen: u32 = 0,
    addr: ?*anyopaque = null,
    canonname: ?[*:0]u8 = null,
    next: ?*UdpAddrInfo = null,
};
const UdpTimeval = if (os_is_apple) extern struct { sec: i64 = 0, usec: i32 = 0 } else extern struct { sec: i64 = 0, usec: i64 = 0 };
extern "c" fn socket(domain: c_int, sock_type: c_int, protocol: c_int) c_int;
extern "c" fn close(fd: c_int) c_int;
extern "c" fn connect(fd: c_int, addr: *const anyopaque, len: u32) c_int;
extern "c" fn bind(fd: c_int, addr: *const anyopaque, len: u32) c_int;
extern "c" fn send(fd: c_int, data: [*]const u8, len: usize, flags: c_int) isize;
const udpRecv = @extern(*const fn (c_int, [*]u8, usize, c_int) callconv(.c) isize, .{ .name = "recv" });
extern "c" fn sendto(fd: c_int, data: [*]const u8, len: usize, flags: c_int, addr: *const anyopaque, addr_len: u32) isize;
extern "c" fn __errno_location() *c_int;
extern "c" fn __errno() *c_int;
extern "c" fn ___errno() *c_int;
fn quicErrno() c_int {
    if (builtin.os.tag == .windows) return 0;
    if (builtin.abi == .android or builtin.abi == .androideabi) return __errno().*;
    if (builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos or builtin.os.tag == .freebsd or builtin.os.tag == .openbsd or builtin.os.tag == .netbsd or builtin.os.tag == .dragonfly) return __errno().*;
    if (builtin.os.tag == .illumos) return ___errno().*;
    return __errno_location().*;
}
fn sendtoRetry(fd: c_int, data: [*]const u8, len: usize, addr: *const anyopaque, addr_len: u32) isize {
    var attempt: usize = 0;
    while (attempt < 64) : (attempt += 1) {
        const rc = sendto(fd, data, len, 0, addr, addr_len);
        if (rc >= 0) return rc;
        const e = quicErrno();
        if (e != 4 and e != 10004) return rc;
    }
    return -1;
}
extern "c" fn recvfrom(fd: c_int, data: [*]u8, len: usize, flags: c_int, addr: ?*anyopaque, addr_len: ?*u32) isize;
extern "c" fn setsockopt(fd: c_int, level: c_int, name: c_int, value: *const anyopaque, len: u32) c_int;
extern "c" fn getaddrinfo(node: [*:0]const u8, service: [*:0]const u8, hints: *const UdpAddrInfo, result: *?*UdpAddrInfo) c_int;
extern "c" fn freeaddrinfo(result: ?*UdpAddrInfo) void;
fn udpSetTimeout(fd: c_int, timeout_ms: c_int) void {
    if (comptime builtin.os.tag == .windows) {
        var ms: u32 = @intCast(@max(timeout_ms, 0));
        _ = setsockopt(fd, 0xffff, 0x1006, &ms, @sizeOf(u32));
        _ = setsockopt(fd, 0xffff, 0x1005, &ms, @sizeOf(u32));
        return;
    }
    const sol: c_int = sol_socket_c;
    const rcv: c_int = so_rcvtimeo_c;
    const snd: c_int = so_sndtimeo_c;
    const tv = UdpTimeval{ .sec = @divTrunc(timeout_ms, 1000), .usec = if (comptime os_is_apple) @intCast(@mod(timeout_ms, 1000) * 1000) else @as(i64, @mod(timeout_ms, 1000)) * 1000 };
    _ = setsockopt(fd, sol, rcv, &tv, @sizeOf(UdpTimeval));
    _ = setsockopt(fd, sol, snd, &tv, @sizeOf(UdpTimeval));
}

extern "c" fn pthread_create(thread: *usize, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_detach(thread: usize) c_int;
extern "kernel32" fn CreateThread(attr: ?*anyopaque, stack_size: usize, start: *const fn (?*anyopaque) callconv(.winapi) u32, arg: ?*anyopaque, flags: u32, thread_id: ?*u32) ?*anyopaque;
extern "kernel32" fn CloseHandle(handle: ?*anyopaque) c_int;
extern "c" fn nanosleep(req: *const c.Timespec, rem: ?*c.Timespec) c_int;
const UdpDnsJob = struct {
    host: [*:0]u8,
    port_buf: [16]u8 = @splat(0),
    hints: UdpAddrInfo = .{},
    results: ?*UdpAddrInfo = null,
    rc: c_int = -1,
    state: u32 = 0,
};
var udp_dns_running: i32 = 0;
fn udpDnsJobRun(job: *UdpDnsJob) void {
    job.rc = getaddrinfo(job.host, @ptrCast(&job.port_buf), &job.hints, &job.results);
    const abandoned = @atomicRmw(u32, &job.state, .Xchg, 1, .acq_rel) == 2;
    _ = @atomicRmw(i32, &udp_dns_running, .Sub, 1, .acq_rel);
    if (abandoned) {
        freeaddrinfo(job.results);
        c.free(job.host);
        c.free(job);
    }
}
fn udpDnsJobThread(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    udpDnsJobRun(@ptrCast(@alignCast(arg.?)));
    return null;
}
fn udpDnsJobThreadWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    udpDnsJobRun(@ptrCast(@alignCast(arg.?)));
    return 0;
}
fn udpResolveWithDeadline(host: [*:0]const u8, port: u16, timeout_ms: i64) ?*UdpAddrInfo {
    if (timeout_ms <= 0) return null;
    const slot_deadline_us = nowUs() + @as(u64, @intCast(timeout_ms)) * 1000;
    while (true) {
        if (@atomicRmw(i32, &udp_dns_running, .Add, 1, .acq_rel) < 4) break;
        _ = @atomicRmw(i32, &udp_dns_running, .Sub, 1, .acq_rel);
        if (nowUs() >= slot_deadline_us or if_http_cancel_requested()) return null;
        var ts: c.Timespec = .{ .sec = 0, .nsec = 5000000 };
        _ = nanosleep(&ts, null);
    }
    if (nowUs() >= slot_deadline_us) {
        _ = @atomicRmw(i32, &udp_dns_running, .Sub, 1, .acq_rel);
        return null;
    }
    const job_mem = c.malloc(@sizeOf(UdpDnsJob)) orelse {
        _ = @atomicRmw(i32, &udp_dns_running, .Sub, 1, .acq_rel);
        return null;
    };
    const job: *UdpDnsJob = @ptrCast(@alignCast(job_mem));
    job.* = .{ .host = abi.dupeZ(host) orelse {
        c.free(job);
        _ = @atomicRmw(i32, &udp_dns_running, .Sub, 1, .acq_rel);
        return null;
    } };
    _ = c.snprintf(&job.port_buf, job.port_buf.len, "%u", @as(c_uint, port));
    job.hints.family = 0;
    job.hints.socktype = 2;
    job.hints.protocol = 17;
    var spawned = false;
    var spawn_attempt: usize = 0;
    while (spawn_attempt < 2 and !spawned) : (spawn_attempt += 1) {
        if (spawn_attempt > 0) {
            if (nowUs() + 10000 >= slot_deadline_us) break;
            var ts: c.Timespec = .{ .sec = 0, .nsec = 10000000 };
            _ = nanosleep(&ts, null);
        }
        if (comptime builtin.os.tag == .windows) {
            if (CreateThread(null, 0, udpDnsJobThreadWin, job, 0, null)) |handle| {
                _ = CloseHandle(handle);
                spawned = true;
            }
        } else {
            var thread: usize = 0;
            if (pthread_create(&thread, null, udpDnsJobThread, job) == 0) {
                _ = pthread_detach(thread);
                spawned = true;
            }
        }
    }
    if (!spawned) {
        _ = @atomicRmw(i32, &udp_dns_running, .Sub, 1, .acq_rel);
        c.free(job.host);
        c.free(job);
        return null;
    }
    const deadline = slot_deadline_us;
    while (nowUs() < deadline and !if_http_cancel_requested()) {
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
fn h3HeadersTextHasName(text: [*:0]const u8, wanted: []const u8) bool {
    const slice = abi.sliceZ(text);
    var pos: usize = 0;
    while (pos < slice.len) {
        const line_start = pos;
        while (pos < slice.len and slice[pos] != '\n') pos += 1;
        var line_end = pos;
        if (line_end > line_start and slice[line_end - 1] == '\r') line_end -= 1;
        if (pos < slice.len) pos += 1;
        var colon = line_start;
        while (colon < line_end and slice[colon] != ':') colon += 1;
        if (colon >= line_end) continue;
        var name_end = colon;
        while (name_end > line_start and (slice[name_end - 1] == ' ' or slice[name_end - 1] == '\t')) name_end -= 1;
        const name = slice[line_start..name_end];
        if (name.len != wanted.len) continue;
        var same = true;
        for (0..name.len) |i| {
            var ch = name[i];
            if (ch >= 'A' and ch <= 'Z') ch += 32;
            if (ch != wanted[i]) same = false;
        }
        if (same) return true;
    }
    return false;
}
export fn if_h3_get_udp(hostname: ?[*:0]const u8, port: u16, path: ?[*:0]const u8, opts: ?*const tls.TlsOptions, timeout_ms: c_int, out_status: ?*c_int, out_body: ?*?[*]u8, out_body_len: ?*usize, out_headers: ?*?[*]Net2OwnedHeader, out_header_count: ?*usize) callconv(.c) c_int {
    return h3RequestUdp(hostname, port, hostname, port, "GET", path, null, null, 0, opts, timeout_ms, out_status, out_body, out_body_len, out_headers, out_header_count, null, null, null);
}
export fn if_h3_request_udp(connect_host: ?[*:0]const u8, connect_port: u16, origin_host: ?[*:0]const u8, origin_port: u16, method: ?[*:0]const u8, path: ?[*:0]const u8, headers_text: ?[*:0]const u8, body: ?[*]const u8, body_len: usize, opts: ?*const tls.TlsOptions, timeout_ms: c_int, out_status: ?*c_int, out_body: ?*?[*]u8, out_body_len: ?*usize, out_headers: ?*?[*]Net2OwnedHeader, out_header_count: ?*usize) callconv(.c) c_int {
    return h3RequestUdp(connect_host, connect_port, origin_host, origin_port, method, path, headers_text, body, body_len, opts, timeout_ms, out_status, out_body, out_body_len, out_headers, out_header_count, null, null, null);
}
export fn if_h3_request_udp_stream(connect_host: ?[*:0]const u8, connect_port: u16, origin_host: ?[*:0]const u8, origin_port: u16, method: ?[*:0]const u8, path: ?[*:0]const u8, headers_text: ?[*:0]const u8, body: ?[*]const u8, body_len: usize, opts: ?*const tls.TlsOptions, timeout_ms: c_int, on_headers: ?H3HeadersFn, on_data: ?H3DataFn, ctx: ?*anyopaque, out_status: ?*c_int) callconv(.c) c_int {
    if (on_headers == null and on_data == null) return abi.ERR_INVALID;
    return h3RequestUdp(connect_host, connect_port, origin_host, origin_port, method, path, headers_text, body, body_len, opts, timeout_ms, out_status, null, null, null, null, on_headers, on_data, ctx);
}

fn h3RequestUdp(connect_host_in: ?[*:0]const u8, connect_port: u16, origin_host_in: ?[*:0]const u8, origin_port: u16, method_in: ?[*:0]const u8, path: ?[*:0]const u8, headers_text: ?[*:0]const u8, body_in: ?[*]const u8, request_body_len: usize, opts: ?*const tls.TlsOptions, timeout_ms: c_int, out_status: ?*c_int, out_body: ?*?[*]u8, out_body_len: ?*usize, out_headers: ?*?[*]Net2OwnedHeader, out_header_count: ?*usize, stream_on_headers: ?H3HeadersFn, stream_on_data: ?H3DataFn, stream_ctx: ?*anyopaque) c_int {
    const method = method_in orelse "GET";
    const idempotent = c.strcmp(method, "GET") == 0 or c.strcmp(method, "HEAD") == 0;
    const total_ms: i64 = if (timeout_ms > 0) timeout_ms else 10000;
    const deadline = nowUs() + @as(u64, @intCast(total_ms)) * 1000;
    const connect_host_raw = connect_host_in orelse return abi.ERR_INVALID;
    var connect_host_buf: [256]u8 = undefined;
    var resolve_host: [*:0]const u8 = connect_host_raw;
    if (resolve_host[0] == '[') {
        const host_len = c.strlen(resolve_host);
        if (host_len > 2 and resolve_host[host_len - 1] == ']' and host_len - 2 < connect_host_buf.len) {
            _ = c.memcpy(&connect_host_buf, resolve_host + 1, host_len - 2);
            connect_host_buf[host_len - 2] = 0;
            resolve_host = @ptrCast(&connect_host_buf);
        }
    }
    const resolved = udpResolveWithDeadline(resolve_host, connect_port, @min(total_ms, 5000)) orelse return abi.ERR_NETWORK;
    defer freeaddrinfo(resolved);
    var skip: usize = 0;
    var last_rc: c_int = abi.ERR_NETWORK;
    while (skip < 3) : (skip += 1) {
        const now = nowUs();
        if (now >= deadline) break;
        const remaining_ms: i64 = @intCast(@divTrunc(deadline - now, 1000));
        var attempt_ms: i64 = remaining_ms;
        if (idempotent and skip == 0 and remaining_ms > 6000) attempt_ms = @max(@as(i64, 4000), @divTrunc(remaining_ms * 2, 3));
        var addr_count: usize = 0;
        last_rc = h3RequestUdpAttempt(resolved, skip, &addr_count, connect_host_in, connect_port, origin_host_in, origin_port, method_in, path, headers_text, body_in, request_body_len, opts, @intCast(@max(attempt_ms, 1)), out_status, out_body, out_body_len, out_headers, out_header_count, stream_on_headers, stream_on_data, stream_ctx);
        if (last_rc == abi.OK) return last_rc;
        if (!idempotent or last_rc != abi.ERR_NETWORK) return last_rc;
        if (addr_count <= skip + 1) return last_rc;
    }
    return last_rc;
}
fn h3RequestUdpAttempt(resolved: *UdpAddrInfo, addr_skip: usize, addr_count_out: *usize, connect_host_in: ?[*:0]const u8, connect_port: u16, origin_host_in: ?[*:0]const u8, origin_port: u16, method_in: ?[*:0]const u8, path: ?[*:0]const u8, headers_text: ?[*:0]const u8, body_in: ?[*]const u8, request_body_len: usize, opts: ?*const tls.TlsOptions, timeout_ms: c_int, out_status: ?*c_int, out_body: ?*?[*]u8, out_body_len: ?*usize, out_headers: ?*?[*]Net2OwnedHeader, out_header_count: ?*usize, stream_on_headers: ?H3HeadersFn, stream_on_data: ?H3DataFn, stream_ctx: ?*anyopaque) c_int {
    const attempt_deadline = nowUs() + @as(u64, @intCast(if (timeout_ms > 0) timeout_ms else 10000)) * 1000;
    if (if_http_cancel_requested()) return abi.ERR_NETWORK;
    var host = connect_host_in orelse return abi.ERR_INVALID;
    var origin_host = origin_host_in orelse host;
    var connect_host_buf: [256]u8 = undefined;
    var origin_host_buf: [256]u8 = undefined;
    if (host[0] == '[') {
        const host_len = c.strlen(host);
        if (host_len > 2 and host[host_len - 1] == ']' and host_len - 2 < connect_host_buf.len) {
            _ = c.memcpy(&connect_host_buf, host + 1, host_len - 2);
            connect_host_buf[host_len - 2] = 0;
            host = @ptrCast(&connect_host_buf);
        }
    }
    if (origin_host[0] == '[') {
        const origin_len = c.strlen(origin_host);
        if (origin_len > 2 and origin_host[origin_len - 1] == ']' and origin_len - 2 < origin_host_buf.len) {
            _ = c.memcpy(&origin_host_buf, origin_host + 1, origin_len - 2);
            origin_host_buf[origin_len - 2] = 0;
            origin_host = @ptrCast(&origin_host_buf);
        }
    }
    const request_method = method_in orelse "GET";
    const port = connect_port;
    const request_path = path orelse return abi.ERR_INVALID;
    if (request_body_len > 0 and body_in == null) return abi.ERR_INVALID;
    if (out_body) |p| p.* = null;
    if (out_body_len) |p| p.* = 0;
    if (out_headers) |p| p.* = null;
    if (out_header_count) |p| p.* = 0;
    _ = port;
    const result: ?*UdpAddrInfo = resolved;
    var fd: c_int = -1;
    var peer_addr: [128]u8 = @splat(0);
    var peer_addr_len: usize = 0;
    var info = result;
    var addr_index: usize = 0;
    addr_count_out.* = 0;
    while (info) |entry| : (info = entry.next) {
        if (entry.addr == null or entry.addrlen == 0 or entry.addrlen > peer_addr.len) continue;
        addr_count_out.* += 1;
        if (addr_index < addr_skip) {
            addr_index += 1;
            continue;
        }
        addr_index += 1;
        fd = socket(entry.family, entry.socktype, entry.protocol);
        if (fd < 0) continue;
        if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) { var on: c_int = 1; _ = setsockopt(fd, 0xffff, 0x1022, &on, @sizeOf(c_int)); }
        _ = c.memcpy(&peer_addr, entry.addr.?, entry.addrlen);
        peer_addr_len = entry.addrlen;
        break;
    }
    if (fd < 0) return abi.ERR_NETWORK;
    defer _ = close(fd);
    udpSetTimeout(fd, if (timeout_ms > 0) @min(timeout_ms, 200) else 200);
    const conn = if_quic_conn_client_new(origin_host, "h3", opts) orelse return abi.ERR_OOM;
    defer if_quic_conn_destroy(conn);
    const session = if_h3_session_new(conn) orelse return abi.ERR_OOM;
    defer if_h3_session_destroy(session);
    const streaming = stream_on_headers != null or stream_on_data != null;
    if (streaming) _ = if_h3_session_set_callbacks(session, stream_on_headers, stream_on_data, stream_ctx, false);
    var url_buf: [8192]u8 = undefined;
    const host_text = abi.sliceZ(origin_host);
    var host_has_colon = false;
    for (host_text) |ch| { if (ch == ':') host_has_colon = true; }
    const needs_brackets = host_has_colon and (host_text.len == 0 or host_text[0] != '[');
    const url_written = if (origin_port == 443)
        c.snprintf(&url_buf, url_buf.len, if (needs_brackets) "https://[%s]%s" else "https://%s%s", origin_host, request_path)
    else
        c.snprintf(&url_buf, url_buf.len, if (needs_brackets) "https://[%s]:%u%s" else "https://%s:%u%s", origin_host, @as(c_uint, origin_port), request_path);
    if (url_written <= 0 or @as(usize, @intCast(url_written)) >= url_buf.len) return abi.ERR_INVALID;
    const request_url: [*:0]const u8 = @ptrCast(&url_buf);
    var dictionary_ad = net.DictionaryAdvertisement{};
    const user_accept_encoding = if (headers_text) |text| h3HeadersTextHasName(text, "accept-encoding") else false;
    const user_available_dictionary = if (headers_text) |text| h3HeadersTextHasName(text, "available-dictionary") else false;
    const user_agent = if (headers_text) |text| h3HeadersTextHasName(text, "user-agent") else false;
    const use_dictionary = !user_accept_encoding and !user_available_dictionary and net.selectCompressionDictionary(request_url, &dictionary_ad);
    var authority_buf: [512]u8 = undefined;
    var authority: [*:0]const u8 = origin_host;
    if (origin_port != 443 or needs_brackets) {
        if (host_text.len + 9 >= authority_buf.len) return abi.ERR_INVALID;
        if (origin_port != 443) {
            _ = c.snprintf(&authority_buf, authority_buf.len, if (needs_brackets) "[%s]:%u" else "%s:%u", origin_host, @as(c_uint, origin_port));
        } else {
            _ = c.snprintf(&authority_buf, authority_buf.len, "[%s]", origin_host);
        }
        authority = @ptrCast(&authority_buf);
    }
    var headers: [80]Net2Header = undefined;
    var header_count: usize = 0;
    headers[header_count] = .{ .name = ":method", .value = request_method, .never_index = false };
    header_count += 1;
    headers[header_count] = .{ .name = ":scheme", .value = "https", .never_index = false };
    header_count += 1;
    headers[header_count] = .{ .name = ":authority", .value = authority, .never_index = false };
    header_count += 1;
    headers[header_count] = .{ .name = ":path", .value = request_path, .never_index = false };
    header_count += 1;
    if (!user_accept_encoding) {
        headers[header_count] = .{ .name = "accept-encoding", .value = if (use_dictionary) "gzip, deflate, br, zstd, dcb, dcz" else "gzip, deflate, br, zstd", .never_index = false };
        header_count += 1;
    }
    if (use_dictionary) {
        headers[header_count] = .{ .name = "available-dictionary", .value = @ptrCast(&dictionary_ad.available_buf), .never_index = true };
        header_count += 1;
        if (dictionary_ad.has_id) {
            headers[header_count] = .{ .name = "dictionary-id", .value = @ptrCast(&dictionary_ad.id_buf), .never_index = true };
            header_count += 1;
        }
    }
    if (!user_agent) {
        headers[header_count] = .{ .name = "user-agent", .value = if_mobile_user_agent(), .never_index = false };
        header_count += 1;
    }
    const user_priority = if (headers_text) |text| h3HeadersTextHasName(text, "priority") else false;
    if (!user_priority and header_count < headers.len) {
        headers[header_count] = .{ .name = "priority", .value = "u=3, i", .never_index = false };
        header_count += 1;
    }
    var owned_names: [64]?[*]u8 = @splat(null);
    var owned_values: [64]?[*]u8 = @splat(null);
    var owned_count: usize = 0;
    defer {
        for (0..owned_count) |i| {
            c.free(owned_names[i]);
            c.free(owned_values[i]);
        }
    }
    if (headers_text) |text| {
        const slice = abi.sliceZ(text);
        var pos: usize = 0;
        while (pos < slice.len) {
            const line_start = pos;
            while (pos < slice.len and slice[pos] != '\n') pos += 1;
            var line_end = pos;
            if (line_end > line_start and slice[line_end - 1] == '\r') line_end -= 1;
            if (pos < slice.len) pos += 1;
            if (line_end <= line_start) continue;
            var colon: ?usize = null;
            for (line_start..line_end) |i| {
                if (slice[i] == ':') {
                    colon = i;
                    break;
                }
            }
            const colon_index = colon orelse return abi.ERR_INVALID;
            var name_start = line_start;
            var name_end = colon_index;
            while (name_start < name_end and (slice[name_start] == ' ' or slice[name_start] == '\t')) name_start += 1;
            while (name_end > name_start and (slice[name_end - 1] == ' ' or slice[name_end - 1] == '\t')) name_end -= 1;
            var value_start = colon_index + 1;
            var value_end = line_end;
            while (value_start < value_end and (slice[value_start] == ' ' or slice[value_start] == '\t')) value_start += 1;
            while (value_end > value_start and (slice[value_end - 1] == ' ' or slice[value_end - 1] == '\t')) value_end -= 1;
            if (name_end <= name_start or owned_count >= owned_names.len or header_count >= headers.len) return abi.ERR_INVALID;
            const name_len = name_end - name_start;
            const value_len = value_end - value_start;
            const name_copy = abi.allocBytes(name_len + 1) orelse return abi.ERR_OOM;
            const value_copy = abi.allocBytes(value_len + 1) orelse {
                c.free(name_copy);
                return abi.ERR_OOM;
            };
            for (0..name_len) |i| {
                var ch = slice[name_start + i];
                if (ch >= 'A' and ch <= 'Z') ch += 32;
                name_copy[i] = ch;
            }
            name_copy[name_len] = 0;
            if (value_len > 0) _ = c.memcpy(value_copy, slice[value_start..value_end].ptr, value_len);
            value_copy[value_len] = 0;
            owned_names[owned_count] = name_copy;
            owned_values[owned_count] = value_copy;
            owned_count += 1;
            const name_slice = name_copy[0..name_len];
            var valid = name_slice[0] != ':';
            for (name_slice) |ch| {
                if (!((ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '_' or ch == '.')) valid = false;
            }
            for (value_copy[0..value_len]) |ch| {
                if ((ch < 0x20 and ch != '\t') or ch == 0x7f) valid = false;
            }
            const forbidden = [_][]const u8{ "host", "content-length", "connection", "keep-alive", "proxy-connection", "transfer-encoding", "upgrade", "te" };
            for (forbidden) |bad| {
                if (name_len == bad.len and c.memcmp(name_copy, bad.ptr, name_len) == 0) valid = false;
            }
            if (!valid) return abi.ERR_INVALID;
            headers[header_count] = .{ .name = @ptrCast(name_copy), .value = @ptrCast(value_copy), .never_index = false };
            header_count += 1;
        }
    }
    var content_length_buf: [32]u8 = undefined;
    if (request_body_len > 0 and !(if (headers_text) |text| h3HeadersTextHasName(text, "content-length") else false)) {
        _ = c.snprintf(&content_length_buf, content_length_buf.len, "%zu", request_body_len);
        if (header_count >= headers.len) return abi.ERR_INVALID;
        headers[header_count] = .{ .name = "content-length", .value = @ptrCast(&content_length_buf), .never_index = false };
        header_count += 1;
    }
    var stream_id: u64 = 0;
    if (if_h3_client_request(session, &headers, header_count, body_in, request_body_len, &stream_id) != abi.OK) return abi.ERR_OOM;
    const deadline = attempt_deadline;
    var send_buf: [16384]u8 = undefined;
    var recv_buf: [16384]u8 = undefined;
    while (nowUs() < deadline and !if_http_cancel_requested()) {
        var sent_any = false;
        var sent_packets: usize = 0;
        while (sent_packets < 256 and nowUs() < deadline) {
            var out_len: usize = 0;
            var dest_addr: [128]u8 = @splat(0);
            var dest_len: usize = 0;
            const poll_rc = if_quic_conn_poll_to(conn, &send_buf, send_buf.len, &out_len, 0, &dest_addr, dest_addr.len, &dest_len);
            if (poll_rc != 1) break;
            sent_any = true;
            sent_packets += 1;
            if (dest_len == 0) {
                _ = c.memcpy(&dest_addr, &peer_addr, peer_addr_len);
                dest_len = peer_addr_len;
            }
            if (sendtoRetry(fd, &send_buf, out_len, &dest_addr, @intCast(dest_len)) < 0) return abi.ERR_NETWORK;
        }
        var src_addr: [128]u8 = @splat(0);
        var src_len: u32 = src_addr.len;
        const received = recvfrom(fd, &recv_buf, recv_buf.len, 0, &src_addr, &src_len);
        if (received > 0) {
            _ = if_quic_conn_feed_from(conn, &recv_buf, @intCast(received), 0, &src_addr, src_len);
        } else if (!sent_any) {
            _ = if_quic_conn_on_timeout(conn, 0);
        }
        if (conn.closed) return abi.ERR_NETWORK;
        if (streaming) {
            const prc = if_h3_session_process(session);
            if (prc != abi.OK) return prc;
        }
        var response_headers: ?[*]Net2OwnedHeader = null;
        var response_count: usize = 0;
        var body: ?[*]u8 = null;
        var body_len: usize = 0;
        const rc = if_h3_stream_result(session, stream_id, &response_headers, &response_count, &body, &body_len);
        if (rc == abi.OK) {
            var status: c_int = 0;
            for (0..response_count) |i| {
                if (response_headers.?[i].name != null and c.strcmp(response_headers.?[i].name.?, ":status") == 0) {
                    status = @intCast(c.strtol(response_headers.?[i].value.?, null, 10));
                }
            }
            var temp_resp = abi.HttpResponse{
                .status = status,
                .headers = @ptrCast(response_headers),
                .header_len = response_count,
                .body = .{ .data = body, .len = body_len, .cap = body_len },
                .final_url = null,
                .arena = null,
            };
            if (!streaming) {
                var decode_err: [128]u8 = undefined;
                if (net.decodeContentEncoding(&temp_resp, &decode_err, decode_err.len) != abi.OK) {
                    freeOwned(response_headers, response_count);
                    c.free(temp_resp.body.data);
                    return abi.ERR_PARSE;
                }
                body = temp_resp.body.data;
                body_len = temp_resp.body.len;
                net.maybeStoreCompressionDictionary(request_url, &temp_resp);
            }
            if (out_status) |p| p.* = status;
            if (out_headers) |p| {
                p.* = response_headers;
            } else {
                freeOwned(response_headers, response_count);
            }
            if (out_header_count) |p| p.* = response_count;
            if (out_body) |p| {
                p.* = body;
            } else {
                c.free(body);
            }
            if (out_body_len) |p| p.* = body_len;
            if_quic_conn_close(conn, 0, "done");
            var close_len: usize = 0;
            var dest_addr: [128]u8 = @splat(0);
            var dest_len: usize = 0;
            if (if_quic_conn_poll_to(conn, &send_buf, send_buf.len, &close_len, 0, &dest_addr, dest_addr.len, &dest_len) == 1) {
                if (dest_len == 0) {
                    _ = c.memcpy(&dest_addr, &peer_addr, peer_addr_len);
                    dest_len = peer_addr_len;
                }
                _ = sendtoRetry(fd, &send_buf, close_len, &dest_addr, @intCast(dest_len));
            }
            return abi.OK;
        }
    }
    return abi.ERR_NETWORK;
}
export fn if_quic_udp_server_once(port: u16, cert_der: ?[*]const u8, cert_len: usize, priv: ?[*]const u8, alpn: ?[*:0]const u8, flags: u32, timeout_ms: c_int, handler: ?*const fn (?*anyopaque, ?*H3Session, u64, ?[*]Net2OwnedHeader, usize, ?[*]u8, usize) callconv(.c) c_int, handler_ctx: ?*anyopaque) callconv(.c) c_int {
    const fd = socket(2, 2, 17);
    if (fd < 0) return abi.ERR_NETWORK;
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) { var on: c_int = 1; _ = setsockopt(fd, 0xffff, 0x1022, &on, @sizeOf(c_int)); }
    defer _ = close(fd);
    var addr = UdpAddr{};
    addr.family = 2;
    addr.port = @byteSwap(port);
    if (bind(fd, &addr, @sizeOf(UdpAddr)) != 0) return abi.ERR_NETWORK;
    udpSetTimeout(fd, 200);
    const conn = if_quic_conn_server_new(cert_der, cert_len, priv, alpn, flags) orelse return abi.ERR_OOM;
    defer if_quic_conn_destroy(conn);
    const session = if_h3_session_new(conn) orelse return abi.ERR_OOM;
    defer if_h3_session_destroy(session);
    const deadline = nowUs() + @as(u64, @intCast(if (timeout_ms > 0) timeout_ms else 10000)) * 1000;
    var peer_addr: [128]u8 = @splat(0);
    var peer_addr_len: u32 = peer_addr.len;
    var have_peer = false;
    var responded_stream: ?u64 = null;
    var send_buf: [4096]u8 = undefined;
    var recv_buf: [4096]u8 = undefined;
    while (nowUs() < deadline) {
        var addr_len: u32 = peer_addr.len;
        var src_addr: [128]u8 = @splat(0);
        const received = recvfrom(fd, &recv_buf, recv_buf.len, 0, &src_addr, &addr_len);
        if (received > 0) {
            if (!have_peer) {
                _ = c.memcpy(&peer_addr, &src_addr, addr_len);
                peer_addr_len = addr_len;
                have_peer = true;
            }
            if (if_quic_conn_feed_from(conn, &recv_buf, @intCast(received), 0, &src_addr, addr_len) != abi.OK) return abi.ERR_PARSE;
        }
        if (have_peer) {
            var server_sent: usize = 0;
            while (server_sent < 256 and nowUs() < deadline) : (server_sent += 1) {
                var out_len: usize = 0;
                var dest_addr: [128]u8 = @splat(0);
                var dest_len: usize = 0;
                if (if_quic_conn_poll_to(conn, &send_buf, send_buf.len, &out_len, 0, &dest_addr, dest_addr.len, &dest_len) != 1) break;
                if (dest_len == 0) {
                    _ = c.memcpy(&dest_addr, &peer_addr, peer_addr_len);
                    dest_len = peer_addr_len;
                }
                if (sendtoRetry(fd, &send_buf, out_len, &dest_addr, @intCast(dest_len)) < 0) return abi.ERR_NETWORK;
            }
        }
        if (responded_stream) |done_id| {
            if (conn.streamById(done_id, false)) |stream| {
                if (stream.send_fin_acked) return abi.OK;
            }
            if (conn.closed) return abi.OK;
        } else {
            var stream_id: u64 = 0;
            var headers: ?[*]Net2OwnedHeader = null;
            var count: usize = 0;
            var body: ?[*]u8 = null;
            var body_len: usize = 0;
            if (if_h3_server_next_request(session, &stream_id, &headers, &count, &body, &body_len) == abi.OK) {
                const callback = handler orelse return abi.ERR_INVALID;
                const rc = callback(handler_ctx, session, stream_id, headers, count, body, body_len);
                freeOwned(headers, count);
                c.free(body);
                if (rc != abi.OK) return rc;
                responded_stream = stream_id;
                continue;
            }
            if (conn.closed) return abi.ERR_NETWORK;
        }
    }
    return abi.ERR_NETWORK;
}
export fn if_quic_conn_stats(conn_in: ?*const QuicConn, out: ?[*]u64, cap: usize) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const values = out orelse return abi.ERR_INVALID;
    if (cap < 16) return abi.ERR_INVALID;
    values[0] = conn.bytes_sent;
    values[1] = conn.bytes_received;
    values[2] = conn.crypto_send[0].len;
    values[3] = conn.crypto_send_next[0];
    values[4] = conn.crypto_send[1].len;
    values[5] = conn.crypto_send_next[1];
    values[6] = conn.crypto_send[2].len;
    values[7] = conn.crypto_send_next[2];
    values[8] = if (conn.have_send_keys[0]) 1 else 0;
    values[9] = if (conn.have_send_keys[1]) 1 else 0;
    values[10] = if (conn.have_send_keys[2]) 1 else 0;
    values[11] = if (conn.handshake_done) 1 else 0;
    values[12] = conn.pn_next[0];
    values[13] = conn.pn_next[1];
    values[14] = conn.pn_next[2];
    values[15] = conn.app_crypto_nst_count;
    if (cap > 16) values[16] = conn.early_bytes_sent;
    if (cap > 17) values[17] = conn.early_bytes_received;
    if (cap > 18) values[18] = conn.early_data_state;
    if (cap > 19) values[19] = if (conn.resumed) 1 else 0;
    if (cap > 20) values[20] = conn.migration_state;
    if (cap > 21) values[21] = conn.sent_record_dropped;
    if (cap > 22) values[22] = conn.pending_frames.len;
    if (cap > 23) values[23] = conn.datagram_send_count;
    if (cap > 25) values[25] = conn.pending_frames_dropped;
    if (cap > 26) {
        var retained_cap: u64 = conn.pending_frames.cap + conn.datagram_send.cap + conn.datagram_recv.cap;
        for (0..3) |lv| retained_cap += conn.crypto_send[lv].cap;
        for (0..conn.streams.len) |si| {
            if (!conn.streams[si].used) continue;
            retained_cap += conn.streams[si].send_buf.cap + conn.streams[si].h3_body.cap + conn.streams[si].h3_buf.cap + conn.streams[si].h3_blocked_payload.cap;
        }
        values[26] = retained_cap;
    }
    if (cap > 27) values[27] = conn.ack_range_dropped;
    if (cap > 28) {
        var send_retained: u64 = 0;
        var body_retained: u64 = 0;
        for (0..conn.streams.len) |si| {
            if (!conn.streams[si].used) continue;
            send_retained += conn.streams[si].send_buf.len;
            body_retained += conn.streams[si].h3_body.len;
        }
        values[28] = send_retained;
        if (cap > 29) values[29] = body_retained;
    }
    if (cap > 24) {
        var active_records: u64 = 0;
        for (0..conn.sent_records.len) |i| {
            if (conn.sent_records[i].active) active_records += 1;
        }
        values[24] = active_records;
    }
    return abi.OK;
}
export fn if_quic_version_negotiation_encode(dcid: ?[*]const u8, dcid_len: usize, scid: ?[*]const u8, scid_len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (dcid_len > 20 or scid_len > 20) return abi.ERR_INVALID;
    if (dcid_len > 0 and dcid == null) return abi.ERR_INVALID;
    if (scid_len > 0 and scid == null) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    w.byte(0xc0);
    w.byte(0);
    w.byte(0);
    w.byte(0);
    w.byte(0);
    w.byte(@truncate(dcid_len));
    if (dcid_len > 0) w.bytes(dcid.?, dcid_len);
    w.byte(@truncate(scid_len));
    if (scid_len > 0) w.bytes(scid.?, scid_len);
    const versions = [8]u8{ 0x1a, 0x2a, 0x3a, 0x4a, 0, 0, 0, 1 };
    w.bytes(&versions, versions.len);
    return w.finish(out_len);
}
