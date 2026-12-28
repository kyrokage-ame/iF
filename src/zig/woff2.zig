const abi = @import("abi.zig");
const c = abi.c;
extern fn if_brotli_decompress_limited(data: ?[*]const u8, len: usize, limit: usize, out_ptr: ?*?[*]u8, out_len: ?*usize) c_int;

const known_tags = [_]*const [4]u8{
    "cmap", "head", "hhea", "hmtx", "maxp", "name", "OS/2", "post", "cvt ", "fpgm",
    "glyf", "loca", "prep", "CFF ", "VORG", "EBDT", "EBLC", "gasp", "hdmx", "kern",
    "LTSH", "PCLT", "VDMX", "vhea", "vmtx", "BASE", "GDEF", "GPOS", "GSUB", "EBSC",
    "JSTF", "MATH", "CBDT", "CBLC", "COLR", "CPAL", "SVG ", "sbix", "acnt", "avar",
    "bdat", "bloc", "bsln", "cvar", "fdsc", "feat", "fmtx", "fvar", "gvar", "hsty",
    "just", "lcar", "mort", "morx", "opbd", "prop", "trak", "Zapf", "Silf", "Glat",
    "Gloc", "Feat", "Sill",
};

const Buf = struct {
    ptr: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    fn deinit(self: *Buf) void {
        c.free(@ptrCast(self.ptr));
        self.ptr = null;
        self.len = 0;
        self.cap = 0;
    }
    fn reserve(self: *Buf, extra: usize) bool {
        if (extra > 512 * 1024 * 1024 or self.len > 512 * 1024 * 1024 - extra) return false;
        if (self.len + extra <= self.cap) return true;
        const need = self.len + extra;
        var ncap = need;
        if (self.cap > 0 and need <= self.cap * 4) {
            ncap = self.cap + self.cap / 2;
            if (ncap < need) ncap = need;
            if (ncap > 512 * 1024 * 1024) ncap = need;
        } else if (self.cap == 0 and need < 256) {
            ncap = 256;
        }
        const raw = c.realloc(@ptrCast(self.ptr), ncap) orelse return false;
        self.ptr = @ptrCast(@alignCast(raw));
        self.cap = ncap;
        return true;
    }
    fn reserveExact(self: *Buf, extra: usize) bool {
        if (extra > 512 * 1024 * 1024 or self.len > 512 * 1024 * 1024 - extra) return false;
        if (self.len + extra <= self.cap) return true;
        const need = self.len + extra;
        const raw = c.realloc(@ptrCast(self.ptr), need) orelse return false;
        self.ptr = @ptrCast(@alignCast(raw));
        self.cap = need;
        return true;
    }
    fn reserveBounded(self: *Buf, extra: usize, total_limit: usize) bool {
        if (extra > 512 * 1024 * 1024 or self.len > 512 * 1024 * 1024 - extra) return false;
        if (self.len + extra <= self.cap) return true;
        const want = self.len + extra;
        var ncap = want + want / 2;
        if (ncap > total_limit) ncap = @max(want, total_limit);
        if (ncap > 512 * 1024 * 1024) ncap = want;
        const raw = c.realloc(@ptrCast(self.ptr), ncap) orelse return false;
        self.ptr = @ptrCast(@alignCast(raw));
        self.cap = ncap;
        return true;
    }
    fn append(self: *Buf, data: [*]const u8, n: usize) bool {
        if (!self.reserve(n)) return false;
        if (n > 0) _ = c.memcpy(self.ptr.? + self.len, data, n);
        self.len += n;
        return true;
    }
    fn byte(self: *Buf, v: u8) bool {
        if (self.len < self.cap) {
            self.ptr.?[self.len] = v;
            self.len += 1;
            return true;
        }
        return self.append(@ptrCast(&v), 1);
    }
    fn u16be(self: *Buf, v: u32) bool {
        const b = [2]u8{ @intCast((v >> 8) & 0xFF), @intCast(v & 0xFF) };
        return self.append(&b, 2);
    }
    fn i16be(self: *Buf, v: i32) bool {
        return self.u16be(@as(u16, @bitCast(@as(i16, @intCast(v)))));
    }
    fn u32be(self: *Buf, v: u32) bool {
        const b = [4]u8{ @intCast((v >> 24) & 0xFF), @intCast((v >> 16) & 0xFF), @intCast((v >> 8) & 0xFF), @intCast(v & 0xFF) };
        return self.append(&b, 4);
    }
    fn pad4(self: *Buf) bool {
        const pad = (4 - self.len % 4) % 4;
        if (pad == 0) return true;
        return self.append(&[_]u8{ 0, 0, 0 }, pad);
    }
};

fn be16(data: [*]const u8, off: usize) u32 {
    return (@as(u32, data[off]) << 8) | data[off + 1];
}
fn be32(data: [*]const u8, off: usize) u32 {
    return (@as(u32, data[off]) << 24) | (@as(u32, data[off + 1]) << 16) | (@as(u32, data[off + 2]) << 8) | data[off + 3];
}
fn put16(data: [*]u8, off: usize, v: u32) void {
    data[off] = @intCast((v >> 8) & 0xFF);
    data[off + 1] = @intCast(v & 0xFF);
}
fn put32(data: [*]u8, off: usize, v: u32) void {
    data[off] = @intCast((v >> 24) & 0xFF);
    data[off + 1] = @intCast((v >> 16) & 0xFF);
    data[off + 2] = @intCast((v >> 8) & 0xFF);
    data[off + 3] = @intCast(v & 0xFF);
}
fn tagEq(tag: *const [4]u8, s: *const [4]u8) bool {
    return tag[0] == s[0] and tag[1] == s[1] and tag[2] == s[2] and tag[3] == s[3];
}
fn tableChecksum(data: [*]const u8, len: usize) u32 {
    var sum: u32 = 0;
    var i: usize = 0;
    while (i + 4 <= len) : (i += 4) sum +%= be32(data, i);
    if (i < len) {
        var last: u32 = 0;
        var j: usize = 0;
        while (i + j < len) : (j += 1) last |= @as(u32, data[i + j]) << @intCast(24 - 8 * j);
        sum +%= last;
    }
    return sum;
}

const Reader = struct {
    data: [*]const u8,
    len: usize,
    pos: usize = 0,
    fn remaining(self: *const Reader) usize {
        return self.len - self.pos;
    }
    fn u8v(self: *Reader) ?u32 {
        if (self.pos >= self.len) return null;
        defer self.pos += 1;
        return self.data[self.pos];
    }
    fn u16v(self: *Reader) ?u32 {
        if (self.remaining() < 2) return null;
        defer self.pos += 2;
        return be16(self.data, self.pos);
    }
    fn i16v(self: *Reader) ?i32 {
        const v: i32 = @intCast(self.u16v() orelse return null);
        return if (v >= 32768) v - 65536 else v;
    }
    fn u32v(self: *Reader) ?u32 {
        if (self.remaining() < 4) return null;
        defer self.pos += 4;
        return be32(self.data, self.pos);
    }
    fn base128(self: *Reader) ?u32 {
        var accum: u32 = 0;
        var i: usize = 0;
        while (i < 5) : (i += 1) {
            const b = self.u8v() orelse return null;
            if (i == 0 and b == 0x80) return null;
            if (accum & 0xFE000000 != 0) return null;
            accum = (accum << 7) | (b & 0x7F);
            if (b & 0x80 == 0) return accum;
        }
        return null;
    }
    fn v255(self: *Reader) ?u32 {
        const code = self.u8v() orelse return null;
        if (code < 253) return code;
        if (code == 253) return self.u16v();
        const b = self.u8v() orelse return null;
        if (code == 255) return 253 + b;
        return 506 + b;
    }
};

const Entry = struct {
    tag: [4]u8,
    orig_len: usize,
    data_len: usize,
    version: u32,
    src_off: usize = 0,
    out: Buf = .{},
    done: bool = false,
    dropped: bool = false,
    plain_src: bool = false,
    emit: bool = true,
    checksum: u32 = 0,
    checksum_done: bool = false,
    glyf_format: i32 = -1,
};

fn triplet(idx: u32, data: [*]const u8, dx: *i32, dy: *i32) usize {
    if (idx < 10) {
        const mag: i32 = @intCast((idx >> 1) * 256 + data[0]);
        dx.* = 0;
        dy.* = if (idx & 1 == 1) mag else -mag;
        return 1;
    }
    if (idx < 20) {
        const k = idx - 10;
        const mag: i32 = @intCast((k >> 1) * 256 + data[0]);
        dx.* = if (k & 1 == 1) mag else -mag;
        dy.* = 0;
        return 1;
    }
    if (idx < 84) {
        const k = idx - 20;
        const delta_x: i32 = @intCast(1 + 16 * (k / 16));
        const sub = k % 16;
        const delta_y: i32 = @intCast(1 + 16 * (sub / 4));
        const mag_x = delta_x + @as(i32, data[0] >> 4);
        const mag_y = delta_y + @as(i32, data[0] & 0x0F);
        dx.* = if (sub % 4 == 1 or sub % 4 == 3) mag_x else -mag_x;
        dy.* = if (sub % 4 >= 2) mag_y else -mag_y;
        return 1;
    }
    if (idx < 120) {
        const k = idx - 84;
        const delta_x: i32 = @intCast(1 + 256 * (k / 12));
        const sub = k % 12;
        const delta_y: i32 = @intCast(1 + 256 * (sub / 4));
        const mag_x = delta_x + @as(i32, data[0]);
        const mag_y = delta_y + @as(i32, data[1]);
        dx.* = if (sub % 4 == 1 or sub % 4 == 3) mag_x else -mag_x;
        dy.* = if (sub % 4 >= 2) mag_y else -mag_y;
        return 2;
    }
    if (idx < 124) {
        const k = idx - 120;
        const mag_x: i32 = (@as(i32, data[0]) << 4) | (data[1] >> 4);
        const mag_y: i32 = (@as(i32, data[1] & 0x0F) << 8) | data[2];
        dx.* = if (k == 1 or k == 3) mag_x else -mag_x;
        dy.* = if (k >= 2) mag_y else -mag_y;
        return 3;
    }
    const k = idx - 124;
    const mag_x: i32 = @intCast(be16(data, 0));
    const mag_y: i32 = @intCast(be16(data, 2));
    dx.* = if (k == 1 or k == 3) mag_x else -mag_x;
    dy.* = if (k >= 2) mag_y else -mag_y;
    return 4;
}

fn reconstructGlyf(src: [*]const u8, src_len: usize, glyf_out: *Buf, loca_out: *Buf, index_format_out: *u32, glyf_hint: usize) bool {
    if (glyf_hint > 0 and !glyf_out.reserve(glyf_hint)) return false;
    if (src_len < 36) return false;
    if (be16(src, 0) != 0) return false;
    const option_flags = be16(src, 2);
    if (option_flags & ~@as(u32, 1) != 0) return false;
    const num_glyphs = be16(src, 4);
    var index_format = be16(src, 6);
    if (index_format > 1) return false;
    var sizes: [7]usize = undefined;
    var total: usize = 36;
    for (0..7) |i| {
        sizes[i] = be32(src, 8 + i * 4);
        if (sizes[i] > src_len or total > src_len - sizes[i]) return false;
        total += sizes[i];
    }
    const overlap_size: usize = if (option_flags & 1 != 0) 4 * ((num_glyphs + 31) / 32) else 0;
    if (total + overlap_size != src_len) return false;
    if (sizes[0] != @as(usize, num_glyphs) * 2) return false;
    const bbox_bitmap_size: usize = 4 * ((num_glyphs + 31) / 32);
    if (sizes[5] < bbox_bitmap_size) return false;
    var streams: [7]Reader = undefined;
    var off: usize = 36;
    for (0..7) |i| {
        streams[i] = .{ .data = src + off, .len = sizes[i] };
        off += sizes[i];
    }
    const overlap_bitmap: ?[*]const u8 = if (overlap_size > 0) src + off else null;
    const bbox_bitmap = streams[5].data;
    var bbox_reader = Reader{ .data = streams[5].data + bbox_bitmap_size, .len = sizes[5] - bbox_bitmap_size };
    if (!loca_out.reserve((num_glyphs + 1) * 4)) return false;
    var xy_buf: ?[*]i32 = null;
    defer c.free(@ptrCast(xy_buf));
    var xy_cap: usize = 0;
    var components = Buf{};
    defer components.deinit();
    var gid: u32 = 0;
    while (gid < num_glyphs) : (gid += 1) {
        if (glyf_out.len > 0xFFFFFFFF) return false;
        if (!loca_out.u32be(@intCast(glyf_out.len))) return false;
        const n_contours = streams[0].i16v() orelse return false;
        const has_bbox = (bbox_bitmap[gid / 8] >> @intCast(7 - (gid % 8))) & 1 != 0;
        if (n_contours == 0) {
            if (has_bbox) return false;
            continue;
        }
        if (n_contours < -1) return false;
        var bbox: [4]i32 = .{ 0, 0, 0, 0 };
        if (has_bbox) {
            for (0..4) |i| bbox[i] = bbox_reader.i16v() orelse return false;
        } else if (n_contours == -1) {
            return false;
        }
        if (n_contours > 0) {
            const nc: usize = @intCast(n_contours);
            if (nc > 8192) return false;
            var end_pts: [8192]u32 = undefined;
            var total_points: usize = 0;
            for (0..nc) |i| {
                const n = streams[1].v255() orelse return false;
                if (n == 0) return false;
                total_points += n;
                if (total_points > 65535) return false;
                end_pts[i] = @intCast(total_points - 1);
            }
            if (streams[2].remaining() < total_points) return false;
            const flags = streams[2].data + streams[2].pos;
            streams[2].pos += total_points;
            if (total_points > xy_cap) {
                c.free(@ptrCast(xy_buf));
                xy_buf = null;
                xy_cap = 0;
                const xy_raw = c.malloc(@max(total_points, 1) * 8) orelse return false;
                xy_buf = @ptrCast(@alignCast(xy_raw));
                xy_cap = total_points;
            }
            const xarr = xy_buf.?;
            const yarr = xy_buf.? + xy_cap;
            var x: i32 = 0;
            var y: i32 = 0;
            for (0..total_points) |i| {
                const flag = flags[i];
                var dx: i32 = 0;
                var dy: i32 = 0;
                const need: usize = if ((flag & 0x7F) < 84) 1 else if ((flag & 0x7F) < 120) 2 else if ((flag & 0x7F) < 124) 3 else 4;
                if (streams[3].remaining() < need) return false;
                const used = triplet(flag & 0x7F, streams[3].data + streams[3].pos, &dx, &dy);
                streams[3].pos += used;
                x += dx;
                y += dy;
                if (x < -32768 or x > 32767 or y < -32768 or y > 32767) return false;
                xarr[i] = x;
                yarr[i] = y;
                if (!has_bbox) {
                    if (i == 0) {
                        bbox = .{ x, y, x, y };
                    } else {
                        bbox[0] = @min(bbox[0], x);
                        bbox[1] = @min(bbox[1], y);
                        bbox[2] = @max(bbox[2], x);
                        bbox[3] = @max(bbox[3], y);
                    }
                }
            }
            const instr_len = streams[3].v255() orelse return false;
            if (streams[6].remaining() < instr_len) return false;
            if (!glyf_out.i16be(n_contours)) return false;
            for (0..4) |i| {
                if (!glyf_out.i16be(bbox[i])) return false;
            }
            for (0..nc) |i| {
                if (!glyf_out.u16be(end_pts[i])) return false;
            }
            if (!glyf_out.u16be(instr_len)) return false;
            if (!glyf_out.append(streams[6].data + streams[6].pos, instr_len)) return false;
            streams[6].pos += instr_len;
            var overlap: u8 = 0;
            if (overlap_bitmap) |bm| {
                if ((bm[gid / 8] >> @intCast(7 - (gid % 8))) & 1 != 0) overlap = 0x40;
            }
            var prev_x: i32 = 0;
            var prev_y: i32 = 0;
            for (0..total_points) |i| {
                var flag: u8 = if (flags[i] & 0x80 == 0) 1 else 0;
                if (i == 0) flag |= overlap;
                const dx = xarr[i] - prev_x;
                const dy = yarr[i] - prev_y;
                prev_x = xarr[i];
                prev_y = yarr[i];
                if (dx == 0) {
                    flag |= 0x10;
                } else if (dx >= -255 and dx <= 255) {
                    flag |= 0x02;
                    if (dx > 0) flag |= 0x10;
                }
                if (dy == 0) {
                    flag |= 0x20;
                } else if (dy >= -255 and dy <= 255) {
                    flag |= 0x04;
                    if (dy > 0) flag |= 0x20;
                }
                if (!glyf_out.byte(flag)) return false;
            }
            prev_x = 0;
            for (0..total_points) |i| {
                const dx = xarr[i] - prev_x;
                prev_x = xarr[i];
                if (dx == 0) continue;
                if (dx >= -255 and dx <= 255) {
                    if (!glyf_out.byte(@intCast(if (dx > 0) dx else -dx))) return false;
                } else {
                    if (!glyf_out.i16be(dx)) return false;
                }
            }
            prev_y = 0;
            for (0..total_points) |i| {
                const dy = yarr[i] - prev_y;
                prev_y = yarr[i];
                if (dy == 0) continue;
                if (dy >= -255 and dy <= 255) {
                    if (!glyf_out.byte(@intCast(if (dy > 0) dy else -dy))) return false;
                } else {
                    if (!glyf_out.i16be(dy)) return false;
                }
            }
        } else {
            components.len = 0;
            var have_instructions = false;
            while (true) {
                const comp_flags = streams[4].u16v() orelse return false;
                const comp_gid = streams[4].u16v() orelse return false;
                if (comp_gid >= num_glyphs) return false;
                if (!components.u16be(comp_flags)) return false;
                if (!components.u16be(comp_gid)) return false;
                var arg_bytes: usize = if (comp_flags & 0x0001 != 0) 4 else 2;
                if (comp_flags & 0x0008 != 0) arg_bytes += 2;
                if (comp_flags & 0x0040 != 0) arg_bytes += 4;
                if (comp_flags & 0x0080 != 0) arg_bytes += 8;
                if (streams[4].remaining() < arg_bytes) return false;
                if (!components.append(streams[4].data + streams[4].pos, arg_bytes)) return false;
                streams[4].pos += arg_bytes;
                if (comp_flags & 0x0100 != 0) have_instructions = true;
                if (comp_flags & 0x0020 == 0) break;
                if (components.len > 65536) return false;
            }
            if (!glyf_out.i16be(-1)) return false;
            for (0..4) |i| {
                if (!glyf_out.i16be(bbox[i])) return false;
            }
            if (!glyf_out.append(components.ptr.?, components.len)) return false;
            if (have_instructions) {
                const instr_len = streams[3].v255() orelse return false;
                if (streams[6].remaining() < instr_len) return false;
                if (!glyf_out.u16be(instr_len)) return false;
                if (!glyf_out.append(streams[6].data + streams[6].pos, instr_len)) return false;
                streams[6].pos += instr_len;
            }
        }
        if (glyf_out.len % 2 != 0) {
            if (!glyf_out.byte(0)) return false;
        }
    }
    if (glyf_out.len > 0xFFFFFFFF) return false;
    if (!loca_out.u32be(@intCast(glyf_out.len))) return false;
    if (streams[0].remaining() != 0 or streams[1].remaining() != 0 or streams[2].remaining() != 0 or streams[3].remaining() != 0 or streams[4].remaining() != 0 or streams[6].remaining() != 0 or bbox_reader.remaining() != 0) return false;
    if (index_format == 0 and glyf_out.len > 131070) index_format = 1;
    if (index_format == 0) {
        const off_data = loca_out.ptr.?;
        var i: usize = 0;
        while (i <= num_glyphs) : (i += 1) {
            const v = be32(off_data, i * 4);
            if (v % 2 != 0) return false;
            put16(off_data, i * 2, v / 2);
        }
        loca_out.len = (@as(usize, num_glyphs) + 1) * 2;
    }
    index_format_out.* = index_format;
    return true;
}

fn glyphXMin(glyf: [*]const u8, glyf_len: usize, loca: [*]const u8, loca_len: usize, index_format: u32, gid: usize, num_glyphs: usize) ?i32 {
    if (gid >= num_glyphs) return null;
    var start: usize = 0;
    var end: usize = 0;
    if (index_format == 0) {
        if (loca_len < (num_glyphs + 1) * 2) return null;
        start = be16(loca, gid * 2) * 2;
        end = be16(loca, (gid + 1) * 2) * 2;
    } else {
        if (loca_len < (num_glyphs + 1) * 4) return null;
        start = be32(loca, gid * 4);
        end = be32(loca, (gid + 1) * 4);
    }
    if (start == end) return 0;
    if (end <= start or end > glyf_len or start + 10 > glyf_len) return null;
    const v: i32 = @intCast(be16(glyf, start + 2));
    return if (v >= 32768) v - 65536 else v;
}

const CollectionFont = struct {
    flavor: u32,
    indices: ?[*]u32 = null,
    count: usize = 0,
};

fn findEntry(entries: [*]Entry, count: usize, tag: *const [4]u8) ?usize {
    for (0..count) |i| {
        if (tagEq(&entries[i].tag, tag)) return i;
    }
    return null;
}
fn findEntryInFont(entries: [*]Entry, count: usize, coll_fonts: ?[*]CollectionFont, coll_count: usize, anchor: usize, tag: *const [4]u8) ?usize {
    if (coll_fonts) |fonts| {
        for (0..coll_count) |fi| {
            var contains = false;
            for (0..fonts[fi].count) |fj| {
                if (fonts[fi].indices.?[fj] == anchor) {
                    contains = true;
                    break;
                }
            }
            if (!contains) continue;
            for (0..fonts[fi].count) |fj| {
                const idx = fonts[fi].indices.?[fj];
                if (tagEq(&entries[idx].tag, tag)) return idx;
            }
            return null;
        }
    }
    return findEntry(entries, count, tag);
}
fn headGlyfFormat(entries: [*]Entry, count: usize, coll_fonts: ?[*]CollectionFont, coll_count: usize, head_idx: usize) ?u32 {
    const gi = findEntryInFont(entries, count, coll_fonts, coll_count, head_idx, "glyf") orelse return null;
    if (entries[gi].glyf_format < 0) return null;
    return @intCast(entries[gi].glyf_format);
}

fn headChecksumVariant(data: [*]const u8, len: usize, fmt: i32) u32 {
    var sum: u32 = 0;
    var i: usize = 0;
    while (i + 4 <= len) : (i += 4) {
        var w = be32(data, i);
        if (i == 8) w = 0;
        if (fmt >= 0 and i == 48) w = (w & 0xFFFF0000) | @as(u32, @intCast(fmt));
        sum +%= w;
    }
    if (i < len) {
        var last: u32 = 0;
        var j: usize = 0;
        while (i + j < len) : (j += 1) last |= @as(u32, data[i + j]) << @intCast(24 - 8 * j);
        sum +%= last;
    }
    return sum;
}
fn entryLen(e: *const Entry) usize {
    return if (e.plain_src) e.orig_len else e.out.len;
}
fn entryPtr(e: *const Entry, plain: ?[*]const u8) ?[*]const u8 {
    if (e.plain_src) {
        const base = plain orelse return null;
        return base + e.src_off;
    }
    return e.out.ptr;
}
fn writeOffsetTable(out: *Buf, flavor: u32, entries: [*]Entry, indices: [*]const usize, count: usize, table_offsets: [*]const usize, plain: ?[*]const u8, plain_len: usize, override_idx: ?usize, override_off: usize, override_fmt: i32) bool {
    var sorted: [1024]usize = undefined;
    if (count == 0 or count > 1024) return false;
    for (0..count) |i| sorted[i] = indices[i];
    var tmp: [1024]usize = undefined;
    var src_sorted: [*]usize = &sorted;
    var dst_sorted: [*]usize = &tmp;
    var width: usize = 1;
    while (width < count) : (width *= 2) {
        var start: usize = 0;
        while (start < count) : (start += 2 * width) {
            const mid = @min(start + width, count);
            const end = @min(start + 2 * width, count);
            var li = start;
            var ri = mid;
            var wi = start;
            while (li < mid and ri < end) {
                if (c.memcmp(&entries[src_sorted[li]].tag, &entries[src_sorted[ri]].tag, 4) <= 0) {
                    dst_sorted[wi] = src_sorted[li];
                    li += 1;
                } else {
                    dst_sorted[wi] = src_sorted[ri];
                    ri += 1;
                }
                wi += 1;
            }
            while (li < mid) : (li += 1) {
                dst_sorted[wi] = src_sorted[li];
                wi += 1;
            }
            while (ri < end) : (ri += 1) {
                dst_sorted[wi] = src_sorted[ri];
                wi += 1;
            }
        }
        const swap = src_sorted;
        src_sorted = dst_sorted;
        dst_sorted = swap;
    }
    if (src_sorted != @as([*]usize, &sorted)) {
        for (0..count) |i| sorted[i] = src_sorted[i];
    }
    if (!out.u32be(flavor)) return false;
    if (!out.u16be(@intCast(count))) return false;
    var search_range: u32 = 1;
    var entry_selector: u32 = 0;
    while (search_range * 2 <= count) {
        search_range *= 2;
        entry_selector += 1;
    }
    if (!out.u16be(search_range * 16)) return false;
    if (!out.u16be(entry_selector)) return false;
    if (!out.u16be(@intCast(count * 16 - search_range * 16))) return false;
    for (0..count) |k| {
        const e = &entries[sorted[k]];
        if (!out.append(&e.tag, 4)) return false;
        var checksum: u32 = 0;
        const elen = entryLen(e);
        if (elen > 0) {
            if (e.plain_src) {
                if (plain == null or e.src_off > plain_len or elen > plain_len - e.src_off) return false;
            } else if (e.out.ptr == null or elen > e.out.len) return false;
        }
        if (elen > 0) {
            if (!e.checksum_done) {
                if (e.plain_src) {
                    const base = plain orelse return false;
                    e.checksum = tableChecksum(base + e.src_off, elen);
                } else {
                    e.checksum = tableChecksum(e.out.ptr.?, elen);
                }
                e.checksum_done = true;
            }
            checksum = e.checksum;
        }
        if (tagEq(&e.tag, "head") and elen >= 12) {
            if (override_idx != null and override_idx.? == sorted[k] and override_fmt >= 0 and elen >= 52) {
                if (entryPtr(e, plain)) |hp| checksum = headChecksumVariant(hp, elen, override_fmt);
            } else if (entryPtr(e, plain)) |hp| checksum -%= be32(hp, 8);
        }
        if (!out.u32be(checksum)) return false;
        const table_off = if (override_idx != null and override_idx.? == sorted[k]) override_off else table_offsets[sorted[k]];
        if (!out.u32be(@intCast(table_off))) return false;
        if (!out.u32be(@intCast(elen))) return false;
    }
    return true;
}

pub export fn if_font_woff2_face_count(data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const src = data orelse return abi.ERR_INVALID;
    if (len < 48) return abi.ERR_PARSE;
    if (src[0] != 'w' or src[1] != 'O' or src[2] != 'F' or src[3] != '2') return abi.ERR_UNSUPPORTED;
    const flavor = be32(src, 4);
    if (flavor != 0x00010000 and flavor != 0x4F54544F and flavor != 0x74727565 and flavor != 0x74797031 and flavor != 0x74746366) return abi.ERR_UNSUPPORTED;
    if (be32(src, 8) != len or be16(src, 14) != 0) return abi.ERR_PARSE;
    const num_tables = be16(src, 12);
    if (num_tables == 0 or num_tables > 1024) return abi.ERR_PARSE;
    if (flavor != 0x74746366) return 1;
    var reader = Reader{ .data = src, .len = len, .pos = 48 };
    for (0..num_tables) |_| {
        const flags = reader.u8v() orelse return abi.ERR_PARSE;
        const version = flags >> 6;
        const tag_index = flags & 0x3F;
        var tag: [4]u8 = undefined;
        if (tag_index == 63) {
            if (reader.remaining() < 4) return abi.ERR_PARSE;
            @memcpy(&tag, src[reader.pos .. reader.pos + 4]);
            reader.pos += 4;
        } else {
            tag = known_tags[tag_index].*;
        }
        const orig_len = reader.base128() orelse return abi.ERR_PARSE;
        if (orig_len > 256 * 1024 * 1024) return abi.ERR_PARSE;
        const is_glyf = tagEq(&tag, "glyf");
        const is_loca = tagEq(&tag, "loca");
        const is_hmtx = tagEq(&tag, "hmtx");
        if (is_glyf or is_loca) {
            if (version != 0 and version != 3) return abi.ERR_UNSUPPORTED;
        } else if (is_hmtx) {
            if (version > 1) return abi.ERR_UNSUPPORTED;
        } else if (version != 0) return abi.ERR_UNSUPPORTED;
        const transformed = ((is_glyf or is_loca) and version == 0) or (is_hmtx and version == 1);
        if (transformed) {
            const data_len = reader.base128() orelse return abi.ERR_PARSE;
            if (data_len > 256 * 1024 * 1024) return abi.ERR_PARSE;
        }
    }
    const ttc_version = reader.u32v() orelse return abi.ERR_PARSE;
    if (ttc_version != 0x00010000 and ttc_version != 0x00020000) return abi.ERR_PARSE;
    const coll_count = reader.v255() orelse return abi.ERR_PARSE;
    if (coll_count == 0 or coll_count > 256) return abi.ERR_PARSE;
    return @intCast(coll_count);
}
pub export fn if_font_woff2_decode(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const src = data orelse return abi.ERR_INVALID;
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    od.* = null;
    ol.* = 0;
    if (len < 48) return abi.ERR_PARSE;
    if (src[0] != 'w' or src[1] != 'O' or src[2] != 'F' or src[3] != '2') return abi.ERR_UNSUPPORTED;
    const flavor = be32(src, 4);
    if (flavor != 0x00010000 and flavor != 0x4F54544F and flavor != 0x74727565 and flavor != 0x74797031 and flavor != 0x74746366) return abi.ERR_UNSUPPORTED;
    if (be16(src, 14) != 0) return abi.ERR_PARSE;
    const declared_len = be32(src, 8);
    if (declared_len != len) return abi.ERR_PARSE;
    const num_tables = be16(src, 12);
    if (num_tables == 0 or num_tables > 1024) return abi.ERR_PARSE;
    const total_compressed = be32(src, 20);
    const meta_offset = be32(src, 28);
    const meta_length = be32(src, 32);
    const priv_offset = be32(src, 40);
    const priv_length = be32(src, 44);
    if (meta_length > 0 and (meta_offset < 48 or meta_offset > len or meta_length > len - meta_offset)) return abi.ERR_PARSE;
    if (priv_length > 0 and (priv_offset < 48 or priv_offset > len or priv_length > len - priv_offset)) return abi.ERR_PARSE;
    if (meta_length > 0 and priv_length > 0 and meta_offset < priv_offset + priv_length and priv_offset < meta_offset + meta_length) return abi.ERR_PARSE;
    if (meta_length == 0 and meta_offset != 0) return abi.ERR_PARSE;
    if (priv_length == 0 and priv_offset != 0) return abi.ERR_PARSE;
    var reader = Reader{ .data = src, .len = len, .pos = 48 };
    const entries_mem = c.calloc(num_tables, @sizeOf(Entry)) orelse return abi.ERR_OOM;
    const entries: [*]Entry = @ptrCast(@alignCast(entries_mem));
    defer {
        for (0..num_tables) |i| entries[i].out.deinit();
        c.free(entries_mem);
    }
    var decompressed_total: usize = 0;
    for (0..num_tables) |i| {
        const flags = reader.u8v() orelse return abi.ERR_PARSE;
        entries[i].version = flags >> 6;
        const tag_index = flags & 0x3F;
        if (tag_index == 63) {
            if (reader.remaining() < 4) return abi.ERR_PARSE;
            @memcpy(&entries[i].tag, src[reader.pos .. reader.pos + 4]);
            reader.pos += 4;
        } else {
            entries[i].tag = known_tags[tag_index].*;
        }
        entries[i].orig_len = reader.base128() orelse return abi.ERR_PARSE;
        if (entries[i].orig_len > 256 * 1024 * 1024) return abi.ERR_PARSE;
        const is_glyf = tagEq(&entries[i].tag, "glyf");
        const is_loca = tagEq(&entries[i].tag, "loca");
        const is_hmtx = tagEq(&entries[i].tag, "hmtx");
        const transformed = (is_glyf or is_loca) and entries[i].version == 0 or is_hmtx and entries[i].version == 1;
        if (is_glyf or is_loca) {
            if (entries[i].version != 0 and entries[i].version != 3) return abi.ERR_UNSUPPORTED;
        } else if (is_hmtx) {
            if (entries[i].version > 1) return abi.ERR_UNSUPPORTED;
        } else if (entries[i].version != 0) {
            return abi.ERR_UNSUPPORTED;
        }
        if (transformed) {
            entries[i].data_len = reader.base128() orelse return abi.ERR_PARSE;
        } else {
            entries[i].data_len = entries[i].orig_len;
        }
        if (entries[i].data_len > 256 * 1024 * 1024) return abi.ERR_PARSE;
        entries[i].src_off = decompressed_total;
        decompressed_total += entries[i].data_len;
        if (decompressed_total > 512 * 1024 * 1024) return abi.ERR_PARSE;
        if (tagEq(&entries[i].tag, "DSIG")) entries[i].dropped = true;
    }
    var coll_fonts: ?[*]CollectionFont = null;
    var coll_count: usize = 0;
    defer {
        if (coll_fonts) |fonts| {
            for (0..coll_count) |i| c.free(@ptrCast(fonts[i].indices));
            c.free(@ptrCast(fonts));
        }
    }
    if (flavor == 0x74746366) {
        const ttc_version = reader.u32v() orelse return abi.ERR_PARSE;
        if (ttc_version != 0x00010000 and ttc_version != 0x00020000) return abi.ERR_PARSE;
        coll_count = reader.v255() orelse return abi.ERR_PARSE;
        if (coll_count == 0 or coll_count > 256) return abi.ERR_PARSE;
        const mem = c.calloc(coll_count, @sizeOf(CollectionFont)) orelse return abi.ERR_OOM;
        coll_fonts = @ptrCast(@alignCast(mem));
        for (0..coll_count) |i| {
            const n = reader.v255() orelse return abi.ERR_PARSE;
            if (n == 0 or n > num_tables) return abi.ERR_PARSE;
            coll_fonts.?[i].count = n;
            coll_fonts.?[i].flavor = reader.u32v() orelse return abi.ERR_PARSE;
            const imem = c.malloc(n * 4) orelse return abi.ERR_OOM;
            coll_fonts.?[i].indices = @ptrCast(@alignCast(imem));
            var seen_idx: [1024]bool = @splat(false);
            var seen_tags: [2048]u64 = @splat(0);
            for (0..n) |j| {
                const idx = reader.v255() orelse return abi.ERR_PARSE;
                if (idx >= num_tables) return abi.ERR_PARSE;
                if (seen_idx[idx]) return abi.ERR_PARSE;
                seen_idx[idx] = true;
                const tag = entries[idx].tag;
                const tag_key = (@as(u32, tag[0]) << 24) | (@as(u32, tag[1]) << 16) | (@as(u32, tag[2]) << 8) | tag[3];
                var slot: usize = @intCast((tag_key *% 2654435761) >> 21);
                while (seen_tags[slot] != 0) {
                    if (seen_tags[slot] == @as(u64, tag_key) + 1) return abi.ERR_PARSE;
                    slot = (slot + 1) & 2047;
                }
                seen_tags[slot] = @as(u64, tag_key) + 1;
                coll_fonts.?[i].indices.?[j] = idx;
            }
        }
    }
    if (coll_fonts == null) {
        var seen_tags: [2048]u64 = @splat(0);
        for (0..num_tables) |i| {
            const tag = entries[i].tag;
            const tag_key = (@as(u32, tag[0]) << 24) | (@as(u32, tag[1]) << 16) | (@as(u32, tag[2]) << 8) | tag[3];
            var slot: usize = @intCast((tag_key *% 2654435761) >> 21);
            while (seen_tags[slot] != 0) {
                if (seen_tags[slot] == @as(u64, tag_key) + 1) return abi.ERR_PARSE;
                slot = (slot + 1) & 2047;
            }
            seen_tags[slot] = @as(u64, tag_key) + 1;
        }
    }
    const compressed_start = reader.pos;
    if (total_compressed == 0 or compressed_start > len or total_compressed > len - compressed_start) return abi.ERR_PARSE;
    if (meta_length > 0 and meta_offset < compressed_start + total_compressed) return abi.ERR_PARSE;
    if (priv_length > 0 and priv_offset < compressed_start + total_compressed) return abi.ERR_PARSE;
    if (meta_length > 0 and priv_length > 0 and priv_offset < meta_offset + meta_length) return abi.ERR_PARSE;
    {
        var content_end = compressed_start + total_compressed;
        if (meta_length > 0) content_end = @max(content_end, meta_offset + meta_length);
        if (priv_length > 0) content_end = @max(content_end, priv_offset + priv_length);
        if (content_end != len) return abi.ERR_PARSE;
    }
    {
        const declared_sfnt = be32(src, 16);
        var expected_sfnt: usize = 0;
        if (coll_fonts) |fonts| {
            expected_sfnt = 12 + coll_count * 4;
            for (0..coll_count) |i| expected_sfnt += 12 + fonts[i].count * 16;
        } else {
            expected_sfnt = 12 + @as(usize, num_tables) * 16;
        }
        for (0..num_tables) |i| {
            const padded = (entries[i].orig_len + 3) & ~@as(usize, 3);
            if (padded > 512 * 1024 * 1024 or expected_sfnt > 512 * 1024 * 1024 - padded) return abi.ERR_PARSE;
            expected_sfnt += padded;
        }
        if (declared_sfnt != 0 and declared_sfnt != expected_sfnt) return abi.ERR_PARSE;
    }
    var inflated: ?[*]u8 = null;
    var inflated_len: usize = 0;
    if (decompressed_total == 0) {
        const raw0 = c.malloc(1) orelse return abi.ERR_OOM;
        inflated = @ptrCast(raw0);
        inflated_len = 0;
    } else if (if_brotli_decompress_limited(src + compressed_start, total_compressed, decompressed_total, &inflated, &inflated_len) != 0) {
        c.free(@ptrCast(inflated));
        return abi.ERR_PARSE;
    }
    defer c.free(@ptrCast(inflated));
    if (inflated_len != decompressed_total) return abi.ERR_PARSE;
    var plain = inflated.?;
    var glyf_index_format: u32 = 0;
    var have_glyf_format = false;
    for (0..num_tables) |i| {
        const e = &entries[i];
        if (!tagEq(&e.tag, "glyf") or e.version != 0) continue;
        var loca_idx: ?usize = null;
        if (findEntryInFont(entries, num_tables, coll_fonts, coll_count, i, "loca")) |cand| {
            if (entries[cand].version == 0 and !entries[cand].done) loca_idx = cand;
        }
        if (loca_idx == null) {
            for (0..num_tables) |j| {
                if (tagEq(&entries[j].tag, "loca") and entries[j].version == 0 and !entries[j].done) {
                    loca_idx = j;
                    break;
                }
            }
        }
        const li = loca_idx orelse return abi.ERR_PARSE;
        if (entries[li].data_len != 0) return abi.ERR_PARSE;
        var format: u32 = 0;
        if (!reconstructGlyf(plain + e.src_off, e.data_len, &e.out, &entries[li].out, &format, e.orig_len)) return abi.ERR_PARSE;
        if (e.out.len != e.orig_len) return abi.ERR_PARSE;
        e.glyf_format = @intCast(format);
        entries[li].glyf_format = @intCast(format);
        if (entries[li].out.len != entries[li].orig_len and !(format == 1 and entries[li].orig_len < entries[li].out.len)) return abi.ERR_PARSE;
        e.done = true;
        entries[li].done = true;
        glyf_index_format = format;
        have_glyf_format = true;
    }
    for (0..num_tables) |i| {
        const e = &entries[i];
        if (e.done) continue;
        if (tagEq(&e.tag, "loca") and e.version == 0) return abi.ERR_PARSE;
        if (tagEq(&e.tag, "glyf") and e.version == 3) {
            const li = findEntryInFont(entries, num_tables, coll_fonts, coll_count, i, "loca") orelse return abi.ERR_PARSE;
            if (entries[li].version != 3) return abi.ERR_PARSE;
        }
        if (tagEq(&e.tag, "hmtx") and e.version == 1) continue;
        e.plain_src = true;
        e.done = true;
    }
    for (0..num_tables) |i| {
        const e = &entries[i];
        if (!tagEq(&e.tag, "hmtx") or e.version != 1) continue;
        const hhea_idx = findEntryInFont(entries, num_tables, coll_fonts, coll_count, i, "hhea") orelse return abi.ERR_PARSE;
        const maxp_idx = findEntryInFont(entries, num_tables, coll_fonts, coll_count, i, "maxp") orelse return abi.ERR_PARSE;
        const glyf_idx = findEntryInFont(entries, num_tables, coll_fonts, coll_count, i, "glyf");
        const loca_idx = findEntryInFont(entries, num_tables, coll_fonts, coll_count, i, "loca");
        const head_idx = findEntryInFont(entries, num_tables, coll_fonts, coll_count, i, "head");
        if (entryLen(&entries[hhea_idx]) < 36 or entryLen(&entries[maxp_idx]) < 6) return abi.ERR_PARSE;
        const num_h = be16(entryPtr(&entries[hhea_idx], plain).?, 34);
        const num_glyphs = be16(entryPtr(&entries[maxp_idx], plain).?, 4);
        if (num_h == 0 or num_h > num_glyphs) return abi.ERR_PARSE;
        var index_format = glyf_index_format;
        if (glyf_idx) |gi| {
            if (entries[gi].glyf_format >= 0) index_format = @intCast(entries[gi].glyf_format);
        }
        if (!have_glyf_format) {
            if (head_idx) |hi| {
                if (entryLen(&entries[hi]) >= 52) {
                    const v: i32 = @intCast(be16(entryPtr(&entries[hi], plain).?, 50));
                    index_format = if (v == 1) 1 else 0;
                }
            }
        }
        var r = Reader{ .data = plain + e.src_off, .len = e.data_len };
        const flags = r.u8v() orelse return abi.ERR_PARSE;
        if (flags & ~@as(u32, 3) != 0) return abi.ERR_PARSE;
        if (flags != 0 and (glyf_idx == null or loca_idx == null)) return abi.ERR_PARSE;
        const expected = 1 + num_h * 2 + (if (flags & 1 != 0) @as(usize, 0) else num_h * 2) + (if (flags & 2 != 0) @as(usize, 0) else (num_glyphs - num_h) * 2);
        if (e.data_len != expected) return abi.ERR_PARSE;
        if (e.orig_len != num_h * 4 + (num_glyphs - num_h) * 2) return abi.ERR_PARSE;
        const glyf_ptr: ?[*]const u8 = if (glyf_idx) |gi| entryPtr(&entries[gi], plain) else null;
        const glyf_len: usize = if (glyf_idx) |gi| entryLen(&entries[gi]) else 0;
        const loca_ptr: ?[*]const u8 = if (loca_idx) |li| entryPtr(&entries[li], plain) else null;
        const loca_len: usize = if (loca_idx) |li| entryLen(&entries[li]) else 0;
        if (flags != 0 and (glyf_ptr == null or loca_ptr == null)) return abi.ERR_PARSE;
        const adv_mem = c.malloc((@as(usize, num_h) + @as(usize, num_glyphs)) * 2) orelse return abi.ERR_OOM;
        defer c.free(adv_mem);
        const advances: [*]u16 = @ptrCast(@alignCast(adv_mem));
        for (0..num_h) |g| advances[g] = @intCast(r.u16v() orelse return abi.ERR_PARSE);
        const lsbs: [*]i16 = @ptrCast(@alignCast(@as([*]u8, @ptrCast(adv_mem)) + @as(usize, num_h) * 2));
        if (flags & 1 == 0) {
            for (0..num_h) |g| lsbs[g] = @intCast(r.i16v() orelse return abi.ERR_PARSE);
        } else {
            for (0..num_h) |g| lsbs[g] = @intCast(glyphXMin(glyf_ptr.?, glyf_len, loca_ptr.?, loca_len, index_format, g, num_glyphs) orelse return abi.ERR_PARSE);
        }
        if (flags & 2 == 0) {
            var g = num_h;
            while (g < num_glyphs) : (g += 1) lsbs[g] = @intCast(r.i16v() orelse return abi.ERR_PARSE);
        } else {
            var g = num_h;
            while (g < num_glyphs) : (g += 1) lsbs[g] = @intCast(glyphXMin(glyf_ptr.?, glyf_len, loca_ptr.?, loca_len, index_format, g, num_glyphs) orelse return abi.ERR_PARSE);
        }
        if (!e.out.reserve(e.orig_len)) return abi.ERR_OOM;
        const dst = e.out.ptr.? + e.out.len;
        var wpos: usize = 0;
        for (0..num_h) |g| {
            put16(dst, wpos, advances[g]);
            put16(dst, wpos + 2, @as(u16, @bitCast(lsbs[g])));
            wpos += 4;
        }
        var g = num_h;
        while (g < num_glyphs) : (g += 1) {
            put16(dst, wpos, @as(u16, @bitCast(lsbs[g])));
            wpos += 2;
        }
        e.out.len += wpos;
        e.done = true;
    }
    if (have_glyf_format) {
        for (0..num_tables) |hi| {
            if (!tagEq(&entries[hi].tag, "head") or entries[hi].dropped or entryLen(&entries[hi]) < 52) continue;
            if (headGlyfFormat(entries, num_tables, coll_fonts, coll_count, hi)) |fmt| {
                const hp: [*]u8 = if (entries[hi].plain_src) plain + entries[hi].src_off else entries[hi].out.ptr.?;
                put16(hp, 50, fmt);
            }
        }
    }
    const head_idx_opt_early = findEntry(entries, num_tables, "head");
    {
        const head_pre = head_idx_opt_early;
        if (coll_fonts) |fonts| {
            var referenced: [1024]bool = @splat(false);
            for (0..coll_count) |fi| {
                for (0..fonts[fi].count) |fj| referenced[fonts[fi].indices.?[fj]] = true;
            }
            for (0..num_tables) |i| {
                if (!referenced[i]) entries[i].emit = false;
            }
            if (head_pre) |hi| {
                if (referenced[hi] and !entries[hi].dropped and entryLen(&entries[hi]) >= 12) entries[hi].emit = false;
            }
        }
        for (0..num_tables) |i| {
            if (entries[i].dropped) entries[i].emit = false;
            if (!entries[i].emit and (head_pre == null or head_pre.? != i)) entries[i].out.deinit();
        }
    }
    {
        var write_pos: usize = 0;
        for (0..num_tables) |i| {
            const e = &entries[i];
            if (!e.plain_src) continue;
            const keep = e.emit or (head_idx_opt_early != null and head_idx_opt_early.? == i and !e.dropped);
            if (!keep) continue;
            if (e.orig_len > 0 and write_pos != e.src_off) {
                _ = c.memmove(plain + write_pos, plain + e.src_off, e.orig_len);
            }
            e.src_off = write_pos;
            write_pos += e.orig_len;
            e.checksum_done = false;
        }
        if (write_pos < inflated_len) {
            if (c.realloc(@ptrCast(inflated), @max(write_pos, 1))) |shrunk| {
                inflated = @ptrCast(shrunk);
                plain = inflated.?;
            }
            inflated_len = write_pos;
        }
    }
    const offsets_mem = c.calloc(num_tables, @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(offsets_mem);
    const table_offsets: [*]usize = @ptrCast(@alignCast(offsets_mem));
    if (coll_fonts) |fonts| {
        for (0..coll_count) |i| {
            var kept_any = false;
            for (0..fonts[i].count) |j| {
                if (!entries[fonts[i].indices.?[j]].dropped) kept_any = true;
            }
            if (!kept_any) return abi.ERR_PARSE;
        }
    } else {
        var kept_any = false;
        for (0..num_tables) |i| {
            if (!entries[i].dropped) kept_any = true;
        }
        if (!kept_any) return abi.ERR_PARSE;
    }
    var header_size: usize = 0;
    if (coll_fonts) |fonts| {
        header_size = 12 + coll_count * 4;
        for (0..coll_count) |i| {
            var kept: usize = 0;
            for (0..fonts[i].count) |j| {
                if (!entries[fonts[i].indices.?[j]].dropped) kept += 1;
            }
            header_size += 12 + kept * 16;
        }
    } else {
        var kept: usize = 0;
        for (0..num_tables) |i| {
            if (!entries[i].dropped) kept += 1;
        }
        header_size = 12 + kept * 16;
    }
    var cursor = header_size;
    for (0..num_tables) |i| {
        if (!entries[i].emit) continue;
        cursor = (cursor + 3) & ~@as(usize, 3);
        table_offsets[i] = cursor;
        cursor += entryLen(&entries[i]);
    }
    const head_idx_opt = findEntry(entries, num_tables, "head");
    var head_copy_offsets: [256]usize = @splat(0);
    if (coll_fonts) |fonts| {
        if (head_idx_opt) |hi| {
            if (!entries[hi].dropped and entryLen(&entries[hi]) >= 12) {
                for (0..coll_count) |i| {
                    for (0..fonts[i].count) |j| {
                        if (fonts[i].indices.?[j] == hi) {
                            cursor = (cursor + 3) & ~@as(usize, 3);
                            head_copy_offsets[i] = cursor;
                            cursor += entryLen(&entries[hi]);
                        }
                    }
                }
            }
        }
    }
    var out = Buf{};
    defer if (od.* == null) out.deinit();
    const out_total = (cursor + 3) & ~@as(usize, 3);
    if (!out.reserveBounded(header_size, out_total)) return abi.ERR_OOM;
    var plain_uses: usize = 0;
    for (0..num_tables) |i| {
        if (entries[i].emit and entries[i].plain_src) plain_uses += 1;
    }
    if (coll_fonts != null) {
        if (head_idx_opt) |hi| {
            if (entries[hi].plain_src) {
                for (0..coll_count) |i| {
                    if (head_copy_offsets[i] != 0) {
                        plain_uses += 1;
                        break;
                    }
                }
            }
        }
    }

    if (coll_fonts) |fonts| {
        if (!out.append("ttcf", 4)) return abi.ERR_OOM;
        if (!out.u32be(0x00010000)) return abi.ERR_OOM;
        if (!out.u32be(@intCast(coll_count))) return abi.ERR_OOM;
        var font_offset = 12 + coll_count * 4;
        for (0..coll_count) |i| {
            if (!out.u32be(@intCast(font_offset))) return abi.ERR_OOM;
            var kept: usize = 0;
            for (0..fonts[i].count) |j| {
                if (!entries[fonts[i].indices.?[j]].dropped) kept += 1;
            }
            font_offset += 12 + kept * 16;
        }
        for (0..coll_count) |i| {
            var indices: [1024]usize = undefined;
            var kept: usize = 0;
            for (0..fonts[i].count) |j| {
                const idx = fonts[i].indices.?[j];
                if (entries[idx].dropped) continue;
                indices[kept] = idx;
                kept += 1;
            }
            var copy_fmt: i32 = -1;
            if (head_copy_offsets[i] != 0) {
                for (0..fonts[i].count) |fj| {
                    const idx = fonts[i].indices.?[fj];
                    if (tagEq(&entries[idx].tag, "glyf") and entries[idx].glyf_format >= 0) copy_fmt = entries[idx].glyf_format;
                }
            }
            if (!writeOffsetTable(&out, fonts[i].flavor, entries, &indices, kept, table_offsets, plain, inflated_len, if (head_copy_offsets[i] != 0) head_idx_opt else null, head_copy_offsets[i], copy_fmt)) return abi.ERR_PARSE;
        }
    } else {
        var indices: [1024]usize = undefined;
        var kept: usize = 0;
        for (0..num_tables) |i| {
            if (entries[i].dropped) continue;
            indices[kept] = i;
            kept += 1;
        }
        if (!writeOffsetTable(&out, flavor, entries, &indices, kept, table_offsets, plain, inflated_len, null, 0, -1)) return abi.ERR_PARSE;
    }
    if (plain_uses == 0) {
        c.free(@ptrCast(inflated));
        inflated = null;
    }
    for (0..num_tables) |i| {
        if (!entries[i].emit) continue;
        const elen = entryLen(&entries[i]);
        if (!out.reserveBounded((table_offsets[i] - out.len) + elen, out_total)) return abi.ERR_OOM;
        while (out.len < table_offsets[i]) {
            if (!out.byte(0)) return abi.ERR_OOM;
        }
        if (elen > 0) {
            if (entries[i].plain_src and (inflated == null or entries[i].src_off > inflated_len or elen > inflated_len - entries[i].src_off)) return abi.ERR_PARSE;
            if (!entries[i].plain_src and (entries[i].out.ptr == null or elen > entries[i].out.len)) return abi.ERR_PARSE;
            const src_ptr = if (entries[i].plain_src) plain + entries[i].src_off else entries[i].out.ptr.?;
            if (!out.append(src_ptr, elen)) return abi.ERR_OOM;
        }
        entries[i].out.deinit();
        if (entries[i].plain_src and plain_uses > 0) {
            plain_uses -= 1;
            if (plain_uses == 0) {
                c.free(@ptrCast(inflated));
                inflated = null;
            }
        }
    }
    if (coll_fonts != null) {
        if (head_idx_opt) |hi| {
            const head_len = entryLen(&entries[hi]);
            for (0..coll_count) |i| {
                if (head_copy_offsets[i] == 0) continue;
                if (!out.reserveBounded((head_copy_offsets[i] - out.len) + head_len, out_total)) return abi.ERR_OOM;
                while (out.len < head_copy_offsets[i]) {
                    if (!out.byte(0)) return abi.ERR_OOM;
                }
                if (head_len > 0 and entries[hi].plain_src and (inflated == null or entries[hi].src_off > inflated_len or head_len > inflated_len - entries[hi].src_off)) return abi.ERR_PARSE;
                if (head_len > 0 and !entries[hi].plain_src and (entries[hi].out.ptr == null or head_len > entries[hi].out.len)) return abi.ERR_PARSE;
                const src_ptr = if (entries[hi].plain_src) plain + entries[hi].src_off else entries[hi].out.ptr.?;
                if (!out.append(src_ptr, head_len)) return abi.ERR_OOM;
            }
            if (entries[hi].plain_src and plain_uses > 0) {
                plain_uses -= 1;
                if (plain_uses == 0) {
                    c.free(@ptrCast(inflated));
                    inflated = null;
                }
            }
        }
    }
    if (!out.reserveBounded(4, out_total)) return abi.ERR_OOM;
    if (!out.pad4()) return abi.ERR_OOM;
    c.free(@ptrCast(inflated));
    inflated = null;
    if (have_glyf_format) {
        for (0..num_tables) |hi| {
            if (!tagEq(&entries[hi].tag, "head") or entries[hi].dropped or entryLen(&entries[hi]) < 52) continue;
            const fmt = headGlyfFormat(entries, num_tables, coll_fonts, coll_count, hi) orelse continue;
            if (entries[hi].emit and table_offsets[hi] + 52 <= out.len) put16(out.ptr.?, table_offsets[hi] + 50, fmt);
            if (head_idx_opt != null and head_idx_opt.? == hi) {
                for (0..coll_count) |i| {
                    if (head_copy_offsets[i] == 0) continue;
                    var copy_fmt = fmt;
                    if (coll_fonts) |fonts| {
                        for (0..fonts[i].count) |fj| {
                            const idx = fonts[i].indices.?[fj];
                            if (tagEq(&entries[idx].tag, "glyf") and entries[idx].glyf_format >= 0) copy_fmt = @intCast(entries[idx].glyf_format);
                        }
                    }
                    if (head_copy_offsets[i] + 52 <= out.len) put16(out.ptr.?, head_copy_offsets[i] + 50, copy_fmt);
                }
            }
        }
    }
    if (coll_fonts == null) {
        if (head_idx_opt) |hi| {
            if (!entries[hi].dropped and entryLen(&entries[hi]) >= 12) {
                const head_off = table_offsets[hi];
                put32(out.ptr.?, head_off + 8, 0);
                const sum = tableChecksum(out.ptr.?, out.len);
                put32(out.ptr.?, head_off + 8, 0xB1B0AFBA -% sum);
            }
        }
    } else if (coll_fonts) |fonts| {
        var font_offset: usize = 12 + coll_count * 4;
        for (0..coll_count) |i| {
            var kept: usize = 0;
            for (0..fonts[i].count) |j| {
                if (!entries[fonts[i].indices.?[j]].dropped) kept += 1;
            }
            if (head_copy_offsets[i] != 0) {
                if (head_copy_offsets[i] + 12 > out.len or font_offset > out.len or 12 + kept * 16 > out.len - font_offset) return abi.ERR_PARSE;
                put32(out.ptr.?, head_copy_offsets[i] + 8, 0);
                var sum: u32 = tableChecksum(out.ptr.? + font_offset, 12 + kept * 16);
                for (0..kept) |k| {
                    const rec = font_offset + 12 + k * 16;
                    const table_off: usize = be32(out.ptr.?, rec + 8);
                    const table_len: usize = be32(out.ptr.?, rec + 12);
                    if (table_off > out.len or table_len > out.len - table_off) return abi.ERR_PARSE;
                    if (table_len > 0) sum +%= tableChecksum(out.ptr.? + table_off, table_len);
                }
                put32(out.ptr.?, head_copy_offsets[i] + 8, 0xB1B0AFBA -% sum);
            }
            font_offset += 12 + kept * 16;
        }
    }
    od.* = out.ptr;
    ol.* = out.len;
    return abi.OK;
}

fn woff2HeaderField(data: ?[*]const u8, len: usize, off: usize) ?u32 {
    const src = data orelse return null;
    if (len < 48) return null;
    if (src[0] != 'w' or src[1] != 'O' or src[2] != 'F' or src[3] != '2') return null;
    if (be32(src, 8) != len) return null;
    if (be16(src, 14) != 0 or be16(src, 12) == 0 or be16(src, 12) > 1024) return null;
    return be32(src, off);
}
export fn if_font_woff2_info(data: ?[*]const u8, len: usize, flavor_out: ?*u32, num_tables_out: ?*u32, major_out: ?*u32, minor_out: ?*u32) callconv(.c) c_int {
    const src = data orelse return abi.ERR_INVALID;
    if (woff2HeaderField(data, len, 4) == null) return abi.ERR_PARSE;
    if (be16(src, 14) != 0 or be16(src, 12) == 0 or be16(src, 12) > 1024) return abi.ERR_PARSE;
    if (flavor_out) |o| o.* = be32(src, 4);
    if (num_tables_out) |o| o.* = be16(src, 12);
    if (major_out) |o| o.* = be16(src, 24);
    if (minor_out) |o| o.* = be16(src, 26);
    return abi.OK;
}
export fn if_font_woff2_metadata(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const src = data orelse return abi.ERR_INVALID;
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    od.* = null;
    ol.* = 0;
    const meta_offset = woff2HeaderField(data, len, 28) orelse return abi.ERR_PARSE;
    const meta_length = be32(src, 32);
    const meta_orig_length = be32(src, 36);
    if (meta_length == 0) return abi.ERR_NOT_FOUND;
    if (meta_orig_length == 0 or meta_orig_length > 16 * 1024 * 1024) return abi.ERR_PARSE;
    if (meta_offset < 48 or meta_offset > len or meta_length > len - meta_offset) return abi.ERR_PARSE;
    if (meta_offset + meta_length != len and !(be32(src, 44) > 0 and be32(src, 44) <= len and be32(src, 40) <= len - be32(src, 44) and meta_offset + meta_length == be32(src, 40) and be32(src, 40) + be32(src, 44) == len)) return abi.ERR_PARSE;
    var inflated: ?[*]u8 = null;
    var inflated_len: usize = 0;
    if (if_brotli_decompress_limited(src + meta_offset, meta_length, meta_orig_length, &inflated, &inflated_len) == 0) {
        if (inflated_len != meta_orig_length) {
            c.free(@ptrCast(inflated));
            return abi.ERR_PARSE;
        }
        od.* = inflated;
        ol.* = inflated_len;
        return abi.OK;
    }
    c.free(@ptrCast(inflated));
    return abi.ERR_PARSE;
}
export fn if_font_woff2_private_data(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const src = data orelse return abi.ERR_INVALID;
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    od.* = null;
    ol.* = 0;
    const priv_offset = woff2HeaderField(data, len, 40) orelse return abi.ERR_PARSE;
    const priv_length = be32(src, 44);
    if (priv_length == 0) return abi.ERR_NOT_FOUND;
    if (priv_offset < 48 or priv_offset > len or priv_length > len - priv_offset) return abi.ERR_PARSE;
    if (priv_offset + priv_length != len) return abi.ERR_PARSE;
    if (be32(src, 32) > 0 and be32(src, 32) <= len and be32(src, 28) <= len - be32(src, 32) and priv_offset < be32(src, 28) + be32(src, 32)) return abi.ERR_PARSE;
    const raw = c.malloc(priv_length) orelse return abi.ERR_OOM;
    const dst: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(dst, src + priv_offset, priv_length);
    od.* = dst;
    ol.* = priv_length;
    return abi.OK;
}
