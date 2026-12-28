const abi = @import("abi.zig");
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
    fn text(self: *Writer, s: [*:0]const u8) void {
        self.bytes(s, c.strlen(s));
    }
    fn finish(self: *Writer, out_len: ?*usize) c_int {
        if (out_len) |p| p.* = self.len;
        if (self.out == null and self.len > 0) return abi.ERR_INVALID;
        if (self.len > self.cap) return abi.ERR_INVALID;
        return abi.OK;
    }
};
fn rotl(v: u32, n: u5) u32 {
    return (v << n) | (v >> @intCast(32 - @as(u6, n)));
}
export fn if_ws_sha1(data: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const output = out orelse return abi.ERR_INVALID;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    if (len > 0x1fffffffffffffff) return abi.ERR_INVALID;
    var h = [5]u32{ 0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0 };
    const total_blocks = (len + 9 + 63) / 64;
    var block_index: usize = 0;
    while (block_index < total_blocks) : (block_index += 1) {
        var block: [64]u8 = @splat(0);
        var i: usize = 0;
        while (i < 64) : (i += 1) {
            const pos = block_index * 64 + i;
            if (pos < len) {
                block[i] = data.?[pos];
            } else if (pos == len) {
                block[i] = 0x80;
            }
        }
        if (block_index == total_blocks - 1) {
            const bit_len: u64 = @as(u64, @intCast(len)) * 8;
            i = 0;
            while (i < 8) : (i += 1) block[56 + i] = @truncate(bit_len >> @intCast(56 - i * 8));
        }
        var w: [80]u32 = undefined;
        i = 0;
        while (i < 16) : (i += 1) {
            w[i] = (@as(u32, block[i * 4]) << 24) | (@as(u32, block[i * 4 + 1]) << 16) | (@as(u32, block[i * 4 + 2]) << 8) | block[i * 4 + 3];
        }
        while (i < 80) : (i += 1) w[i] = rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
        var a = h[0];
        var b = h[1];
        var cc = h[2];
        var d = h[3];
        var e = h[4];
        i = 0;
        while (i < 80) : (i += 1) {
            var f: u32 = 0;
            var k: u32 = 0;
            if (i < 20) {
                f = (b & cc) | ((~b) & d);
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
            const tmp = rotl(a, 5) +% f +% e +% k +% w[i];
            e = d;
            d = cc;
            cc = rotl(b, 30);
            b = a;
            a = tmp;
        }
        h[0] +%= a;
        h[1] +%= b;
        h[2] +%= cc;
        h[3] +%= d;
        h[4] +%= e;
    }
    var i: usize = 0;
    while (i < 5) : (i += 1) {
        output[i * 4] = @truncate(h[i] >> 24);
        output[i * 4 + 1] = @truncate(h[i] >> 16);
        output[i * 4 + 2] = @truncate(h[i] >> 8);
        output[i * 4 + 3] = @truncate(h[i]);
    }
    return abi.OK;
}
const b64_alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
export fn if_ws_base64_encode(data: ?[*]const u8, len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (len > 0 and data == null) return abi.ERR_INVALID;
    var w = Writer{ .out = out, .cap = cap };
    var i: usize = 0;
    while (i < len) {
        const remaining = len - i;
        const b0: u32 = data.?[i];
        const b1: u32 = if (remaining > 1) data.?[i + 1] else 0;
        const b2: u32 = if (remaining > 2) data.?[i + 2] else 0;
        const triple = (b0 << 16) | (b1 << 8) | b2;
        w.byte(b64_alphabet[(triple >> 18) & 63]);
        w.byte(b64_alphabet[(triple >> 12) & 63]);
        w.byte(if (remaining > 1) b64_alphabet[(triple >> 6) & 63] else '=');
        w.byte(if (remaining > 2) b64_alphabet[triple & 63] else '=');
        i += 3;
    }
    if (out) |o| {
        if (w.len < cap) o[w.len] = 0;
    }
    return w.finish(out_len);
}
fn b64Value(ch: u8) i32 {
    if (ch >= 'A' and ch <= 'Z') return ch - 'A';
    if (ch >= 'a' and ch <= 'z') return ch - 'a' + 26;
    if (ch >= '0' and ch <= '9') return ch - '0' + 52;
    if (ch == '+') return 62;
    if (ch == '/') return 63;
    return -1;
}
export fn if_ws_base64_decode(data: ?[*]const u8, len: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (len % 4 != 0) return abi.ERR_PARSE;
    var w = Writer{ .out = out, .cap = cap };
    var i: usize = 0;
    while (i < len) : (i += 4) {
        const last = i + 4 == len;
        var vals: [4]i32 = undefined;
        var pad: usize = 0;
        var j: usize = 0;
        while (j < 4) : (j += 1) {
            const ch = d[i + j];
            if (ch == '=') {
                if (!last or j < 2) return abi.ERR_PARSE;
                pad += 1;
                vals[j] = 0;
            } else {
                if (pad > 0) return abi.ERR_PARSE;
                vals[j] = b64Value(ch);
                if (vals[j] < 0) return abi.ERR_PARSE;
            }
        }
        if (pad > 2) return abi.ERR_PARSE;
        if (pad == 2 and vals[1] & 0x0f != 0) return abi.ERR_PARSE;
        if (pad == 1 and vals[2] & 0x03 != 0) return abi.ERR_PARSE;
        const triple: u32 = (@as(u32, @intCast(vals[0])) << 18) | (@as(u32, @intCast(vals[1])) << 12) | (@as(u32, @intCast(vals[2])) << 6) | @as(u32, @intCast(vals[3]));
        w.byte(@truncate(triple >> 16));
        if (pad < 2) w.byte(@truncate(triple >> 8));
        if (pad < 1) w.byte(@truncate(triple));
    }
    return w.finish(out_len);
}
export fn if_ws_make_key(nonce: ?[*]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const n = nonce orelse return abi.ERR_INVALID;
    return if_ws_base64_encode(n, 16, out, cap, out_len);
}
export fn if_ws_accept_key(key: ?[*:0]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const guid = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
    const klen = c.strlen(k);
    if (klen == 0 or klen > 256) return abi.ERR_INVALID;
    var buf: [320]u8 = undefined;
    _ = c.memcpy(&buf, k, klen);
    _ = c.memcpy(buf[klen..].ptr, guid.ptr, guid.len);
    var digest: [20]u8 = undefined;
    _ = if_ws_sha1(&buf, klen + guid.len, &digest);
    return if_ws_base64_encode(&digest, 20, out, cap, out_len);
}
export fn if_ws_verify_accept(key: ?[*:0]const u8, accept: ?[*:0]const u8) callconv(.c) c_int {
    const a = accept orelse return abi.ERR_INVALID;
    var expected: [64]u8 = undefined;
    var len: usize = 0;
    const rc = if_ws_accept_key(key, &expected, expected.len, &len);
    if (rc != abi.OK) return rc;
    expected[len] = 0;
    if (c.strcmp(@ptrCast(&expected), a) != 0) return abi.ERR_PARSE;
    return abi.OK;
}
fn hasCtlOrSpace(s: [*:0]const u8) bool {
    var i: usize = 0;
    while (s[i] != 0) : (i += 1) {
        if (s[i] <= 0x20 or s[i] == 0x7f) return true;
    }
    return false;
}
fn validHostHeader(s: [*:0]const u8) bool {
    if (s[0] == 0 or hasCtlOrSpace(s)) return false;
    var i: usize = 0;
    while (s[i] != 0) : (i += 1) {
        const ch = s[i];
        if (ch == '/' or ch == '?' or ch == '#' or ch == '@' or ch == '\\' or ch == '"' or ch == '<' or ch == '>' or ch == '^' or ch == '`' or ch == '{' or ch == '|' or ch == '}') return false;
    }
    return true;
}
fn validTokenList(s: [*:0]const u8) bool {
    var i: usize = 0;
    var token_len: usize = 0;
    while (true) {
        const ch = s[i];
        if (ch == 0 or ch == ',') {
            if (token_len == 0) return s[0] == 0;
            token_len = 0;
            if (ch == 0) return true;
            i += 1;
            while (s[i] == ' ' or s[i] == '\t') i += 1;
            continue;
        }
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '!' or ch == '#' or ch == '$' or ch == '%' or ch == '&' or ch == 39 or ch == '*' or ch == '+' or ch == '-' or ch == '.' or ch == '^' or ch == '_' or ch == '`' or ch == '|' or ch == '~';
        if (!ok) return false;
        token_len += 1;
        i += 1;
    }
}
fn validExtensionHeader(s: [*:0]const u8) bool {
    var i: usize = 0;
    while (s[i] != 0) : (i += 1) {
        if ((s[i] < 0x20 and s[i] != '\t') or s[i] == 0x7f) return false;
    }
    return true;
}
export fn if_ws_handshake_request(host: ?[*:0]const u8, path: ?[*:0]const u8, key: ?[*:0]const u8, subprotocol: ?[*:0]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const h = host orelse return abi.ERR_INVALID;
    const p = path orelse return abi.ERR_INVALID;
    const k = key orelse return abi.ERR_INVALID;
    if (h[0] == 0 or p[0] != '/' or k[0] == 0) return abi.ERR_INVALID;
    if (!validHostHeader(h) or hasCtlOrSpace(p) or hasCtlOrSpace(k)) return abi.ERR_INVALID;
    if (subprotocol) |sp| {
        if (!validTokenList(sp)) return abi.ERR_INVALID;
    }
    var w = Writer{ .out = out, .cap = cap };
    w.text("GET ");
    w.text(p);
    w.text(" HTTP/1.1\r\nHost: ");
    w.text(h);
    w.text("\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: ");
    w.text(k);
    w.text("\r\nSec-WebSocket-Version: 13\r\n");
    if (subprotocol) |sp| {
        if (sp[0] != 0) {
            w.text("Sec-WebSocket-Protocol: ");
            w.text(sp);
            w.text("\r\n");
        }
    }
    w.text("\r\n");
    if (out) |o| {
        if (w.len < cap) o[w.len] = 0;
    }
    return w.finish(out_len);
}
export fn if_ws_handshake_response(key: ?[*:0]const u8, subprotocol: ?[*:0]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    var accept: [64]u8 = undefined;
    var accept_len: usize = 0;
    const rc = if_ws_accept_key(key, &accept, accept.len, &accept_len);
    if (rc != abi.OK) return rc;
    accept[accept_len] = 0;
    if (subprotocol) |sp| {
        if (!validTokenList(sp)) return abi.ERR_INVALID;
    }
    var w = Writer{ .out = out, .cap = cap };
    w.text("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ");
    w.bytes(&accept, accept_len);
    w.text("\r\n");
    if (subprotocol) |sp| {
        if (sp[0] != 0) {
            w.text("Sec-WebSocket-Protocol: ");
            w.text(sp);
            w.text("\r\n");
        }
    }
    w.text("\r\n");
    if (out) |o| {
        if (w.len < cap) o[w.len] = 0;
    }
    return w.finish(out_len);
}
export fn if_ws_extract_header(headers: ?[*:0]const u8, name: ?[*:0]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const h = headers orelse return abi.ERR_INVALID;
    const n = name orelse return abi.ERR_INVALID;
    const name_len = c.strlen(n);
    if (name_len == 0) return abi.ERR_INVALID;
    for (0..name_len) |ni| {
        const ch = n[ni];
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '!' or ch == '#' or ch == '$' or ch == '%' or ch == '&' or ch == 39 or ch == '*' or ch == '+' or ch == '-' or ch == '.' or ch == '^' or ch == '_' or ch == '`' or ch == '|' or ch == '~';
        if (!ok) return abi.ERR_INVALID;
    }
    var pos: usize = 0;
    while (h[pos] != 0) {
        var line_end = pos;
        while (h[line_end] != 0 and h[line_end] != '\n') : (line_end += 1) {}
        var trimmed_end = line_end;
        if (trimmed_end > pos and h[trimmed_end - 1] == '\r') trimmed_end -= 1;
        if (trimmed_end > pos + name_len and h[pos + name_len] == ':' and c.strncasecmp(h + pos, n, name_len) == 0) {
            var value_start = pos + name_len + 1;
            while (value_start < trimmed_end and (h[value_start] == ' ' or h[value_start] == '\t')) : (value_start += 1) {}
            var value_end = trimmed_end;
            while (value_end > value_start and (h[value_end - 1] == ' ' or h[value_end - 1] == '\t')) : (value_end -= 1) {}
            var w = Writer{ .out = out, .cap = cap };
            w.bytes(h + value_start, value_end - value_start);
            if (out) |o| {
                if (w.len < cap) o[w.len] = 0;
            }
            return w.finish(out_len);
        }
        if (h[line_end] == 0) break;
        pos = line_end + 1;
    }
    return abi.ERR_NOT_FOUND;
}
pub const WsFrame = extern struct { fin: bool, rsv: u8, opcode: u8, masked: bool, payload_len: u64, mask_key: [4]u8, header_len: usize };
fn validOpcode(opcode: u8) bool {
    return opcode <= 2 or (opcode >= 8 and opcode <= 10);
}
export fn if_ws_frame_encode(opcode: u8, fin: bool, payload: ?[*]const u8, payload_len: usize, mask_key: ?[*]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (!validOpcode(opcode)) return abi.ERR_INVALID;
    if (payload_len > 0 and payload == null) return abi.ERR_INVALID;
    if (opcode >= 8 and (!fin or payload_len > 125)) return abi.ERR_INVALID;
    const header_len: usize = 2 + (if (payload_len < 126) @as(usize, 0) else if (payload_len <= 0xffff) @as(usize, 2) else @as(usize, 8)) + (if (mask_key != null) @as(usize, 4) else @as(usize, 0));
    if (payload_len > cap or header_len > cap - payload_len) {
        if (out_len) |p| p.* = header_len +| payload_len;
        return abi.ERR_INVALID;
    }
    var w = Writer{ .out = out, .cap = cap };
    w.byte((if (fin) @as(u8, 0x80) else 0) | opcode);
    const mask_bit: u8 = if (mask_key != null) 0x80 else 0;
    if (payload_len < 126) {
        w.byte(mask_bit | @as(u8, @truncate(payload_len)));
    } else if (payload_len <= 0xffff) {
        w.byte(mask_bit | 126);
        w.byte(@truncate(payload_len >> 8));
        w.byte(@truncate(payload_len));
    } else {
        w.byte(mask_bit | 127);
        var shift: u6 = 56;
        while (true) {
            w.byte(@truncate(@as(u64, @intCast(payload_len)) >> shift));
            if (shift == 0) break;
            shift -= 8;
        }
    }
    if (mask_key) |mk| {
        w.bytes(mk, 4);
        var i: usize = 0;
        while (i < payload_len) : (i += 1) w.byte(payload.?[i] ^ mk[i % 4]);
    } else if (payload_len > 0) {
        w.bytes(payload.?, payload_len);
    }
    return w.finish(out_len);
}
export fn if_ws_frame_parse(data: ?[*]const u8, len: usize, out: ?*WsFrame) callconv(.c) c_int {
    return wsFrameParse(data, len, out, false);
}
export fn if_ws_frame_parse_ex(data: ?[*]const u8, len: usize, out: ?*WsFrame, allow_rsv1: bool) callconv(.c) c_int {
    return wsFrameParse(data, len, out, allow_rsv1);
}
fn wsFrameParse(data: ?[*]const u8, len: usize, out: ?*WsFrame, allow_rsv1: bool) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (len < 2) return 1;
    o.fin = d[0] & 0x80 != 0;
    o.rsv = (d[0] >> 4) & 7;
    o.opcode = d[0] & 0x0f;
    o.masked = d[1] & 0x80 != 0;
    o.mask_key = @splat(0);
    if (o.rsv & 3 != 0) return abi.ERR_PARSE;
    if (o.rsv == 4 and !allow_rsv1) return abi.ERR_PARSE;
    if (!validOpcode(o.opcode)) return abi.ERR_PARSE;
    const len_code = d[1] & 0x7f;
    var off: usize = 2;
    if (len_code < 126) {
        o.payload_len = len_code;
    } else if (len_code == 126) {
        if (len < off + 2) return 1;
        o.payload_len = (@as(u64, d[off]) << 8) | d[off + 1];
        if (o.payload_len < 126) return abi.ERR_PARSE;
        off += 2;
    } else {
        if (len < off + 8) return 1;
        if (d[off] & 0x80 != 0) return abi.ERR_PARSE;
        var v: u64 = 0;
        var i: usize = 0;
        while (i < 8) : (i += 1) v = (v << 8) | d[off + i];
        o.payload_len = v;
        if (o.payload_len <= 0xffff) return abi.ERR_PARSE;
        off += 8;
    }
    if (o.opcode >= 8 and (!o.fin or o.payload_len > 125)) return abi.ERR_PARSE;
    if (o.masked) {
        if (len < off + 4) return 1;
        _ = c.memcpy(&o.mask_key, d + off, 4);
        off += 4;
    }
    o.header_len = off;
    return abi.OK;
}
export fn if_ws_frame_payload(data: ?[*]const u8, len: usize, frame: ?*const WsFrame, out: ?[*]u8, cap: usize, out_len: ?*usize, consumed: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const f = frame orelse return abi.ERR_INVALID;
    if (!validOpcode(f.opcode)) return abi.ERR_PARSE;
    if (f.header_len < 2 or f.header_len > 14 or f.header_len > len) return abi.ERR_PARSE;
    if (f.payload_len > len - f.header_len) return 1;
    const plen: usize = @intCast(f.payload_len);
    if (plen > cap) {
        if (out_len) |p| p.* = plen;
        return abi.ERR_INVALID;
    }
    if (plen > 0 and out == null) return abi.ERR_INVALID;
    if (f.masked) {
        var i: usize = 0;
        while (i < plen) : (i += 1) out.?[i] = d[f.header_len + i] ^ f.mask_key[i % 4];
    } else if (plen > 0) {
        _ = c.memcpy(out.?, d + f.header_len, plen);
    }
    if (out_len) |p| p.* = plen;
    if (consumed) |p| p.* = f.header_len + plen;
    return abi.OK;
}
pub const WsUtf8 = extern struct { codepoint: u32, minimum: u32, remaining: u8 };
export fn if_ws_utf8_init(state: ?*WsUtf8) callconv(.c) void {
    const s = state orelse return;
    s.codepoint = 0;
    s.minimum = 0;
    s.remaining = 0;
}
export fn if_ws_utf8_feed(state: ?*WsUtf8, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const s = state orelse return abi.ERR_INVALID;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        const b = data.?[i];
        if (s.remaining == 0) {
            if (b < 0x80) {
                continue;
            } else if (b >= 0xc2 and b <= 0xdf) {
                s.codepoint = b & 0x1f;
                s.minimum = 0x80;
                s.remaining = 1;
            } else if (b >= 0xe0 and b <= 0xef) {
                s.codepoint = b & 0x0f;
                s.minimum = 0x800;
                s.remaining = 2;
            } else if (b >= 0xf0 and b <= 0xf4) {
                s.codepoint = b & 0x07;
                s.minimum = 0x10000;
                s.remaining = 3;
            } else {
                return abi.ERR_PARSE;
            }
        } else {
            if (b & 0xc0 != 0x80) return abi.ERR_PARSE;
            s.codepoint = (s.codepoint << 6) | (b & 0x3f);
            s.remaining -= 1;
            if (s.remaining == 0) {
                if (s.codepoint < s.minimum) return abi.ERR_PARSE;
                if (s.codepoint > 0x10ffff) return abi.ERR_PARSE;
                if (s.codepoint >= 0xd800 and s.codepoint <= 0xdfff) return abi.ERR_PARSE;
            }
        }
    }
    return abi.OK;
}
export fn if_ws_utf8_finish(state: ?*const WsUtf8) callconv(.c) c_int {
    const s = state orelse return abi.ERR_INVALID;
    if (s.remaining != 0) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_ws_utf8_valid(data: ?[*]const u8, len: usize) callconv(.c) bool {
    var state = WsUtf8{ .codepoint = 0, .minimum = 0, .remaining = 0 };
    if (if_ws_utf8_feed(&state, data, len) != abi.OK) return false;
    return if_ws_utf8_finish(&state) == abi.OK;
}
const Assembler = struct {
    max_message: usize,
    data: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    opcode: u8 = 0,
    fragmented: bool = false,
    compressed: bool = false,
    pmd: ?*PmdState = null,
    control_data: [125]u8 = @splat(0),
    utf8: WsUtf8 = .{ .codepoint = 0, .minimum = 0, .remaining = 0 },
};
export fn if_ws_assembler_new(max_message: usize) callconv(.c) ?*Assembler {
    const a = abi.create(Assembler) orelse return null;
    a.max_message = if (max_message == 0) 16777216 else @min(max_message, 67108864);
    a.data = null;
    a.len = 0;
    a.cap = 0;
    a.opcode = 0;
    a.fragmented = false;
    a.compressed = false;
    a.pmd = null;
    a.control_data = @splat(0);
    a.utf8 = .{ .codepoint = 0, .minimum = 0, .remaining = 0 };
    return a;
}
export fn if_ws_assembler_destroy(a: ?*Assembler) callconv(.c) void {
    const asm_ = a orelse return;
    if (asm_.pmd) |state| if_ws_pmd_destroy(state);
    c.free(asm_.data);
    c.free(asm_);
}
export fn if_ws_assembler_set_pmd(a: ?*Assembler, params: ?*const WsPmdParams, is_client: bool) callconv(.c) c_int {
    const asm_ = a orelse return abi.ERR_INVALID;
    if (asm_.pmd) |state| if_ws_pmd_destroy(state);
    asm_.pmd = null;
    if (params) |p| {
        if (!p.enabled) return abi.OK;
    }
    asm_.pmd = if_ws_pmd_new(params, is_client, asm_.max_message) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn assemblerShrink(asm_: *Assembler) void {
    if (asm_.cap <= 1048576) return;
    if (c.realloc(asm_.data, 1048576)) |raw| {
        asm_.data = @ptrCast(raw);
        asm_.cap = 1048576;
    }
}
export fn if_ws_assembler_reset(a: ?*Assembler) callconv(.c) void {
    const asm_ = a orelse return;
    assemblerShrink(asm_);
    asm_.len = 0;
    asm_.opcode = 0;
    asm_.fragmented = false;
    asm_.compressed = false;
    if_ws_utf8_init(&asm_.utf8);
}
fn assemblerAppend(a: *Assembler, payload: [*]const u8, payload_len: usize) c_int {
    if (payload_len > a.max_message or a.len > a.max_message - payload_len) return abi.ERR_INVALID;
    if (a.len + payload_len > a.cap) {
        var new_cap = if (a.cap == 0) 256 else a.cap;
        while (new_cap < a.len + payload_len) {
            if (new_cap > a.max_message / 2) {
                new_cap = a.max_message;
                break;
            }
            new_cap *= 2;
        }
        const raw = c.realloc(a.data, new_cap) orelse return abi.ERR_OOM;
        a.data = @ptrCast(raw);
        a.cap = new_cap;
    }
    if (payload_len > 0) _ = c.memcpy(a.data.? + a.len, payload, payload_len);
    a.len += payload_len;
    return abi.OK;
}
export fn if_ws_assembler_feed(a: ?*Assembler, frame: ?*const WsFrame, payload: ?[*]const u8, payload_len: usize, out_opcode: ?*u8, out_data: ?*?[*]const u8, out_len: ?*usize) callconv(.c) c_int {
    const asm_ = a orelse return abi.ERR_INVALID;
    const f = frame orelse return abi.ERR_INVALID;
    if (payload_len > 0 and payload == null) return abi.ERR_INVALID;
    if (!validOpcode(f.opcode)) return abi.ERR_PARSE;
    if (f.opcode >= 8 and !f.fin) return abi.ERR_PARSE;
    if (f.opcode >= 8) {
        if (payload_len > 125) return abi.ERR_PARSE;
        if (payload_len > 0) _ = c.memcpy(&asm_.control_data, payload.?, payload_len);
        if (out_opcode) |p| p.* = f.opcode;
        if (out_data) |p| p.* = &asm_.control_data;
        if (out_len) |p| p.* = payload_len;
        return 2;
    }
    if (f.opcode == 0) {
        if (!asm_.fragmented) return abi.ERR_PARSE;
        if (f.rsv != 0) return abi.ERR_PARSE;
    } else {
        if (asm_.fragmented) return abi.ERR_PARSE;
        if (f.rsv != 0 and f.rsv != 4) return abi.ERR_PARSE;
        if (f.rsv == 4 and asm_.pmd == null) return abi.ERR_PARSE;
        assemblerShrink(asm_);
        asm_.len = 0;
        asm_.opcode = f.opcode;
        asm_.compressed = f.rsv == 4;
        if_ws_utf8_init(&asm_.utf8);
    }
    if (asm_.opcode == 1 and !asm_.compressed) {
        if (if_ws_utf8_feed(&asm_.utf8, payload, payload_len) != abi.OK) {
            if_ws_assembler_reset(asm_);
            return abi.ERR_PARSE;
        }
    }
    const rc = assemblerAppend(asm_, if (payload) |p| p else &[_]u8{0}, payload_len);
    if (rc != abi.OK) {
        if_ws_assembler_reset(asm_);
        return rc;
    }
    if (!f.fin) {
        asm_.fragmented = true;
        return 0;
    }
    if (asm_.compressed) {
        const state = asm_.pmd orelse return abi.ERR_PARSE;
        var plain: ?[*]u8 = null;
        var plain_len: usize = 0;
        const drc = pmdDecompress(state, if (asm_.data) |d| d else @ptrCast(&[_]u8{0}), asm_.len, &plain, &plain_len);
        if (drc != abi.OK) {
            if_ws_assembler_reset(asm_);
            return abi.ERR_PARSE;
        }
        c.free(asm_.data);
        asm_.data = plain;
        asm_.len = plain_len;
        asm_.cap = plain_len;
        asm_.compressed = false;
        if (asm_.opcode == 1 and !if_ws_utf8_valid(asm_.data, asm_.len)) {
            if_ws_assembler_reset(asm_);
            return abi.ERR_PARSE;
        }
    }
    if (asm_.opcode == 1 and if_ws_utf8_finish(&asm_.utf8) != abi.OK) {
        if_ws_assembler_reset(asm_);
        return abi.ERR_PARSE;
    }
    asm_.fragmented = false;
    if (out_opcode) |p| p.* = asm_.opcode;
    if (out_data) |p| p.* = asm_.data;
    if (out_len) |p| p.* = asm_.len;
    return 1;
}
fn validCloseCode(code: u16) bool {
    if (code < 1000 or code >= 5000) return false;
    if (code == 1004 or code == 1005 or code == 1006 or code == 1015) return false;
    if (code >= 1016 and code < 3000) return false;
    return true;
}
export fn if_ws_close_encode(code: u16, reason: ?[*:0]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (!validCloseCode(code)) return abi.ERR_INVALID;
    const reason_len = if (reason) |r| c.strlen(r) else 0;
    if (reason_len > 123) return abi.ERR_INVALID;
    if (reason) |r| {
        if (!if_ws_utf8_valid(r, reason_len)) return abi.ERR_INVALID;
    }
    var w = Writer{ .out = out, .cap = cap };
    w.byte(@truncate(code >> 8));
    w.byte(@truncate(code));
    if (reason) |r| w.bytes(r, reason_len);
    return w.finish(out_len);
}
export fn if_ws_close_parse(payload: ?[*]const u8, len: usize, code: ?*u16, reason: ?[*]u8, cap: usize, reason_len: ?*usize) callconv(.c) c_int {
    if (len == 1 or len > 125) return abi.ERR_PARSE;
    if (len == 0) {
        if (code) |p| p.* = 1005;
        if (reason_len) |p| p.* = 0;
        if (reason) |r| {
            if (cap > 0) r[0] = 0;
        }
        return abi.OK;
    }
    const d = payload orelse return abi.ERR_INVALID;
    const parsed_code = (@as(u16, d[0]) << 8) | d[1];
    if (!validCloseCode(parsed_code)) return abi.ERR_PARSE;
    if (!if_ws_utf8_valid(d + 2, len - 2)) return abi.ERR_PARSE;
    if (code) |p| p.* = parsed_code;
    if (reason == null and cap == 0) {
        if (reason_len) |p| p.* = len - 2;
        return abi.OK;
    }
    var w = Writer{ .out = reason, .cap = cap };
    w.bytes(d + 2, len - 2);
    if (reason) |r| {
        if (w.len < cap) r[w.len] = 0;
    }
    return w.finish(reason_len);
}
export fn if_ws_pong_encode(ping_payload: ?[*]const u8, len: usize, mask_key: ?[*]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    return if_ws_frame_encode(10, true, ping_payload, len, mask_key, out, cap, out_len);
}

extern fn if_deflate_compress(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) c_int;
const Inflater = struct {
    data: [*]const u8,
    len: usize,
    bitpos: usize = 0,
    history: ?[*]const u8 = null,
    history_len: usize = 0,
    out: ?[*]u8 = null,
    out_len: usize = 0,
    out_cap: usize = 0,
    max_out: usize = 0,
    fn bits(self: *Inflater, count: u32) ?u32 {
        if (self.len > 1152921504606846975) return null;
        if (self.bitpos + count > self.len * 8) return null;
        var value: u32 = 0;
        var i: u32 = 0;
        while (i < count) : (i += 1) {
            const byte = self.data[(self.bitpos + i) / 8];
            const bit: u32 = (byte >> @intCast((self.bitpos + i) % 8)) & 1;
            value |= bit << @intCast(i);
        }
        self.bitpos += count;
        return value;
    }
    fn alignByte(self: *Inflater) void {
        self.bitpos = (self.bitpos + 7) / 8 * 8;
    }
    fn push(self: *Inflater, byte: u8) bool {
        if (self.out_len >= self.max_out) return false;
        if (self.out_len == self.out_cap) {
            var new_cap: usize = if (self.out_cap == 0) 1024 else self.out_cap * 2;
            if (new_cap > self.max_out) new_cap = self.max_out;
            if (new_cap <= self.out_cap) return false;
            const raw = c.realloc(self.out, new_cap) orelse return false;
            self.out = @ptrCast(raw);
            self.out_cap = new_cap;
        }
        self.out.?[self.out_len] = byte;
        self.out_len += 1;
        return true;
    }
    fn byteAt(self: *Inflater, total_pos: usize) u8 {
        if (total_pos < self.history_len) return self.history.?[total_pos];
        return self.out.?[total_pos - self.history_len];
    }
};
const HuffDec = struct {
    counts: [16]u16 = @splat(0),
    symbols: [288]u16 = @splat(0),
    fn build(self: *HuffDec, lengths: [*]const u8, count: usize) bool {
        self.counts = @splat(0);
        for (0..count) |i| {
            if (lengths[i] > 15) return false;
            self.counts[lengths[i]] += 1;
        }
        if (self.counts[0] == count) return false;
        var left: i32 = 1;
        for (1..16) |len| {
            left <<= 1;
            left -= self.counts[len];
            if (left < 0) return false;
        }
        var offsets: [16]u16 = @splat(0);
        offsets[1] = 0;
        for (1..15) |len| offsets[len + 1] = offsets[len] + self.counts[len];
        for (0..count) |i| {
            if (lengths[i] != 0) {
                self.symbols[offsets[lengths[i]]] = @intCast(i);
                offsets[lengths[i]] += 1;
            }
        }
        return true;
    }
    fn decode(self: *HuffDec, inf: *Inflater) ?u16 {
        var code: i32 = 0;
        var first: i32 = 0;
        var index: i32 = 0;
        for (1..16) |len| {
            const bit = inf.bits(1) orelse return null;
            code = (code << 1) | @as(i32, @intCast(bit));
            const count: i32 = self.counts[len];
            if (code - first < count) return self.symbols[@intCast(index + (code - first))];
            index += count;
            first = (first + count) << 1;
        }
        return null;
    }
};
const inflate_len_base = [29]u16{ 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 };
const inflate_len_extra = [29]u5{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 };
const inflate_dist_base = [30]u16{ 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 };
const inflate_dist_extra = [30]u5{ 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 };
fn inflateBlock(inf: *Inflater, lit: *HuffDec, dist: *HuffDec) bool {
    while (true) {
        const sym = lit.decode(inf) orelse return false;
        if (sym < 256) {
            if (!inf.push(@truncate(sym))) return false;
        } else if (sym == 256) {
            return true;
        } else {
            if (sym > 285) return false;
            const li = sym - 257;
            var length: usize = inflate_len_base[li];
            if (inflate_len_extra[li] > 0) {
                const extra = inf.bits(inflate_len_extra[li]) orelse return false;
                length += extra;
            }
            const dsym = dist.decode(inf) orelse return false;
            if (dsym > 29) return false;
            var distance: usize = inflate_dist_base[dsym];
            if (inflate_dist_extra[dsym] > 0) {
                const extra = inf.bits(inflate_dist_extra[dsym]) orelse return false;
                distance += extra;
            }
            const total = inf.history_len + inf.out_len;
            if (distance == 0 or distance > total) return false;
            var i: usize = 0;
            while (i < length) : (i += 1) {
                const byte = inf.byteAt(inf.history_len + inf.out_len - distance);
                if (!inf.push(byte)) return false;
            }
        }
    }
}
fn inflateWithHistory(data: [*]const u8, len: usize, history: ?[*]const u8, history_len: usize, max_out: usize, out_data: *?[*]u8, out_len: *usize) c_int {
    var inf = Inflater{ .data = data, .len = len, .history = history, .history_len = history_len, .max_out = if (max_out == 0) 16777216 else max_out };
    var ok = false;
    while (true) {
        if (inf.bitpos >= len * 8) {
            ok = true;
            break;
        }
        const bfinal = inf.bits(1) orelse break;
        const btype = inf.bits(2) orelse break;
        if (btype == 0) {
            inf.alignByte();
            const byte_pos = inf.bitpos / 8;
            if (byte_pos + 4 > len) break;
            const block_len: usize = @as(usize, data[byte_pos]) | (@as(usize, data[byte_pos + 1]) << 8);
            const block_nlen: usize = @as(usize, data[byte_pos + 2]) | (@as(usize, data[byte_pos + 3]) << 8);
            if (block_len != (block_nlen ^ 0xffff)) break;
            if (byte_pos + 4 + block_len > len) break;
            var i: usize = 0;
            var pushed = true;
            while (i < block_len) : (i += 1) {
                if (!inf.push(data[byte_pos + 4 + i])) {
                    pushed = false;
                    break;
                }
            }
            if (!pushed) break;
            inf.bitpos = (byte_pos + 4 + block_len) * 8;
        } else if (btype == 1 or btype == 2) {
            var lit_lengths: [288]u8 = @splat(0);
            var dist_lengths: [32]u8 = @splat(0);
            if (btype == 1) {
                for (0..288) |i| lit_lengths[i] = if (i < 144) 8 else if (i < 256) 9 else if (i < 280) 7 else 8;
                for (0..32) |i| dist_lengths[i] = 5;
            } else {
                const hlit = (inf.bits(5) orelse break) + 257;
                const hdist = (inf.bits(5) orelse break) + 1;
                const hclen = (inf.bits(4) orelse break) + 4;
                if (hlit > 288 or hdist > 32) break;
                const order = [19]u8{ 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 };
                var code_lengths: [19]u8 = @splat(0);
                var read_ok = true;
                for (0..hclen) |i| {
                    const v = inf.bits(3) orelse {
                        read_ok = false;
                        break;
                    };
                    code_lengths[order[i]] = @truncate(v);
                }
                if (!read_ok) break;
                var code_dec = HuffDec{};
                if (!code_dec.build(&code_lengths, 19)) break;
                var all_lengths: [320]u8 = @splat(0);
                var idx: usize = 0;
                while (idx < hlit + hdist) {
                    const sym = code_dec.decode(&inf) orelse {
                        read_ok = false;
                        break;
                    };
                    if (sym < 16) {
                        all_lengths[idx] = @truncate(sym);
                        idx += 1;
                    } else if (sym == 16) {
                        if (idx == 0) {
                            read_ok = false;
                            break;
                        }
                        const prev = all_lengths[idx - 1];
                        const repeat = 3 + (inf.bits(2) orelse {
                            read_ok = false;
                            break;
                        });
                        if (idx + repeat > hlit + hdist) {
                            read_ok = false;
                            break;
                        }
                        for (0..repeat) |_| {
                            all_lengths[idx] = prev;
                            idx += 1;
                        }
                    } else if (sym == 17 or sym == 18) {
                        const repeat = if (sym == 17) 3 + (inf.bits(3) orelse {
                            read_ok = false;
                            break;
                        }) else 11 + (inf.bits(7) orelse {
                            read_ok = false;
                            break;
                        });
                        if (idx + repeat > hlit + hdist) {
                            read_ok = false;
                            break;
                        }
                        idx += repeat;
                    } else {
                        read_ok = false;
                        break;
                    }
                }
                if (!read_ok) break;
                _ = c.memcpy(&lit_lengths, &all_lengths, hlit);
                _ = c.memcpy(&dist_lengths, all_lengths[hlit..].ptr, hdist);
                if (lit_lengths[256] == 0) break;
            }
            var lit_dec = HuffDec{};
            var dist_dec = HuffDec{};
            if (!lit_dec.build(&lit_lengths, 288)) break;
            if (!dist_dec.build(&dist_lengths, 32)) break;
            if (!inflateBlock(&inf, &lit_dec, &dist_dec)) break;
        } else {
            break;
        }
        if (bfinal != 0) {
            ok = true;
            break;
        }
    }
    if (!ok) {
        c.free(inf.out);
        return abi.ERR_PARSE;
    }
    if (inf.out == null) {
        const raw = c.malloc(1) orelse return abi.ERR_OOM;
        inf.out = @ptrCast(raw);
    }
    out_data.* = inf.out;
    out_len.* = inf.out_len;
    return abi.OK;
}
pub const WsPmdParams = extern struct {
    enabled: bool,
    client_no_context_takeover: bool,
    server_no_context_takeover: bool,
    client_max_window_bits: u8,
    server_max_window_bits: u8,
};
fn pmdTrim(s: []const u8) []const u8 {
    var start: usize = 0;
    var end = s.len;
    while (start < end and (s[start] == ' ' or s[start] == '\t')) start += 1;
    while (end > start and (s[end - 1] == ' ' or s[end - 1] == '\t')) end -= 1;
    return s[start..end];
}
fn pmdCiEq(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (0..a.len) |i| {
        var x = a[i];
        var y = b[i];
        if (x >= 'A' and x <= 'Z') x += 32;
        if (y >= 'A' and y <= 'Z') y += 32;
        if (x != y) return false;
    }
    return true;
}
fn pmdParseWindow(value: []const u8) ?u8 {
    var v = pmdTrim(value);
    if (v.len >= 2 and v[0] == '"' and v[v.len - 1] == '"') v = v[1 .. v.len - 1];
    if (v.len == 0 or v.len > 2) return null;
    var n: u8 = 0;
    for (0..v.len) |i| {
        if (v[i] < '0' or v[i] > '9') return null;
        n = n * 10 + (v[i] - '0');
    }
    if (n < 8 or n > 15) return null;
    return n;
}
export fn if_ws_pmd_offer(out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    var w = Writer{ .out = out, .cap = cap };
    w.text("permessage-deflate; client_no_context_takeover; server_no_context_takeover");
    if (out) |o| {
        if (w.len < cap) o[w.len] = 0;
    }
    return w.finish(out_len);
}
export fn if_ws_pmd_parse(value: ?[*:0]const u8, params: ?*WsPmdParams) callconv(.c) c_int {
    const v = value orelse return abi.ERR_INVALID;
    const p = params orelse return abi.ERR_INVALID;
    p.* = .{ .enabled = false, .client_no_context_takeover = false, .server_no_context_takeover = false, .client_max_window_bits = 15, .server_max_window_bits = 15 };
    const text = v[0..c.strlen(v)];
    var ext_start: usize = 0;
    while (ext_start <= text.len) {
        var ext_end = ext_start;
        while (ext_end < text.len and text[ext_end] != ',') ext_end += 1;
        const ext = pmdTrim(text[ext_start..ext_end]);
        var seg_start: usize = 0;
        var first = true;
        var is_pmd = false;
        var local = WsPmdParams{ .enabled = false, .client_no_context_takeover = false, .server_no_context_takeover = false, .client_max_window_bits = 15, .server_max_window_bits = 15 };
        var valid = true;
        while (seg_start <= ext.len) {
            var seg_end = seg_start;
            while (seg_end < ext.len and ext[seg_end] != ';') seg_end += 1;
            const seg = pmdTrim(ext[seg_start..seg_end]);
            if (first) {
                is_pmd = pmdCiEq(seg, "permessage-deflate");
                first = false;
            } else if (is_pmd and seg.len > 0) {
                var eq: ?usize = null;
                for (0..seg.len) |i| {
                    if (seg[i] == '=') {
                        eq = i;
                        break;
                    }
                }
                const name = pmdTrim(if (eq) |e| seg[0..e] else seg);
                const val: []const u8 = if (eq) |e| seg[e + 1 ..] else "";
                if (pmdCiEq(name, "client_no_context_takeover")) {
                    if (eq != null) valid = false;
                    local.client_no_context_takeover = true;
                } else if (pmdCiEq(name, "server_no_context_takeover")) {
                    if (eq != null) valid = false;
                    local.server_no_context_takeover = true;
                } else if (pmdCiEq(name, "client_max_window_bits")) {
                    if (eq == null) {
                        local.client_max_window_bits = 15;
                    } else {
                        local.client_max_window_bits = pmdParseWindow(val) orelse {
                            valid = false;
                            break;
                        };
                    }
                } else if (pmdCiEq(name, "server_max_window_bits")) {
                    if (eq == null) {
                        valid = false;
                        break;
                    }
                    local.server_max_window_bits = pmdParseWindow(val) orelse {
                        valid = false;
                        break;
                    };
                } else {
                    valid = false;
                    break;
                }
            }
            if (seg_end >= ext.len) break;
            seg_start = seg_end + 1;
        }
        if (is_pmd) {
            if (!valid) return abi.ERR_PARSE;
            if (p.enabled) return abi.ERR_PARSE;
            local.enabled = true;
            p.* = local;
        }
        if (ext_end >= text.len) break;
        ext_start = ext_end + 1;
    }
    return if (p.enabled) abi.OK else abi.ERR_NOT_FOUND;
}
const PmdState = struct {
    params: WsPmdParams,
    is_client: bool,
    recv_history: [32768]u8 = @splat(0),
    recv_history_len: usize = 0,
    max_message: usize = 16777216,
};
export fn if_ws_pmd_new(params: ?*const WsPmdParams, is_client: bool, max_message: usize) callconv(.c) ?*PmdState {
    const state = abi.create(PmdState) orelse return null;
    state.params = if (params) |p| p.* else .{ .enabled = true, .client_no_context_takeover = true, .server_no_context_takeover = true, .client_max_window_bits = 15, .server_max_window_bits = 15 };
    state.is_client = is_client;
    state.recv_history = @splat(0);
    state.recv_history_len = 0;
    state.max_message = if (max_message == 0) 16777216 else @min(max_message, 67108864);
    return state;
}
export fn if_ws_pmd_destroy(state: ?*PmdState) callconv(.c) void {
    c.free(state);
}
const BitWriter = struct {
    out: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    bit_buf: u32 = 0,
    bit_len: u8 = 0,
    failed: bool = false,
    fn byte(self: *BitWriter, b: u8) void {
        if (self.len == self.cap) {
            const new_cap = if (self.cap == 0) 256 else self.cap * 2;
            const raw = c.realloc(self.out, new_cap) orelse {
                self.failed = true;
                return;
            };
            self.out = @ptrCast(raw);
            self.cap = new_cap;
        }
        self.out.?[self.len] = b;
        self.len += 1;
    }
    fn bits(self: *BitWriter, value: u32, count: u8) void {
        self.bit_buf |= value << @intCast(self.bit_len);
        self.bit_len += count;
        while (self.bit_len >= 8) {
            self.byte(@truncate(self.bit_buf));
            self.bit_buf >>= 8;
            self.bit_len -= 8;
        }
    }
    fn huffman(self: *BitWriter, code: u32, count: u8) void {
        var reversed: u32 = 0;
        var i: u8 = 0;
        while (i < count) : (i += 1) {
            reversed |= ((code >> @intCast(count - 1 - i)) & 1) << @intCast(i);
        }
        self.bits(reversed, count);
    }
    fn alignBits(self: *BitWriter) void {
        if (self.bit_len > 0) {
            self.byte(@truncate(self.bit_buf));
            self.bit_buf = 0;
            self.bit_len = 0;
        }
    }
};
fn fixedLitCode(symbol: u16, code: *u32, len: *u8) void {
    if (symbol < 144) {
        code.* = 0x30 + symbol;
        len.* = 8;
    } else if (symbol < 256) {
        code.* = 0x190 + (symbol - 144);
        len.* = 9;
    } else if (symbol < 280) {
        code.* = symbol - 256;
        len.* = 7;
    } else {
        code.* = 0xc0 + (symbol - 280);
        len.* = 8;
    }
}
fn pmdCompress(data: [*]const u8, len: usize, out_data: *?[*]u8, out_len: *usize) c_int {
    const length_base = [29]u16{ 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 };
    const length_extra = [29]u8{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 };
    const dist_base = [30]u16{ 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 };
    const dist_extra = [30]u8{ 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 };
    var table: [4096]i32 = @splat(-1);
    var w = BitWriter{};
    w.bits(0, 1);
    w.bits(1, 2);
    var pos: usize = 0;
    while (pos < len) {
        var best_len: usize = 0;
        var best_dist: usize = 0;
        if (pos + 3 <= len) {
            const hash = ((@as(u32, data[pos]) << 16) ^ (@as(u32, data[pos + 1]) << 8) ^ data[pos + 2]) *% 2654435761 >> 20;
            const candidate = table[hash & 4095];
            table[hash & 4095] = @intCast(pos);
            if (candidate >= 0) {
                const cand: usize = @intCast(candidate);
                if (pos > cand and pos - cand <= 32768) {
                    var match_len: usize = 0;
                    while (pos + match_len < len and match_len < 258 and data[cand + match_len] == data[pos + match_len]) match_len += 1;
                    if (match_len >= 3) {
                        best_len = match_len;
                        best_dist = pos - cand;
                    }
                }
            }
        }
        if (best_len >= 3) {
            var symbol: u16 = 285;
            var extra_value: u32 = 0;
            var extra_bits: u8 = 0;
            if (best_len == 258) {
                symbol = 285;
            } else {
                var i: usize = 0;
                while (i < 28) : (i += 1) {
                    if (best_len >= length_base[i] and best_len < length_base[i + 1]) {
                        symbol = @intCast(257 + i);
                        extra_value = @intCast(best_len - length_base[i]);
                        extra_bits = length_extra[i];
                        break;
                    }
                }
            }
            var code: u32 = 0;
            var code_len: u8 = 0;
            fixedLitCode(symbol, &code, &code_len);
            w.huffman(code, code_len);
            if (extra_bits > 0) w.bits(extra_value, extra_bits);
            var dist_symbol: u16 = 0;
            var dist_extra_value: u32 = 0;
            var dist_extra_bits: u8 = 0;
            var i: usize = 0;
            while (i < 30) : (i += 1) {
                const next = if (i + 1 < 30) dist_base[i + 1] else 32769;
                if (best_dist >= dist_base[i] and best_dist < next) {
                    dist_symbol = @intCast(i);
                    dist_extra_value = @intCast(best_dist - dist_base[i]);
                    dist_extra_bits = dist_extra[i];
                    break;
                }
            }
            w.huffman(dist_symbol, 5);
            if (dist_extra_bits > 0) w.bits(dist_extra_value, dist_extra_bits);
            var skipped: usize = 1;
            while (skipped < best_len and pos + skipped + 3 <= len) : (skipped += 1) {
                const p = pos + skipped;
                const hash = ((@as(u32, data[p]) << 16) ^ (@as(u32, data[p + 1]) << 8) ^ data[p + 2]) *% 2654435761 >> 20;
                table[hash & 4095] = @intCast(p);
            }
            pos += best_len;
        } else {
            var code: u32 = 0;
            var code_len: u8 = 0;
            fixedLitCode(data[pos], &code, &code_len);
            w.huffman(code, code_len);
            pos += 1;
        }
        if (w.failed) {
            c.free(w.out);
            return abi.ERR_OOM;
        }
    }
    var eob_code: u32 = 0;
    var eob_len: u8 = 0;
    fixedLitCode(256, &eob_code, &eob_len);
    w.huffman(eob_code, eob_len);
    w.bits(0, 1);
    w.bits(0, 2);
    w.alignBits();
    w.byte(0);
    w.byte(0);
    w.byte(0xff);
    w.byte(0xff);
    if (w.failed or w.out == null or w.len < 4) {
        c.free(w.out);
        return abi.ERR_OOM;
    }
    out_data.* = w.out;
    out_len.* = w.len - 4;
    return abi.OK;
}
fn pmdDecompress(state: *PmdState, data: [*]const u8, len: usize, out_data: *?[*]u8, out_len: *usize) c_int {
    if (len > state.max_message + 1048576) return abi.ERR_PARSE;
    const raw = c.malloc(len + 4) orelse return abi.ERR_OOM;
    const buf: [*]u8 = @ptrCast(raw);
    if (len > 0) _ = c.memcpy(buf, data, len);
    buf[len] = 0;
    buf[len + 1] = 0;
    buf[len + 2] = 0xff;
    buf[len + 3] = 0xff;
    const no_takeover = if (state.is_client) state.params.server_no_context_takeover else state.params.client_no_context_takeover;
    const history: ?[*]const u8 = if (no_takeover or state.recv_history_len == 0) null else &state.recv_history;
    const history_len: usize = if (no_takeover) 0 else state.recv_history_len;
    const rc = inflateWithHistory(buf, len + 4, history, history_len, state.max_message, out_data, out_len);
    c.free(buf);
    if (rc != abi.OK) return rc;
    if (!no_takeover) {
        const plain = out_data.*.?;
        const plain_len = out_len.*;
        if (plain_len >= 32768) {
            _ = c.memcpy(&state.recv_history, plain + plain_len - 32768, 32768);
            state.recv_history_len = 32768;
        } else {
            const keep = @min(state.recv_history_len, 32768 - plain_len);
            if (keep > 0 and state.recv_history_len > keep) {
                _ = c.memmove(&state.recv_history, state.recv_history[state.recv_history_len - keep ..].ptr, keep);
            }
            if (plain_len > 0) _ = c.memcpy(state.recv_history[keep..].ptr, plain, plain_len);
            state.recv_history_len = keep + plain_len;
        }
    }
    return abi.OK;
}
export fn if_ws_pmd_compress(state: ?*PmdState, data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const st = state orelse return abi.ERR_INVALID;
    if (len > st.max_message) return abi.ERR_INVALID;
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    const d: [*]const u8 = if (len == 0) @ptrCast(&[_]u8{0}) else (data orelse return abi.ERR_INVALID);
    return pmdCompress(d, len, od, ol);
}
export fn if_ws_pmd_decompress(state: ?*PmdState, data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const s = state orelse return abi.ERR_INVALID;
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    const d: [*]const u8 = if (len == 0) @ptrCast(&[_]u8{0}) else (data orelse return abi.ERR_INVALID);
    return pmdDecompress(s, d, len, od, ol);
}
export fn if_ws_frame_encode_rsv(opcode: u8, fin: bool, rsv: u8, payload: ?[*]const u8, payload_len: usize, mask_key: ?[*]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (rsv > 7 or rsv & 3 != 0) return abi.ERR_INVALID;
    if (rsv == 4 and opcode != 1 and opcode != 2) return abi.ERR_INVALID;
    if (opcode >= 8 and rsv != 0) return abi.ERR_INVALID;
    const rc = if_ws_frame_encode(opcode, fin, payload, payload_len, mask_key, out, cap, out_len);
    if (rc != abi.OK) return rc;
    if (out) |o| o[0] |= rsv << 4;
    return abi.OK;
}
export fn if_ws_handshake_request_ex(host: ?[*:0]const u8, path: ?[*:0]const u8, key: ?[*:0]const u8, subprotocol: ?[*:0]const u8, extensions: ?[*:0]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const h = host orelse return abi.ERR_INVALID;
    const p = path orelse return abi.ERR_INVALID;
    const k = key orelse return abi.ERR_INVALID;
    if (h[0] == 0 or p[0] != '/' or k[0] == 0) return abi.ERR_INVALID;
    if (!validHostHeader(h) or hasCtlOrSpace(p) or hasCtlOrSpace(k)) return abi.ERR_INVALID;
    if (subprotocol) |sp| {
        if (!validTokenList(sp)) return abi.ERR_INVALID;
    }
    if (extensions) |ext| {
        if (!validExtensionHeader(ext)) return abi.ERR_INVALID;
    }
    var w = Writer{ .out = out, .cap = cap };
    w.text("GET ");
    w.text(p);
    w.text(" HTTP/1.1\r\nHost: ");
    w.text(h);
    w.text("\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: ");
    w.text(k);
    w.text("\r\nSec-WebSocket-Version: 13\r\n");
    if (subprotocol) |sp| {
        if (sp[0] != 0) {
            w.text("Sec-WebSocket-Protocol: ");
            w.text(sp);
            w.text("\r\n");
        }
    }
    if (extensions) |ext| {
        if (ext[0] != 0) {
            w.text("Sec-WebSocket-Extensions: ");
            w.text(ext);
            w.text("\r\n");
        }
    }
    w.text("\r\n");
    if (out) |o| {
        if (w.len < cap) o[w.len] = 0;
    }
    return w.finish(out_len);
}
export fn if_ws_handshake_response_ex(key: ?[*:0]const u8, subprotocol: ?[*:0]const u8, extensions: ?[*:0]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    var accept: [64]u8 = undefined;
    var accept_len: usize = 0;
    const rc = if_ws_accept_key(key, &accept, accept.len, &accept_len);
    if (rc != abi.OK) return rc;
    accept[accept_len] = 0;
    if (subprotocol) |sp| {
        if (!validTokenList(sp)) return abi.ERR_INVALID;
    }
    if (extensions) |ext| {
        if (!validExtensionHeader(ext)) return abi.ERR_INVALID;
    }
    var w = Writer{ .out = out, .cap = cap };
    w.text("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ");
    w.bytes(&accept, accept_len);
    w.text("\r\n");
    if (subprotocol) |sp| {
        if (sp[0] != 0) {
            w.text("Sec-WebSocket-Protocol: ");
            w.text(sp);
            w.text("\r\n");
        }
    }
    if (extensions) |ext| {
        if (ext[0] != 0) {
            w.text("Sec-WebSocket-Extensions: ");
            w.text(ext);
            w.text("\r\n");
        }
    }
    w.text("\r\n");
    if (out) |o| {
        if (w.len < cap) o[w.len] = 0;
    }
    return w.finish(out_len);
}

fn startsCi(text: []const u8, prefix: []const u8) bool {
    if (text.len < prefix.len) return false;
    for (prefix, 0..) |pc, i| {
        var a = text[i];
        var b = pc;
        if (a >= 'A' and a <= 'Z') a += 32;
        if (b >= 'A' and b <= 'Z') b += 32;
        if (a != b) return false;
    }
    return true;
}
fn indexOf(text: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0) return 0;
    if (text.len < needle.len) return null;
    var i: usize = 0;
    while (i + needle.len <= text.len) : (i += 1) {
        if (c.memcmp(text.ptr + i, needle.ptr, needle.len) == 0) return i;
    }
    return null;
}

const builtin = @import("builtin");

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
    if (os_is_apple and (sock_nonblock != 4 or sock_einprogress != 36)) @compileError("socket constants");
    if (os_tag == .windows and sock_einprogress != 10035) @compileError("socket constants");
}
extern fn if_random_bytes(out: ?[*]u8, len: usize) c_int;
const WsTlsConn = opaque {};
const WsTlsOptions = extern struct {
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
extern fn if_tls_connect_fd(fd: c_int, opts: ?*const WsTlsOptions, out: ?*?*WsTlsConn, err: ?[*]u8, errcap: usize) c_int;
extern fn if_tls_read(conn: ?*WsTlsConn, buf: ?[*]u8, cap: usize) isize;
extern fn if_tls_write(conn: ?*WsTlsConn, buf: ?[*]const u8, len: usize) isize;
extern fn if_tls_close(conn: ?*WsTlsConn) void;
const WsAddrInfo = if (builtin.os.tag == .windows) extern struct {
    ai_flags: c_int,
    ai_family: c_int,
    ai_socktype: c_int,
    ai_protocol: c_int,
    ai_addrlen: usize,
    ai_canonname: ?[*:0]u8,
    ai_addr: ?*anyopaque,
    ai_next: ?*WsAddrInfo,
} else if (os_is_apple or os_is_bsd or os_tag == .illumos) extern struct {
    ai_flags: c_int,
    ai_family: c_int,
    ai_socktype: c_int,
    ai_protocol: c_int,
    ai_addrlen: u32,
    ai_canonname: ?[*:0]u8,
    ai_addr: ?*anyopaque,
    ai_next: ?*WsAddrInfo,
} else extern struct {
    ai_flags: c_int,
    ai_family: c_int,
    ai_socktype: c_int,
    ai_protocol: c_int,
    ai_addrlen: u32,
    ai_addr: ?*anyopaque,
    ai_canonname: ?[*:0]u8,
    ai_next: ?*WsAddrInfo,
};
const WsTimeval = if (os_is_apple) extern struct {
    sec: i64,
    usec: i32,
} else if (builtin.os.tag == .linux and @sizeOf(usize) == 4 and builtin.abi != .musl and builtin.abi != .musleabihf) extern struct {
    sec: i32,
    usec: i32,
} else extern struct {
    sec: i64,
    usec: i64,
};
const WsSock = if (builtin.os.tag == .windows) usize else c_int;
const ws_invalid_sock: WsSock = if (builtin.os.tag == .windows) @bitCast(@as(isize, -1)) else -1;
extern "c" fn getaddrinfo(node: ?[*:0]const u8, service: ?[*:0]const u8, hints: ?*const WsAddrInfo, res: *?*WsAddrInfo) c_int;
extern "c" fn freeaddrinfo(res: ?*WsAddrInfo) void;
extern "c" fn socket(domain: c_int, sock_type: c_int, protocol: c_int) WsSock;
extern "c" fn connect(fd: WsSock, addr: ?*const anyopaque, len: u32) c_int;
extern "c" fn setsockopt(fd: WsSock, level: c_int, optname: c_int, optval: ?*const anyopaque, optlen: u32) c_int;
extern "c" fn send(fd: WsSock, buf: ?*const anyopaque, len: usize, flags: c_int) isize;
extern "c" fn recv(fd: WsSock, buf: ?*anyopaque, len: usize, flags: c_int) isize;
extern "c" fn close(fd: c_int) c_int;
extern "ws2_32" fn closesocket(fd: usize) c_int;
extern "ws2_32" fn WSAStartup(version: u16, data: ?*anyopaque) c_int;
extern "c" fn fcntl(fd: c_int, cmd: c_int, ...) callconv(.c) c_int;
extern "c" fn getsockopt(fd: WsSock, level: c_int, optname: c_int, optval: ?*anyopaque, optlen: *u32) c_int;
extern "c" fn __errno_location() *c_int;
extern "c" fn __errno() *c_int;
extern "c" fn __error() *c_int;
extern "c" fn ___errno() *c_int;
extern "c" fn shutdown(fd: WsSock, how: c_int) c_int;
extern "c" fn sched_yield() c_int;
extern "ws2_32" fn WSAGetLastError() c_int;
const WsPollFd = extern struct { fd: WsSock, events: i16, revents: i16 };
extern "c" fn poll(fds: *WsPollFd, nfds: usize, timeout: c_int) c_int;
extern "ws2_32" fn WSAPoll(fds: *WsPollFd, nfds: u32, timeout: c_int) c_int;
extern "ws2_32" fn ioctlsocket(fd: usize, cmd: i64, arg: *u32) c_int;
fn wsErrno() c_int {
    if (builtin.os.tag == .windows) return WSAGetLastError();
    if (builtin.abi == .android or builtin.abi == .androideabi) return __errno().*;
    if (os_is_apple or os_is_bsd) return __error().*;
    if (os_tag == .illumos) return ___errno().*;
    return __errno_location().*;
}
fn wsNowMonoMs() i64 {
    var ts: c.Timespec = .{ .sec = 0, .nsec = 0 };
    if (c.clock_gettime(1, &ts) == 0) return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
    return 0;
}
fn wsSetRecvTimeout(fd: WsSock, timeout_ms: i64) void {
    if (comptime builtin.os.tag == .windows) {
        var t: u32 = if (timeout_ms <= 0) 0 else @intCast(@min(timeout_ms, 3600000));
        _ = setsockopt(fd, 0xffff, 0x1006, &t, @sizeOf(u32));
    } else {
        var tv: WsTimeval = undefined;
        tv.sec = @intCast(@divTrunc(@max(timeout_ms, 0), 1000));
        tv.usec = @intCast(@mod(@max(timeout_ms, 0), 1000) * 1000);
        const sol: c_int = sol_socket_c;
        const rcv: c_int = so_rcvtimeo_c;
        _ = setsockopt(fd, sol, rcv, &tv, @sizeOf(WsTimeval));
    }
}
fn wsConnectWithTimeout(fd: WsSock, addr: ?*const anyopaque, addrlen: u32, timeout_ms: i64) bool {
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
        fn run(f: WsSock, flags: c_int) void {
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
    const e = wsErrno();
    const in_progress = e == sock_einprogress;
    if (!in_progress) {
        restore(fd, saved_flags);
        return false;
    }
    var pfd = WsPollFd{ .fd = fd, .events = 4, .revents = 0 };
    const poll_deadline = wsNowMonoMs() + timeout_ms;
    var prc: c_int = 0;
    while (true) {
        const remain = poll_deadline - wsNowMonoMs();
        if (remain <= 0) break;
        pfd.revents = 0;
        prc = if (is_win) WSAPoll(&pfd, 1, @intCast(@min(remain, 60000))) else poll(&pfd, 1, @intCast(@min(remain, 60000)));
        if (prc >= 0 or wsErrno() != 4) break;
    }
    if (prc <= 0) {
        restore(fd, saved_flags);
        return false;
    }
    var so_err: c_int = 0;
    var so_len: u32 = @sizeOf(c_int);
    const sol: c_int = sol_socket_c;
    const so_error: c_int = so_error_c;
    const ok = getsockopt(fd, sol, so_error, &so_err, &so_len) == 0 and so_err == 0;
    restore(fd, saved_flags);
    return ok;
}
var ws_winsock_state: i32 = 0;
fn wsEnsureWinsock() bool {
    if (comptime builtin.os.tag != .windows) return true;
    if (@atomicLoad(i32, &ws_winsock_state, .acquire) == 1) return true;
    var data: [512]u8 align(8) = undefined;
    if (WSAStartup(0x0202, &data) != 0) return false;
    @atomicStore(i32, &ws_winsock_state, 1, .release);
    return true;
}
fn wsCloseSock(fd: WsSock) void {
    if (fd == ws_invalid_sock) return;
    if (comptime builtin.os.tag == .windows) {
        _ = closesocket(fd);
    } else {
        _ = close(fd);
    }
}
const WsMsg = struct {
    next: ?*WsMsg = null,
    opcode: u8 = 0,
    data: ?[*]u8 = null,
    len: usize = 0,
    rc: c_int = 0,
};
pub const WsConn = struct {
    fd: WsSock = ws_invalid_sock,
    tls: ?*WsTlsConn = null,
    assembler: ?*Assembler = null,
    pmd: ?*PmdState = null,
    buf: ?[*]u8 = null,
    buf_len: usize = 0,
    buf_pos: usize = 0,
    buf_cap: usize = 0,
    closed: bool = false,
    protocol: [128]u8 = @splat(0),
    extensions: [256]u8 = @splat(0),
    refs: i32 = 1,
    write_lock: u32 = 0,
    pmd_lock: u32 = 0,
    queue_lock: u32 = 0,
    queue_head: ?*WsMsg = null,
    queue_tail: ?*WsMsg = null,
    queue_count: usize = 0,
    queue_bytes: usize = 0,
    reader_started: bool = false,
    destroy_requested: bool = false,
    queue_broken: bool = false,
};
fn wsSpinLock(word: *u32) void {
    var spins: u32 = 0;
    var rounds: u32 = 0;
    while (@atomicRmw(u32, word, .Xchg, 1, .acquire) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            rounds += 1;
            if (rounds >= 64) {
                rounds = 0;
                var ts: c.Timespec = .{ .sec = 0, .nsec = 50000 };
                _ = nanosleep(&ts, null);
            } else if (comptime builtin.os.tag != .windows) {
                _ = sched_yield();
            }
        }
    }
}
fn wsSpinUnlock(word: *u32) void {
    @atomicStore(u32, word, 0, .release);
}
var ws_conn_count: i32 = 0;
var ws_queue_bytes_total: u64 = 0;
var ws_queue_count_total: u64 = 0;
fn wsQueueTotalSub(bytes: usize) void {
    var cur = @atomicLoad(u64, &ws_queue_bytes_total, .acquire);
    while (true) {
        const next = cur - @min(cur, @as(u64, @intCast(bytes)));
        if (@cmpxchgStrong(u64, &ws_queue_bytes_total, cur, next, .acq_rel, .acquire)) |actual| {
            cur = actual;
        } else break;
    }
    cur = @atomicLoad(u64, &ws_queue_count_total, .acquire);
    while (true) {
        const next = if (cur > 0) cur - 1 else 0;
        if (@cmpxchgStrong(u64, &ws_queue_count_total, cur, next, .acq_rel, .acquire)) |actual| {
            cur = actual;
        } else break;
    }
}
fn wsRetain(conn: *WsConn) void {
    _ = @atomicRmw(i32, &conn.refs, .Add, 1, .acq_rel);
}
fn wsRelease(conn: *WsConn) void {
    if (@atomicRmw(i32, &conn.refs, .Sub, 1, .acq_rel) != 1) return;
    _ = @atomicRmw(i32, &ws_conn_count, .Sub, 1, .acq_rel);
    if (conn.tls) |tls| if_tls_close(tls);
    wsCloseSock(conn.fd);
    if (conn.assembler) |a| if_ws_assembler_destroy(a);
    if (conn.pmd) |pp| if_ws_pmd_destroy(pp);
    c.free(conn.buf);
    var msg = conn.queue_head;
    while (msg) |m| {
        const next = m.next;
        wsQueueTotalSub(m.len);
        c.free(m.data);
        c.free(m);
        msg = next;
    }
    abi.destroy(conn);
}
fn wsIsClosed(conn: *WsConn) bool {
    return @atomicLoad(bool, &conn.closed, .acquire);
}
fn wsSetClosed(conn: *WsConn) void {
    @atomicStore(bool, &conn.closed, true, .release);
}
fn wsWriteLocked(conn: *WsConn, data: [*]const u8, len: usize) bool {
    var done: usize = 0;
    var timeouts: usize = 0;
    while (done < len) {
        const n: isize = if (conn.tls) |tls| if_tls_write(tls, data + done, len - done) else send(conn.fd, data + done, @min(len - done, 1 << 30), 0);
        if (n > 0) {
            done += @intCast(n);
            timeouts = 0;
            continue;
        }
        if (conn.tls == null and n < 0) {
            const e = wsErrno();
            if (e == 4 or e == 10004) continue;
            const is_timeout = if (builtin.os.tag == .windows) (e == 10060 or e == 10035) else if (os_is_apple or os_is_bsd) e == 35 else e == 11;
            if (is_timeout and timeouts < 3 and !@atomicLoad(bool, &conn.destroy_requested, .acquire)) {
                timeouts += 1;
                continue;
            }
        }
        return false;
    }
    return true;
}
fn wsConnWrite(conn: *WsConn, data: [*]const u8, len: usize) bool {
    wsSpinLock(&conn.write_lock);
    defer wsSpinUnlock(&conn.write_lock);
    return wsWriteLocked(conn, data, len);
}
fn wsConnFill(conn: *WsConn) bool {
    return wsConnFillDeadline(conn, 0);
}
fn wsConnFillDeadline(conn: *WsConn, deadline_ms: i64) bool {
    if (deadline_ms != 0 and wsNowMonoMs() >= deadline_ms) return false;
    if (conn.buf_pos > 0 and conn.buf_pos + conn.buf_len >= conn.buf_cap) {
        if (conn.buf_len > 0) _ = c.memmove(conn.buf, conn.buf.? + conn.buf_pos, conn.buf_len);
        conn.buf_pos = 0;
    }
    if (conn.buf_pos + conn.buf_len == conn.buf_cap) {
        if (conn.buf_cap >= 17825792) return false;
        const ncap = if (conn.buf_cap == 0) 16384 else @min(conn.buf_cap * 2, 17825792);
        const np = c.realloc(conn.buf, ncap) orelse return false;
        conn.buf = @ptrCast(np);
        conn.buf_cap = ncap;
    }
    const at = conn.buf_pos + conn.buf_len;
    var n: isize = if (conn.tls) |tls| if_tls_read(tls, conn.buf.? + at, conn.buf_cap - at) else recv(conn.fd, conn.buf.? + at, conn.buf_cap - at, 0);
    var retries: usize = 0;
    while (n == -2 and conn.tls != null and !@atomicLoad(bool, &conn.destroy_requested, .acquire)) {
        if (deadline_ms != 0 and wsNowMonoMs() >= deadline_ms) return false;
        retries += 1;
        if (retries > 4) {
            var ts: c.Timespec = .{ .sec = 0, .nsec = 5000000 };
            _ = nanosleep(&ts, null);
        }
        n = if_tls_read(conn.tls, conn.buf.? + at, conn.buf_cap - at);
    }
    while (n < 0 and conn.tls == null and (wsErrno() == 4 or wsErrno() == 10004) and !@atomicLoad(bool, &conn.destroy_requested, .acquire)) {
        if (deadline_ms != 0 and wsNowMonoMs() >= deadline_ms) return false;
        n = recv(conn.fd, conn.buf.? + at, conn.buf_cap - at, 0);
    }
    if (n <= 0) return false;
    conn.buf_len += @intCast(n);
    return true;
}
fn wsConnConsume(conn: *WsConn, n: usize) void {
    if (n >= conn.buf_len) {
        conn.buf_len = 0;
        conn.buf_pos = 0;
        if (conn.buf_cap > 262144) {
            if (c.realloc(conn.buf, 262144)) |np| {
                conn.buf = @ptrCast(np);
                conn.buf_cap = 262144;
            }
        }
        return;
    }
    conn.buf_pos += n;
    conn.buf_len -= n;
}
fn wsParseUrl(url: [*:0]const u8, secure: *bool, host: [*]u8, host_cap: usize, port: *c_int, path: [*]u8, path_cap: usize) bool {
    const text = abi.sliceZ(url);
    var rest: []const u8 = undefined;
    if (startsCi(text, "ws://")) {
        secure.* = false;
        rest = text[5..];
        port.* = 80;
    } else if (startsCi(text, "wss://")) {
        secure.* = true;
        rest = text[6..];
        port.* = 443;
    } else return false;
    var auth_end: usize = rest.len;
    for (rest, 0..) |ch, i| {
        if (ch == '/' or ch == '?' or ch == '#') {
            auth_end = i;
            break;
        }
    }
    for (rest) |ch| {
        if (ch <= 0x20 or ch == 0x7f) return false;
    }
    var auth = rest[0..auth_end];
    if (lastIndexOf(auth, '@') != null) return false;
    var host_slice: []const u8 = auth;
    if (auth.len > 0 and auth[0] == '[') {
        const close_bracket = indexOf(auth, "]") orelse return false;
        host_slice = auth[1..close_bracket];
        if (close_bracket + 1 < auth.len) {
            if (auth[close_bracket + 1] != ':') return false;
            port.* = parsePort(auth[close_bracket + 2 ..]) orelse return false;
        }
    } else if (lastIndexOf(auth, ':')) |colon| {
        host_slice = auth[0..colon];
        port.* = parsePort(auth[colon + 1 ..]) orelse return false;
    }
    if (host_slice.len == 0 or host_slice.len + 1 > host_cap) return false;
    _ = c.memcpy(host, host_slice.ptr, host_slice.len);
    host[host_slice.len] = 0;
    var path_slice: []const u8 = "/";
    if (auth_end < rest.len) {
        path_slice = rest[auth_end..];
        if (path_slice.len > 0 and path_slice[0] == '?') {
            if (path_slice.len + 2 > path_cap) return false;
            path[0] = '/';
            _ = c.memcpy(path + 1, path_slice.ptr, path_slice.len);
            path[path_slice.len + 1] = 0;
            return true;
        }
        if (indexOf(path_slice, "#")) |hash| path_slice = path_slice[0..hash];
        if (path_slice.len == 0) path_slice = "/";
    }
    if (path_slice.len + 1 > path_cap) return false;
    _ = c.memcpy(path, path_slice.ptr, path_slice.len);
    path[path_slice.len] = 0;
    return true;
}
fn parsePort(text: []const u8) ?c_int {
    if (text.len == 0 or text.len > 5) return null;
    var v: c_int = 0;
    for (text) |ch| {
        if (ch < '0' or ch > '9') return null;
        v = v * 10 + (ch - '0');
    }
    if (v <= 0 or v > 65535) return null;
    return v;
}
fn lastIndexOf(text: []const u8, ch: u8) ?usize {
    var i = text.len;
    while (i > 0) {
        i -= 1;
        if (text[i] == ch) return i;
    }
    return null;
}

extern "c" fn pthread_create(thread: *usize, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_detach(thread: usize) c_int;
extern "kernel32" fn CreateThread(attr: ?*anyopaque, stack_size: usize, start: *const fn (?*anyopaque) callconv(.winapi) u32, arg: ?*anyopaque, flags: u32, thread_id: ?*u32) ?*anyopaque;
extern "kernel32" fn CloseHandle(handle: ?*anyopaque) c_int;
extern "c" fn nanosleep(req: *const c.Timespec, rem: ?*c.Timespec) c_int;
const WsDnsJob = struct {
    host: [*:0]u8,
    port_text: [16]u8 = @splat(0),
    hints: WsAddrInfo = undefined,
    results: ?*WsAddrInfo = null,
    rc: c_int = -1,
    state: u32 = 0,
};
var ws_dns_running: i32 = 0;
fn wsDnsJobRun(job: *WsDnsJob) void {
    job.rc = getaddrinfo(job.host, @ptrCast(&job.port_text), &job.hints, &job.results);
    const abandoned = @atomicRmw(u32, &job.state, .Xchg, 1, .acq_rel) == 2;
    _ = @atomicRmw(i32, &ws_dns_running, .Sub, 1, .acq_rel);
    if (abandoned) {
        freeaddrinfo(job.results);
        c.free(job.host);
        c.free(job);
    }
}
fn wsDnsJobThread(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    wsDnsJobRun(@ptrCast(@alignCast(arg.?)));
    return null;
}
fn wsDnsJobThreadWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    wsDnsJobRun(@ptrCast(@alignCast(arg.?)));
    return 0;
}
fn wsResolveWithDeadline(host: [*:0]const u8, port: c_int, timeout_ms: i64) ?*WsAddrInfo {
    if (timeout_ms <= 0) return null;
    const slot_deadline = wsNowMonoMs() + timeout_ms;
    while (true) {
        if (@atomicRmw(i32, &ws_dns_running, .Add, 1, .acq_rel) < 4) break;
        _ = @atomicRmw(i32, &ws_dns_running, .Sub, 1, .acq_rel);
        if (wsNowMonoMs() >= slot_deadline) return null;
        var ts: c.Timespec = .{ .sec = 0, .nsec = 5000000 };
        _ = nanosleep(&ts, null);
    }
    if (wsNowMonoMs() >= slot_deadline) {
        _ = @atomicRmw(i32, &ws_dns_running, .Sub, 1, .acq_rel);
        return null;
    }
    const job_mem = c.malloc(@sizeOf(WsDnsJob)) orelse {
        _ = @atomicRmw(i32, &ws_dns_running, .Sub, 1, .acq_rel);
        return null;
    };
    const job: *WsDnsJob = @ptrCast(@alignCast(job_mem));
    job.* = .{ .host = abi.dupeZ(host) orelse {
        c.free(job);
        _ = @atomicRmw(i32, &ws_dns_running, .Sub, 1, .acq_rel);
        return null;
    } };
    _ = c.snprintf(&job.port_text, job.port_text.len, "%d", port);
    _ = c.memset(&job.hints, 0, @sizeOf(WsAddrInfo));
    job.hints.ai_family = 0;
    job.hints.ai_socktype = 1;
    var spawned = false;
    var spawn_attempt: usize = 0;
    while (spawn_attempt < 2 and !spawned) : (spawn_attempt += 1) {
        if (spawn_attempt > 0) {
            if (wsNowMonoMs() + 10 >= slot_deadline) break;
            var ts: c.Timespec = .{ .sec = 0, .nsec = 10000000 };
            _ = nanosleep(&ts, null);
        }
        if (comptime builtin.os.tag == .windows) {
            if (CreateThread(null, 0, wsDnsJobThreadWin, job, 0, null)) |handle| {
                _ = CloseHandle(handle);
                spawned = true;
            }
        } else {
            var thread: usize = 0;
            if (pthread_create(&thread, null, wsDnsJobThread, job) == 0) {
                _ = pthread_detach(thread);
                spawned = true;
            }
        }
    }
    if (!spawned) {
        _ = @atomicRmw(i32, &ws_dns_running, .Sub, 1, .acq_rel);
        c.free(job.host);
        c.free(job);
        return null;
    }
    const deadline = slot_deadline;
    while (wsNowMonoMs() < deadline) {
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
fn wsSockSetNonblock(fd: WsSock, saved: *c_int) bool {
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
fn wsSockRestoreBlocking(fd: WsSock, saved: c_int) void {
    if (comptime builtin.os.tag == .windows) {
        var off: u32 = 0;
        _ = ioctlsocket(fd, -2147195266, &off);
    } else {
        _ = fcntl(fd, 4, saved);
    }
}
fn wsConnectTcp(host: [*:0]const u8, port: c_int, timeout_ms: c_int) WsSock {
    if (!wsEnsureWinsock()) return ws_invalid_sock;
    const total_timeout: i64 = if (timeout_ms > 0) timeout_ms else 15000;
    const dns_budget: i64 = @min(total_timeout, 5000);
    const results: ?*WsAddrInfo = wsResolveWithDeadline(host, port, dns_budget);
    if (results == null) return ws_invalid_sock;
    defer freeaddrinfo(results);
    var entries: [32]*WsAddrInfo = undefined;
    var entry_count: usize = 0;
    var ai: ?*WsAddrInfo = results;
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
    var ordered: [32]*WsAddrInfo = undefined;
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
    const Pending = struct { fd: WsSock = ws_invalid_sock, saved: c_int = 0, started: i64 = 0 };
    var pending: [8]Pending = @splat(.{});
    var pending_count: usize = 0;
    var next_entry: usize = 0;
    var last_start: i64 = 0;
    var winner: WsSock = ws_invalid_sock;
    const connect_deadline = wsNowMonoMs() + @min(total_timeout, 10000);
    while (winner == ws_invalid_sock) {
        const now = wsNowMonoMs();
        if (now >= connect_deadline) break;
        if (next_entry < ordered_count and pending_count < pending.len and (pending_count == 0 or now - last_start >= 250)) {
            const entry = ordered[next_entry];
            next_entry += 1;
            last_start = now;
            const fd = socket(entry.ai_family, entry.ai_socktype, entry.ai_protocol);
            if (fd == ws_invalid_sock) {
                last_start = 0;
                continue;
            }
            const timeout: c_int = if (timeout_ms > 0) timeout_ms else 15000;
            if (comptime builtin.os.tag == .windows) {
                var t: u32 = @intCast(timeout);
                _ = setsockopt(fd, 0xffff, 0x1006, &t, @sizeOf(u32));
                _ = setsockopt(fd, 0xffff, 0x1005, &t, @sizeOf(u32));
            } else {
                var tv: WsTimeval = undefined;
                tv.sec = @divTrunc(timeout, 1000);
                tv.usec = if (comptime os_is_apple) @intCast(@mod(timeout, 1000) * 1000) else @mod(timeout, 1000) * 1000;
                const sol: c_int = sol_socket_c;
                const rcv: c_int = so_rcvtimeo_c;
                const snd: c_int = so_sndtimeo_c;
                _ = setsockopt(fd, sol, rcv, &tv, @sizeOf(WsTimeval));
                _ = setsockopt(fd, sol, snd, &tv, @sizeOf(WsTimeval));
            }
            var saved: c_int = 0;
            if (!wsSockSetNonblock(fd, &saved)) {
                if (wsConnectWithTimeout(fd, entry.ai_addr, @intCast(entry.ai_addrlen), @min(connect_deadline - now, 5000))) {
                    winner = fd;
                } else {
                    wsCloseSock(fd);
                    last_start = 0;
                }
                continue;
            }
            if (connect(fd, entry.ai_addr, @intCast(entry.ai_addrlen)) == 0) {
                wsSockRestoreBlocking(fd, saved);
                winner = fd;
                continue;
            }
            const e = wsErrno();
            const in_progress = e == sock_einprogress;
            if (!in_progress) {
                wsCloseSock(fd);
                last_start = 0;
                continue;
            }
            pending[pending_count] = .{ .fd = fd, .saved = saved, .started = now };
            pending_count += 1;
            continue;
        }
        if (pending_count == 0) break;
        var pfds: [8]WsPollFd = undefined;
        for (0..pending_count) |i| pfds[i] = .{ .fd = pending[i].fd, .events = 4, .revents = 0 };
        var wait_ms: i64 = 250;
        if (next_entry < ordered_count) wait_ms = @min(wait_ms, @max(@as(i64, 1), 250 - (now - last_start)));
        wait_ms = @min(wait_ms, @max(@as(i64, 1), connect_deadline - now));
        for (0..pending_count) |i| wait_ms = @min(wait_ms, @max(@as(i64, 1), 5000 - (now - pending[i].started)));
        const polled_count = pending_count;
        const prc = if (comptime builtin.os.tag == .windows) WSAPoll(&pfds[0], @intCast(polled_count), @intCast(wait_ms)) else poll(&pfds[0], polled_count, @intCast(wait_ms));
        const after = wsNowMonoMs();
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
                    wsSockRestoreBlocking(pending[i].fd, pending[i].saved);
                    winner = pending[i].fd;
                    pending[i].fd = ws_invalid_sock;
                    break;
                }
            }
            if (ready or expired) {
                wsCloseSock(pending[i].fd);
                pending_count -= 1;
                pending[i] = pending[pending_count];
                pending[pending_count] = .{};
                last_start = 0;
            }
        }
    }
    for (0..pending_count) |i| {
        if (pending[i].fd != ws_invalid_sock) wsCloseSock(pending[i].fd);
    }
    return winner;
}

fn wsQueuePush(conn: *WsConn, opcode: u8, data: ?[*]u8, len: usize, rc: c_int) void {
    const mem = c.malloc(@sizeOf(WsMsg)) orelse {
        c.free(data);
        @atomicStore(bool, &conn.queue_broken, true, .release);
        return;
    };
    const msg: *WsMsg = @ptrCast(@alignCast(mem));
    msg.* = .{ .next = null, .opcode = opcode, .data = data, .len = len, .rc = rc };
    while (true) {
        wsSpinLock(&conn.queue_lock);
        const full = rc == 0 and opcode != 8 and conn.queue_count > 0 and (conn.queue_count >= 64 or conn.queue_bytes + len > 8388608);
        if (!full) {
            if (conn.queue_tail) |tail| {
                tail.next = msg;
            } else {
                conn.queue_head = msg;
            }
            conn.queue_tail = msg;
            conn.queue_count += 1;
            conn.queue_bytes += len;
            _ = @atomicRmw(u64, &ws_queue_bytes_total, .Add, @intCast(len), .acq_rel);
            _ = @atomicRmw(u64, &ws_queue_count_total, .Add, 1, .acq_rel);
            wsSpinUnlock(&conn.queue_lock);
            return;
        }
        wsSpinUnlock(&conn.queue_lock);
        if (@atomicLoad(bool, &conn.destroy_requested, .acquire)) {
            c.free(data);
            c.free(msg);
            return;
        }
        var ts: c.Timespec = .{ .sec = 0, .nsec = 5000000 };
        _ = nanosleep(&ts, null);
    }
}
fn wsReaderLoop(conn: *WsConn) void {
    defer wsRelease(conn);
    while (true) {
        if (conn.buf_len == 0 and conn.buf_cap > 262144) {
            if (c.realloc(conn.buf, 262144)) |np| {
                conn.buf = @ptrCast(np);
                conn.buf_cap = 262144;
                conn.buf_pos = 0;
            }
        }
        if (@atomicLoad(bool, &conn.queue_broken, .acquire)) return;
        if (@atomicLoad(bool, &conn.destroy_requested, .acquire)) {
            wsQueuePush(conn, 0, null, 0, abi.ERR_IO);
            return;
        }
        var frame: WsFrame = undefined;
        var prc: c_int = 1;
        if (conn.buf_len > 0) {
            prc = if_ws_frame_parse_ex(conn.buf.? + conn.buf_pos, conn.buf_len, &frame, conn.pmd != null);
        }
        if (prc == 1) {
            if (!wsConnFill(conn)) {
                wsQueuePush(conn, 0, null, 0, abi.ERR_NETWORK);
                return;
            }
            continue;
        }
        if (prc != abi.OK) {
            wsQueuePush(conn, 0, null, 0, prc);
            return;
        }
        if (frame.masked) {
            wsQueuePush(conn, 0, null, 0, abi.ERR_PARSE);
            return;
        }
        if (frame.payload_len > 16777216) {
            wsQueuePush(conn, 0, null, 0, abi.ERR_PARSE);
            return;
        }
        const plen: usize = @intCast(frame.payload_len);
        if (conn.buf_len < frame.header_len + plen) {
            if (!wsConnFill(conn)) {
                wsQueuePush(conn, 0, null, 0, abi.ERR_NETWORK);
                return;
            }
            continue;
        }
        const payload_buf = abi.allocBytes(if (plen == 0) 1 else plen) orelse {
            wsQueuePush(conn, 0, null, 0, abi.ERR_OOM);
            return;
        };
        var payload_len: usize = 0;
        var consumed: usize = 0;
        const frc = if_ws_frame_payload(conn.buf.? + conn.buf_pos, conn.buf_len, &frame, payload_buf, plen, &payload_len, &consumed);
        if (frc != abi.OK) {
            c.free(@ptrCast(payload_buf));
            wsQueuePush(conn, 0, null, 0, frc);
            return;
        }
        wsConnConsume(conn, consumed);
        if (frame.opcode == 9) {
            _ = wsSendInternal(conn, 10, payload_buf, payload_len, true);
            c.free(@ptrCast(payload_buf));
            continue;
        }
        if (frame.opcode == 10) {
            c.free(@ptrCast(payload_buf));
            continue;
        }
        if (frame.opcode == 8) {
            var close_code: u16 = 0;
            if (if_ws_close_parse(payload_buf, payload_len, &close_code, null, 0, null) != abi.OK) {
                c.free(@ptrCast(payload_buf));
                wsQueuePush(conn, 0, null, 0, abi.ERR_PARSE);
                return;
            }
            wsSetClosed(conn);
            wsQueuePush(conn, 8, payload_buf, payload_len, 0);
            wsQueuePush(conn, 0, null, 0, abi.ERR_NETWORK);
            return;
        }
        var msg_opcode: u8 = 0;
        var msg_data: ?[*]const u8 = null;
        var msg_len: usize = 0;
        const arc = if_ws_assembler_feed(conn.assembler, &frame, payload_buf, payload_len, &msg_opcode, &msg_data, &msg_len);
        c.free(@ptrCast(payload_buf));
        if (arc == 0) continue;
        if (arc != 1 and arc != 2) {
            wsQueuePush(conn, 0, null, 0, arc);
            return;
        }
        const copy = abi.allocBytes(if (msg_len == 0) 1 else msg_len) orelse {
            wsQueuePush(conn, 0, null, 0, abi.ERR_OOM);
            return;
        };
        if (msg_len > 0 and msg_data != null) _ = c.memcpy(copy, msg_data.?, msg_len);
        wsQueuePush(conn, msg_opcode, copy, msg_len, 0);
    }
}
fn wsReaderThread(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    wsReaderLoop(@ptrCast(@alignCast(arg.?)));
    return null;
}
fn wsReaderThreadWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    wsReaderLoop(@ptrCast(@alignCast(arg.?)));
    return 0;
}
fn wsStartReader(conn: *WsConn) void {
    wsRetain(conn);
    var spawned = false;
    if (comptime builtin.os.tag == .windows) {
        if (CreateThread(null, 0, wsReaderThreadWin, conn, 0, null)) |handle| {
            _ = CloseHandle(handle);
            spawned = true;
        }
    } else {
        var thread: usize = 0;
        if (pthread_create(&thread, null, wsReaderThread, conn) == 0) {
            _ = pthread_detach(thread);
            spawned = true;
        }
    }
    if (spawned) {
        @atomicStore(bool, &conn.reader_started, true, .release);
    } else {
        wsRelease(conn);
    }
}
fn wsHeaderCount(headers: [*:0]const u8, name: [*:0]const u8) usize {
    const name_len = c.strlen(name);
    var count: usize = 0;
    var pos: usize = 0;
    while (headers[pos] != 0) {
        var line_end = pos;
        while (headers[line_end] != 0 and headers[line_end] != '\n') : (line_end += 1) {}
        if (line_end > pos + name_len and headers[pos + name_len] == ':' and c.strncasecmp(headers + pos, name, name_len) == 0) count += 1;
        if (headers[line_end] == 0) break;
        pos = line_end + 1;
    }
    return count;
}
fn wsConnectOnce(url: ?[*:0]const u8, subprotocol: ?[*:0]const u8, timeout_ms: c_int, out_conn: ?*?*WsConn, err: ?[*]u8, errcap: usize, redirect_out: ?*?[*:0]u8) c_int {
    const u = url orelse return abi.ERR_INVALID;
    const oc = out_conn orelse return abi.ERR_INVALID;
    oc.* = null;
    var secure = false;
    var host: [512]u8 = undefined;
    var path: [4096]u8 = undefined;
    var port: c_int = 0;
    if (!wsParseUrl(u, &secure, &host, host.len, &port, &path, path.len)) {
        abi.setErr(err, errcap, "invalid websocket url");
        return abi.ERR_INVALID;
    }
    const fd = wsConnectTcp(@ptrCast(&host), port, timeout_ms);
    if (fd == ws_invalid_sock) {
        abi.setErr(err, errcap, "websocket connection failed");
        return abi.ERR_NETWORK;
    }
    if (@atomicRmw(i32, &ws_conn_count, .Add, 1, .acq_rel) >= 64) {
        _ = @atomicRmw(i32, &ws_conn_count, .Sub, 1, .acq_rel);
        wsCloseSock(fd);
        abi.setErr(err, errcap, "too many websocket connections");
        return abi.ERR_OOM;
    }
    const conn = abi.create(WsConn) orelse {
        _ = @atomicRmw(i32, &ws_conn_count, .Sub, 1, .acq_rel);
        wsCloseSock(fd);
        return abi.ERR_OOM;
    };
    conn.* = .{};
    conn.fd = fd;
    var connect_ok = false;
    defer if (!connect_ok) wsRelease(conn);
    if (secure) {
        var opts = WsTlsOptions{ .hostname = @ptrCast(&host), .alpn = null, .ca_der = null, .ca_der_len = 0, .ca_pem = null, .ca_pem_len = 0, .now_unix = 0, .timeout_ms = timeout_ms, .flags = 0 };
        const fd_int: c_int = if (comptime builtin.os.tag == .windows) @intCast(fd) else fd;
        var tls: ?*WsTlsConn = null;
        const trc = if_tls_connect_fd(fd_int, &opts, &tls, err, errcap);
        if (trc != abi.OK or tls == null) return if (trc != abi.OK) trc else abi.ERR_NETWORK;
        conn.tls = tls;
    }
    var nonce: [16]u8 = undefined;
    if (if_random_bytes(&nonce, nonce.len) != abi.OK) {
        abi.setErr(err, errcap, "random source unavailable");
        return abi.ERR_IO;
    }
    var key: [64]u8 = undefined;
    var key_len: usize = 0;
    if (if_ws_make_key(&nonce, &key, key.len - 1, &key_len) != abi.OK) return abi.ERR_PARSE;
    key[key_len] = 0;
    var offer: [128]u8 = undefined;
    var offer_len: usize = 0;
    _ = if_ws_pmd_offer(&offer, offer.len - 1, &offer_len);
    offer[offer_len] = 0;
    var host_header: [640]u8 = undefined;
    const default_port: c_int = if (secure) 443 else 80;
    const host_is_v6 = indexOf(abi.sliceZ(@as([*:0]const u8, @ptrCast(&host))), ":") != null;
    if (host_is_v6 and port == default_port) {
        _ = c.snprintf(&host_header, host_header.len, "[%s]", @as([*:0]const u8, @ptrCast(&host)));
    } else if (host_is_v6) {
        _ = c.snprintf(&host_header, host_header.len, "[%s]:%d", @as([*:0]const u8, @ptrCast(&host)), port);
    } else if (port == default_port) {
        _ = c.snprintf(&host_header, host_header.len, "%s", @as([*:0]const u8, @ptrCast(&host)));
    } else {
        _ = c.snprintf(&host_header, host_header.len, "%s:%d", @as([*:0]const u8, @ptrCast(&host)), port);
    }
    var request: [8192]u8 = undefined;
    var request_len: usize = 0;
    const hrc = if_ws_handshake_request_ex(@ptrCast(&host_header), @ptrCast(&path), @ptrCast(&key), subprotocol, @ptrCast(&offer), &request, request.len, &request_len);
    if (hrc != abi.OK) return hrc;
    if (!wsConnWrite(conn, &request, request_len)) {
        abi.setErr(err, errcap, "websocket handshake write failed");
        return abi.ERR_NETWORK;
    }
    const hs_deadline = wsNowMonoMs() + (if (timeout_ms > 0) @as(i64, timeout_ms) else 15000);
    var header_end: ?usize = null;
    var scan_pos: usize = 0;
    while (header_end == null) {
        const hs_left = hs_deadline - wsNowMonoMs();
        if (hs_left <= 0) {
            abi.setErr(err, errcap, "websocket handshake timed out");
            return abi.ERR_NETWORK;
        }
        wsSetRecvTimeout(conn.fd, hs_left);
        if (conn.buf_len > 65536) {
            abi.setErr(err, errcap, "websocket handshake too large");
            return abi.ERR_PARSE;
        }
        if (conn.buf_len >= 4) {
            var i: usize = scan_pos;
            while (i + 4 <= conn.buf_len) : (i += 1) {
                const b = conn.buf.? + conn.buf_pos;
                if (b[i] == '\r' and b[i + 1] == '\n' and b[i + 2] == '\r' and b[i + 3] == '\n') {
                    header_end = i + 4;
                    break;
                }
            }
        }
        if (header_end == null) scan_pos = if (conn.buf_len >= 3) conn.buf_len - 3 else 0;
        if (header_end == null and !wsConnFillDeadline(conn, hs_deadline)) {
            abi.setErr(err, errcap, "websocket handshake read failed");
            return abi.ERR_NETWORK;
        }
    }
    const hend = header_end.?;
    var headers: [65537]u8 = undefined;
    if (hend >= headers.len) return abi.ERR_PARSE;
    _ = c.memcpy(&headers, conn.buf.? + conn.buf_pos, hend);
    headers[hend] = 0;
    for (headers[0..hend]) |ch| {
        if ((ch < 0x20 and ch != '\r' and ch != '\n' and ch != '\t') or ch == 0x7f) {
            abi.setErr(err, errcap, "websocket handshake has control characters");
            return abi.ERR_PARSE;
        }
    }
    if (wsHeaderCount(@ptrCast(&headers), "Sec-WebSocket-Accept") > 1 or wsHeaderCount(@ptrCast(&headers), "Sec-WebSocket-Protocol") > 1) {
        abi.setErr(err, errcap, "websocket handshake has duplicate headers");
        return abi.ERR_PARSE;
    }
    const status_ok = (c.strncmp(@ptrCast(&headers), "HTTP/1.1 101", 12) == 0 or c.strncmp(@ptrCast(&headers), "HTTP/1.0 101", 12) == 0) and hend > 12 and (headers[12] == ' ' or headers[12] == '\r');
    if (!status_ok) {
        var status_code: c_int = 0;
        if (hend > 12) {
            var di: usize = 9;
            var digits: usize = 0;
            while (di < hend and headers[di] >= '0' and headers[di] <= '9') : (di += 1) {
                digits += 1;
                if (digits <= 3) status_code = status_code * 10 + (headers[di] - '0');
            }
            if (digits != 3) status_code = 0;
        }
        if (redirect_out) |rout| {
            if (status_code == 301 or status_code == 302 or status_code == 303 or status_code == 307 or status_code == 308) {
                var loc: [8192]u8 = undefined;
                var loc_len: usize = 0;
                if (if_ws_extract_header(@ptrCast(&headers), "Location", &loc, loc.len - 1, &loc_len) == abi.OK and loc_len > 0) {
                    loc[loc_len] = 0;
                    rout.* = abi.dupeZ(@ptrCast(&loc));
                    if (rout.* != null) return 1;
                }
            }
        }
        abi.setErr(err, errcap, "websocket upgrade rejected");
        return abi.ERR_NETWORK;
    }
    var accept: [256]u8 = undefined;
    var accept_len: usize = 0;
    if (if_ws_extract_header(@ptrCast(&headers), "Sec-WebSocket-Accept", &accept, accept.len - 1, &accept_len) != abi.OK) {
        abi.setErr(err, errcap, "websocket accept missing");
        return abi.ERR_PARSE;
    }
    accept[accept_len] = 0;
    var upgrade_buf: [256]u8 = undefined;
    var upgrade_len: usize = 0;
    if (if_ws_extract_header(@ptrCast(&headers), "Upgrade", &upgrade_buf, upgrade_buf.len - 1, &upgrade_len) != abi.OK) {
        abi.setErr(err, errcap, "websocket upgrade header missing");
        return abi.ERR_PARSE;
    }
    upgrade_buf[upgrade_len] = 0;
    var upgrade_ok = false;
    var up_start: usize = 0;
    while (up_start <= upgrade_len) {
        var up_end = up_start;
        while (up_end < upgrade_len and upgrade_buf[up_end] != ',') up_end += 1;
        var up_token = upgrade_buf[up_start..up_end];
        while (up_token.len > 0 and (up_token[0] == ' ' or up_token[0] == '\t')) up_token = up_token[1..];
        while (up_token.len > 0 and (up_token[up_token.len - 1] == ' ' or up_token[up_token.len - 1] == '\t')) up_token = up_token[0 .. up_token.len - 1];
        if (ciEqSliceWs(up_token, "websocket")) upgrade_ok = true;
        if (up_end >= upgrade_len) break;
        up_start = up_end + 1;
    }
    if (!upgrade_ok) {
        abi.setErr(err, errcap, "websocket upgrade header mismatch");
        return abi.ERR_PARSE;
    }
    var connection_buf: [512]u8 = undefined;
    var connection_len: usize = 0;
    if (if_ws_extract_header(@ptrCast(&headers), "Connection", &connection_buf, connection_buf.len - 1, &connection_len) != abi.OK) {
        abi.setErr(err, errcap, "websocket connection header missing");
        return abi.ERR_PARSE;
    }
    connection_buf[connection_len] = 0;
    var connection_ok = false;
    var tok_start: usize = 0;
    while (tok_start <= connection_len) {
        var tok_end = tok_start;
        while (tok_end < connection_len and connection_buf[tok_end] != ',') tok_end += 1;
        var token = connection_buf[tok_start..tok_end];
        while (token.len > 0 and (token[0] == ' ' or token[0] == '\t')) token = token[1..];
        while (token.len > 0 and (token[token.len - 1] == ' ' or token[token.len - 1] == '\t')) token = token[0 .. token.len - 1];
        if (ciEqSliceWs(token, "upgrade")) connection_ok = true;
        if (tok_end >= connection_len) break;
        tok_start = tok_end + 1;
    }
    if (!connection_ok) {
        abi.setErr(err, errcap, "websocket connection header mismatch");
        return abi.ERR_PARSE;
    }
    if (if_ws_verify_accept(@ptrCast(&key), @ptrCast(&accept)) != abi.OK) {
        abi.setErr(err, errcap, "websocket accept mismatch");
        return abi.ERR_PARSE;
    }
    var proto_len: usize = 0;
    if (if_ws_extract_header(@ptrCast(&headers), "Sec-WebSocket-Protocol", &conn.protocol, conn.protocol.len - 1, &proto_len) == abi.OK) {
        if (proto_len == 0) {
            abi.setErr(err, errcap, "websocket subprotocol is empty");
            return abi.ERR_PARSE;
        }
        conn.protocol[proto_len] = 0;
        const offered: []const u8 = if (subprotocol) |sp| abi.sliceZ(sp) else "";
        var offered_ok = false;
        var ostart: usize = 0;
        while (ostart <= offered.len) {
            var oend = ostart;
            while (oend < offered.len and offered[oend] != ',') oend += 1;
            var token = offered[ostart..oend];
            while (token.len > 0 and (token[0] == ' ' or token[0] == '\t')) token = token[1..];
            while (token.len > 0 and (token[token.len - 1] == ' ' or token[token.len - 1] == '\t')) token = token[0 .. token.len - 1];
            if (token.len == proto_len and c.memcmp(token.ptr, &conn.protocol, proto_len) == 0) offered_ok = true;
            if (oend >= offered.len) break;
            ostart = oend + 1;
        }
        if (!offered_ok) {
            abi.setErr(err, errcap, "websocket subprotocol was not offered");
            return abi.ERR_PARSE;
        }
    }
    var ext_len: usize = 0;
    if (if_ws_extract_header(@ptrCast(&headers), "Sec-WebSocket-Extensions", &conn.extensions, conn.extensions.len - 1, &ext_len) == abi.OK) {
        conn.extensions[ext_len] = 0;
        var ext_pos: usize = 0;
        while (ext_pos <= ext_len) {
            var ext_end = ext_pos;
            while (ext_end < ext_len and conn.extensions[ext_end] != ',') ext_end += 1;
            var seg = conn.extensions[ext_pos..ext_end];
            var semi: usize = 0;
            while (semi < seg.len and seg[semi] != ';') semi += 1;
            seg = seg[0..semi];
            while (seg.len > 0 and (seg[0] == ' ' or seg[0] == '\t')) seg = seg[1..];
            while (seg.len > 0 and (seg[seg.len - 1] == ' ' or seg[seg.len - 1] == '\t')) seg = seg[0 .. seg.len - 1];
            if (!ciEqSliceWs(seg, "permessage-deflate")) {
                abi.setErr(err, errcap, "websocket extension was not offered");
                return abi.ERR_PARSE;
            }
            if (ext_end >= ext_len) break;
            ext_pos = ext_end + 1;
        }
        var params: WsPmdParams = undefined;
        if (if_ws_pmd_parse(@ptrCast(&conn.extensions), &params) != abi.OK or !params.enabled) {
            abi.setErr(err, errcap, "websocket extension was not offered");
            return abi.ERR_PARSE;
        }
        conn.pmd = if_ws_pmd_new(&params, true, 16777216) orelse return abi.ERR_OOM;
    }
    conn.assembler = if_ws_assembler_new(16777216) orelse return abi.ERR_OOM;
    if (conn.pmd != null) {
        var params: WsPmdParams = undefined;
        if (if_ws_pmd_parse(@ptrCast(&conn.extensions), &params) != abi.OK) return abi.ERR_PARSE;
        if (if_ws_assembler_set_pmd(conn.assembler, &params, true) != abi.OK) return abi.ERR_PARSE;
    }
    wsConnConsume(conn, hend);
    wsSetRecvTimeout(conn.fd, 0);
    wsStartReader(conn);
    connect_ok = true;
    oc.* = conn;
    return abi.OK;
}

fn wsResolveRedirect(base: [*:0]const u8, location: [*:0]const u8, out: [*]u8, cap: usize) bool {
    const loc = abi.sliceZ(location);
    if (loc.len == 0 or loc.len + 16 >= cap) return false;
    for (loc) |ch| {
        if (ch <= 0x20 or ch == 0x7f) return false;
    }
    const base_text = abi.sliceZ(base);
    const base_secure = startsCi(base_text, "wss://");
    var scheme: []const u8 = if (base_secure) "wss" else "ws";
    var rest: []const u8 = loc;
    if (startsCi(loc, "ws://")) {
        scheme = "ws";
        rest = loc[5..];
    } else if (startsCi(loc, "wss://")) {
        scheme = "wss";
        rest = loc[6..];
    } else if (startsCi(loc, "http://")) {
        scheme = "ws";
        rest = loc[7..];
    } else if (startsCi(loc, "https://")) {
        scheme = "wss";
        rest = loc[8..];
    } else if (loc.len >= 2 and loc[0] == '/' and loc[1] == '/') {
        rest = loc[2..];
    } else {
        const auth_start = indexOf(base_text, "://") orelse return false;
        const after_scheme = base_text[auth_start + 3 ..];
        var auth_end: usize = 0;
        while (auth_end < after_scheme.len and after_scheme[auth_end] != '/' and after_scheme[auth_end] != '?' and after_scheme[auth_end] != '#') auth_end += 1;
        const authority = after_scheme[0..auth_end];
        var path_part: []const u8 = "/";
        if (loc[0] == '/') {
            path_part = loc;
        } else if (loc[0] == '?') {
            var base_path = after_scheme[auth_end..];
            var cut: usize = 0;
            while (cut < base_path.len and base_path[cut] != '?' and base_path[cut] != '#') cut += 1;
            base_path = base_path[0..cut];
            if (base_path.len == 0) base_path = "/";
            const written = c.snprintf(out, cap, "%.*s://%.*s%.*s%.*s", @as(c_int, @intCast(scheme.len)), scheme.ptr, @as(c_int, @intCast(authority.len)), authority.ptr, @as(c_int, @intCast(base_path.len)), base_path.ptr, @as(c_int, @intCast(loc.len)), loc.ptr);
            return written > 0 and @as(usize, @intCast(written)) < cap;
        } else {
            var base_path = after_scheme[auth_end..];
            var cut: usize = 0;
            while (cut < base_path.len and base_path[cut] != '?' and base_path[cut] != '#') cut += 1;
            base_path = base_path[0..cut];
            var last_slash: ?usize = null;
            for (0..base_path.len) |i| {
                if (base_path[i] == '/') last_slash = i;
            }
            const dir = if (last_slash) |ls| base_path[0 .. ls + 1] else "/";
            const written = c.snprintf(out, cap, "%.*s://%.*s%.*s%.*s", @as(c_int, @intCast(scheme.len)), scheme.ptr, @as(c_int, @intCast(authority.len)), authority.ptr, @as(c_int, @intCast(dir.len)), dir.ptr, @as(c_int, @intCast(loc.len)), loc.ptr);
            return written > 0 and @as(usize, @intCast(written)) < cap;
        }
        const written = c.snprintf(out, cap, "%.*s://%.*s%.*s", @as(c_int, @intCast(scheme.len)), scheme.ptr, @as(c_int, @intCast(authority.len)), authority.ptr, @as(c_int, @intCast(path_part.len)), path_part.ptr);
        return written > 0 and @as(usize, @intCast(written)) < cap;
    }
    if (base_secure and ciEqSliceWs(scheme, "ws")) return false;
    const written = c.snprintf(out, cap, "%.*s://%.*s", @as(c_int, @intCast(scheme.len)), scheme.ptr, @as(c_int, @intCast(rest.len)), rest.ptr);
    return written > 0 and @as(usize, @intCast(written)) < cap;
}
fn ciEqSliceWs(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (0..a.len) |i| {
        var x = a[i];
        var y = b[i];
        if (x >= 'A' and x <= 'Z') x += 32;
        if (y >= 'A' and y <= 'Z') y += 32;
        if (x != y) return false;
    }
    return true;
}
export fn if_ws_connect(url: ?[*:0]const u8, subprotocol: ?[*:0]const u8, timeout_ms: c_int, out_conn: ?*?*WsConn, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const start_url = url orelse return abi.ERR_INVALID;
    var current: [8192]u8 = undefined;
    if (c.strlen(start_url) >= current.len) return abi.ERR_INVALID;
    _ = c.memcpy(&current, start_url, c.strlen(start_url) + 1);
    var followed: usize = 0;
    const total_deadline = wsNowMonoMs() + (if (timeout_ms > 0) @as(i64, timeout_ms) else 15000);
    while (true) {
        const left_ms = total_deadline - wsNowMonoMs();
        if (left_ms <= 0) {
            abi.setErr(err, errcap, "websocket connection timed out");
            return abi.ERR_NETWORK;
        }
        var redirect: ?[*:0]u8 = null;
        const rc = wsConnectOnce(@ptrCast(&current), subprotocol, @intCast(@min(left_ms, 3600000)), out_conn, err, errcap, &redirect);
        if (rc != 1) {
            c.free(redirect);
            return rc;
        }
        const location = redirect orelse return abi.ERR_NETWORK;
        defer c.free(location);
        followed += 1;
        if (followed > 5) {
            abi.setErr(err, errcap, "too many websocket redirects");
            return abi.ERR_NETWORK;
        }
        var next: [8192]u8 = undefined;
        if (!wsResolveRedirect(@ptrCast(&current), location, &next, next.len)) {
            abi.setErr(err, errcap, "invalid websocket redirect");
            return abi.ERR_NETWORK;
        }
        _ = c.memcpy(&current, &next, c.strlen(@ptrCast(&next)) + 1);
    }
}
export fn if_ws_destroy(conn_in: ?*WsConn) callconv(.c) void {
    const conn = conn_in orelse return;
    @atomicStore(bool, &conn.destroy_requested, true, .release);
    wsSetClosed(conn);
    if (conn.fd != ws_invalid_sock) _ = shutdown(conn.fd, 2);
    wsRelease(conn);
}
export fn if_ws_selected_protocol(conn: ?*const WsConn) callconv(.c) [*:0]const u8 {
    const cn = conn orelse return "";
    return @ptrCast(&cn.protocol);
}
export fn if_ws_extensions(conn: ?*const WsConn) callconv(.c) [*:0]const u8 {
    const cn = conn orelse return "";
    return @ptrCast(&cn.extensions);
}
export fn if_ws_send(conn_in: ?*WsConn, opcode: u8, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    wsRetain(conn);
    defer wsRelease(conn);
    return wsSendInternal(conn, opcode, data, len, false);
}
fn wsSendInternal(conn: *WsConn, opcode: u8, data: ?[*]const u8, len: usize, allow_closed: bool) c_int {
    if (!allow_closed and wsIsClosed(conn)) return abi.ERR_IO;
    if (len > 67108864 or (len > 0 and data == null)) return abi.ERR_INVALID;
    var payload: ?[*]const u8 = data;
    var payload_len = len;
    var compressed: ?[*]u8 = null;
    var compressed_len: usize = 0;
    var rsv: u8 = 0;
    if (conn.pmd != null and (opcode == 1 or opcode == 2) and len > 0) {
        wsSpinLock(&conn.pmd_lock);
        const crc = if_ws_pmd_compress(conn.pmd, data, len, &compressed, &compressed_len);
        wsSpinUnlock(&conn.pmd_lock);
        if (crc == abi.OK and compressed != null) {
            payload = compressed;
            payload_len = compressed_len;
            rsv = 4;
        }
    }
    defer c.free(compressed);
    wsSpinLock(&conn.write_lock);
    defer wsSpinUnlock(&conn.write_lock);
    const fragmenting = (opcode == 1 or opcode == 2) and payload_len > 65536;
    var offset: usize = 0;
    var first_fragment = true;
    while (true) {
        const chunk_len: usize = if (fragmenting) @min(payload_len - offset, 65536) else payload_len;
        const fin = !fragmenting or offset + chunk_len >= payload_len;
        const frame_opcode: u8 = if (first_fragment) opcode else 0;
        const frame_rsv: u8 = if (first_fragment) rsv else 0;
        var mask: [4]u8 = undefined;
        if (if_random_bytes(&mask, mask.len) != abi.OK) return abi.ERR_IO;
        const cap = chunk_len + 14;
        const frame = abi.allocBytes(cap) orelse return abi.ERR_OOM;
        var frame_len: usize = 0;
        const chunk_ptr: ?[*]const u8 = if (payload) |pp| pp + offset else null;
        const rc = if_ws_frame_encode_rsv(frame_opcode, fin, frame_rsv, chunk_ptr, chunk_len, &mask, frame, cap, &frame_len);
        if (rc != abi.OK) {
            c.free(@ptrCast(frame));
            return rc;
        }
        const wrote = wsWriteLocked(conn, frame, frame_len);
        c.free(@ptrCast(frame));
        if (!wrote) return abi.ERR_NETWORK;
        offset += chunk_len;
        first_fragment = false;
        if (fin) break;
    }
    return abi.OK;
}
export fn if_ws_recv(conn_in: ?*WsConn, out_opcode: ?*u8, out_data: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    od.* = null;
    ol.* = 0;
    wsRetain(conn);
    defer wsRelease(conn);
    if (@atomicLoad(bool, &conn.reader_started, .acquire)) {
        while (true) {
            wsSpinLock(&conn.queue_lock);
            const msg = conn.queue_head;
            if (msg) |m| {
                conn.queue_head = m.next;
                if (conn.queue_head == null) conn.queue_tail = null;
                conn.queue_count -= 1;
                conn.queue_bytes -= m.len;
                wsQueueTotalSub(m.len);
            }
            wsSpinUnlock(&conn.queue_lock);
            if (msg) |m| {
                const mrc = m.rc;
                const mop = m.opcode;
                const mdata = m.data;
                const mlen = m.len;
                c.free(m);
                if (mrc != 0) {
                    c.free(mdata);
                    return mrc;
                }
                if (out_opcode) |pp| pp.* = mop;
                od.* = mdata;
                ol.* = mlen;
                return abi.OK;
            }
            if (@atomicLoad(bool, &conn.queue_broken, .acquire)) return abi.ERR_OOM;
            if (@atomicLoad(bool, &conn.destroy_requested, .acquire)) return abi.ERR_IO;
            var ts: c.Timespec = .{ .sec = 0, .nsec = 2000000 };
            _ = nanosleep(&ts, null);
        }
    }
    while (true) {
        var frame: WsFrame = undefined;
        var prc: c_int = 1;
        if (conn.buf_len > 0) {
            prc = if_ws_frame_parse_ex(conn.buf.? + conn.buf_pos, conn.buf_len, &frame, conn.pmd != null);
        }
        if (prc == 1) {
            if (!wsConnFill(conn)) return abi.ERR_NETWORK;
            continue;
        }
        if (prc != abi.OK) return prc;
        if (frame.masked) return abi.ERR_PARSE;
        if (frame.payload_len > 16777216) return abi.ERR_PARSE;
        const plen: usize = @intCast(frame.payload_len);
        if (conn.buf_len < frame.header_len + plen) {
            if (!wsConnFill(conn)) return abi.ERR_NETWORK;
            continue;
        }
        const payload_buf = abi.allocBytes(if (plen == 0) 1 else plen) orelse return abi.ERR_OOM;
        var payload_len: usize = 0;
        var consumed: usize = 0;
        const frc = if_ws_frame_payload(conn.buf.? + conn.buf_pos, conn.buf_len, &frame, payload_buf, plen, &payload_len, &consumed);
        if (frc != abi.OK) {
            c.free(@ptrCast(payload_buf));
            return frc;
        }
        wsConnConsume(conn, consumed);
        if (frame.opcode == 9) {
            _ = if_ws_send(conn, 10, payload_buf, payload_len);
            c.free(@ptrCast(payload_buf));
            continue;
        }
        if (frame.opcode == 10) {
            c.free(@ptrCast(payload_buf));
            continue;
        }
        if (frame.opcode == 8) {
            var close_code: u16 = 0;
            if (if_ws_close_parse(payload_buf, payload_len, &close_code, null, 0, null) != abi.OK) {
                c.free(@ptrCast(payload_buf));
                return abi.ERR_PARSE;
            }
            wsSetClosed(conn);
            if (out_opcode) |p| p.* = 8;
            od.* = payload_buf;
            ol.* = payload_len;
            return abi.OK;
        }
        var msg_opcode: u8 = 0;
        var msg_data: ?[*]const u8 = null;
        var msg_len: usize = 0;
        const arc = if_ws_assembler_feed(conn.assembler, &frame, payload_buf, payload_len, &msg_opcode, &msg_data, &msg_len);
        c.free(@ptrCast(payload_buf));
        if (arc == 0) continue;
        if (arc != 1 and arc != 2) return arc;
        const copy = abi.allocBytes(if (msg_len == 0) 1 else msg_len) orelse return abi.ERR_OOM;
        if (msg_len > 0 and msg_data != null) _ = c.memcpy(copy, msg_data.?, msg_len);
        if (out_opcode) |p| p.* = msg_opcode;
        od.* = copy;
        ol.* = msg_len;
        return abi.OK;
    }
}
export fn if_ws_try_recv(conn_in: ?*WsConn, out_opcode: ?*u8, out_data: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    od.* = null;
    ol.* = 0;
    wsRetain(conn);
    defer wsRelease(conn);
    if (!@atomicLoad(bool, &conn.reader_started, .acquire)) return abi.ERR_UNSUPPORTED;
    wsSpinLock(&conn.queue_lock);
    const msg = conn.queue_head;
    if (msg) |m| {
        conn.queue_head = m.next;
        if (conn.queue_head == null) conn.queue_tail = null;
        conn.queue_count -= 1;
        conn.queue_bytes -= m.len;
        wsQueueTotalSub(m.len);
    }
    wsSpinUnlock(&conn.queue_lock);
    const m = msg orelse {
        if (@atomicLoad(bool, &conn.queue_broken, .acquire)) return abi.ERR_OOM;
        if (@atomicLoad(bool, &conn.destroy_requested, .acquire)) return abi.ERR_IO;
        return 1;
    };
    const mrc = m.rc;
    const mop = m.opcode;
    const mdata = m.data;
    const mlen = m.len;
    c.free(m);
    if (mrc != 0) {
        c.free(mdata);
        return mrc;
    }
    if (out_opcode) |pp| pp.* = mop;
    od.* = mdata;
    ol.* = mlen;
    return abi.OK;
}
export fn if_ws_close(conn_in: ?*WsConn, code: u16, reason: ?[*:0]const u8) callconv(.c) c_int {
    const conn = conn_in orelse return abi.ERR_INVALID;
    wsRetain(conn);
    defer wsRelease(conn);
    if (wsIsClosed(conn)) return abi.OK;
    var payload: [256]u8 = undefined;
    var payload_len: usize = 0;
    const rc = if_ws_close_encode(code, reason, &payload, payload.len, &payload_len);
    if (rc != abi.OK) return rc;
    const src = wsSendInternal(conn, 8, &payload, payload_len, false);
    wsSetClosed(conn);
    return src;
}
