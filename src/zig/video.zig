const abi = @import("abi.zig");
const c = abi.c;
fn rd16be(d: [*]const u8, off: usize) u32 {
    return (@as(u32, d[off]) << 8) | d[off + 1];
}
fn rd32be(d: [*]const u8, off: usize) u32 {
    return (@as(u32, d[off]) << 24) | (@as(u32, d[off + 1]) << 16) | (@as(u32, d[off + 2]) << 8) | d[off + 3];
}
fn rd64be(d: [*]const u8, off: usize) u64 {
    return (@as(u64, rd32be(d, off)) << 32) | rd32be(d, off + 4);
}
fn tagEq(d: [*]const u8, off: usize, tag: *const [4]u8) bool {
    return d[off] == tag[0] and d[off + 1] == tag[1] and d[off + 2] == tag[2] and d[off + 3] == tag[3];
}
const Mp4Info = extern struct { major_brand: [8]u8, minor_version: u32, duration_ms: u64, timescale: u32, box_count: usize, track_count: usize, has_moov: bool, has_mdat: bool, has_mvhd: bool };
const Mp4Track = extern struct { track_id: c_int, handler: c_int, codec: [8]u8, width: c_int, height: c_int, timescale: u32, duration: u64, sample_count: usize, sample_bytes: u64, first_sample_offset: u64, first_sample_size: u32, channels: c_int, sample_rate: c_int, has_avcc: bool, has_hvcc: bool, has_esds: bool };
const Mp4Ctx = struct {
    data: [*]const u8,
    len: usize,
    info: *Mp4Info,
    tracks: ?[*]Mp4Track,
    track_cap: usize,
    cur_track: ?*Mp4Track,
    ok: bool,
};
fn mp4SampleSizeAt(ctx: *Mp4Ctx, stsz_off: usize, stsz_len: usize, idx: usize) u32 {
    const d = ctx.data;
    if (stsz_len < 20) return 0;
    const uniform = rd32be(d, stsz_off + 12);
    if (uniform != 0) return uniform;
    if (stsz_off + 20 + idx * 4 + 4 > stsz_off + stsz_len) return 0;
    return rd32be(d, stsz_off + 20 + idx * 4);
}
fn mp4Walk(ctx: *Mp4Ctx, start: usize, end: usize, depth: u32) void {
    if (depth > 12) return;
    const d = ctx.data;
    var pos = start;
    while (pos + 8 <= end and pos + 8 <= ctx.len) {
        var size: u64 = rd32be(d, pos);
        var hdr: usize = 8;
        if (size == 1) {
            if (pos + 16 > end) return;
            size = rd64be(d, pos + 8);
            hdr = 16;
        } else if (size == 0) {
            size = end - pos;
        }
        if (size < hdr or pos + size > end or pos + size > ctx.len) {
            ctx.ok = false;
            return;
        }
        const box_end = pos + @as(usize, @intCast(size));
        const body = pos + hdr;
        const body_len = box_end - body;
        ctx.info.box_count += 1;
        if (tagEq(d, pos + 4, "ftyp") or tagEq(d, pos + 4, "styp")) {
            if (body_len >= 8) {
                _ = c.memcpy(&ctx.info.major_brand, d + body, 4);
                ctx.info.major_brand[4] = 0;
                ctx.info.minor_version = rd32be(d, body + 4);
            }
        } else if (tagEq(d, pos + 4, "moov")) {
            ctx.info.has_moov = true;
            mp4Walk(ctx, body, box_end, depth + 1);
        } else if (tagEq(d, pos + 4, "mdat")) {
            ctx.info.has_mdat = true;
        } else if (tagEq(d, pos + 4, "mvhd")) {
            ctx.info.has_mvhd = true;
            if (body_len >= 20) {
                const version = d[body];
                if (version == 1 and body_len >= 32) {
                    ctx.info.timescale = rd32be(d, body + 20);
                    const dur = rd64be(d, body + 24);
                    if (ctx.info.timescale > 0) ctx.info.duration_ms = dur * 1000 / ctx.info.timescale;
                } else if (version == 0) {
                    ctx.info.timescale = rd32be(d, body + 12);
                    const dur = rd32be(d, body + 16);
                    if (ctx.info.timescale > 0) ctx.info.duration_ms = @as(u64, dur) * 1000 / ctx.info.timescale;
                }
            }
        } else if (tagEq(d, pos + 4, "trak")) {
            const saved = ctx.cur_track;
            var track_storage: Mp4Track = undefined;
            _ = c.memset(@ptrCast(&track_storage), 0, @sizeOf(Mp4Track));
            if (ctx.tracks != null and ctx.info.track_count < ctx.track_cap) {
                ctx.cur_track = &ctx.tracks.?[ctx.info.track_count];
                _ = c.memset(@ptrCast(ctx.cur_track.?), 0, @sizeOf(Mp4Track));
            } else {
                ctx.cur_track = &track_storage;
            }
            ctx.info.track_count += 1;
            mp4Walk(ctx, body, box_end, depth + 1);
            ctx.cur_track = saved;
        } else if (tagEq(d, pos + 4, "mdia") or tagEq(d, pos + 4, "minf") or tagEq(d, pos + 4, "stbl") or tagEq(d, pos + 4, "edts") or tagEq(d, pos + 4, "dinf")) {
            mp4Walk(ctx, body, box_end, depth + 1);
        } else if (tagEq(d, pos + 4, "tkhd")) {
            if (ctx.cur_track) |tr| {
                if (body_len >= 24) {
                    const version = d[body];
                    if (version == 1 and body_len >= 36) {
                        tr.track_id = @intCast(rd32be(d, body + 20));
                    } else if (version == 0) {
                        tr.track_id = @intCast(rd32be(d, body + 12));
                    }
                }
                if (body_len >= 8) {
                    tr.width = @intCast(rd32be(d, box_end - 8) >> 16);
                    tr.height = @intCast(rd32be(d, box_end - 4) >> 16);
                }
            }
        } else if (tagEq(d, pos + 4, "mdhd")) {
            if (ctx.cur_track) |tr| {
                if (body_len >= 20) {
                    const version = d[body];
                    if (version == 1 and body_len >= 32) {
                        tr.timescale = rd32be(d, body + 20);
                        tr.duration = rd64be(d, body + 24);
                    } else if (version == 0) {
                        tr.timescale = rd32be(d, body + 12);
                        tr.duration = rd32be(d, body + 16);
                    }
                }
            }
        } else if (tagEq(d, pos + 4, "hdlr")) {
            if (ctx.cur_track) |tr| {
                if (body_len >= 12) {
                    tr.handler = @bitCast(rd32be(d, body + 8));
                }
            }
        } else if (tagEq(d, pos + 4, "stsd")) {
            if (ctx.cur_track) |tr| {
                if (body_len >= 16) {
                    const entry_count = rd32be(d, body + 4);
                    if (entry_count >= 1 and body + 16 <= box_end) {
                        const entry_size = rd32be(d, body + 8);
                        const entry = body + 8;
                        if (entry_size >= 8 and entry + entry_size <= box_end) {
                            _ = c.memcpy(&tr.codec, d + entry + 4, 4);
                            tr.codec[4] = 0;
                            const is_video = tr.handler == @as(c_int, @bitCast(@as(u32, 0x76696465)));
                            const is_audio = tr.handler == @as(c_int, @bitCast(@as(u32, 0x736f756e)));
                            if (is_video and entry_size >= 40) {
                                tr.width = @intCast(rd16be(d, entry + 32));
                                tr.height = @intCast(rd16be(d, entry + 34));
                            }
                            if (is_audio and entry_size >= 36) {
                                tr.channels = @intCast(rd16be(d, entry + 24));
                                tr.sample_rate = @intCast(rd32be(d, entry + 32) >> 16);
                            }
                            var child = entry + 8;
                            if (is_video) child = entry + 86;
                            if (is_audio) child = entry + 36;
                            while (child + 8 <= entry + entry_size) {
                                const csize = rd32be(d, child);
                                if (csize < 8 or child + csize > entry + entry_size) break;
                                if (tagEq(d, child + 4, "avcC")) tr.has_avcc = true;
                                if (tagEq(d, child + 4, "hvcC")) tr.has_hvcc = true;
                                if (tagEq(d, child + 4, "esds")) tr.has_esds = true;
                                child += csize;
                            }
                        }
                    }
                }
            }
        } else if (tagEq(d, pos + 4, "stsz")) {
            if (ctx.cur_track) |tr| {
                if (body_len >= 12) {
                    const uniform = rd32be(d, body + 4);
                    const count = rd32be(d, body + 8);
                    if (count <= 100000000) {
                        tr.sample_count = count;
                        if (uniform != 0) {
                            tr.sample_bytes = @as(u64, uniform) * count;
                            tr.first_sample_size = uniform;
                        } else {
                            var total: u64 = 0;
                            var i: usize = 0;
                            const avail = if (body_len >= 12) (body_len - 12) / 4 else 0;
                            const n = if (count < avail) count else avail;
                            while (i < n) : (i += 1) {
                                const s = rd32be(d, body + 12 + i * 4);
                                total += s;
                                if (i == 0) tr.first_sample_size = s;
                            }
                            tr.sample_bytes = total;
                        }
                    }
                }
            }
        } else if (tagEq(d, pos + 4, "stco")) {
            if (ctx.cur_track) |tr| {
                if (body_len >= 8 and rd32be(d, body + 4) >= 1 and body_len >= 12) {
                    tr.first_sample_offset = rd32be(d, body + 8);
                }
            }
        } else if (tagEq(d, pos + 4, "co64")) {
            if (ctx.cur_track) |tr| {
                if (body_len >= 8 and rd32be(d, body + 4) >= 1 and body_len >= 16) {
                    tr.first_sample_offset = rd64be(d, body + 8);
                }
            }
        }
        pos = box_end;
    }
}
export fn if_mp4_parse(data: ?[*]const u8, len: usize, info: ?*Mp4Info, tracks: ?[*]Mp4Track, track_cap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(inf), 0, @sizeOf(Mp4Info));
    if (len < 8) return abi.ERR_PARSE;
    var ctx = Mp4Ctx{ .data = d, .len = len, .info = inf, .tracks = tracks, .track_cap = track_cap, .cur_track = null, .ok = true };
    mp4Walk(&ctx, 0, len, 0);
    if (inf.box_count == 0) return abi.ERR_PARSE;
    if (!ctx.ok and !inf.has_moov) return abi.ERR_PARSE;
    return abi.OK;
}
const Mp4Tables = struct {
    stsz_off: usize,
    stsz_len: usize,
    stsc_off: usize,
    stsc_len: usize,
    stco_off: usize,
    stco_len: usize,
    stco64: bool,
    stts_off: usize,
    stts_len: usize,
    found: bool,
};
fn mp4FindTables(d: [*]const u8, len: usize, track_index: usize) Mp4Tables {
    var result = Mp4Tables{ .stsz_off = 0, .stsz_len = 0, .stsc_off = 0, .stsc_len = 0, .stco_off = 0, .stco_len = 0, .stco64 = false, .stts_off = 0, .stts_len = 0, .found = false };
    var track_seen: usize = 0;
    var stack_off: [16]usize = @splat(0);
    var stack_end: [16]usize = @splat(0);
    var stack_track: [16]i64 = @splat(-1);
    var depth: usize = 1;
    stack_off[0] = 0;
    stack_end[0] = len;
    while (depth > 0) {
        const pos = stack_off[depth - 1];
        const end = stack_end[depth - 1];
        if (pos + 8 > end or pos + 8 > len) {
            depth -= 1;
            continue;
        }
        var size: u64 = rd32be(d, pos);
        var hdr: usize = 8;
        if (size == 1) {
            if (pos + 16 > end) {
                depth -= 1;
                continue;
            }
            size = rd64be(d, pos + 8);
            hdr = 16;
        } else if (size == 0) {
            size = end - pos;
        }
        if (size < hdr or pos + size > end or pos + size > len) {
            depth -= 1;
            continue;
        }
        const box_end = pos + @as(usize, @intCast(size));
        stack_off[depth - 1] = box_end;
        const cur_track = stack_track[depth - 1];
        const is_container = tagEq(d, pos + 4, "moov") or tagEq(d, pos + 4, "trak") or tagEq(d, pos + 4, "mdia") or tagEq(d, pos + 4, "minf") or tagEq(d, pos + 4, "stbl") or tagEq(d, pos + 4, "edts");
        if (is_container and depth < 16) {
            var child_track = cur_track;
            if (tagEq(d, pos + 4, "trak")) {
                child_track = @intCast(track_seen);
                track_seen += 1;
            }
            stack_off[depth] = pos + hdr;
            stack_end[depth] = box_end;
            stack_track[depth] = child_track;
            depth += 1;
            continue;
        }
        if (cur_track >= 0 and @as(usize, @intCast(cur_track)) == track_index) {
            if (tagEq(d, pos + 4, "stsz")) {
                result.stsz_off = pos;
                result.stsz_len = @intCast(size);
                result.found = true;
            } else if (tagEq(d, pos + 4, "stsc")) {
                result.stsc_off = pos;
                result.stsc_len = @intCast(size);
            } else if (tagEq(d, pos + 4, "stco")) {
                result.stco_off = pos;
                result.stco_len = @intCast(size);
                result.stco64 = false;
            } else if (tagEq(d, pos + 4, "co64")) {
                result.stco_off = pos;
                result.stco_len = @intCast(size);
                result.stco64 = true;
            } else if (tagEq(d, pos + 4, "stts")) {
                result.stts_off = pos;
                result.stts_len = @intCast(size);
            }
        }
    }
    return result;
}
export fn if_mp4_sample(data: ?[*]const u8, len: usize, track_index: usize, sample_index: usize, out: ?*?[*]const u8, out_len: ?*usize, pts: ?*u64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const op = out orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    op.* = null;
    ol.* = 0;
    if (pts) |p| p.* = 0;
    const tables = mp4FindTables(d, len, track_index);
    if (!tables.found or tables.stsc_len == 0 or tables.stco_len == 0) return abi.ERR_NOT_FOUND;
    if (tables.stsz_len < 20) return abi.ERR_PARSE;
    const sample_count = rd32be(d, tables.stsz_off + 16);
    if (sample_index >= sample_count) return abi.ERR_NOT_FOUND;
    const sample_size = mp4SampleSizeAt(@constCast(&Mp4Ctx{ .data = d, .len = len, .info = undefined, .tracks = null, .track_cap = 0, .cur_track = null, .ok = true }), tables.stsz_off, tables.stsz_len, sample_index);
    if (tables.stsc_len < 16) return abi.ERR_PARSE;
    const stsc_count = rd32be(d, tables.stsc_off + 12);
    if (tables.stco_len < 16) return abi.ERR_PARSE;
    const chunk_count = rd32be(d, tables.stco_off + 12);
    var chunk_index: usize = 0;
    var sample_in_chunk: usize = 0;
    var remaining = sample_index;
    var entry: usize = 0;
    var resolved = false;
    while (entry < stsc_count) : (entry += 1) {
        const eoff = tables.stsc_off + 16 + entry * 12;
        if (eoff + 12 > tables.stsc_off + tables.stsc_len) return abi.ERR_PARSE;
        const first_chunk = rd32be(d, eoff);
        const samples_per_chunk = rd32be(d, eoff + 4);
        if (first_chunk == 0 or samples_per_chunk == 0) return abi.ERR_PARSE;
        var next_first: u64 = chunk_count + 1;
        if (entry + 1 < stsc_count) {
            const noff = tables.stsc_off + 16 + (entry + 1) * 12;
            if (noff + 4 <= tables.stsc_off + tables.stsc_len) next_first = rd32be(d, noff);
        }
        if (next_first <= first_chunk) return abi.ERR_PARSE;
        const chunks_here = next_first - first_chunk;
        const samples_here = chunks_here * samples_per_chunk;
        if (remaining < samples_here) {
            chunk_index = (first_chunk - 1) + remaining / samples_per_chunk;
            sample_in_chunk = remaining % samples_per_chunk;
            resolved = true;
            break;
        }
        remaining -= @intCast(samples_here);
    }
    if (!resolved or chunk_index >= chunk_count) return abi.ERR_PARSE;
    var offset: u64 = 0;
    if (tables.stco64) {
        const coff = tables.stco_off + 16 + chunk_index * 8;
        if (coff + 8 > tables.stco_off + tables.stco_len) return abi.ERR_PARSE;
        offset = rd64be(d, coff);
    } else {
        const coff = tables.stco_off + 16 + chunk_index * 4;
        if (coff + 4 > tables.stco_off + tables.stco_len) return abi.ERR_PARSE;
        offset = rd32be(d, coff);
    }
    var k: usize = 0;
    while (k < sample_in_chunk) : (k += 1) {
        offset += mp4SampleSizeAt(@constCast(&Mp4Ctx{ .data = d, .len = len, .info = undefined, .tracks = null, .track_cap = 0, .cur_track = null, .ok = true }), tables.stsz_off, tables.stsz_len, sample_index - sample_in_chunk + k);
    }
    if (offset + sample_size > len) return abi.ERR_PARSE;
    op.* = d + @as(usize, @intCast(offset));
    ol.* = sample_size;
    if (pts != null and tables.stts_len >= 16) {
        const stts_count = rd32be(d, tables.stts_off + 12);
        var acc: u64 = 0;
        var left = sample_index;
        var e: usize = 0;
        while (e < stts_count) : (e += 1) {
            const eoff = tables.stts_off + 16 + e * 8;
            if (eoff + 8 > tables.stts_off + tables.stts_len) break;
            const cnt = rd32be(d, eoff);
            const delta = rd32be(d, eoff + 4);
            if (left < cnt) {
                acc += @as(u64, left) * delta;
                left = 0;
                break;
            }
            acc += @as(u64, cnt) * delta;
            left -= cnt;
        }
        pts.?.* = acc;
    }
    return abi.OK;
}
const WebmInfo = extern struct { doc_type: [16]u8, doc_version: c_int, duration_ms: u64, track_count: usize, cluster_count: usize, block_count: usize, simple_block_count: usize, has_seek_head: bool, has_cues: bool };
const WebmTrack = extern struct { number: u64, type: c_int, codec: [32]u8, width: c_int, height: c_int, channels: c_int, sample_rate: c_int, default_duration_ns: u64, codec_private_len: usize };
const EbmlElem = struct { id: u32, header_len: usize, size: u64, unknown_size: bool, body_off: usize, total_len: usize };
fn ebmlReadId(d: [*]const u8, len: usize, pos: usize, id: *u32) usize {
    if (pos >= len) return 0;
    const first = d[pos];
    var width: usize = 0;
    if ((first & 0x80) != 0) {
        width = 1;
    } else if ((first & 0x40) != 0) {
        width = 2;
    } else if ((first & 0x20) != 0) {
        width = 3;
    } else if ((first & 0x10) != 0) {
        width = 4;
    } else {
        return 0;
    }
    if (pos + width > len) return 0;
    var v: u32 = 0;
    var i: usize = 0;
    while (i < width) : (i += 1) v = (v << 8) | d[pos + i];
    id.* = v;
    return width;
}
fn ebmlReadSize(d: [*]const u8, len: usize, pos: usize, size: *u64, unknown: *bool) usize {
    if (pos >= len) return 0;
    const first = d[pos];
    var width: usize = 0;
    var mask: u8 = 0x80;
    while (width < 8) : (width += 1) {
        if ((first & mask) != 0) break;
        mask >>= 1;
    }
    if (width >= 8) return 0;
    width += 1;
    if (pos + width > len) return 0;
    var v: u64 = first & (mask - 1);
    var i: usize = 1;
    while (i < width) : (i += 1) v = (v << 8) | d[pos + i];
    const all_ones = (@as(u64, 1) << @intCast(7 * width)) - 1;
    unknown.* = v == all_ones;
    size.* = v;
    return width;
}
fn ebmlParse(d: [*]const u8, len: usize, pos: usize, end: usize, elem: *EbmlElem) bool {
    var id: u32 = 0;
    const id_len = ebmlReadId(d, len, pos, &id);
    if (id_len == 0) return false;
    var size: u64 = 0;
    var unknown = false;
    const size_len = ebmlReadSize(d, len, pos + id_len, &size, &unknown);
    if (size_len == 0) return false;
    elem.id = id;
    elem.header_len = id_len + size_len;
    elem.size = size;
    elem.unknown_size = unknown;
    elem.body_off = pos + elem.header_len;
    if (unknown) {
        elem.total_len = end - pos;
    } else if (size > end - elem.body_off) {
        if (!webmIsMaster(id)) return false;
        elem.total_len = end - pos;
    } else {
        elem.total_len = elem.header_len + @as(usize, @intCast(size));
    }
    return true;
}
fn ebmlUint(d: [*]const u8, off: usize, size: usize) u64 {
    var v: u64 = 0;
    var i: usize = 0;
    while (i < size and i < 8) : (i += 1) v = (v << 8) | d[off + i];
    return v;
}
fn ebmlFloat(d: [*]const u8, off: usize, size: usize) f64 {
    if (size == 4) {
        const bits = rd32be(d, off);
        const f: f32 = @bitCast(bits);
        return f;
    }
    if (size == 8) {
        const bits = rd64be(d, off);
        return @bitCast(bits);
    }
    return 0;
}
const WebmBlockEntry = struct {
    off: usize = 0,
    len: usize = 0,
    track: u64 = 0,
    timecode: i64 = 0,
    keyframe: bool = false,
};
const WebmCtx = struct {
    data: [*]const u8,
    len: usize,
    info: *WebmInfo,
    tracks: ?[*]WebmTrack,
    track_cap: usize,
    cur_track: ?*WebmTrack,
    timecode_scale: u64,
    duration_value: f64,
    block_target: i64,
    block_found: bool,
    block_track: u64,
    block_timecode: i64,
    block_off: usize,
    block_len: usize,
    block_keyframe: bool,
    block_counter: usize,
    frame_counter: usize = 0,
    cluster_timestamp: i64,
    seek_track: u64 = 0,
    seek_target_ms: i64 = 0,
    seek_best_index: i64 = -1,
    seek_best_ms: i64 = 0,
    collect: ?[*]WebmBlockEntry = null,
    collect_len: usize = 0,
    collect_cap: usize = 0,
    collect_limit: usize = 0,
    collect_oom: bool = false,
    collect_truncated: bool = false,
    parse_incomplete: bool = false,
};
fn webmIsMaster(id: u32) bool {
    return id == 0x1a45dfa3 or id == 0x18538067 or id == 0x114d9b74 or id == 0x1549a966 or id == 0x1654ae6b or id == 0xae or id == 0xe0 or id == 0xe1 or id == 0x1f43b675 or id == 0xa0 or id == 0x1c53bb6b or id == 0x1941a469 or id == 0x1254c367 or id == 0x7373;
}
fn ebmlUintClamp(d: [*]const u8, off: usize, size: usize, hi: u64) u64 {
    const v = ebmlUint(d, off, size);
    return if (v > hi) hi else v;
}
fn ebmlMsClamp(v: f64) i64 {
    if (!(v == v)) return 0;
    if (v >= 9007199254740992.0) return 9007199254740992;
    if (v <= -9007199254740992.0) return -9007199254740992;
    return @intFromFloat(v);
}

fn webmBlockEntry(ctx: *WebmCtx, body: usize, elem_end: usize, out: *WebmBlockEntry) bool {
    const d = ctx.data;
    var track_no: u64 = 0;
    var unknown = false;
    const vint_len = ebmlReadSize(d, ctx.len, body, &track_no, &unknown);
    if (vint_len == 0 or body + vint_len + 3 > elem_end) return false;
    const tc_raw = rd16be(d, body + vint_len);
    const tc_rel: i64 = if (tc_raw >= 32768) @as(i64, tc_raw) - 65536 else tc_raw;
    const tc_units = ctx.cluster_timestamp + tc_rel;
    out.track = track_no;
    out.timecode = ebmlMsClamp(@as(f64, @floatFromInt(tc_units)) * @as(f64, @floatFromInt(ctx.timecode_scale)) / 1000000.0);
    const flags = d[body + vint_len + 2];
    out.keyframe = (flags & 0x80) != 0;
    var payload = body + vint_len + 3;
    const lace_type = (flags >> 1) & 3;
    if (lace_type != 0 and payload < elem_end) {
        const lace_count: usize = @as(usize, d[payload]) + 1;
        payload += 1;
        if (lace_type == 1) {
            var lace_size: usize = 0;
            var lp = payload;
            var lace_headers: usize = 0;
            var headers_ok = true;
            while (lace_headers + 1 < lace_count) : (lace_headers += 1) {
                var this_size: usize = 0;
                while (true) {
                    if (lp >= elem_end) {
                        headers_ok = false;
                        break;
                    }
                    const lb = d[lp];
                    lp += 1;
                    this_size += lb;
                    if (lb < 255) break;
                }
                if (!headers_ok) break;
                if (lace_headers == 0) lace_size = this_size;
            }
            if (headers_ok and lp + lace_size <= elem_end) {
                out.off = lp;
                out.len = lace_size;
                return true;
            }
            return false;
        } else if (lace_type == 2) {
            if (lace_count > 0 and elem_end > payload) {
                out.off = payload;
                out.len = (elem_end - payload) / lace_count;
                return true;
            }
            return false;
        } else {
            var lace_size: u64 = 0;
            var lu = false;
            const ll = ebmlReadSize(d, ctx.len, payload, &lace_size, &lu);
            if (ll > 0 and payload + ll + lace_size <= elem_end) {
                out.off = payload + ll;
                out.len = @intCast(lace_size);
                return true;
            }
            return false;
        }
    }
    out.off = payload;
    out.len = elem_end - payload;
    return true;
}
fn webmCollectPush(ctx: *WebmCtx, entry: WebmBlockEntry) void {
    if (ctx.collect_limit == 0 or ctx.collect_oom) return;
    if (ctx.collect_len >= ctx.collect_limit) {
        ctx.collect_truncated = true;
        return;
    }
    if (ctx.collect_len >= ctx.collect_cap) {
        var new_cap = if (ctx.collect_cap == 0) 64 else ctx.collect_cap * 2;
        if (new_cap > ctx.collect_limit) new_cap = ctx.collect_limit;
        const raw = c.realloc(@ptrCast(ctx.collect), new_cap * @sizeOf(WebmBlockEntry));
        if (raw) |r| {
            ctx.collect = @ptrCast(@alignCast(r));
            ctx.collect_cap = new_cap;
        } else {
            ctx.collect_oom = true;
            return;
        }
    }
    if (ctx.collect) |col| {
        col[ctx.collect_len] = entry;
        ctx.collect_len += 1;
    }
}
fn webmCollectBlockFrames(ctx: *WebmCtx, body: usize, elem_end: usize) void {
    var first = WebmBlockEntry{};
    if (!webmBlockEntry(ctx, body, elem_end, &first)) {
        webmCollectPush(ctx, WebmBlockEntry{});
        return;
    }
    const d = ctx.data;
    var track_no: u64 = 0;
    var unknown = false;
    const vint_len = ebmlReadSize(d, ctx.len, body, &track_no, &unknown);
    if (vint_len == 0 or body + vint_len + 3 > elem_end) {
        webmCollectPush(ctx, first);
        return;
    }
    const flags = d[body + vint_len + 2];
    const lace_type = (flags >> 1) & 3;
    var payload = body + vint_len + 3;
    if (lace_type == 0 or payload >= elem_end) {
        webmCollectPush(ctx, first);
        return;
    }
    const lace_count: usize = @as(usize, d[payload]) + 1;
    payload += 1;
    var sizes: [256]usize = @splat(0);
    var data_off = payload;
    var ok = true;
    if (lace_type == 1) {
        var lp = payload;
        var sum: usize = 0;
        for (0..lace_count - 1) |li| {
            var this_size: usize = 0;
            while (true) {
                if (lp >= elem_end) {
                    ok = false;
                    break;
                }
                const lb = d[lp];
                lp += 1;
                this_size += lb;
                if (this_size > elem_end) {
                    ok = false;
                    break;
                }
                if (lb < 255) break;
            }
            if (!ok) break;
            sizes[li] = this_size;
            sum += this_size;
            if (sum > elem_end) ok = false;
        }
        data_off = lp;
        if (ok) {
            if (data_off > elem_end or sum > elem_end - data_off) ok = false else sizes[lace_count - 1] = elem_end - data_off - sum;
        }
    } else if (lace_type == 2) {
        if (elem_end <= payload) {
            ok = false;
        } else {
            const each = (elem_end - payload) / lace_count;
            for (0..lace_count) |li| sizes[li] = each;
            sizes[lace_count - 1] = elem_end - payload - each * (lace_count - 1);
            data_off = payload;
        }
    } else {
        var lp = payload;
        var sum: i64 = 0;
        var prev: i64 = 0;
        for (0..lace_count - 1) |li| {
            var v: u64 = 0;
            var lu = false;
            const ll = ebmlReadSize(d, ctx.len, lp, &v, &lu);
            if (ll == 0 or lp + ll > elem_end) {
                ok = false;
                break;
            }
            lp += ll;
            var cur: i64 = 0;
            if (li == 0) {
                if (v > 268435456) ok = false;
                cur = @intCast(@min(v, 268435456));
            } else {
                const width_bits: u6 = @intCast(7 * ll - 1);
                const bias: i64 = (@as(i64, 1) << width_bits) - 1;
                cur = prev + (@as(i64, @intCast(@min(v, 268435456))) - bias);
            }
            if (cur < 0 or cur > 268435456) ok = false;
            if (!ok) break;
            sizes[li] = @intCast(cur);
            sum += cur;
            prev = cur;
        }
        data_off = lp;
        if (ok) {
            if (data_off > elem_end or sum < 0 or @as(u64, @intCast(sum)) > elem_end - data_off) ok = false else sizes[lace_count - 1] = elem_end - data_off - @as(usize, @intCast(sum));
        }
    }
    if (!ok) {
        webmCollectPush(ctx, WebmBlockEntry{});
        return;
    }
    var off = data_off;
    for (0..lace_count) |li| {
        var entry = first;
        entry.off = off;
        entry.len = sizes[li];
        if (li > 0) entry.keyframe = false;
        webmCollectPush(ctx, entry);
        off += sizes[li];
    }
}
fn webmCollectBlocks(d: [*]const u8, len: usize, limit: usize, out_len: *usize) ?[*]WebmBlockEntry {
    var info: WebmInfo = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(WebmInfo));
    var ctx = WebmCtx{ .data = d, .len = len, .info = &info, .tracks = null, .track_cap = 0, .cur_track = null, .timecode_scale = 1000000, .duration_value = 0, .block_target = -1, .block_found = false, .block_track = 0, .block_timecode = 0, .block_off = 0, .block_len = 0, .block_keyframe = false, .block_counter = 0, .cluster_timestamp = 0 };
    ctx.collect_limit = limit;
    ctx.collect_cap = 0;
    ctx.collect = @ptrCast(@alignCast(c.malloc(@sizeOf(WebmBlockEntry)) orelse return null));
    ctx.collect_cap = 1;
    webmWalk(&ctx, 0, len, 0);
    if (ctx.collect_oom) {
        c.free(@ptrCast(ctx.collect));
        return null;
    }
    out_len.* = ctx.collect_len;
    return ctx.collect;
}
fn webmCollectResume(d: [*]const u8, len: usize, limit: usize, start: usize, table: ?[*]WebmBlockEntry, table_len: usize, table_cap: usize, timecode_scale: u64, cluster_timestamp: i64, out_len: *usize, out_cap: *usize, out_timecode: *u64, out_cluster: *i64, out_clean: *bool, out_truncated: *bool, out_oom: *bool) ?[*]WebmBlockEntry {
    var info: WebmInfo = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(WebmInfo));
    var ctx = WebmCtx{ .data = d, .len = len, .info = &info, .tracks = null, .track_cap = 0, .cur_track = null, .timecode_scale = if (timecode_scale == 0) 1000000 else timecode_scale, .duration_value = 0, .block_target = -1, .block_found = false, .block_track = 0, .block_timecode = 0, .block_off = 0, .block_len = 0, .block_keyframe = false, .block_counter = 0, .cluster_timestamp = cluster_timestamp };
    ctx.collect_limit = limit;
    ctx.collect = table;
    ctx.collect_len = table_len;
    ctx.collect_cap = table_cap;
    if (ctx.collect == null) {
        ctx.collect = @ptrCast(@alignCast(c.malloc(@sizeOf(WebmBlockEntry)) orelse {
            out_oom.* = true;
            return null;
        }));
        ctx.collect_cap = 1;
        ctx.collect_len = 0;
    }
    webmWalk(&ctx, start, len, 0);
    out_len.* = ctx.collect_len;
    out_cap.* = ctx.collect_cap;
    out_timecode.* = ctx.timecode_scale;
    out_cluster.* = ctx.cluster_timestamp;
    out_clean.* = !ctx.parse_incomplete;
    out_truncated.* = ctx.collect_truncated;
    out_oom.* = ctx.collect_oom;
    return ctx.collect;
}
fn webmWalk(ctx: *WebmCtx, start: usize, end: usize, depth: u32) void {
    if (depth > 10) return;
    const d = ctx.data;
    var pos = start;
    while (pos < end) {
        if (ctx.block_found and ctx.seek_track == 0) return;
        if (ctx.collect_limit > 0 and ctx.collect_len >= ctx.collect_limit) {
            ctx.collect_truncated = true;
            return;
        }
        var elem: EbmlElem = undefined;
        if (!ebmlParse(d, ctx.len, pos, end, &elem)) {
            ctx.parse_incomplete = true;
            return;
        }
        const body = elem.body_off;
        const body_size: usize = if (elem.unknown_size) end - body else @intCast(elem.size);
        const elem_end = pos + elem.total_len;
        switch (elem.id) {
            0x4282 => {
                const take = if (body_size > 15) 15 else body_size;
                _ = c.memcpy(&ctx.info.doc_type, d + body, take);
                ctx.info.doc_type[take] = 0;
            },
            0x4287 => ctx.info.doc_version = @intCast(ebmlUintClamp(d, body, body_size, 2147483647)),
            0x114d9b74 => ctx.info.has_seek_head = true,
            0x1c53bb6b => ctx.info.has_cues = true,
            0x2ad7b1 => ctx.timecode_scale = ebmlUintClamp(d, body, body_size, 1000000000),
            0x4489 => ctx.duration_value = ebmlFloat(d, body, body_size),
            0xae => {
                var storage: WebmTrack = undefined;
                _ = c.memset(@ptrCast(&storage), 0, @sizeOf(WebmTrack));
                const saved = ctx.cur_track;
                if (ctx.tracks != null and ctx.info.track_count < ctx.track_cap) {
                    ctx.cur_track = &ctx.tracks.?[ctx.info.track_count];
                    _ = c.memset(@ptrCast(ctx.cur_track.?), 0, @sizeOf(WebmTrack));
                } else {
                    ctx.cur_track = &storage;
                }
                ctx.info.track_count += 1;
                webmWalk(ctx, body, elem_end, depth + 1);
                ctx.cur_track = saved;
                pos = elem_end;
                continue;
            },
            0xd7 => {
                if (ctx.cur_track) |tr| tr.number = ebmlUint(d, body, body_size);
            },
            0x83 => {
                if (ctx.cur_track) |tr| tr.type = @intCast(ebmlUintClamp(d, body, body_size, 255));
            },
            0x86 => {
                if (ctx.cur_track) |tr| {
                    const take = if (body_size > 31) 31 else body_size;
                    _ = c.memcpy(&tr.codec, d + body, take);
                    tr.codec[take] = 0;
                }
            },
            0x63a2 => {
                if (ctx.cur_track) |tr| tr.codec_private_len = body_size;
            },
            0x23e383 => {
                if (ctx.cur_track) |tr| tr.default_duration_ns = ebmlUint(d, body, body_size);
            },
            0xb0 => {
                if (ctx.cur_track) |tr| tr.width = @intCast(ebmlUintClamp(d, body, body_size, 1048576));
            },
            0xba => {
                if (ctx.cur_track) |tr| tr.height = @intCast(ebmlUintClamp(d, body, body_size, 1048576));
            },
            0x9f => {
                if (ctx.cur_track) |tr| tr.channels = @intCast(ebmlUintClamp(d, body, body_size, 255));
            },
            0xb5 => {
                if (ctx.cur_track) |tr| { const sr = ebmlFloat(d, body, body_size); tr.sample_rate = if (sr > 0 and sr <= 768000) @intFromFloat(sr) else 0; }
            },
            0x1f43b675 => ctx.info.cluster_count += 1,
            0xe7 => ctx.cluster_timestamp = @intCast(ebmlUintClamp(d, body, body_size, 9007199254740992)),
            0xa3, 0xa1 => {
                ctx.info.block_count += 1;
                if (elem.id == 0xa3) ctx.info.simple_block_count += 1;
                if (ctx.block_target >= 0 and ctx.block_counter == @as(usize, @intCast(ctx.block_target)) and !ctx.block_found) {
                    var entry = WebmBlockEntry{};
                    if (webmBlockEntry(ctx, body, elem_end, &entry)) {
                        ctx.block_track = entry.track;
                        ctx.block_timecode = entry.timecode;
                        ctx.block_keyframe = entry.keyframe;
                        ctx.block_off = entry.off;
                        ctx.block_len = entry.len;
                        ctx.block_found = true;
                    }
                }
                var lace_frames: usize = 1;
                {
                    var track_no0: u64 = 0;
                    var unknown0 = false;
                    const vl0 = ebmlReadSize(d, ctx.len, body, &track_no0, &unknown0);
                    if (vl0 > 0 and body + vl0 + 3 < elem_end) {
                        const fl0 = d[body + vl0 + 2];
                        if (((fl0 >> 1) & 3) != 0) lace_frames = @as(usize, d[body + vl0 + 3]) + 1;
                    }
                }
                if (ctx.collect_limit > 0 and ctx.collect_len < ctx.collect_limit and !ctx.collect_oom) {
                    webmCollectBlockFrames(ctx, body, elem_end);
                }
                if (ctx.seek_track != 0) {
                    var track_no: u64 = 0;
                    var unknown = false;
                    const vint_len = ebmlReadSize(d, ctx.len, body, &track_no, &unknown);
                    if (vint_len > 0 and track_no == ctx.seek_track and body + vint_len + 3 <= elem_end) {
                        const flags = d[body + vint_len + 2];
                        if ((flags & 0x80) != 0) {
                            const tc_raw = rd16be(d, body + vint_len);
                            const tc_rel: i64 = if (tc_raw >= 32768) @as(i64, tc_raw) - 65536 else tc_raw;
                            const tc_ms: i64 = ebmlMsClamp(@as(f64, @floatFromInt(ctx.cluster_timestamp + tc_rel)) * @as(f64, @floatFromInt(ctx.timecode_scale)) / 1000000.0);
                            if (tc_ms <= ctx.seek_target_ms and (ctx.seek_best_index < 0 or tc_ms >= ctx.seek_best_ms)) {
                                ctx.seek_best_index = @intCast(ctx.frame_counter);
                                ctx.seek_best_ms = tc_ms;
                            }
                        }
                    }
                }
                ctx.frame_counter += lace_frames;
                ctx.block_counter += 1;
            },
            else => {},
        }
        if (webmIsMaster(elem.id) and elem.id != 0xae) {
            webmWalk(ctx, body, elem_end, depth + 1);
        }
        pos = elem_end;
    }
}
fn webmRun(d: [*]const u8, len: usize, info: *WebmInfo, tracks: ?[*]WebmTrack, track_cap: usize, block_target: i64) WebmCtx {
    _ = c.memset(@ptrCast(info), 0, @sizeOf(WebmInfo));
    var ctx = WebmCtx{ .data = d, .len = len, .info = info, .tracks = tracks, .track_cap = track_cap, .cur_track = null, .timecode_scale = 1000000, .duration_value = 0, .block_target = block_target, .block_found = false, .block_track = 0, .block_timecode = 0, .block_off = 0, .block_len = 0, .block_keyframe = false, .block_counter = 0, .cluster_timestamp = 0 };
    webmWalk(&ctx, 0, len, 0);
    if (ctx.duration_value > 0 and ctx.timecode_scale > 0) {
        info.duration_ms = @intCast(@max(ebmlMsClamp(ctx.duration_value * @as(f64, @floatFromInt(ctx.timecode_scale)) / 1000000.0), 0));
    }
    return ctx;
}
export fn if_webm_parse(data: ?[*]const u8, len: usize, info: ?*WebmInfo, tracks: ?[*]WebmTrack, track_cap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    if (len < 4) return abi.ERR_PARSE;
    _ = webmRun(d, len, inf, tracks, track_cap, -1);
    if (inf.doc_type[0] == 0) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_webm_block(data: ?[*]const u8, len: usize, block_index: usize, track: ?*u64, timecode: ?*i64, out: ?*?[*]const u8, out_len: ?*usize, keyframe: ?*bool) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const op = out orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    op.* = null;
    ol.* = 0;
    var info: WebmInfo = undefined;
    const ctx = webmRun(d, len, &info, null, 0, @intCast(block_index));
    if (!ctx.block_found) return abi.ERR_NOT_FOUND;
    if (track) |tp| tp.* = ctx.block_track;
    if (timecode) |tp| tp.* = ctx.block_timecode;
    if (keyframe) |kp| kp.* = ctx.block_keyframe;
    op.* = d + ctx.block_off;
    ol.* = ctx.block_len;
    return abi.OK;
}
const VlcEntry = struct { len: u8, code: u32, total: u8, t1: u8 };
const coeff_token_table = [6][62]VlcEntry{
.{.{ .len = 1, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 6, .code = 5, .total = 1, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 1, .t1 = 1 }, .{ .len = 8, .code = 7, .total = 2, .t1 = 0 }, .{ .len = 6, .code = 4, .total = 2, .t1 = 1 }, .{ .len = 3, .code = 1, .total = 2, .t1 = 2 }, .{ .len = 9, .code = 7, .total = 3, .t1 = 0 }, .{ .len = 8, .code = 6, .total = 3, .t1 = 1 }, .{ .len = 7, .code = 5, .total = 3, .t1 = 2 }, .{ .len = 5, .code = 3, .total = 3, .t1 = 3 }, .{ .len = 10, .code = 7, .total = 4, .t1 = 0 }, .{ .len = 9, .code = 6, .total = 4, .t1 = 1 }, .{ .len = 8, .code = 5, .total = 4, .t1 = 2 }, .{ .len = 6, .code = 3, .total = 4, .t1 = 3 }, .{ .len = 11, .code = 7, .total = 5, .t1 = 0 }, .{ .len = 10, .code = 6, .total = 5, .t1 = 1 }, .{ .len = 9, .code = 5, .total = 5, .t1 = 2 }, .{ .len = 7, .code = 4, .total = 5, .t1 = 3 }, .{ .len = 13, .code = 15, .total = 6, .t1 = 0 }, .{ .len = 11, .code = 6, .total = 6, .t1 = 1 }, .{ .len = 10, .code = 5, .total = 6, .t1 = 2 }, .{ .len = 8, .code = 4, .total = 6, .t1 = 3 }, .{ .len = 13, .code = 11, .total = 7, .t1 = 0 }, .{ .len = 13, .code = 14, .total = 7, .t1 = 1 }, .{ .len = 11, .code = 5, .total = 7, .t1 = 2 }, .{ .len = 9, .code = 4, .total = 7, .t1 = 3 }, .{ .len = 13, .code = 8, .total = 8, .t1 = 0 }, .{ .len = 13, .code = 10, .total = 8, .t1 = 1 }, .{ .len = 13, .code = 13, .total = 8, .t1 = 2 }, .{ .len = 10, .code = 4, .total = 8, .t1 = 3 }, .{ .len = 14, .code = 15, .total = 9, .t1 = 0 }, .{ .len = 14, .code = 14, .total = 9, .t1 = 1 }, .{ .len = 13, .code = 9, .total = 9, .t1 = 2 }, .{ .len = 11, .code = 4, .total = 9, .t1 = 3 }, .{ .len = 14, .code = 11, .total = 10, .t1 = 0 }, .{ .len = 14, .code = 10, .total = 10, .t1 = 1 }, .{ .len = 14, .code = 13, .total = 10, .t1 = 2 }, .{ .len = 13, .code = 12, .total = 10, .t1 = 3 }, .{ .len = 15, .code = 15, .total = 11, .t1 = 0 }, .{ .len = 15, .code = 14, .total = 11, .t1 = 1 }, .{ .len = 14, .code = 9, .total = 11, .t1 = 2 }, .{ .len = 14, .code = 12, .total = 11, .t1 = 3 }, .{ .len = 15, .code = 11, .total = 12, .t1 = 0 }, .{ .len = 15, .code = 10, .total = 12, .t1 = 1 }, .{ .len = 15, .code = 13, .total = 12, .t1 = 2 }, .{ .len = 14, .code = 8, .total = 12, .t1 = 3 }, .{ .len = 16, .code = 15, .total = 13, .t1 = 0 }, .{ .len = 15, .code = 1, .total = 13, .t1 = 1 }, .{ .len = 15, .code = 9, .total = 13, .t1 = 2 }, .{ .len = 15, .code = 12, .total = 13, .t1 = 3 }, .{ .len = 16, .code = 11, .total = 14, .t1 = 0 }, .{ .len = 16, .code = 14, .total = 14, .t1 = 1 }, .{ .len = 16, .code = 13, .total = 14, .t1 = 2 }, .{ .len = 15, .code = 8, .total = 14, .t1 = 3 }, .{ .len = 16, .code = 7, .total = 15, .t1 = 0 }, .{ .len = 16, .code = 10, .total = 15, .t1 = 1 }, .{ .len = 16, .code = 9, .total = 15, .t1 = 2 }, .{ .len = 16, .code = 12, .total = 15, .t1 = 3 }, .{ .len = 16, .code = 4, .total = 16, .t1 = 0 }, .{ .len = 16, .code = 6, .total = 16, .t1 = 1 }, .{ .len = 16, .code = 5, .total = 16, .t1 = 2 }, .{ .len = 16, .code = 8, .total = 16, .t1 = 3 }},
.{.{ .len = 2, .code = 3, .total = 0, .t1 = 0 }, .{ .len = 6, .code = 11, .total = 1, .t1 = 0 }, .{ .len = 2, .code = 2, .total = 1, .t1 = 1 }, .{ .len = 6, .code = 7, .total = 2, .t1 = 0 }, .{ .len = 5, .code = 7, .total = 2, .t1 = 1 }, .{ .len = 3, .code = 3, .total = 2, .t1 = 2 }, .{ .len = 7, .code = 7, .total = 3, .t1 = 0 }, .{ .len = 6, .code = 10, .total = 3, .t1 = 1 }, .{ .len = 6, .code = 9, .total = 3, .t1 = 2 }, .{ .len = 4, .code = 5, .total = 3, .t1 = 3 }, .{ .len = 8, .code = 7, .total = 4, .t1 = 0 }, .{ .len = 6, .code = 6, .total = 4, .t1 = 1 }, .{ .len = 6, .code = 5, .total = 4, .t1 = 2 }, .{ .len = 4, .code = 4, .total = 4, .t1 = 3 }, .{ .len = 8, .code = 4, .total = 5, .t1 = 0 }, .{ .len = 7, .code = 6, .total = 5, .t1 = 1 }, .{ .len = 7, .code = 5, .total = 5, .t1 = 2 }, .{ .len = 5, .code = 6, .total = 5, .t1 = 3 }, .{ .len = 9, .code = 7, .total = 6, .t1 = 0 }, .{ .len = 8, .code = 6, .total = 6, .t1 = 1 }, .{ .len = 8, .code = 5, .total = 6, .t1 = 2 }, .{ .len = 6, .code = 8, .total = 6, .t1 = 3 }, .{ .len = 11, .code = 15, .total = 7, .t1 = 0 }, .{ .len = 9, .code = 6, .total = 7, .t1 = 1 }, .{ .len = 9, .code = 5, .total = 7, .t1 = 2 }, .{ .len = 6, .code = 4, .total = 7, .t1 = 3 }, .{ .len = 11, .code = 11, .total = 8, .t1 = 0 }, .{ .len = 11, .code = 14, .total = 8, .t1 = 1 }, .{ .len = 11, .code = 13, .total = 8, .t1 = 2 }, .{ .len = 7, .code = 4, .total = 8, .t1 = 3 }, .{ .len = 12, .code = 15, .total = 9, .t1 = 0 }, .{ .len = 11, .code = 10, .total = 9, .t1 = 1 }, .{ .len = 11, .code = 9, .total = 9, .t1 = 2 }, .{ .len = 9, .code = 4, .total = 9, .t1 = 3 }, .{ .len = 12, .code = 11, .total = 10, .t1 = 0 }, .{ .len = 12, .code = 14, .total = 10, .t1 = 1 }, .{ .len = 12, .code = 13, .total = 10, .t1 = 2 }, .{ .len = 11, .code = 12, .total = 10, .t1 = 3 }, .{ .len = 12, .code = 8, .total = 11, .t1 = 0 }, .{ .len = 12, .code = 10, .total = 11, .t1 = 1 }, .{ .len = 12, .code = 9, .total = 11, .t1 = 2 }, .{ .len = 11, .code = 8, .total = 11, .t1 = 3 }, .{ .len = 13, .code = 15, .total = 12, .t1 = 0 }, .{ .len = 13, .code = 14, .total = 12, .t1 = 1 }, .{ .len = 13, .code = 13, .total = 12, .t1 = 2 }, .{ .len = 12, .code = 12, .total = 12, .t1 = 3 }, .{ .len = 13, .code = 11, .total = 13, .t1 = 0 }, .{ .len = 13, .code = 10, .total = 13, .t1 = 1 }, .{ .len = 13, .code = 9, .total = 13, .t1 = 2 }, .{ .len = 13, .code = 12, .total = 13, .t1 = 3 }, .{ .len = 13, .code = 7, .total = 14, .t1 = 0 }, .{ .len = 14, .code = 11, .total = 14, .t1 = 1 }, .{ .len = 13, .code = 6, .total = 14, .t1 = 2 }, .{ .len = 13, .code = 8, .total = 14, .t1 = 3 }, .{ .len = 14, .code = 9, .total = 15, .t1 = 0 }, .{ .len = 14, .code = 8, .total = 15, .t1 = 1 }, .{ .len = 14, .code = 10, .total = 15, .t1 = 2 }, .{ .len = 13, .code = 1, .total = 15, .t1 = 3 }, .{ .len = 14, .code = 7, .total = 16, .t1 = 0 }, .{ .len = 14, .code = 6, .total = 16, .t1 = 1 }, .{ .len = 14, .code = 5, .total = 16, .t1 = 2 }, .{ .len = 14, .code = 4, .total = 16, .t1 = 3 }},
.{.{ .len = 4, .code = 15, .total = 0, .t1 = 0 }, .{ .len = 6, .code = 15, .total = 1, .t1 = 0 }, .{ .len = 4, .code = 14, .total = 1, .t1 = 1 }, .{ .len = 6, .code = 11, .total = 2, .t1 = 0 }, .{ .len = 5, .code = 15, .total = 2, .t1 = 1 }, .{ .len = 4, .code = 13, .total = 2, .t1 = 2 }, .{ .len = 6, .code = 8, .total = 3, .t1 = 0 }, .{ .len = 5, .code = 12, .total = 3, .t1 = 1 }, .{ .len = 5, .code = 14, .total = 3, .t1 = 2 }, .{ .len = 4, .code = 12, .total = 3, .t1 = 3 }, .{ .len = 7, .code = 15, .total = 4, .t1 = 0 }, .{ .len = 5, .code = 10, .total = 4, .t1 = 1 }, .{ .len = 5, .code = 11, .total = 4, .t1 = 2 }, .{ .len = 4, .code = 11, .total = 4, .t1 = 3 }, .{ .len = 7, .code = 11, .total = 5, .t1 = 0 }, .{ .len = 5, .code = 8, .total = 5, .t1 = 1 }, .{ .len = 5, .code = 9, .total = 5, .t1 = 2 }, .{ .len = 4, .code = 10, .total = 5, .t1 = 3 }, .{ .len = 7, .code = 9, .total = 6, .t1 = 0 }, .{ .len = 6, .code = 14, .total = 6, .t1 = 1 }, .{ .len = 6, .code = 13, .total = 6, .t1 = 2 }, .{ .len = 4, .code = 9, .total = 6, .t1 = 3 }, .{ .len = 7, .code = 8, .total = 7, .t1 = 0 }, .{ .len = 6, .code = 10, .total = 7, .t1 = 1 }, .{ .len = 6, .code = 9, .total = 7, .t1 = 2 }, .{ .len = 4, .code = 8, .total = 7, .t1 = 3 }, .{ .len = 8, .code = 15, .total = 8, .t1 = 0 }, .{ .len = 7, .code = 14, .total = 8, .t1 = 1 }, .{ .len = 7, .code = 13, .total = 8, .t1 = 2 }, .{ .len = 5, .code = 13, .total = 8, .t1 = 3 }, .{ .len = 8, .code = 11, .total = 9, .t1 = 0 }, .{ .len = 8, .code = 14, .total = 9, .t1 = 1 }, .{ .len = 7, .code = 10, .total = 9, .t1 = 2 }, .{ .len = 6, .code = 12, .total = 9, .t1 = 3 }, .{ .len = 9, .code = 15, .total = 10, .t1 = 0 }, .{ .len = 8, .code = 10, .total = 10, .t1 = 1 }, .{ .len = 8, .code = 13, .total = 10, .t1 = 2 }, .{ .len = 7, .code = 12, .total = 10, .t1 = 3 }, .{ .len = 9, .code = 11, .total = 11, .t1 = 0 }, .{ .len = 9, .code = 14, .total = 11, .t1 = 1 }, .{ .len = 8, .code = 9, .total = 11, .t1 = 2 }, .{ .len = 8, .code = 12, .total = 11, .t1 = 3 }, .{ .len = 9, .code = 8, .total = 12, .t1 = 0 }, .{ .len = 9, .code = 10, .total = 12, .t1 = 1 }, .{ .len = 9, .code = 13, .total = 12, .t1 = 2 }, .{ .len = 8, .code = 8, .total = 12, .t1 = 3 }, .{ .len = 10, .code = 13, .total = 13, .t1 = 0 }, .{ .len = 9, .code = 7, .total = 13, .t1 = 1 }, .{ .len = 9, .code = 9, .total = 13, .t1 = 2 }, .{ .len = 9, .code = 12, .total = 13, .t1 = 3 }, .{ .len = 10, .code = 9, .total = 14, .t1 = 0 }, .{ .len = 10, .code = 12, .total = 14, .t1 = 1 }, .{ .len = 10, .code = 11, .total = 14, .t1 = 2 }, .{ .len = 10, .code = 10, .total = 14, .t1 = 3 }, .{ .len = 10, .code = 5, .total = 15, .t1 = 0 }, .{ .len = 10, .code = 8, .total = 15, .t1 = 1 }, .{ .len = 10, .code = 7, .total = 15, .t1 = 2 }, .{ .len = 10, .code = 6, .total = 15, .t1 = 3 }, .{ .len = 10, .code = 1, .total = 16, .t1 = 0 }, .{ .len = 10, .code = 4, .total = 16, .t1 = 1 }, .{ .len = 10, .code = 3, .total = 16, .t1 = 2 }, .{ .len = 10, .code = 2, .total = 16, .t1 = 3 }},
.{.{ .len = 6, .code = 3, .total = 0, .t1 = 0 }, .{ .len = 6, .code = 0, .total = 1, .t1 = 0 }, .{ .len = 6, .code = 1, .total = 1, .t1 = 1 }, .{ .len = 6, .code = 4, .total = 2, .t1 = 0 }, .{ .len = 6, .code = 5, .total = 2, .t1 = 1 }, .{ .len = 6, .code = 6, .total = 2, .t1 = 2 }, .{ .len = 6, .code = 8, .total = 3, .t1 = 0 }, .{ .len = 6, .code = 9, .total = 3, .t1 = 1 }, .{ .len = 6, .code = 10, .total = 3, .t1 = 2 }, .{ .len = 6, .code = 11, .total = 3, .t1 = 3 }, .{ .len = 6, .code = 12, .total = 4, .t1 = 0 }, .{ .len = 6, .code = 13, .total = 4, .t1 = 1 }, .{ .len = 6, .code = 14, .total = 4, .t1 = 2 }, .{ .len = 6, .code = 15, .total = 4, .t1 = 3 }, .{ .len = 6, .code = 16, .total = 5, .t1 = 0 }, .{ .len = 6, .code = 17, .total = 5, .t1 = 1 }, .{ .len = 6, .code = 18, .total = 5, .t1 = 2 }, .{ .len = 6, .code = 19, .total = 5, .t1 = 3 }, .{ .len = 6, .code = 20, .total = 6, .t1 = 0 }, .{ .len = 6, .code = 21, .total = 6, .t1 = 1 }, .{ .len = 6, .code = 22, .total = 6, .t1 = 2 }, .{ .len = 6, .code = 23, .total = 6, .t1 = 3 }, .{ .len = 6, .code = 24, .total = 7, .t1 = 0 }, .{ .len = 6, .code = 25, .total = 7, .t1 = 1 }, .{ .len = 6, .code = 26, .total = 7, .t1 = 2 }, .{ .len = 6, .code = 27, .total = 7, .t1 = 3 }, .{ .len = 6, .code = 28, .total = 8, .t1 = 0 }, .{ .len = 6, .code = 29, .total = 8, .t1 = 1 }, .{ .len = 6, .code = 30, .total = 8, .t1 = 2 }, .{ .len = 6, .code = 31, .total = 8, .t1 = 3 }, .{ .len = 6, .code = 32, .total = 9, .t1 = 0 }, .{ .len = 6, .code = 33, .total = 9, .t1 = 1 }, .{ .len = 6, .code = 34, .total = 9, .t1 = 2 }, .{ .len = 6, .code = 35, .total = 9, .t1 = 3 }, .{ .len = 6, .code = 36, .total = 10, .t1 = 0 }, .{ .len = 6, .code = 37, .total = 10, .t1 = 1 }, .{ .len = 6, .code = 38, .total = 10, .t1 = 2 }, .{ .len = 6, .code = 39, .total = 10, .t1 = 3 }, .{ .len = 6, .code = 40, .total = 11, .t1 = 0 }, .{ .len = 6, .code = 41, .total = 11, .t1 = 1 }, .{ .len = 6, .code = 42, .total = 11, .t1 = 2 }, .{ .len = 6, .code = 43, .total = 11, .t1 = 3 }, .{ .len = 6, .code = 44, .total = 12, .t1 = 0 }, .{ .len = 6, .code = 45, .total = 12, .t1 = 1 }, .{ .len = 6, .code = 46, .total = 12, .t1 = 2 }, .{ .len = 6, .code = 47, .total = 12, .t1 = 3 }, .{ .len = 6, .code = 48, .total = 13, .t1 = 0 }, .{ .len = 6, .code = 49, .total = 13, .t1 = 1 }, .{ .len = 6, .code = 50, .total = 13, .t1 = 2 }, .{ .len = 6, .code = 51, .total = 13, .t1 = 3 }, .{ .len = 6, .code = 52, .total = 14, .t1 = 0 }, .{ .len = 6, .code = 53, .total = 14, .t1 = 1 }, .{ .len = 6, .code = 54, .total = 14, .t1 = 2 }, .{ .len = 6, .code = 55, .total = 14, .t1 = 3 }, .{ .len = 6, .code = 56, .total = 15, .t1 = 0 }, .{ .len = 6, .code = 57, .total = 15, .t1 = 1 }, .{ .len = 6, .code = 58, .total = 15, .t1 = 2 }, .{ .len = 6, .code = 59, .total = 15, .t1 = 3 }, .{ .len = 6, .code = 60, .total = 16, .t1 = 0 }, .{ .len = 6, .code = 61, .total = 16, .t1 = 1 }, .{ .len = 6, .code = 62, .total = 16, .t1 = 2 }, .{ .len = 6, .code = 63, .total = 16, .t1 = 3 }},
.{.{ .len = 2, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 6, .code = 7, .total = 1, .t1 = 0 }, .{ .len = 1, .code = 1, .total = 1, .t1 = 1 }, .{ .len = 6, .code = 4, .total = 2, .t1 = 0 }, .{ .len = 6, .code = 6, .total = 2, .t1 = 1 }, .{ .len = 3, .code = 1, .total = 2, .t1 = 2 }, .{ .len = 6, .code = 3, .total = 3, .t1 = 0 }, .{ .len = 7, .code = 3, .total = 3, .t1 = 1 }, .{ .len = 7, .code = 2, .total = 3, .t1 = 2 }, .{ .len = 6, .code = 5, .total = 3, .t1 = 3 }, .{ .len = 6, .code = 2, .total = 4, .t1 = 0 }, .{ .len = 8, .code = 3, .total = 4, .t1 = 1 }, .{ .len = 8, .code = 2, .total = 4, .t1 = 2 }, .{ .len = 7, .code = 0, .total = 4, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 16, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 16, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 16, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 16, .t1 = 3 }},
.{.{ .len = 1, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 7, .code = 15, .total = 1, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 1, .t1 = 1 }, .{ .len = 7, .code = 14, .total = 2, .t1 = 0 }, .{ .len = 7, .code = 13, .total = 2, .t1 = 1 }, .{ .len = 3, .code = 1, .total = 2, .t1 = 2 }, .{ .len = 9, .code = 7, .total = 3, .t1 = 0 }, .{ .len = 7, .code = 12, .total = 3, .t1 = 1 }, .{ .len = 7, .code = 11, .total = 3, .t1 = 2 }, .{ .len = 5, .code = 1, .total = 3, .t1 = 3 }, .{ .len = 9, .code = 6, .total = 4, .t1 = 0 }, .{ .len = 9, .code = 5, .total = 4, .t1 = 1 }, .{ .len = 7, .code = 10, .total = 4, .t1 = 2 }, .{ .len = 6, .code = 1, .total = 4, .t1 = 3 }, .{ .len = 10, .code = 7, .total = 5, .t1 = 0 }, .{ .len = 10, .code = 6, .total = 5, .t1 = 1 }, .{ .len = 9, .code = 4, .total = 5, .t1 = 2 }, .{ .len = 7, .code = 9, .total = 5, .t1 = 3 }, .{ .len = 11, .code = 7, .total = 6, .t1 = 0 }, .{ .len = 11, .code = 6, .total = 6, .t1 = 1 }, .{ .len = 10, .code = 5, .total = 6, .t1 = 2 }, .{ .len = 7, .code = 8, .total = 6, .t1 = 3 }, .{ .len = 12, .code = 7, .total = 7, .t1 = 0 }, .{ .len = 12, .code = 6, .total = 7, .t1 = 1 }, .{ .len = 11, .code = 5, .total = 7, .t1 = 2 }, .{ .len = 10, .code = 4, .total = 7, .t1 = 3 }, .{ .len = 13, .code = 7, .total = 8, .t1 = 0 }, .{ .len = 12, .code = 5, .total = 8, .t1 = 1 }, .{ .len = 12, .code = 4, .total = 8, .t1 = 2 }, .{ .len = 11, .code = 4, .total = 8, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 3 }, .{ .len = 0, .code = 0, .total = 16, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 16, .t1 = 1 }, .{ .len = 0, .code = 0, .total = 16, .t1 = 2 }, .{ .len = 0, .code = 0, .total = 16, .t1 = 3 }},
};
const total_zeros_4x4 = [15][16]VlcEntry{
.{.{ .len = 1, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 2, .total = 2, .t1 = 0 }, .{ .len = 4, .code = 3, .total = 3, .t1 = 0 }, .{ .len = 4, .code = 2, .total = 4, .t1 = 0 }, .{ .len = 5, .code = 3, .total = 5, .t1 = 0 }, .{ .len = 5, .code = 2, .total = 6, .t1 = 0 }, .{ .len = 6, .code = 3, .total = 7, .t1 = 0 }, .{ .len = 6, .code = 2, .total = 8, .t1 = 0 }, .{ .len = 7, .code = 3, .total = 9, .t1 = 0 }, .{ .len = 7, .code = 2, .total = 10, .t1 = 0 }, .{ .len = 8, .code = 3, .total = 11, .t1 = 0 }, .{ .len = 8, .code = 2, .total = 12, .t1 = 0 }, .{ .len = 9, .code = 3, .total = 13, .t1 = 0 }, .{ .len = 9, .code = 2, .total = 14, .t1 = 0 }, .{ .len = 9, .code = 1, .total = 15, .t1 = 0 }},
.{.{ .len = 3, .code = 7, .total = 0, .t1 = 0 }, .{ .len = 3, .code = 6, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 5, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 4, .total = 3, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 4, .t1 = 0 }, .{ .len = 4, .code = 5, .total = 5, .t1 = 0 }, .{ .len = 4, .code = 4, .total = 6, .t1 = 0 }, .{ .len = 4, .code = 3, .total = 7, .t1 = 0 }, .{ .len = 4, .code = 2, .total = 8, .t1 = 0 }, .{ .len = 5, .code = 3, .total = 9, .t1 = 0 }, .{ .len = 5, .code = 2, .total = 10, .t1 = 0 }, .{ .len = 6, .code = 3, .total = 11, .t1 = 0 }, .{ .len = 6, .code = 2, .total = 12, .t1 = 0 }, .{ .len = 6, .code = 1, .total = 13, .t1 = 0 }, .{ .len = 6, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 4, .code = 5, .total = 0, .t1 = 0 }, .{ .len = 3, .code = 7, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 6, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 5, .total = 3, .t1 = 0 }, .{ .len = 4, .code = 4, .total = 4, .t1 = 0 }, .{ .len = 4, .code = 3, .total = 5, .t1 = 0 }, .{ .len = 3, .code = 4, .total = 6, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 7, .t1 = 0 }, .{ .len = 4, .code = 2, .total = 8, .t1 = 0 }, .{ .len = 5, .code = 3, .total = 9, .t1 = 0 }, .{ .len = 5, .code = 2, .total = 10, .t1 = 0 }, .{ .len = 6, .code = 1, .total = 11, .t1 = 0 }, .{ .len = 5, .code = 1, .total = 12, .t1 = 0 }, .{ .len = 6, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 5, .code = 3, .total = 0, .t1 = 0 }, .{ .len = 3, .code = 7, .total = 1, .t1 = 0 }, .{ .len = 4, .code = 5, .total = 2, .t1 = 0 }, .{ .len = 4, .code = 4, .total = 3, .t1 = 0 }, .{ .len = 3, .code = 6, .total = 4, .t1 = 0 }, .{ .len = 3, .code = 5, .total = 5, .t1 = 0 }, .{ .len = 3, .code = 4, .total = 6, .t1 = 0 }, .{ .len = 4, .code = 3, .total = 7, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 8, .t1 = 0 }, .{ .len = 4, .code = 2, .total = 9, .t1 = 0 }, .{ .len = 5, .code = 2, .total = 10, .t1 = 0 }, .{ .len = 5, .code = 1, .total = 11, .t1 = 0 }, .{ .len = 5, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 4, .code = 5, .total = 0, .t1 = 0 }, .{ .len = 4, .code = 4, .total = 1, .t1 = 0 }, .{ .len = 4, .code = 3, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 7, .total = 3, .t1 = 0 }, .{ .len = 3, .code = 6, .total = 4, .t1 = 0 }, .{ .len = 3, .code = 5, .total = 5, .t1 = 0 }, .{ .len = 3, .code = 4, .total = 6, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 7, .t1 = 0 }, .{ .len = 4, .code = 2, .total = 8, .t1 = 0 }, .{ .len = 5, .code = 1, .total = 9, .t1 = 0 }, .{ .len = 4, .code = 1, .total = 10, .t1 = 0 }, .{ .len = 5, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 6, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 5, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 7, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 6, .total = 3, .t1 = 0 }, .{ .len = 3, .code = 5, .total = 4, .t1 = 0 }, .{ .len = 3, .code = 4, .total = 5, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 6, .t1 = 0 }, .{ .len = 3, .code = 2, .total = 7, .t1 = 0 }, .{ .len = 4, .code = 1, .total = 8, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 9, .t1 = 0 }, .{ .len = 6, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 6, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 5, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 5, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 4, .total = 3, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 4, .t1 = 0 }, .{ .len = 2, .code = 3, .total = 5, .t1 = 0 }, .{ .len = 3, .code = 2, .total = 6, .t1 = 0 }, .{ .len = 4, .code = 1, .total = 7, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 8, .t1 = 0 }, .{ .len = 6, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 6, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 4, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 5, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 3, .t1 = 0 }, .{ .len = 2, .code = 3, .total = 4, .t1 = 0 }, .{ .len = 2, .code = 2, .total = 5, .t1 = 0 }, .{ .len = 3, .code = 2, .total = 6, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 7, .t1 = 0 }, .{ .len = 6, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 6, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 6, .code = 0, .total = 1, .t1 = 0 }, .{ .len = 4, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 2, .code = 3, .total = 3, .t1 = 0 }, .{ .len = 2, .code = 2, .total = 4, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 5, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 6, .t1 = 0 }, .{ .len = 5, .code = 1, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 5, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 5, .code = 0, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 2, .code = 3, .total = 3, .t1 = 0 }, .{ .len = 2, .code = 2, .total = 4, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 5, .t1 = 0 }, .{ .len = 4, .code = 1, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 4, .code = 0, .total = 0, .t1 = 0 }, .{ .len = 4, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 2, .total = 3, .t1 = 0 }, .{ .len = 1, .code = 1, .total = 4, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 4, .code = 0, .total = 0, .t1 = 0 }, .{ .len = 4, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 1, .code = 1, .total = 3, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 4, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 3, .code = 0, .total = 0, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 1, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 3, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 4, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 2, .code = 0, .total = 0, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 1, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 3, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 4, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
.{.{ .len = 1, .code = 0, .total = 0, .t1 = 0 }, .{ .len = 1, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 2, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 3, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 4, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 15, .t1 = 0 }},
};
const total_zeros_2x2 = [3][4]VlcEntry{
.{.{ .len = 1, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 0, .total = 3, .t1 = 0 }},
.{.{ .len = 1, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 2, .code = 0, .total = 2, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 3, .t1 = 0 }},
.{.{ .len = 1, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 1, .code = 0, .total = 1, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 2, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 3, .t1 = 0 }},
};
const run_before_table = [7][15]VlcEntry{
.{.{ .len = 1, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 1, .code = 0, .total = 1, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 2, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 3, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 4, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }},
.{.{ .len = 1, .code = 1, .total = 0, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 1, .t1 = 0 }, .{ .len = 2, .code = 0, .total = 2, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 3, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 4, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }},
.{.{ .len = 2, .code = 3, .total = 0, .t1 = 0 }, .{ .len = 2, .code = 2, .total = 1, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 2, .code = 0, .total = 3, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 4, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }},
.{.{ .len = 2, .code = 3, .total = 0, .t1 = 0 }, .{ .len = 2, .code = 2, .total = 1, .t1 = 0 }, .{ .len = 2, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 3, .t1 = 0 }, .{ .len = 3, .code = 0, .total = 4, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }},
.{.{ .len = 2, .code = 3, .total = 0, .t1 = 0 }, .{ .len = 2, .code = 2, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 2, .total = 3, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 4, .t1 = 0 }, .{ .len = 3, .code = 0, .total = 5, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }},
.{.{ .len = 2, .code = 3, .total = 0, .t1 = 0 }, .{ .len = 3, .code = 0, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 3, .t1 = 0 }, .{ .len = 3, .code = 2, .total = 4, .t1 = 0 }, .{ .len = 3, .code = 5, .total = 5, .t1 = 0 }, .{ .len = 3, .code = 4, .total = 6, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 7, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 8, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 9, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 10, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 11, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 12, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 13, .t1 = 0 }, .{ .len = 0, .code = 0, .total = 14, .t1 = 0 }},
.{.{ .len = 3, .code = 7, .total = 0, .t1 = 0 }, .{ .len = 3, .code = 6, .total = 1, .t1 = 0 }, .{ .len = 3, .code = 5, .total = 2, .t1 = 0 }, .{ .len = 3, .code = 4, .total = 3, .t1 = 0 }, .{ .len = 3, .code = 3, .total = 4, .t1 = 0 }, .{ .len = 3, .code = 2, .total = 5, .t1 = 0 }, .{ .len = 3, .code = 1, .total = 6, .t1 = 0 }, .{ .len = 4, .code = 1, .total = 7, .t1 = 0 }, .{ .len = 5, .code = 1, .total = 8, .t1 = 0 }, .{ .len = 6, .code = 1, .total = 9, .t1 = 0 }, .{ .len = 7, .code = 1, .total = 10, .t1 = 0 }, .{ .len = 8, .code = 1, .total = 11, .t1 = 0 }, .{ .len = 9, .code = 1, .total = 12, .t1 = 0 }, .{ .len = 10, .code = 1, .total = 13, .t1 = 0 }, .{ .len = 11, .code = 1, .total = 14, .t1 = 0 }},
};
const H264Sps = extern struct { profile_idc: c_int, level_idc: c_int, sps_id: c_int, chroma_format_idc: c_int, bit_depth_luma: c_int, width: c_int, height: c_int, width_mbs: c_int, height_mbs: c_int, log2_max_frame_num: c_int, pic_order_cnt_type: c_int, log2_max_pic_order_cnt: c_int, max_num_ref_frames: c_int, frame_mbs_only: bool, direct_8x8_inference: bool, vui_present: bool, fps_num: c_int, fps_den: c_int };
const H264Pps = extern struct { pps_id: c_int, sps_id: c_int, entropy_coding_mode: bool, bottom_field_pic_order_present: bool, num_slice_groups: c_int, num_ref_idx_l0: c_int, num_ref_idx_l1: c_int, weighted_pred: bool, weighted_bipred: c_int, pic_init_qp: c_int, chroma_qp_index_offset: c_int, deblocking_filter_control_present: bool, constrained_intra_pred: bool, redundant_pic_cnt_present: bool, transform_8x8_mode: bool };
const H264Slice = extern struct { first_mb: c_int, slice_type: c_int, pps_id: c_int, frame_num: c_int, idr_pic_id: c_int, pic_order_cnt_lsb: c_int, slice_qp_delta: c_int, qp: c_int, is_idr: bool, header_bits: usize, cabac_init_idc: c_int, num_ref_idx_l0: c_int, num_ref_idx_l1: c_int };
const H264Frame = extern struct { width: c_int, height: c_int, y: ?[*]u8, u: ?[*]u8, v: ?[*]u8, mb_count: usize, nonzero_coeffs: usize, i4x4_mbs: usize, i16x16_mbs: usize, ipcm_mbs: usize };
const ColMv = struct { mv0x: i32 = 0, mv0y: i32 = 0, mv1x: i32 = 0, mv1y: i32 = 0, ref0: i32 = -1, ref1: i32 = -1, ref_poc0: i32 = 0x7fffffff, ref_poc1: i32 = 0x7fffffff };
var pending_col: ?[*]const ColMv = null;
var pending_col_w: usize = 0;
var pending_col_h: usize = 0;
var pending_col_poc: i32 = 0;
var saved_col: ?[*]ColMv = null;
var saved_col_w: usize = 0;
var saved_col_h: usize = 0;
var slice_db_disable: i32 = 0;
var slice_db_alpha_offset: i32 = 0;
var slice_db_beta_offset: i32 = 0;
var wp_active: bool = false;
var wp_luma_log2: i32 = 0;
var wp_chroma_log2: i32 = 0;
var wp_luma_w: [2][32]i32 = @splat(@splat(1));
var wp_luma_o: [2][32]i32 = @splat(@splat(0));
var wp_chroma_w: [2][32][2]i32 = @splat(@splat(@splat(1)));
var wp_chroma_o: [2][32][2]i32 = @splat(@splat(@splat(0)));
var slice_direct_spatial: bool = true;
var slice_ref_mod_count: [2]usize = @splat(0);
var slice_ref_mods: [2][32][2]i32 = @splat(@splat(@splat(0)));
var slice_mmco_count: usize = 0;
var slice_mmcos: [32][3]i32 = @splat(@splat(0));
var slice_idr_no_output: bool = false;
var slice_idr_long_term: bool = false;
var slice_wp_implicit: bool = false;
var pps_second_chroma_qp_offset: i32 = 0;
var last_sps_chroma_format: i32 = 1;
var scaling_lists: [12][64]i32 = @splat(@splat(16));
const default_scaling_4_intra = [16]i32{ 6, 13, 13, 20, 20, 20, 28, 28, 28, 28, 32, 32, 32, 37, 37, 42 };
const default_scaling_4_inter = [16]i32{ 10, 14, 14, 20, 20, 20, 24, 24, 24, 24, 27, 27, 27, 30, 30, 34 };
const default_scaling_8_intra = [64]i32{ 6, 10, 10, 13, 11, 13, 16, 16, 16, 16, 18, 18, 18, 18, 18, 23, 23, 23, 23, 23, 23, 25, 25, 25, 25, 25, 25, 25, 27, 27, 27, 27, 27, 27, 27, 27, 29, 29, 29, 29, 29, 29, 31, 31, 31, 31, 31, 31, 31, 33, 33, 33, 33, 33, 36, 36, 36, 36, 38, 38, 38, 40, 40, 42 };
const default_scaling_8_inter = [64]i32{ 9, 13, 13, 15, 13, 15, 17, 17, 17, 17, 19, 19, 19, 19, 19, 21, 21, 21, 21, 21, 21, 22, 22, 22, 22, 22, 22, 22, 24, 24, 24, 24, 24, 24, 24, 24, 25, 25, 25, 25, 25, 25, 27, 27, 27, 27, 27, 27, 27, 28, 28, 28, 28, 28, 30, 30, 30, 30, 32, 32, 32, 33, 33, 35 };
fn scalingDefaultList(idx: usize, out: *[64]i32) void {
    for (0..64) |i| out[i] = 16;
    if (idx < 6) {
        const src = if (idx < 3) default_scaling_4_intra else default_scaling_4_inter;
        for (0..16) |i| out[zigzag4[i]] = src[i];
    } else {
        const src = if (idx == 6 or idx == 8 or idx == 10) default_scaling_8_intra else default_scaling_8_inter;
        for (0..64) |i| out[zigzag8[i]] = src[i];
    }
}
fn chromaQpFor(qp: i32, pp: *const H264Pps, comp: usize) i32 {
    const offset = if (comp == 0) pp.chroma_qp_index_offset else pps_second_chroma_qp_offset;
    const raw = qp + offset;
    const clamped = if (raw < 0) 0 else if (raw > 51) 51 else raw;
    return chroma_qp_table[@intCast(clamped)];
}
export fn if_h264_next_nal(data: ?[*]const u8, len: usize, offset: usize, length_size: c_int, nal_type: ?*c_int, nal_ref_idc: ?*c_int, nal_offset: ?*usize, nal_len: ?*usize, next_offset: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (offset >= len) return abi.ERR_NOT_FOUND;
    if (length_size > 0) {
        const ls: usize = @intCast(length_size);
        if (ls != 1 and ls != 2 and ls != 4) return abi.ERR_INVALID;
        if (offset + ls > len) return abi.ERR_NOT_FOUND;
        var nlen: usize = 0;
        var i: usize = 0;
        while (i < ls) : (i += 1) nlen = (nlen << 8) | d[offset + i];
        if (nlen == 0 or offset + ls + nlen > len) return abi.ERR_PARSE;
        if (nal_type) |p| p.* = d[offset + ls] & 31;
        if (nal_ref_idc) |p| p.* = (d[offset + ls] >> 5) & 3;
        if (nal_offset) |p| p.* = offset + ls;
        if (nal_len) |p| p.* = nlen;
        if (next_offset) |p| p.* = offset + ls + nlen;
        return abi.OK;
    }
    var pos = offset;
    var start: usize = 0;
    var hdr: usize = 0;
    var found = false;
    while (pos + 3 <= len) : (pos += 1) {
        if (d[pos] == 0 and d[pos + 1] == 0 and d[pos + 2] == 1) {
            start = pos;
            hdr = 3;
            found = true;
            break;
        }
        if (pos + 4 <= len and d[pos] == 0 and d[pos + 1] == 0 and d[pos + 2] == 0 and d[pos + 3] == 1) {
            start = pos;
            hdr = 4;
            found = true;
            break;
        }
    }
    if (!found) return abi.ERR_NOT_FOUND;
    const nal_start = start + hdr;
    if (nal_start >= len) return abi.ERR_PARSE;
    var end = len;
    var scan = nal_start;
    while (scan + 3 <= len) : (scan += 1) {
        if (d[scan] == 0 and d[scan + 1] == 0 and d[scan + 2] == 1) {
            end = scan;
            break;
        }
        if (scan + 4 <= len and d[scan] == 0 and d[scan + 1] == 0 and d[scan + 2] == 0 and d[scan + 3] == 1) {
            end = scan;
            break;
        }
    }
    var nal_end = end;
    while (nal_end > nal_start and d[nal_end - 1] == 0) nal_end -= 1;
    if (nal_end == nal_start) return abi.ERR_PARSE;
    if (nal_type) |p| p.* = d[nal_start] & 31;
    if (nal_ref_idc) |p| p.* = (d[nal_start] >> 5) & 3;
    if (nal_offset) |p| p.* = nal_start;
    if (nal_len) |p| p.* = nal_end - nal_start;
    if (next_offset) |p| p.* = end;
    return abi.OK;
}
const H264Bits = struct {
    data: [*]const u8,
    len: usize,
    pos: usize,
    ok: bool,
    fn bit(self: *H264Bits) u32 {
        const byte_idx = self.pos / 8;
        if (byte_idx >= self.len) {
            self.ok = false;
            self.pos += 1;
            return 0;
        }
        const bitpos: u3 = @intCast(7 - (self.pos % 8));
        self.pos += 1;
        return (self.data[byte_idx] >> bitpos) & 1;
    }
    fn bits(self: *H264Bits, n: u32) u32 {
        var v: u32 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) v = (v << 1) | self.bit();
        return v;
    }
    fn ue(self: *H264Bits) u32 {
        var zeros: u32 = 0;
        while (true) {
            if (self.bit() == 1) break;
            zeros += 1;
            if (zeros > 24) {
                self.ok = false;
                return 0;
            }
        }
        if (zeros == 0) return 0;
        return (@as(u32, 1) << @intCast(zeros)) - 1 + self.bits(zeros);
    }
    fn se(self: *H264Bits) i32 {
        const code_num = self.ue();
        const v: i32 = @intCast((code_num + 1) / 2);
        return if ((code_num & 1) == 0) -v else v;
    }
};
fn h264Rbsp(nal: [*]const u8, len: usize, out_len: *usize) ?[*]u8 {
    const buf = abi.allocBytes(len) orelse return null;
    var w: usize = 0;
    var i: usize = 0;
    var zeros: usize = 0;
    while (i < len) : (i += 1) {
        const byte = nal[i];
        if (zeros >= 2 and byte == 3) {
            zeros = 0;
            continue;
        }
        buf[w] = byte;
        w += 1;
        if (byte == 0) {
            zeros += 1;
        } else {
            zeros = 0;
        }
    }
    out_len.* = w;
    return buf;
}
fn parseScalingList(br: *H264Bits, size: usize, out: *[64]i32) bool {
    var last_scale: i32 = 8;
    var next_scale: i32 = 8;
    var use_default = false;
    for (0..64) |i| out[i] = 16;
    var j: usize = 0;
    while (j < size) : (j += 1) {
        if (next_scale != 0) {
            const delta = br.se();
            next_scale = @mod(last_scale + delta + 256, 256);
            if (j == 0 and next_scale == 0) use_default = true;
        }
        const scale = if (next_scale == 0) last_scale else next_scale;
        if (size == 16) {
            out[zigzag4[j]] = scale;
        } else {
            out[zigzag8[j]] = scale;
        }
        last_scale = scale;
    }
    return use_default;
}
fn scalingFallbackCopy(idx: usize) void {
    const src_idx: ?usize = switch (idx) {
        1 => 0,
        2 => 1,
        4 => 3,
        5 => 4,
        8 => 6,
        9 => 7,
        10 => 8,
        11 => 9,
        else => null,
    };
    if (src_idx) |src| scaling_lists[idx] = scaling_lists[src];
}
export fn if_h264_parse_sps(nal: ?[*]const u8, len: usize, sps: ?*H264Sps) callconv(.c) c_int {
    const d = nal orelse return abi.ERR_INVALID;
    const s = sps orelse return abi.ERR_INVALID;
    if (len < 4) return abi.ERR_PARSE;
    _ = c.memset(@ptrCast(s), 0, @sizeOf(H264Sps));
    s.chroma_format_idc = 1;
    s.bit_depth_luma = 8;
    var rbsp_len: usize = 0;
    const rbsp = h264Rbsp(d, len, &rbsp_len) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(rbsp));
    if ((rbsp[0] & 31) != 7) return abi.ERR_PARSE;
    var br = H264Bits{ .data = rbsp, .len = rbsp_len, .pos = 8, .ok = true };
    s.profile_idc = @intCast(br.bits(8));
    _ = br.bits(8);
    s.level_idc = @intCast(br.bits(8));
    s.sps_id = @intCast(br.ue());
    scaling_lists = @splat(@splat(16));
    last_sps_chroma_format = 1;
    var chroma_format: u32 = 1;
    if (s.profile_idc == 100 or s.profile_idc == 110 or s.profile_idc == 122 or s.profile_idc == 244 or s.profile_idc == 44 or s.profile_idc == 83 or s.profile_idc == 86 or s.profile_idc == 118 or s.profile_idc == 128 or s.profile_idc == 138 or s.profile_idc == 139 or s.profile_idc == 134 or s.profile_idc == 135) {
        chroma_format = br.ue();
        s.chroma_format_idc = @intCast(chroma_format);
        if (chroma_format == 3) _ = br.bit();
        s.bit_depth_luma = @intCast(br.ue() + 8);
        _ = br.ue();
        _ = br.bit();
        last_sps_chroma_format = @intCast(chroma_format);
        if (br.bit() == 1) {
            const count: usize = if (chroma_format != 3) 8 else 12;
            var i: usize = 0;
            while (i < count) : (i += 1) {
                if (br.bit() == 1) {
                    const size: usize = if (i < 6) 16 else 64;
                    if (parseScalingList(&br, size, &scaling_lists[i])) {
                        scalingDefaultList(i, &scaling_lists[i]);
                    }
                } else if (i == 0 or i == 3 or i == 6 or i == 7) {
                    scalingDefaultList(i, &scaling_lists[i]);
                } else {
                    scalingFallbackCopy(i);
                }
            }
        }
    }
    s.log2_max_frame_num = @intCast(br.ue() + 4);
    s.pic_order_cnt_type = @intCast(br.ue());
    if (s.pic_order_cnt_type == 0) {
        s.log2_max_pic_order_cnt = @intCast(br.ue() + 4);
    } else if (s.pic_order_cnt_type == 1) {
        _ = br.bit();
        _ = br.se();
        _ = br.se();
        const cycles = br.ue();
        if (cycles > 255) return abi.ERR_PARSE;
        var i: u32 = 0;
        while (i < cycles) : (i += 1) _ = br.se();
    }
    s.max_num_ref_frames = @intCast(br.ue());
    _ = br.bit();
    const width_mbs = br.ue() + 1;
    const height_map = br.ue() + 1;
    if (width_mbs > 1024 or height_map > 1024) return abi.ERR_PARSE;
    s.width_mbs = @intCast(width_mbs);
    s.frame_mbs_only = br.bit() == 1;
    if (!s.frame_mbs_only) _ = br.bit();
    s.height_mbs = @intCast(height_map * @as(u32, if (s.frame_mbs_only) 1 else 2));
    s.direct_8x8_inference = br.bit() == 1;
    var crop_left: u32 = 0;
    var crop_right: u32 = 0;
    var crop_top: u32 = 0;
    var crop_bottom: u32 = 0;
    if (br.bit() == 1) {
        crop_left = br.ue();
        crop_right = br.ue();
        crop_top = br.ue();
        crop_bottom = br.ue();
    }
    var crop_unit_x: u32 = 1;
    var crop_unit_y: u32 = 1;
    if (chroma_format == 1) {
        crop_unit_x = 2;
        crop_unit_y = 2 * @as(u32, if (s.frame_mbs_only) 1 else 2);
    } else if (chroma_format == 2) {
        crop_unit_x = 2;
        crop_unit_y = @as(u32, if (s.frame_mbs_only) 1 else 2);
    } else if (chroma_format == 3) {
        crop_unit_x = 1;
        crop_unit_y = @as(u32, if (s.frame_mbs_only) 1 else 2);
    }
    const full_w = width_mbs * 16;
    const full_h = @as(u32, @intCast(s.height_mbs)) * 16;
    const crop_x = (crop_left + crop_right) * crop_unit_x;
    const crop_y = (crop_top + crop_bottom) * crop_unit_y;
    if (crop_x >= full_w or crop_y >= full_h) return abi.ERR_PARSE;
    s.width = @intCast(full_w - crop_x);
    s.height = @intCast(full_h - crop_y);
    s.vui_present = br.bit() == 1;
    if (s.vui_present) {
        if (br.bit() == 1) {
            const aspect_idc = br.bits(8);
            if (aspect_idc == 255) {
                _ = br.bits(16);
                _ = br.bits(16);
            }
        }
        if (br.bit() == 1) _ = br.bit();
        if (br.bit() == 1) {
            _ = br.bits(3);
            _ = br.bit();
            if (br.bit() == 1) {
                _ = br.bits(8);
                _ = br.bits(8);
                _ = br.bits(8);
            }
        }
        if (br.bit() == 1) {
            _ = br.ue();
            _ = br.ue();
        }
        if (br.bit() == 1) {
            const num_units = br.bits(32);
            const time_scale = br.bits(32);
            _ = br.bit();
            if (num_units > 0) {
                s.fps_num = @intCast(time_scale);
                s.fps_den = @intCast(num_units * 2);
            }
        }
    }
    if (!br.ok) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_h264_parse_pps(nal: ?[*]const u8, len: usize, pps: ?*H264Pps) callconv(.c) c_int {
    const d = nal orelse return abi.ERR_INVALID;
    const p = pps orelse return abi.ERR_INVALID;
    if (len < 2) return abi.ERR_PARSE;
    _ = c.memset(@ptrCast(p), 0, @sizeOf(H264Pps));
    var rbsp_len: usize = 0;
    const rbsp = h264Rbsp(d, len, &rbsp_len) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(rbsp));
    if ((rbsp[0] & 31) != 8) return abi.ERR_PARSE;
    var br = H264Bits{ .data = rbsp, .len = rbsp_len, .pos = 8, .ok = true };
    p.pps_id = @intCast(br.ue());
    p.sps_id = @intCast(br.ue());
    p.entropy_coding_mode = br.bit() == 1;
    p.bottom_field_pic_order_present = br.bit() == 1;
    p.num_slice_groups = @intCast(br.ue() + 1);
    if (p.num_slice_groups > 1) {
        const map_type = br.ue();
        if (map_type == 0) {
            var i: c_int = 0;
            while (i < p.num_slice_groups) : (i += 1) _ = br.ue();
        } else if (map_type == 2) {
            var i: c_int = 0;
            while (i + 1 < p.num_slice_groups) : (i += 1) {
                _ = br.ue();
                _ = br.ue();
            }
        } else if (map_type == 3 or map_type == 4 or map_type == 5) {
            _ = br.bit();
            _ = br.ue();
        } else if (map_type == 6) {
            const pic_size = br.ue() + 1;
            if (pic_size > 1048576) return abi.ERR_PARSE;
            const bits_needed: u32 = if (p.num_slice_groups <= 2) 1 else if (p.num_slice_groups <= 4) 2 else 3;
            var i: u32 = 0;
            while (i < pic_size) : (i += 1) _ = br.bits(bits_needed);
        }
    }
    p.num_ref_idx_l0 = @intCast(br.ue() + 1);
    p.num_ref_idx_l1 = @intCast(br.ue() + 1);
    p.weighted_pred = br.bit() == 1;
    p.weighted_bipred = @intCast(br.bits(2));
    p.pic_init_qp = br.se() + 26;
    _ = br.se();
    p.chroma_qp_index_offset = br.se();
    pps_second_chroma_qp_offset = p.chroma_qp_index_offset;
    p.deblocking_filter_control_present = br.bit() == 1;
    p.constrained_intra_pred = br.bit() == 1;
    p.redundant_pic_cnt_present = br.bit() == 1;
    var more_rbsp = false;
    {
        var scan = br.pos;
        var seen_one = false;
        while (scan < rbsp_len * 8) : (scan += 1) {
            const byte = rbsp[scan / 8];
            const bit = (byte >> @intCast(7 - (scan % 8))) & 1;
            if (!seen_one) {
                if (bit == 1) seen_one = true;
            } else if (bit == 1) {
                more_rbsp = true;
                break;
            }
        }
        if (!seen_one) more_rbsp = false;
        if (br.pos < rbsp_len * 8) {
            const first_byte = rbsp[br.pos / 8];
            const first_bit = (first_byte >> @intCast(7 - (br.pos % 8))) & 1;
            if (first_bit == 0) more_rbsp = true;
        }
    }
    if (more_rbsp) {
        p.transform_8x8_mode = br.bit() == 1;
        if (br.bit() == 1) {
            const seq_lists = scaling_lists;
            const count: usize = 6 + @as(usize, if (p.transform_8x8_mode) (if (last_sps_chroma_format != 3) @as(usize, 2) else @as(usize, 6)) else 0);
            var i: usize = 0;
            while (i < count) : (i += 1) {
                if (br.bit() == 1) {
                    const size: usize = if (i < 6) 16 else 64;
                    if (parseScalingList(&br, size, &scaling_lists[i])) {
                        scalingDefaultList(i, &scaling_lists[i]);
                    }
                } else if (i == 0 or i == 3 or i == 6 or i == 7) {
                    scaling_lists[i] = seq_lists[i];
                } else {
                    scalingFallbackCopy(i);
                }
            }
        }
        pps_second_chroma_qp_offset = br.se();
    }
    if (!br.ok) return abi.ERR_PARSE;
    return abi.OK;
}
fn h264SliceHeaderBits(br: *H264Bits, nal_type: u32, nal_ref_idc: u32, sps: *const H264Sps, pps: *const H264Pps, slice: *H264Slice) bool {
    slice.first_mb = @intCast(br.ue());
    slice.slice_type = @intCast(br.ue());
    slice.pps_id = @intCast(br.ue());
    slice.is_idr = nal_type == 5;
    slice.idr_pic_id = -1;
    slice.pic_order_cnt_lsb = -1;
    if (sps.chroma_format_idc == 3) _ = br.bits(2);
    slice.frame_num = @intCast(br.bits(@intCast(sps.log2_max_frame_num)));
    var field_pic = false;
    if (!sps.frame_mbs_only) {
        field_pic = br.bit() == 1;
        if (field_pic) _ = br.bit();
    }
    if (slice.is_idr) slice.idr_pic_id = @intCast(br.ue());
    if (sps.pic_order_cnt_type == 0) {
        slice.pic_order_cnt_lsb = @intCast(br.bits(@intCast(sps.log2_max_pic_order_cnt)));
        if (pps.bottom_field_pic_order_present and !field_pic) _ = br.se();
    } else if (sps.pic_order_cnt_type == 1) {
        _ = br.se();
        if (pps.bottom_field_pic_order_present and !field_pic) _ = br.se();
    }
    if (pps.redundant_pic_cnt_present) _ = br.ue();
    const slice_type_mod = @mod(slice.slice_type, 5);
    slice_direct_spatial = true;
    slice_ref_mod_count = @splat(0);
    slice_mmco_count = 0;
    slice_idr_no_output = false;
    slice_idr_long_term = false;
    slice_wp_implicit = pps.weighted_bipred == 2 and slice_type_mod == 1;
    if (slice_type_mod == 1) slice_direct_spatial = br.bit() == 1;
    slice.num_ref_idx_l0 = pps.num_ref_idx_l0;
    slice.num_ref_idx_l1 = pps.num_ref_idx_l1;
    if (slice_type_mod == 0 or slice_type_mod == 3 or slice_type_mod == 1) {
        if (br.bit() == 1) {
            slice.num_ref_idx_l0 = @intCast(br.ue() + 1);
            if (slice_type_mod == 1) slice.num_ref_idx_l1 = @intCast(br.ue() + 1);
        }
    }
    if (slice_type_mod != 2 and slice_type_mod != 4) {
        const mod_lists: usize = if (slice_type_mod == 1) 2 else 1;
        for (0..mod_lists) |list| {
            if (br.bit() == 1) {
                while (true) {
                    const mod_idc = br.ue();
                    if (mod_idc == 3) break;
                    if (mod_idc > 3) return false;
                    const mod_val = br.ue();
                    if (!br.ok) return false;
                    if (slice_ref_mod_count[list] < 32) {
                        slice_ref_mods[list][slice_ref_mod_count[list]] = .{ @intCast(mod_idc), @intCast(mod_val) };
                        slice_ref_mod_count[list] += 1;
                    }
                }
            }
        }
    }
    wp_active = false;
    wp_luma_log2 = 0;
    wp_chroma_log2 = 0;
    if ((pps.weighted_pred and (slice_type_mod == 0 or slice_type_mod == 3)) or (pps.weighted_bipred == 1 and slice_type_mod == 1)) {
        wp_active = true;
        wp_luma_log2 = @intCast(br.ue());
        if (wp_luma_log2 > 7) return false;
        if (sps.chroma_format_idc != 0) {
            wp_chroma_log2 = @intCast(br.ue());
            if (wp_chroma_log2 > 7) return false;
        }
        for (0..2) |list| {
            for (0..32) |ri| {
                wp_luma_w[list][ri] = @as(i32, 1) << @intCast(wp_luma_log2);
                wp_luma_o[list][ri] = 0;
                for (0..2) |comp| {
                    wp_chroma_w[list][ri][comp] = @as(i32, 1) << @intCast(wp_chroma_log2);
                    wp_chroma_o[list][ri][comp] = 0;
                }
            }
        }
        const list_count: usize = if (slice_type_mod == 1) 2 else 1;
        for (0..list_count) |list| {
            const num_ref = if (list == 0) slice.num_ref_idx_l0 else slice.num_ref_idx_l1;
            var i: c_int = 0;
            while (i < num_ref) : (i += 1) {
                if (br.bit() == 1) {
                    const w = br.se();
                    const o = br.se();
                    if (w < -128 or w > 127 or o < -128 or o > 127) return false;
                    if (i < 32) {
                        wp_luma_w[list][@intCast(i)] = w;
                        wp_luma_o[list][@intCast(i)] = o;
                    }
                }
                if (sps.chroma_format_idc != 0 and br.bit() == 1) {
                    for (0..2) |comp| {
                        const w = br.se();
                        const o = br.se();
                        if (w < -128 or w > 127 or o < -128 or o > 127) return false;
                        if (i < 32) {
                            wp_chroma_w[list][@intCast(i)][comp] = w;
                            wp_chroma_o[list][@intCast(i)][comp] = o;
                        }
                    }
                }
            }
        }
    }
    if (nal_ref_idc != 0) {
      if (nal_type == 5) {
        slice_idr_no_output = br.bit() == 1;
        slice_idr_long_term = br.bit() == 1;
      } else {
        if (br.bit() == 1) {
            while (true) {
                const mmco = br.ue();
                if (mmco == 0) break;
                if (mmco > 6) return false;
                var arg0: u32 = 0;
                var arg1: u32 = 0;
                if (mmco == 1 or mmco == 3) arg0 = br.ue();
                if (mmco == 2) arg0 = br.ue();
                if (mmco == 3) arg1 = br.ue();
                if (mmco == 4 or mmco == 6) arg0 = br.ue();
                if (!br.ok) return false;
                if (slice_mmco_count < 32) {
                    slice_mmcos[slice_mmco_count] = .{ @intCast(mmco), @intCast(arg0), @intCast(arg1) };
                    slice_mmco_count += 1;
                }
            }
        }
      }
    }
    slice.cabac_init_idc = 0;
    if (pps.entropy_coding_mode and slice_type_mod != 2 and slice_type_mod != 4) {
        slice.cabac_init_idc = @intCast(br.ue());
        if (slice.cabac_init_idc > 2) return false;
    }
    slice.slice_qp_delta = br.se();
    if (slice.slice_qp_delta < -51 or slice.slice_qp_delta > 51) return false;
    slice.qp = pps.pic_init_qp + slice.slice_qp_delta;
    if (slice.qp < 0) slice.qp = 0;
    if (slice.qp > 51) slice.qp = 51;
    if (slice_type_mod == 3 or slice_type_mod == 4) {
        if (slice_type_mod == 4) _ = br.se();
        _ = br.se();
    }
    slice_db_disable = 0;
    slice_db_alpha_offset = 0;
    slice_db_beta_offset = 0;
    if (pps.deblocking_filter_control_present) {
        const disable_idc = br.ue();
        if (disable_idc > 2) return false;
        slice_db_disable = @intCast(disable_idc);
        if (disable_idc != 1) {
            const alpha_div2 = br.se();
            const beta_div2 = br.se();
            if (alpha_div2 < -6 or alpha_div2 > 6 or beta_div2 < -6 or beta_div2 > 6) return false;
            slice_db_alpha_offset = alpha_div2 * 2;
            slice_db_beta_offset = beta_div2 * 2;
        }
    }
    if (pps.num_slice_groups > 1) {
        return false;
    }
    slice.header_bits = br.pos;
    return br.ok;
}
export fn if_h264_parse_slice_header(nal: ?[*]const u8, len: usize, sps: ?*const H264Sps, pps: ?*const H264Pps, slice: ?*H264Slice) callconv(.c) c_int {
    const d = nal orelse return abi.ERR_INVALID;
    const sp = sps orelse return abi.ERR_INVALID;
    const pp = pps orelse return abi.ERR_INVALID;
    const sl = slice orelse return abi.ERR_INVALID;
    if (len < 2) return abi.ERR_PARSE;
    _ = c.memset(@ptrCast(sl), 0, @sizeOf(H264Slice));
    var rbsp_len: usize = 0;
    const rbsp = h264Rbsp(d, len, &rbsp_len) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(rbsp));
    const nal_type = rbsp[0] & 31;
    if (nal_type != 1 and nal_type != 5) return abi.ERR_UNSUPPORTED;
    var br = H264Bits{ .data = rbsp, .len = rbsp_len, .pos = 8, .ok = true };
    if (!h264SliceHeaderBits(&br, nal_type, (rbsp[0] >> 5) & 3, sp, pp, sl)) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_h264_frame_free(frame: ?*H264Frame) callconv(.c) void {
    const f = frame orelse return;
    if (f.y) |p| c.free(@ptrCast(p));
    if (f.u) |p| c.free(@ptrCast(p));
    if (f.v) |p| c.free(@ptrCast(p));
    f.y = null;
    f.u = null;
    f.v = null;
    f.width = 0;
    f.height = 0;
}
fn vlcDecode(br: *H264Bits, table: []const VlcEntry) ?VlcEntry {
    var code: u32 = 0;
    var length: u32 = 0;
    while (length < 24) {
        code = (code << 1) | br.bit();
        length += 1;
        for (table) |entry| {
            if (entry.len == length and entry.code == code) return entry;
        }
        if (!br.ok) return null;
    }
    return null;
}
const CavlcResult = struct { total: usize, levels: [16]i32 };
fn cavlcResidual(br: *H264Bits, max_coeff: usize, nc: i32) ?CavlcResult {
    var result = CavlcResult{ .total = 0, .levels = @splat(0) };
    const col: usize = if (nc == -1) 4 else if (nc == -2) 5 else if (nc < 2) 0 else if (nc < 4) 1 else if (nc < 8) 2 else 3;
    const token = vlcDecode(br, &coeff_token_table[col]) orelse return null;
    const total: usize = token.total;
    const t1: usize = token.t1;
    if (total > max_coeff) return null;
    result.total = total;
    if (total == 0) return result;
    var coeff: [16]i32 = @splat(0);
    var idx: usize = total;
    var i: usize = 0;
    while (i < t1) : (i += 1) {
        idx -= 1;
        coeff[idx] = if (br.bit() == 1) -1 else 1;
    }
    var suffix_length: u32 = if (total > 10 and t1 < 3) 1 else 0;
    var first_level = true;
    while (idx > 0) {
        idx -= 1;
        var prefix: u32 = 0;
        while (br.bit() == 0) {
            prefix += 1;
            if (prefix > 32 or !br.ok) return null;
        }
        var suffix_size: u32 = suffix_length;
        if (prefix == 14 and suffix_length == 0) {
            suffix_size = 4;
        } else if (prefix >= 15) {
            suffix_size = prefix - 3;
        }
        var level_code: i64 = @as(i64, @min(prefix, 15)) << @intCast(suffix_length);
        if (suffix_size > 0) level_code += br.bits(suffix_size);
        if (prefix >= 15 and suffix_length == 0) level_code += 15;
        if (prefix >= 16) level_code += (@as(i64, 1) << @intCast(prefix - 3)) - 4096;
        if (first_level and t1 < 3) level_code += 2;
        first_level = false;
        var level: i64 = (level_code + 2) >> 1;
        if ((level_code & 1) != 0) level = -level;
        if (level > 100000 or level < -100000) return null;
        coeff[idx] = @intCast(level);
        if (suffix_length == 0) suffix_length = 1;
        const abs_level: u64 = @intCast(if (level < 0) -level else level);
        if (abs_level > (@as(u64, 3) << @intCast(suffix_length - 1)) and suffix_length < 6) suffix_length += 1;
    }
    var total_zeros: usize = 0;
    if (total < max_coeff) {
        if (max_coeff == 4) {
            if (total > 3) return null;
            const entry = vlcDecode(br, &total_zeros_2x2[total - 1]) orelse return null;
            total_zeros = entry.total;
        } else {
            const entry = vlcDecode(br, &total_zeros_4x4[total - 1]) orelse return null;
            total_zeros = entry.total;
        }
    }
    var zeros_left = total_zeros;
    var positions: [16]usize = @splat(0);
    var run_idx: usize = total;
    while (run_idx > 1) {
        run_idx -= 1;
        var run_before: usize = 0;
        if (zeros_left > 0) {
            const table_idx = @min(zeros_left, 7) - 1;
            const entry = vlcDecode(br, &run_before_table[table_idx]) orelse return null;
            run_before = entry.total;
            if (run_before > zeros_left) return null;
            zeros_left -= run_before;
        }
        positions[run_idx] = run_before;
    }
    positions[0] = zeros_left;
    var scan_pos: usize = 0;
    i = 0;
    while (i < total) : (i += 1) {
        scan_pos += positions[i];
        if (scan_pos >= max_coeff) return null;
        result.levels[scan_pos] = coeff[i];
        scan_pos += 1;
    }
    if (!br.ok) return null;
    return result;
}
const zigzag4 = [16]usize{ 0, 1, 4, 8, 5, 2, 3, 6, 9, 12, 13, 10, 7, 11, 14, 15 };
const norm_adjust = [6][3]i32{ .{ 10, 16, 13 }, .{ 11, 18, 14 }, .{ 13, 20, 16 }, .{ 14, 23, 18 }, .{ 16, 25, 20 }, .{ 18, 29, 23 } };
fn levelScale(qp: i32, pos: usize) i32 {
    const row: usize = pos / 4;
    const col: usize = pos % 4;
    const cat: usize = if ((row % 2) == 0 and (col % 2) == 0) 0 else if ((row % 2) == 1 and (col % 2) == 1) 1 else 2;
    return 16 * norm_adjust[@intCast(@mod(qp, 6))][cat];
}
fn dequantBlock(levels: *const [16]i32, qp: i32, dc_override: ?i32, out: *[16]i32, list_idx: usize) void {
    const shift = @divFloor(qp, 6) - 4;
    var i: usize = 0;
    while (i < 16) : (i += 1) {
        const scaled = levels[i] * (levelScale(qp, i) >> 4) * scaling_lists[list_idx][i];
        if (shift >= 0) {
            out[i] = scaled << @intCast(shift);
        } else {
            out[i] = (scaled + (@as(i32, 1) << @intCast(-shift - 1))) >> @intCast(-shift);
        }
    }
    if (dc_override) |dc| out[0] = dc;
}
fn idct4Add(d: *const [16]i32, plane: [*]u8, stride: usize, x: usize, y: usize) void {
    var t: [16]i32 = @splat(0);
    var row: usize = 0;
    while (row < 4) : (row += 1) {
        const r0 = d[row * 4];
        const r1 = d[row * 4 + 1];
        const r2 = d[row * 4 + 2];
        const r3 = d[row * 4 + 3];
        const e = r0 + r2;
        const f = r0 - r2;
        const g = (r1 >> 1) - r3;
        const h = r1 + (r3 >> 1);
        t[row * 4] = e + h;
        t[row * 4 + 1] = f + g;
        t[row * 4 + 2] = f - g;
        t[row * 4 + 3] = e - h;
    }
    var col: usize = 0;
    while (col < 4) : (col += 1) {
        const c0 = t[col];
        const c1 = t[4 + col];
        const c2 = t[8 + col];
        const c3 = t[12 + col];
        const e = c0 + c2;
        const f = c0 - c2;
        const g = (c1 >> 1) - c3;
        const h = c1 + (c3 >> 1);
        const o = [4]i32{ e + h, f + g, f - g, e - h };
        var i: usize = 0;
        while (i < 4) : (i += 1) {
            const idx = (y + i) * stride + x + col;
            var v: i32 = plane[idx] + ((o[i] + 32) >> 6);
            if (v < 0) v = 0;
            if (v > 255) v = 255;
            plane[idx] = @intCast(v);
        }
    }
}
const zigzag8 = [64]usize{ 0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63 };
const norm_adjust8 = [6][6]i32{ .{ 20, 18, 32, 19, 25, 24 }, .{ 22, 19, 35, 21, 28, 26 }, .{ 26, 23, 42, 24, 33, 31 }, .{ 28, 25, 45, 26, 35, 33 }, .{ 32, 28, 51, 30, 40, 38 }, .{ 36, 32, 58, 34, 46, 43 } };
fn levelScale8(qp: i32, pos: usize) i32 {
    const row = pos / 8;
    const col = pos % 8;
    const cat: usize = if (row % 4 == 0 and col % 4 == 0) 0 else if (row % 2 == 1 and col % 2 == 1) 1 else if (row % 4 == 2 and col % 4 == 2) 2 else if ((row % 4 == 0 and col % 2 == 1) or (row % 2 == 1 and col % 4 == 0)) 3 else if ((row % 4 == 0 and col % 4 == 2) or (row % 4 == 2 and col % 4 == 0)) 4 else 5;
    return 16 * norm_adjust8[@intCast(@mod(qp, 6))][cat];
}
fn dequant8Block(levels: *const [64]i32, qp: i32, out: *[64]i32, list_idx: usize) void {
    const qdiv = @divFloor(qp, 6);
    for (0..64) |i| {
        const scaled = levels[i] * (levelScale8(qp, i) >> 4) * scaling_lists[list_idx][i];
        if (qp >= 36) {
            out[i] = scaled << @intCast(qdiv - 6);
        } else {
            out[i] = (scaled + (@as(i32, 1) << @intCast(5 - qdiv))) >> @intCast(6 - qdiv);
        }
    }
}
fn idct8_1d(d: *const [8]i32) [8]i32 {
    const e0 = d[0] + d[4];
    const e1 = -d[3] + d[5] - d[7] - (d[7] >> 1);
    const e2 = d[0] - d[4];
    const e3 = d[1] + d[7] - d[3] - (d[3] >> 1);
    const e4 = (d[2] >> 1) - d[6];
    const e5 = -d[1] + d[7] + d[5] + (d[5] >> 1);
    const e6 = d[2] + (d[6] >> 1);
    const e7 = d[3] + d[5] + d[1] + (d[1] >> 1);
    const f0 = e0 + e6;
    const f1 = e1 + (e7 >> 2);
    const f2 = e2 + e4;
    const f3 = e3 + (e5 >> 2);
    const f4 = e2 - e4;
    const f5 = (e3 >> 2) - e5;
    const f6 = e0 - e6;
    const f7 = e7 - (e1 >> 2);
    return .{ f0 + f7, f2 + f5, f4 + f3, f6 + f1, f6 - f1, f4 - f3, f2 - f5, f0 - f7 };
}
fn idct8Add(d: *const [64]i32, plane: [*]u8, stride: usize, x: usize, y: usize) void {
    var t: [64]i32 = @splat(0);
    for (0..8) |row| {
        var inp: [8]i32 = undefined;
        for (0..8) |i| inp[i] = d[row * 8 + i];
        const o = idct8_1d(&inp);
        for (0..8) |i| t[row * 8 + i] = o[i];
    }
    for (0..8) |col| {
        var inp: [8]i32 = undefined;
        for (0..8) |i| inp[i] = t[i * 8 + col];
        const o = idct8_1d(&inp);
        for (0..8) |i| {
            const idx = (y + i) * stride + x + col;
            var v: i32 = plane[idx] + ((o[i] + 32) >> 6);
            if (v < 0) v = 0;
            if (v > 255) v = 255;
            plane[idx] = @intCast(v);
        }
    }
}

const H264Dec = struct {
    sps: *const H264Sps,
    pps: *const H264Pps,
    mb_w: usize,
    mb_h: usize,
    y: [*]u8,
    u: [*]u8,
    v: [*]u8,
    y_stride: usize,
    c_stride: usize,
    nz_luma: [*]i32,
    nz_chroma: [*]i32,
    pred_modes: [*]i32,
    dc_nz: [*]i32,
    nonzero: usize,
    mb_qp: [*]i32,
    mb_t8: [*]bool,
};
fn clip255(v: i32) u8 {
    if (v < 0) return 0;
    if (v > 255) return 255;
    return @intCast(v);
}
fn predictI4x4(dec: *H264Dec, mb_x: usize, mb_y: usize, bx: usize, by: usize, mode: i32) void {
    const x0 = mb_x * 16 + bx * 4;
    const y0 = mb_y * 16 + by * 4;
    const stride = dec.y_stride;
    const plane = dec.y;
    const have_left = x0 > 0;
    const have_top = y0 > 0;
    const blk_index = by * 4 + bx;
    const top_right_blocked = blk_index == 5 or blk_index == 7 or blk_index == 11 or blk_index == 13 or blk_index == 15;
    const have_top_right = have_top and !top_right_blocked and (bx < 3 or mb_x + 1 < dec.mb_w);
    var top: [8]i32 = @splat(128);
    var left: [4]i32 = @splat(128);
    var corner: i32 = 128;
    if (have_top) {
        var i: usize = 0;
        while (i < 4) : (i += 1) top[i] = plane[(y0 - 1) * stride + x0 + i];
        if (have_top_right) {
            i = 0;
            while (i < 4) : (i += 1) {
                const sx = x0 + 4 + i;
                top[4 + i] = if (sx < stride) plane[(y0 - 1) * stride + sx] else top[3];
            }
        } else {
            top[4] = top[3];
            top[5] = top[3];
            top[6] = top[3];
            top[7] = top[3];
        }
    }
    if (have_left) {
        var i: usize = 0;
        while (i < 4) : (i += 1) left[i] = plane[(y0 + i) * stride + x0 - 1];
    }
    if (have_left and have_top) corner = plane[(y0 - 1) * stride + x0 - 1];
    if (!have_top and have_left) {
        for (0..8) |i| top[i] = left[0];
        corner = left[0];
    }
    if (!have_left and have_top) {
        for (0..4) |i| left[i] = top[0];
        corner = top[0];
    }
    var pred: [16]i32 = @splat(128);
    var yy: usize = 0;
    while (yy < 4) : (yy += 1) {
        var xx: usize = 0;
        while (xx < 4) : (xx += 1) {
            var val: i32 = 128;
            switch (mode) {
                0 => val = top[xx],
                1 => val = left[yy],
                2 => {
                    if (have_left and have_top) {
                        val = (top[0] + top[1] + top[2] + top[3] + left[0] + left[1] + left[2] + left[3] + 4) >> 3;
                    } else if (have_top) {
                        val = (top[0] + top[1] + top[2] + top[3] + 2) >> 2;
                    } else if (have_left) {
                        val = (left[0] + left[1] + left[2] + left[3] + 2) >> 2;
                    } else {
                        val = 128;
                    }
                },
                3 => {
                    const idx = xx + yy;
                    if (idx < 6) {
                        val = (top[idx] + 2 * top[idx + 1] + top[idx + 2] + 2) >> 2;
                    } else {
                        val = (top[6] + 3 * top[7] + 2) >> 2;
                    }
                },
                4 => {
                    const xi: i32 = @intCast(xx);
                    const yi: i32 = @intCast(yy);
                    if (xi > yi) {
                        const a = xi - yi - 2;
                        const va = if (a < 0) corner else top[@intCast(a)];
                        const b = xi - yi - 1;
                        const vb = if (b < 0) corner else top[@intCast(b)];
                        val = (va + 2 * vb + top[@intCast(xi - yi)] + 2) >> 2;
                    } else if (xi < yi) {
                        const a = yi - xi - 2;
                        const va = if (a < 0) corner else left[@intCast(a)];
                        const b = yi - xi - 1;
                        const vb = if (b < 0) corner else left[@intCast(b)];
                        val = (va + 2 * vb + left[@intCast(yi - xi)] + 2) >> 2;
                    } else {
                        val = (left[0] + 2 * corner + top[0] + 2) >> 2;
                    }
                },
                5 => {
                    const z = 2 * @as(i32, @intCast(xx)) - @as(i32, @intCast(yy));
                    const xi: i32 = @intCast(xx);
                    const yi: i32 = @intCast(yy);
                    if (z >= 0 and (z & 1) == 0) {
                        const a = xi - (yi >> 1) - 1;
                        const va = if (a < 0) corner else top[@intCast(a)];
                        val = (va + top[@intCast(xi - (yi >> 1))] + 1) >> 1;
                    } else if (z > 0) {
                        const a = xi - (yi >> 1) - 2;
                        const va = if (a < 0) corner else top[@intCast(a)];
                        const b = xi - (yi >> 1) - 1;
                        const vb = if (b < 0) corner else top[@intCast(b)];
                        val = (va + 2 * vb + top[@intCast(xi - (yi >> 1))] + 2) >> 2;
                    } else if (z == -1) {
                        val = (left[0] + 2 * corner + top[0] + 2) >> 2;
                    } else {
                        const a = yi - 2 * xi - 3;
                        const va = if (a < 0) corner else left[@intCast(a)];
                        val = (left[@intCast(yi - 2 * xi - 1)] + 2 * left[@intCast(yi - 2 * xi - 2)] + va + 2) >> 2;
                    }
                },
                6 => {
                    const z = 2 * @as(i32, @intCast(yy)) - @as(i32, @intCast(xx));
                    const xi: i32 = @intCast(xx);
                    const yi: i32 = @intCast(yy);
                    if (z >= 0 and (z & 1) == 0) {
                        const a = yi - (xi >> 1) - 1;
                        const va = if (a < 0) corner else left[@intCast(a)];
                        val = (va + left[@intCast(yi - (xi >> 1))] + 1) >> 1;
                    } else if (z > 0) {
                        const a = yi - (xi >> 1) - 2;
                        const va = if (a < 0) corner else left[@intCast(a)];
                        const b = yi - (xi >> 1) - 1;
                        const vb = if (b < 0) corner else left[@intCast(b)];
                        val = (va + 2 * vb + left[@intCast(yi - (xi >> 1))] + 2) >> 2;
                    } else if (z == -1) {
                        val = (top[0] + 2 * corner + left[0] + 2) >> 2;
                    } else {
                        const a = xi - 2 * yi - 3;
                        const va = if (a < 0) corner else top[@intCast(a)];
                        val = (top[@intCast(xi - 2 * yi - 1)] + 2 * top[@intCast(xi - 2 * yi - 2)] + va + 2) >> 2;
                    }
                },
                7 => {
                    const z = xx + (yy >> 1);
                    if ((yy & 1) == 0) {
                        val = (top[z] + top[z + 1] + 1) >> 1;
                    } else {
                        val = (top[z] + 2 * top[z + 1] + top[z + 2] + 2) >> 2;
                    }
                },
                8 => {
                    const z = yy + (xx >> 1);
                    if (z < 3) {
                        if ((xx & 1) == 0) {
                            val = (left[z] + left[z + 1] + 1) >> 1;
                        } else {
                            const l2 = if (z + 2 > 3) left[3] else left[z + 2];
                            val = (left[z] + 2 * left[z + 1] + l2 + 2) >> 2;
                        }
                    } else if (z == 3) {
                        val = left[3];
                    } else {
                        val = left[3];
                    }
                },
                else => val = 128,
            }
            pred[yy * 4 + xx] = val;
        }
    }
    yy = 0;
    while (yy < 4) : (yy += 1) {
        var xx: usize = 0;
        while (xx < 4) : (xx += 1) {
            plane[(y0 + yy) * stride + x0 + xx] = clip255(pred[yy * 4 + xx]);
        }
    }
}
fn predictI8x8(dec: *H264Dec, mb_x: usize, mb_y: usize, bx8: usize, by8: usize, mode: i32) void {
    const x0 = mb_x * 16 + bx8 * 8;
    const y0 = mb_y * 16 + by8 * 8;
    const stride = dec.y_stride;
    const plane = dec.y;
    const have_left = x0 > 0;
    const have_top = y0 > 0;
    const have_top_right = have_top and !(bx8 == 1 and by8 == 1) and (bx8 == 0 or mb_x + 1 < dec.mb_w);
    var top_raw: [16]i32 = @splat(128);
    var left_raw: [8]i32 = @splat(128);
    var corner_raw: i32 = 128;
    if (have_top) {
        for (0..8) |i| top_raw[i] = plane[(y0 - 1) * stride + x0 + i];
        if (have_top_right) {
            for (0..8) |i| {
                const sx = x0 + 8 + i;
                top_raw[8 + i] = if (sx < stride) plane[(y0 - 1) * stride + sx] else top_raw[7];
            }
        } else {
            for (0..8) |i| top_raw[8 + i] = top_raw[7];
        }
    }
    if (have_left) {
        for (0..8) |i| left_raw[i] = plane[(y0 + i) * stride + x0 - 1];
    }
    if (have_left and have_top) corner_raw = plane[(y0 - 1) * stride + x0 - 1];
    if (!have_top and have_left) {
        for (0..16) |i| top_raw[i] = left_raw[0];
        corner_raw = left_raw[0];
    }
    if (!have_left and have_top) {
        for (0..8) |i| left_raw[i] = top_raw[0];
        corner_raw = top_raw[0];
    }
    var te: [17]i32 = @splat(128);
    var le: [9]i32 = @splat(128);
    if (have_top and have_left) {
        te[0] = (top_raw[0] + 2 * corner_raw + left_raw[0] + 2) >> 2;
    } else {
        te[0] = corner_raw;
    }
    le[0] = te[0];
    if (have_top) {
        te[1] = if (have_left) (corner_raw + 2 * top_raw[0] + top_raw[1] + 2) >> 2 else (3 * top_raw[0] + top_raw[1] + 2) >> 2;
        for (1..15) |i| te[i + 1] = (top_raw[i - 1] + 2 * top_raw[i] + top_raw[i + 1] + 2) >> 2;
        te[16] = (top_raw[14] + 3 * top_raw[15] + 2) >> 2;
    } else {
        for (0..16) |i| te[i + 1] = top_raw[i];
    }
    if (have_left) {
        le[1] = if (have_top) (corner_raw + 2 * left_raw[0] + left_raw[1] + 2) >> 2 else (3 * left_raw[0] + left_raw[1] + 2) >> 2;
        for (1..7) |i| le[i + 1] = (left_raw[i - 1] + 2 * left_raw[i] + left_raw[i + 1] + 2) >> 2;
        le[8] = (left_raw[6] + 3 * left_raw[7] + 2) >> 2;
    } else {
        for (0..8) |i| le[i + 1] = left_raw[i];
    }
    var dc: i32 = 128;
    if (have_top and have_left) {
        var sum: i32 = 0;
        for (0..8) |i| sum += te[i + 1] + le[i + 1];
        dc = (sum + 8) >> 4;
    } else if (have_top) {
        var sum: i32 = 0;
        for (0..8) |i| sum += te[i + 1];
        dc = (sum + 4) >> 3;
    } else if (have_left) {
        var sum: i32 = 0;
        for (0..8) |i| sum += le[i + 1];
        dc = (sum + 4) >> 3;
    }
    for (0..8) |yy| {
        for (0..8) |xx| {
            const xi: i32 = @intCast(xx);
            const yi: i32 = @intCast(yy);
            var val: i32 = dc;
            switch (mode) {
                0 => val = te[xx + 1],
                1 => val = le[yy + 1],
                2 => val = dc,
                3 => {
                    if (xx == 7 and yy == 7) {
                        val = (te[15] + 3 * te[16] + 2) >> 2;
                    } else {
                        const z = xx + yy;
                        val = (te[z + 1] + 2 * te[z + 2] + te[z + 3] + 2) >> 2;
                    }
                },
                4 => {
                    if (xi > yi) {
                        const a: usize = @intCast(xi - yi - 2 + 1);
                        val = (te[a] + 2 * te[a + 1] + te[a + 2] + 2) >> 2;
                    } else if (xi < yi) {
                        const a: usize = @intCast(yi - xi - 2 + 1);
                        val = (le[a] + 2 * le[a + 1] + le[a + 2] + 2) >> 2;
                    } else {
                        val = (te[1] + 2 * te[0] + le[1] + 2) >> 2;
                    }
                },
                5 => {
                    const z = 2 * xi - yi;
                    if (z >= 0 and (z & 1) == 0) {
                        const a: usize = @intCast(xi - (yi >> 1) - 1 + 1);
                        val = (te[a] + te[a + 1] + 1) >> 1;
                    } else if (z > 0) {
                        const a: usize = @intCast(xi - (yi >> 1) - 2 + 1);
                        val = (te[a] + 2 * te[a + 1] + te[a + 2] + 2) >> 2;
                    } else if (z == -1) {
                        val = (le[1] + 2 * le[0] + te[1] + 2) >> 2;
                    } else {
                        const a: usize = @intCast(yi - 2 * xi - 3 + 1);
                        val = (le[a + 2] + 2 * le[a + 1] + le[a] + 2) >> 2;
                    }
                },
                6 => {
                    const z = 2 * yi - xi;
                    if (z >= 0 and (z & 1) == 0) {
                        const a: usize = @intCast(yi - (xi >> 1) - 1 + 1);
                        val = (le[a] + le[a + 1] + 1) >> 1;
                    } else if (z > 0) {
                        const a: usize = @intCast(yi - (xi >> 1) - 2 + 1);
                        val = (le[a] + 2 * le[a + 1] + le[a + 2] + 2) >> 2;
                    } else if (z == -1) {
                        val = (le[1] + 2 * le[0] + te[1] + 2) >> 2;
                    } else {
                        const a: usize = @intCast(xi - 2 * yi - 3 + 1);
                        val = (te[a + 2] + 2 * te[a + 1] + te[a] + 2) >> 2;
                    }
                },
                7 => {
                    const z = xx + (yy >> 1);
                    if ((yy & 1) == 0) {
                        val = (te[z + 1] + te[z + 2] + 1) >> 1;
                    } else {
                        val = (te[z + 1] + 2 * te[z + 2] + te[z + 3] + 2) >> 2;
                    }
                },
                8 => {
                    const z = 2 * yi + xi;
                    const zz = yy + (xx >> 1);
                    if (z < 12 and (z & 1) == 0) {
                        val = (le[zz + 1] + le[zz + 2] + 1) >> 1;
                    } else if (z < 12) {
                        val = (le[zz + 1] + 2 * le[zz + 2] + le[zz + 3] + 2) >> 2;
                    } else if (z == 13) {
                        val = (le[7] + 3 * le[8] + 2) >> 2;
                    } else if (z == 12) {
                        val = (le[7] + le[8] + 1) >> 1;
                    } else {
                        val = le[8];
                    }
                },
                else => val = dc,
            }
            plane[(y0 + yy) * stride + x0 + xx] = clip255(val);
        }
    }
}

fn predictI16(dec: *H264Dec, mb_x: usize, mb_y: usize, mode: i32) void {
    const x0 = mb_x * 16;
    const y0 = mb_y * 16;
    const stride = dec.y_stride;
    const plane = dec.y;
    const have_left = x0 > 0;
    const have_top = y0 > 0;
    var top: [16]i32 = @splat(128);
    var left: [16]i32 = @splat(128);
    var corner: i32 = 128;
    if (have_top) {
        var i: usize = 0;
        while (i < 16) : (i += 1) top[i] = plane[(y0 - 1) * stride + x0 + i];
    }
    if (have_left) {
        var i: usize = 0;
        while (i < 16) : (i += 1) left[i] = plane[(y0 + i) * stride + x0 - 1];
    }
    if (have_left and have_top) corner = plane[(y0 - 1) * stride + x0 - 1];
    if (!have_top and have_left) {
        for (0..16) |i| top[i] = left[0];
        corner = left[0];
    }
    if (!have_left and have_top) {
        for (0..16) |i| left[i] = top[0];
        corner = top[0];
    }
    var dc: i32 = 128;
    if (have_left and have_top) {
        var sum: i32 = 0;
        for (top) |v| sum += v;
        for (left) |v| sum += v;
        dc = (sum + 16) >> 5;
    } else if (have_top) {
        var sum: i32 = 0;
        for (top) |v| sum += v;
        dc = (sum + 8) >> 4;
    } else if (have_left) {
        var sum: i32 = 0;
        for (left) |v| sum += v;
        dc = (sum + 8) >> 4;
    }
    var h: i32 = 0;
    var vcoef: i32 = 0;
    if (mode == 3) {
        var i: usize = 0;
        while (i < 8) : (i += 1) {
            const w: i32 = @intCast(i + 1);
            h += w * (top[8 + i] - if (i < 7) top[6 - i] else corner);
            vcoef += w * (left[8 + i] - if (i < 7) left[6 - i] else corner);
        }
    }
    const a: i32 = 16 * (top[15] + left[15]);
    const b: i32 = (5 * h + 32) >> 6;
    const ccoef: i32 = (5 * vcoef + 32) >> 6;
    var yy: usize = 0;
    while (yy < 16) : (yy += 1) {
        var xx: usize = 0;
        while (xx < 16) : (xx += 1) {
            var val: i32 = dc;
            if (mode == 0) {
                val = top[xx];
            } else if (mode == 1) {
                val = left[yy];
            } else if (mode == 3) {
                val = (a + b * (@as(i32, @intCast(xx)) - 7) + ccoef * (@as(i32, @intCast(yy)) - 7) + 16) >> 5;
            }
            plane[(y0 + yy) * stride + x0 + xx] = clip255(val);
        }
    }
}
fn predictChroma(dec: *H264Dec, mb_x: usize, mb_y: usize, mode: i32, plane: [*]u8) void {
    const x0 = mb_x * 8;
    const y0 = mb_y * 8;
    const stride = dec.c_stride;
    const have_left = x0 > 0;
    const have_top = y0 > 0;
    var top: [8]i32 = @splat(128);
    var left: [8]i32 = @splat(128);
    if (have_top) {
        var i: usize = 0;
        while (i < 8) : (i += 1) top[i] = plane[(y0 - 1) * stride + x0 + i];
    }
    if (have_left) {
        var i: usize = 0;
        while (i < 8) : (i += 1) left[i] = plane[(y0 + i) * stride + x0 - 1];
    }
    if (!have_top and have_left) {
        for (0..8) |i| top[i] = left[0];
    }
    if (!have_left and have_top) {
        for (0..8) |i| left[i] = top[0];
    }
    var yy: usize = 0;
    while (yy < 8) : (yy += 1) {
        var xx: usize = 0;
        while (xx < 8) : (xx += 1) {
            var val: i32 = 128;
            if (mode == 1) {
                val = left[yy];
            } else if (mode == 2) {
                val = top[xx];
            } else if (mode == 3) {
                const corner: i32 = if (have_top and have_left) plane[(y0 - 1) * stride + x0 - 1] else if (have_top) top[0] else if (have_left) left[0] else 128;
                var h: i32 = 0;
                var vcoef: i32 = 0;
                var i: usize = 0;
                while (i < 4) : (i += 1) {
                    const w: i32 = @intCast(i + 1);
                    const top_hi = top[4 + i];
                    const top_lo = if (i < 3) top[2 - i] else corner;
                    const left_hi = left[4 + i];
                    const left_lo = if (i < 3) left[2 - i] else corner;
                    h += w * (top_hi - top_lo);
                    vcoef += w * (left_hi - left_lo);
                }
                const a: i32 = 16 * (top[7] + left[7]);
                const b: i32 = (17 * h + 16) >> 5;
                const ccoef: i32 = (17 * vcoef + 16) >> 5;
                val = (a + b * (@as(i32, @intCast(xx)) - 3) + ccoef * (@as(i32, @intCast(yy)) - 3) + 16) >> 5;
            } else {
                const quad_x = xx / 4;
                const quad_y = yy / 4;
                var sum: i32 = 0;
                var count: i32 = 0;
                if (have_top and quad_y == 0) {
                    var i: usize = 0;
                    while (i < 4) : (i += 1) sum += top[quad_x * 4 + i];
                    count += 4;
                }
                if (have_left and quad_x == 0) {
                    var i: usize = 0;
                    while (i < 4) : (i += 1) sum += left[quad_y * 4 + i];
                    count += 4;
                }
                if (count == 0) {
                    if (have_top and have_left) {
                        var i: usize = 0;
                        while (i < 4) : (i += 1) sum += top[4 + i] + left[4 + i];
                        count = 8;
                    } else if (have_top) {
                        var i: usize = 0;
                        while (i < 4) : (i += 1) sum += top[quad_x * 4 + i];
                        count = 4;
                    } else if (have_left) {
                        var i: usize = 0;
                        while (i < 4) : (i += 1) sum += left[quad_y * 4 + i];
                        count = 4;
                    }
                }
                if (count > 0) val = @divTrunc(sum + @divTrunc(count, 2), count);
            }
            plane[(y0 + yy) * stride + x0 + xx] = clip255(val);
        }
    }
}
const cbp_intra = [48]u32{ 47, 31, 15, 0, 23, 27, 29, 30, 7, 11, 13, 14, 39, 43, 45, 46, 16, 3, 5, 10, 12, 19, 21, 26, 28, 35, 37, 42, 44, 1, 2, 4, 8, 17, 18, 20, 24, 6, 9, 22, 25, 32, 33, 34, 36, 40, 38, 41 };
const block_scan = [16]usize{ 0, 1, 4, 5, 2, 3, 6, 7, 8, 9, 12, 13, 10, 11, 14, 15 };
const chroma_qp_table = [52]i32{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 32, 33, 33, 34, 34, 35, 35, 36, 36, 37, 37, 37, 38, 38, 38, 39, 39, 39, 39 };
fn ncFor(_: *H264Dec, grid: [*]i32, grid_w: usize, gx: usize, gy: usize, mb_x: usize, mb_y: usize, local_x: usize, local_y: usize) i32 {
    const have_left = local_x > 0 or mb_x > 0;
    const have_top = local_y > 0 or mb_y > 0;
    var na: i32 = 0;
    var nb: i32 = 0;
    if (have_left) na = grid[gy * grid_w + gx - 1];
    if (have_top) nb = grid[(gy - 1) * grid_w + gx];
    if (have_left and have_top) return (na + nb + 1) >> 1;
    if (have_left) return na;
    if (have_top) return nb;
    return 0;
}
export fn if_h264_decode_i_slice(nal: ?[*]const u8, len: usize, sps: ?*const H264Sps, pps: ?*const H264Pps, out: ?*H264Frame, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    var slice: H264Slice = undefined;
    const rc = if_h264_parse_slice_header(nal, len, sps, pps, &slice);
    if (rc != abi.OK) return rc;
    if (@mod(slice.slice_type, 5) != 2) {
        abi.setErr(err, errcap, "not an I slice");
        return abi.ERR_UNSUPPORTED;
    }
    return if_h264_decode_slice(nal, len, sps, pps, null, null, out, err, errcap);
}
const Vp8Info = extern struct { keyframe: bool, version: c_int, show_frame: bool, first_partition_size: usize, width: c_int, height: c_int, horiz_scale: c_int, vert_scale: c_int, color_space: c_int, clamp_type: bool, segmentation_enabled: bool, filter_type: bool, filter_level: c_int, sharpness: c_int, quant_index: c_int, y_dc_delta: c_int, y2_dc_delta: c_int, y2_ac_delta: c_int, uv_dc_delta: c_int, uv_ac_delta: c_int };
const Vp8Bool = struct {
    data: [*]const u8,
    len: usize,
    pos: usize,
    value: u32,
    range: u32,
    bit_count: i32,
    ok: bool,
    fn init(data: [*]const u8, len: usize) Vp8Bool {
        var self = Vp8Bool{ .data = data, .len = len, .pos = 0, .value = 0, .range = 255, .bit_count = -8, .ok = true };
        var i: usize = 0;
        while (i < 2) : (i += 1) {
            self.value = (self.value << 8) | self.nextByte();
        }
        return self;
    }
    fn nextByte(self: *Vp8Bool) u32 {
        if (self.pos >= self.len) {
            self.ok = false;
            return 0;
        }
        const byte = self.data[self.pos];
        self.pos += 1;
        return byte;
    }
    fn readBit(self: *Vp8Bool, probability: u32) u32 {
        const split: u32 = 1 + (((self.range - 1) * probability) >> 8);
        var bit: u32 = 0;
        if (self.value >= (split << 8)) {
            bit = 1;
            self.range -= split;
            self.value -= split << 8;
        } else {
            self.range = split;
        }
        while (self.range < 128) {
            self.value <<= 1;
            self.range <<= 1;
            self.bit_count += 1;
            if (self.bit_count == 0) {
                self.bit_count = -8;
                self.value |= self.nextByte();
            }
        }
        return bit;
    }
    fn literal(self: *Vp8Bool, bits: u32) u32 {
        var v: u32 = 0;
        var i: u32 = 0;
        while (i < bits) : (i += 1) v = (v << 1) | self.readBit(128);
        return v;
    }
    fn signedLiteral(self: *Vp8Bool, bits: u32) i32 {
        const v: i32 = @intCast(self.literal(bits));
        return if (self.readBit(128) == 1) -v else v;
    }
};
export fn if_vp8_parse_frame(data: ?[*]const u8, len: usize, info: ?*Vp8Info) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(inf), 0, @sizeOf(Vp8Info));
    if (len < 3) return abi.ERR_PARSE;
    const tag = @as(u32, d[0]) | (@as(u32, d[1]) << 8) | (@as(u32, d[2]) << 16);
    inf.keyframe = (tag & 1) == 0;
    inf.version = @intCast((tag >> 1) & 7);
    inf.show_frame = ((tag >> 4) & 1) == 1;
    inf.first_partition_size = (tag >> 5) & 0x7ffff;
    if (3 + inf.first_partition_size > len) return abi.ERR_PARSE;
    if (!inf.keyframe) return abi.OK;
    if (len < 10) return abi.ERR_PARSE;
    if (d[3] != 0x9d or d[4] != 0x01 or d[5] != 0x2a) return abi.ERR_PARSE;
    const w_le = @as(u32, d[6]) | (@as(u32, d[7]) << 8);
    const h_le = @as(u32, d[8]) | (@as(u32, d[9]) << 8);
    inf.width = @intCast(w_le & 0x3fff);
    inf.horiz_scale = @intCast(w_le >> 14);
    inf.height = @intCast(h_le & 0x3fff);
    inf.vert_scale = @intCast(h_le >> 14);
    if (inf.width == 0 or inf.height == 0) return abi.ERR_PARSE;
    var bc = Vp8Bool.init(d + 10, len - 10);
    inf.color_space = @intCast(bc.readBit(128));
    inf.clamp_type = bc.readBit(128) == 1;
    inf.segmentation_enabled = bc.readBit(128) == 1;
    if (inf.segmentation_enabled) {
        const update_map = bc.readBit(128) == 1;
        if (bc.readBit(128) == 1) {
            _ = bc.readBit(128);
            var i: usize = 0;
            while (i < 4) : (i += 1) {
                if (bc.readBit(128) == 1) _ = bc.signedLiteral(7);
            }
            i = 0;
            while (i < 4) : (i += 1) {
                if (bc.readBit(128) == 1) _ = bc.signedLiteral(6);
            }
        }
        if (update_map) {
            var i: usize = 0;
            while (i < 3) : (i += 1) {
                if (bc.readBit(128) == 1) _ = bc.literal(8);
            }
        }
    }
    inf.filter_type = bc.readBit(128) == 1;
    inf.filter_level = @intCast(bc.literal(6));
    inf.sharpness = @intCast(bc.literal(3));
    if (bc.readBit(128) == 1) {
        if (bc.readBit(128) == 1) {
            var i: usize = 0;
            while (i < 4) : (i += 1) {
                if (bc.readBit(128) == 1) _ = bc.signedLiteral(6);
            }
            i = 0;
            while (i < 4) : (i += 1) {
                if (bc.readBit(128) == 1) _ = bc.signedLiteral(6);
            }
        }
    }
    _ = bc.literal(2);
    inf.quant_index = @intCast(bc.literal(7));
    if (bc.readBit(128) == 1) inf.y_dc_delta = bc.signedLiteral(4);
    if (bc.readBit(128) == 1) inf.y2_dc_delta = bc.signedLiteral(4);
    if (bc.readBit(128) == 1) inf.y2_ac_delta = bc.signedLiteral(4);
    if (bc.readBit(128) == 1) inf.uv_dc_delta = bc.signedLiteral(4);
    if (bc.readBit(128) == 1) inf.uv_ac_delta = bc.signedLiteral(4);
    if (!bc.ok) return abi.ERR_PARSE;
    return abi.OK;
}
const aes_sbox = [256]u8{
    0x63,0x7c,0x77,0x7b,0xf2,0x6b,0x6f,0xc5,0x30,0x01,0x67,0x2b,0xfe,0xd7,0xab,0x76,
    0xca,0x82,0xc9,0x7d,0xfa,0x59,0x47,0xf0,0xad,0xd4,0xa2,0xaf,0x9c,0xa4,0x72,0xc0,
    0xb7,0xfd,0x93,0x26,0x36,0x3f,0xf7,0xcc,0x34,0xa5,0xe5,0xf1,0x71,0xd8,0x31,0x15,
    0x04,0xc7,0x23,0xc3,0x18,0x96,0x05,0x9a,0x07,0x12,0x80,0xe2,0xeb,0x27,0xb2,0x75,
    0x09,0x83,0x2c,0x1a,0x1b,0x6e,0x5a,0xa0,0x52,0x3b,0xd6,0xb3,0x29,0xe3,0x2f,0x84,
    0x53,0xd1,0x00,0xed,0x20,0xfc,0xb1,0x5b,0x6a,0xcb,0xbe,0x39,0x4a,0x4c,0x58,0xcf,
    0xd0,0xef,0xaa,0xfb,0x43,0x4d,0x33,0x85,0x45,0xf9,0x02,0x7f,0x50,0x3c,0x9f,0xa8,
    0x51,0xa3,0x40,0x8f,0x92,0x9d,0x38,0xf5,0xbc,0xb6,0xda,0x21,0x10,0xff,0xf3,0xd2,
    0xcd,0x0c,0x13,0xec,0x5f,0x97,0x44,0x17,0xc4,0xa7,0x7e,0x3d,0x64,0x5d,0x19,0x73,
    0x60,0x81,0x4f,0xdc,0x22,0x2a,0x90,0x88,0x46,0xee,0xb8,0x14,0xde,0x5e,0x0b,0xdb,
    0xe0,0x32,0x3a,0x0a,0x49,0x06,0x24,0x5c,0xc2,0xd3,0xac,0x62,0x91,0x95,0xe4,0x79,
    0xe7,0xc8,0x37,0x6d,0x8d,0xd5,0x4e,0xa9,0x6c,0x56,0xf4,0xea,0x65,0x7a,0xae,0x08,
    0xba,0x78,0x25,0x2e,0x1c,0xa6,0xb4,0xc6,0xe8,0xdd,0x74,0x1f,0x4b,0xbd,0x8b,0x8a,
    0x70,0x3e,0xb5,0x66,0x48,0x03,0xf6,0x0e,0x61,0x35,0x57,0xb9,0x86,0xc1,0x1d,0x9e,
    0xe1,0xf8,0x98,0x11,0x69,0xd9,0x8e,0x94,0x9b,0x1e,0x87,0xe9,0xce,0x55,0x28,0xdf,
    0x8c,0xa1,0x89,0x0d,0xbf,0xe6,0x42,0x68,0x41,0x99,0x2d,0x0f,0xb0,0x54,0xbb,0x16,
};
const aes_inv_sbox = [256]u8{
    0x52,0x09,0x6a,0xd5,0x30,0x36,0xa5,0x38,0xbf,0x40,0xa3,0x9e,0x81,0xf3,0xd7,0xfb,
    0x7c,0xe3,0x39,0x82,0x9b,0x2f,0xff,0x87,0x34,0x8e,0x43,0x44,0xc4,0xde,0xe9,0xcb,
    0x54,0x7b,0x94,0x32,0xa6,0xc2,0x23,0x3d,0xee,0x4c,0x95,0x0b,0x42,0xfa,0xc3,0x4e,
    0x08,0x2e,0xa1,0x66,0x28,0xd9,0x24,0xb2,0x76,0x5b,0xa2,0x49,0x6d,0x8b,0xd1,0x25,
    0x72,0xf8,0xf6,0x64,0x86,0x68,0x98,0x16,0xd4,0xa4,0x5c,0xcc,0x5d,0x65,0xb6,0x92,
    0x6c,0x70,0x48,0x50,0xfd,0xed,0xb9,0xda,0x5e,0x15,0x46,0x57,0xa7,0x8d,0x9d,0x84,
    0x90,0xd8,0xab,0x00,0x8c,0xbc,0xd3,0x0a,0xf7,0xe4,0x58,0x05,0xb8,0xb3,0x45,0x06,
    0xd0,0x2c,0x1e,0x8f,0xca,0x3f,0x0f,0x02,0xc1,0xaf,0xbd,0x03,0x01,0x13,0x8a,0x6b,
    0x3a,0x91,0x11,0x41,0x4f,0x67,0xdc,0xea,0x97,0xf2,0xcf,0xce,0xf0,0xb4,0xe6,0x73,
    0x96,0xac,0x74,0x22,0xe7,0xad,0x35,0x85,0xe2,0xf9,0x37,0xe8,0x1c,0x75,0xdf,0x6e,
    0x47,0xf1,0x1a,0x71,0x1d,0x29,0xc5,0x89,0x6f,0xb7,0x62,0x0e,0xaa,0x18,0xbe,0x1b,
    0xfc,0x56,0x3e,0x4b,0xc6,0xd2,0x79,0x20,0x9a,0xdb,0xc0,0xfe,0x78,0xcd,0x5a,0xf4,
    0x1f,0xdd,0xa8,0x33,0x88,0x07,0xc7,0x31,0xb1,0x12,0x10,0x59,0x27,0x80,0xec,0x5f,
    0x60,0x51,0x7f,0xa9,0x19,0xb5,0x4a,0x0d,0x2d,0xe5,0x7a,0x9f,0x93,0xc9,0x9c,0xef,
    0xa0,0xe0,0x3b,0x4d,0xae,0x2a,0xf5,0xb0,0xc8,0xeb,0xbb,0x3c,0x83,0x53,0x99,0x61,
    0x17,0x2b,0x04,0x7e,0xba,0x77,0xd6,0x26,0xe1,0x69,0x14,0x63,0x55,0x21,0x0c,0x7d,
};
fn aesKeyExpand(key: *const [16]u8, round_keys: *[176]u8) void {
    _ = c.memcpy(round_keys, key, 16);
    const rcon = [10]u8{ 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36 };
    var i: usize = 16;
    while (i < 176) : (i += 4) {
        var temp = [4]u8{ round_keys[i - 4], round_keys[i - 3], round_keys[i - 2], round_keys[i - 1] };
        if (i % 16 == 0) {
            const t0 = aes_sbox[temp[1]] ^ rcon[i / 16 - 1];
            const t1 = aes_sbox[temp[2]];
            const t2 = aes_sbox[temp[3]];
            const t3 = aes_sbox[temp[0]];
            temp = .{ t0, t1, t2, t3 };
        }
        for (0..4) |k| round_keys[i + k] = round_keys[i - 16 + k] ^ temp[k];
    }
}
fn aesAddRoundKey(state: *[16]u8, round_keys: *const [176]u8, round: usize) void {
    for (0..16) |i| state[i] ^= round_keys[round * 16 + i];
}
fn aesShiftRows(state: *[16]u8) void {
    const s = state.*;
    for (0..4) |row| {
        for (0..4) |col| {
            state[col * 4 + row] = s[((col + row) % 4) * 4 + row];
        }
    }
}
fn aesInvShiftRows(state: *[16]u8) void {
    const s = state.*;
    for (0..4) |row| {
        for (0..4) |col| {
            state[col * 4 + row] = s[((col + 4 - row) % 4) * 4 + row];
        }
    }
}
fn gfMul8(a_in: u8, b_in: u8) u8 {
    var a: u16 = a_in;
    var b: u16 = b_in;
    var r: u16 = 0;
    while (b != 0) {
        if (b & 1 != 0) r ^= a;
        a <<= 1;
        if (a & 0x100 != 0) a ^= 0x11b;
        b >>= 1;
    }
    return @truncate(r);
}
fn aesMixColumns(state: *[16]u8) void {
    for (0..4) |col| {
        const a0 = state[col * 4];
        const a1 = state[col * 4 + 1];
        const a2 = state[col * 4 + 2];
        const a3 = state[col * 4 + 3];
        state[col * 4] = gfMul8(a0, 2) ^ gfMul8(a1, 3) ^ a2 ^ a3;
        state[col * 4 + 1] = a0 ^ gfMul8(a1, 2) ^ gfMul8(a2, 3) ^ a3;
        state[col * 4 + 2] = a0 ^ a1 ^ gfMul8(a2, 2) ^ gfMul8(a3, 3);
        state[col * 4 + 3] = gfMul8(a0, 3) ^ a1 ^ a2 ^ gfMul8(a3, 2);
    }
}
fn aesInvMixColumns(state: *[16]u8) void {
    for (0..4) |col| {
        const a0 = state[col * 4];
        const a1 = state[col * 4 + 1];
        const a2 = state[col * 4 + 2];
        const a3 = state[col * 4 + 3];
        state[col * 4] = gfMul8(a0, 14) ^ gfMul8(a1, 11) ^ gfMul8(a2, 13) ^ gfMul8(a3, 9);
        state[col * 4 + 1] = gfMul8(a0, 9) ^ gfMul8(a1, 14) ^ gfMul8(a2, 11) ^ gfMul8(a3, 13);
        state[col * 4 + 2] = gfMul8(a0, 13) ^ gfMul8(a1, 9) ^ gfMul8(a2, 14) ^ gfMul8(a3, 11);
        state[col * 4 + 3] = gfMul8(a0, 11) ^ gfMul8(a1, 13) ^ gfMul8(a2, 9) ^ gfMul8(a3, 14);
    }
}
fn aesEncryptBlock(key: *const [16]u8, input: *const [16]u8, output: *[16]u8) void {
    var round_keys: [176]u8 = undefined;
    aesKeyExpand(key, &round_keys);
    var state = input.*;
    aesAddRoundKey(&state, &round_keys, 0);
    var round: usize = 1;
    while (round < 10) : (round += 1) {
        for (0..16) |i| state[i] = aes_sbox[state[i]];
        aesShiftRows(&state);
        aesMixColumns(&state);
        aesAddRoundKey(&state, &round_keys, round);
    }
    for (0..16) |i| state[i] = aes_sbox[state[i]];
    aesShiftRows(&state);
    aesAddRoundKey(&state, &round_keys, 10);
    output.* = state;
}
fn aesDecryptBlock(key: *const [16]u8, input: *const [16]u8, output: *[16]u8) void {
    var round_keys: [176]u8 = undefined;
    aesKeyExpand(key, &round_keys);
    var state = input.*;
    aesAddRoundKey(&state, &round_keys, 10);
    var round: usize = 9;
    while (round >= 1) : (round -= 1) {
        aesInvShiftRows(&state);
        for (0..16) |i| state[i] = aes_inv_sbox[state[i]];
        aesAddRoundKey(&state, &round_keys, round);
        aesInvMixColumns(&state);
        if (round == 1) break;
    }
    aesInvShiftRows(&state);
    for (0..16) |i| state[i] = aes_inv_sbox[state[i]];
    aesAddRoundKey(&state, &round_keys, 0);
    output.* = state;
}
export fn if_aes128_encrypt_block(key: ?[*]const u8, input: ?[*]const u8, output: ?[*]u8) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const inp = input orelse return abi.ERR_INVALID;
    const out = output orelse return abi.ERR_INVALID;
    var kb: [16]u8 = undefined;
    var ib: [16]u8 = undefined;
    var ob: [16]u8 = undefined;
    _ = c.memcpy(&kb, k, 16);
    _ = c.memcpy(&ib, inp, 16);
    aesEncryptBlock(&kb, &ib, &ob);
    _ = c.memcpy(out, &ob, 16);
    return abi.OK;
}
export fn if_aes128_decrypt_block(key: ?[*]const u8, input: ?[*]const u8, output: ?[*]u8) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const inp = input orelse return abi.ERR_INVALID;
    const out = output orelse return abi.ERR_INVALID;
    var kb: [16]u8 = undefined;
    var ib: [16]u8 = undefined;
    var ob: [16]u8 = undefined;
    _ = c.memcpy(&kb, k, 16);
    _ = c.memcpy(&ib, inp, 16);
    aesDecryptBlock(&kb, &ib, &ob);
    _ = c.memcpy(out, &ob, 16);
    return abi.OK;
}
fn aesCtrCrypt(key: *const [16]u8, iv: [*]const u8, iv_len: usize, data: [*]u8, len: usize, counter_offset: u64) void {
    var counter: [16]u8 = @splat(0);
    const copy_len = if (iv_len > 16) 16 else iv_len;
    _ = c.memcpy(&counter, iv, copy_len);
    var block_index: u64 = counter_offset;
    var pos: usize = 0;
    while (pos < len) {
        var ctr = counter;
        var carry: u64 = block_index;
        var i: usize = 16;
        while (i > 0 and carry != 0) {
            i -= 1;
            const sum = @as(u64, ctr[i]) + (carry & 0xff);
            ctr[i] = @truncate(sum);
            carry = (carry >> 8) + (sum >> 8);
        }
        var keystream: [16]u8 = undefined;
        aesEncryptBlock(key, &ctr, &keystream);
        const chunk = if (len - pos > 16) 16 else len - pos;
        for (0..chunk) |k| data[pos + k] ^= keystream[k];
        pos += chunk;
        block_index += 1;
    }
}
export fn if_aes128_ctr_crypt(key: ?[*]const u8, iv: ?[*]const u8, iv_len: usize, data: ?[*]u8, len: usize) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const ivp = iv orelse return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (iv_len == 0 or iv_len > 16) return abi.ERR_INVALID;
    var kb: [16]u8 = undefined;
    _ = c.memcpy(&kb, k, 16);
    aesCtrCrypt(&kb, ivp, iv_len, d, len, 0);
    return abi.OK;
}
export fn if_aes128_cbc_decrypt(key: ?[*]const u8, iv: ?[*]const u8, iv_len: usize, data: ?[*]u8, len: usize) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const ivp = iv orelse return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (iv_len == 0 or iv_len > 16 or len % 16 != 0) return abi.ERR_INVALID;
    var kb: [16]u8 = undefined;
    _ = c.memcpy(&kb, k, 16);
    var prev: [16]u8 = @splat(0);
    _ = c.memcpy(&prev, ivp, iv_len);
    var pos: usize = 0;
    while (pos < len) : (pos += 16) {
        var block: [16]u8 = undefined;
        var plain: [16]u8 = undefined;
        _ = c.memcpy(&block, d + pos, 16);
        aesDecryptBlock(&kb, &block, &plain);
        for (0..16) |i| d[pos + i] = plain[i] ^ prev[i];
        prev = block;
    }
    return abi.OK;
}
export fn if_aes128_cbc_encrypt(key: ?[*]const u8, iv: ?[*]const u8, iv_len: usize, data: ?[*]u8, len: usize) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const ivp = iv orelse return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (iv_len == 0 or iv_len > 16 or len % 16 != 0) return abi.ERR_INVALID;
    var kb: [16]u8 = undefined;
    _ = c.memcpy(&kb, k, 16);
    var prev: [16]u8 = @splat(0);
    _ = c.memcpy(&prev, ivp, iv_len);
    var pos: usize = 0;
    while (pos < len) : (pos += 16) {
        var block: [16]u8 = undefined;
        var cipher: [16]u8 = undefined;
        for (0..16) |i| block[i] = d[pos + i] ^ prev[i];
        aesEncryptBlock(&kb, &block, &cipher);
        _ = c.memcpy(d + pos, &cipher, 16);
        prev = cipher;
    }
    return abi.OK;
}
fn b64Value(ch: u8) i32 {
    if (ch >= 'A' and ch <= 'Z') return ch - 'A';
    if (ch >= 'a' and ch <= 'z') return ch - 'a' + 26;
    if (ch >= '0' and ch <= '9') return ch - '0' + 52;
    if (ch == '+' or ch == '-') return 62;
    if (ch == '/' or ch == '_') return 63;
    return -1;
}
fn base64Decode(input: [*]const u8, len: usize, out: [*]u8, cap: usize) ?usize {
    var acc: u32 = 0;
    var acc_bits: u32 = 0;
    var written: usize = 0;
    for (0..len) |i| {
        const ch = input[i];
        if (ch == '=' or ch == ' ' or ch == '\n' or ch == '\r' or ch == '\t') continue;
        const v = b64Value(ch);
        if (v < 0) return null;
        acc = (acc << 6) | @as(u32, @intCast(v));
        acc_bits += 6;
        if (acc_bits >= 8) {
            acc_bits -= 8;
            if (written >= cap) return null;
            out[written] = @truncate(acc >> @intCast(acc_bits));
            written += 1;
        }
    }
    return written;
}
fn base64UrlEncode(input: [*]const u8, len: usize, out: [*]u8, cap: usize) ?usize {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    var written: usize = 0;
    var i: usize = 0;
    while (i < len) {
        const remaining = len - i;
        const b0: u32 = input[i];
        const b1: u32 = if (remaining > 1) input[i + 1] else 0;
        const b2: u32 = if (remaining > 2) input[i + 2] else 0;
        const triple = (b0 << 16) | (b1 << 8) | b2;
        const chars: usize = if (remaining >= 3) 4 else remaining + 1;
        for (0..chars) |k| {
            if (written >= cap) return null;
            out[written] = alphabet[(triple >> @intCast(18 - 6 * k)) & 63];
            written += 1;
        }
        i += 3;
    }
    return written;
}
const clearkey_system_id = [16]u8{ 0xe2, 0x71, 0x9d, 0x58, 0xa9, 0x85, 0xb3, 0xc9, 0x78, 0x1a, 0xb0, 0x30, 0xaf, 0x78, 0xd3, 0x0e };
const widevine_system_id = [16]u8{ 0xed, 0xef, 0x8b, 0xa9, 0x79, 0xd6, 0x4a, 0xce, 0xa3, 0xc8, 0x27, 0xdc, 0xd5, 0x1d, 0x21, 0xed };
const playready_system_id = [16]u8{ 0x9a, 0x04, 0xf0, 0x79, 0x98, 0x40, 0x42, 0x86, 0xab, 0x92, 0xe6, 0x5b, 0xe0, 0x88, 0x5f, 0x95 };
const fairplay_system_id = [16]u8{ 0x94, 0xce, 0x86, 0xfb, 0x07, 0x2f, 0x4f, 0xfd, 0x96, 0xe3, 0x93, 0xdf, 0x2d, 0x57, 0x26, 0xdb };
fn keySystemFromId(id: *const [16]u8) c_int {
    if (c.memcmp(id, &clearkey_system_id, 16) == 0) return 1;
    if (c.memcmp(id, &widevine_system_id, 16) == 0) return 2;
    if (c.memcmp(id, &playready_system_id, 16) == 0) return 3;
    if (c.memcmp(id, &fairplay_system_id, 16) == 0) return 4;
    return 0;
}
fn keySystemFromName(name: [*]const u8, len: usize) c_int {
    const names = [_][]const u8{ "org.w3.clearkey", "com.widevine.alpha", "com.microsoft.playready", "com.apple.fairplay" };
    for (names, 0..) |candidate, i| {
        if (candidate.len == len and c.memcmp(name, candidate.ptr, len) == 0) return @intCast(i + 1);
    }
    return 0;
}
const PsshInfo = extern struct { version: c_int, key_system: c_int, system_id: [16]u8, kid_count: usize, data_offset: usize, data_len: usize };
fn parsePssh(data: [*]const u8, len: usize, info: *PsshInfo, kids: ?[*][16]u8, kid_cap: usize) bool {
    if (len < 32) return false;
    var size: u64 = rd32be(data, 0);
    var header: usize = 8;
    if (size == 1) {
        if (len < 40) return false;
        size = rd64be(data, 8);
        header = 16;
    } else if (size == 0) {
        size = len;
    }
    if (size > len or size < header + 24) return false;
    if (!tagEq(data, 4, "pssh")) return false;
    const box_len: usize = @intCast(size);
    var pos = header;
    info.version = data[pos];
    pos += 4;
    _ = c.memcpy(&info.system_id, data + pos, 16);
    pos += 16;
    info.key_system = keySystemFromId(&info.system_id);
    info.kid_count = 0;
    if (info.version == 1) {
        if (pos + 4 > box_len) return false;
        const count = rd32be(data, pos);
        pos += 4;
        if (count > 1024 or pos + count * 16 > box_len) return false;
        info.kid_count = count;
        if (kids) |out| {
            const n = if (count < kid_cap) count else kid_cap;
            for (0..n) |i| _ = c.memcpy(&out[i], data + pos + i * 16, 16);
        }
        pos += count * 16;
    }
    if (pos + 4 > box_len) return false;
    const data_len = rd32be(data, pos);
    pos += 4;
    if (pos + data_len > box_len) return false;
    info.data_offset = pos;
    info.data_len = data_len;
    return true;
}
export fn if_pssh_parse(data: ?[*]const u8, len: usize, info: ?*PsshInfo, kids: ?[*][16]u8, kid_cap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(inf), 0, @sizeOf(PsshInfo));
    if (!parsePssh(d, len, inf, kids, kid_cap)) return abi.ERR_PARSE;
    return abi.OK;
}
const EmeKey = struct { kid: [16]u8, key: [16]u8, status: c_int };
const CdmPluginCallback = *const fn (user: ?*anyopaque, key_system: c_int, response: [*]const u8, response_len: usize, media_keys: *MediaKeys) callconv(.c) c_int;
var destroy_quarantine: [1024]?*anyopaque = @splat(null);
var destroy_quarantine_next: usize = 0;
fn quarantineFree(p: *anyopaque) void {
    if (destroy_quarantine[destroy_quarantine_next]) |old| c.free(old);
    destroy_quarantine[destroy_quarantine_next] = p;
    destroy_quarantine_next = (destroy_quarantine_next + 1) % destroy_quarantine.len;
}
const media_keys_magic: u32 = 0x4d4b4559;
const media_session_magic: u32 = 0x4d534553;
const media_source_magic: u32 = 0x4d534f55;
const source_buffer_magic: u32 = 0x53425546;
const MediaKeys = struct {
    magic: u32 = 0,
    destroy_pending: bool = false,
    key_system: c_int,
    keys: ?[*]EmeKey,
    key_len: usize,
    key_cap: usize,
    plugin: ?CdmPluginCallback,
    plugin_user: ?*anyopaque,
    next_session_id: u64,
    session_count: usize,
    total_event_bytes: usize = 0,
};
const EmeEvent = struct { type: c_int, data: ?[*]u8, len: usize };
const MediaKeySession = struct {
    magic: u32 = 0,
    keys: *MediaKeys,
    id: [32]u8,
    id_len: usize,
    state: c_int,
    kids: ?[*][16]u8,
    kid_len: usize,
    kid_cap: usize,
    events: ?[*]EmeEvent,
    event_len: usize,
    event_cap: usize,
    event_bytes: usize = 0,
    event_dropped: usize = 0,
    expiration: f64,
    session_type: c_int,
    message_type: c_int,
};
var eme_global_event_bytes: usize = 0;
var eme_global_keys: usize = 0;
var eme_global_sessions: usize = 0;
const eme_global_keys_max: usize = 64;
const eme_global_sessions_max: usize = 1024;
fn emeDropOldestEvent(session: *MediaKeySession) void {
    if (session.event_len == 0) return;
    const events = session.events orelse return;
    session.event_dropped += 1;
    const dropped = events[0].len;
    c.free(@ptrCast(events[0].data));
    if (session.event_len > 1) {
        _ = c.memmove(@ptrCast(events), @ptrCast(events + 1), (session.event_len - 1) * @sizeOf(EmeEvent));
    }
    session.event_len -= 1;
    session.event_bytes -= @min(session.event_bytes, dropped);
    session.keys.total_event_bytes -= @min(session.keys.total_event_bytes, dropped);
    eme_global_event_bytes -= @min(eme_global_event_bytes, dropped);
}
fn emeQueueEvent(session: *MediaKeySession, event_type: c_int, data: [*]const u8, len: usize) bool {
    if (len > 1048576) return false;
    while (session.event_len > 0 and (session.event_len >= 1024 or session.event_bytes + len > 16777216 or session.keys.total_event_bytes + len > 67108864 or eme_global_event_bytes + len > 134217728)) {
        emeDropOldestEvent(session);
    }
    if (session.keys.total_event_bytes + len > 67108864 or eme_global_event_bytes + len > 134217728) return false;
    if (session.event_len >= session.event_cap) {
        const new_cap = if (session.event_cap == 0) 8 else @min(session.event_cap * 2, 1024);
        const raw = c.realloc(@ptrCast(session.events), new_cap * @sizeOf(EmeEvent)) orelse return false;
        session.events = @ptrCast(@alignCast(raw));
        session.event_cap = new_cap;
    }
    var copy: ?[*]u8 = null;
    if (len > 0) {
        copy = abi.allocBytes(len) orelse return false;
        _ = c.memcpy(copy.?, data, len);
    }
    session.events.?[session.event_len] = .{ .type = event_type, .data = copy, .len = len };
    session.event_len += 1;
    session.event_bytes += len;
    session.keys.total_event_bytes += len;
    eme_global_event_bytes += len;
    return true;
}
fn emeAddKid(session: *MediaKeySession, kid: *const [16]u8) bool {
    for (0..session.kid_len) |i| {
        if (c.memcmp(&session.kids.?[i], kid, 16) == 0) return true;
    }
    if (session.kid_len >= 1024) return false;
    if (session.kid_len >= session.kid_cap) {
        const new_cap = if (session.kid_cap == 0) 8 else @min(session.kid_cap * 2, 1024);
        const raw = c.realloc(@ptrCast(session.kids), new_cap * 16) orelse return false;
        session.kids = @ptrCast(@alignCast(raw));
        session.kid_cap = new_cap;
    }
    session.kids.?[session.kid_len] = kid.*;
    session.kid_len += 1;
    return true;
}
fn emeFindKey(keys: *MediaKeys, kid: *const [16]u8) ?*EmeKey {
    if (keys.keys == null) return null;
    for (0..keys.key_len) |i| {
        if (c.memcmp(&keys.keys.?[i].kid, kid, 16) == 0) return &keys.keys.?[i];
    }
    return null;
}
export fn if_eme_add_key(keys: ?*MediaKeys, kid: ?[*]const u8, key: ?[*]const u8) callconv(.c) c_int {
    const mk = keys orelse return abi.ERR_INVALID;
    if (mk.magic != media_keys_magic or mk.destroy_pending) return abi.ERR_INVALID;
    const kidp = kid orelse return abi.ERR_INVALID;
    const keyp = key orelse return abi.ERR_INVALID;
    var kid_bytes: [16]u8 = undefined;
    _ = c.memcpy(&kid_bytes, kidp, 16);
    if (emeFindKey(mk, &kid_bytes)) |existing| {
        _ = c.memcpy(&existing.key, keyp, 16);
        existing.status = 0;
        return abi.OK;
    }
    if (mk.key_len >= 4096) return abi.ERR_OOM;
    if (mk.key_len >= mk.key_cap) {
        const new_cap = if (mk.key_cap == 0) 8 else @min(mk.key_cap * 2, 4096);
        const raw = c.realloc(@ptrCast(mk.keys), new_cap * @sizeOf(EmeKey)) orelse return abi.ERR_OOM;
        mk.keys = @ptrCast(@alignCast(raw));
        mk.key_cap = new_cap;
    }
    var entry = &mk.keys.?[mk.key_len];
    _ = c.memcpy(&entry.kid, kidp, 16);
    _ = c.memcpy(&entry.key, keyp, 16);
    entry.status = 0;
    mk.key_len += 1;
    return abi.OK;
}
export fn if_eme_key_system_supported(name: ?[*]const u8, len: usize) callconv(.c) bool {
    const n = name orelse return false;
    return keySystemFromName(n, len) == 1;
}
export fn if_eme_cdm_available(name: ?[*]const u8, len: usize) callconv(.c) bool {
    const n = name orelse return false;
    return keySystemFromName(n, len) == 1;
}
export fn if_eme_create_media_keys(name: ?[*]const u8, len: usize) callconv(.c) ?*MediaKeys {
    const n = name orelse return null;
    const system = keySystemFromName(n, len);
    if (system == 0) return null;
    if (eme_global_keys >= eme_global_keys_max) return null;
    const raw = c.calloc(1, @sizeOf(MediaKeys)) orelse return null;
    eme_global_keys += 1;
    const mk: *MediaKeys = @ptrCast(@alignCast(raw));
    mk.magic = media_keys_magic;
    mk.key_system = system;
    mk.next_session_id = 1;
    return mk;
}
export fn if_eme_destroy_media_keys(keys: ?*MediaKeys) callconv(.c) void {
    const mk = keys orelse return;
    if (mk.magic != media_keys_magic) return;
    if (mk.session_count > 0) {
        mk.destroy_pending = true;
        return;
    }
    mk.magic = 0;
    eme_global_keys -= @min(eme_global_keys, 1);
    c.free(@ptrCast(mk.keys));
    mk.keys = null;
    mk.key_len = 0;
    mk.key_cap = 0;
    quarantineFree(@ptrCast(mk));
}
export fn if_eme_register_cdm_plugin(keys: ?*MediaKeys, callback: ?CdmPluginCallback, user: ?*anyopaque) callconv(.c) c_int {
    const mk = keys orelse return abi.ERR_INVALID;
    if (mk.magic != media_keys_magic or mk.destroy_pending) return abi.ERR_INVALID;
    mk.plugin = callback;
    mk.plugin_user = user;
    return abi.OK;
}
export fn if_eme_create_session(keys: ?*MediaKeys) callconv(.c) ?*MediaKeySession {
    const mk = keys orelse return null;
    if (mk.magic != media_keys_magic or mk.destroy_pending) return null;
    if (mk.session_count >= 256) return null;
    if (eme_global_sessions >= eme_global_sessions_max) return null;
    const raw = c.calloc(1, @sizeOf(MediaKeySession)) orelse return null;
    eme_global_sessions += 1;
    const session: *MediaKeySession = @ptrCast(@alignCast(raw));
    session.magic = media_session_magic;
    session.keys = mk;
    session.state = 0;
    session.expiration = -1;
    const written = c.snprintf(&session.id, session.id.len, "session-%llu", mk.next_session_id);
    mk.next_session_id += 1;
    session.id_len = if (written > 0) @intCast(written) else 0;
    mk.session_count += 1;
    return session;
}
export fn if_eme_create_session_type(keys: ?*MediaKeys, session_type: c_int) callconv(.c) ?*MediaKeySession {
    if (session_type < 0 or session_type > 2) return null;
    const session = if_eme_create_session(keys) orelse return null;
    session.session_type = session_type;
    session.message_type = -1;
    return session;
}
export fn if_eme_session_type(session: ?*const MediaKeySession) callconv(.c) c_int {
    const s = session orelse return -1;
    if (s.magic != media_session_magic) return -1;
    return s.session_type;
}
export fn if_eme_message_type(session: ?*const MediaKeySession) callconv(.c) c_int {
    const s = session orelse return -1;
    if (s.magic != media_session_magic) return -1;
    return s.message_type;
}
export fn if_eme_load(session: ?*MediaKeySession, session_id: ?[*]const u8, session_id_len: usize) callconv(.c) c_int {
    const s = session orelse return abi.ERR_INVALID;
    if (s.magic != media_session_magic) return abi.ERR_INVALID;
    const id = session_id orelse return abi.ERR_INVALID;
    if (s.session_type == 0) return abi.ERR_UNSUPPORTED;
    if (s.state == 3) return abi.ERR_INVALID;
    if (session_id_len != s.id_len or c.memcmp(id, &s.id, session_id_len) != 0) return abi.ERR_NOT_FOUND;
    if (s.kid_len == 0) return abi.ERR_NOT_FOUND;
    s.state = 2;
    if (!emeQueueEvent(s, 2, "", 0)) return abi.ERR_OOM;
    return abi.OK;
}
fn emeCrc32(data: [*]const u8, len: usize) u32 {
    var crc: u32 = 0xffffffff;
    for (0..len) |i| {
        crc ^= data[i];
        for (0..8) |_| crc = if (crc & 1 != 0) (crc >> 1) ^ 0xedb88320 else crc >> 1;
    }
    return crc ^ 0xffffffff;
}
export fn if_eme_serialize_session(session: ?*const MediaKeySession, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const s = session orelse return abi.ERR_INVALID;
    if (s.magic != media_session_magic) return abi.ERR_INVALID;
    if (s.keys.key_system != 1) return abi.ERR_UNSUPPORTED;
    if (s.session_type == 0) return abi.ERR_UNSUPPORTED;
    const need = 6 + 1 + 1 + 1 + s.id_len + 8 + 2 + s.kid_len * 33 + 4;
    if (out_len) |p| p.* = need;
    const o = out orelse return abi.ERR_INVALID;
    if (cap < need) return abi.ERR_INVALID;
    var pos: usize = 0;
    _ = c.memcpy(o + pos, "AMEME1", 6);
    pos += 6;
    o[pos] = 1;
    pos += 1;
    o[pos] = @intCast(s.session_type);
    pos += 1;
    o[pos] = @intCast(s.id_len);
    pos += 1;
    _ = c.memcpy(o + pos, &s.id, s.id_len);
    pos += s.id_len;
    const exp_bits: u64 = @bitCast(s.expiration);
    for (0..8) |i| o[pos + i] = @intCast((exp_bits >> @intCast(i * 8)) & 0xff);
    pos += 8;
    o[pos] = @intCast(s.kid_len & 0xff);
    o[pos + 1] = @intCast((s.kid_len >> 8) & 0xff);
    pos += 2;
    for (0..s.kid_len) |i| {
        const kid = s.kids.?[i];
        _ = c.memcpy(o + pos, &kid, 16);
        pos += 16;
        if (emeFindKey(s.keys, &kid)) |entry| {
            _ = c.memcpy(o + pos, &entry.key, 16);
            o[pos + 16] = @intCast(entry.status);
        } else {
            _ = c.memset(o + pos, 0, 16);
            o[pos + 16] = 1;
        }
        pos += 17;
    }
    const crc = emeCrc32(o, pos);
    for (0..4) |i| o[pos + i] = @intCast((crc >> @intCast(i * 8)) & 0xff);
    return abi.OK;
}
export fn if_eme_restore_session(session: ?*MediaKeySession, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const s = session orelse return abi.ERR_INVALID;
    if (s.magic != media_session_magic) return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (s.keys.key_system != 1) return abi.ERR_UNSUPPORTED;
    if (s.session_type == 0 or s.state == 3) return abi.ERR_UNSUPPORTED;
    if (len < 23 or c.memcmp(d, "AMEME1", 6) != 0 or d[6] != 1) return abi.ERR_PARSE;
    if (d[7] != @as(u8, @intCast(s.session_type))) return abi.ERR_PARSE;
    const stored_crc: u32 = @as(u32, d[len - 4]) | (@as(u32, d[len - 3]) << 8) | (@as(u32, d[len - 2]) << 16) | (@as(u32, d[len - 1]) << 24);
    if (emeCrc32(d, len - 4) != stored_crc) return abi.ERR_PARSE;
    const id_len: usize = d[8];
    if (id_len == 0 or id_len > 31 or 9 + id_len + 10 > len) return abi.ERR_PARSE;
    var pos: usize = 9 + id_len;
    var exp_bits: u64 = 0;
    for (0..8) |i| exp_bits |= @as(u64, d[pos + i]) << @intCast(i * 8);
    pos += 8;
    const kid_count: usize = @as(usize, d[pos]) | (@as(usize, d[pos + 1]) << 8);
    pos += 2;
    if (kid_count > 1024) return abi.ERR_PARSE;
    if (pos + kid_count * 33 + 4 != len) return abi.ERR_PARSE;
    {
        const stored_exp: f64 = @bitCast(exp_bits);
        if (stored_exp != stored_exp) return abi.ERR_PARSE;
    }
    {
        var new_kids: usize = 0;
        var new_keys: usize = 0;
        for (0..kid_count) |i| {
            const kidp = d + pos + i * 33;
            var seen_kid = false;
            var seen_key = false;
            for (0..i) |j| {
                if (c.memcmp(kidp, d + pos + j * 33, 16) == 0) {
                    seen_kid = true;
                    seen_key = true;
                }
            }
            if (!seen_kid) {
                for (0..s.kid_len) |j| {
                    if (c.memcmp(kidp, &s.kids.?[j], 16) == 0) seen_kid = true;
                }
            }
            if (!seen_key) {
                var kid_bytes: [16]u8 = undefined;
                _ = c.memcpy(&kid_bytes, kidp, 16);
                if (emeFindKey(s.keys, &kid_bytes) != null) seen_key = true;
            }
            if (!seen_kid) new_kids += 1;
            if (!seen_key) new_keys += 1;
        }
        if (s.kid_len + new_kids > 1024) return abi.ERR_OOM;
        if (s.keys.key_len + new_keys > 4096) return abi.ERR_OOM;
    }
    _ = c.memset(&s.id, 0, s.id.len);
    _ = c.memcpy(&s.id, d + 9, id_len);
    s.id_len = id_len;
    s.expiration = @bitCast(exp_bits);
    for (0..kid_count) |_| {
        var kid: [16]u8 = undefined;
        _ = c.memcpy(&kid, d + pos, 16);
        if (!emeAddKid(s, &kid)) return abi.ERR_OOM;
        const rc = if_eme_add_key(s.keys, d + pos, d + pos + 16);
        if (rc != abi.OK) return rc;
        if (emeFindKey(s.keys, &kid)) |entry| entry.status = if (d[pos + 32] <= 6) d[pos + 32] else 1;
        pos += 33;
    }
    s.state = 2;
    if (!emeQueueEvent(s, 2, "", 0)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_eme_destroy_session(session: ?*MediaKeySession) callconv(.c) void {
    const s = session orelse return;
    if (s.magic != media_session_magic) return;
    s.magic = 0;
    eme_global_sessions -= @min(eme_global_sessions, 1);
    const mk = s.keys;
    if (mk.session_count > 0) mk.session_count -= 1;
    mk.total_event_bytes -= @min(mk.total_event_bytes, s.event_bytes);
    eme_global_event_bytes -= @min(eme_global_event_bytes, s.event_bytes);
    c.free(@ptrCast(s.kids));
    s.kids = null;
    s.kid_len = 0;
    s.kid_cap = 0;
    if (s.events) |events| {
        for (0..s.event_len) |i| c.free(@ptrCast(events[i].data));
        c.free(@ptrCast(events));
    }
    s.events = null;
    s.event_len = 0;
    s.event_cap = 0;
    s.event_bytes = 0;
    quarantineFree(@ptrCast(s));
    if (mk.destroy_pending and mk.session_count == 0 and mk.magic == media_keys_magic) {
        mk.magic = 0;
        eme_global_keys -= @min(eme_global_keys, 1);
        c.free(@ptrCast(mk.keys));
        mk.keys = null;
        mk.key_len = 0;
        mk.key_cap = 0;
        quarantineFree(@ptrCast(mk));
    }
}
export fn if_eme_session_id(session: ?*const MediaKeySession, out: ?[*]u8, cap: usize) callconv(.c) usize {
    const s = session orelse return 0;
    if (s.magic != media_session_magic) return 0;
    if (out) |o| {
        const n = if (s.id_len < cap) s.id_len else cap;
        if (n > 0) _ = c.memcpy(o, &s.id, n);
    }
    return s.id_len;
}
export fn if_eme_session_state(session: ?*const MediaKeySession) callconv(.c) c_int {
    const s = session orelse return -1;
    if (s.magic != media_session_magic) return -1;
    return s.state;
}
fn findJsonString(data: [*]const u8, len: usize, field: []const u8, start: usize, out: [*]u8, cap: usize, next_pos: *usize) bool {
    var i = start;
    while (i + field.len + 2 < len) : (i += 1) {
        if (data[i] == '"' and c.memcmp(data + i + 1, field.ptr, field.len) == 0 and data[i + 1 + field.len] == '"') {
            var j = i + 1 + field.len + 1;
            while (j < len and (data[j] == ' ' or data[j] == ':' or data[j] == '\t' or data[j] == '\n' or data[j] == '\r')) j += 1;
            if (j >= len or data[j] != '"') return false;
            j += 1;
            var written: usize = 0;
            while (j < len and data[j] != '"') : (j += 1) {
                if (written < cap) {
                    out[written] = data[j];
                    written += 1;
                }
            }
            if (j >= len) return false;
            next_pos.* = j + 1;
            if (written < cap) out[written] = 0;
            return written < cap;
        }
    }
    return false;
}
export fn if_eme_generate_request(session: ?*MediaKeySession, init_data_type: ?[*]const u8, init_data_type_len: usize, init_data: ?[*]const u8, init_data_len: usize, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const s = session orelse return abi.ERR_INVALID;
    if (s.magic != media_session_magic) return abi.ERR_INVALID;
    const dtype = init_data_type orelse return abi.ERR_INVALID;
    const data = init_data orelse return abi.ERR_INVALID;
    if (s.state == 3) {
        abi.setErr(err, errcap, "session closed");
        return abi.ERR_INVALID;
    }
    const is_cenc = init_data_type_len == 4 and c.memcmp(dtype, "cenc", 4) == 0;
    const is_keyids = init_data_type_len == 6 and c.memcmp(dtype, "keyids", 6) == 0;
    const is_webm = init_data_type_len == 4 and c.memcmp(dtype, "webm", 4) == 0;
    if (!is_cenc and !is_keyids and !is_webm) {
        abi.setErr(err, errcap, "unsupported init data type");
        return abi.ERR_UNSUPPORTED;
    }
    if (is_cenc) {
        var info: PsshInfo = undefined;
        _ = c.memset(@ptrCast(&info), 0, @sizeOf(PsshInfo));
        var kids_buf: [64][16]u8 = undefined;
        if (!parsePssh(data, init_data_len, &info, &kids_buf, 64)) {
            abi.setErr(err, errcap, "invalid pssh");
            return abi.ERR_PARSE;
        }
        if (info.key_system != 0 and info.key_system != s.keys.key_system) {
            abi.setErr(err, errcap, "pssh key system mismatch");
            return abi.ERR_INVALID;
        }
        const n = if (info.kid_count < 64) info.kid_count else 64;
        for (0..n) |i| {
            if (!emeAddKid(s, &kids_buf[i])) return abi.ERR_OOM;
        }
        if (s.keys.key_system != 1) {
            if (!emeQueueEvent(s, 1, data, init_data_len)) return abi.ERR_OOM;
            s.state = 1;
            return abi.OK;
        }
    } else if (is_webm) {
        if (init_data_len != 16) {
            abi.setErr(err, errcap, "webm init data must be a key id");
            return abi.ERR_PARSE;
        }
        var kid: [16]u8 = undefined;
        _ = c.memcpy(&kid, data, 16);
        if (!emeAddKid(s, &kid)) return abi.ERR_OOM;
    } else if (is_keyids) {
        var pos: usize = 0;
        while (true) {
            var text: [128]u8 = undefined;
            var next: usize = 0;
            if (!findJsonString(data, init_data_len, "kids", pos, &text, text.len, &next)) break;
            pos = next;
        }
        var scan: usize = 0;
        var in_string = false;
        var string_start: usize = 0;
        while (scan < init_data_len) : (scan += 1) {
            if (data[scan] == '"') {
                if (!in_string) {
                    in_string = true;
                    string_start = scan + 1;
                } else {
                    in_string = false;
                    const text_len = scan - string_start;
                    if (text_len >= 20 and text_len <= 24) {
                        var kid: [16]u8 = @splat(0);
                        if (base64Decode(data + string_start, text_len, &kid, 16)) |decoded| {
                            if (decoded == 16) {
                                if (!emeAddKid(s, &kid)) return abi.ERR_OOM;
                            }
                        }
                    }
                }
            }
        }
    }
    if (s.keys.key_system == 1) {
        var message: [8192]u8 = undefined;
        var pos: usize = 0;
        const prefix = "{\"kids\":[";
        _ = c.memcpy(&message, prefix.ptr, prefix.len);
        pos += prefix.len;
        for (0..s.kid_len) |i| {
            if (i > 0) {
                message[pos] = ',';
                pos += 1;
            }
            message[pos] = '"';
            pos += 1;
            const encoded = base64UrlEncode(&s.kids.?[i], 16, message[pos..].ptr, message.len - pos) orelse return abi.ERR_OOM;
            pos += encoded;
            message[pos] = '"';
            pos += 1;
        }
        const suffix = if (s.session_type == 1) "],\"type\":\"persistent-license\"}" else if (s.session_type == 2) "],\"type\":\"persistent-usage-record\"}" else "],\"type\":\"temporary\"}";
        _ = c.memcpy(message[pos..].ptr, suffix.ptr, suffix.len);
        pos += suffix.len;
        if (!emeQueueEvent(s, 1, &message, pos)) return abi.ERR_OOM;
    } else {
        if (!emeQueueEvent(s, 1, data, init_data_len)) return abi.ERR_OOM;
    }
    s.message_type = if (s.state == 2) 1 else 0;
    s.state = 1;
    return abi.OK;
}
export fn if_eme_update(session: ?*MediaKeySession, response: ?[*]const u8, response_len: usize, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const s = session orelse return abi.ERR_INVALID;
    if (s.magic != media_session_magic) return abi.ERR_INVALID;
    const data = response orelse return abi.ERR_INVALID;
    if (s.state == 3) {
        abi.setErr(err, errcap, "session closed");
        return abi.ERR_INVALID;
    }
    if (s.keys.key_system != 1) {
        if (s.keys.plugin) |plugin| {
            const rc = plugin(s.keys.plugin_user, s.keys.key_system, data, response_len, s.keys);
            if (rc != abi.OK) {
                abi.setErr(err, errcap, "cdm plugin rejected license");
                return rc;
            }
            s.state = 2;
            if (!emeQueueEvent(s, 2, "", 0)) return abi.ERR_OOM;
            return abi.OK;
        }
        abi.setErr(err, errcap, "platform cdm required for this key system");
        return abi.ERR_UNSUPPORTED;
    }
    var pos: usize = 0;
    var added: usize = 0;
    while (true) {
        var kid_text: [128]u8 = undefined;
        var key_text: [128]u8 = undefined;
        var after_kid: usize = 0;
        var after_key: usize = 0;
        const have_kid = findJsonString(data, response_len, "kid", pos, &kid_text, kid_text.len, &after_kid);
        const have_key = findJsonString(data, response_len, "k", pos, &key_text, key_text.len, &after_key);
        if (!have_kid or !have_key) break;
        var kid: [16]u8 = @splat(0);
        var key: [16]u8 = @splat(0);
        const kid_len = base64Decode(&kid_text, c.strlen(@ptrCast(&kid_text)), &kid, 16) orelse {
            abi.setErr(err, errcap, "invalid kid encoding");
            return abi.ERR_PARSE;
        };
        const key_len = base64Decode(&key_text, c.strlen(@ptrCast(&key_text)), &key, 16) orelse {
            abi.setErr(err, errcap, "invalid key encoding");
            return abi.ERR_PARSE;
        };
        if (kid_len != 16 or key_len != 16) {
            abi.setErr(err, errcap, "clearkey kid and key must be 16 bytes");
            return abi.ERR_PARSE;
        }
        const rc = if_eme_add_key(s.keys, &kid, &key);
        if (rc != abi.OK) return rc;
        if (!emeAddKid(s, &kid)) return abi.ERR_OOM;
        added += 1;
        pos = if (after_kid > after_key) after_kid else after_key;
    }
    if (added == 0) {
        abi.setErr(err, errcap, "no clearkey keys in license response");
        return abi.ERR_PARSE;
    }
    s.state = 2;
    if (!emeQueueEvent(s, 2, "", 0)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_eme_close(session: ?*MediaKeySession) callconv(.c) c_int {
    const s = session orelse return abi.ERR_INVALID;
    if (s.magic != media_session_magic) return abi.ERR_INVALID;
    s.state = 3;
    return abi.OK;
}
export fn if_eme_remove(session: ?*MediaKeySession) callconv(.c) c_int {
    const s = session orelse return abi.ERR_INVALID;
    if (s.magic != media_session_magic) return abi.ERR_INVALID;
    for (0..s.kid_len) |i| {
        if (emeFindKey(s.keys, &s.kids.?[i])) |entry| entry.status = 6;
    }
    s.message_type = 3;
    if (!emeQueueEvent(s, 3, "", 0)) return abi.ERR_OOM;
    if (!emeQueueEvent(s, 2, "", 0)) return abi.ERR_OOM;
    s.state = 3;
    return abi.OK;
}
export fn if_eme_poll_event(session: ?*MediaKeySession, event_type: ?*c_int, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) bool {
    const s = session orelse return false;
    if (s.magic != media_session_magic) return false;
    if (s.event_len == 0) return false;
    const event = s.events.?[0];
    if (event_type) |t| t.* = event.type;
    if (out_len) |l| l.* = event.len;
    if (out != null and cap < event.len) return false;
    if (out) |o| {
        const n = if (event.len < cap) event.len else cap;
        if (n > 0 and event.data != null) _ = c.memcpy(o, event.data.?, n);
    }
    c.free(@ptrCast(event.data));
    if (s.event_len > 1) {
        _ = c.memmove(@ptrCast(s.events.?), @ptrCast(s.events.? + 1), (s.event_len - 1) * @sizeOf(EmeEvent));
    }
    s.event_len -= 1;
    s.event_bytes -= @min(s.event_bytes, event.len);
    s.keys.total_event_bytes -= @min(s.keys.total_event_bytes, event.len);
    eme_global_event_bytes -= @min(eme_global_event_bytes, event.len);
    return true;
}
export fn if_eme_key_statuses(session: ?*const MediaKeySession, kids_out: ?[*][16]u8, statuses_out: ?[*]c_int, cap: usize) callconv(.c) usize {
    const s = session orelse return 0;
    if (s.magic != media_session_magic) return 0;
    const n = if (s.kid_len < cap) s.kid_len else cap;
    for (0..n) |i| {
        if (kids_out) |out| out[i] = s.kids.?[i];
        if (statuses_out) |out| {
            const entry = emeFindKey(s.keys, &s.kids.?[i]);
            out[i] = if (entry) |e| e.status else 5;
        }
    }
    return s.kid_len;
}
export fn if_eme_session_expiration(session: ?*const MediaKeySession) callconv(.c) f64 {
    const s = session orelse return -1;
    if (s.magic != media_session_magic) return -1;
    return s.expiration;
}
export fn if_eme_set_expiration(session: ?*MediaKeySession, expiration: f64) callconv(.c) c_int {
    const s = session orelse return abi.ERR_INVALID;
    if (s.magic != media_session_magic) return abi.ERR_INVALID;
    if (s.state == 3) return abi.ERR_INVALID;
    if (expiration != expiration) return abi.ERR_INVALID;
    s.expiration = expiration;
    return abi.OK;
}
export fn if_eme_set_key_status(session: ?*MediaKeySession, kid: ?[*]const u8, status: c_int) callconv(.c) c_int {
    const s = session orelse return abi.ERR_INVALID;
    if (s.magic != media_session_magic) return abi.ERR_INVALID;
    const kidp = kid orelse return abi.ERR_INVALID;
    if (status < 0 or status > 6) return abi.ERR_INVALID;
    var kid_bytes: [16]u8 = undefined;
    _ = c.memcpy(&kid_bytes, kidp, 16);
    const entry = emeFindKey(s.keys, &kid_bytes) orelse return abi.ERR_NOT_FOUND;
    if (!emeAddKid(s, &kid_bytes)) return abi.ERR_OOM;
    if (entry.status != status) {
        entry.status = status;
        if (!emeQueueEvent(s, 2, "", 0)) return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_eme_expire_keys(session: ?*MediaKeySession, now: f64) callconv(.c) c_int {
    const s = session orelse return abi.ERR_INVALID;
    if (s.magic != media_session_magic) return abi.ERR_INVALID;
    if (now != now) return abi.ERR_INVALID;
    if (s.expiration < 0 or now < s.expiration) return abi.OK;
    var changed = false;
    for (0..s.kid_len) |i| {
        if (emeFindKey(s.keys, &s.kids.?[i])) |entry| {
            if (entry.status == 0) {
                entry.status = 2;
                changed = true;
            }
        }
    }
    if (changed and !emeQueueEvent(s, 2, "", 0)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_eme_decrypt(keys: ?*MediaKeys, kid: ?[*]const u8, iv: ?[*]const u8, iv_len: usize, data: ?[*]u8, len: usize, mode: c_int, subsamples: ?[*]const u32, subsample_count: usize) callconv(.c) c_int {
    const mk = keys orelse return abi.ERR_INVALID;
    if (mk.magic != media_keys_magic) return abi.ERR_INVALID;
    const kidp = kid orelse return abi.ERR_INVALID;
    const ivp = iv orelse return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (len > 268435456) return abi.ERR_INVALID;
    if (iv_len != 8 and iv_len != 16) return abi.ERR_INVALID;
    var kid_bytes: [16]u8 = undefined;
    _ = c.memcpy(&kid_bytes, kidp, 16);
    const entry = emeFindKey(mk, &kid_bytes) orelse return abi.ERR_NOT_FOUND;
    if (entry.status != 0) return abi.ERR_INVALID;
    if (mode != 0 and mode != 1) return abi.ERR_UNSUPPORTED;
    if (subsample_count == 0) {
        if (mode == 0) {
            aesCtrCrypt(&entry.key, ivp, iv_len, d, len, 0);
            return abi.OK;
        }
        return if_aes128_cbc_decrypt(&entry.key, ivp, iv_len, d, len);
    }
    const subs = subsamples orelse return abi.ERR_INVALID;
    if (subsample_count > 1048576) return abi.ERR_INVALID;
    {
        var vpos: usize = 0;
        for (0..subsample_count) |i| {
            const clear_len: usize = subs[i * 2];
            const encrypted_len: usize = subs[i * 2 + 1];
            if (clear_len > len - vpos or encrypted_len > len - vpos - clear_len) return abi.ERR_PARSE;
            if (mode == 1 and encrypted_len % 16 != 0) return abi.ERR_PARSE;
            vpos += clear_len + encrypted_len;
        }
    }
    var pos: usize = 0;
    var encrypted_total: u64 = 0;
    for (0..subsample_count) |i| {
        const clear_len: usize = subs[i * 2];
        const encrypted_len: usize = subs[i * 2 + 1];
        pos += clear_len;
        if (encrypted_len > 0) {
            if (mode == 0) {
                const counter_offset = encrypted_total / 16;
                const byte_offset: usize = @intCast(encrypted_total % 16);
                if (byte_offset == 0) {
                    aesCtrCrypt(&entry.key, ivp, iv_len, d + pos, encrypted_len, counter_offset);
                } else {
                    const padded_len = encrypted_len + byte_offset;
                    const raw = abi.allocBytes(padded_len) orelse return abi.ERR_OOM;
                    _ = c.memset(raw, 0, byte_offset);
                    _ = c.memcpy(raw + byte_offset, d + pos, encrypted_len);
                    aesCtrCrypt(&entry.key, ivp, iv_len, raw, padded_len, counter_offset);
                    _ = c.memcpy(d + pos, raw + byte_offset, encrypted_len);
                    c.free(@ptrCast(raw));
                }
            } else {
                const rc = if_aes128_cbc_decrypt(&entry.key, ivp, iv_len, d + pos, encrypted_len);
                if (rc != abi.OK) return rc;
            }
            encrypted_total += encrypted_len;
        }
        pos += encrypted_len;
    }
    return abi.OK;
}
const MseSegment = struct { data: ?[*]u8, len: usize, timestamp: f64, duration: f64 };
const H264DpbEntry = struct {
    frame: H264Frame = .{ .width = 0, .height = 0, .y = null, .u = null, .v = null, .mb_count = 0, .nonzero_coeffs = 0, .i4x4_mbs = 0, .i16x16_mbs = 0, .ipcm_mbs = 0 },
    poc: i32 = 0,
    frame_num: i32 = 0,
    nal_ref: i32 = 0,
    long_term: bool = false,
    long_term_idx: i32 = -1,
    used: bool = false,
    owned: bool = false,
    col: ?[*]ColMv = null,
    col_w: usize = 0,
    col_h: usize = 0,
};
const H264StreamState = struct {
    sps: H264Sps = undefined,
    pps: H264Pps = undefined,
    have_sps: bool = false,
    have_pps: bool = false,
    length_size: usize = 4,
    ref: H264Frame = .{ .width = 0, .height = 0, .y = null, .u = null, .v = null, .mb_count = 0, .nonzero_coeffs = 0, .i4x4_mbs = 0, .i16x16_mbs = 0, .ipcm_mbs = 0 },
    have_ref: bool = false,
    ref_owned: bool = false,
    dpb: [16]H264DpbEntry = @splat(.{}),
    prev_poc_msb: i32 = 0,
    prev_poc_lsb: i32 = 0,
    prev_frame_num: i32 = 0,
    have_prev_pic: bool = false,
};
const SourceBuffer = struct {
    magic: u32 = 0,
    mime: [128]u8,
    mime_len: usize,
    segments: ?[*]MseSegment,
    segment_len: usize,
    segment_cap: usize,
    held_bytes: usize = 0,
    timestamp_offset: f64,
    append_window_start: f64,
    append_window_end: f64,
    updating: bool,
    dec: H264StreamState = .{},
    dec_segment: usize = 0,
    dec_sample: usize = 0,
    dec_timescale: u32 = 0,
    dec_video_track_id: u32 = 0,
    dec_default_duration: u32 = 0,
    dec_default_size: u32 = 0,
    init_timescale: u32 = 0,
    init_track_id: u32 = 0,
    vpx_dec: ?*anyopaque = null,
    vpx_is_vp9: bool = false,
    vpx_block: usize = 0,
    vpx_track: u64 = 0,
    vpx_w: c_int = 0,
    vpx_h: c_int = 0,
    parent: ?*MediaSource = null,
    removed: ?[*][2]f64 = null,
    removed_len: usize = 0,
    removed_cap: usize = 0,
    concat: ?[*]u8 = null,
    concat_len: usize = 0,
    concat_cap: usize = 0,
    concat_segments: usize = 0,
    concat_generation: u64 = 0,
    segments_in_concat: bool = false,
    generation: u64 = 1,
    block_table: ?[*]WebmBlockEntry = null,
    block_table_len: usize = 0,
    block_table_generation: u64 = 0,
    block_table_cap: usize = 0,
    block_table_concat_len: usize = 0,
    block_table_timecode: u64 = 1000000,
    block_table_cluster: i64 = 0,
    block_table_clean: bool = false,
    block_table_truncated: bool = false,
};
const mse_removed_max: usize = 1024;
fn mseInRemoved(sb: *const SourceBuffer, time: f64) bool {
    const removed = sb.removed orelse return false;
    var lo: usize = 0;
    var hi: usize = sb.removed_len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (removed[mid][0] <= time) lo = mid + 1 else hi = mid;
    }
    if (lo == 0) return false;
    return time < removed[lo - 1][1];
}
fn mseEnsureRemovedCap(sb: *SourceBuffer, need_in: usize) bool {
    const need = @min(need_in, mse_removed_max);
    if (sb.removed_cap >= need) return true;
    var new_cap: usize = if (sb.removed_cap == 0) 8 else sb.removed_cap;
    while (new_cap < need) new_cap = @min(new_cap * 2, mse_removed_max);
    const raw = c.realloc(@ptrCast(sb.removed), new_cap * @sizeOf([2]f64)) orelse return false;
    sb.removed = @ptrCast(@alignCast(raw));
    sb.removed_cap = new_cap;
    return true;
}
fn mseRecordRemoved(sb: *SourceBuffer, start: f64, end: f64) bool {
    if (!(end > start)) return true;
    var s = start;
    var e = end;
    while (true) {
        var write: usize = 0;
        if (sb.removed) |removed| {
            for (0..sb.removed_len) |i| {
                if (removed[i][1] < s or removed[i][0] > e) {
                    removed[write] = removed[i];
                    write += 1;
                } else {
                    if (removed[i][0] < s) s = removed[i][0];
                    if (removed[i][1] > e) e = removed[i][1];
                }
            }
        }
        sb.removed_len = write;
        if (write < mse_removed_max) break;
        const removed = sb.removed orelse return false;
        var best: usize = 0;
        var best_gap: f64 = -1;
        for (0..write) |i| {
            const gap = if (removed[i][1] <= s) s - removed[i][1] else if (removed[i][0] >= e) removed[i][0] - e else 0;
            if (best_gap < 0 or gap < best_gap) {
                best_gap = gap;
                best = i;
            }
        }
        if (removed[best][0] < s) s = removed[best][0];
        if (removed[best][1] > e) e = removed[best][1];
        if (best + 1 < write) {
            _ = c.memmove(@ptrCast(removed + best), @ptrCast(removed + best + 1), (write - best - 1) * @sizeOf([2]f64));
        }
        sb.removed_len = write - 1;
    }
    if (sb.removed_len >= sb.removed_cap) {
        const new_cap = if (sb.removed_cap == 0) 8 else @min(sb.removed_cap * 2, mse_removed_max);
        const raw = c.realloc(@ptrCast(sb.removed), new_cap * @sizeOf([2]f64)) orelse return false;
        sb.removed = @ptrCast(@alignCast(raw));
        sb.removed_cap = new_cap;
    }
    const removed = sb.removed orelse return false;
    var pos: usize = 0;
    while (pos < sb.removed_len and removed[pos][0] < s) pos += 1;
    if (sb.removed_len > pos) {
        _ = c.memmove(@ptrCast(removed + pos + 1), @ptrCast(removed + pos), (sb.removed_len - pos) * @sizeOf([2]f64));
    }
    removed[pos] = .{ s, e };
    sb.removed_len += 1;
    return true;
}
fn mseClearRemoved(sb: *SourceBuffer, start: f64, end: f64) bool {
    const removed = sb.removed orelse return true;
    if (!(end > start)) return true;
    var tmp: [mse_removed_max + 1][2]f64 = undefined;
    var write: usize = 0;
    for (0..sb.removed_len) |i| {
        const rs = removed[i][0];
        const re = removed[i][1];
        if (re <= start or rs >= end) {
            if (write < tmp.len) {
                tmp[write] = removed[i];
                write += 1;
            }
        } else {
            if (rs < start and write < tmp.len) {
                tmp[write] = .{ rs, start };
                write += 1;
            }
            if (re > end and write < tmp.len) {
                tmp[write] = .{ end, re };
                write += 1;
            }
        }
    }
    while (write > mse_removed_max) {
        var best: usize = 0;
        var best_gap: f64 = -1;
        for (0..write - 1) |i| {
            const gap = tmp[i + 1][0] - tmp[i][1];
            if (best_gap < 0 or gap < best_gap) {
                best_gap = gap;
                best = i;
            }
        }
        tmp[best][1] = tmp[best + 1][1];
        if (best + 2 < write) {
            _ = c.memmove(@ptrCast(&tmp[best + 1]), @ptrCast(&tmp[best + 2]), (write - best - 2) * @sizeOf([2]f64));
        }
        write -= 1;
    }
    if (write > sb.removed_cap) {
        const raw = c.realloc(@ptrCast(sb.removed), write * @sizeOf([2]f64)) orelse return false;
        sb.removed = @ptrCast(@alignCast(raw));
        sb.removed_cap = write;
    }
    for (0..write) |i| sb.removed.?[i] = tmp[i];
    sb.removed_len = write;
    return true;
}
fn mseFrameBytes(frame: *const H264Frame) u64 {
    if (frame.width <= 0 or frame.height <= 0) return 0;
    const w: u64 = @intCast(frame.width);
    const h: u64 = @intCast(frame.height);
    var total: u64 = 0;
    if (frame.y != null) total += w * h;
    if (frame.u != null) total += ((w + 1) / 2) * ((h + 1) / 2);
    if (frame.v != null) total += ((w + 1) / 2) * ((h + 1) / 2);
    return total;
}
fn mseDecoderBytes(sb: *const SourceBuffer) usize {
    var total: u64 = 0;
    if (sb.dec.ref_owned) total += mseFrameBytes(&sb.dec.ref);
    for (&sb.dec.dpb) |*entry| {
        if (entry.owned) total += mseFrameBytes(&entry.frame);
        if (entry.col != null and entry.col_w > 0 and entry.col_h > 0) total += @as(u64, @intCast(entry.col_w)) * @as(u64, @intCast(entry.col_h)) * @sizeOf(ColMv);
    }
    if (sb.vpx_dec != null and sb.vpx_w > 0 and sb.vpx_h > 0) {
        const frame_bytes = @as(u64, @intCast(sb.vpx_w)) * @as(u64, @intCast(sb.vpx_h)) * 3 / 2;
        total += frame_bytes * @as(u64, if (sb.vpx_is_vp9) 12 else 6);
    }
    if (sb.block_table != null) total += @as(u64, @intCast(sb.block_table_cap)) * @sizeOf(WebmBlockEntry);
    if (sb.concat != null) {
        if (sb.segments_in_concat) {
            total += @as(u64, @intCast(sb.concat_cap - @min(sb.concat_cap, sb.concat_len)));
        } else {
            total += @as(u64, @intCast(sb.concat_cap));
        }
    }
    total += @as(u64, @intCast(sb.segment_cap)) * @sizeOf(MseSegment);
    total += @as(u64, @intCast(sb.removed_cap)) * @sizeOf([2]f64);
    total += @sizeOf(SourceBuffer);
    if (total > 402653184) return 402653185;
    return @intCast(total);
}
fn mseSegmentInConcat(sb: *const SourceBuffer, data: ?[*]u8) bool {
    const base = sb.concat orelse return false;
    const ptr = data orelse return false;
    const addr = @intFromPtr(ptr);
    const lo = @intFromPtr(base);
    return addr >= lo and addr < lo + sb.concat_len;
}
fn mseMaterializeSegments(sb: *SourceBuffer) bool {
    if (!sb.segments_in_concat) return true;
    const segments = sb.segments orelse {
        sb.segments_in_concat = false;
        return true;
    };
    const count = @min(sb.segment_len, 65536);
    const copies_raw = c.calloc(@max(count, 1), @sizeOf(?[*]u8)) orelse return false;
    defer c.free(copies_raw);
    const copies: [*]?[*]u8 = @ptrCast(@alignCast(copies_raw));
    for (0..count) |i| {
        if (!mseSegmentInConcat(sb, segments[i].data)) continue;
        const copy = abi.allocBytes(segments[i].len) orelse {
            for (0..count) |j| c.free(@ptrCast(copies[j]));
            return false;
        };
        _ = c.memcpy(copy, segments[i].data.?, segments[i].len);
        copies[i] = copy;
    }
    for (0..count) |i| {
        if (copies[i]) |copy| segments[i].data = copy;
    }
    c.free(@ptrCast(sb.concat));
    sb.concat = null;
    sb.concat_len = 0;
    sb.concat_cap = 0;
    sb.concat_segments = 0;
    sb.concat_generation = 0;
    sb.segments_in_concat = false;
    return true;
}
fn mseRebaseSegmentViews(sb: *SourceBuffer, old_base: ?[*]u8, old_len: usize) void {
    const old = old_base orelse return;
    const base = sb.concat orelse return;
    if (old == base) return;
    const segments = sb.segments orelse return;
    const lo = @intFromPtr(old);
    for (0..@min(sb.segment_len, 65536)) |i| {
        const data = segments[i].data orelse continue;
        const addr = @intFromPtr(data);
        if (addr >= lo and addr < lo + old_len) {
            segments[i].data = base + (addr - lo);
        }
    }
}
fn mseUnifySegments(sb: *SourceBuffer) void {
    const base = sb.concat orelse return;
    const segments = sb.segments orelse return;
    var off: usize = 0;
    for (0..@min(sb.segment_len, sb.concat_segments)) |i| {
        if (!mseSegmentInConcat(sb, segments[i].data)) {
            c.free(@ptrCast(segments[i].data));
        }
        segments[i].data = base + off;
        off += segments[i].len;
    }
    sb.segments_in_concat = true;
}
fn mseDropConcatCache(sb: *SourceBuffer) void {
    if (sb.segments_in_concat and !mseMaterializeSegments(sb)) return;
    c.free(@ptrCast(sb.concat));
    sb.concat = null;
    sb.concat_len = 0;
    sb.concat_cap = 0;
    sb.concat_segments = 0;
    sb.concat_generation = 0;
    sb.segments_in_concat = false;
}
fn mseConcatSegments(buffer: *SourceBuffer, out_len: *usize) ?[*]const u8 {
    if (buffer.segment_len > 65536) return null;
    if (buffer.segment_len > 0 and buffer.segments == null) return null;
    const seg_count = buffer.segment_len;
    mseSyncHeldBytes(buffer);
    if (buffer.concat != null and buffer.concat_segments == seg_count and buffer.concat_len > 0 and buffer.concat_generation == buffer.generation) {
        out_len.* = buffer.concat_len;
        return buffer.concat;
    }
    if (buffer.concat != null and buffer.concat_segments < seg_count and buffer.generation >= buffer.concat_generation and buffer.generation - buffer.concat_generation == seg_count - buffer.concat_segments) {
        var add_total: usize = 0;
        for (buffer.concat_segments..seg_count) |i| {
            if (buffer.segments.?[i].data == null) return null;
            const seg_len = buffer.segments.?[i].len;
            if (seg_len > 268435456 - buffer.concat_len - add_total) return null;
            add_total += seg_len;
        }
        const need = buffer.concat_len + add_total;
        if (need > buffer.concat_cap) {
            const dec_bytes = mseDecoderBytes(buffer);
            const held = buffer.held_bytes + dec_bytes - @min(dec_bytes, buffer.concat_cap);
            if (held > 402653184 or need > 402653184 - held) return null;
            var new_cap = if (buffer.concat_cap == 0) need else buffer.concat_cap;
            while (new_cap < need) {
                if (new_cap > 134217728) {
                    new_cap = need;
                    break;
                }
                new_cap *= 2;
            }
            const old_base = buffer.concat;
            const old_len = buffer.concat_len;
            const raw = c.realloc(@ptrCast(buffer.concat), new_cap) orelse return null;
            buffer.concat = @ptrCast(raw);
            buffer.concat_cap = new_cap;
            mseRebaseSegmentViews(buffer, old_base, old_len);
        }
        const d = buffer.concat.?;
        var off = buffer.concat_len;
        for (buffer.concat_segments..seg_count) |i| {
            const segment = buffer.segments.?[i];
            if (segment.data) |sd| {
                _ = c.memcpy(d + off, sd, segment.len);
                off += segment.len;
            }
        }
        buffer.concat_len = off;
        buffer.concat_segments = seg_count;
        buffer.concat_generation = buffer.generation;
        mseUnifySegments(buffer);
        out_len.* = off;
        return d;
    }
    var total: usize = 0;
    for (0..seg_count) |i| {
        if (buffer.segments.?[i].data == null) return null;
        const seg_len = buffer.segments.?[i].len;
        if (seg_len > 268435456 - total) return null;
        total += seg_len;
    }
    if (total == 0) return null;
    {
        const dec_bytes = mseDecoderBytes(buffer);
        const held = buffer.held_bytes + dec_bytes - @min(dec_bytes, buffer.concat_cap);
        if (held > 402653184 or total > 402653184 - held) return null;
    }
    if (buffer.concat_cap < total) {
        const old_base = buffer.concat;
        const old_len = buffer.concat_len;
        const raw = c.realloc(@ptrCast(buffer.concat), total) orelse return null;
        buffer.concat = @ptrCast(raw);
        buffer.concat_cap = total;
        mseRebaseSegmentViews(buffer, old_base, old_len);
    }
    const d = buffer.concat orelse return null;
    var off: usize = 0;
    for (0..seg_count) |i| {
        const segment = buffer.segments.?[i];
        if (segment.data) |sd| {
            _ = c.memmove(d + off, sd, segment.len);
            off += segment.len;
        }
    }
    buffer.concat_len = off;
    buffer.concat_segments = seg_count;
    buffer.concat_generation = buffer.generation;
    mseUnifySegments(buffer);
    out_len.* = off;
    return d;
}
const MediaSource = struct {
    magic: u32 = 0,
    buffers: ?[*]*SourceBuffer,
    buffer_len: usize,
    buffer_cap: usize,
    duration: f64,
    ready_state: c_int,
    current_time: f64,
    playback_rate: f64,
};
export fn if_mse_create() callconv(.c) ?*MediaSource {
    const raw = c.calloc(1, @sizeOf(MediaSource)) orelse return null;
    const ms: *MediaSource = @ptrCast(@alignCast(raw));
    ms.magic = media_source_magic;
    ms.duration = -1;
    ms.ready_state = 0;
    ms.playback_rate = 1;
    return ms;
}
fn mseFreeBuffer(sb: *SourceBuffer) void {
    if (sb.magic != source_buffer_magic) return;
    sb.magic = 0;
    if (sb.vpx_dec) |dec| {
        if (sb.vpx_is_vp9) if_vp9_decoder_destroy(dec) else if_vp8_decoder_destroy(dec);
        sb.vpx_dec = null;
    }
    mseResetH264State(sb);
    if (sb.segments) |segments| {
        for (0..@min(sb.segment_len, 65536)) |i| {
            if (!mseSegmentInConcat(sb, segments[i].data)) c.free(@ptrCast(segments[i].data));
        }
        c.free(@ptrCast(segments));
    }
    sb.segments = null;
    sb.segment_len = 0;
    sb.segment_cap = 0;
    sb.held_bytes = 0;
    sb.parent = null;
    c.free(@ptrCast(sb.concat));
    sb.concat = null;
    sb.concat_len = 0;
    sb.concat_cap = 0;
    sb.concat_segments = 0;
    sb.segments_in_concat = false;
    c.free(@ptrCast(sb.block_table));
    sb.block_table = null;
    sb.block_table_len = 0;
    sb.block_table_cap = 0;
    sb.block_table_concat_len = 0;
    sb.block_table_clean = false;
    sb.block_table_truncated = false;
    c.free(@ptrCast(sb.removed));
    sb.removed = null;
    sb.removed_len = 0;
    sb.removed_cap = 0;
    quarantineFree(@ptrCast(sb));
}
export fn if_mse_destroy(ms: ?*MediaSource) callconv(.c) void {
    const source = ms orelse return;
    if (source.magic != media_source_magic) return;
    source.magic = 0;
    if (source.buffers) |buffers| {
        for (0..source.buffer_len) |i| mseFreeBuffer(buffers[i]);
        c.free(@ptrCast(buffers));
    }
    source.buffers = null;
    source.buffer_len = 0;
    source.buffer_cap = 0;
    quarantineFree(@ptrCast(source));
}
export fn if_mse_add_source_buffer(ms: ?*MediaSource, mime: ?[*]const u8, mime_len: usize) callconv(.c) ?*SourceBuffer {
    const source = ms orelse return null;
    if (source.magic != media_source_magic) return null;
    const mimep = mime orelse return null;
    if (mime_len == 0 or mime_len >= 128) return null;
    if (source.buffer_len >= 32) return null;
    const raw = c.calloc(1, @sizeOf(SourceBuffer)) orelse return null;
    const sb: *SourceBuffer = @ptrCast(@alignCast(raw));
    sb.magic = source_buffer_magic;
    sb.generation = 1;
    _ = c.memcpy(&sb.mime, mimep, mime_len);
    sb.mime_len = mime_len;
    sb.append_window_start = 0;
    sb.append_window_end = -1;
    if (source.buffer_len >= source.buffer_cap) {
        const new_cap = if (source.buffer_cap == 0) 4 else @min(source.buffer_cap * 2, 32);
        const buffers_raw = c.realloc(@ptrCast(source.buffers), new_cap * @sizeOf(*SourceBuffer)) orelse {
            c.free(@ptrCast(sb));
            return null;
        };
        source.buffers = @ptrCast(@alignCast(buffers_raw));
        source.buffer_cap = new_cap;
    }
    sb.parent = source;
    source.buffers.?[source.buffer_len] = sb;
    source.buffer_len += 1;
    source.ready_state = 1;
    return sb;
}
export fn if_mse_remove_source_buffer(ms: ?*MediaSource, sb: ?*SourceBuffer) callconv(.c) c_int {
    const source = ms orelse return abi.ERR_INVALID;
    if (source.magic != media_source_magic) return abi.ERR_INVALID;
    const target = sb orelse return abi.ERR_INVALID;
    if (target.magic != source_buffer_magic) return abi.ERR_NOT_FOUND;
    if (source.buffers == null) return abi.ERR_NOT_FOUND;
    for (0..source.buffer_len) |i| {
        if (source.buffers.?[i] == target) {
            mseFreeBuffer(target);
            var j = i + 1;
            while (j < source.buffer_len) : (j += 1) source.buffers.?[j - 1] = source.buffers.?[j];
            source.buffer_len -= 1;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
fn mseSyncHeldBytes(sb: *SourceBuffer) void {
    if (sb.segments == null) {
        sb.segment_len = 0;
        sb.segment_cap = 0;
        sb.held_bytes = 0;
        return;
    }
    if (sb.segment_len == 0) {
        sb.held_bytes = 0;
        return;
    }
    if (sb.segment_len > 65536) {
        sb.held_bytes = 268435457;
        return;
    }
    if (sb.held_bytes <= 268435456) return;
    var total: usize = 0;
    for (0..sb.segment_len) |i| {
        const seg_len = sb.segments.?[i].len;
        if (seg_len > 268435456 - total) {
            total = 268435457;
            break;
        }
        total += seg_len;
    }
    sb.held_bytes = total;
}
fn mseTotalHeldBytes(sb: *SourceBuffer) usize {
    const parent = sb.parent orelse return sb.held_bytes;
    const buffers = parent.buffers orelse return sb.held_bytes;
    var total: usize = @sizeOf(MediaSource) + parent.buffer_cap * @sizeOf(*SourceBuffer);
    for (0..@min(parent.buffer_len, 32)) |i| {
        mseSyncHeldBytes(buffers[i]);
        const held = buffers[i].held_bytes + mseDecoderBytes(buffers[i]);
        if (held > 402653184 - total) return 402653185;
        total += held;
    }
    return total;
}
fn mseIsInitSegment(data: [*]const u8, len: usize) bool {
    if (len >= 4 and data[0] == 0x1a and data[1] == 0x45 and data[2] == 0xdf and data[3] == 0xa3) return true;
    var pos: usize = 0;
    var boxes: usize = 0;
    while (pos + 8 <= len and boxes < 8) : (boxes += 1) {
        const size32 = (@as(u64, data[pos]) << 24) | (@as(u64, data[pos + 1]) << 16) | (@as(u64, data[pos + 2]) << 8) | @as(u64, data[pos + 3]);
        const t = data[pos + 4 .. pos + 8];
        if ((t[0] == 'f' and t[1] == 't' and t[2] == 'y' and t[3] == 'p') or (t[0] == 'm' and t[1] == 'o' and t[2] == 'o' and t[3] == 'v')) return true;
        var box_len: usize = 0;
        if (size32 == 1) {
            if (pos + 16 > len) return false;
            var size64: u64 = 0;
            for (0..8) |i| size64 = (size64 << 8) | data[pos + 8 + i];
            if (size64 < 16 or size64 > len) return false;
            box_len = @intCast(size64);
        } else if (size32 == 0) {
            return false;
        } else {
            if (size32 < 8 or size32 > len - pos) return false;
            box_len = @intCast(size32);
        }
        pos += box_len;
    }
    return false;
}
fn mseAppendSegment(sb: *SourceBuffer, data: [*]const u8, len: usize, timestamp: f64, duration: f64) c_int {
    if (sb.magic != source_buffer_magic) return abi.ERR_INVALID;
    if (len == 0 or len > 268435456) return abi.ERR_INVALID;
    if (!(duration >= 0) or duration > 10000000 or !(timestamp == timestamp) or timestamp > 10000000 or timestamp < -10000000) return abi.ERR_INVALID;
    if (!(sb.timestamp_offset == sb.timestamp_offset) or sb.timestamp_offset > 10000000 or sb.timestamp_offset < -10000000) return abi.ERR_INVALID;
    const start = timestamp + sb.timestamp_offset;
    const seg_end = start + duration;
    if (duration > 0) {
        if (seg_end <= sb.append_window_start) return abi.OK;
        if (sb.append_window_end >= 0 and start >= sb.append_window_end) return abi.OK;
    } else if (!mseIsInitSegment(data, len)) {
        if (start < sb.append_window_start) return abi.OK;
        if (sb.append_window_end >= 0 and start >= sb.append_window_end) return abi.OK;
    }
    mseSyncHeldBytes(sb);
    if (sb.segment_len >= 65536) return abi.ERR_OOM;
    if (sb.held_bytes > 268435456 - len) return abi.ERR_OOM;
    if (duration > 0 and !mseEnsureRemovedCap(sb, sb.removed_len + 4)) return abi.ERR_OOM;
    if (mseTotalHeldBytes(sb) > 402653184 - len) {
        mseDropConcatCache(sb);
        if (sb.parent) |parent| {
            if (parent.buffers) |buffers| {
                for (0..@min(parent.buffer_len, 32)) |i| mseDropConcatCache(buffers[i]);
            }
        }
        if (mseTotalHeldBytes(sb) > 402653184 - len) return abi.ERR_OOM;
    }
    if (sb.segment_len >= sb.segment_cap) {
        if (sb.segment_cap > 65536) return abi.ERR_OOM;
        const new_cap = if (sb.segment_cap == 0) 16 else @min(sb.segment_cap * 2, 65536);
        const raw = c.realloc(@ptrCast(sb.segments), new_cap * @sizeOf(MseSegment)) orelse return abi.ERR_OOM;
        sb.segments = @ptrCast(@alignCast(raw));
        sb.segment_cap = new_cap;
    }
    const copy = abi.allocBytes(len) orelse return abi.ERR_OOM;
    _ = c.memcpy(copy, data, len);
    sb.segments.?[sb.segment_len] = .{ .data = copy, .len = len, .timestamp = start, .duration = duration };
    sb.segment_len += 1;
    sb.held_bytes += len;
    sb.generation +%= 1;
    if (sb.generation == 0) sb.generation = 1;
    if (duration > 0) {
        var bookkeeping_ok = mseClearRemoved(sb, start, start + duration);
        if (bookkeeping_ok and start < sb.append_window_start) bookkeeping_ok = mseRecordRemoved(sb, start, @min(seg_end, sb.append_window_start));
        if (bookkeeping_ok and sb.append_window_end >= 0 and seg_end > sb.append_window_end) bookkeeping_ok = mseRecordRemoved(sb, @max(start, sb.append_window_end), seg_end);
        if (!bookkeeping_ok) {
            sb.segment_len -= 1;
            sb.held_bytes -= @min(sb.held_bytes, len);
            c.free(@ptrCast(copy));
            mseDropConcatCache(sb);
            return abi.ERR_OOM;
        }
    }
    return abi.OK;
}
export fn if_mse_append_buffer(sb: ?*SourceBuffer, data: ?[*]const u8, len: usize, timestamp: f64, duration: f64) callconv(.c) c_int {
    const buffer = sb orelse return abi.ERR_INVALID;
    if (buffer.magic != source_buffer_magic) return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (len == 0 or len > 268435456) return abi.ERR_INVALID;
    var ts = timestamp;
    var dur = duration;
    if (ts < 0 or dur < 0) {
        var timing: MseTiming = .{};
        if (mseParseTiming(d, len, &timing)) {
            if (ts < 0 and timing.timestamp >= 0) ts = timing.timestamp - buffer.timestamp_offset;
            if (dur < 0 and timing.duration > 0) dur = timing.duration;
        }
        if (ts < 0) {
            if (buffer.segment_len > 0) {
                const last = buffer.segments.?[buffer.segment_len - 1];
                ts = last.timestamp + last.duration - buffer.timestamp_offset;
            } else {
                ts = 0;
            }
        }
        if (dur < 0) dur = 0;
    }
    buffer.updating = true;
    const rc = mseAppendSegment(buffer, d, len, ts, dur);
    buffer.updating = false;
    return rc;
}
export fn if_mse_append_encrypted(sb: ?*SourceBuffer, keys: ?*MediaKeys, kid: ?[*]const u8, iv: ?[*]const u8, iv_len: usize, mode: c_int, data: ?[*]const u8, len: usize, timestamp: f64, duration: f64, subsamples: ?[*]const u32, subsample_count: usize) callconv(.c) c_int {
    const buffer = sb orelse return abi.ERR_INVALID;
    if (buffer.magic != source_buffer_magic) return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (len == 0 or len > 268435456) return abi.ERR_INVALID;
    if (!(duration >= 0) or duration > 10000000 or !(timestamp == timestamp) or timestamp > 10000000 or timestamp < -10000000) return abi.ERR_INVALID;
    mseSyncHeldBytes(buffer);
    if (buffer.segment_len >= 65536 or buffer.held_bytes > 268435456 - len) return abi.ERR_OOM;
    if (len > 201326592 or mseTotalHeldBytes(buffer) > 402653184 - len * 2) {
        mseDropConcatCache(buffer);
        if (buffer.parent) |parent| {
            if (parent.buffers) |buffers| {
                for (0..@min(parent.buffer_len, 32)) |i| mseDropConcatCache(buffers[i]);
            }
        }
        if (len > 201326592 or mseTotalHeldBytes(buffer) > 402653184 - len * 2) return abi.ERR_OOM;
    }
    const copy = abi.allocBytes(len) orelse return abi.ERR_OOM;
    _ = c.memcpy(copy, d, len);
    const rc = if_eme_decrypt(keys, kid, iv, iv_len, copy, len, mode, subsamples, subsample_count);
    if (rc != abi.OK) {
        c.free(@ptrCast(copy));
        return rc;
    }
    buffer.updating = true;
    const append_rc = mseAppendSegment(buffer, copy, len, timestamp, duration);
    buffer.updating = false;
    c.free(@ptrCast(copy));
    return append_rc;
}
fn mseSortRanges(ranges: [*][2]f64, lo_in: usize, hi_in: usize) void {
    var lo = lo_in;
    var hi = hi_in;
    while (hi - lo >= 2) {
        const mid = lo + (hi - lo) / 2;
        const a = ranges[lo][0];
        const b = ranges[mid][0];
        const cc = ranges[hi - 1][0];
        const pivot = if (a < b) (if (b < cc) b else if (a < cc) cc else a) else (if (a < cc) a else if (b < cc) cc else b);
        var lt = lo;
        var i = lo;
        var gt = hi;
        while (i < gt) {
            if (ranges[i][0] < pivot) {
                const tmp = ranges[lt];
                ranges[lt] = ranges[i];
                ranges[i] = tmp;
                lt += 1;
                i += 1;
            } else if (ranges[i][0] > pivot) {
                gt -= 1;
                const tmp = ranges[i];
                ranges[i] = ranges[gt];
                ranges[gt] = tmp;
            } else {
                i += 1;
            }
        }
        if (lt - lo < hi - gt) {
            mseSortRanges(ranges, lo, lt);
            lo = gt;
        } else {
            mseSortRanges(ranges, gt, hi);
            hi = lt;
        }
    }
}
fn mseBufferedImpl(sb: ?*const SourceBuffer, starts: ?[*]f64, ends: ?[*]f64, cap: usize, out_count: ?*usize) c_int {
    if (out_count) |o| o.* = 0;
    const buffer = sb orelse return abi.ERR_INVALID;
    if (buffer.magic != source_buffer_magic) return abi.ERR_INVALID;
    if (buffer.segments == null or buffer.segment_len == 0) return abi.OK;
    var stack_ranges: [1024][2]f64 = undefined;
    var heap_ranges: ?[*][2]f64 = null;
    const seg_cap = @min(buffer.segment_len, 65536);
    const ranges_need = seg_cap + buffer.removed_len + 1;
    if (ranges_need > stack_ranges.len) {
        if (c.malloc(ranges_need * @sizeOf([2]f64))) |raw| {
            heap_ranges = @ptrCast(@alignCast(raw));
        } else {
            return abi.ERR_OOM;
        }
    }
    defer c.free(@ptrCast(heap_ranges));
    const ranges: [*][2]f64 = heap_ranges orelse &stack_ranges;
    const ranges_cap = if (heap_ranges != null) ranges_need else stack_ranges.len;
    var range_len: usize = 0;
    for (0..seg_cap) |i| {
        if (range_len >= ranges_cap) break;
        const segment = buffer.segments.?[i];
        if (!(segment.duration > 0)) continue;
        const start = segment.timestamp;
        var end = segment.timestamp + segment.duration;
        if (end < start) end = start;
        ranges[range_len] = .{ start, end };
        range_len += 1;
    }
    if (range_len > 1) mseSortRanges(ranges, 0, range_len);
    var merged_len: usize = 0;
    for (0..range_len) |i| {
        if (merged_len > 0 and ranges[i][0] <= ranges[merged_len - 1][1]) {
            if (ranges[i][1] > ranges[merged_len - 1][1]) ranges[merged_len - 1][1] = ranges[i][1];
        } else {
            ranges[merged_len] = ranges[i];
            merged_len += 1;
        }
    }
    range_len = merged_len;
    if (buffer.removed_len > 0 and range_len > 0) {
        const out_cap = ranges_cap + buffer.removed_len + 1;
        const out_raw = c.malloc(out_cap * @sizeOf([2]f64)) orelse return abi.ERR_OOM;
        {
            const raw = out_raw;
            const out_ranges: [*][2]f64 = @ptrCast(@alignCast(raw));
            var out_len: usize = 0;
            if (buffer.removed) |removed| {
                var ri: usize = 0;
                for (0..range_len) |i| {
                    const rs = ranges[i][0];
                    const re = ranges[i][1];
                    var cur = rs;
                    while (ri < buffer.removed_len and removed[ri][1] <= cur) ri += 1;
                    var j = ri;
                    while (j < buffer.removed_len and removed[j][0] < re) : (j += 1) {
                        if (removed[j][0] > cur and out_len < out_cap) {
                            out_ranges[out_len] = .{ cur, @min(removed[j][0], re) };
                            out_len += 1;
                        }
                        if (removed[j][1] > cur) cur = removed[j][1];
                        if (cur >= re) break;
                    }
                    if (cur < re or (rs == re and cur == rs)) {
                        if (out_len < out_cap) {
                            out_ranges[out_len] = .{ cur, re };
                            out_len += 1;
                        }
                    }
                }
            } else {
                for (0..range_len) |i| {
                    if (out_len >= out_cap) break;
                    out_ranges[out_len] = ranges[i];
                    out_len += 1;
                }
            }
            const keep = @min(out_len, ranges_cap);
            for (0..keep) |i| ranges[i] = out_ranges[i];
            range_len = keep;
            c.free(raw);
        }
    }
    const n = if (range_len < cap) range_len else cap;
    for (0..n) |k| {
        if (starts) |out| out[k] = ranges[k][0];
        if (ends) |out| out[k] = ranges[k][1];
    }
    if (out_count) |o| o.* = range_len;
    return abi.OK;
}
export fn if_mse_buffered_ex(sb: ?*const SourceBuffer, starts: ?[*]f64, ends: ?[*]f64, cap: usize, out_count: ?*usize) callconv(.c) c_int {
    return mseBufferedImpl(sb, starts, ends, cap, out_count);
}
export fn if_mse_buffered(sb: ?*const SourceBuffer, starts: ?[*]f64, ends: ?[*]f64, cap: usize) callconv(.c) usize {
    var count: usize = 0;
    if (mseBufferedImpl(sb, starts, ends, cap, &count) != abi.OK) return 0;
    return count;
}
export fn if_mse_set_timestamp_offset(sb: ?*SourceBuffer, offset: f64) callconv(.c) void {
    const buffer = sb orelse return;
    if (buffer.magic != source_buffer_magic) return;
    if (!(offset == offset) or offset > 10000000 or offset < -10000000) return;
    buffer.timestamp_offset = offset;
}
export fn if_mse_set_append_window(sb: ?*SourceBuffer, start: f64, end: f64) callconv(.c) void {
    const buffer = sb orelse return;
    if (buffer.magic != source_buffer_magic) return;
    if (!(start == start) or !(end == end)) return;
    if (start > 10000000) return;
    const win_start = if (start < 0) 0 else start;
    if (end >= 0 and end <= win_start) return;
    if (end < 0 and end != -1) return;
    buffer.append_window_start = win_start;
    buffer.append_window_end = end;
}
export fn if_mse_remove_range(sb: ?*SourceBuffer, start: f64, end: f64) callconv(.c) c_int {
    const buffer = sb orelse return abi.ERR_INVALID;
    if (buffer.magic != source_buffer_magic) return abi.ERR_INVALID;
    if (!(start == start) or !(end == end) or end < start) return abi.ERR_INVALID;
    if (buffer.segments == null) {
        buffer.held_bytes = 0;
        buffer.segment_len = 0;
        return abi.OK;
    }
    var will_free = false;
    for (0..@min(buffer.segment_len, 65536)) |i| {
        const segment = buffer.segments.?[i];
        if (segment.duration > 0 and segment.timestamp >= start and segment.timestamp + segment.duration <= end) will_free = true;
    }
    if (will_free and !mseMaterializeSegments(buffer)) return abi.ERR_OOM;
    if (!mseEnsureRemovedCap(buffer, buffer.removed_len + 1)) return abi.ERR_OOM;
    if (!mseRecordRemoved(buffer, start, end)) return abi.ERR_OOM;
    mseSyncHeldBytes(buffer);
    var write: usize = 0;
    var removed_bytes: usize = 0;
    var removed_before_dec: usize = 0;
    var removed_at_dec = false;
    var partial_overlap = false;
    for (0..@min(buffer.segment_len, 65536)) |i| {
        const segment = buffer.segments.?[i];
        const segment_end = segment.timestamp + segment.duration;
        if (segment.duration > 0 and segment.timestamp < end and segment_end > start and !(segment.timestamp >= start and segment_end <= end)) {
            partial_overlap = true;
        }
        if (segment.duration > 0 and segment.timestamp >= start and segment_end <= end) {
            c.free(@ptrCast(segment.data));
            removed_bytes += segment.len;
            if (i < buffer.dec_segment) removed_before_dec += 1;
            if (i == buffer.dec_segment) removed_at_dec = true;
        } else {
            buffer.segments.?[write] = segment;
            write += 1;
        }
    }
    const removed_any = write < @min(buffer.segment_len, 65536) or partial_overlap;
    buffer.segment_len = write;
    if (buffer.held_bytes <= 268435456) {
        buffer.held_bytes -= @min(buffer.held_bytes, removed_bytes);
    } else {
        buffer.held_bytes = 268435457;
        mseSyncHeldBytes(buffer);
    }
    buffer.dec_segment -= @min(buffer.dec_segment, removed_before_dec);
    if (buffer.dec_segment > write) buffer.dec_segment = write;
    if (removed_at_dec or removed_before_dec > 0 or partial_overlap) {
        buffer.dec_sample = 0;
        mseResetH264State(buffer);
    }
    if (removed_any) {
        mseDropConcatCache(buffer);
        c.free(@ptrCast(buffer.block_table));
        buffer.block_table = null;
        buffer.block_table_len = 0;
        buffer.block_table_generation = 0;
        buffer.block_table_cap = 0;
        buffer.block_table_concat_len = 0;
        buffer.block_table_clean = false;
        buffer.block_table_truncated = false;
        if (buffer.vpx_dec) |dec| {
            if (buffer.vpx_is_vp9) if_vp9_decoder_destroy(dec) else if_vp8_decoder_destroy(dec);
            buffer.vpx_dec = null;
        }
        buffer.vpx_block = 0;
        buffer.generation +%= 1;
        if (buffer.generation == 0) buffer.generation = 1;
    }
    return abi.OK;
}
export fn if_mse_abort(sb: ?*SourceBuffer) callconv(.c) void {
    const buffer = sb orelse return;
    if (buffer.magic != source_buffer_magic) return;
    mseResetH264State(buffer);
    if (buffer.vpx_dec) |dec| {
        if (buffer.vpx_is_vp9) if_vp9_decoder_destroy(dec) else if_vp8_decoder_destroy(dec);
        buffer.vpx_dec = null;
    }
    buffer.vpx_block = 0;
    buffer.dec_segment = 0;
    buffer.dec_sample = 0;
    buffer.updating = false;
    buffer.timestamp_offset = 0;
    buffer.append_window_start = 0;
    buffer.append_window_end = -1;
}
export fn if_mse_segment_count(sb: ?*const SourceBuffer) callconv(.c) usize {
    const buffer = sb orelse return 0;
    if (buffer.magic != source_buffer_magic) return 0;
    return buffer.segment_len;
}
export fn if_mse_segment_data(sb: ?*const SourceBuffer, index: usize, out: ?*?[*]const u8, out_len: ?*usize, timestamp: ?*f64, duration: ?*f64) callconv(.c) c_int {
    const buffer = sb orelse return abi.ERR_INVALID;
    if (buffer.magic != source_buffer_magic) return abi.ERR_INVALID;
    if (buffer.segments == null or index >= buffer.segment_len) return abi.ERR_NOT_FOUND;
    const segment = buffer.segments.?[index];
    if (segment.duration > 0 and mseInRemoved(buffer, segment.timestamp) and mseInRemoved(buffer, segment.timestamp + segment.duration * 0.5)) {
        const seg_end = segment.timestamp + segment.duration;
        var fully_removed = true;
        if (buffer.removed) |removed| {
            var cur = segment.timestamp;
            for (0..buffer.removed_len) |ri| {
                if (removed[ri][1] <= cur) continue;
                if (removed[ri][0] > cur) break;
                cur = removed[ri][1];
                if (cur >= seg_end) break;
            }
            fully_removed = cur >= seg_end;
        }
        if (fully_removed) return abi.ERR_NOT_FOUND;
    }
    if (out) |o| o.* = segment.data;
    if (out_len) |o| o.* = segment.len;
    if (timestamp) |o| o.* = segment.timestamp;
    if (duration) |o| o.* = segment.duration;
    return abi.OK;
}
export fn if_mse_read_at(sb: ?*const SourceBuffer, time: f64, out: ?*?[*]const u8, out_len: ?*usize, timestamp: ?*f64, duration: ?*f64) callconv(.c) c_int {
    const buffer = sb orelse return abi.ERR_INVALID;
    if (buffer.magic != source_buffer_magic) return abi.ERR_INVALID;
    if (mseInRemoved(buffer, time)) return abi.ERR_NOT_FOUND;
    if (buffer.segments == null) return abi.ERR_NOT_FOUND;
    for (0..@min(buffer.segment_len, 65536)) |i| {
        const segment = buffer.segments.?[i];
        if (time >= segment.timestamp and time < segment.timestamp + segment.duration) {
            return if_mse_segment_data(buffer, i, out, out_len, timestamp, duration);
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_mse_end_of_stream(ms: ?*MediaSource) callconv(.c) void {
    const source = ms orelse return;
    if (source.magic != media_source_magic) return;
    source.ready_state = 2;
}
export fn if_mse_set_duration(ms: ?*MediaSource, duration: f64) callconv(.c) void {
    const source = ms orelse return;
    if (source.magic != media_source_magic) return;
    if (duration == duration and duration >= -1) source.duration = duration;
}
export fn if_mse_set_current_time(ms: ?*MediaSource, time: f64) callconv(.c) void {
    const source = ms orelse return;
    if (source.magic != media_source_magic) return;
    source.current_time = if (!(time >= 0)) 0 else if (time > 10000000) 10000000 else time;
}
export fn if_mse_set_playback_rate(ms: ?*MediaSource, rate: f64) callconv(.c) void {
    const source = ms orelse return;
    if (source.magic != media_source_magic) return;
    source.playback_rate = if (!(rate >= 0.0625)) 0.0625 else if (rate > 16) 16 else rate;
}
export fn if_mse_state(ms: ?*const MediaSource, ready_state: ?*c_int, duration: ?*f64, current_time: ?*f64, playback_rate: ?*f64, buffer_count: ?*usize) callconv(.c) c_int {
    const source = ms orelse return abi.ERR_INVALID;
    if (source.magic != media_source_magic) return abi.ERR_INVALID;
    if (ready_state) |v| v.* = source.ready_state;
    if (duration) |v| v.* = source.duration;
    if (current_time) |v| v.* = source.current_time;
    if (playback_rate) |v| v.* = source.playback_rate;
    if (buffer_count) |v| v.* = source.buffer_len;
    return abi.OK;
}
const cbp_inter = [48]u32{ 0, 16, 1, 2, 4, 8, 32, 3, 5, 10, 12, 15, 47, 7, 11, 13, 14, 6, 9, 31, 35, 37, 42, 44, 33, 34, 36, 40, 39, 43, 45, 46, 17, 18, 20, 24, 19, 21, 26, 28, 23, 27, 29, 30, 22, 25, 38, 41 };
const H264Part = struct {
    x: usize = 0,
    y: usize = 0,
    w: usize = 16,
    h: usize = 16,
    list_mask: u32 = 1,
    ref0: i32 = 0,
    ref1: i32 = 0,
    mv0x: i32 = 0,
    mv0y: i32 = 0,
    mv1x: i32 = 0,
    mv1y: i32 = 0,
    mvd0x: i32 = 0,
    mvd0y: i32 = 0,
    mvd1x: i32 = 0,
    mvd1y: i32 = 0,
    direct: bool = false,
};
const H264InterCtx = struct {
    dec: *H264Dec,
    ref0: ?*const H264Frame,
    ref1: ?*const H264Frame,
    refs: [2][32]?*const H264Frame = @splat(@splat(null)),
    ref_counts: [2]usize = @splat(0),
    ref_poc: [2][32]i32 = @splat(@splat(0)),
    cur_poc: i32 = 0,
    wp_implicit: bool = false,
    direct_spatial: bool = true,
    mv0x: [*]i32,
    mv0y: [*]i32,
    mv0ref: [*]i32,
    mv1x: [*]i32,
    mv1y: [*]i32,
    mv1ref: [*]i32,
    mvd0x: [*]i32,
    mvd0y: [*]i32,
    mvd1x: [*]i32,
    mvd1y: [*]i32,
    intra_mb: [*]bool,
    pred_mask: [*]u32,
    part_done: [*]bool,
    col: ?[*]const ColMv = null,
    col_w: usize = 0,
    col_h: usize = 0,
    col_poc: i32 = 0,
    grid_w: usize,
    grid_h: usize,
};
fn markPartDone(ctx: *H264InterCtx, part: *const H264Part) void {
    var gy = part.y / 4;
    while (gy < (part.y + part.h) / 4) : (gy += 1) {
        var gx = part.x / 4;
        while (gx < (part.x + part.w) / 4) : (gx += 1) ctx.part_done[gy * ctx.grid_w + gx] = true;
    }
}
fn markMbDone(ctx: *H264InterCtx, mb_x: usize, mb_y: usize) void {
    for (0..4) |dy| {
        for (0..4) |dx| ctx.part_done[(mb_y * 4 + dy) * ctx.grid_w + mb_x * 4 + dx] = true;
    }
}
fn neighborAvail(ctx: *H264InterCtx, nx: i32, ny: i32) bool {
    if (nx < 0 or ny < 0 or nx >= @as(i32, @intCast(ctx.grid_w)) or ny >= @as(i32, @intCast(ctx.grid_h))) return false;
    const idx = @as(usize, @intCast(ny)) * ctx.grid_w + @as(usize, @intCast(nx));
    if (!ctx.part_done[idx]) return false;
    const mb_idx = @as(usize, @intCast(@divFloor(ny, 4))) * ctx.dec.mb_w + @as(usize, @intCast(@divFloor(nx, 4)));
    return !ctx.intra_mb[mb_idx];
}
fn neighborState(ctx: *H264InterCtx, nx: i32, ny: i32, cur_mb_idx: usize) i32 {
    if (nx < 0 or ny < 0 or nx >= @as(i32, @intCast(ctx.grid_w)) or ny >= @as(i32, @intCast(ctx.grid_h))) return 0;
    const mb_idx = @as(usize, @intCast(@divFloor(ny, 4))) * ctx.dec.mb_w + @as(usize, @intCast(@divFloor(nx, 4)));
    if (ctx.intra_mb[mb_idx]) return 3;
    const idx = @as(usize, @intCast(ny)) * ctx.grid_w + @as(usize, @intCast(nx));
    if (ctx.part_done[idx]) return 1;
    if (mb_idx == cur_mb_idx) return 2;
    return 0;
}
fn presetRefGrid(ctx: *H264InterCtx, parts: *[16]H264Part, part_count: usize) void {
    for (0..part_count) |i| {
        if (parts[i].direct) continue;
        var gy = parts[i].y / 4;
        while (gy < (parts[i].y + parts[i].h) / 4) : (gy += 1) {
            var gx = parts[i].x / 4;
            while (gx < (parts[i].x + parts[i].w) / 4) : (gx += 1) {
                if (parts[i].list_mask & 1 != 0) ctx.mv0ref[gy * ctx.grid_w + gx] = parts[i].ref0;
                if (parts[i].list_mask & 2 != 0) ctx.mv1ref[gy * ctx.grid_w + gx] = parts[i].ref1;
            }
        }
    }
}
fn saveColocated(ctx: *H264InterCtx) void {
    if (saved_col) |old| c.free(@ptrCast(old));
    saved_col = null;
    saved_col_w = ctx.grid_w;
    saved_col_h = ctx.grid_h;
    const raw = abi.allocZero(ctx.grid_w * ctx.grid_h * @sizeOf(ColMv)) orelse return;
    const col: [*]ColMv = @ptrCast(@alignCast(raw));
    for (0..ctx.grid_w * ctx.grid_h) |i| {
        col[i].mv0x = ctx.mv0x[i];
        col[i].mv0y = ctx.mv0y[i];
        col[i].mv1x = ctx.mv1x[i];
        col[i].mv1y = ctx.mv1y[i];
        col[i].ref0 = ctx.mv0ref[i];
        col[i].ref1 = ctx.mv1ref[i];
        if (ctx.mv0ref[i] >= 0 and ctx.mv0ref[i] < 32) col[i].ref_poc0 = ctx.ref_poc[0][@intCast(ctx.mv0ref[i])];
        if (ctx.mv1ref[i] >= 0 and ctx.mv1ref[i] < 32) col[i].ref_poc1 = ctx.ref_poc[1][@intCast(ctx.mv1ref[i])];
    }
    saved_col = col;
}
fn refSample(plane: [*]const u8, stride: usize, width: usize, height: usize, x: i32, y: i32) i32 {
    const cx = if (x < 0) 0 else if (x >= @as(i32, @intCast(width))) @as(i32, @intCast(width)) - 1 else x;
    const cy = if (y < 0) 0 else if (y >= @as(i32, @intCast(height))) @as(i32, @intCast(height)) - 1 else y;
    return plane[@as(usize, @intCast(cy)) * stride + @as(usize, @intCast(cx))];
}
fn lumaHalfH(plane: [*]const u8, stride: usize, width: usize, height: usize, x: i32, y: i32) i32 {
    const v = refSample(plane, stride, width, height, x - 2, y) - 5 * refSample(plane, stride, width, height, x - 1, y) + 20 * refSample(plane, stride, width, height, x, y) + 20 * refSample(plane, stride, width, height, x + 1, y) - 5 * refSample(plane, stride, width, height, x + 2, y) + refSample(plane, stride, width, height, x + 3, y);
    return clip255((v + 16) >> 5);
}
fn lumaHalfV(plane: [*]const u8, stride: usize, width: usize, height: usize, x: i32, y: i32) i32 {
    const v = refSample(plane, stride, width, height, x, y - 2) - 5 * refSample(plane, stride, width, height, x, y - 1) + 20 * refSample(plane, stride, width, height, x, y) + 20 * refSample(plane, stride, width, height, x, y + 1) - 5 * refSample(plane, stride, width, height, x, y + 2) + refSample(plane, stride, width, height, x, y + 3);
    return clip255((v + 16) >> 5);
}
fn lumaHalfHV(plane: [*]const u8, stride: usize, width: usize, height: usize, x: i32, y: i32) i32 {
    var vals: [6]i32 = undefined;
    for (0..6) |i| {
        const yy = y - 2 + @as(i32, @intCast(i));
        vals[i] = refSample(plane, stride, width, height, x - 2, yy) - 5 * refSample(plane, stride, width, height, x - 1, yy) + 20 * refSample(plane, stride, width, height, x, yy) + 20 * refSample(plane, stride, width, height, x + 1, yy) - 5 * refSample(plane, stride, width, height, x + 2, yy) + refSample(plane, stride, width, height, x + 3, yy);
    }
    const v = vals[0] - 5 * vals[1] + 20 * vals[2] + 20 * vals[3] - 5 * vals[4] + vals[5];
    return clip255((v + 512) >> 10);
}
fn lumaSampleQ(plane: [*]const u8, stride: usize, width: usize, height: usize, qx: i32, qy: i32) i32 {
    const ix = @divFloor(qx, 4);
    const iy = @divFloor(qy, 4);
    const fx: i32 = qx - ix * 4;
    const fy: i32 = qy - iy * 4;
    if (fx == 0 and fy == 0) return refSample(plane, stride, width, height, ix, iy);
    if (fx == 2 and fy == 0) return lumaHalfH(plane, stride, width, height, ix, iy);
    if (fx == 0 and fy == 2) return lumaHalfV(plane, stride, width, height, ix, iy);
    if (fx == 2 and fy == 2) return lumaHalfHV(plane, stride, width, height, ix, iy);
    const hx0 = @divFloor(qx, 2);
    const hy0 = @divFloor(qy, 2);
    const a = lumaSampleQ(plane, stride, width, height, hx0 * 2, hy0 * 2);
    const b = lumaSampleQ(plane, stride, width, height, (hx0 + 1) * 2, hy0 * 2);
    const cc = lumaSampleQ(plane, stride, width, height, hx0 * 2, (hy0 + 1) * 2);
    const d = lumaSampleQ(plane, stride, width, height, (hx0 + 1) * 2, (hy0 + 1) * 2);
    const wx: i32 = if (@mod(qx, 2) == 0) 0 else 1;
    const wy: i32 = if (@mod(qy, 2) == 0) 0 else 1;
    if (wx == 0 and wy == 0) return a;
    if (wy == 0) return (a + b + 1) >> 1;
    if (wx == 0) return (a + cc + 1) >> 1;
    if (fx == fy) return (b + cc + 1) >> 1;
    return (a + d + 1) >> 1;
}
fn chromaSample(plane: [*]const u8, stride: usize, width: usize, height: usize, ex: i32, ey: i32) i32 {
    const ix = @divFloor(ex, 8);
    const iy = @divFloor(ey, 8);
    const fx: i32 = ex - ix * 8;
    const fy: i32 = ey - iy * 8;
    const a = refSample(plane, stride, width, height, ix, iy);
    const b = refSample(plane, stride, width, height, ix + 1, iy);
    const cc = refSample(plane, stride, width, height, ix, iy + 1);
    const d = refSample(plane, stride, width, height, ix + 1, iy + 1);
    return ((8 - fx) * (8 - fy) * a + fx * (8 - fy) * b + (8 - fx) * fy * cc + fx * fy * d + 32) >> 6;
}
fn median3(a: i32, b: i32, cc: i32) i32 {
    if (a > b) {
        if (b > cc) return b;
        if (a > cc) return cc;
        return a;
    }
    if (a > cc) return a;
    if (b > cc) return cc;
    return b;
}
fn mvPredict(ctx: *H264InterCtx, part: *const H264Part, list: u32, ref_idx: i32, hint: i32, out_x: *i32, out_y: *i32) void {
    const gx: i32 = @intCast(part.x / 4);
    const gy: i32 = @intCast(part.y / 4);
    const gw: i32 = @intCast(part.w / 4);
    const mvx_grid = if (list == 0) ctx.mv0x else ctx.mv1x;
    const mvy_grid = if (list == 0) ctx.mv0y else ctx.mv1y;
    const ref_grid = if (list == 0) ctx.mv0ref else ctx.mv1ref;
    var coords = [3][2]i32{ .{ gx - 1, gy }, .{ gx, gy - 1 }, .{ gx + gw, gy - 1 } };
    const cur_mb_idx = (part.y / 16) * ctx.dec.mb_w + part.x / 16;
    const c_state = neighborState(ctx, coords[2][0], coords[2][1], cur_mb_idx);
    if (c_state == 0 or c_state == 2) coords[2] = .{ gx - 1, gy - 1 };
    var mvx: [3]i32 = @splat(0);
    var mvy: [3]i32 = @splat(0);
    var refs: [3]i32 = @splat(-1);
    var available: [3]bool = @splat(false);
    for (0..3) |i| {
        const nx = coords[i][0];
        const ny = coords[i][1];
        const state = neighborState(ctx, nx, ny, cur_mb_idx);
        if (state == 1 or state == 2) {
            const idx = @as(usize, @intCast(ny)) * ctx.grid_w + @as(usize, @intCast(nx));
            available[i] = true;
            refs[i] = ref_grid[idx];
            if (state == 1) {
                mvx[i] = mvx_grid[idx];
                mvy[i] = mvy_grid[idx];
            }
        }
    }
    if (hint >= 0 and hint < 3 and available[@intCast(hint)] and refs[@intCast(hint)] == ref_idx) {
        out_x.* = mvx[@intCast(hint)];
        out_y.* = mvy[@intCast(hint)];
        return;
    }
    if (gy == 0 and available[0]) {
        out_x.* = mvx[0];
        out_y.* = mvy[0];
        return;
    }
    var match_count: usize = 0;
    var match_index: usize = 0;
    for (0..3) |i| {
        if (available[i] and refs[i] == ref_idx) {
            match_count += 1;
            match_index = i;
        }
    }
    if (match_count == 1) {
        out_x.* = mvx[match_index];
        out_y.* = mvy[match_index];
        return;
    }
    out_x.* = median3(mvx[0], mvx[1], mvx[2]);
    out_y.* = median3(mvy[0], mvy[1], mvy[2]);
}
fn pSkipMv(ctx: *H264InterCtx, part: *const H264Part, out_x: *i32, out_y: *i32) void {
    const gx: i32 = @intCast(part.x / 4);
    const gy: i32 = @intCast(part.y / 4);
    const coords = [2][2]i32{ .{ gx - 1, gy }, .{ gx, gy - 1 } };
    const cur_mb_idx = (part.y / 16) * ctx.dec.mb_w + part.x / 16;
    for (0..2) |i| {
        const nx = coords[i][0];
        const ny = coords[i][1];
        const state = neighborState(ctx, nx, ny, cur_mb_idx);
        if (state == 0) {
            out_x.* = 0;
            out_y.* = 0;
            return;
        }
        if (state == 3) continue;
        const idx = @as(usize, @intCast(ny)) * ctx.grid_w + @as(usize, @intCast(nx));
        if (ctx.mv0ref[idx] == 0 and ctx.mv0x[idx] == 0 and ctx.mv0y[idx] == 0) {
            out_x.* = 0;
            out_y.* = 0;
            return;
        }
    }
    mvPredict(ctx, part, 0, 0, -1, out_x, out_y);
}
fn colocatedBlock(ctx: *H264InterCtx, part: *const H264Part) ?ColMv {
    const col = ctx.col orelse return null;
    if (ctx.col_w == 0 or ctx.col_h == 0) return null;
    var gx = part.x / 4;
    var gy = part.y / 4;
    if (ctx.dec.sps.direct_8x8_inference and part.w == 8 and part.h == 8) {
        gx += 1;
        gy += 1;
    }
    if (gx >= ctx.col_w or gy >= ctx.col_h) return null;
    return col[gy * ctx.col_w + gx];
}
fn directSpatial(ctx: *H264InterCtx, part: *H264Part) void {
    const gx: i32 = @intCast(part.x / 4);
    const gy: i32 = @intCast(part.y / 4);
    const gw: i32 = @intCast(part.w / 4);
    var coords = [3][2]i32{ .{ gx - 1, gy }, .{ gx, gy - 1 }, .{ gx + gw, gy - 1 } };
    const cur_mb_idx = (part.y / 16) * ctx.dec.mb_w + part.x / 16;
    if (neighborState(ctx, coords[2][0], coords[2][1], cur_mb_idx) == 0) coords[2] = .{ gx - 1, gy - 1 };
    var avail: [3]bool = @splat(false);
    var nref: [2][3]i32 = @splat(@splat(-1));
    var nmvx: [2][3]i32 = @splat(@splat(0));
    var nmvy: [2][3]i32 = @splat(@splat(0));
    for (0..3) |i| {
        const nx = coords[i][0];
        const ny = coords[i][1];
        const state = neighborState(ctx, nx, ny, cur_mb_idx);
        if (state == 1 or state == 2) {
            const idx = @as(usize, @intCast(ny)) * ctx.grid_w + @as(usize, @intCast(nx));
            avail[i] = true;
            nref[0][i] = ctx.mv0ref[idx];
            nref[1][i] = ctx.mv1ref[idx];
            if (state == 1) {
                nmvx[0][i] = ctx.mv0x[idx];
                nmvy[0][i] = ctx.mv0y[idx];
                nmvx[1][i] = ctx.mv1x[idx];
                nmvy[1][i] = ctx.mv1y[idx];
            }
        }
    }
    var out_ref: [2]i32 = .{ -1, -1 };
    var out_mvx: [2]i32 = @splat(0);
    var out_mvy: [2]i32 = @splat(0);
    for (0..2) |list| {
        var best: i32 = -1;
        for (0..3) |i| {
            if (avail[i] and nref[list][i] >= 0 and (best < 0 or nref[list][i] < best)) best = nref[list][i];
        }
        out_ref[list] = best;
        if (best >= 0) {
            var xs: [3]i32 = @splat(0);
            var ys: [3]i32 = @splat(0);
            for (0..3) |i| {
                if (avail[i] and nref[list][i] == best) {
                    xs[i] = nmvx[list][i];
                    ys[i] = nmvy[list][i];
                }
            }
            out_mvx[list] = median3(xs[0], xs[1], xs[2]);
            out_mvy[list] = median3(ys[0], ys[1], ys[2]);
        }
    }
    part.list_mask = 3;
    if (out_ref[0] < 0 and out_ref[1] < 0) {
        part.ref0 = 0;
        part.ref1 = 0;
        part.mv0x = 0;
        part.mv0y = 0;
        part.mv1x = 0;
        part.mv1y = 0;
        return;
    }
    part.ref0 = @max(out_ref[0], 0);
    part.ref1 = @max(out_ref[1], 0);
    part.mv0x = if (out_ref[0] >= 0) out_mvx[0] else 0;
    part.mv0y = if (out_ref[0] >= 0) out_mvy[0] else 0;
    part.mv1x = if (out_ref[1] >= 0) out_mvx[1] else 0;
    part.mv1y = if (out_ref[1] >= 0) out_mvy[1] else 0;
    if (colocatedBlock(ctx, part)) |col| {
        if (part.ref0 == 0 and col.ref0 == 0 and @abs(col.mv0x) <= 1 and @abs(col.mv0y) <= 1) {
            part.mv0x = 0;
            part.mv0y = 0;
        }
        if (part.ref1 == 0 and col.ref1 == 0 and @abs(col.mv1x) <= 1 and @abs(col.mv1y) <= 1) {
            part.mv1x = 0;
            part.mv1y = 0;
        }
    }
}
fn directTemporal(ctx: *H264InterCtx, part: *H264Part) bool {
    const col = colocatedBlock(ctx, part) orelse return false;
    part.list_mask = 3;
    part.ref1 = 0;
    const use_l1 = col.ref_poc0 == 0x7fffffff and col.ref_poc1 != 0x7fffffff;
    if (col.ref_poc0 == 0x7fffffff and col.ref_poc1 == 0x7fffffff) {
        part.ref0 = 0;
        part.mv0x = 0;
        part.mv0y = 0;
        part.mv1x = 0;
        part.mv1y = 0;
        return true;
    }
    const mv_col_x = if (use_l1) col.mv1x else col.mv0x;
    const mv_col_y = if (use_l1) col.mv1y else col.mv0y;
    const ref_poc_col = if (use_l1) col.ref_poc1 else col.ref_poc0;
    var ref0: i32 = -1;
    for (0..ctx.ref_counts[0]) |i| {
        if (ctx.refs[0][i] != null and ctx.ref_poc[0][i] == ref_poc_col) {
            ref0 = @intCast(i);
            break;
        }
    }
    if (ref0 < 0) {
        part.ref0 = 0;
        part.mv0x = 0;
        part.mv0y = 0;
        part.mv1x = 0;
        part.mv1y = 0;
        return true;
    }
    part.ref0 = ref0;
    const td = dbClip3(-128, 127, ctx.col_poc - ref_poc_col);
    const tb = dbClip3(-128, 127, ctx.cur_poc - ref_poc_col);
    if (td == 0) {
        part.mv0x = mv_col_x;
        part.mv0y = mv_col_y;
        part.mv1x = 0;
        part.mv1y = 0;
        return true;
    }
    const tx = @divTrunc(16384 + @divTrunc(if (td < 0) -td else td, 2), td);
    const dsf = dbClip3(-1024, 1023, (tb * tx + 32) >> 6) >> 2;
    part.mv0x = (dsf * mv_col_x + 128) >> 8;
    part.mv0y = (dsf * mv_col_y + 128) >> 8;
    part.mv1x = part.mv0x - mv_col_x;
    part.mv1y = part.mv0y - mv_col_y;
    return true;
}
fn fillDirectParts(parts: *[16]H264Part, mb_x: usize, mb_y: usize, inference: bool) usize {
    if (!inference) {
        parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 16, .list_mask = 3, .direct = true };
        return 1;
    }
    for (0..4) |i| {
        parts[i] = .{ .x = mb_x * 16 + (i % 2) * 8, .y = mb_y * 16 + (i / 2) * 8, .w = 8, .h = 8, .list_mask = 3, .direct = true };
    }
    return 4;
}
fn finalizeParts(ctx: *H264InterCtx, parts: *[16]H264Part, part_count: usize, mb_x: usize, mb_y: usize) void {
    for (0..part_count) |i| {
        if (parts[i].direct) {
            directDerive(ctx, &parts[i]);
        } else {
            if (parts[i].list_mask & 1 != 0) {
                const hint: i32 = if (parts[i].w == 16 and parts[i].h == 8) (if (parts[i].y == mb_y * 16) 1 else 0) else if (parts[i].w == 8 and parts[i].h == 16) (if (parts[i].x == mb_x * 16) 0 else 2) else -1;
                var pred_x: i32 = 0;
                var pred_y: i32 = 0;
                mvPredict(ctx, &parts[i], 0, parts[i].ref0, hint, &pred_x, &pred_y);
                parts[i].mv0x = pred_x + parts[i].mvd0x;
                parts[i].mv0y = pred_y + parts[i].mvd0y;
            }
            if (parts[i].list_mask & 2 != 0) {
                const hint: i32 = if (parts[i].w == 16 and parts[i].h == 8) (if (parts[i].y == mb_y * 16) 1 else 0) else if (parts[i].w == 8 and parts[i].h == 16) (if (parts[i].x == mb_x * 16) 0 else 2) else -1;
                var pred_x: i32 = 0;
                var pred_y: i32 = 0;
                mvPredict(ctx, &parts[i], 1, parts[i].ref1, hint, &pred_x, &pred_y);
                parts[i].mv1x = pred_x + parts[i].mvd1x;
                parts[i].mv1y = pred_y + parts[i].mvd1y;
            }
        }
        mcPart(ctx, &parts[i]);
    }
}
fn directDerive(ctx: *H264InterCtx, part: *H264Part) void {
    if (!ctx.direct_spatial and directTemporal(ctx, part)) return;
    directSpatial(ctx, part);
}
fn wpCombine(ctx: *H264InterCtx, s0: i32, s1: i32, lists: usize, list0: u32, ref0: i32, ref1: i32, chroma: bool, comp: usize) i32 {
    if (!wp_active) {
        if (lists == 2) {
            if (ctx.wp_implicit) {
                const r0i: usize = @intCast(@max(0, @min(31, ref0)));
                const r1i: usize = @intCast(@max(0, @min(31, ref1)));
                const p0 = ctx.ref_poc[0][r0i];
                const p1 = ctx.ref_poc[1][r1i];
                const tb = dbClip3(-128, 127, ctx.cur_poc - p0);
                const td = dbClip3(-128, 127, p1 - p0);
                if (td != 0) {
                    const tx = @divTrunc(16384 + @divTrunc(if (td < 0) -td else td, 2), td);
                    const dsf = dbClip3(-1024, 1023, (tb * tx + 32) >> 6) >> 2;
                    var w1: i32 = 32;
                    if (dsf >= -64 and dsf <= 128) w1 = dsf;
                    const w0 = 64 - w1;
                    return clip255((w0 * s0 + w1 * s1 + 32) >> 6);
                }
            }
            return (s0 + s1 + 1) >> 1;
        }
        return s0;
    }
    const log2 = if (chroma) wp_chroma_log2 else wp_luma_log2;
    const r0: usize = @intCast(@max(0, @min(31, ref0)));
    const r1: usize = @intCast(@max(0, @min(31, ref1)));
    const w0 = if (chroma) wp_chroma_w[list0][r0][comp] else wp_luma_w[list0][r0];
    const o0 = if (chroma) wp_chroma_o[list0][r0][comp] else wp_luma_o[list0][r0];
    if (lists == 1) {
        if (log2 == 0) return clip255(w0 * s0 + o0);
        return clip255((w0 * s0 + (@as(i32, 1) << @intCast(log2 - 1)) + (o0 << @intCast(log2))) >> @intCast(log2));
    }
    const w1 = if (chroma) wp_chroma_w[1][r1][comp] else wp_luma_w[1][r1];
    const o1 = if (chroma) wp_chroma_o[1][r1][comp] else wp_luma_o[1][r1];
    return clip255((w0 * s0 + w1 * s1 + ((o0 + o1 + 1) << @intCast(log2))) >> @intCast(log2 + 1));
}
fn mcPart(ctx: *H264InterCtx, part: *const H264Part) void {
    const dec = ctx.dec;
    const lists: usize = if (part.list_mask == 3) 2 else 1;
    const first_list: u32 = if (part.list_mask == 2) 1 else 0;
    var temp_y: [2][256]i32 = @splat(@splat(0));
    var temp_u: [2][64]i32 = @splat(@splat(0));
    var temp_v: [2][64]i32 = @splat(@splat(0));
    for (0..lists) |li| {
        const list: u32 = if (part.list_mask == 3) @intCast(li) else first_list;
        const part_ref = if (list == 0) part.ref0 else part.ref1;
        var ref_frame = if (list == 0) ctx.ref0 else (ctx.ref1 orelse ctx.ref0);
        if (part_ref >= 0 and part_ref < 32) {
            if (ctx.refs[list][@intCast(part_ref)]) |rf| ref_frame = rf;
        }
        const frame = ref_frame orelse continue;
        const ry = frame.y orelse continue;
        const ru = frame.u orelse continue;
        const rv = frame.v orelse continue;
        const mvx = @max(-32768, @min(32768, if (list == 0) part.mv0x else part.mv1x));
        const mvy = @max(-32768, @min(32768, if (list == 0) part.mv0y else part.mv1y));
        for (0..part.h) |yy| {
            for (0..part.w) |xx| {
                const qx: i32 = @as(i32, @intCast((part.x + xx) * 4)) + mvx;
                const qy: i32 = @as(i32, @intCast((part.y + yy) * 4)) + mvy;
                temp_y[li][yy * part.w + xx] = lumaSampleQ(ry, dec.y_stride, dec.y_stride, dec.mb_h * 16, qx, qy);
            }
        }
        const cw = part.w / 2;
        const chh = part.h / 2;
        for (0..chh) |yy| {
            for (0..cw) |xx| {
                const ex: i32 = @as(i32, @intCast((part.x / 2 + xx) * 8)) + mvx;
                const ey: i32 = @as(i32, @intCast((part.y / 2 + yy) * 8)) + mvy;
                temp_u[li][yy * cw + xx] = chromaSample(ru, dec.c_stride, dec.c_stride, dec.mb_h * 8, ex, ey);
                temp_v[li][yy * cw + xx] = chromaSample(rv, dec.c_stride, dec.c_stride, dec.mb_h * 8, ex, ey);
            }
        }
    }
    for (0..part.h) |yy| {
        for (0..part.w) |xx| {
            const v = wpCombine(ctx, temp_y[0][yy * part.w + xx], temp_y[1][yy * part.w + xx], lists, first_list, part.ref0, part.ref1, false, 0);
            dec.y[(part.y + yy) * dec.y_stride + part.x + xx] = clip255(v);
        }
    }
    const cw = part.w / 2;
    const chh = part.h / 2;
    for (0..chh) |yy| {
        for (0..cw) |xx| {
            const vu = wpCombine(ctx, temp_u[0][yy * cw + xx], temp_u[1][yy * cw + xx], lists, first_list, part.ref0, part.ref1, true, 0);
            const vv = wpCombine(ctx, temp_v[0][yy * cw + xx], temp_v[1][yy * cw + xx], lists, first_list, part.ref0, part.ref1, true, 1);
            dec.u[(part.y / 2 + yy) * dec.c_stride + part.x / 2 + xx] = clip255(vu);
            dec.v[(part.y / 2 + yy) * dec.c_stride + part.x / 2 + xx] = clip255(vv);
        }
    }
    var gy = part.y / 4;
    while (gy < (part.y + part.h) / 4) : (gy += 1) {
        var gx = part.x / 4;
        while (gx < (part.x + part.w) / 4) : (gx += 1) {
            const idx = gy * ctx.grid_w + gx;
            ctx.pred_mask[idx] = part.list_mask | (if (part.direct) @as(u32, 4) else 0);
            if (part.list_mask & 1 != 0) {
                ctx.mv0x[idx] = part.mv0x;
                ctx.mv0y[idx] = part.mv0y;
                ctx.mv0ref[idx] = part.ref0;
            } else {
                ctx.mv0ref[idx] = -1;
            }
            if (part.list_mask & 2 != 0) {
                ctx.mv1x[idx] = part.mv1x;
                ctx.mv1y[idx] = part.mv1y;
                ctx.mv1ref[idx] = part.ref1;
            } else {
                ctx.mv1ref[idx] = -1;
            }
        }
    }
    markPartDone(ctx, part);
}
const db_alpha = [52]i32{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 4, 5, 6, 7, 8, 9, 10, 12, 13, 15, 17, 20, 22, 25, 28, 32, 36, 40, 45, 50, 56, 63, 71, 80, 90, 101, 113, 127, 144, 162, 182, 203, 226, 255, 255 };
const db_beta = [52]i32{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, 14, 14, 15, 15, 16, 16, 17, 17, 18, 18 };
const db_tc0 = [3][52]i32{
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 4, 5, 6, 6, 7, 8, 9, 10, 11, 13 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 5, 5, 6, 7, 8, 8, 10, 11, 12, 13, 15, 17 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 4, 5, 6, 6, 7, 8, 9, 10, 11, 13, 14, 16, 18, 20, 23, 25 },
};
fn dbClip3(lo: i32, hi: i32, v: i32) i32 {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}
fn dbBoundaryStrength(ctx: *H264InterCtx, pgx: usize, pgy: usize, qgx: usize, qgy: usize, mb_edge: bool) i32 {
    const dec = ctx.dec;
    const p_mb = (pgy / 4) * dec.mb_w + pgx / 4;
    const q_mb = (qgy / 4) * dec.mb_w + qgx / 4;
    const p_intra = ctx.intra_mb[p_mb];
    const q_intra = ctx.intra_mb[q_mb];
    if (mb_edge and (p_intra or q_intra)) return 4;
    if (p_intra or q_intra) return 3;
    const gw = ctx.grid_w;
    if (dec.nz_luma[pgy * gw + pgx] > 0 or dec.nz_luma[qgy * gw + qgx] > 0) return 2;
    const p_idx = pgy * gw + pgx;
    const q_idx = qgy * gw + qgx;
    const p_mask: i32 = (if (ctx.mv0ref[p_idx] >= 0) @as(i32, 1) else 0) + (if (ctx.mv1ref[p_idx] >= 0) @as(i32, 2) else 0);
    const q_mask: i32 = (if (ctx.mv0ref[q_idx] >= 0) @as(i32, 1) else 0) + (if (ctx.mv1ref[q_idx] >= 0) @as(i32, 2) else 0);
    if (p_mask != q_mask) return 1;
    if ((p_mask & 1) != 0) {
        const p_poc = if (ctx.mv0ref[p_idx] >= 0 and ctx.mv0ref[p_idx] < 32) ctx.ref_poc[0][@intCast(ctx.mv0ref[p_idx])] else ctx.mv0ref[p_idx];
        const q_poc = if (ctx.mv0ref[q_idx] >= 0 and ctx.mv0ref[q_idx] < 32) ctx.ref_poc[0][@intCast(ctx.mv0ref[q_idx])] else ctx.mv0ref[q_idx];
        if (p_poc != q_poc) return 1;
        if (@abs(ctx.mv0x[p_idx] - ctx.mv0x[q_idx]) >= 4 or @abs(ctx.mv0y[p_idx] - ctx.mv0y[q_idx]) >= 4) return 1;
    }
    if ((p_mask & 2) != 0) {
        const p_poc = if (ctx.mv1ref[p_idx] >= 0 and ctx.mv1ref[p_idx] < 32) ctx.ref_poc[1][@intCast(ctx.mv1ref[p_idx])] else ctx.mv1ref[p_idx];
        const q_poc = if (ctx.mv1ref[q_idx] >= 0 and ctx.mv1ref[q_idx] < 32) ctx.ref_poc[1][@intCast(ctx.mv1ref[q_idx])] else ctx.mv1ref[q_idx];
        if (p_poc != q_poc) return 1;
        if (@abs(ctx.mv1x[p_idx] - ctx.mv1x[q_idx]) >= 4 or @abs(ctx.mv1y[p_idx] - ctx.mv1y[q_idx]) >= 4) return 1;
    }
    return 0;
}
fn dbFilterSet(plane: [*]u8, stride: usize, vertical: bool, ex: usize, ey: usize, bs: i32, qp_p: i32, qp_q: i32, chroma: bool) void {
    if (bs == 0) return;
    var p: [4]i32 = undefined;
    var q: [4]i32 = undefined;
    for (0..4) |i| {
        if (vertical) {
            p[i] = plane[ey * stride + ex - 1 - i];
            q[i] = plane[ey * stride + ex + i];
        } else {
            p[i] = plane[(ey - 1 - i) * stride + ex];
            q[i] = plane[(ey + i) * stride + ex];
        }
    }
    const qp_av = (qp_p + qp_q + 1) >> 1;
    const index_a = dbClip3(0, 51, qp_av + slice_db_alpha_offset);
    const index_b = dbClip3(0, 51, qp_av + slice_db_beta_offset);
    const alpha = db_alpha[@intCast(index_a)];
    const beta = db_beta[@intCast(index_b)];
    if (@abs(p[0] - q[0]) >= alpha or @abs(p[1] - p[0]) >= beta or @abs(q[1] - q[0]) >= beta) return;
    var po: [3]i32 = .{ p[0], p[1], p[2] };
    var qo: [3]i32 = .{ q[0], q[1], q[2] };
    const ap = @abs(p[2] - p[0]);
    const aq = @abs(q[2] - q[0]);
    if (bs < 4) {
        const tc0 = db_tc0[@intCast(bs - 1)][@intCast(index_a)];
        const tc = if (chroma) tc0 + 1 else tc0 + (if (ap < beta) @as(i32, 1) else 0) + (if (aq < beta) @as(i32, 1) else 0);
        const delta = dbClip3(-tc, tc, (((q[0] - p[0]) << 2) + (p[1] - q[1]) + 4) >> 3);
        po[0] = @intCast(clip255(p[0] + delta));
        qo[0] = @intCast(clip255(q[0] - delta));
        if (!chroma and ap < beta) {
            po[1] = p[1] + dbClip3(-tc0, tc0, (p[2] + ((p[0] + q[0] + 1) >> 1) - (p[1] << 1)) >> 1);
        }
        if (!chroma and aq < beta) {
            qo[1] = q[1] + dbClip3(-tc0, tc0, (q[2] + ((p[0] + q[0] + 1) >> 1) - (q[1] << 1)) >> 1);
        }
    } else {
        if (!chroma and ap < beta and @abs(p[0] - q[0]) < ((alpha >> 2) + 2)) {
            po[0] = (p[2] + 2 * p[1] + 2 * p[0] + 2 * q[0] + q[1] + 4) >> 3;
            po[1] = (p[2] + p[1] + p[0] + q[0] + 2) >> 2;
            po[2] = (2 * p[3] + 3 * p[2] + p[1] + p[0] + q[0] + 4) >> 3;
        } else {
            po[0] = (2 * p[1] + p[0] + q[1] + 2) >> 2;
        }
        if (!chroma and aq < beta and @abs(p[0] - q[0]) < ((alpha >> 2) + 2)) {
            qo[0] = (p[1] + 2 * p[0] + 2 * q[0] + 2 * q[1] + q[2] + 4) >> 3;
            qo[1] = (p[0] + q[0] + q[1] + q[2] + 2) >> 2;
            qo[2] = (2 * q[3] + 3 * q[2] + q[1] + q[0] + p[0] + 4) >> 3;
        } else {
            qo[0] = (2 * q[1] + q[0] + p[1] + 2) >> 2;
        }
    }
    for (0..3) |i| {
        if (vertical) {
            plane[ey * stride + ex - 1 - i] = clip255(po[i]);
            plane[ey * stride + ex + i] = clip255(qo[i]);
        } else {
            plane[(ey - 1 - i) * stride + ex] = clip255(po[i]);
            plane[(ey + i) * stride + ex] = clip255(qo[i]);
        }
    }
}
fn dbChromaQp(dec: *H264Dec, mb_idx: usize, comp: usize) i32 {
    return chromaQpFor(dec.mb_qp[mb_idx], dec.pps, comp);
}
fn h264Deblock(dec: *H264Dec, ctx: *H264InterCtx) void {
    if (slice_db_disable == 1) return;
    for (0..dec.mb_h) |mb_y| {
        for (0..dec.mb_w) |mb_x| {
            const mb_idx = mb_y * dec.mb_w + mb_x;
            for (0..4) |edge| {
                const ex = mb_x * 16 + edge * 4;
                if (ex == 0) continue;
                if (edge == 0 and slice_db_disable == 2) continue;
                if (dec.mb_t8[mb_idx] and (edge == 1 or edge == 3)) continue;
                if (edge == 0 and mb_x > 0 and dec.mb_t8[mb_idx - 1]) {} else if (edge == 2) {}
                for (0..4) |seg| {
                    const qgx = mb_x * 4 + edge;
                    const qgy = mb_y * 4 + seg;
                    const bs = dbBoundaryStrength(ctx, qgx - 1, qgy, qgx, qgy, edge == 0);
                    const p_mb = mb_y * dec.mb_w + (qgx - 1) / 4;
                    for (0..4) |k| {
                        dbFilterSet(dec.y, dec.y_stride, true, ex, mb_y * 16 + seg * 4 + k, bs, dec.mb_qp[p_mb], dec.mb_qp[mb_idx], false);
                    }
                }
            }
            for (0..2) |edge| {
                const ex = mb_x * 8 + edge * 4;
                if (ex == 0) continue;
                if (edge == 0 and slice_db_disable == 2) continue;
                for (0..2) |seg| {
                    const qgx = mb_x * 4 + edge * 2;
                    const p_mb = mb_y * dec.mb_w + (qgx - 1) / 4;
                    for (0..4) |k| {
                        const qgy = mb_y * 4 + seg * 2 + k / 2;
                        const bs = dbBoundaryStrength(ctx, qgx - 1, qgy, qgx, qgy, edge == 0);
                        dbFilterSet(dec.u, dec.c_stride, true, ex, mb_y * 8 + seg * 4 + k, bs, dbChromaQp(dec, p_mb, 0), dbChromaQp(dec, mb_idx, 0), true);
                        dbFilterSet(dec.v, dec.c_stride, true, ex, mb_y * 8 + seg * 4 + k, bs, dbChromaQp(dec, p_mb, 1), dbChromaQp(dec, mb_idx, 1), true);
                    }
                }
            }
            for (0..4) |edge| {
                const ey = mb_y * 16 + edge * 4;
                if (ey == 0) continue;
                if (edge == 0 and slice_db_disable == 2) continue;
                if (dec.mb_t8[mb_idx] and (edge == 1 or edge == 3)) continue;
                for (0..4) |seg| {
                    const qgx = mb_x * 4 + seg;
                    const qgy = mb_y * 4 + edge;
                    const bs = dbBoundaryStrength(ctx, qgx, qgy - 1, qgx, qgy, edge == 0);
                    const p_mb = (mb_y - @as(usize, if (edge == 0) 1 else 0)) * dec.mb_w + mb_x;
                    for (0..4) |k| {
                        dbFilterSet(dec.y, dec.y_stride, false, mb_x * 16 + seg * 4 + k, ey, bs, dec.mb_qp[p_mb], dec.mb_qp[mb_idx], false);
                    }
                }
            }
            for (0..2) |edge| {
                const ey = mb_y * 8 + edge * 4;
                if (ey == 0) continue;
                if (edge == 0 and slice_db_disable == 2) continue;
                for (0..2) |seg| {
                    const qgy = mb_y * 4 + edge * 2;
                    const p_mb = (mb_y - @as(usize, if (edge == 0) 1 else 0)) * dec.mb_w + mb_x;
                    for (0..4) |k| {
                        const qgx = mb_x * 4 + seg * 2 + k / 2;
                        const bs = dbBoundaryStrength(ctx, qgx, qgy - 1, qgx, qgy, edge == 0);
                        dbFilterSet(dec.u, dec.c_stride, false, mb_x * 8 + seg * 4 + k, ey, bs, dbChromaQp(dec, p_mb, 0), dbChromaQp(dec, mb_idx, 0), true);
                        dbFilterSet(dec.v, dec.c_stride, false, mb_x * 8 + seg * 4 + k, ey, bs, dbChromaQp(dec, p_mb, 1), dbChromaQp(dec, mb_idx, 1), true);
                    }
                }
            }
        }
    }
}
fn h264Residual(dec: *H264Dec, br: *H264Bits, mb_x: usize, mb_y: usize, cbp_luma: u32, cbp_chroma: u32, qp: i32, is_i16: bool, luma_dc: *const [16]i32, i4_modes: ?*const [16]i32, transform8: bool, i8_modes: ?*const [4]i32, is_intra: bool) bool {
    const pp = dec.pps;
    var qp_c = chromaQpFor(qp, pp, 0);
    if (transform8) {
        for (0..4) |q8| {
            const bx8 = q8 % 2;
            const by8 = q8 / 2;
            if (i8_modes) |modes| predictI8x8(dec, mb_x, mb_y, bx8, by8, modes[q8]);
            var scan8: [64]i32 = @splat(0);
            const coded = (cbp_luma >> @intCast(q8)) & 1 == 1;
            for (0..4) |q4| {
                const blk = block_scan[q8 * 4 + q4];
                const bx = blk % 4;
                const by = blk / 4;
                const gx = mb_x * 4 + bx;
                const gy = mb_y * 4 + by;
                if (coded) {
                    const nc = ncFor(dec, dec.nz_luma, dec.mb_w * 4, gx, gy, mb_x, mb_y, bx, by);
                    const res = cavlcResidual(br, 16, nc) orelse return false;
                    dec.nz_luma[gy * (dec.mb_w * 4) + gx] = @intCast(res.total);
                    dec.nonzero += res.total;
                    for (0..16) |i| scan8[4 * i + q4] = res.levels[i];
                } else {
                    dec.nz_luma[gy * (dec.mb_w * 4) + gx] = 0;
                }
            }
            var levels_raster: [64]i32 = @splat(0);
            for (0..64) |i| levels_raster[zigzag8[i]] = scan8[i];
            var dcoef: [64]i32 = @splat(0);
            dequant8Block(&levels_raster, qp, &dcoef, if (is_intra) 6 else 7);
            idct8Add(&dcoef, dec.y, dec.y_stride, mb_x * 16 + bx8 * 8, mb_y * 16 + by8 * 8);
        }
    } else {
        var bi: usize = 0;
        while (bi < 16) : (bi += 1) {
            const blk = block_scan[bi];
            const bx = blk % 4;
            const by = blk / 4;
            const gx = mb_x * 4 + bx;
            const gy = mb_y * 4 + by;
            const quadrant = bi / 4;
            const coded = (cbp_luma >> @intCast(quadrant)) & 1 == 1;
            var levels_raster: [16]i32 = @splat(0);
            if (coded) {
                const nc = ncFor(dec, dec.nz_luma, dec.mb_w * 4, gx, gy, mb_x, mb_y, bx, by);
                const max_coeff: usize = if (is_i16) 15 else 16;
                const res = cavlcResidual(br, max_coeff, nc) orelse return false;
                dec.nz_luma[gy * (dec.mb_w * 4) + gx] = @intCast(res.total);
                dec.nonzero += res.total;
                if (is_i16) {
                    for (0..15) |i| levels_raster[zigzag4[i + 1]] = res.levels[i];
                } else {
                    for (0..16) |i| levels_raster[zigzag4[i]] = res.levels[i];
                }
            } else {
                dec.nz_luma[gy * (dec.mb_w * 4) + gx] = 0;
            }
            if (i4_modes) |modes| predictI4x4(dec, mb_x, mb_y, bx, by, modes[blk]);
            var dcoef: [16]i32 = @splat(0);
            if (is_i16) {
                dequantBlock(&levels_raster, qp, luma_dc[by * 4 + bx], &dcoef, if (is_intra) 0 else 3);
            } else {
                dequantBlock(&levels_raster, qp, null, &dcoef, if (is_intra) 0 else 3);
            }
            idct4Add(&dcoef, dec.y, dec.y_stride, mb_x * 16 + bx * 4, mb_y * 16 + by * 4);
        }
    }
    var chroma_dc: [2][4]i32 = .{ @splat(0), @splat(0) };
    if (cbp_chroma >= 1) {
        for (0..2) |comp| {
            const res = cavlcResidual(br, 4, -1) orelse return false;
            dec.nonzero += res.total;
            const lv = [4]i32{ res.levels[0], res.levels[1], res.levels[2], res.levels[3] };
            const f = [4]i32{ lv[0] + lv[1] + lv[2] + lv[3], lv[0] - lv[1] + lv[2] - lv[3], lv[0] + lv[1] - lv[2] - lv[3], lv[0] - lv[1] - lv[2] + lv[3] };
            qp_c = chromaQpFor(qp, pp, comp);
            const ls00 = (levelScale(qp_c, 0) >> 4) * scaling_lists[if (is_intra) 1 + comp else 4 + comp][0];
            for (0..4) |i| chroma_dc[comp][i] = ((f[i] * ls00) << @intCast(@divFloor(qp_c, 6))) >> 5;
        }
    }
    for (0..2) |comp| {
        qp_c = chromaQpFor(qp, pp, comp);
        const plane = if (comp == 0) dec.u else dec.v;
        for (0..4) |cbi| {
            const bx = cbi % 2;
            const by = cbi / 2;
            const gx = mb_x * 2 + bx;
            const gy = mb_y * 2 + by;
            const grid = dec.nz_chroma + comp * (dec.mb_w * 2 * dec.mb_h * 2);
            var levels_raster: [16]i32 = @splat(0);
            if (cbp_chroma == 2) {
                const nc = ncFor(dec, grid, dec.mb_w * 2, gx, gy, mb_x, mb_y, bx, by);
                const res = cavlcResidual(br, 15, nc) orelse return false;
                grid[gy * (dec.mb_w * 2) + gx] = @intCast(res.total);
                dec.nonzero += res.total;
                for (0..15) |i| levels_raster[zigzag4[i + 1]] = res.levels[i];
            } else {
                grid[gy * (dec.mb_w * 2) + gx] = 0;
            }
            var dcoef: [16]i32 = @splat(0);
            dequantBlock(&levels_raster, qp_c, chroma_dc[comp][by * 2 + bx], &dcoef, if (is_intra) 1 + comp else 4 + comp);
            idct4Add(&dcoef, plane, dec.c_stride, mb_x * 8 + bx * 4, mb_y * 8 + by * 4);
        }
    }
    return br.ok;
}
fn h264IntraMb(dec: *H264Dec, br: *H264Bits, mb_x: usize, mb_y: usize, intra_type: u32, qp: *i32, frame: *H264Frame) bool {
    if (intra_type == 25) {
        frame.ipcm_mbs += 1;
        br.pos = (br.pos + 7) / 8 * 8;
        for (0..16) |yy| {
            for (0..16) |xx| {
                if (br.pos / 8 >= br.len) return false;
                dec.y[(mb_y * 16 + yy) * dec.y_stride + mb_x * 16 + xx] = br.data[br.pos / 8];
                br.pos += 8;
            }
        }
        for (0..2) |comp| {
            const plane = if (comp == 0) dec.u else dec.v;
            for (0..8) |yy| {
                for (0..8) |xx| {
                    if (br.pos / 8 >= br.len) return false;
                    plane[(mb_y * 8 + yy) * dec.c_stride + mb_x * 8 + xx] = br.data[br.pos / 8];
                    br.pos += 8;
                }
            }
        }
        for (0..16) |bi| {
            const bx = bi % 4;
            const by = bi / 4;
            dec.nz_luma[(mb_y * 4 + by) * (dec.mb_w * 4) + mb_x * 4 + bx] = 16;
            dec.pred_modes[(mb_y * 4 + by) * (dec.mb_w * 4) + mb_x * 4 + bx] = 2;
        }
        dec.dc_nz[mb_y * dec.mb_w + mb_x] = 0;
        return true;
    }
    if (intra_type > 25) return false;
    const is_i16 = intra_type >= 1;
    var cbp_luma: u32 = 0;
    var cbp_chroma: u32 = 0;
    var chroma_mode: i32 = 0;
    var i16_mode: i32 = 0;
    var i4_modes: [16]i32 = @splat(2);
    var i8_modes: [4]i32 = @splat(2);
    var transform8 = false;
    if (is_i16) {
        frame.i16x16_mbs += 1;
        const t = intra_type - 1;
        i16_mode = @intCast(t % 4);
        cbp_chroma = (t / 4) % 3;
        cbp_luma = if (t / 12 == 1) 15 else 0;
        chroma_mode = @intCast(br.ue());
        if (chroma_mode > 3) return false;
    } else if (dec.pps.transform_8x8_mode and br.bit() == 1) {
        transform8 = true;
        frame.i4x4_mbs += 1;
        for (0..4) |q8| {
            const bx8 = q8 % 2;
            const by8 = q8 / 2;
            const gx = mb_x * 4 + bx8 * 2;
            const gy = mb_y * 4 + by8 * 2;
            const have_left = bx8 > 0 or mb_x > 0;
            const have_top = by8 > 0 or mb_y > 0;
            var most_probable: i32 = 2;
            if (have_left and have_top) {
                const left_mode = dec.pred_modes[gy * (dec.mb_w * 4) + gx - 1];
                const top_mode = dec.pred_modes[(gy - 1) * (dec.mb_w * 4) + gx];
                most_probable = @min(left_mode, top_mode);
            }
            if (br.bit() == 1) {
                i8_modes[q8] = most_probable;
            } else {
                const rem = br.bits(3);
                i8_modes[q8] = if (@as(i32, @intCast(rem)) < most_probable) @intCast(rem) else @as(i32, @intCast(rem)) + 1;
            }
            for (0..4) |q| {
                dec.pred_modes[(gy + q / 2) * (dec.mb_w * 4) + gx + q % 2] = i8_modes[q8];
            }
        }
        chroma_mode = @intCast(br.ue());
        if (chroma_mode > 3) return false;
        const cbp_code = br.ue();
        if (cbp_code >= 48) return false;
        const cbp = cbp_intra[cbp_code];
        cbp_luma = cbp & 15;
        cbp_chroma = cbp >> 4;
    } else {
        frame.i4x4_mbs += 1;
        for (0..16) |bi| {
            const blk = block_scan[bi];
            const bx = blk % 4;
            const by = blk / 4;
            const gx = mb_x * 4 + bx;
            const gy = mb_y * 4 + by;
            const have_left = bx > 0 or mb_x > 0;
            const have_top = by > 0 or mb_y > 0;
            var most_probable: i32 = 2;
            if (have_left and have_top) {
                const left_mode = dec.pred_modes[gy * (dec.mb_w * 4) + gx - 1];
                const top_mode = dec.pred_modes[(gy - 1) * (dec.mb_w * 4) + gx];
                most_probable = @min(left_mode, top_mode);
            }
            if (br.bit() == 1) {
                i4_modes[blk] = most_probable;
            } else {
                const rem = br.bits(3);
                i4_modes[blk] = if (@as(i32, @intCast(rem)) < most_probable) @intCast(rem) else @as(i32, @intCast(rem)) + 1;
            }
            dec.pred_modes[gy * (dec.mb_w * 4) + gx] = i4_modes[blk];
        }
        chroma_mode = @intCast(br.ue());
        if (chroma_mode > 3) return false;
        const cbp_code = br.ue();
        if (cbp_code >= 48) return false;
        const cbp = cbp_intra[cbp_code];
        cbp_luma = cbp & 15;
        cbp_chroma = cbp >> 4;
    }
    if (is_i16) {
        for (0..16) |bi| {
            const bx = bi % 4;
            const by = bi / 4;
            dec.pred_modes[(mb_y * 4 + by) * (dec.mb_w * 4) + mb_x * 4 + bx] = 2;
        }
        predictI16(dec, mb_x, mb_y, i16_mode);
    }
    predictChroma(dec, mb_x, mb_y, chroma_mode, dec.u);
    predictChroma(dec, mb_x, mb_y, chroma_mode, dec.v);
    if (cbp_luma != 0 or cbp_chroma != 0 or is_i16) {
        const qp_delta = br.se();
        if (qp_delta < -51 or qp_delta > 51) return false;
        qp.* = @mod(qp.* + qp_delta + 52, 52);
    }
    var luma_dc: [16]i32 = @splat(0);
    if (is_i16) {
        const nc_dc = ncFor(dec, dec.nz_luma, dec.mb_w * 4, mb_x * 4, mb_y * 4, mb_x, mb_y, 0, 0);
        const res = cavlcResidual(br, 16, nc_dc) orelse return false;
        dec.dc_nz[mb_y * dec.mb_w + mb_x] = @intCast(res.total);
        dec.nonzero += res.total;
        var dc_levels: [16]i32 = @splat(0);
        for (0..16) |i| dc_levels[zigzag4[i]] = res.levels[i];
        var t: [16]i32 = @splat(0);
        for (0..4) |row| {
            const r0 = dc_levels[row * 4];
            const r1 = dc_levels[row * 4 + 1];
            const r2 = dc_levels[row * 4 + 2];
            const r3 = dc_levels[row * 4 + 3];
            t[row * 4] = r0 + r1 + r2 + r3;
            t[row * 4 + 1] = r0 + r1 - r2 - r3;
            t[row * 4 + 2] = r0 - r1 - r2 + r3;
            t[row * 4 + 3] = r0 - r1 + r2 - r3;
        }
        const ls00 = (levelScale(qp.*, 0) >> 4) * scaling_lists[0][0];
        for (0..4) |col| {
            const c0 = t[col];
            const c1 = t[4 + col];
            const c2 = t[8 + col];
            const c3 = t[12 + col];
            const f = [4]i32{ c0 + c1 + c2 + c3, c0 + c1 - c2 - c3, c0 - c1 - c2 + c3, c0 - c1 + c2 - c3 };
            for (0..4) |ii| {
                if (qp.* >= 36) {
                    luma_dc[ii * 4 + col] = (f[ii] * ls00) << @intCast(@divFloor(qp.*, 6) - 6);
                } else {
                    luma_dc[ii * 4 + col] = (f[ii] * ls00 + (@as(i32, 1) << @intCast(5 - @divFloor(qp.*, 6)))) >> @intCast(6 - @divFloor(qp.*, 6));
                }
            }
        }
    } else {
        dec.dc_nz[mb_y * dec.mb_w + mb_x] = 0;
    }
    dec.mb_t8[mb_y * dec.mb_w + mb_x] = transform8;
    return h264Residual(dec, br, mb_x, mb_y, cbp_luma, cbp_chroma, qp.*, is_i16, &luma_dc, if (is_i16 or transform8) null else &i4_modes, transform8, if (transform8) &i8_modes else null, true);
}
fn teDecode(br: *H264Bits, range: i32) i32 {
    if (range <= 1) return 0;
    if (range == 2) return @intCast(1 - br.bit());
    return @intCast(br.ue());
}
export fn if_h264_decode_slice(nal: ?[*]const u8, len: usize, sps: ?*const H264Sps, pps: ?*const H264Pps, ref0: ?*const H264Frame, ref1: ?*const H264Frame, out: ?*H264Frame, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const refs_l0 = [1]?*const H264Frame{ref0};
    const refs_l1 = [1]?*const H264Frame{ref1};
    return h264DecodeSliceRefs(nal, len, sps, pps, &refs_l0, 1, &refs_l1, 1, null, null, 0, out, err, errcap);
}
export fn if_h264_decode_slice_refs(nal: ?[*]const u8, len: usize, sps: ?*const H264Sps, pps: ?*const H264Pps, refs_l0: ?[*]const ?*const H264Frame, num_l0: usize, refs_l1: ?[*]const ?*const H264Frame, num_l1: usize, ref_poc_l0: ?[*]const i32, ref_poc_l1: ?[*]const i32, cur_poc: c_int, out: ?*H264Frame, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const empty = [1]?*const H264Frame{null};
    return h264DecodeSliceRefs(nal, len, sps, pps, refs_l0 orelse &empty, if (refs_l0 == null) 0 else num_l0, refs_l1 orelse &empty, if (refs_l1 == null) 0 else num_l1, ref_poc_l0, ref_poc_l1, cur_poc, out, err, errcap);
}
fn h264DecodeSliceRefs(nal: ?[*]const u8, len: usize, sps: ?*const H264Sps, pps: ?*const H264Pps, refs_l0: [*]const ?*const H264Frame, num_l0: usize, refs_l1: [*]const ?*const H264Frame, num_l1: usize, ref_poc_l0: ?[*]const i32, ref_poc_l1: ?[*]const i32, cur_poc: i32, out: ?*H264Frame, err: ?[*]u8, errcap: usize) c_int {
    const ref0: ?*const H264Frame = if (num_l0 > 0) refs_l0[0] else null;
    const ref1: ?*const H264Frame = if (num_l1 > 0) refs_l1[0] else null;
    const d = nal orelse return abi.ERR_INVALID;
    const sp = sps orelse return abi.ERR_INVALID;
    const pp = pps orelse return abi.ERR_INVALID;
    const frame = out orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(frame), 0, @sizeOf(H264Frame));
    if (!sp.frame_mbs_only or sp.chroma_format_idc != 1 or sp.bit_depth_luma != 8) {
        abi.setErr(err, errcap, "only frame 4:2:0 8bit supported");
        return abi.ERR_UNSUPPORTED;
    }
    if (sp.width_mbs <= 0 or sp.height_mbs <= 0 or sp.width_mbs > 512 or sp.height_mbs > 512) return abi.ERR_INVALID;
    if (@as(i64, sp.width_mbs) * @as(i64, sp.height_mbs) > 131072) return abi.ERR_INVALID;
    var rbsp_len: usize = 0;
    const rbsp = h264Rbsp(d, len, &rbsp_len) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(rbsp));
    if (rbsp_len < 2) return abi.ERR_PARSE;
    const nal_type = rbsp[0] & 31;
    if (nal_type != 1 and nal_type != 5) return abi.ERR_UNSUPPORTED;
    var slice: H264Slice = undefined;
    _ = c.memset(@ptrCast(&slice), 0, @sizeOf(H264Slice));
    var br = H264Bits{ .data = rbsp, .len = rbsp_len, .pos = 8, .ok = true };
    if (!h264SliceHeaderBits(&br, nal_type, (rbsp[0] >> 5) & 3, sp, pp, &slice)) {
        abi.setErr(err, errcap, "slice header parse failed");
        return abi.ERR_PARSE;
    }
    const slice_type_mod = @mod(slice.slice_type, 5);
    if (slice_type_mod == 3 or slice_type_mod == 4) {
        abi.setErr(err, errcap, "sp/si slices unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    if (slice.first_mb != 0) {
        abi.setErr(err, errcap, "only first_mb 0 supported");
        return abi.ERR_UNSUPPORTED;
    }
    if (pp.entropy_coding_mode) {
        return h264CabacDecodeSlice(rbsp, rbsp_len, &br, sp, pp, &slice, ref0, ref1, refs_l0, num_l0, refs_l1, num_l1, ref_poc_l0, ref_poc_l1, cur_poc, frame, err, errcap);
    }
    const mb_w: usize = @intCast(sp.width_mbs);
    const mb_h: usize = @intCast(sp.height_mbs);
    const y_stride = mb_w * 16;
    const c_stride = mb_w * 8;
    const y_plane = abi.allocBytes(y_stride * mb_h * 16) orelse return abi.ERR_OOM;
    const u_plane = abi.allocBytes(c_stride * mb_h * 8) orelse {
        c.free(@ptrCast(y_plane));
        return abi.ERR_OOM;
    };
    const v_plane = abi.allocBytes(c_stride * mb_h * 8) orelse {
        c.free(@ptrCast(y_plane));
        c.free(@ptrCast(u_plane));
        return abi.ERR_OOM;
    };
    _ = c.memset(y_plane, 128, y_stride * mb_h * 16);
    _ = c.memset(u_plane, 128, c_stride * mb_h * 8);
    _ = c.memset(v_plane, 128, c_stride * mb_h * 8);
    const grid_w = mb_w * 4;
    const grid_h = mb_h * 4;
    const nz_luma_buf = abi.allocZero(grid_w * grid_h * 4) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(nz_luma_buf));
    const nz_chroma_buf = abi.allocZero(mb_w * 2 * mb_h * 2 * 4 * 2) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(nz_chroma_buf));
    const modes_buf = abi.allocBytes(grid_w * grid_h * 4) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(modes_buf));
    const dc_nz_buf = abi.allocZero(mb_w * mb_h * 4) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(dc_nz_buf));
    const pred_modes: [*]i32 = @ptrCast(@alignCast(modes_buf));
    for (0..grid_w * grid_h) |i| pred_modes[i] = 2;
    const mb_qp_buf = abi.allocZero(mb_w * mb_h * 4) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(mb_qp_buf));
    const mb_t8_buf = abi.allocZero(mb_w * mb_h) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(mb_t8_buf));
    var dec = H264Dec{ .sps = sp, .pps = pp, .mb_w = mb_w, .mb_h = mb_h, .y = y_plane, .u = u_plane, .v = v_plane, .y_stride = y_stride, .c_stride = c_stride, .nz_luma = @ptrCast(@alignCast(nz_luma_buf)), .nz_chroma = @ptrCast(@alignCast(nz_chroma_buf)), .pred_modes = pred_modes, .dc_nz = @ptrCast(@alignCast(dc_nz_buf)), .nonzero = 0, .mb_qp = @ptrCast(@alignCast(mb_qp_buf)), .mb_t8 = @ptrCast(mb_t8_buf) };
    for (0..mb_w * mb_h) |mbi| dec.mb_qp[mbi] = slice.qp;
    const mv_buf = abi.allocZero(grid_w * grid_h * 4 * 12) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(mv_buf));
    const mv_all: [*]i32 = @ptrCast(@alignCast(mv_buf));
    const intra_buf = abi.allocZero(mb_w * mb_h) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(intra_buf));
    var ctx = H264InterCtx{
        .dec = &dec,
        .ref0 = ref0,
        .ref1 = ref1,
        .mv0x = mv_all,
        .mv0y = mv_all + grid_w * grid_h,
        .mv0ref = mv_all + grid_w * grid_h * 2,
        .mv1x = mv_all + grid_w * grid_h * 3,
        .mv1y = mv_all + grid_w * grid_h * 4,
        .mv1ref = mv_all + grid_w * grid_h * 5,
        .mvd0x = mv_all + grid_w * grid_h * 6,
        .mvd0y = mv_all + grid_w * grid_h * 7,
        .mvd1x = mv_all + grid_w * grid_h * 8,
        .mvd1y = mv_all + grid_w * grid_h * 9,
        .intra_mb = @ptrCast(intra_buf),
        .pred_mask = @ptrCast(mv_all + grid_w * grid_h * 10),
        .part_done = @ptrCast(mv_all + grid_w * grid_h * 11),
        .grid_w = grid_w,
        .grid_h = grid_h,
    };
    for (0..grid_w * grid_h) |i| {
        ctx.mv0ref[i] = -1;
        ctx.mv1ref[i] = -1;
    }
    ctx.ref_counts = .{ @min(num_l0, 32), @min(num_l1, 32) };
    for (0..ctx.ref_counts[0]) |i| {
        ctx.refs[0][i] = refs_l0[i];
        if (ref_poc_l0) |rp| ctx.ref_poc[0][i] = rp[i];
    }
    for (0..ctx.ref_counts[1]) |i| {
        ctx.refs[1][i] = refs_l1[i];
        if (ref_poc_l1) |rp| ctx.ref_poc[1][i] = rp[i];
    }
    ctx.cur_poc = cur_poc;
    ctx.wp_implicit = slice_wp_implicit;
    ctx.direct_spatial = slice_direct_spatial;
    ctx.col = pending_col;
    ctx.col_w = pending_col_w;
    ctx.col_h = pending_col_h;
    ctx.col_poc = pending_col_poc;
    var qp: i32 = slice.qp;
    const total_mbs = mb_w * mb_h;
    var mb_index: usize = 0;
    var failed = false;
    while (mb_index < total_mbs and !failed) {
        if (slice_type_mod != 2) {
            const skip_run = br.ue();
            if (!br.ok or skip_run > total_mbs) {
                failed = true;
                break;
            }
            var skipped: u32 = 0;
            while (skipped < skip_run and mb_index < total_mbs) : (skipped += 1) {
                const mb_x = mb_index % mb_w;
                const mb_y = mb_index / mb_w;
                if (slice_type_mod == 1) {
                    var sparts: [16]H264Part = @splat(.{});
                    const scount = fillDirectParts(&sparts, mb_x, mb_y, sp.direct_8x8_inference);
                    for (0..scount) |si| {
                        directDerive(&ctx, &sparts[si]);
                        mcPart(&ctx, &sparts[si]);
                    }
                } else {
                    var part = H264Part{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 16, .list_mask = 1, .ref0 = 0, .ref1 = 0 };
                    pSkipMv(&ctx, &part, &part.mv0x, &part.mv0y);
                    mcPart(&ctx, &part);
                }
                for (0..16) |bi| {
                    dec.nz_luma[(mb_y * 4 + bi / 4) * grid_w + mb_x * 4 + bi % 4] = 0;
                    dec.pred_modes[(mb_y * 4 + bi / 4) * grid_w + mb_x * 4 + bi % 4] = 2;
                }
                for (0..2) |comp| {
                    const grid = dec.nz_chroma + comp * (mb_w * 2 * mb_h * 2);
                    for (0..4) |bi| grid[(mb_y * 2 + bi / 2) * (mb_w * 2) + mb_x * 2 + bi % 2] = 0;
                }
                dec.dc_nz[mb_index] = 0;
                dec.mb_qp[mb_index] = qp;
                mb_index += 1;
            }
            if (mb_index >= total_mbs) break;
        }
        const mb_x = mb_index % mb_w;
        const mb_y = mb_index / mb_w;
        const mb_type = br.ue();
        if (!br.ok) {
            failed = true;
            break;
        }
        var intra_type: ?u32 = null;
        if (slice_type_mod == 2) {
            intra_type = mb_type;
        } else if (slice_type_mod == 0 or slice_type_mod == 3) {
            if (mb_type >= 5) intra_type = mb_type - 5;
        } else if (slice_type_mod == 1) {
            if (mb_type >= 23) intra_type = mb_type - 23;
        }
        if (intra_type) |itype| {
            ctx.intra_mb[mb_index] = true;
            if (!h264IntraMb(&dec, &br, mb_x, mb_y, itype, &qp, frame)) failed = true;
            markMbDone(&ctx, mb_x, mb_y);
            dec.mb_qp[mb_index] = qp;
            mb_index += 1;
            continue;
        }
        var parts: [16]H264Part = @splat(.{});
        var part_count: usize = 0;
        var sub_types: [4]u32 = @splat(0);
        var is_8x8 = false;
        var direct_mb = false;
        if (slice_type_mod == 0 or slice_type_mod == 3) {
            switch (mb_type) {
                0 => {
                    parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 16, .list_mask = 1 };
                    part_count = 1;
                },
                1 => {
                    parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 8, .list_mask = 1 };
                    parts[1] = .{ .x = mb_x * 16, .y = mb_y * 16 + 8, .w = 16, .h = 8, .list_mask = 1 };
                    part_count = 2;
                },
                2 => {
                    parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 8, .h = 16, .list_mask = 1 };
                    parts[1] = .{ .x = mb_x * 16 + 8, .y = mb_y * 16, .w = 8, .h = 16, .list_mask = 1 };
                    part_count = 2;
                },
                3, 4 => {
                    is_8x8 = true;
                },
                else => failed = true,
            }
        } else if (slice_type_mod == 1) {
            if (mb_type == 0) {
                direct_mb = true;
                part_count = fillDirectParts(&parts, mb_x, mb_y, sp.direct_8x8_inference);
            } else if (mb_type >= 1 and mb_type <= 3) {
                const mask: u32 = if (mb_type == 1) 1 else if (mb_type == 2) 2 else 3;
                parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 16, .list_mask = mask };
                part_count = 1;
            } else if (mb_type >= 4 and mb_type <= 21) {
                const masks = [18][2]u32{
                    .{ 1, 1 }, .{ 1, 1 }, .{ 2, 2 }, .{ 2, 2 }, .{ 1, 2 }, .{ 1, 2 },
                    .{ 2, 1 }, .{ 2, 1 }, .{ 1, 3 }, .{ 1, 3 }, .{ 2, 3 }, .{ 2, 3 },
                    .{ 3, 1 }, .{ 3, 1 }, .{ 3, 2 }, .{ 3, 2 }, .{ 3, 3 }, .{ 3, 3 },
                };
                const entry = masks[mb_type - 4];
                if ((mb_type - 4) % 2 == 0) {
                    parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 8, .list_mask = entry[0] };
                    parts[1] = .{ .x = mb_x * 16, .y = mb_y * 16 + 8, .w = 16, .h = 8, .list_mask = entry[1] };
                } else {
                    parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 8, .h = 16, .list_mask = entry[0] };
                    parts[1] = .{ .x = mb_x * 16 + 8, .y = mb_y * 16, .w = 8, .h = 16, .list_mask = entry[1] };
                }
                part_count = 2;
            } else if (mb_type == 22) {
                is_8x8 = true;
            } else {
                failed = true;
            }
        }
        if (failed) break;
        if (is_8x8) {
            for (0..4) |i| {
                sub_types[i] = br.ue();
                if (!br.ok) failed = true;
            }
            if (failed) break;
            for (0..4) |sub| {
                const sx = mb_x * 16 + (sub % 2) * 8;
                const sy = mb_y * 16 + (sub / 2) * 8;
                const st = sub_types[sub];
                if (slice_type_mod == 1) {
                    const sub_masks = [13]u32{ 3, 1, 2, 3, 1, 1, 2, 2, 3, 3, 1, 2, 3 };
                    if (st > 12) {
                        failed = true;
                        break;
                    }
                    const mask = sub_masks[st];
                    if (st == 0) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 8, .h = 8, .list_mask = 3, .direct = true };
                        part_count += 1;
                    } else if (st >= 1 and st <= 3) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 8, .h = 8, .list_mask = mask };
                        part_count += 1;
                    } else if (st == 4 or st == 6 or st == 8) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 8, .h = 4, .list_mask = mask };
                        parts[part_count + 1] = .{ .x = sx, .y = sy + 4, .w = 8, .h = 4, .list_mask = mask };
                        part_count += 2;
                    } else if (st == 5 or st == 7 or st == 9) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 4, .h = 8, .list_mask = mask };
                        parts[part_count + 1] = .{ .x = sx + 4, .y = sy, .w = 4, .h = 8, .list_mask = mask };
                        part_count += 2;
                    } else {
                        for (0..4) |q| {
                            parts[part_count] = .{ .x = sx + (q % 2) * 4, .y = sy + (q / 2) * 4, .w = 4, .h = 4, .list_mask = mask };
                            part_count += 1;
                        }
                    }
                } else {
                    if (st > 3) {
                        failed = true;
                        break;
                    }
                    if (st == 0) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 8, .h = 8, .list_mask = 1 };
                        part_count += 1;
                    } else if (st == 1) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 8, .h = 4, .list_mask = 1 };
                        parts[part_count + 1] = .{ .x = sx, .y = sy + 4, .w = 8, .h = 4, .list_mask = 1 };
                        part_count += 2;
                    } else if (st == 2) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 4, .h = 8, .list_mask = 1 };
                        parts[part_count + 1] = .{ .x = sx + 4, .y = sy, .w = 4, .h = 8, .list_mask = 1 };
                        part_count += 2;
                    } else {
                        for (0..4) |q| {
                            parts[part_count] = .{ .x = sx + (q % 2) * 4, .y = sy + (q / 2) * 4, .w = 4, .h = 4, .list_mask = 1 };
                            part_count += 1;
                        }
                    }
                }
            }
            if (failed) break;
        }
        for (0..part_count) |pi| {
            var pgy = parts[pi].y / 4;
            while (pgy < (parts[pi].y + parts[pi].h) / 4) : (pgy += 1) {
                var pgx = parts[pi].x / 4;
                while (pgx < (parts[pi].x + parts[pi].w) / 4) : (pgx += 1) ctx.pred_mask[pgy * grid_w + pgx] = parts[pi].list_mask | (if (parts[pi].direct) @as(u32, 4) else 0);
            }
        }
        if (!direct_mb) {
            if (slice.num_ref_idx_l0 > 1 and !(slice_type_mod != 1 and mb_type == 4)) {
                var last_ref: i32 = -1;
                var last_x: usize = 0;
                var last_y: usize = 0;
                for (0..part_count) |i| {
                    if (parts[i].direct or parts[i].list_mask & 1 == 0) continue;
                    if (is_8x8 and parts[i].x / 8 == last_x and parts[i].y / 8 == last_y and last_ref >= 0) {
                        parts[i].ref0 = last_ref;
                    } else {
                        parts[i].ref0 = teDecode(&br, slice.num_ref_idx_l0);
                        last_ref = parts[i].ref0;
                        last_x = parts[i].x / 8;
                        last_y = parts[i].y / 8;
                    }
                }
            }
            if (slice_type_mod == 1 and slice.num_ref_idx_l1 > 1) {
                var last_ref: i32 = -1;
                var last_x: usize = 0;
                var last_y: usize = 0;
                for (0..part_count) |i| {
                    if (parts[i].direct or parts[i].list_mask & 2 == 0) continue;
                    if (is_8x8 and parts[i].x / 8 == last_x and parts[i].y / 8 == last_y and last_ref >= 0) {
                        parts[i].ref1 = last_ref;
                    } else {
                        parts[i].ref1 = teDecode(&br, slice.num_ref_idx_l1);
                        last_ref = parts[i].ref1;
                        last_x = parts[i].x / 8;
                        last_y = parts[i].y / 8;
                    }
                }
            }
            presetRefGrid(&ctx, &parts, part_count);
            for (0..part_count) |i| {
                if (parts[i].direct or parts[i].list_mask & 1 == 0) continue;
                parts[i].mvd0x = br.se();
                parts[i].mvd0y = br.se();
            }
            if (slice_type_mod == 1) {
                for (0..part_count) |i| {
                    if (parts[i].direct or parts[i].list_mask & 2 == 0) continue;
                    parts[i].mvd1x = br.se();
                    parts[i].mvd1y = br.se();
                }
            }
        }
        finalizeParts(&ctx, &parts, part_count, mb_x, mb_y);
        for (0..16) |bi| dec.pred_modes[(mb_y * 4 + bi / 4) * grid_w + mb_x * 4 + bi % 4] = 2;
        dec.dc_nz[mb_index] = 0;
        const cbp_code = br.ue();
        if (cbp_code >= 48 or !br.ok) {
            failed = true;
            break;
        }
        const cbp = cbp_inter[cbp_code];
        const cbp_luma = cbp & 15;
        const cbp_chroma = cbp >> 4;
        var no_sub_8x8 = true;
        if (is_8x8) {
            for (0..4) |sub| {
                const st = sub_types[sub];
                if (slice_type_mod == 1) {
                    if (st > 3) no_sub_8x8 = false;
                    if (st == 0 and !sp.direct_8x8_inference) no_sub_8x8 = false;
                } else if (st != 0) {
                    no_sub_8x8 = false;
                }
            }
        }
        var transform8 = false;
        if (cbp_luma > 0 and pp.transform_8x8_mode and no_sub_8x8 and (!direct_mb or sp.direct_8x8_inference)) {
            transform8 = br.bit() == 1;
        }
        if (cbp_luma != 0 or cbp_chroma != 0) {
            const qp_delta = br.se();
            if (qp_delta < -51 or qp_delta > 51) failed = true;
            qp = @mod(qp + qp_delta + 52, 52);
        }
        const zero_dc: [16]i32 = @splat(0);
        if (!h264Residual(&dec, &br, mb_x, mb_y, cbp_luma, cbp_chroma, qp, false, &zero_dc, null, transform8, null, false)) failed = true;
        dec.mb_qp[mb_index] = qp;
        dec.mb_t8[mb_index] = transform8;
        mb_index += 1;
    }
    if (failed) {
        c.free(@ptrCast(y_plane));
        c.free(@ptrCast(u_plane));
        c.free(@ptrCast(v_plane));
        abi.setErr(err, errcap, "slice decode failed");
        return abi.ERR_PARSE;
    }
    saveColocated(&ctx);
    h264Deblock(&dec, &ctx);
    frame.width = sp.width;
    frame.height = sp.height;
    frame.y = y_plane;
    frame.u = u_plane;
    frame.v = v_plane;
    frame.mb_count = total_mbs;
    frame.nonzero_coeffs = dec.nonzero;
    return abi.OK;
}
const cabac_range_lps = [64][4]u16{
    .{128,176,208,240},.{128,167,197,227},.{128,158,187,216},.{123,150,178,205},
    .{116,142,169,195},.{111,135,160,185},.{105,128,152,175},.{100,122,144,166},
    .{95,116,137,158},.{90,110,130,150},.{85,104,123,142},.{81,99,117,135},
    .{77,94,111,128},.{73,89,105,122},.{69,85,100,116},.{66,80,95,110},
    .{62,76,90,104},.{59,72,86,99},.{56,69,81,94},.{53,65,77,89},
    .{51,62,73,85},.{48,59,69,80},.{46,56,66,76},.{43,53,63,72},
    .{41,50,59,69},.{39,48,56,65},.{37,45,54,62},.{35,43,51,59},
    .{33,41,48,56},.{32,39,46,53},.{30,37,43,50},.{29,35,41,48},
    .{27,33,39,45},.{26,31,37,43},.{24,30,35,41},.{23,28,33,39},
    .{22,27,32,37},.{21,26,30,35},.{20,24,29,33},.{19,23,27,31},
    .{18,22,26,30},.{17,21,25,28},.{16,20,23,27},.{15,19,22,25},
    .{14,18,21,24},.{14,17,20,23},.{13,16,19,22},.{12,15,18,21},
    .{12,14,17,20},.{11,14,16,19},.{11,13,15,18},.{10,12,15,17},
    .{10,12,14,16},.{9,11,13,15},.{9,11,12,14},.{8,10,12,14},
    .{8,9,11,13},.{7,9,11,12},.{7,9,10,12},.{7,8,10,11},
    .{6,8,9,11},.{6,7,9,10},.{6,7,8,9},.{2,2,2,2},
};
const cabac_trans_lps = [64]u8{0,0,1,2,2,4,4,5,6,7,8,9,9,11,11,12,13,13,15,15,16,16,18,18,19,19,21,21,22,22,23,24,24,25,26,26,27,27,28,29,29,30,30,30,31,32,32,33,33,33,34,34,35,35,35,36,36,36,37,37,37,38,38,63};
const cabac_trans_mps = [64]u8{1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,62,63};
const cabac_init_a = [11][2]i16{.{20,-15},.{2,54},.{3,74},.{20,-15},.{2,54},.{3,74},.{-28,127},.{-23,104},.{-6,53},.{-1,54},.{7,51}};
const cabac_init_b = [3][49][2]i16{
    .{.{23,33},.{23,2},.{21,0},.{1,9},.{0,49},.{-37,118},.{5,57},.{-13,78},.{-11,65},.{1,62},.{12,49},.{-4,73},.{17,50},.{18,64},.{9,43},.{29,0},.{26,67},.{16,90},.{9,104},.{-46,127},.{-20,104},.{1,67},.{-13,78},.{-11,65},.{1,62},.{-6,86},.{-17,95},.{-6,61},.{9,45},.{-3,69},.{-6,81},.{-11,96},.{6,55},.{7,67},.{-5,86},.{2,88},.{0,58},.{-3,76},.{-10,94},.{5,54},.{4,69},.{-3,81},.{0,88},.{-7,67},.{-5,74},.{-4,74},.{-5,80},.{-7,72},.{1,58}},
    .{.{22,25},.{34,0},.{16,0},.{-2,9},.{4,41},.{-29,118},.{2,65},.{-6,71},.{-13,79},.{5,52},.{9,50},.{-3,70},.{10,54},.{26,34},.{19,22},.{40,0},.{57,2},.{41,36},.{26,69},.{-45,127},.{-15,101},.{-4,76},.{-6,71},.{-13,79},.{5,52},.{6,69},.{-13,90},.{0,52},.{8,43},.{-2,69},.{-5,82},.{-10,96},.{2,59},.{2,75},.{-3,87},.{-3,100},.{1,56},.{-3,74},.{-6,85},.{0,59},.{-3,81},.{-7,86},.{-5,95},.{-1,66},.{-1,77},.{1,70},.{-2,86},.{-5,72},.{0,61}},
    .{.{29,16},.{25,0},.{14,0},.{-10,51},.{-3,62},.{-27,99},.{26,16},.{-4,85},.{-24,102},.{5,57},.{6,57},.{-17,73},.{14,57},.{20,40},.{20,10},.{29,0},.{54,0},.{37,42},.{12,97},.{-32,127},.{-22,117},.{-2,74},.{-4,85},.{-24,102},.{5,57},.{-6,93},.{-14,88},.{-6,44},.{4,55},.{-11,89},.{-15,103},.{-21,116},.{19,57},.{20,58},.{4,84},.{6,96},.{1,63},.{-5,85},.{-13,106},.{5,63},.{6, 75},.{-3, 90},.{-1,101},.{3,55},.{-4,79},.{-2,75},.{-12,97},.{-7,50},.{1,60}},
};
const cabac_init_c = [10][2]i16{.{0,41},.{0,63},.{0,63},.{0,63},.{-9,83},.{4,86},.{0,97},.{-7,72},.{13,41},.{3,62}};
const cabac_init_e = [4][3][2]i16{
    .{.{31,21},.{31,31},.{25,50}},
    .{.{12,40},.{11,51},.{14,59}},
    .{.{25,32},.{21,49},.{21,54}},
    .{.{21,33},.{19,50},.{17,61}},
};
const cabac_init_d = [4][206][2]i16{
.{.{0,11},.{1,55},.{0,69},.{-17,127},.{-13,102},.{0,82},.{-7,74},.{-21,107},.{-27,127},.{-31,127},.{-24,127},.{-18,95},.{-27,127},.{-21,114},.{-30,127},.{-17,123},.{-12,115},.{-16,122},.{-11,115},.{-12,63},.{-2,68},.{-15,84},.{-13,104},.{-3,70},.{-8,93},.{-10,90},.{-30,127},.{-1,74},.{-6,97},.{-7,91},.{-20,127},.{-4,56},.{-5,82},.{-7,76},.{-22,125},.{-7,93},.{-11,87},.{-3,77},.{-5,71},.{-4,63},.{-4,68},.{-12,84},.{-7,62},.{-7,65},.{8,61},.{5,56},.{-2,66},.{1,64},.{0,61},.{-2,78},.{1,50},.{7,52},.{10,35},.{0,44},.{11,38},.{1,45},.{0,46},.{5,44},.{31,17},.{1,51},.{7,50},.{28,19},.{16,33},.{14,62},.{-13,108},.{-15,100},.{-13,101},.{-13,91},.{-12,94},.{-10,88},.{-16,84},.{-10,86},.{-7,83},.{-13,87},.{-19,94},.{1,70},.{0,72},.{-5,74},.{18,59},.{-8,102},.{-15,100},.{0,95},.{-4,75},.{2,72},.{-11,75},.{-3,71},.{15,46},.{-13,69},.{0,62},.{0,65},.{21,37},.{-15,72},.{9,57},.{16,54},.{0,62},.{12,72},.{24,0},.{15,9},.{8,25},.{13,18},.{15,9},.{13,19},.{10,37},.{12,18},.{6,29},.{20,33},.{15,30},.{4,45},.{1,58},.{0,62},.{7,61},.{12,38},.{11,45},.{15, 39},.{11,42},.{13,44},.{16,45},.{12,41},.{10,49},.{30,34},.{18,42},.{10,55},.{17,51},.{17,46},.{0,89},.{26,-19},.{22,-17},.{26,-17},.{30,-25},.{28,-20},.{33,-23},.{37,-27},.{33,-23},.{40,-28},.{38,-17},.{33,-11},.{40,-15},.{41,-6},.{38,1},.{41,17},.{30,-6},.{27,3},.{26,22},.{37,-16},.{35,-4},.{38,-8},.{38,-3},.{37,3},.{38,5},.{42,0},.{35,16},.{39,22},.{14,48},.{27,37},.{21,60},.{12,68},.{2,97},.{-3,71},.{-6,42},.{-5,50},.{-3,54},.{-2,62},.{0,58},.{1,63},.{-2,72},.{-1,74},.{-9,91},.{-5,67},.{-5,27},.{-3,39},.{-2,44},.{0,46},.{-16,64},.{-8,68},.{-10,78},.{-6,77},.{-10,86},.{-12,92},.{-15,55},.{-10,60},.{-6,62},.{-4,65},.{-12,73},.{-8,76},.{-7,80},.{-9,88},.{-17,110},.{-11,97},.{-20,84},.{-11,79},.{-6,73},.{-4,74},.{-13,86},.{-13,96},.{-11,97},.{-19,117},.{-8,78},.{-5,33},.{-4,48},.{-2,53},.{-3,62},.{-13,71},.{-10,79},.{-12,86},.{-13,90},.{-14,97}},
.{.{0,45},.{-4,78},.{-3,96},.{-27,126},.{-28,98},.{-25,101},.{-23,67},.{-28,82},.{-20,94},.{-16,83},.{-22,110},.{-21,91},.{-18,102},.{-13,93},.{-29,127},.{-7,92},.{-5,89},.{-7,96},.{-13,108},.{-3,46},.{-1,65},.{-1,57},.{-9,93},.{-3,74},.{-9,92},.{-8, 87},.{-23,126},.{5,54},.{6,60},.{6,59},.{6,69},.{-1,48},.{0,68},.{-4,69},.{-8,88},.{-2,85},.{-6,78},.{-1,75},.{-7,77},.{2,54},.{5,50},.{-3,68},.{1,50},.{6,42},.{-4,81},.{1,63},.{-4,70},.{0,67},.{2,57},.{-2,76},.{11,35},.{4,64},.{1,61},.{11,35},.{18,25},.{12,24},.{13,29},.{13,36},.{-10,93},.{-7,73},.{-2,73},.{13,46},.{9,49},.{-7,100},.{9,53},.{2,53},.{5,53},.{-2,61},.{0,56},.{0,56},.{-13,63},.{-5,60},.{-1, 62},.{4,57},.{-6,69},.{4,57},.{14,39},.{4,51},.{13,68},.{3,64},.{1,61},.{9,63},.{7,50},.{16,39},.{5,44},.{4,52},.{11,48},.{-5,60},.{-1,59},.{0,59},.{22,33},.{5,44},.{14,43},.{-1,78},.{0,60},.{9,69},.{11,28},.{2,40},.{3,44},.{0,49},.{0,46},.{2,44},.{2,51},.{0,47},.{4,39},.{2,62},.{6,46},.{0,54},.{3,54},.{2,58},.{4,63},.{6,51},.{6,57},.{7,53},.{6,52},.{6,55},.{11,45},.{14,36},.{8, 53},.{-1,82},.{7,55},.{-3,78},.{15,46},.{22,31},.{-1,84},.{25,7},.{30,-7},.{28,3},.{28,4},.{32,0},.{34,-1},.{30,6},.{30,6},.{32,9},.{31,19},.{26,27},.{26,30},.{37,20},.{28,34},.{17,70},.{1,67},.{5,59},.{9, 67},.{16,30},.{18,32},.{18,35},.{22,29},.{24,31},.{23,38},.{18,43},.{20,41},.{11,63},.{9,59},.{9,64},.{-1,94},.{-2,89},.{-9,108},.{-6,76},.{-2,44},.{0,45},.{0,52},.{-3,64},.{-2,59},.{-4,70},.{-4,75},.{-8,82},.{-17,102},.{-9,77},.{3,24},.{0,42},.{0,48},.{0,55},.{-6,59},.{-7,71},.{-12,83},.{-11,87},.{-30,119},.{1,58},.{-3,29},.{-1,36},.{1,38},.{2,43},.{-6,55},.{0, 58},.{0,64},.{-3,74},.{-10,90},.{0,70},.{-4,29},.{5,31},.{7,42},.{1,59},.{-2,58},.{-3, 72},.{-3, 81},.{-11,97},.{0,58},.{8,5},.{10,14},.{14,18},.{13,27},.{2,40},.{0,58},.{-3,70},.{-6, 79},.{-8,85}},
.{.{13,15},.{7,51},.{2,80},.{-39,127},.{-18,91},.{-17,96},.{-26,81},.{-35,98},.{-24,102},.{-23,97},.{-27,119},.{-24,99},.{-21,110},.{-18,102},.{-36,127},.{0,80},.{-5,89},.{-7,94},.{-4,92},.{0,39},.{0,65},.{-15,84},.{-35,127},.{-2,73},.{-12,104},.{-9,91},.{-31,127},.{3,55},.{7,56},.{7,55},.{8,61},.{-3, 53},.{0,68},.{-7,74},.{-9,88},.{-13,103},.{-13,91},.{-9,89},.{-14,92},.{-8,76},.{-12,87},.{-23,110},.{-24,105},.{-10,78},.{-20,112},.{-17,99},.{-78,127},.{-70,127},.{-50,127},.{-46,127},.{-4,66},.{-5,78},.{-4, 71},.{-8,72},.{2,59},.{-1, 55},.{-7,70},.{-6,75},.{-8,89},.{-34, 119},.{-3,75},.{32,20},.{30,22},.{-44,127},.{0,54},.{-5, 61},.{0, 58},.{-1,60},.{-3,61},.{-8,67},.{-25,84},.{-14,74},.{-5,65},.{5,52},.{2,57},.{0,61},.{-9,69},.{-11, 70},.{18,55},.{-4, 71},.{0,58},.{7,61},.{9,41},.{18,25},.{9,32},.{5,43},.{9,47},.{0,44},.{0,51},.{2,46},.{19,38},.{-4, 66},.{15,38},.{12,42},.{9,34},.{0,89},.{4,45},.{10,28},.{10,31},.{33,-11},.{52,-43},.{18,15},.{28,0},.{35,-22},.{38,-25},.{34,0},.{39,-18},.{32,-12},.{102,-94},.{0,0},.{56,-15},.{33,-4},.{29,10},.{37,-5},.{51,-29},.{39,-9},.{52,-34},.{69,-58},.{67,-63},.{44,-5},.{32,7},.{55,-29},.{32,1},.{0,0},.{27,36},.{33,-25},.{34,-30},.{36,-28},.{38,-28},.{38,-27},.{34,-18},.{35,-16},.{34,-14},.{32,-8},.{37, -6},.{35, 0},.{30, 10},.{28,18},.{26,25},.{29,41},.{0,75},.{2,72},.{8, 77},.{14, 35},.{18, 31},.{17, 35},.{21, 30},.{17,45},.{20,42},.{18,45},.{27,26},.{16,54},.{7,66},.{16,56},.{11,73},.{10,67},.{-10,116},.{-23,112},.{-15,71},.{-7,61},.{0,53},.{-5,66},.{-11,77},.{-9,80},.{-9,84},.{-10,87},.{-34,127},.{-21,101},.{-3,39},.{-5,53},.{-7,61},.{-11,75},.{-15,77},.{-17,91},.{-25,107},.{-25,111},.{-28,122},.{-11,76},.{-10,44},.{-10,52},.{-10, 57},.{-9, 58},.{-16,72},.{-7,69},.{-4,69},.{-5,74},.{-9,86},.{2,66},.{-9,34},.{1,32},.{11,31},.{5, 52},.{-2,55},.{-2,67},.{0,73},.{-8,89},.{3,52},.{7,4},.{10,8},.{17,8},.{16,19},.{3,37},.{-1,61},.{-5, 73},.{-1, 70},.{-4,78}},
.{.{7,34},.{-9,88},.{-20,127},.{-36,127},.{-17,91},.{-14,95},.{-25,84},.{-25,86},.{-12,89},.{-17,91},.{-31,127},.{-14,76},.{-18,103},.{-13,90},.{-37,127},.{11,80},.{5,76},.{2,84},.{5,78},.{-6,55},.{4,61},.{-14,83},.{-37,127},.{-5,79},.{-11,104},.{-11, 91},.{-30,127},.{0,65},.{-2,79},.{0,72},.{-4,92},.{-6,56},.{3,68},.{-8,71},.{-13,98},.{-4,86},.{-12,88},.{-5,82},.{-3,72},.{-4,67},.{-8,72},.{-16,89},.{-9,69},.{-1,59},.{5,66},.{4, 57},.{-4,71},.{-2,71},.{2,58},.{-1,74},.{-4,44},.{-1,69},.{0,62},.{-7,51},.{-4,47},.{-6,42},.{-3,41},.{-6,53},.{8,76},.{-9,78},.{-11,83},.{9,52},.{0,67},.{-5,90},.{1, 67},.{-15, 72},.{-5,75},.{-8,80},.{-21,83},.{-21,64},.{-13,31},.{-25,64},.{-29,94},.{9,75},.{17,63},.{-8,74},.{-5,35},.{-2,27},.{13,91},.{3,65},.{-7,69},.{8,77},.{-10,66},.{3,62},.{-3,68},.{-20,81},.{0,30},.{1,7},.{-3,23},.{-21,74},.{16,66},.{-23,124},.{17,37},.{44,-18},.{50,-34},.{-22,127},.{4,39},.{0,42},.{7,34},.{11,29},.{8,31},.{6, 37},.{7,42},.{3,40},.{8,33},.{13,43},.{13,36},.{4, 47},.{3,55},.{2,58},.{6,60},.{8, 44},.{11, 44},.{14, 42},.{7,48},.{4, 56},.{4,52},.{13,37},.{9, 49},.{19,58},.{10, 48},.{12, 45},.{0,69},.{20,33},.{8,63},.{35,-18},.{33,-25},.{28,-3},.{24,10},.{27,0},.{34,-14},.{52,-44},.{39, -24},.{19,17},.{31,25},.{36, 29},.{24, 33},.{34,15},.{30,20},.{22,73},.{20,34},.{19, 31},.{27, 44},.{19, 16},.{15, 36},.{15, 36},.{21,28},.{25,21},.{30,20},.{31,12},.{27,16},.{24,42},.{0,93},.{14,56},.{15,57},.{26,38},.{-24,127},.{-24,115},.{-22,82},.{-9,62},.{0,53},.{0,59},.{-14,85},.{-13,89},.{-13,94},.{-11,92},.{-29,127},.{-21,100},.{-14,57},.{-12,67},.{-11,71},.{-10,77},.{-21,85},.{-16,88},.{-23,104},.{-15,98},.{-37,127},.{-10,82},.{-8,48},.{-8,61},.{-8,66},.{-7,70},.{-14,75},.{-10,79},.{-9, 83},.{-12,92},.{-18,108},.{-4,79},.{-22,69},.{-16,75},.{-2,58},.{1, 58},.{-13,78},.{-9,83},.{-4,81},.{-13,99},.{-13, 81},.{-6,38},.{-13,62},.{-6,58},.{-2,59},.{-16, 73},.{-10, 76},.{-13, 86},.{-9, 83},.{-10,87}}
};
const cabac_init_f = [4][34][2]i16{
    .{.{-17,120},.{-20,112},.{-18,114},.{-11,85},.{-15,92},.{-14,89},.{-26,71},.{-15,81},.{-14,80},.{0,68},.{-14,70},.{-24,56},.{-23,68},.{-24,50},.{-11,74},.{23,-13},.{26,-13},.{40,-15},.{49,-14},.{44,3},.{45,6},.{44,34},.{33,54},.{19,82},.{-3,75},.{-1,23},.{1,34},.{1,43},.{0,54},.{-2,55},.{0,61},.{1,64},.{0,68},.{-9,92}},
    .{.{-4,79},.{-7,71},.{-5,69},.{-9,70},.{-8,66},.{-10,68},.{-19,73},.{-12,69},.{-16,70},.{-15,67},.{-20,62},.{-19,70},.{-16,66},.{-22,65},.{-20,63},.{9,-2},.{26,-9},.{33,-9},.{39,-7},.{41,-2},.{45,3},.{49,9},.{45,27},.{36,59},.{-6,66},.{-7,35},.{-7,42},.{-8,45},.{-5,48},.{-12,56},.{-6,60},.{-5,62},.{-8,66},.{-8,76}},
    .{.{-5,85},.{-6,81},.{-10,77},.{-7,81},.{-17,80},.{-18,73},.{-4,74},.{-10,83},.{-9,71},.{-9,67},.{-1,61},.{-8,66},.{-14,66},.{0,59},.{2,59},.{17,-10},.{32,-13},.{42,-9},.{49,-5},.{53,0},.{64,3},.{68,10},.{66,27},.{47,57},.{-5,71},.{0,24},.{-1,36},.{-2,42},.{-2,52},.{-9,57},.{-6,63},.{-4,65},.{-4,67},.{-7,82}},
    .{.{-3,78},.{-8,74},.{-9,72},.{-10,72},.{-18,75},.{-12,71},.{-11,63},.{-5,70},.{-17,75},.{-14,72},.{-16,67},.{-8,53},.{-14,59},.{-9,52},.{-11,68},.{9,-2},.{30,-10},.{31,-4},.{33,-1},.{33,7},.{31,12},.{37,23},.{31,38},.{20,64},.{-9,71},.{-7,37},.{-8,44},.{-11,49},.{-10,56},.{-12,59},.{-8,63},.{-9,67},.{-6,68},.{-10,79}},
};
const cabac_init_g = [4][122][2]i16{
    .{.{-6,93},.{-6,84},.{-8,79},.{0,66},.{-1,71},.{0,62},.{-2,60},.{-2,59},.{-5,75},.{-3,62},.{-4,58},.{-9,66},.{-1,79},.{0,71},.{3,68},.{10,44},.{-7,62},.{15,36},.{14,40},.{16,27},.{12,29},.{1,44},.{20,36},.{18,32},.{5,42},.{1,48},.{10,62},.{17,46},.{9,64},.{-12,104},.{-11,97},.{-16,96},.{-7,88},.{-8,85},.{-7,85},.{-9,85},.{-13,88},.{4,66},.{-3,77},.{-3,76},.{-6,76},.{10,58},.{-1,76},.{-1,83},.{-7,99},.{-14,95},.{2,95},.{0,76},.{-5,74},.{0,70},.{-11,75},.{1,68},.{0,65},.{-14,73},.{3,62},.{4,62},.{-1,68},.{-13,75},.{11,55},.{5,64},.{12,70},.{15,6},.{6,19},.{7,16},.{12,14},.{18,13},.{13,11},.{13,15},.{15,16},.{12,23},.{13,23},.{15,20},.{14,26},.{14,44},.{17,40},.{17,47},.{24,17},.{21,21},.{25,22},.{31,27},.{22,29},.{19,35},.{14,50},.{10,57},.{7,63},.{-2,77},.{-4,82},.{-3,94},.{9,69},.{-12,109},.{36,-35},.{36,-34},.{32,-26},.{37,-30},.{44,-32},.{34,-18},.{34,-15},.{40,-15},.{33,-7},.{35,-5},.{33,0},.{38,2},.{33,13},.{23,35},.{13,58},.{29,-3},.{26,0},.{22,30},.{31,-7},.{35,-15},.{34,-3},.{34,3},.{36,-1},.{34,5},.{32,11},.{35,5},.{34,12},.{39,11},.{30,29},.{34,26},.{29,39},.{19,66}},
    .{.{-13,106},.{-16,106},.{-10,87},.{-21,114},.{-18,110},.{-14,98},.{-22,110},.{-21,106},.{-18,103},.{-21,107},.{-23,108},.{-26,112},.{-10,96},.{-12,95},.{-5,91},.{-9,93},.{-22,94},.{-5,86},.{9,67},.{-4,80},.{-10,85},.{-1,70},.{7,60},.{9,58},.{5,61},.{12,50},.{15,50},.{18,49},.{17,54},.{10,41},.{7,46},.{-1,51},.{7,49},.{8,52},.{9,41},.{6,47},.{2,55},.{13,41},.{10,44},.{6,50},.{5,53},.{13,49},.{4,63},.{6,64},.{-2,69},.{-2,59},.{6,70},.{10,44},.{9,31},.{12,43},.{3,53},.{14,34},.{10,38},.{-3,52},.{13,40},.{17,32},.{7,44},.{7,38},.{13,50},.{10,57},.{26,43},.{14,11},.{11,14},.{9,11},.{18,11},.{21,9},.{23,-2},.{32,-15},.{32,-15},.{34,-21},.{39,-23},.{42,-33},.{41,-31},.{46,-28},.{38,-12},.{21,29},.{45,-24},.{53,-45},.{48,-26},.{65,-43},.{43,-19},.{39,-10},.{30,9},.{18,26},.{20,27},.{0,57},.{-14,82},.{-5,75},.{-19,97},.{-35,125},.{27,0},.{28,0},.{31,-4},.{27,6},.{34,8},.{30,10},.{24,22},.{33,19},.{22,32},.{26,31},.{21,41},.{26,44},.{23,47},.{16,65},.{14,71},.{8,60},.{6,63},.{17,65},.{21,24},.{23,20},.{26,23},.{27,32},.{28,23},.{28,24},.{23,40},.{24,32},.{28,29},.{23,42},.{19,57},.{22,53},.{22,61},.{11,86}},
    .{.{-21,126},.{-23,124},.{-20,110},.{-26,126},.{-25,124},.{-17,105},.{-27,121},.{-27,117},.{-17,102},.{-26,117},.{-27,116},.{-33,122},.{-10,95},.{-14,100},.{-8,95},.{-17,111},.{-28,114},.{-6,89},.{-2,80},.{-4,82},.{-9,85},.{-8,81},.{-1,72},.{5,64},.{1,67},.{9,56},.{0,69},.{1,69},.{7,69},.{-7,69},.{-6,67},.{-16,77},.{-2,64},.{2,61},.{-6,67},.{-3,64},.{2,57},.{-3,65},.{-3,66},.{0,62},.{9,51},.{-1,66},.{-2,71},.{-2,75},.{-1,70},.{-9,72},.{14,60},.{16,37},.{0,47},.{18,35},.{11,37},.{12,41},.{10,41},.{2,48},.{12,41},.{13,41},.{0,59},.{3,50},.{19,40},.{3,66},.{18,50},.{19,-6},.{18,-6},.{14,0},.{26,-12},.{31,-16},.{33,-25},.{33,-22},.{37,-28},.{39,-30},.{42,-30},.{47,-42},.{45,-36},.{49,-34},.{41,-17},.{32,9},.{69,-71},.{63,-63},.{66,-64},.{77,-74},.{54,-39},.{52,-35},.{41,-10},.{36,0},.{40,-1},.{30,14},.{28,26},.{23,37},.{12,55},.{11,65},.{37,-33},.{39,-36},.{40,-37},.{38,-30},.{46,-33},.{42,-30},.{40,-24},.{49,-29},.{38,-12},.{40,-10},.{38,-3},.{46,-5},.{31,20},.{29,30},.{25,44},.{12,48},.{11,49},.{26,45},.{22,22},.{23,22},.{27,21},.{33,20},.{26,28},.{30,24},.{27,34},.{18,42},.{25,39},.{18,50},.{12,70},.{21,54},.{14,71},.{11,83}},
    .{.{-22,127},.{-25,127},.{-25,120},.{-27,127},.{-19,114},.{-23,117},.{-25,118},.{-26,117},.{-24,113},.{-28,118},.{-31,120},.{-37,124},.{-10,94},.{-15,102},.{-10,99},.{-13,106},.{-50,127},.{-5,92},.{17,57},.{-5,86},.{-13,94},.{-12,91},.{-2,77},.{0,71},.{-1,73},.{4,64},.{-7,81},.{5,64},.{15,57},.{1,67},.{0,68},.{-10,67},.{1,68},.{0,77},.{2,64},.{0,68},.{-5,78},.{7,55},.{5,59},.{2,65},.{14,54},.{15,44},.{5,60},.{2,70},.{-2,76},.{-18,86},.{12,70},.{5,64},.{-12,70},.{11,55},.{5,56},.{0,69},.{2,65},.{-6,74},.{5,54},.{7,54},.{-6,76},.{-11,82},.{-2,77},.{-2,77},.{25,42},.{17,-13},.{16,-9},.{17,-12},.{27,-21},.{37,-30},.{41,-40},.{42,-41},.{48,-47},.{39,-32},.{46,-40},.{52,-51},.{46,-41},.{52,-39},.{43,-19},.{32,11},.{61,-55},.{56,-46},.{62,-50},.{81,-67},.{45,-20},.{35,-2},.{28,15},.{34,1},.{39,1},.{30,17},.{20,38},.{18,45},.{15,54},.{0,79},.{36,-16},.{37,-14},.{37,-17},.{32,1},.{34,15},.{29,15},.{24,25},.{34,22},.{31,16},.{35,18},.{31,28},.{33,41},.{36,28},.{27,47},.{21,62},.{18,31},.{19,26},.{36,24},.{24,23},.{27,16},.{24,30},.{31,29},.{22,41},.{22,42},.{16,60},.{15,52},.{14,60},.{3,78},.{-16,123},.{21,53},.{22,56},.{25,61}},
};
const cabac_init_h = [4][24][2]i16{
    .{.{-14,106},.{-13,97},.{-15,90},.{-12,90},.{-18,88},.{-10,73},.{-9,79},.{-14,86},.{-10,73},.{-10,70},.{-10,69},.{-5,66},.{-9,64},.{-5,58},.{2,59},.{21,-10},.{24,-11},.{28,-8},.{28,-1},.{29,3},.{29,9},.{35,20},.{29,36},.{14,67}},
    .{.{-5,85},.{-6,81},.{-10,77},.{-7,81},.{-17,80},.{-18,73},.{-4,74},.{-10,83},.{-9,71},.{-9,67},.{-1,61},.{-8,66},.{-14,66},.{0,59},.{2,59},.{21,-13},.{33,-14},.{39,-7},.{46,-2},.{51,2},.{60,6},.{61,17},.{55,34},.{42,62}},
    .{.{-3,81},.{-3,76},.{-7,72},.{-6,78},.{-12,72},.{-14,68},.{-3,70},.{-6,76},.{-5,66},.{-5,62},.{0,57},.{-4,61},.{-9,60},.{1,54},.{2,58},.{17,-10},.{32,-13},.{42,-9},.{49,-5},.{53,0},.{64,3},.{68,10},.{66,27},.{47,57}},
    .{.{-3,78},.{-8,74},.{-9,72},.{-10,72},.{-18,75},.{-12,71},.{-11,63},.{-5,70},.{-17,75},.{-14,72},.{-16,67},.{-8,53},.{-14,59},.{-9,52},.{-11,68},.{9,-2},.{30,-10},.{31,-4},.{33,-1},.{33,7},.{31,12},.{37,23},.{31,38},.{20,64}},
};
fn cabacInitPair(ctx: usize, set: usize) [2]i16 {
    if (ctx <= 10) return cabac_init_a[ctx];
    if (ctx >= 11 and ctx <= 59) return cabac_init_b[if (set == 0) 0 else set - 1][ctx - 11];
    if (ctx >= 60 and ctx <= 69) return cabac_init_c[ctx - 60];
    if (ctx >= 70 and ctx <= 275) return cabac_init_d[set][ctx - 70];
    if (ctx >= 277 and ctx <= 398) return cabac_init_g[set][ctx - 277];
    if (ctx >= 399 and ctx <= 401) return cabac_init_e[set][ctx - 399];
    if (ctx >= 402 and ctx <= 435) return cabac_init_f[set][ctx - 402];
    if (ctx >= 436 and ctx <= 459) return cabac_init_h[set][ctx - 436];
    return .{ 0, 63 };
}
const Cabac = struct {
    data: [*]const u8,
    len: usize,
    pos: usize,
    range: u32 = 510,
    offset: u32 = 0,
    state: [460]u8 = @splat(0),
    mps: [460]u8 = @splat(0),
    set: usize = 0,
    qp: i32 = 0,
    ok: bool = true,
    fn bitAt(self: *Cabac) u32 {
        if (self.pos / 8 >= self.len) {
            self.ok = false;
            return 1;
        }
        const b = (self.data[self.pos / 8] >> @intCast(7 - (self.pos % 8))) & 1;
        self.pos += 1;
        return b;
    }
    fn initContexts(self: *Cabac) void {
        for (0..460) |ctx| {
            const pair = cabacInitPair(ctx, self.set);
            const qpc = if (self.qp < 0) 0 else if (self.qp > 51) 51 else self.qp;
            var pre: i32 = ((@as(i32, pair[0]) * qpc) >> 4) + pair[1];
            if (pre < 1) pre = 1;
            if (pre > 126) pre = 126;
            if (pre <= 63) {
                self.state[ctx] = @intCast(63 - pre);
                self.mps[ctx] = 0;
            } else {
                self.state[ctx] = @intCast(pre - 64);
                self.mps[ctx] = 1;
            }
        }
        self.state[276] = 63;
        self.mps[276] = 0;
    }
    fn start(self: *Cabac) void {
        self.pos = (self.pos + 7) / 8 * 8;
        self.range = 510;
        self.offset = 0;
        for (0..9) |_| self.offset = (self.offset << 1) | self.bitAt();
        self.initContexts();
    }
    fn renorm(self: *Cabac) void {
        while (self.range < 256) {
            self.range <<= 1;
            self.offset = (self.offset << 1) | self.bitAt();
        }
    }
    fn bin(self: *Cabac, ctx: usize) u32 {
        if (ctx == 276) return self.terminate();
        if (ctx >= 460) {
            self.ok = false;
            return 0;
        }
        const st = self.state[ctx];
        const q = (self.range >> 6) & 3;
        const lps_range: u32 = cabac_range_lps[st][q];
        self.range -= lps_range;
        var result: u32 = undefined;
        if (self.offset >= self.range) {
            result = 1 - self.mps[ctx];
            self.offset -= self.range;
            self.range = lps_range;
            if (st == 0) self.mps[ctx] = 1 - self.mps[ctx];
            self.state[ctx] = cabac_trans_lps[st];
        } else {
            result = self.mps[ctx];
            self.state[ctx] = cabac_trans_mps[st];
        }
        self.renorm();
        return result;
    }
    fn bypass(self: *Cabac) u32 {
        self.offset = (self.offset << 1) | self.bitAt();
        if (self.offset >= self.range) {
            self.offset -= self.range;
            return 1;
        }
        return 0;
    }
    fn terminate(self: *Cabac) u32 {
        self.range -= 2;
        if (self.offset >= self.range) return 1;
        self.renorm();
        return 0;
    }
};
const CabacMbInfo = struct {
    kind: u8 = 0,
    intra_type: i32 = -1,
    cbp_luma: u32 = 0,
    cbp_chroma: u32 = 0,
    chroma_mode: i32 = 0,
    qp_delta: i32 = 0,
    has_residual: bool = false,
    transform8: bool = false,
};
const CabacCtx = struct {
    cab: *Cabac,
    dec: *H264Dec,
    ictx: *H264InterCtx,
    info: [*]CabacMbInfo,
    cbf_luma: [*]i8,
    cbf_chroma_ac: [*]i8,
    cbf_dc: [*]i8,
    cbf_chroma_dc: [*]i8,
    slice_type: i32,
    prev_qp_delta_ctx: u32 = 0,
    fn mbInfo(self: *CabacCtx, mb_x: usize, mb_y: usize) ?*CabacMbInfo {
        if (mb_x >= self.dec.mb_w or mb_y >= self.dec.mb_h) return null;
        return &self.info[mb_y * self.dec.mb_w + mb_x];
    }
    fn leftInfo(self: *CabacCtx, mb_x: usize, mb_y: usize) ?*CabacMbInfo {
        if (mb_x == 0) return null;
        return self.mbInfo(mb_x - 1, mb_y);
    }
    fn topInfo(self: *CabacCtx, mb_x: usize, mb_y: usize) ?*CabacMbInfo {
        if (mb_y == 0) return null;
        return self.mbInfo(mb_x, mb_y - 1);
    }
};
fn cabacSkipFlag(cc: *CabacCtx, mb_x: usize, mb_y: usize) bool {
    var inc: usize = 0;
    if (cc.leftInfo(mb_x, mb_y)) |n| {
        if (n.kind != 1) inc += 1;
    }
    if (cc.topInfo(mb_x, mb_y)) |n| {
        if (n.kind != 1) inc += 1;
    }
    const base: usize = if (cc.slice_type == 1) 24 else 11;
    return cc.cab.bin(base + inc) == 1;
}
fn cabacMbTypeNeighborInc(cc: *CabacCtx, mb_x: usize, mb_y: usize) usize {
    var inc: usize = 0;
    const neigh = [2]?*CabacMbInfo{ cc.leftInfo(mb_x, mb_y), cc.topInfo(mb_x, mb_y) };
    for (neigh) |maybe| {
        if (maybe) |n| {
            if (cc.slice_type == 2) {
                if (!(n.kind == 2 and n.intra_type == 0)) inc += 1;
            } else if (cc.slice_type == 1) {
                if (!(n.kind == 1 or n.kind == 3)) inc += 1;
            } else {
                inc += 1;
            }
        }
    }
    return inc;
}
const BinStr = struct { value: u32, bins: []const u8 };
fn cabacMatch(cc: *CabacCtx, table: []const BinStr, ctxs: []const usize, term_bin: ?usize) ?u32 {
    var alive: [64]bool = @splat(true);
    var bin_idx: usize = 0;
    while (true) {
        var count: usize = 0;
        var found: u32 = 0;
        var need_more = false;
        for (table, 0..) |entry, i| {
            if (!alive[i]) continue;
            count += 1;
            found = entry.value;
            if (bin_idx < entry.bins.len) need_more = true;
        }
        if (count == 0) return null;
        if (count == 1 and !need_more) return found;
        if (bin_idx >= 16) return null;
        var b: u32 = undefined;
        if (term_bin != null and bin_idx == term_bin.?) {
            b = cc.cab.terminate();
        } else {
            const ctx = ctxs[@min(bin_idx, ctxs.len - 1)];
            b = cc.cab.bin(ctx);
        }
        for (table, 0..) |entry, i| {
            if (!alive[i]) continue;
            if (bin_idx >= entry.bins.len or entry.bins[bin_idx] - '0' != b) alive[i] = false;
        }
        bin_idx += 1;
    }
}
const cabac_i_types = [_]BinStr{
    .{ .value = 0, .bins = "0" },
    .{ .value = 1, .bins = "100000" }, .{ .value = 2, .bins = "100001" }, .{ .value = 3, .bins = "100010" }, .{ .value = 4, .bins = "100011" },
    .{ .value = 5, .bins = "1001000" }, .{ .value = 6, .bins = "1001001" }, .{ .value = 7, .bins = "1001010" }, .{ .value = 8, .bins = "1001011" },
    .{ .value = 9, .bins = "1001100" }, .{ .value = 10, .bins = "1001101" }, .{ .value = 11, .bins = "1001110" }, .{ .value = 12, .bins = "1001111" },
    .{ .value = 13, .bins = "101000" }, .{ .value = 14, .bins = "101001" }, .{ .value = 15, .bins = "101010" }, .{ .value = 16, .bins = "101011" },
    .{ .value = 17, .bins = "1011000" }, .{ .value = 18, .bins = "1011001" }, .{ .value = 19, .bins = "1011010" }, .{ .value = 20, .bins = "1011011" },
    .{ .value = 21, .bins = "1011100" }, .{ .value = 22, .bins = "1011101" }, .{ .value = 23, .bins = "1011110" }, .{ .value = 24, .bins = "1011111" },
    .{ .value = 25, .bins = "11" },
};
fn cabacIntraType(cc: *CabacCtx, _: usize, _: usize, offset: usize, first_inc: usize) ?u32 {
    if (offset == 3) {
        const ctxs = [7]usize{ 3 + first_inc, 276, 6, 7, 8, 9, 10 };
        return cabacMatchDyn(cc, &cabac_i_types, &ctxs, 1, true);
    }
    const ctxs = [7]usize{ offset, 276, offset + 1, offset + 2, offset + 2, offset + 3, offset + 3 };
    return cabacMatchDyn(cc, &cabac_i_types, &ctxs, 1, false);
}
fn cabacMatchDyn(cc: *CabacCtx, table: []const BinStr, ctxs: []const usize, term_bin: ?usize, i_slice_ctx: bool) ?u32 {
    var alive: [64]bool = @splat(true);
    var bins_read: [16]u32 = @splat(0);
    var bin_idx: usize = 0;
    while (true) {
        var count: usize = 0;
        var found: u32 = 0;
        var need_more = false;
        for (table, 0..) |entry, i| {
            if (!alive[i]) continue;
            count += 1;
            found = entry.value;
            if (bin_idx < entry.bins.len) need_more = true;
        }
        if (count == 0) return null;
        if (count == 1 and !need_more) return found;
        if (bin_idx >= 16) return null;
        var ctx = ctxs[@min(bin_idx, ctxs.len - 1)];
        if (i_slice_ctx) {
            if (bin_idx == 4) ctx = if (bins_read[3] != 0) 8 else 9;
            if (bin_idx == 5) ctx = if (bins_read[3] != 0) 9 else 10;
            if (bin_idx >= 6) ctx = 10;
        } else {
            if (bin_idx == 4) ctx = ctxs[2] + (if (bins_read[3] != 0) @as(usize, 1) else 2);
        }
        var b: u32 = undefined;
        if (term_bin != null and bin_idx == term_bin.?) {
            b = cc.cab.terminate();
        } else {
            b = cc.cab.bin(ctx);
        }
        bins_read[bin_idx] = b;
        for (table, 0..) |entry, i| {
            if (!alive[i]) continue;
            if (bin_idx >= entry.bins.len or entry.bins[bin_idx] - '0' != b) alive[i] = false;
        }
        bin_idx += 1;
    }
}
fn cabacMbType(cc: *CabacCtx, mb_x: usize, mb_y: usize) ?u32 {
    if (cc.slice_type == 2) {
        return cabacIntraType(cc, mb_x, mb_y, 3, cabacMbTypeNeighborInc(cc, mb_x, mb_y));
    }
    if (cc.slice_type == 0 or cc.slice_type == 3) {
        const b0 = cc.cab.bin(14);
        if (b0 == 1) {
            const intra = cabacIntraType(cc, mb_x, mb_y, 17, 0) orelse return null;
            return intra + 5;
        }
        const b1 = cc.cab.bin(15);
        const ctx2: usize = if (b1 != 1) 16 else 17;
        const b2 = cc.cab.bin(ctx2);
        if (b1 == 0 and b2 == 0) return 0;
        if (b1 == 1 and b2 == 1) return 1;
        if (b1 == 1 and b2 == 0) return 2;
        return 3;
    }
    const table = [_]BinStr{
        .{ .value = 0, .bins = "0" }, .{ .value = 1, .bins = "100" }, .{ .value = 2, .bins = "101" },
        .{ .value = 3, .bins = "110000" }, .{ .value = 4, .bins = "110001" }, .{ .value = 5, .bins = "110010" },
        .{ .value = 6, .bins = "110011" }, .{ .value = 7, .bins = "110100" }, .{ .value = 8, .bins = "110101" },
        .{ .value = 9, .bins = "110110" }, .{ .value = 10, .bins = "110111" }, .{ .value = 11, .bins = "111110" },
        .{ .value = 12, .bins = "1110000" }, .{ .value = 13, .bins = "1110001" }, .{ .value = 14, .bins = "1110010" },
        .{ .value = 15, .bins = "1110011" }, .{ .value = 16, .bins = "1110100" }, .{ .value = 17, .bins = "1110101" },
        .{ .value = 18, .bins = "1110110" }, .{ .value = 19, .bins = "1110111" }, .{ .value = 20, .bins = "1111000" },
        .{ .value = 21, .bins = "1111001" }, .{ .value = 22, .bins = "111111" }, .{ .value = 99, .bins = "111101" },
    };
    const inc = cabacMbTypeNeighborInc(cc, mb_x, mb_y);
    var alive: [64]bool = @splat(true);
    var bins_read: [16]u32 = @splat(0);
    var bin_idx: usize = 0;
    while (true) {
        var count: usize = 0;
        var found: u32 = 0;
        var need_more = false;
        for (table, 0..) |entry, i| {
            if (!alive[i]) continue;
            count += 1;
            found = entry.value;
            if (bin_idx < entry.bins.len) need_more = true;
        }
        if (count == 0) return null;
        if (count == 1 and !need_more) {
            if (found == 99) {
                const intra = cabacIntraType(cc, mb_x, mb_y, 32, 0) orelse return null;
                return intra + 23;
            }
            return found;
        }
        if (bin_idx >= 16) return null;
        const ctx: usize = switch (bin_idx) {
            0 => 27 + inc,
            1 => 30,
            2 => if (bins_read[1] != 0) 31 else 32,
            else => 32,
        };
        const b = cc.cab.bin(ctx);
        bins_read[bin_idx] = b;
        for (table, 0..) |entry, i| {
            if (!alive[i]) continue;
            if (bin_idx >= entry.bins.len or entry.bins[bin_idx] - '0' != b) alive[i] = false;
        }
        bin_idx += 1;
    }
}
fn cabacSubMbType(cc: *CabacCtx) ?u32 {
    if (cc.slice_type != 1) {
        const table = [_]BinStr{ .{ .value = 0, .bins = "1" }, .{ .value = 1, .bins = "00" }, .{ .value = 2, .bins = "011" }, .{ .value = 3, .bins = "010" } };
        const ctxs = [3]usize{ 21, 22, 23 };
        return cabacMatch(cc, &table, &ctxs, null);
    }
    const table = [_]BinStr{
        .{ .value = 0, .bins = "0" }, .{ .value = 1, .bins = "100" }, .{ .value = 2, .bins = "101" },
        .{ .value = 3, .bins = "11000" }, .{ .value = 4, .bins = "11001" }, .{ .value = 5, .bins = "11010" },
        .{ .value = 6, .bins = "11011" }, .{ .value = 7, .bins = "111000" }, .{ .value = 8, .bins = "111001" },
        .{ .value = 9, .bins = "111010" }, .{ .value = 10, .bins = "111011" }, .{ .value = 11, .bins = "11110" },
        .{ .value = 12, .bins = "11111" },
    };
    var alive: [64]bool = @splat(true);
    var bins_read: [16]u32 = @splat(0);
    var bin_idx: usize = 0;
    while (true) {
        var count: usize = 0;
        var found: u32 = 0;
        var need_more = false;
        for (table, 0..) |entry, i| {
            if (!alive[i]) continue;
            count += 1;
            found = entry.value;
            if (bin_idx < entry.bins.len) need_more = true;
        }
        if (count == 0) return null;
        if (count == 1 and !need_more) return found;
        if (bin_idx >= 16) return null;
        const ctx: usize = switch (bin_idx) {
            0 => 36,
            1 => 37,
            2 => if (bins_read[1] != 0) 38 else 39,
            else => 39,
        };
        const b = cc.cab.bin(ctx);
        bins_read[bin_idx] = b;
        for (table, 0..) |entry, i| {
            if (!alive[i]) continue;
            if (bin_idx >= entry.bins.len or entry.bins[bin_idx] - '0' != b) alive[i] = false;
        }
        bin_idx += 1;
    }
}
fn cabacRefIdx(cc: *CabacCtx, part: *const H264Part, list: u32, num_ref: i32) i32 {
    var inc: usize = 0;
    const grid_w = cc.ictx.grid_w;
    const gx = part.x / 4;
    const gy = part.y / 4;
    const refs = if (list == 0) cc.ictx.mv0ref else cc.ictx.mv1ref;
    const list_bit: u32 = if (list == 0) 1 else 2;
    if (gx > 0) {
        const idx = gy * grid_w + gx - 1;
        const mb_idx = (gy / 4) * cc.ictx.dec.mb_w + (gx - 1) / 4;
        if (cc.info[mb_idx].kind != 1 and !cc.ictx.intra_mb[mb_idx] and cc.ictx.pred_mask[idx] & 4 == 0 and cc.ictx.pred_mask[idx] & list_bit != 0 and refs[idx] > 0) inc += 1;
    }
    if (gy > 0) {
        const idx = (gy - 1) * grid_w + gx;
        const mb_idx = ((gy - 1) / 4) * cc.ictx.dec.mb_w + gx / 4;
        if (cc.info[mb_idx].kind != 1 and !cc.ictx.intra_mb[mb_idx] and cc.ictx.pred_mask[idx] & 4 == 0 and cc.ictx.pred_mask[idx] & list_bit != 0 and refs[idx] > 0) inc += 2;
    }
    var value: i32 = 0;
    var bin_idx: usize = 0;
    while (bin_idx < 32) : (bin_idx += 1) {
        const ctx: usize = if (bin_idx == 0) 54 + inc else if (bin_idx == 1) 58 else 59;
        if (cc.cab.bin(ctx) == 0) break;
        value += 1;
        if (value >= num_ref) cc.cab.ok = false;
    }
    return value;
}
fn cabacMvd(cc: *CabacCtx, part: *const H264Part, list: u32, comp: u32) i32 {
    const grid_w = cc.ictx.grid_w;
    const gx = part.x / 4;
    const gy = part.y / 4;
    const mvds = if (list == 0) (if (comp == 0) cc.ictx.mvd0x else cc.ictx.mvd0y) else (if (comp == 0) cc.ictx.mvd1x else cc.ictx.mvd1y);
    var sum: i32 = 0;
    const list_bit: u32 = if (list == 0) 1 else 2;
    if (gx > 0) {
        const idx = gy * grid_w + gx - 1;
        const mb_idx = (gy / 4) * cc.ictx.dec.mb_w + (gx - 1) / 4;
        if (cc.info[mb_idx].kind != 1 and !cc.ictx.intra_mb[mb_idx] and cc.ictx.pred_mask[idx] & 4 == 0 and cc.ictx.pred_mask[idx] & list_bit != 0) sum += @intCast(@abs(mvds[idx]));
    }
    if (gy > 0) {
        const idx = (gy - 1) * grid_w + gx;
        const mb_idx = ((gy - 1) / 4) * cc.ictx.dec.mb_w + gx / 4;
        if (cc.info[mb_idx].kind != 1 and !cc.ictx.intra_mb[mb_idx] and cc.ictx.pred_mask[idx] & 4 == 0 and cc.ictx.pred_mask[idx] & list_bit != 0) sum += @intCast(@abs(mvds[idx]));
    }
    const inc0: usize = if (sum > 32) 2 else if (sum > 2) 1 else 0;
    const base: usize = if (comp == 0) 40 else 47;
    var prefix: i32 = 0;
    var bin_idx: usize = 0;
    while (prefix < 9) {
        const ctx: usize = switch (bin_idx) {
            0 => base + inc0,
            1 => base + 3,
            2 => base + 4,
            3 => base + 5,
            else => base + 6,
        };
        if (cc.cab.bin(ctx) == 0) break;
        prefix += 1;
        bin_idx += 1;
    }
    var abs_val: i32 = prefix;
    if (prefix >= 9) {
        var k: u5 = 3;
        var suf: i32 = 0;
        while (cc.cab.bypass() == 1) {
            suf += @as(i32, 1) << k;
            k += 1;
            if (k > 15) {
                cc.cab.ok = false;
                break;
            }
        }
        var bits_val: i32 = 0;
        var i: u5 = 0;
        while (i < k) : (i += 1) bits_val = (bits_val << 1) | @as(i32, @intCast(cc.cab.bypass()));
        abs_val = 9 + suf + bits_val;
        if (abs_val > 32768) cc.cab.ok = false;
    }
    if (abs_val == 0) return 0;
    return if (cc.cab.bypass() == 1) -abs_val else abs_val;
}
fn cabacQpDelta(cc: *CabacCtx) i32 {
    var mapped: i32 = 0;
    var bin_idx: usize = 0;
    while (bin_idx < 64) : (bin_idx += 1) {
        const ctx: usize = if (bin_idx == 0) 60 + cc.prev_qp_delta_ctx else if (bin_idx == 1) 62 else 63;
        if (cc.cab.bin(ctx) == 0) break;
        mapped += 1;
        if (mapped > 52) {
            cc.cab.ok = false;
            break;
        }
    }
    if (mapped == 0) return 0;
    return if (@mod(mapped, 2) == 1) @divFloor(mapped + 1, 2) else -@divFloor(mapped, 2);
}
fn cabacChromaMode(cc: *CabacCtx, mb_x: usize, mb_y: usize) i32 {
    var inc: usize = 0;
    if (cc.leftInfo(mb_x, mb_y)) |n| {
        if (n.kind == 2 and n.chroma_mode != 0) inc += 1;
    }
    if (cc.topInfo(mb_x, mb_y)) |n| {
        if (n.kind == 2 and n.chroma_mode != 0) inc += 1;
    }
    if (cc.cab.bin(64 + inc) == 0) return 0;
    if (cc.cab.bin(67) == 0) return 1;
    if (cc.cab.bin(67) == 0) return 2;
    return 3;
}
fn cabacCbp(cc: *CabacCtx, mb_x: usize, mb_y: usize, cbp_luma: *u32, cbp_chroma: *u32) void {
    var luma: u32 = 0;
    for (0..4) |k| {
        const bx = k % 2;
        const by = k / 2;
        var cond_a: usize = 1;
        var cond_b: usize = 1;
        if (bx == 1) {
            cond_a = if (((luma >> @intCast(k - 1)) & 1) != 0) 0 else 1;
        } else if (mb_x == 0) {
            cond_a = 0;
        } else if (cc.leftInfo(mb_x, mb_y)) |n| {
            if (n.kind == 1) {
                cond_a = 1;
            } else if (n.kind == 2 and n.intra_type == 25) {
                cond_a = 0;
            } else {
                const nb = (if (by == 0) @as(usize, 1) else 3);
                cond_a = if ((n.cbp_luma >> @intCast(nb)) & 1 == 1) 0 else 1;
            }
        }
        if (by == 1) {
            cond_b = if ((luma >> @intCast(bx)) & 1 == 1) 0 else 1;
        } else if (mb_y == 0) {
            cond_b = 0;
        } else if (cc.topInfo(mb_x, mb_y)) |n| {
            if (n.kind == 1) {
                cond_b = 1;
            } else if (n.kind == 2 and n.intra_type == 25) {
                cond_b = 0;
            } else {
                const nb = bx + 2;
                cond_b = if ((n.cbp_luma >> @intCast(nb)) & 1 == 1) 0 else 1;
            }
        }
        const b = cc.cab.bin(73 + cond_a + 2 * cond_b);
        if (b == 1) luma |= @as(u32, 1) << @intCast(k);
    }
    cbp_luma.* = luma;
    var chroma: u32 = 0;
    for (0..2) |bin_idx| {
        var cond_a: usize = 0;
        var cond_b: usize = 0;
        if (cc.leftInfo(mb_x, mb_y)) |n| {
            if (n.kind == 2 and n.intra_type == 25) {
                cond_a = 1;
            } else if (n.kind != 1) {
                cond_a = if (bin_idx == 0) (if (n.cbp_chroma != 0) 1 else 0) else (if (n.cbp_chroma == 2) 1 else 0);
            }
        }
        if (cc.topInfo(mb_x, mb_y)) |n| {
            if (n.kind == 2 and n.intra_type == 25) {
                cond_b = 1;
            } else if (n.kind != 1) {
                cond_b = if (bin_idx == 0) (if (n.cbp_chroma != 0) 1 else 0) else (if (n.cbp_chroma == 2) 1 else 0);
            }
        }
        const ctx = 77 + cond_a + 2 * cond_b + (if (bin_idx == 1) @as(usize, 4) else 0);
        if (cc.cab.bin(ctx) == 0) break;
        chroma += 1;
    }
    cbp_chroma.* = chroma;
}
fn cabacCoeffLevel(cc: *CabacCtx, cat: usize, num_eq1: *usize, num_gt1: *usize) i32 {
    const cat_offset = [5]usize{ 0, 10, 20, 30, 39 };
    return cabacCoeffLevelAt(cc, 227 + cat_offset[cat], cat == 3, num_eq1, num_gt1);
}
fn cabacCoeffLevelAt(cc: *CabacCtx, base: usize, cat3: bool, num_eq1: *usize, num_gt1: *usize) i32 {
    var prefix: i32 = 0;
    var bin_idx: usize = 0;
    while (prefix < 14) {
        const inc: usize = if (bin_idx == 0)
            (if (num_gt1.* != 0) 0 else @min(4, 1 + num_eq1.*))
        else
            5 + @min(if (cat3) @as(usize, 3) else 4, num_gt1.*);
        if (cc.cab.bin(base + inc) == 0) break;
        prefix += 1;
        bin_idx += 1;
    }
    var abs_minus1: i32 = prefix;
    if (prefix >= 14) {
        var k: u5 = 0;
        var suf: i32 = 0;
        while (cc.cab.bypass() == 1) {
            suf += @as(i32, 1) << k;
            k += 1;
            if (k > 13) {
                cc.cab.ok = false;
                break;
            }
        }
        var bits_val: i32 = 0;
        var i: u5 = 0;
        while (i < k) : (i += 1) bits_val = (bits_val << 1) | @as(i32, @intCast(cc.cab.bypass()));
        abs_minus1 = 14 + suf + bits_val;
        if (abs_minus1 > 8191) cc.cab.ok = false;
    }
    const abs_val = abs_minus1 + 1;
    if (abs_val == 1) {
        num_eq1.* += 1;
    } else {
        num_gt1.* += 1;
    }
    return if (cc.cab.bypass() == 1) -abs_val else abs_val;
}
fn cabacResidualBlock(cc: *CabacCtx, cat: usize, max_coeff: usize, cond_a: usize, cond_b: usize, levels: *[16]i32) usize {
    for (0..16) |i| levels[i] = 0;
    const cbf_offset = [5]usize{ 0, 4, 8, 12, 16 };
    if (cc.cab.bin(85 + cbf_offset[cat] + cond_a + 2 * cond_b) == 0) return 0;
    const sig_offset = [5]usize{ 0, 15, 29, 44, 47 };
    var sig_pos: [16]usize = @splat(0);
    var sig_count: usize = 0;
    var idx: usize = 0;
    var last_found = false;
    while (idx + 1 < max_coeff) : (idx += 1) {
        const inc = if (cat == 3) @min(idx, 2) else idx;
        if (cc.cab.bin(105 + sig_offset[cat] + inc) == 1) {
            sig_pos[sig_count] = idx;
            sig_count += 1;
            if (cc.cab.bin(166 + sig_offset[cat] + inc) == 1) {
                last_found = true;
                break;
            }
        }
    }
    if (!last_found) {
        sig_pos[sig_count] = max_coeff - 1;
        sig_count += 1;
    }
    var num_eq1: usize = 0;
    var num_gt1: usize = 0;
    var rev = sig_count;
    while (rev > 0) {
        rev -= 1;
        levels[sig_pos[rev]] = cabacCoeffLevel(cc, cat, &num_eq1, &num_gt1);
    }
    cc.dec.nonzero += sig_count;
    return sig_count;
}
const cabac_sig8_inc = [63]usize{ 0, 1, 2, 3, 4, 5, 5, 4, 4, 3, 3, 4, 4, 4, 5, 5, 4, 4, 4, 4, 3, 3, 6, 7, 7, 7, 8, 9, 10, 9, 8, 7, 7, 6, 11, 12, 13, 11, 6, 7, 8, 9, 14, 10, 9, 8, 6, 11, 12, 13, 11, 6, 9, 14, 10, 9, 11, 12, 13, 11, 14, 10, 12 };
const cabac_last8_inc = [63]usize{ 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 5, 5, 5, 5, 6, 6, 6, 6, 7, 7, 7, 7, 8, 8, 8 };
fn cabacResidualBlock8(cc: *CabacCtx, levels: *[64]i32) usize {
    for (0..64) |i| levels[i] = 0;
    var sig_pos: [64]usize = @splat(0);
    var sig_count: usize = 0;
    var idx: usize = 0;
    var last_found = false;
    while (idx + 1 < 64) : (idx += 1) {
        if (cc.cab.bin(402 + cabac_sig8_inc[idx]) == 1) {
            sig_pos[sig_count] = idx;
            sig_count += 1;
            if (cc.cab.bin(417 + cabac_last8_inc[idx]) == 1) {
                last_found = true;
                break;
            }
        }
    }
    if (!last_found) {
        sig_pos[sig_count] = 63;
        sig_count += 1;
    }
    var num_eq1: usize = 0;
    var num_gt1: usize = 0;
    var rev = sig_count;
    while (rev > 0) {
        rev -= 1;
        levels[sig_pos[rev]] = cabacCoeffLevelAt(cc, 426, false, &num_eq1, &num_gt1);
    }
    cc.dec.nonzero += sig_count;
    return sig_count;
}
fn cabacTransform8Flag(cc: *CabacCtx, mb_x: usize, mb_y: usize) bool {
    var inc: usize = 0;
    if (cc.leftInfo(mb_x, mb_y)) |n| {
        if (n.transform8) inc += 1;
    }
    if (cc.topInfo(mb_x, mb_y)) |n| {
        if (n.transform8) inc += 1;
    }
    return cc.cab.bin(399 + inc) == 1;
}

fn cabacCbfCond(_: *CabacCtx, is_intra: bool, neighbor: ?*CabacMbInfo, neighbor_cbf: i8) usize {
    if (neighbor == null) return if (is_intra) 1 else 0;
    const n = neighbor.?;
    if (n.kind == 2 and n.intra_type == 25) return 1;
    if (n.kind == 1) return 0;
    if (neighbor_cbf < 0) return 0;
    return if (neighbor_cbf > 0) 1 else 0;
}
fn cabacResidualMb(cc: *CabacCtx, mb_x: usize, mb_y: usize, cbp_luma: u32, cbp_chroma: u32, qp: i32, is_i16: bool, is_intra: bool, luma_dc: *const [16]i32, i4_modes: ?*const [16]i32, transform8: bool, i8_modes: ?*const [4]i32) bool {
    const dec = cc.dec;
    const pp = dec.pps;
    var qp_c = chromaQpFor(qp, pp, 0);
    const grid_w = dec.mb_w * 4;
    if (transform8) {
        for (0..4) |q8| {
            const bx8 = q8 % 2;
            const by8 = q8 / 2;
            if (i8_modes) |modes| predictI8x8(dec, mb_x, mb_y, bx8, by8, modes[q8]);
            var scan_levels: [64]i32 = @splat(0);
            var total: usize = 0;
            const coded = (cbp_luma >> @intCast(q8)) & 1 == 1;
            if (coded) total = cabacResidualBlock8(cc, &scan_levels);
            for (0..4) |q| {
                const gx = mb_x * 4 + bx8 * 2 + q % 2;
                const gy = mb_y * 4 + by8 * 2 + q / 2;
                cc.cbf_luma[gy * grid_w + gx] = if (!coded) -1 else if (total > 0) 1 else 0;
                dec.nz_luma[gy * grid_w + gx] = @intCast(total);
            }
            var levels_raster: [64]i32 = @splat(0);
            for (0..64) |i| levels_raster[zigzag8[i]] = scan_levels[i];
            var dcoef: [64]i32 = @splat(0);
            dequant8Block(&levels_raster, qp, &dcoef, if (is_intra) 6 else 7);
            idct8Add(&dcoef, dec.y, dec.y_stride, mb_x * 16 + bx8 * 8, mb_y * 16 + by8 * 8);
        }
    }
    var bi: usize = 0;
    while (!transform8 and bi < 16) : (bi += 1) {
        const blk = block_scan[bi];
        const bx = blk % 4;
        const by = blk / 4;
        const gx = mb_x * 4 + bx;
        const gy = mb_y * 4 + by;
        const quadrant = bi / 4;
        const coded = (cbp_luma >> @intCast(quadrant)) & 1 == 1;
        var levels_raster: [16]i32 = @splat(0);
        if (coded) {
            var cond_a: usize = 0;
            var cond_b: usize = 0;
            if (bx > 0) {
                cond_a = if (cc.cbf_luma[gy * grid_w + gx - 1] > 0) 1 else 0;
            } else {
                const nb: i8 = if (mb_x > 0) cc.cbf_luma[gy * grid_w + gx - 1] else -1;
                cond_a = cabacCbfCond(cc, is_intra, cc.leftInfo(mb_x, mb_y), nb);
            }
            if (by > 0) {
                cond_b = if (cc.cbf_luma[(gy - 1) * grid_w + gx] > 0) 1 else 0;
            } else {
                const nb: i8 = if (mb_y > 0) cc.cbf_luma[(gy - 1) * grid_w + gx] else -1;
                cond_b = cabacCbfCond(cc, is_intra, cc.topInfo(mb_x, mb_y), nb);
            }
            var scan_levels: [16]i32 = @splat(0);
            const cat: usize = if (is_i16) 1 else 2;
            const max_coeff: usize = if (is_i16) 15 else 16;
            const total = cabacResidualBlock(cc, cat, max_coeff, cond_a, cond_b, &scan_levels);
            cc.cbf_luma[gy * grid_w + gx] = if (total > 0) 1 else 0;
            dec.nz_luma[gy * grid_w + gx] = @intCast(total);
            if (is_i16) {
                for (0..15) |i| levels_raster[zigzag4[i + 1]] = scan_levels[i];
            } else {
                for (0..16) |i| levels_raster[zigzag4[i]] = scan_levels[i];
            }
        } else {
            cc.cbf_luma[gy * grid_w + gx] = -1;
            dec.nz_luma[gy * grid_w + gx] = 0;
        }
        if (i4_modes) |modes| predictI4x4(dec, mb_x, mb_y, bx, by, modes[blk]);
        var dcoef: [16]i32 = @splat(0);
        if (is_i16) {
            dequantBlock(&levels_raster, qp, luma_dc[by * 4 + bx], &dcoef, if (is_intra) 0 else 3);
        } else {
            dequantBlock(&levels_raster, qp, null, &dcoef, if (is_intra) 0 else 3);
        }
        idct4Add(&dcoef, dec.y, dec.y_stride, mb_x * 16 + bx * 4, mb_y * 16 + by * 4);
    }
    var chroma_dc: [2][4]i32 = .{ @splat(0), @splat(0) };
    if (cbp_chroma >= 1) {
        for (0..2) |comp| {
            var cond_a: usize = 0;
            var cond_b: usize = 0;
            const nb_a: i8 = if (mb_x > 0) cc.cbf_chroma_dc[comp * dec.mb_w * dec.mb_h + mb_y * dec.mb_w + mb_x - 1] else -1;
            const nb_b: i8 = if (mb_y > 0) cc.cbf_chroma_dc[comp * dec.mb_w * dec.mb_h + (mb_y - 1) * dec.mb_w + mb_x] else -1;
            cond_a = cabacCbfCond(cc, is_intra, cc.leftInfo(mb_x, mb_y), nb_a);
            cond_b = cabacCbfCond(cc, is_intra, cc.topInfo(mb_x, mb_y), nb_b);
            var scan_levels: [16]i32 = @splat(0);
            const total = cabacResidualBlock(cc, 3, 4, cond_a, cond_b, &scan_levels);
            cc.cbf_chroma_dc[comp * dec.mb_w * dec.mb_h + mb_y * dec.mb_w + mb_x] = if (total > 0) 1 else 0;
            const lv = [4]i32{ scan_levels[0], scan_levels[1], scan_levels[2], scan_levels[3] };
            const f = [4]i32{ lv[0] + lv[1] + lv[2] + lv[3], lv[0] - lv[1] + lv[2] - lv[3], lv[0] + lv[1] - lv[2] - lv[3], lv[0] - lv[1] - lv[2] + lv[3] };
            qp_c = chromaQpFor(qp, pp, comp);
            const ls00 = (levelScale(qp_c, 0) >> 4) * scaling_lists[if (is_intra) 1 + comp else 4 + comp][0];
            for (0..4) |i| chroma_dc[comp][i] = ((f[i] * ls00) << @intCast(@divFloor(qp_c, 6))) >> 5;
        }
    } else {
        for (0..2) |comp| cc.cbf_chroma_dc[comp * dec.mb_w * dec.mb_h + mb_y * dec.mb_w + mb_x] = -1;
    }
    for (0..2) |comp| {
        qp_c = chromaQpFor(qp, pp, comp);
        const plane = if (comp == 0) dec.u else dec.v;
        const cgrid_w = dec.mb_w * 2;
        const cgrid = cc.cbf_chroma_ac + comp * (dec.mb_w * 2 * dec.mb_h * 2);
        for (0..4) |cbi| {
            const bx = cbi % 2;
            const by = cbi / 2;
            const gx = mb_x * 2 + bx;
            const gy = mb_y * 2 + by;
            var levels_raster: [16]i32 = @splat(0);
            if (cbp_chroma == 2) {
                var cond_a: usize = 0;
                var cond_b: usize = 0;
                if (bx > 0) {
                    cond_a = if (cgrid[gy * cgrid_w + gx - 1] > 0) 1 else 0;
                } else {
                    const nb: i8 = if (mb_x > 0) cgrid[gy * cgrid_w + gx - 1] else -1;
                    cond_a = cabacCbfCond(cc, is_intra, cc.leftInfo(mb_x, mb_y), nb);
                }
                if (by > 0) {
                    cond_b = if (cgrid[(gy - 1) * cgrid_w + gx] > 0) 1 else 0;
                } else {
                    const nb: i8 = if (mb_y > 0) cgrid[(gy - 1) * cgrid_w + gx] else -1;
                    cond_b = cabacCbfCond(cc, is_intra, cc.topInfo(mb_x, mb_y), nb);
                }
                var scan_levels: [16]i32 = @splat(0);
                const total = cabacResidualBlock(cc, 4, 15, cond_a, cond_b, &scan_levels);
                cgrid[gy * cgrid_w + gx] = if (total > 0) 1 else 0;
                const grid = dec.nz_chroma + comp * (dec.mb_w * 2 * dec.mb_h * 2);
                grid[gy * cgrid_w + gx] = @intCast(total);
                for (0..15) |i| levels_raster[zigzag4[i + 1]] = scan_levels[i];
            } else {
                cgrid[gy * cgrid_w + gx] = -1;
                const grid = dec.nz_chroma + comp * (dec.mb_w * 2 * dec.mb_h * 2);
                grid[gy * cgrid_w + gx] = 0;
            }
            var dcoef: [16]i32 = @splat(0);
            dequantBlock(&levels_raster, qp_c, chroma_dc[comp][by * 2 + bx], &dcoef, if (is_intra) 1 + comp else 4 + comp);
            idct4Add(&dcoef, plane, dec.c_stride, mb_x * 8 + bx * 4, mb_y * 8 + by * 4);
        }
    }
    return cc.cab.ok;
}
fn cabacIntraMb(cc: *CabacCtx, mb_x: usize, mb_y: usize, intra_type: u32, qp: *i32, frame: *H264Frame) bool {
    const dec = cc.dec;
    const info = &cc.info[mb_y * dec.mb_w + mb_x];
    info.kind = 2;
    info.intra_type = @intCast(intra_type);
    if (intra_type == 25) {
        frame.ipcm_mbs += 1;
        cc.cab.pos = (cc.cab.pos + 7) / 8 * 8;
        for (0..16) |yy| {
            for (0..16) |xx| {
                if (cc.cab.pos / 8 >= cc.cab.len) return false;
                dec.y[(mb_y * 16 + yy) * dec.y_stride + mb_x * 16 + xx] = cc.cab.data[cc.cab.pos / 8];
                cc.cab.pos += 8;
            }
        }
        for (0..2) |comp| {
            const plane = if (comp == 0) dec.u else dec.v;
            for (0..8) |yy| {
                for (0..8) |xx| {
                    if (cc.cab.pos / 8 >= cc.cab.len) return false;
                    plane[(mb_y * 8 + yy) * dec.c_stride + mb_x * 8 + xx] = cc.cab.data[cc.cab.pos / 8];
                    cc.cab.pos += 8;
                }
            }
        }
        for (0..16) |bi| {
            const bx = bi % 4;
            const by = bi / 4;
            dec.nz_luma[(mb_y * 4 + by) * (dec.mb_w * 4) + mb_x * 4 + bx] = 16;
            dec.pred_modes[(mb_y * 4 + by) * (dec.mb_w * 4) + mb_x * 4 + bx] = 2;
            cc.cbf_luma[(mb_y * 4 + by) * (dec.mb_w * 4) + mb_x * 4 + bx] = 1;
        }
        dec.dc_nz[mb_y * dec.mb_w + mb_x] = 0;
        info.cbp_luma = 15;
        info.cbp_chroma = 2;
        info.has_residual = true;
        cc.cab.qp = qp.*;
        cc.cab.start();
        return true;
    }
    if (intra_type > 25) return false;
    const is_i16 = intra_type >= 1;
    var cbp_luma: u32 = 0;
    var cbp_chroma: u32 = 0;
    var i16_mode: i32 = 0;
    var i4_modes: [16]i32 = @splat(2);
    var i8_modes: [4]i32 = @splat(2);
    var transform8 = false;
    if (is_i16) {
        frame.i16x16_mbs += 1;
        const t = intra_type - 1;
        i16_mode = @intCast(t % 4);
        cbp_chroma = (t / 4) % 3;
        cbp_luma = if (t / 12 == 1) 15 else 0;
    } else if (dec.pps.transform_8x8_mode and cabacTransform8Flag(cc, mb_x, mb_y)) {
        transform8 = true;
        info.transform8 = true;
        frame.i4x4_mbs += 1;
        for (0..4) |q8| {
            const bx8 = q8 % 2;
            const by8 = q8 / 2;
            const gx = mb_x * 4 + bx8 * 2;
            const gy = mb_y * 4 + by8 * 2;
            const have_left = bx8 > 0 or mb_x > 0;
            const have_top = by8 > 0 or mb_y > 0;
            var most_probable: i32 = 2;
            if (have_left and have_top) {
                const left_mode = dec.pred_modes[gy * (dec.mb_w * 4) + gx - 1];
                const top_mode = dec.pred_modes[(gy - 1) * (dec.mb_w * 4) + gx];
                most_probable = @min(left_mode, top_mode);
            }
            if (cc.cab.bin(68) == 1) {
                i8_modes[q8] = most_probable;
            } else {
                var rem: u32 = 0;
                for (0..3) |bit_i| rem |= cc.cab.bin(69) << @intCast(bit_i);
                i8_modes[q8] = if (@as(i32, @intCast(rem)) < most_probable) @intCast(rem) else @as(i32, @intCast(rem)) + 1;
            }
            for (0..4) |q| dec.pred_modes[(gy + q / 2) * (dec.mb_w * 4) + gx + q % 2] = i8_modes[q8];
        }
    } else {
        frame.i4x4_mbs += 1;
        for (0..16) |bi| {
            const blk = block_scan[bi];
            const bx = blk % 4;
            const by = blk / 4;
            const gx = mb_x * 4 + bx;
            const gy = mb_y * 4 + by;
            const have_left = bx > 0 or mb_x > 0;
            const have_top = by > 0 or mb_y > 0;
            var most_probable: i32 = 2;
            if (have_left and have_top) {
                const left_mode = dec.pred_modes[gy * (dec.mb_w * 4) + gx - 1];
                const top_mode = dec.pred_modes[(gy - 1) * (dec.mb_w * 4) + gx];
                most_probable = @min(left_mode, top_mode);
            }
            if (cc.cab.bin(68) == 1) {
                i4_modes[blk] = most_probable;
            } else {
                var rem: u32 = 0;
                for (0..3) |bit_i| {
                    rem |= cc.cab.bin(69) << @intCast(bit_i);
                }
                i4_modes[blk] = if (@as(i32, @intCast(rem)) < most_probable) @intCast(rem) else @as(i32, @intCast(rem)) + 1;
            }
            dec.pred_modes[gy * (dec.mb_w * 4) + gx] = i4_modes[blk];
        }
    }
    const chroma_mode = cabacChromaMode(cc, mb_x, mb_y);
    info.chroma_mode = chroma_mode;
    if (!is_i16) {
        cabacCbp(cc, mb_x, mb_y, &cbp_luma, &cbp_chroma);
    }
    info.cbp_luma = cbp_luma;
    info.cbp_chroma = cbp_chroma;
    if (is_i16) {
        for (0..16) |bi| {
            const bx = bi % 4;
            const by = bi / 4;
            dec.pred_modes[(mb_y * 4 + by) * (dec.mb_w * 4) + mb_x * 4 + bx] = 2;
        }
        predictI16(dec, mb_x, mb_y, i16_mode);
    }
    predictChroma(dec, mb_x, mb_y, chroma_mode, dec.u);
    predictChroma(dec, mb_x, mb_y, chroma_mode, dec.v);
    info.has_residual = cbp_luma != 0 or cbp_chroma != 0 or is_i16;
    if (info.has_residual) {
        const qp_delta = cabacQpDelta(cc);
        info.qp_delta = qp_delta;
        qp.* = @mod(qp.* + qp_delta + 52, 52);
    }
    var luma_dc: [16]i32 = @splat(0);
    if (is_i16) {
        var cond_a: usize = 0;
        var cond_b: usize = 0;
        const nb_a: i8 = if (mb_x > 0) cc.cbf_dc[mb_y * dec.mb_w + mb_x - 1] else -1;
        const nb_b: i8 = if (mb_y > 0) cc.cbf_dc[(mb_y - 1) * dec.mb_w + mb_x] else -1;
        cond_a = cabacCbfCond(cc, true, cc.leftInfo(mb_x, mb_y), nb_a);
        cond_b = cabacCbfCond(cc, true, cc.topInfo(mb_x, mb_y), nb_b);
        var scan_levels: [16]i32 = @splat(0);
        const total = cabacResidualBlock(cc, 0, 16, cond_a, cond_b, &scan_levels);
        cc.cbf_dc[mb_y * dec.mb_w + mb_x] = if (total > 0) 1 else 0;
        dec.dc_nz[mb_y * dec.mb_w + mb_x] = @intCast(total);
        var dc_levels: [16]i32 = @splat(0);
        for (0..16) |i| dc_levels[zigzag4[i]] = scan_levels[i];
        var t: [16]i32 = @splat(0);
        for (0..4) |row| {
            const r0 = dc_levels[row * 4];
            const r1 = dc_levels[row * 4 + 1];
            const r2 = dc_levels[row * 4 + 2];
            const r3 = dc_levels[row * 4 + 3];
            t[row * 4] = r0 + r1 + r2 + r3;
            t[row * 4 + 1] = r0 + r1 - r2 - r3;
            t[row * 4 + 2] = r0 - r1 - r2 + r3;
            t[row * 4 + 3] = r0 - r1 + r2 - r3;
        }
        const ls00 = (levelScale(qp.*, 0) >> 4) * scaling_lists[0][0];
        for (0..4) |col| {
            const c0 = t[col];
            const c1 = t[4 + col];
            const c2 = t[8 + col];
            const c3 = t[12 + col];
            const f = [4]i32{ c0 + c1 + c2 + c3, c0 + c1 - c2 - c3, c0 - c1 - c2 + c3, c0 - c1 + c2 - c3 };
            for (0..4) |ii| {
                if (qp.* >= 36) {
                    luma_dc[ii * 4 + col] = (f[ii] * ls00) << @intCast(@divFloor(qp.*, 6) - 6);
                } else {
                    luma_dc[ii * 4 + col] = (f[ii] * ls00 + (@as(i32, 1) << @intCast(5 - @divFloor(qp.*, 6)))) >> @intCast(6 - @divFloor(qp.*, 6));
                }
            }
        }
    } else {
        dec.dc_nz[mb_y * dec.mb_w + mb_x] = 0;
        cc.cbf_dc[mb_y * dec.mb_w + mb_x] = -1;
    }
    dec.mb_t8[mb_y * dec.mb_w + mb_x] = transform8;
    return cabacResidualMb(cc, mb_x, mb_y, cbp_luma, cbp_chroma, qp.*, is_i16, true, &luma_dc, if (is_i16 or transform8) null else &i4_modes, transform8, if (transform8) &i8_modes else null);
}
fn h264CabacDecodeSlice(rbsp: [*]const u8, rbsp_len: usize, br: *H264Bits, sp: *const H264Sps, pp: *const H264Pps, slice: *const H264Slice, ref0: ?*const H264Frame, ref1: ?*const H264Frame, refs_l0: [*]const ?*const H264Frame, num_l0: usize, refs_l1: [*]const ?*const H264Frame, num_l1: usize, ref_poc_l0: ?[*]const i32, ref_poc_l1: ?[*]const i32, cur_poc: i32, frame: *H264Frame, err: ?[*]u8, errcap: usize) c_int {
    const slice_type_mod = @mod(slice.slice_type, 5);
    const mb_w: usize = @intCast(sp.width_mbs);
    const mb_h: usize = @intCast(sp.height_mbs);
    const y_stride = mb_w * 16;
    const c_stride = mb_w * 8;
    const y_plane = abi.allocBytes(y_stride * mb_h * 16) orelse return abi.ERR_OOM;
    const u_plane = abi.allocBytes(c_stride * mb_h * 8) orelse {
        c.free(@ptrCast(y_plane));
        return abi.ERR_OOM;
    };
    const v_plane = abi.allocBytes(c_stride * mb_h * 8) orelse {
        c.free(@ptrCast(y_plane));
        c.free(@ptrCast(u_plane));
        return abi.ERR_OOM;
    };
    _ = c.memset(y_plane, 128, y_stride * mb_h * 16);
    _ = c.memset(u_plane, 128, c_stride * mb_h * 8);
    _ = c.memset(v_plane, 128, c_stride * mb_h * 8);
    const grid_w = mb_w * 4;
    const grid_h = mb_h * 4;
    const nz_luma_buf = abi.allocZero(grid_w * grid_h * 4) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(nz_luma_buf));
    const nz_chroma_buf = abi.allocZero(mb_w * 2 * mb_h * 2 * 4 * 2) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(nz_chroma_buf));
    const modes_buf = abi.allocBytes(grid_w * grid_h * 4) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(modes_buf));
    const dc_nz_buf = abi.allocZero(mb_w * mb_h * 4) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(dc_nz_buf));
    const pred_modes: [*]i32 = @ptrCast(@alignCast(modes_buf));
    for (0..grid_w * grid_h) |i| pred_modes[i] = 2;
    const mb_qp_buf = abi.allocZero(mb_w * mb_h * 4) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(mb_qp_buf));
    const mb_t8_buf = abi.allocZero(mb_w * mb_h) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(mb_t8_buf));
    var dec = H264Dec{ .sps = sp, .pps = pp, .mb_w = mb_w, .mb_h = mb_h, .y = y_plane, .u = u_plane, .v = v_plane, .y_stride = y_stride, .c_stride = c_stride, .nz_luma = @ptrCast(@alignCast(nz_luma_buf)), .nz_chroma = @ptrCast(@alignCast(nz_chroma_buf)), .pred_modes = pred_modes, .dc_nz = @ptrCast(@alignCast(dc_nz_buf)), .nonzero = 0, .mb_qp = @ptrCast(@alignCast(mb_qp_buf)), .mb_t8 = @ptrCast(mb_t8_buf) };
    for (0..mb_w * mb_h) |mbi| dec.mb_qp[mbi] = slice.qp;
    const mv_buf = abi.allocZero(grid_w * grid_h * 4 * 12) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(mv_buf));
    const mv_all: [*]i32 = @ptrCast(@alignCast(mv_buf));
    const intra_buf = abi.allocZero(mb_w * mb_h) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(intra_buf));
    var ctx = H264InterCtx{
        .dec = &dec,
        .ref0 = ref0,
        .ref1 = ref1,
        .mv0x = mv_all,
        .mv0y = mv_all + grid_w * grid_h,
        .mv0ref = mv_all + grid_w * grid_h * 2,
        .mv1x = mv_all + grid_w * grid_h * 3,
        .mv1y = mv_all + grid_w * grid_h * 4,
        .mv1ref = mv_all + grid_w * grid_h * 5,
        .mvd0x = mv_all + grid_w * grid_h * 6,
        .mvd0y = mv_all + grid_w * grid_h * 7,
        .mvd1x = mv_all + grid_w * grid_h * 8,
        .mvd1y = mv_all + grid_w * grid_h * 9,
        .intra_mb = @ptrCast(intra_buf),
        .pred_mask = @ptrCast(mv_all + grid_w * grid_h * 10),
        .part_done = @ptrCast(mv_all + grid_w * grid_h * 11),
        .grid_w = grid_w,
        .grid_h = grid_h,
    };
    for (0..grid_w * grid_h) |i| {
        ctx.mv0ref[i] = -1;
        ctx.mv1ref[i] = -1;
    }
    ctx.ref_counts = .{ @min(num_l0, 32), @min(num_l1, 32) };
    for (0..ctx.ref_counts[0]) |i| {
        ctx.refs[0][i] = refs_l0[i];
        if (ref_poc_l0) |rp| ctx.ref_poc[0][i] = rp[i];
    }
    for (0..ctx.ref_counts[1]) |i| {
        ctx.refs[1][i] = refs_l1[i];
        if (ref_poc_l1) |rp| ctx.ref_poc[1][i] = rp[i];
    }
    ctx.cur_poc = cur_poc;
    ctx.wp_implicit = slice_wp_implicit;
    ctx.direct_spatial = slice_direct_spatial;
    ctx.col = pending_col;
    ctx.col_w = pending_col_w;
    ctx.col_h = pending_col_h;
    ctx.col_poc = pending_col_poc;
    const info_buf = abi.allocZero(mb_w * mb_h * @sizeOf(CabacMbInfo)) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(info_buf));
    const cbf_luma_buf = abi.allocBytes(grid_w * grid_h) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(cbf_luma_buf));
    const cbf_chroma_buf = abi.allocBytes(mb_w * 2 * mb_h * 2 * 2) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(cbf_chroma_buf));
    const cbf_dc_buf = abi.allocBytes(mb_w * mb_h) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(cbf_dc_buf));
    const cbf_cdc_buf = abi.allocBytes(mb_w * mb_h * 2) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(cbf_cdc_buf));
    _ = c.memset(cbf_luma_buf, 0xff, grid_w * grid_h);
    _ = c.memset(cbf_chroma_buf, 0xff, mb_w * 2 * mb_h * 2 * 2);
    _ = c.memset(cbf_dc_buf, 0xff, mb_w * mb_h);
    _ = c.memset(cbf_cdc_buf, 0xff, mb_w * mb_h * 2);
    var cab = Cabac{ .data = rbsp, .len = rbsp_len, .pos = br.pos, .set = if (slice_type_mod == 2) 0 else @intCast(@min(@max(slice.cabac_init_idc, 0), 2) + 1), .qp = slice.qp };
    cab.start();
    var cc = CabacCtx{
        .cab = &cab,
        .dec = &dec,
        .ictx = &ctx,
        .info = @ptrCast(@alignCast(info_buf)),
        .cbf_luma = @ptrCast(cbf_luma_buf),
        .cbf_chroma_ac = @ptrCast(cbf_chroma_buf),
        .cbf_dc = @ptrCast(cbf_dc_buf),
        .cbf_chroma_dc = @ptrCast(cbf_cdc_buf),
        .slice_type = slice_type_mod,
    };
    var qp: i32 = slice.qp;
    const total_mbs = mb_w * mb_h;
    var mb_index: usize = 0;
    var failed = false;
    while (mb_index < total_mbs and !failed) {
        const mb_x = mb_index % mb_w;
        const mb_y = mb_index / mb_w;
        const info = &cc.info[mb_index];
        if (mb_index == 0) {
            cc.prev_qp_delta_ctx = 0;
        } else {
            const prev = cc.info[mb_index - 1];
            cc.prev_qp_delta_ctx = if (prev.kind == 1 or (prev.kind == 2 and prev.intra_type == 25) or prev.qp_delta == 0 or !prev.has_residual) 0 else 1;
        }
        var skipped = false;
        if (slice_type_mod != 2) {
            skipped = cabacSkipFlag(&cc, mb_x, mb_y);
        }
        if (skipped) {
            info.kind = 1;
            if (slice_type_mod == 1) {
                var sparts: [16]H264Part = @splat(.{});
                const scount = fillDirectParts(&sparts, mb_x, mb_y, sp.direct_8x8_inference);
                for (0..scount) |si| {
                    directDerive(&ctx, &sparts[si]);
                    mcPart(&ctx, &sparts[si]);
                }
            } else {
                var part = H264Part{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 16, .list_mask = 1, .ref0 = 0, .ref1 = 0 };
                pSkipMv(&ctx, &part, &part.mv0x, &part.mv0y);
                mcPart(&ctx, &part);
            }
            for (0..16) |bi| {
                dec.nz_luma[(mb_y * 4 + bi / 4) * grid_w + mb_x * 4 + bi % 4] = 0;
                dec.pred_modes[(mb_y * 4 + bi / 4) * grid_w + mb_x * 4 + bi % 4] = 2;
                cc.cbf_luma[(mb_y * 4 + bi / 4) * grid_w + mb_x * 4 + bi % 4] = -1;
            }
            for (0..2) |comp| {
                const grid = dec.nz_chroma + comp * (mb_w * 2 * mb_h * 2);
                const cgrid = cc.cbf_chroma_ac + comp * (mb_w * 2 * mb_h * 2);
                for (0..4) |bi| {
                    grid[(mb_y * 2 + bi / 2) * (mb_w * 2) + mb_x * 2 + bi % 2] = 0;
                    cgrid[(mb_y * 2 + bi / 2) * (mb_w * 2) + mb_x * 2 + bi % 2] = -1;
                }
                cc.cbf_chroma_dc[comp * mb_w * mb_h + mb_index] = -1;
            }
            dec.dc_nz[mb_index] = 0;
            cc.cbf_dc[mb_index] = -1;
            dec.mb_qp[mb_index] = qp;
            mb_index += 1;
            if (cab.terminate() == 1) break;
            continue;
        }
        const mb_type = cabacMbType(&cc, mb_x, mb_y) orelse {
            failed = true;
            break;
        };
        var intra_type: ?u32 = null;
        if (slice_type_mod == 2) {
            intra_type = mb_type;
        } else if (slice_type_mod == 0 or slice_type_mod == 3) {
            if (mb_type >= 5) intra_type = mb_type - 5;
        } else if (slice_type_mod == 1) {
            if (mb_type >= 23) intra_type = mb_type - 23;
        }
        if (intra_type) |itype| {
            ctx.intra_mb[mb_index] = true;
            if (!cabacIntraMb(&cc, mb_x, mb_y, itype, &qp, frame)) failed = true;
            markMbDone(&ctx, mb_x, mb_y);
            dec.mb_qp[mb_index] = qp;
            mb_index += 1;
            if (!failed and cab.terminate() == 1) break;
            continue;
        }
        info.kind = if (slice_type_mod == 1 and mb_type == 0) 3 else 0;
        var parts: [16]H264Part = @splat(.{});
        var part_count: usize = 0;
        var sub_types: [4]u32 = @splat(0);
        var is_8x8 = false;
        var direct_mb = false;
        if (slice_type_mod == 0 or slice_type_mod == 3) {
            switch (mb_type) {
                0 => {
                    parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 16, .list_mask = 1 };
                    part_count = 1;
                },
                1 => {
                    parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 8, .list_mask = 1 };
                    parts[1] = .{ .x = mb_x * 16, .y = mb_y * 16 + 8, .w = 16, .h = 8, .list_mask = 1 };
                    part_count = 2;
                },
                2 => {
                    parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 8, .h = 16, .list_mask = 1 };
                    parts[1] = .{ .x = mb_x * 16 + 8, .y = mb_y * 16, .w = 8, .h = 16, .list_mask = 1 };
                    part_count = 2;
                },
                3, 4 => {
                    is_8x8 = true;
                },
                else => failed = true,
            }
        } else if (slice_type_mod == 1) {
            if (mb_type == 0) {
                direct_mb = true;
                part_count = fillDirectParts(&parts, mb_x, mb_y, sp.direct_8x8_inference);
            } else if (mb_type >= 1 and mb_type <= 3) {
                const mask: u32 = if (mb_type == 1) 1 else if (mb_type == 2) 2 else 3;
                parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 16, .list_mask = mask };
                part_count = 1;
            } else if (mb_type >= 4 and mb_type <= 21) {
                const masks = [18][2]u32{
                    .{ 1, 1 }, .{ 1, 1 }, .{ 2, 2 }, .{ 2, 2 }, .{ 1, 2 }, .{ 1, 2 },
                    .{ 2, 1 }, .{ 2, 1 }, .{ 1, 3 }, .{ 1, 3 }, .{ 2, 3 }, .{ 2, 3 },
                    .{ 3, 1 }, .{ 3, 1 }, .{ 3, 2 }, .{ 3, 2 }, .{ 3, 3 }, .{ 3, 3 },
                };
                const entry = masks[mb_type - 4];
                if ((mb_type - 4) % 2 == 0) {
                    parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 16, .h = 8, .list_mask = entry[0] };
                    parts[1] = .{ .x = mb_x * 16, .y = mb_y * 16 + 8, .w = 16, .h = 8, .list_mask = entry[1] };
                } else {
                    parts[0] = .{ .x = mb_x * 16, .y = mb_y * 16, .w = 8, .h = 16, .list_mask = entry[0] };
                    parts[1] = .{ .x = mb_x * 16 + 8, .y = mb_y * 16, .w = 8, .h = 16, .list_mask = entry[1] };
                }
                part_count = 2;
            } else if (mb_type == 22) {
                is_8x8 = true;
            } else {
                failed = true;
            }
        }
        if (failed) break;
        if (is_8x8) {
            for (0..4) |i| {
                sub_types[i] = cabacSubMbType(&cc) orelse {
                    failed = true;
                    break;
                };
            }
            if (failed) break;
            for (0..4) |sub| {
                const sx = mb_x * 16 + (sub % 2) * 8;
                const sy = mb_y * 16 + (sub / 2) * 8;
                const st = sub_types[sub];
                if (slice_type_mod == 1) {
                    const sub_masks = [13]u32{ 3, 1, 2, 3, 1, 1, 2, 2, 3, 3, 1, 2, 3 };
                    if (st > 12) {
                        failed = true;
                        break;
                    }
                    const mask = sub_masks[st];
                    if (st == 0) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 8, .h = 8, .list_mask = 3, .direct = true };
                        part_count += 1;
                    } else if (st >= 1 and st <= 3) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 8, .h = 8, .list_mask = mask };
                        part_count += 1;
                    } else if (st == 4 or st == 6 or st == 8) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 8, .h = 4, .list_mask = mask };
                        parts[part_count + 1] = .{ .x = sx, .y = sy + 4, .w = 8, .h = 4, .list_mask = mask };
                        part_count += 2;
                    } else if (st == 5 or st == 7 or st == 9) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 4, .h = 8, .list_mask = mask };
                        parts[part_count + 1] = .{ .x = sx + 4, .y = sy, .w = 4, .h = 8, .list_mask = mask };
                        part_count += 2;
                    } else {
                        for (0..4) |q| {
                            parts[part_count] = .{ .x = sx + (q % 2) * 4, .y = sy + (q / 2) * 4, .w = 4, .h = 4, .list_mask = mask };
                            part_count += 1;
                        }
                    }
                } else {
                    if (st > 3) {
                        failed = true;
                        break;
                    }
                    if (st == 0) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 8, .h = 8, .list_mask = 1 };
                        part_count += 1;
                    } else if (st == 1) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 8, .h = 4, .list_mask = 1 };
                        parts[part_count + 1] = .{ .x = sx, .y = sy + 4, .w = 8, .h = 4, .list_mask = 1 };
                        part_count += 2;
                    } else if (st == 2) {
                        parts[part_count] = .{ .x = sx, .y = sy, .w = 4, .h = 8, .list_mask = 1 };
                        parts[part_count + 1] = .{ .x = sx + 4, .y = sy, .w = 4, .h = 8, .list_mask = 1 };
                        part_count += 2;
                    } else {
                        for (0..4) |q| {
                            parts[part_count] = .{ .x = sx + (q % 2) * 4, .y = sy + (q / 2) * 4, .w = 4, .h = 4, .list_mask = 1 };
                            part_count += 1;
                        }
                    }
                }
            }
            if (failed) break;
        }
        for (0..part_count) |pi| {
            var pgy = parts[pi].y / 4;
            while (pgy < (parts[pi].y + parts[pi].h) / 4) : (pgy += 1) {
                var pgx = parts[pi].x / 4;
                while (pgx < (parts[pi].x + parts[pi].w) / 4) : (pgx += 1) ctx.pred_mask[pgy * grid_w + pgx] = parts[pi].list_mask | (if (parts[pi].direct) @as(u32, 4) else 0);
            }
        }
        if (!direct_mb) {
            if (slice.num_ref_idx_l0 > 1 and !(slice_type_mod != 1 and mb_type == 4)) {
                var last_ref: i32 = -1;
                var last_x: usize = 0;
                var last_y: usize = 0;
                for (0..part_count) |i| {
                    if (parts[i].direct or parts[i].list_mask & 1 == 0) continue;
                    if (is_8x8 and parts[i].x / 8 == last_x and parts[i].y / 8 == last_y and last_ref >= 0) {
                        parts[i].ref0 = last_ref;
                    } else {
                        parts[i].ref0 = cabacRefIdx(&cc, &parts[i], 0, slice.num_ref_idx_l0);
                        last_ref = parts[i].ref0;
                        last_x = parts[i].x / 8;
                        last_y = parts[i].y / 8;
                    }
                    var rgy = parts[i].y / 4;
                    while (rgy < (parts[i].y + parts[i].h) / 4) : (rgy += 1) {
                        var rgx = parts[i].x / 4;
                        while (rgx < (parts[i].x + parts[i].w) / 4) : (rgx += 1) ctx.mv0ref[rgy * grid_w + rgx] = parts[i].ref0;
                    }
                }
            }
            if (slice_type_mod == 1 and slice.num_ref_idx_l1 > 1) {
                var last_ref: i32 = -1;
                var last_x: usize = 0;
                var last_y: usize = 0;
                for (0..part_count) |i| {
                    if (parts[i].direct or parts[i].list_mask & 2 == 0) continue;
                    if (is_8x8 and parts[i].x / 8 == last_x and parts[i].y / 8 == last_y and last_ref >= 0) {
                        parts[i].ref1 = last_ref;
                    } else {
                        parts[i].ref1 = cabacRefIdx(&cc, &parts[i], 1, slice.num_ref_idx_l1);
                        last_ref = parts[i].ref1;
                        last_x = parts[i].x / 8;
                        last_y = parts[i].y / 8;
                    }
                    var rgy = parts[i].y / 4;
                    while (rgy < (parts[i].y + parts[i].h) / 4) : (rgy += 1) {
                        var rgx = parts[i].x / 4;
                        while (rgx < (parts[i].x + parts[i].w) / 4) : (rgx += 1) ctx.mv1ref[rgy * grid_w + rgx] = parts[i].ref1;
                    }
                }
            }
            presetRefGrid(&ctx, &parts, part_count);
            for (0..2) |list| {
                if (list == 1 and slice_type_mod != 1) continue;
                for (0..part_count) |i| {
                    const mask_bit: u32 = if (list == 0) 1 else 2;
                    if (parts[i].direct or parts[i].list_mask & mask_bit == 0) continue;
                    const mvd_x = cabacMvd(&cc, &parts[i], @intCast(list), 0);
                    const mvd_y = cabacMvd(&cc, &parts[i], @intCast(list), 1);
                    if (list == 0) {
                        parts[i].mvd0x = mvd_x;
                        parts[i].mvd0y = mvd_y;
                    } else {
                        parts[i].mvd1x = mvd_x;
                        parts[i].mvd1y = mvd_y;
                    }
                    var gy = parts[i].y / 4;
                    while (gy < (parts[i].y + parts[i].h) / 4) : (gy += 1) {
                        var gx = parts[i].x / 4;
                        while (gx < (parts[i].x + parts[i].w) / 4) : (gx += 1) {
                            if (list == 0) {
                                ctx.mvd0x[gy * grid_w + gx] = mvd_x;
                                ctx.mvd0y[gy * grid_w + gx] = mvd_y;
                            } else {
                                ctx.mvd1x[gy * grid_w + gx] = mvd_x;
                                ctx.mvd1y[gy * grid_w + gx] = mvd_y;
                            }
                        }
                    }
                }
            }
        }
        finalizeParts(&ctx, &parts, part_count, mb_x, mb_y);

        for (0..16) |bi| dec.pred_modes[(mb_y * 4 + bi / 4) * grid_w + mb_x * 4 + bi % 4] = 2;
        dec.dc_nz[mb_index] = 0;
        cc.cbf_dc[mb_index] = -1;
        var cbp_luma: u32 = 0;
        var cbp_chroma: u32 = 0;
        cabacCbp(&cc, mb_x, mb_y, &cbp_luma, &cbp_chroma);
        info.cbp_luma = cbp_luma;
        info.cbp_chroma = cbp_chroma;
        var no_sub_8x8 = true;
        if (is_8x8) {
            for (0..4) |sub| {
                const st = sub_types[sub];
                if (slice_type_mod == 1) {
                    if (st > 3) no_sub_8x8 = false;
                    if (st == 0 and !sp.direct_8x8_inference) no_sub_8x8 = false;
                } else if (st != 0) {
                    no_sub_8x8 = false;
                }
            }
        }
        var transform8 = false;
        if (cbp_luma > 0 and pp.transform_8x8_mode and no_sub_8x8 and (!direct_mb or sp.direct_8x8_inference)) {
            transform8 = cabacTransform8Flag(&cc, mb_x, mb_y);
            info.transform8 = transform8;
        }
        info.has_residual = cbp_luma != 0 or cbp_chroma != 0;
        if (info.has_residual) {
            const qp_delta = cabacQpDelta(&cc);
            info.qp_delta = qp_delta;
            qp = @mod(qp + qp_delta + 52, 52);
        }
        const zero_dc: [16]i32 = @splat(0);
        if (!cabacResidualMb(&cc, mb_x, mb_y, cbp_luma, cbp_chroma, qp, false, false, &zero_dc, null, transform8, null)) failed = true;
        dec.mb_qp[mb_index] = qp;
        dec.mb_t8[mb_index] = transform8;
        mb_index += 1;
        const term = if (!failed) cab.terminate() else 9;
        if (!failed and term == 1) break;
    }
    if (failed or mb_index < total_mbs) {
        c.free(@ptrCast(y_plane));
        c.free(@ptrCast(u_plane));
        c.free(@ptrCast(v_plane));
        abi.setErr(err, errcap, "cabac slice decode failed");
        return abi.ERR_PARSE;
    }
    saveColocated(&ctx);
    h264Deblock(&dec, &ctx);
    frame.width = sp.width;
    frame.height = sp.height;
    frame.y = y_plane;
    frame.u = u_plane;
    frame.v = v_plane;
    frame.mb_count = total_mbs;
    frame.nonzero_coeffs = dec.nonzero;
    return abi.OK;
}

const MseTiming = struct {
    timestamp: f64 = -1,
    duration: f64 = -1,
    timescale: u32 = 0,
    track_id: u32 = 0,
    found: bool = false,
};
fn mseBoxAt(d: [*]const u8, len: usize, pos: usize, end: usize, size_out: *usize, hdr_out: *usize) bool {
    if (pos + 8 > end or pos + 8 > len) return false;
    var size: u64 = rd32be(d, pos);
    var hdr: usize = 8;
    if (size == 1) {
        if (pos + 16 > end or pos + 16 > len) return false;
        size = rd64be(d, pos + 8);
        hdr = 16;
    } else if (size == 0) {
        size = end - pos;
    }
    if (size < hdr or size > end - pos or size > len - pos) return false;
    size_out.* = @intCast(size);
    hdr_out.* = hdr;
    return true;
}
fn mseMp4TrackTimescale(d: [*]const u8, len: usize, start: usize, end: usize, want_id: u32, depth: u32, inherited_id: u32) u32 {
    if (depth > 8) return 0;
    var pos = start;
    var cur_id: u32 = inherited_id;
    var cur_scale: u32 = 0;
    while (pos < end) {
        var size: usize = 0;
        var hdr: usize = 0;
        if (!mseBoxAt(d, len, pos, end, &size, &hdr)) return 0;
        const body = pos + hdr;
        const box_end = pos + size;
        if (tagEq(d, pos + 4, "moov") or tagEq(d, pos + 4, "mdia")) {
            const inner = mseMp4TrackTimescale(d, len, body, box_end, want_id, depth + 1, cur_id);
            if (inner != 0) return inner;
        } else if (tagEq(d, pos + 4, "trak")) {
            const inner = mseMp4TrackTimescale(d, len, body, box_end, want_id, depth + 1, cur_id);
            if (inner != 0) return inner;
        } else if (tagEq(d, pos + 4, "tkhd") and box_end - body >= 20) {
            const version = d[body];
            if (version == 1 and box_end - body >= 36) {
                cur_id = rd32be(d, body + 20);
            } else if (version == 0) {
                cur_id = rd32be(d, body + 12);
            }
        } else if (tagEq(d, pos + 4, "mdhd") and box_end - body >= 20) {
            const version = d[body];
            if (version == 1 and box_end - body >= 32) {
                cur_scale = rd32be(d, body + 20);
            } else if (version == 0) {
                cur_scale = rd32be(d, body + 12);
            }
        }
        pos = box_end;
    }
    if (cur_scale != 0 and (want_id == 0 or cur_id == want_id or cur_id == 0)) return cur_scale;
    return 0;
}
fn mseMp4Timing(d: [*]const u8, len: usize, out: *MseTiming) bool {
    var pos: usize = 0;
    var movie_scale: u32 = 0;
    var movie_dur: u64 = 0;
    var have_moof = false;
    var agg_start: f64 = 0;
    var agg_end: f64 = 0;
    var have_agg = false;
    var agg_track: u32 = 0;
    while (pos < len) {
        var size: usize = 0;
        var hdr: usize = 0;
        if (!mseBoxAt(d, len, pos, len, &size, &hdr)) break;
        const body = pos + hdr;
        const box_end = pos + size;
        if (tagEq(d, pos + 4, "moov")) {
            var p = body;
            while (p < box_end) {
                var s2: usize = 0;
                var h2: usize = 0;
                if (!mseBoxAt(d, len, p, box_end, &s2, &h2)) break;
                if (tagEq(d, p + 4, "mvhd") and s2 - h2 >= 20) {
                    const b = p + h2;
                    if (d[b] == 1 and s2 - h2 >= 32) {
                        movie_scale = rd32be(d, b + 20);
                        movie_dur = rd64be(d, b + 24);
                    } else if (d[b] == 0) {
                        movie_scale = rd32be(d, b + 12);
                        movie_dur = rd32be(d, b + 16);
                    }
                }
                p += s2;
            }
        } else if (tagEq(d, pos + 4, "moof")) {
            have_moof = true;
            var p = body;
            while (p < box_end) {
                var s2: usize = 0;
                var h2: usize = 0;
                if (!mseBoxAt(d, len, p, box_end, &s2, &h2)) break;
                if (tagEq(d, p + 4, "traf")) {
                    var track_id: u32 = 0;
                    var default_dur: u32 = 0;
                    var base_time: u64 = 0;
                    var have_base = false;
                    var sample_count: u64 = 0;
                    var sample_dur_sum: u64 = 0;
                    var q = p + h2;
                    const traf_end = p + s2;
                    while (q < traf_end) {
                        var s3: usize = 0;
                        var h3: usize = 0;
                        if (!mseBoxAt(d, len, q, traf_end, &s3, &h3)) break;
                        const b = q + h3;
                        const blen = s3 - h3;
                        if (tagEq(d, q + 4, "tfhd") and blen >= 8) {
                            const flags = (@as(u32, d[b + 1]) << 16) | (@as(u32, d[b + 2]) << 8) | d[b + 3];
                            track_id = rd32be(d, b + 4);
                            var off = b + 8;
                            if ((flags & 0x000001) != 0) off += 8;
                            if ((flags & 0x000002) != 0) off += 4;
                            if ((flags & 0x000008) != 0) {
                                if (off + 4 <= q + s3) default_dur = rd32be(d, off);
                                off += 4;
                            }
                        } else if (tagEq(d, q + 4, "tfdt") and blen >= 4) {
                            if (d[b] == 1 and blen >= 12) {
                                base_time = rd64be(d, b + 4);
                                have_base = true;
                            } else if (d[b] == 0 and blen >= 8) {
                                base_time = rd32be(d, b + 4);
                                have_base = true;
                            }
                        } else if (tagEq(d, q + 4, "trun") and blen >= 8) {
                            const flags = (@as(u32, d[b + 1]) << 16) | (@as(u32, d[b + 2]) << 8) | d[b + 3];
                            const count = rd32be(d, b + 4);
                            sample_count += count;
                            var off = b + 8;
                            if ((flags & 0x000001) != 0) off += 4;
                            if ((flags & 0x000004) != 0) off += 4;
                            const has_dur = (flags & 0x000100) != 0;
                            const has_size = (flags & 0x000200) != 0;
                            const has_flags = (flags & 0x000400) != 0;
                            const has_cto = (flags & 0x000800) != 0;
                            const stride = (if (has_dur) @as(usize, 4) else 0) + (if (has_size) @as(usize, 4) else 0) + (if (has_flags) @as(usize, 4) else 0) + (if (has_cto) @as(usize, 4) else 0);
                            if (has_dur and stride > 0) {
                                var i: u32 = 0;
                                while (i < count) : (i += 1) {
                                    const so = off + @as(usize, i) * stride;
                                    if (so + 4 > q + s3) break;
                                    sample_dur_sum += rd32be(d, so);
                                }
                            }
                        }
                        q += s3;
                    }
                    var scale = mseMp4TrackTimescale(d, len, 0, len, track_id, 0, 0);
                    if (scale == 0) scale = movie_scale;
                    if (scale == 0) scale = 90000;
                    if (out.timescale == 0) {
                        out.timescale = scale;
                        out.track_id = track_id;
                    }
                    var dur_units = sample_dur_sum;
                    if (dur_units == 0 and default_dur != 0 and sample_count != 0) dur_units = @as(u64, default_dur) * sample_count;
                    if ((have_base or dur_units != 0) and (agg_track == 0 or track_id == agg_track)) {
                        if (agg_track == 0) agg_track = track_id;
                        const frag_start = if (have_base) @as(f64, @floatFromInt(base_time)) / @as(f64, @floatFromInt(scale)) else agg_end;
                        const frag_dur = @as(f64, @floatFromInt(dur_units)) / @as(f64, @floatFromInt(scale));
                        if (!have_agg or frag_start < agg_start) agg_start = frag_start;
                        if (!have_agg or frag_start + frag_dur > agg_end) agg_end = frag_start + frag_dur;
                        have_agg = true;
                    }
                }
                p += s2;
            }
        }
        pos = box_end;
    }
    if (have_agg) {
        out.timestamp = agg_start;
        out.duration = if (agg_end > agg_start) agg_end - agg_start else 0;
        out.found = true;
        return true;
    }
    if (!have_moof and movie_scale != 0 and movie_dur != 0) {
        out.timestamp = 0;
        out.duration = @as(f64, @floatFromInt(movie_dur)) / @as(f64, @floatFromInt(movie_scale));
        out.timescale = movie_scale;
        out.found = true;
        return true;
    }
    return out.found;
}
fn mseWebmTiming(d: [*]const u8, len: usize, out: *MseTiming) bool {
    var scale_ns: u64 = 1000000;
    var cluster_ts: i64 = 0;
    var first_block_ts: i64 = 0;
    var have_block = false;
    var block_dur: u64 = 0;
    var last_block_ts: i64 = 0;
    var prev_block_ts: i64 = 0;
    var info_duration: f64 = 0;
    var default_dur_ns: u64 = 0;
    var pos: usize = 0;
    var stack_end: [16]usize = @splat(0);
    var stack_id: [16]u32 = @splat(0);
    var depth: usize = 0;
    while (pos < len) {
        while (depth > 0 and pos >= stack_end[depth - 1]) depth -= 1;
        var elem: EbmlElem = undefined;
        const parent_end = if (depth > 0) stack_end[depth - 1] else len;
        if (!ebmlParse(d, len, pos, parent_end, &elem)) break;
        const body = elem.body_off;
        const body_size: usize = if (elem.unknown_size) parent_end - body else @intCast(elem.size);
        const elem_end = pos + elem.total_len;
        switch (elem.id) {
            0x2ad7b1 => {
                scale_ns = ebmlUintClamp(d, body, body_size, 1000000000);
                if (scale_ns == 0) scale_ns = 1000000;
            },
            0xe7 => {
                cluster_ts = @intCast(ebmlUintClamp(d, body, body_size, 9007199254740992));
            },
            0x23e383 => {
                default_dur_ns = ebmlUint(d, body, body_size);
            },
            0x4489 => {
                info_duration = ebmlFloat(d, body, body_size);
            },
            0xa3, 0xa1 => {
                if (body_size >= 4) {
                    var track: u64 = 0;
                    const id_len = ebmlReadId(d, len, body, @ptrCast(&track));
                    _ = id_len;
                    var tlen: usize = 1;
                    const first = d[body];
                    if ((first & 0x80) != 0) {
                        tlen = 1;
                    } else if ((first & 0x40) != 0) {
                        tlen = 2;
                    } else if ((first & 0x20) != 0) {
                        tlen = 3;
                    } else if ((first & 0x10) != 0) {
                        tlen = 4;
                    }
                    if (body + tlen + 2 <= body + body_size) {
                        const rel: i16 = @bitCast(@as(u16, @intCast(rd16be(d, body + tlen))));
                        const ts = cluster_ts + rel;
                        if (!have_block) {
                            first_block_ts = ts;
                            last_block_ts = ts;
                            prev_block_ts = ts;
                            have_block = true;
                        }
                        if (ts > last_block_ts) {
                            prev_block_ts = last_block_ts;
                            last_block_ts = ts;
                        }
                    }
                }
            },
            0x9b => {
                block_dur = ebmlUint(d, body, body_size);
            },
            else => {},
        }
        if (webmIsMaster(elem.id) and depth < 16) {
            stack_end[depth] = elem_end;
            stack_id[depth] = elem.id;
            depth += 1;
            pos = body;
        } else {
            pos = elem_end;
        }
    }
    if (have_block) {
        const scale_s = @as(f64, @floatFromInt(scale_ns)) / 1000000000.0;
        out.timestamp = @as(f64, @floatFromInt(first_block_ts)) * scale_s;
        out.timescale = @intCast(1000000000 / @max(scale_ns, 1));
        if (last_block_ts > first_block_ts) {
            out.duration = @as(f64, @floatFromInt(last_block_ts - first_block_ts)) * scale_s;
            if (default_dur_ns != 0) {
                out.duration += @as(f64, @floatFromInt(default_dur_ns)) / 1000000000.0;
            } else if (block_dur != 0) {
                out.duration += @as(f64, @floatFromInt(block_dur)) * scale_s;
            } else if (last_block_ts > prev_block_ts) {
                out.duration += @as(f64, @floatFromInt(last_block_ts - prev_block_ts)) * scale_s;
            }
        } else if (block_dur != 0) {
            out.duration = @as(f64, @floatFromInt(block_dur)) * scale_s;
        } else if (default_dur_ns != 0) {
            out.duration = @as(f64, @floatFromInt(default_dur_ns)) / 1000000000.0;
        }
        out.found = true;
        return true;
    }
    return false;
}
fn mseParseTiming(d: [*]const u8, len: usize, out: *MseTiming) bool {
    out.* = .{};
    if (len >= 4 and d[0] == 0x1a and d[1] == 0x45 and d[2] == 0xdf and d[3] == 0xa3) {
        return mseWebmTiming(d, len, out);
    }
    if (len >= 8 and (tagEq(d, 4, "ftyp") or tagEq(d, 4, "styp") or tagEq(d, 4, "moof") or tagEq(d, 4, "moov") or tagEq(d, 4, "mdat") or tagEq(d, 4, "sidx"))) {
        return mseMp4Timing(d, len, out);
    }
    if (mseMp4Timing(d, len, out)) return true;
    return mseWebmTiming(d, len, out);
}
export fn if_mse_parse_timing(data: ?[*]const u8, len: usize, timestamp: ?*f64, duration: ?*f64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (len == 0 or len > 268435456) return abi.ERR_INVALID;
    var timing: MseTiming = .{};
    if (!mseParseTiming(d, len, &timing)) return abi.ERR_NOT_FOUND;
    if (timestamp) |t| t.* = timing.timestamp;
    if (duration) |t| t.* = timing.duration;
    return abi.OK;
}
fn mseRememberInit(buffer: *SourceBuffer, d: [*]const u8, len: usize) void {
    var info: Mp4Info = undefined;
    var tracks: [16]Mp4Track = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(Mp4Info));
    _ = c.memset(@ptrCast(&tracks), 0, @sizeOf(@TypeOf(tracks)));
    if (if_mp4_parse(d, len, &info, &tracks, 16) != abi.OK) return;
    for (0..@min(info.track_count, 16)) |ti| {
        if (buffer.init_timescale == 0 and tracks[ti].timescale != 0) {
            buffer.init_timescale = tracks[ti].timescale;
            buffer.init_track_id = @intCast(tracks[ti].track_id);
        }
        if (c.memcmp(&tracks[ti].codec, "avc1", 4) == 0 or c.memcmp(&tracks[ti].codec, "encv", 4) == 0) {
            buffer.dec_video_track_id = @intCast(tracks[ti].track_id);
            if (tracks[ti].timescale != 0) buffer.dec_timescale = tracks[ti].timescale;
            buffer.init_timescale = tracks[ti].timescale;
            buffer.init_track_id = @intCast(tracks[ti].track_id);
            break;
        }
    }
}
export fn if_mse_append_buffer_auto(sb: ?*SourceBuffer, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const buffer = sb orelse return abi.ERR_INVALID;
    if (buffer.magic != source_buffer_magic) return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (len == 0 or len > 268435456) return abi.ERR_INVALID;
    mseRememberInit(buffer, d, len);
    var timing: MseTiming = .{};
    const found = mseParseTiming(d, len, &timing);
    const known_scale = if (buffer.dec_timescale != 0 and timing.track_id == buffer.dec_video_track_id) buffer.dec_timescale else if (buffer.init_timescale != 0 and timing.track_id == buffer.init_track_id) buffer.init_timescale else 0;
    if (found and known_scale != 0 and timing.timescale != 0 and timing.timescale != known_scale) {
        const ratio = @as(f64, @floatFromInt(timing.timescale)) / @as(f64, @floatFromInt(known_scale));
        timing.timestamp *= ratio;
        timing.duration *= ratio;
        timing.timescale = known_scale;
    }
    var timestamp: f64 = 0;
    var duration: f64 = 0;
    if (found and timing.timestamp >= 0) {
        timestamp = timing.timestamp;
    } else if (buffer.segment_len > 0) {
        const last = buffer.segments.?[buffer.segment_len - 1];
        timestamp = last.timestamp + last.duration;
    }
    if (found and timing.duration > 0) duration = timing.duration;
    buffer.updating = true;
    const rc = mseAppendSegment(buffer, d, len, timestamp - buffer.timestamp_offset, duration);
    buffer.updating = false;
    return rc;
}
const mse_stream_magic: u32 = 0x4d535446;
const MseStreamFeeder = struct {
    magic: u32 = 0,
    sb: *SourceBuffer,
    pending: ?[*]u8 = null,
    pending_len: usize = 0,
    pending_cap: usize = 0,
    format: c_int = 0,
    init_done: bool = false,
    appended_segments: usize = 0,
    appended_bytes: u64 = 0,
    finished: bool = false,
};
fn mseStreamDrop(f: *MseStreamFeeder, n: usize) void {
    if (n >= f.pending_len) {
        f.pending_len = 0;
        return;
    }
    _ = c.memmove(f.pending.?, f.pending.? + n, f.pending_len - n);
    f.pending_len -= n;
}
fn mseStreamAppendUnit(f: *MseStreamFeeder, n: usize) c_int {
    const rc = if_mse_append_buffer_auto(f.sb, f.pending.?, n);
    if (rc != abi.OK) return rc;
    f.appended_segments += 1;
    f.appended_bytes += n;
    mseStreamDrop(f, n);
    return abi.OK;
}
const EbmlHead = struct { id: u32, header_len: usize, size: u64, unknown: bool };
fn ebmlHeadAt(d: [*]const u8, len: usize, pos: usize, out: *EbmlHead) c_int {
    if (pos >= len) return 0;
    if (d[pos] == 0) return -1;
    var id: u32 = 0;
    const id_len = ebmlReadId(d, len, pos, &id);
    if (id_len == 0) return 0;
    var size: u64 = 0;
    var unknown = false;
    const size_len = ebmlReadSize(d, len, pos + id_len, &size, &unknown);
    if (size_len == 0) return 0;
    out.* = .{ .id = id, .header_len = id_len + size_len, .size = size, .unknown = unknown };
    return 1;
}
fn ebmlIsSegmentLevel(id: u32) bool {
    return id == 0x1f43b675 or id == 0x1549a966 or id == 0x1654ae6b or id == 0x1c53bb6b or id == 0x114d9b74 or id == 0x1254c367 or id == 0x1043a770 or id == 0x1941a469;
}
fn mseStreamWebmStep(f: *MseStreamFeeder, final: bool) c_int {
    const d = f.pending.?;
    const len = f.pending_len;
    if (!f.init_done) {
        var pos: usize = 0;
        var saw_segment = false;
        while (pos < len) {
            var head: EbmlHead = undefined;
            const st = ebmlHeadAt(d, len, pos, &head);
            if (st < 0) return abi.ERR_PARSE;
            if (st == 0) break;
            if (head.id == 0x1f43b675) {
                if (!saw_segment or pos == 0) return abi.ERR_PARSE;
                const rc = mseStreamAppendUnit(f, pos);
                if (rc != abi.OK) return rc;
                f.init_done = true;
                return 1;
            }
            if (head.id == 0x18538067) {
                saw_segment = true;
                pos += head.header_len;
                continue;
            }
            if (head.unknown) return abi.ERR_PARSE;
            const total = head.header_len + @as(usize, @intCast(@min(head.size, @as(u64, 1) << 62)));
            if (head.size > (1 << 31) or pos + total > len) break;
            pos += total;
        }
        if (final) {
            if (len == 0) return 0;
            if (!saw_segment) return abi.ERR_PARSE;
            const rc = mseStreamAppendUnit(f, len);
            if (rc != abi.OK) return rc;
            f.init_done = true;
            return 1;
        }
        return 0;
    }
    var head: EbmlHead = undefined;
    const st = ebmlHeadAt(d, len, 0, &head);
    if (st < 0) return abi.ERR_PARSE;
    if (st == 0) return if (final) abi.ERR_PARSE else 0;
    if (head.id != 0x1f43b675) {
        if (head.unknown) return abi.ERR_PARSE;
        if (head.size > (1 << 31)) return abi.ERR_PARSE;
        const total = head.header_len + @as(usize, @intCast(head.size));
        if (total > len) return if (final) abi.ERR_PARSE else 0;
        return if (mseStreamAppendUnit(f, total) == abi.OK) 1 else abi.ERR_OOM;
    }
    if (!head.unknown) {
        if (head.size > (1 << 31)) return abi.ERR_PARSE;
        const total = head.header_len + @as(usize, @intCast(head.size));
        if (total > len) return if (final) abi.ERR_PARSE else 0;
        return if (mseStreamAppendUnit(f, total) == abi.OK) 1 else abi.ERR_OOM;
    }
    var pos: usize = head.header_len;
    while (pos < len) {
        var child: EbmlHead = undefined;
        const cst = ebmlHeadAt(d, len, pos, &child);
        if (cst < 0) return abi.ERR_PARSE;
        if (cst == 0) break;
        if (ebmlIsSegmentLevel(child.id)) {
            return if (mseStreamAppendUnit(f, pos) == abi.OK) 1 else abi.ERR_OOM;
        }
        if (child.unknown) return abi.ERR_PARSE;
        if (child.size > (1 << 31)) return abi.ERR_PARSE;
        const total = child.header_len + @as(usize, @intCast(child.size));
        if (pos + total > len) break;
        pos += total;
    }
    if (final) {
        if (pos != len) return abi.ERR_PARSE;
        return if (mseStreamAppendUnit(f, len) == abi.OK) 1 else abi.ERR_OOM;
    }
    return 0;
}
const Mp4BoxHead = struct { size: u64, header_len: usize, to_eof: bool };
fn mp4BoxHeadAt(d: [*]const u8, len: usize, pos: usize, out: *Mp4BoxHead) c_int {
    if (pos + 8 > len) return 0;
    var i: usize = 0;
    while (i < 4) : (i += 1) {
        const ch = d[pos + 4 + i];
        if (ch < 0x20 or ch > 0x7e) return -1;
    }
    const size32 = rd32be(d, pos);
    if (size32 == 1) {
        if (pos + 16 > len) return 0;
        const large = rd64be(d, pos + 8);
        if (large < 16) return -1;
        out.* = .{ .size = large, .header_len = 16, .to_eof = false };
        return 1;
    }
    if (size32 == 0) {
        out.* = .{ .size = 0, .header_len = 8, .to_eof = true };
        return 1;
    }
    if (size32 < 8) return -1;
    out.* = .{ .size = size32, .header_len = 8, .to_eof = false };
    return 1;
}
fn mseStreamMp4Step(f: *MseStreamFeeder, final: bool) c_int {
    const d = f.pending.?;
    const len = f.pending_len;
    var pos: usize = 0;
    var saw_moov = false;
    var saw_moof_at: ?usize = null;
    var saw_mdat_end: ?usize = null;
    while (pos < len) {
        var box: Mp4BoxHead = undefined;
        const st = mp4BoxHeadAt(d, len, pos, &box);
        if (st < 0) return abi.ERR_PARSE;
        if (st == 0) break;
        if (box.to_eof) {
            if (!final) return 0;
            pos = len;
            break;
        }
        if (box.size > (1 << 31)) return abi.ERR_PARSE;
        const total: usize = @intCast(box.size);
        if (pos + total > len) break;
        if (tagEq(d, pos + 4, "moov")) saw_moov = true;
        if (tagEq(d, pos + 4, "moof") and saw_moof_at == null) saw_moof_at = pos;
        if (tagEq(d, pos + 4, "mdat") and saw_moof_at != null and saw_mdat_end == null) saw_mdat_end = pos + total;
        pos += total;
        if (!f.init_done and saw_moof_at != null) break;
        if (f.init_done and saw_mdat_end != null) break;
    }
    if (!f.init_done) {
        if (saw_moof_at) |cut| {
            if (cut == 0) return abi.ERR_PARSE;
            const rc = mseStreamAppendUnit(f, cut);
            if (rc != abi.OK) return rc;
            f.init_done = true;
            return 1;
        }
        if (final) {
            if (pos != len) return abi.ERR_PARSE;
            if (len == 0) return 0;
            const rc = mseStreamAppendUnit(f, len);
            if (rc != abi.OK) return rc;
            f.init_done = true;
            return 1;
        }
        return 0;
    }
    if (saw_mdat_end) |cut| {
        return if (mseStreamAppendUnit(f, cut) == abi.OK) 1 else abi.ERR_OOM;
    }
    if (final) {
        if (pos != len) return abi.ERR_PARSE;
        if (len == 0) return 0;
        return if (mseStreamAppendUnit(f, len) == abi.OK) 1 else abi.ERR_OOM;
    }
    return 0;
}
export fn if_mse_stream_create(sb: ?*SourceBuffer) callconv(.c) ?*MseStreamFeeder {
    const buffer = sb orelse return null;
    if (buffer.magic != source_buffer_magic) return null;
    const raw = c.calloc(1, @sizeOf(MseStreamFeeder)) orelse return null;
    const f: *MseStreamFeeder = @ptrCast(@alignCast(raw));
    f.magic = mse_stream_magic;
    f.sb = buffer;
    return f;
}
export fn if_mse_stream_destroy(f: ?*MseStreamFeeder) callconv(.c) void {
    const feeder = f orelse return;
    if (feeder.magic != mse_stream_magic) return;
    feeder.magic = 0;
    if (feeder.pending) |p| c.free(@ptrCast(p));
    feeder.pending = null;
    feeder.pending_len = 0;
    feeder.pending_cap = 0;
    quarantineFree(@ptrCast(feeder));
}
export fn if_mse_stream_feed(f: ?*MseStreamFeeder, data: ?[*]const u8, len: usize, final: bool) callconv(.c) c_int {
    const feeder = f orelse return abi.ERR_INVALID;
    if (feeder.magic != mse_stream_magic) return abi.ERR_INVALID;
    if (feeder.sb.magic != source_buffer_magic) return abi.ERR_INVALID;
    if (feeder.finished) return abi.ERR_INVALID;
    if (len > 0) {
        const d = data orelse return abi.ERR_INVALID;
        if (len > 134217728 or feeder.pending_len > 134217728 - len) return abi.ERR_INVALID;
        if (feeder.pending_len + len > feeder.pending_cap) {
            var new_cap: usize = if (feeder.pending_cap == 0) 65536 else feeder.pending_cap;
            while (new_cap < feeder.pending_len + len) new_cap *= 2;
            const raw = c.realloc(@ptrCast(feeder.pending), new_cap) orelse return abi.ERR_OOM;
            feeder.pending = @ptrCast(raw);
            feeder.pending_cap = new_cap;
        }
        _ = c.memcpy(feeder.pending.? + feeder.pending_len, d, len);
        feeder.pending_len += len;
    }
    if (feeder.format == 0) {
        if (feeder.pending_len >= 4 and feeder.pending.?[0] == 0x1a and feeder.pending.?[1] == 0x45 and feeder.pending.?[2] == 0xdf and feeder.pending.?[3] == 0xa3) {
            feeder.format = 1;
        } else if (feeder.pending_len >= 8) {
            var box: Mp4BoxHead = undefined;
            const pd = feeder.pending.?;
            const known = tagEq(pd, 4, "ftyp") or tagEq(pd, 4, "styp") or tagEq(pd, 4, "moov") or tagEq(pd, 4, "moof") or tagEq(pd, 4, "mdat") or tagEq(pd, 4, "free") or tagEq(pd, 4, "skip") or tagEq(pd, 4, "sidx") or tagEq(pd, 4, "wide");
            if (!known or mp4BoxHeadAt(pd, feeder.pending_len, 0, &box) < 0) return abi.ERR_UNSUPPORTED;
            feeder.format = 2;
        } else if (final and feeder.pending_len > 0) {
            return abi.ERR_PARSE;
        } else {
            if (final) feeder.finished = true;
            return abi.OK;
        }
    }
    while (feeder.pending_len > 0) {
        const step = if (feeder.format == 1) mseStreamWebmStep(feeder, final) else mseStreamMp4Step(feeder, final);
        if (step < 0) return step;
        if (step == 0) break;
    }
    if (final) {
        if (feeder.pending_len > 0) return abi.ERR_PARSE;
        feeder.finished = true;
    }
    return abi.OK;
}
export fn if_mse_stream_pending(f: ?*const MseStreamFeeder) callconv(.c) usize {
    const feeder = f orelse return 0;
    if (feeder.magic != mse_stream_magic) return 0;
    return feeder.pending_len;
}
export fn if_mse_stream_appended(f: ?*const MseStreamFeeder, segments: ?*usize, bytes: ?*u64) callconv(.c) c_int {
    const feeder = f orelse return abi.ERR_INVALID;
    if (feeder.magic != mse_stream_magic) return abi.ERR_INVALID;
    if (segments) |v| v.* = feeder.appended_segments;
    if (bytes) |v| v.* = feeder.appended_bytes;
    return abi.OK;
}
const Vp9Info = extern struct { keyframe: bool, profile: c_int, show_frame: bool, error_resilient: bool, width: c_int, height: c_int, render_width: c_int, render_height: c_int, bit_depth: c_int, color_space: c_int, subsampling_x: c_int, subsampling_y: c_int, frame_context_idx: c_int, refresh_frame_flags: c_int, intra_only: bool, reset_frame_context: c_int, header_bytes: usize, uncompressed_bytes: usize };
const Vp9Bits = struct {
    data: [*]const u8,
    len: usize,
    bit_pos: usize = 0,
    fn bit(self: *Vp9Bits) u32 {
        if (self.bit_pos >= self.len * 8) return 0;
        const byte = self.data[self.bit_pos / 8];
        const shift: u3 = @intCast(7 - (self.bit_pos % 8));
        self.bit_pos += 1;
        return (byte >> shift) & 1;
    }
    fn bits(self: *Vp9Bits, n: u32) u32 {
        var v: u32 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) v = (v << 1) | self.bit();
        return v;
    }
    fn syncCode(self: *Vp9Bits) bool {
        return self.bits(8) == 0x49 and self.bits(8) == 0x83 and self.bits(8) == 0x42;
    }
};
export fn if_vp9_parse_frame(data: ?[*]const u8, len: usize, info: ?*Vp9Info) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(inf), 0, @sizeOf(Vp9Info));
    if (len < 2) return abi.ERR_PARSE;
    var br = Vp9Bits{ .data = d, .len = len };
    if (br.bits(2) != 2) return abi.ERR_PARSE;
    inf.profile = @intCast(br.bit() | (br.bit() << 1));
    if (inf.profile == 3) _ = br.bit();
    if (br.bit() == 1) {
        _ = br.bits(3);
        inf.show_frame = true;
        inf.uncompressed_bytes = (br.bit_pos + 7) / 8;
        return abi.OK;
    }
    inf.keyframe = br.bit() == 0;
    inf.show_frame = br.bit() == 1;
    inf.error_resilient = br.bit() == 1;
    inf.bit_depth = 8;
    if (inf.keyframe) {
        if (!br.syncCode()) return abi.ERR_PARSE;
        if (inf.profile >= 2) inf.bit_depth = if (br.bit() == 1) 12 else 10;
        inf.color_space = @intCast(br.bits(3));
        if (inf.color_space != 7) {
            if (br.bit() == 1) {
                inf.subsampling_x = 1;
                inf.subsampling_y = 1;
            } else if (inf.profile == 0) {
                inf.subsampling_x = 1;
                inf.subsampling_y = 1;
            } else {
                inf.subsampling_x = @intCast(br.bit());
                inf.subsampling_y = @intCast(br.bit());
                if (inf.subsampling_x == 1 and inf.subsampling_y == 1) _ = br.bit();
            }
        } else {
            inf.subsampling_x = 0;
            inf.subsampling_y = 0;
            if (inf.profile != 1) _ = br.bit();
        }
        inf.width = @intCast(br.bits(16) + 1);
        inf.height = @intCast(br.bits(16) + 1);
        if (br.bit() == 1) {
            inf.render_width = @intCast(br.bits(16) + 1);
            inf.render_height = @intCast(br.bits(16) + 1);
        } else {
            inf.render_width = inf.width;
            inf.render_height = inf.height;
        }
    } else {
        inf.intra_only = if (inf.show_frame) false else br.bit() == 1;
        inf.reset_frame_context = if (inf.error_resilient) 0 else @intCast(br.bits(2));
        if (inf.intra_only) {
            if (!br.syncCode()) return abi.ERR_PARSE;
            if (inf.profile >= 2) inf.bit_depth = if (br.bit() == 1) 12 else 10;
            inf.color_space = @intCast(br.bits(3));
            if (inf.color_space != 7) {
                if (br.bit() == 1) {
                    inf.subsampling_x = 1;
                    inf.subsampling_y = 1;
                } else if (inf.profile == 0) {
                    inf.subsampling_x = 1;
                    inf.subsampling_y = 1;
                } else {
                    inf.subsampling_x = @intCast(br.bit());
                    inf.subsampling_y = @intCast(br.bit());
                    if (inf.subsampling_x == 1 and inf.subsampling_y == 1) _ = br.bit();
                }
            }
            inf.refresh_frame_flags = @intCast(br.bits(8));
            inf.width = @intCast(br.bits(16) + 1);
            inf.height = @intCast(br.bits(16) + 1);
            if (br.bit() == 1) {
                inf.render_width = @intCast(br.bits(16) + 1);
                inf.render_height = @intCast(br.bits(16) + 1);
            } else {
                inf.render_width = inf.width;
                inf.render_height = inf.height;
            }
        } else {
            inf.refresh_frame_flags = @intCast(br.bits(8));
            var ref_idx: usize = 0;
            while (ref_idx < 3) : (ref_idx += 1) {
                _ = br.bits(3);
                _ = br.bit();
            }
            if (br.bit() == 1) {
                inf.width = @intCast(br.bits(16) + 1);
                inf.height = @intCast(br.bits(16) + 1);
            }
            if (br.bit() == 1) {
                inf.render_width = @intCast(br.bits(16) + 1);
                inf.render_height = @intCast(br.bits(16) + 1);
            } else {
                inf.render_width = inf.width;
                inf.render_height = inf.height;
            }
            _ = br.bit();
            _ = br.bit();
        }
    }
    if (!inf.error_resilient) {
        inf.frame_context_idx = @intCast(br.bits(2));
    }
    inf.uncompressed_bytes = (br.bit_pos + 7) / 8;
    if (inf.uncompressed_bytes + 2 <= len) {
        inf.header_bytes = @as(usize, d[inf.uncompressed_bytes]) | (@as(usize, d[inf.uncompressed_bytes + 1]) << 8);
    }
    return abi.OK;
}
const Av1Info = extern struct { obu_type: c_int, extension_flag: bool, has_size_field: bool, temporal_id: c_int, spatial_id: c_int, payload_len: usize, header_len: usize, seq_profile: c_int, still_picture: bool, reduced_still_picture_header: bool, max_frame_width: c_int, max_frame_height: c_int, frame_type: c_int, show_frame: bool, showable_frame: bool };
fn av1Leb128(d: [*]const u8, len: usize, pos: usize, value: *u64) usize {
    var result: u64 = 0;
    var i: usize = 0;
    while (i < 8 and pos + i < len) : (i += 1) {
        const byte = d[pos + i];
        result |= @as(u64, byte & 0x7f) << @intCast(i * 7);
        if ((byte & 0x80) == 0) {
            value.* = result;
            return i + 1;
        }
    }
    return 0;
}
export fn if_av1_parse_obu(data: ?[*]const u8, len: usize, info: ?*Av1Info) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(inf), 0, @sizeOf(Av1Info));
    inf.frame_type = -1;
    if (len < 1) return abi.ERR_PARSE;
    const b0 = d[0];
    if ((b0 & 0x80) != 0) return abi.ERR_PARSE;
    inf.obu_type = @intCast((b0 >> 3) & 0x0f);
    inf.extension_flag = ((b0 >> 2) & 1) == 1;
    inf.has_size_field = ((b0 >> 1) & 1) == 1;
    var pos: usize = 1;
    if (inf.extension_flag) {
        if (pos >= len) return abi.ERR_PARSE;
        inf.temporal_id = @intCast((d[pos] >> 5) & 7);
        inf.spatial_id = @intCast((d[pos] >> 3) & 3);
        pos += 1;
    }
    var payload_len: u64 = len - pos;
    if (inf.has_size_field) {
        const used = av1Leb128(d, len, pos, &payload_len);
        if (used == 0) return abi.ERR_PARSE;
        pos += used;
        if (payload_len > len - pos) return abi.ERR_PARSE;
    }
    inf.header_len = pos;
    inf.payload_len = @intCast(payload_len);
    if (inf.obu_type == 1 and payload_len >= 1) {
        var br = Vp9Bits{ .data = d + pos, .len = @intCast(payload_len) };
        inf.seq_profile = @intCast(br.bits(3));
        inf.still_picture = br.bit() == 1;
        inf.reduced_still_picture_header = br.bit() == 1;
        var decoder_model_info_present = false;
        var initial_display_delay_present = false;
        var buffer_delay_length: u32 = 0;
        if (inf.reduced_still_picture_header) {
            _ = br.bits(5);
        } else {
            const timing_info_present = br.bit() == 1;
            if (timing_info_present) {
                _ = br.bits(32);
                _ = br.bits(32);
                if (br.bit() == 1) {
                    var leading_zeros: u32 = 0;
                    while (leading_zeros < 32 and br.bit() == 0) leading_zeros += 1;
                    if (leading_zeros > 0) _ = br.bits(leading_zeros);
                }
                decoder_model_info_present = br.bit() == 1;
                if (decoder_model_info_present) {
                    buffer_delay_length = br.bits(5) + 1;
                    _ = br.bits(32);
                    _ = br.bits(5);
                    _ = br.bits(5);
                }
            }
            initial_display_delay_present = br.bit() == 1;
            const operating_points = br.bits(5) + 1;
            var op: u32 = 0;
            while (op < operating_points) : (op += 1) {
                _ = br.bits(12);
                const level = br.bits(5);
                if (level > 7) _ = br.bit();
                if (decoder_model_info_present) {
                    if (br.bit() == 1) {
                        _ = br.bits(buffer_delay_length);
                        _ = br.bits(buffer_delay_length);
                        _ = br.bit();
                    }
                }
                if (initial_display_delay_present) {
                    if (br.bit() == 1) _ = br.bits(4);
                }
            }
        }
        const fw_bits = br.bits(4) + 1;
        const fh_bits = br.bits(4) + 1;
        inf.max_frame_width = @intCast(br.bits(fw_bits) + 1);
        inf.max_frame_height = @intCast(br.bits(fh_bits) + 1);
    } else if (inf.obu_type == 6) {
        inf.show_frame = true;
        inf.frame_type = 0;
    }
    return abi.OK;
}
export fn if_av1_next_obu(data: ?[*]const u8, len: usize, offset: usize, next_offset: ?*usize, info: ?*Av1Info) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (offset >= len) return abi.ERR_NOT_FOUND;
    var inf: Av1Info = undefined;
    const rc = if_av1_parse_obu(d + offset, len - offset, &inf);
    if (rc != abi.OK) return rc;
    if (info) |o| o.* = inf;
    if (next_offset) |n| n.* = offset + inf.header_len + inf.payload_len;
    return abi.OK;
}
fn mp4BoxAt(d: [*]const u8, len: usize, pos: usize, end: usize, box_end: *usize, body: *usize) bool {
    if (pos + 8 > end or pos + 8 > len) return false;
    var size: u64 = rd32be(d, pos);
    var hdr: usize = 8;
    if (size == 1) {
        if (pos + 16 > end or pos + 16 > len) return false;
        size = rd64be(d, pos + 8);
        hdr = 16;
    } else if (size == 0) {
        size = end - pos;
    }
    if (size < hdr or size > end - pos or size > len - pos) return false;
    box_end.* = pos + @as(usize, @intCast(size));
    body.* = pos + hdr;
    if (hdr == 16 and tagEq(d, pos + 4, "uuid")) body.* += 16;
    return body.* <= box_end.*;
}
fn mp4FindBox(d: [*]const u8, len: usize, start: usize, end: usize, tag: *const [4]u8, depth: u32, out_off: *usize, out_len: *usize) bool {
    if (depth > 12) return false;
    var pos = start;
    while (pos + 8 <= end) {
        var box_end: usize = 0;
        var body: usize = 0;
        if (!mp4BoxAt(d, len, pos, end, &box_end, &body)) return false;
        if (tagEq(d, pos + 4, tag)) {
            out_off.* = pos;
            out_len.* = box_end - pos;
            return true;
        }
        const container = tagEq(d, pos + 4, "moov") or tagEq(d, pos + 4, "trak") or tagEq(d, pos + 4, "mdia") or tagEq(d, pos + 4, "minf") or tagEq(d, pos + 4, "stbl") or tagEq(d, pos + 4, "edts") or tagEq(d, pos + 4, "dinf") or tagEq(d, pos + 4, "moof") or tagEq(d, pos + 4, "traf") or tagEq(d, pos + 4, "mvex") or tagEq(d, pos + 4, "sinf") or tagEq(d, pos + 4, "schi");
        if (container) {
            if (mp4FindBox(d, len, body, box_end, tag, depth + 1, out_off, out_len)) return true;
        } else if (tagEq(d, pos + 4, "stsd") and body + 8 <= box_end) {
            if (mp4FindBox(d, len, body + 8, box_end, tag, depth + 1, out_off, out_len)) return true;
        } else if ((tagEq(d, pos + 4, "avc1") or tagEq(d, pos + 4, "encv") or tagEq(d, pos + 4, "hvc1") or tagEq(d, pos + 4, "hev1")) and pos + 86 <= box_end) {
            if (mp4FindBox(d, len, pos + 86, box_end, tag, depth + 1, out_off, out_len)) return true;
        } else if ((tagEq(d, pos + 4, "mp4a") or tagEq(d, pos + 4, "enca")) and pos + 36 <= box_end) {
            if (mp4FindBox(d, len, pos + 36, box_end, tag, depth + 1, out_off, out_len)) return true;
        }
        pos = box_end;
    }
    return false;
}
fn mp4H264Config(d: [*]const u8, len: usize, state: *H264StreamState) bool {
    var off: usize = 0;
    var blen: usize = 0;
    if (!mp4FindBox(d, len, 0, len, "avcC", 0, &off, &blen)) return false;
    var box_end: usize = 0;
    var body: usize = 0;
    if (!mp4BoxAt(d, len, off, len, &box_end, &body)) return false;
    if (body + 7 > box_end) return false;
    state.length_size = (d[body + 4] & 3) + 1;
    var pos = body + 5;
    const num_sps = d[pos] & 31;
    pos += 1;
    var i: usize = 0;
    while (i < num_sps) : (i += 1) {
        if (pos + 2 > box_end) return false;
        const nlen = rd16be(d, pos);
        pos += 2;
        if (nlen == 0 or pos + nlen > box_end) return false;
        if (i == 0 and if_h264_parse_sps(d + pos, nlen, &state.sps) == abi.OK) state.have_sps = true;
        pos += nlen;
    }
    if (pos >= box_end) return state.have_sps;
    const num_pps = d[pos];
    pos += 1;
    i = 0;
    while (i < num_pps) : (i += 1) {
        if (pos + 2 > box_end) return false;
        const nlen = rd16be(d, pos);
        pos += 2;
        if (nlen == 0 or pos + nlen > box_end) return false;
        if (i == 0 and if_h264_parse_pps(d + pos, nlen, &state.pps) == abi.OK) state.have_pps = true;
        pos += nlen;
    }
    return state.have_sps and state.have_pps;
}
fn mp4TrackTimescale(d: [*]const u8, len: usize) u32 {
    var off: usize = 0;
    var blen: usize = 0;
    if (!mp4FindBox(d, len, 0, len, "mdhd", 0, &off, &blen)) return 0;
    var box_end: usize = 0;
    var body: usize = 0;
    if (!mp4BoxAt(d, len, off, len, &box_end, &body)) return 0;
    if (body + 20 > box_end) return 0;
    if (d[body] == 1) {
        if (body + 32 > box_end) return 0;
        return rd32be(d, body + 20);
    }
    return rd32be(d, body + 12);
}
fn mp4TrexDefaults(d: [*]const u8, len: usize, def_dur: *u32, def_size: *u32) void {
    var off: usize = 0;
    var blen: usize = 0;
    if (!mp4FindBox(d, len, 0, len, "trex", 0, &off, &blen)) return;
    var box_end: usize = 0;
    var body: usize = 0;
    if (!mp4BoxAt(d, len, off, len, &box_end, &body)) return;
    if (body + 24 > box_end) return;
    def_dur.* = rd32be(d, body + 12);
    def_size.* = rd32be(d, body + 16);
}
fn h264DupFrame(src: *const H264Frame, sps: *const H264Sps, dst: *H264Frame) bool {
    _ = c.memset(@ptrCast(dst), 0, @sizeOf(H264Frame));
    const y_stride: usize = @intCast(sps.width_mbs * 16);
    const y_h: usize = @intCast(sps.height_mbs * 16);
    const c_stride: usize = @intCast(sps.width_mbs * 8);
    const c_h: usize = @intCast(sps.height_mbs * 8);
    const y = abi.allocBytes(y_stride * y_h) orelse return false;
    const u = abi.allocBytes(c_stride * c_h) orelse {
        c.free(@ptrCast(y));
        return false;
    };
    const v = abi.allocBytes(c_stride * c_h) orelse {
        c.free(@ptrCast(y));
        c.free(@ptrCast(u));
        return false;
    };
    _ = c.memcpy(y, src.y, y_stride * y_h);
    _ = c.memcpy(u, src.u, c_stride * c_h);
    _ = c.memcpy(v, src.v, c_stride * c_h);
    dst.* = src.*;
    dst.y = y;
    dst.u = u;
    dst.v = v;
    return true;
}
fn h264DpbFreeEntry(entry: *H264DpbEntry) void {
    if (entry.owned) if_h264_frame_free(&entry.frame);
    if (entry.col) |col| c.free(@ptrCast(col));
    entry.col = null;
    entry.col_w = 0;
    entry.col_h = 0;
    entry.used = false;
    entry.owned = false;
}
fn h264DpbClear(state: *H264StreamState) void {
    for (0..16) |i| h264DpbFreeEntry(&state.dpb[i]);
}
fn h264StreamStateClear(state: *H264StreamState) void {
    h264DpbClear(state);
    if (state.ref_owned) if_h264_frame_free(&state.ref);
    state.have_ref = false;
    state.ref_owned = false;
}
fn h264UnwrapFrameNum(state: *H264StreamState, frame_num: i32) i32 {
    if (!state.have_prev_pic) return frame_num;
    const max_fn: i32 = @as(i32, 1) << @intCast(@max(0, @min(16, state.sps.log2_max_frame_num)));
    var best = frame_num;
    var best_diff: i32 = 0x7fffffff;
    var k: i32 = -2;
    while (k <= 2) : (k += 1) {
        const cand = frame_num + k * max_fn;
        const diff = if (cand >= state.prev_frame_num) cand - state.prev_frame_num else state.prev_frame_num - cand;
        if (diff < best_diff) {
            best_diff = diff;
            best = cand;
        }
    }
    return best;
}
fn h264CalcPoc(state: *H264StreamState, slice: *const H264Slice, nal_ref: i32, nal_type: i32, frame_num_unwrapped: i32) i32 {
    if (state.sps.pic_order_cnt_type == 0 and slice.pic_order_cnt_lsb >= 0) {
        if (nal_type == 5 or !state.have_prev_pic) return slice.pic_order_cnt_lsb;
        const max_lsb: i32 = @as(i32, 1) << @intCast(@max(0, @min(16, state.sps.log2_max_pic_order_cnt)));
        var msb = state.prev_poc_msb;
        if (slice.pic_order_cnt_lsb < state.prev_poc_lsb and state.prev_poc_lsb - slice.pic_order_cnt_lsb >= @divTrunc(max_lsb, 2)) {
            msb = state.prev_poc_msb + max_lsb;
        } else if (slice.pic_order_cnt_lsb > state.prev_poc_lsb and slice.pic_order_cnt_lsb - state.prev_poc_lsb > @divTrunc(max_lsb, 2)) {
            msb = state.prev_poc_msb - max_lsb;
        }
        return msb + slice.pic_order_cnt_lsb;
    }
    if (nal_ref == 0) return frame_num_unwrapped * 2 - 1;
    return frame_num_unwrapped * 2;
}
fn h264RefListSort(state: *H264StreamState, list: *[32]i32, count: *usize, cur_poc: i32, slice_type_mod: i32, list_idx: usize) void {
    count.* = 0;
    var short_idx: [16]i32 = @splat(-1);
    var short_count: usize = 0;
    var long_idx: [16]i32 = @splat(-1);
    var long_count: usize = 0;
    for (0..16) |i| {
        if (!state.dpb[i].used) continue;
        if (state.dpb[i].long_term) {
            long_idx[long_count] = @intCast(i);
            long_count += 1;
        } else {
            short_idx[short_count] = @intCast(i);
            short_count += 1;
        }
    }
    var a: usize = 0;
    while (a < long_count) : (a += 1) {
        var b = a + 1;
        while (b < long_count) : (b += 1) {
            if (state.dpb[@intCast(long_idx[b])].long_term_idx < state.dpb[@intCast(long_idx[a])].long_term_idx) {
                const tmp = long_idx[a];
                long_idx[a] = long_idx[b];
                long_idx[b] = tmp;
            }
        }
    }
    if (slice_type_mod == 1) {
        var past: [16]i32 = @splat(-1);
        var past_count: usize = 0;
        var future: [16]i32 = @splat(-1);
        var future_count: usize = 0;
        for (0..short_count) |i| {
            if (state.dpb[@intCast(short_idx[i])].poc < cur_poc) {
                past[past_count] = short_idx[i];
                past_count += 1;
            } else {
                future[future_count] = short_idx[i];
                future_count += 1;
            }
        }
        a = 0;
        while (a < past_count) : (a += 1) {
            var b = a + 1;
            while (b < past_count) : (b += 1) {
                if (state.dpb[@intCast(past[b])].poc > state.dpb[@intCast(past[a])].poc) {
                    const tmp = past[a];
                    past[a] = past[b];
                    past[b] = tmp;
                }
            }
        }
        a = 0;
        while (a < future_count) : (a += 1) {
            var b = a + 1;
            while (b < future_count) : (b += 1) {
                if (state.dpb[@intCast(future[b])].poc < state.dpb[@intCast(future[a])].poc) {
                    const tmp = future[a];
                    future[a] = future[b];
                    future[b] = tmp;
                }
            }
        }
        if (list_idx == 0) {
            for (0..past_count) |i| {
                list[count.*] = past[i];
                count.* += 1;
            }
            for (0..future_count) |i| {
                list[count.*] = future[i];
                count.* += 1;
            }
        } else {
            for (0..future_count) |i| {
                list[count.*] = future[i];
                count.* += 1;
            }
            for (0..past_count) |i| {
                list[count.*] = past[i];
                count.* += 1;
            }
        }
    } else {
        a = 0;
        while (a < short_count) : (a += 1) {
            var b = a + 1;
            while (b < short_count) : (b += 1) {
                if (state.dpb[@intCast(short_idx[b])].frame_num > state.dpb[@intCast(short_idx[a])].frame_num) {
                    const tmp = short_idx[a];
                    short_idx[a] = short_idx[b];
                    short_idx[b] = tmp;
                }
            }
        }
        for (0..short_count) |i| {
            list[count.*] = short_idx[i];
            count.* += 1;
        }
    }
    for (0..long_count) |i| {
        if (count.* < 32) {
            list[count.*] = long_idx[i];
            count.* += 1;
        }
    }
}
fn h264ApplyRefMods(state: *H264StreamState, list: *[32]i32, count: usize, list_idx: usize, cur_frame_num: i32) void {
    if (slice_ref_mod_count[list_idx] == 0 or count == 0) return;
    const max_fn: i32 = @as(i32, 1) << @intCast(@max(0, @min(16, state.sps.log2_max_frame_num)));
    var pic_num_pred = cur_frame_num;
    var ref_idx: usize = 0;
    for (0..slice_ref_mod_count[list_idx]) |mi| {
        if (ref_idx >= count) break;
        const mod_idc = slice_ref_mods[list_idx][mi][0];
        const mod_val = slice_ref_mods[list_idx][mi][1];
        var found: i32 = -1;
        if (mod_idc == 0 or mod_idc == 1) {
            const abs_diff = mod_val + 1;
            if (mod_idc == 0) {
                pic_num_pred -= abs_diff;
            } else {
                pic_num_pred += abs_diff;
            }
            while (pic_num_pred <= cur_frame_num - 1 - max_fn) pic_num_pred += max_fn;
            while (pic_num_pred > cur_frame_num - 1) pic_num_pred -= max_fn;
            for (0..16) |i| {
                if (state.dpb[i].used and !state.dpb[i].long_term and state.dpb[i].frame_num == pic_num_pred) found = @intCast(i);
            }
        } else if (mod_idc == 2) {
            for (0..16) |i| {
                if (state.dpb[i].used and state.dpb[i].long_term and state.dpb[i].long_term_idx == mod_val) found = @intCast(i);
            }
        }
        if (found < 0) continue;
        var i = count - 1;
        while (i > ref_idx) : (i -= 1) list[i] = list[i - 1];
        list[ref_idx] = found;
        ref_idx += 1;
        var j = ref_idx;
        while (j < count) : (j += 1) {
            if (list[j] == found) {
                var k = j;
                while (k + 1 < count) : (k += 1) list[k] = list[k + 1];
                if (count >= 2) list[count - 1] = list[count - 2];
                break;
            }
        }
    }
}
fn h264PadRefList(list: *[32]i32, count: *usize, want: usize) void {
    if (count.* == 0) return;
    const target = @min(want, 32);
    while (count.* < target) {
        list[count.*] = list[count.* - 1];
        count.* += 1;
    }
}
fn h264DpbInsert(state: *H264StreamState, frame: H264Frame, poc: i32, frame_num: i32, nal_ref: i32, long_term: bool, long_term_idx: i32) void {
    var slot: ?usize = null;
    for (0..16) |i| {
        if (!state.dpb[i].used) {
            slot = i;
            break;
        }
    }
    if (slot == null) {
        var oldest: usize = 0;
        var oldest_fn: i32 = 0x7fffffff;
        for (0..16) |i| {
            if (state.dpb[i].used and !state.dpb[i].long_term and state.dpb[i].frame_num < oldest_fn) {
                oldest_fn = state.dpb[i].frame_num;
                oldest = i;
            }
        }
        h264DpbFreeEntry(&state.dpb[oldest]);
        slot = oldest;
    }
    state.dpb[slot.?] = .{ .frame = frame, .poc = poc, .frame_num = frame_num, .nal_ref = nal_ref, .long_term = long_term, .long_term_idx = long_term_idx, .used = true, .owned = true, .col = saved_col, .col_w = saved_col_w, .col_h = saved_col_h };
    saved_col = null;
    saved_col_w = 0;
    saved_col_h = 0;
}
fn h264DpbMark(state: *H264StreamState, frame: H264Frame, poc: i32, frame_num: i32, nal_ref: i32, nal_type: i32) void {
    if (nal_type == 5) {
        h264DpbClear(state);
        if (nal_ref != 0) h264DpbInsert(state, frame, poc, frame_num, nal_ref, slice_idr_long_term, if (slice_idr_long_term) 0 else -1);
        return;
    }
    if (nal_ref == 0) return;
    var cur_long_term = false;
    var cur_long_term_idx: i32 = -1;
    var clear_all = false;
    if (slice_mmco_count > 0) {
        for (0..slice_mmco_count) |mi| {
            const mmco = slice_mmcos[mi][0];
            const arg0 = slice_mmcos[mi][1];
            const arg1 = slice_mmcos[mi][2];
            if (mmco == 1) {
                const target = frame_num - (arg0 + 1);
                for (0..16) |i| {
                    if (state.dpb[i].used and !state.dpb[i].long_term and state.dpb[i].frame_num == target) h264DpbFreeEntry(&state.dpb[i]);
                }
            } else if (mmco == 2) {
                for (0..16) |i| {
                    if (state.dpb[i].used and state.dpb[i].long_term and state.dpb[i].long_term_idx == arg0) h264DpbFreeEntry(&state.dpb[i]);
                }
            } else if (mmco == 3) {
                const target = frame_num - (arg0 + 1);
                for (0..16) |i| {
                    if (state.dpb[i].used and state.dpb[i].long_term and state.dpb[i].long_term_idx == arg1) h264DpbFreeEntry(&state.dpb[i]);
                }
                for (0..16) |i| {
                    if (state.dpb[i].used and !state.dpb[i].long_term and state.dpb[i].frame_num == target) {
                        state.dpb[i].long_term = true;
                        state.dpb[i].long_term_idx = arg1;
                    }
                }
            } else if (mmco == 4) {
                for (0..16) |i| {
                    if (state.dpb[i].used and state.dpb[i].long_term and state.dpb[i].long_term_idx >= arg0) h264DpbFreeEntry(&state.dpb[i]);
                }
            } else if (mmco == 5) {
                clear_all = true;
            } else if (mmco == 6) {
                cur_long_term = true;
                cur_long_term_idx = arg0;
                for (0..16) |i| {
                    if (state.dpb[i].used and state.dpb[i].long_term and state.dpb[i].long_term_idx == arg0) h264DpbFreeEntry(&state.dpb[i]);
                }
            }
        }
    } else {
        const max_ref: usize = @intCast(@max(1, @min(16, state.sps.max_num_ref_frames)));
        var ref_count: usize = 0;
        for (0..16) |i| {
            if (state.dpb[i].used) ref_count += 1;
        }
        while (ref_count >= max_ref) {
            var oldest: ?usize = null;
            var oldest_fn: i32 = 0x7fffffff;
            for (0..16) |i| {
                if (state.dpb[i].used and !state.dpb[i].long_term and state.dpb[i].frame_num < oldest_fn) {
                    oldest_fn = state.dpb[i].frame_num;
                    oldest = i;
                }
            }
            if (oldest == null) break;
            h264DpbFreeEntry(&state.dpb[oldest.?]);
            ref_count -= 1;
        }
    }
    if (clear_all) h264DpbClear(state);
    h264DpbInsert(state, frame, poc, if (clear_all) 0 else frame_num, nal_ref, cur_long_term, cur_long_term_idx);
}
fn h264DecodeSample(state: *H264StreamState, sample: [*]const u8, sample_len: usize, out: *H264Frame, err: ?[*]u8, errcap: usize) c_int {
    var pos: usize = 0;
    var decoded_any = false;
    var last_frame: ?H264Frame = null;
    while (pos < sample_len) {
        var nal_off: usize = 0;
        var nal_len: usize = 0;
        var next: usize = 0;
        var nal_type: c_int = 0;
        var nal_ref: c_int = 0;
        const ls: c_int = if (state.length_size == 1 or state.length_size == 2 or state.length_size == 4) @intCast(state.length_size) else 0;
        const rc = if_h264_next_nal(sample, sample_len, pos, ls, &nal_type, &nal_ref, &nal_off, &nal_len, &next);
        if (rc != abi.OK) {
            if (decoded_any) break;
            abi.setErr(err, errcap, "h264 sample nal parse failed");
            return abi.ERR_PARSE;
        }
        if (nal_type == 7) {
            if (if_h264_parse_sps(sample + nal_off, nal_len, &state.sps) == abi.OK) state.have_sps = true;
        } else if (nal_type == 8) {
            if (if_h264_parse_pps(sample + nal_off, nal_len, &state.pps) == abi.OK) state.have_pps = true;
        } else if (nal_type == 1 or nal_type == 5) {
            if (!state.have_sps or !state.have_pps) {
                abi.setErr(err, errcap, "h264 sps/pps missing");
                return abi.ERR_NOT_FOUND;
            }
            var slice: H264Slice = undefined;
            _ = c.memset(@ptrCast(&slice), 0, @sizeOf(H264Slice));
            if (if_h264_parse_slice_header(sample + nal_off, nal_len, &state.sps, &state.pps, &slice) != abi.OK) {
                abi.setErr(err, errcap, "slice header parse failed");
                return abi.ERR_PARSE;
            }
            const slice_type_mod = @mod(slice.slice_type, 5);
            const frame_num = h264UnwrapFrameNum(state, slice.frame_num);
            const poc = h264CalcPoc(state, &slice, nal_ref, nal_type, frame_num);
            var list_idx: [2][32]i32 = @splat(@splat(-1));
            var list_count: [2]usize = @splat(0);
            const want_l0: usize = @intCast(@max(0, @min(32, slice.num_ref_idx_l0)));
            const want_l1: usize = @intCast(@max(0, @min(32, slice.num_ref_idx_l1)));
            if (slice_type_mod == 0 or slice_type_mod == 3) {
                h264RefListSort(state, &list_idx[0], &list_count[0], poc, slice_type_mod, 0);
                h264PadRefList(&list_idx[0], &list_count[0], want_l0);
                h264ApplyRefMods(state, &list_idx[0], list_count[0], 0, frame_num);
            } else if (slice_type_mod == 1) {
                h264RefListSort(state, &list_idx[0], &list_count[0], poc, slice_type_mod, 0);
                h264RefListSort(state, &list_idx[1], &list_count[1], poc, slice_type_mod, 1);
                h264PadRefList(&list_idx[0], &list_count[0], want_l0);
                h264PadRefList(&list_idx[1], &list_count[1], want_l1);
                if (list_count[0] > 1 and list_count[1] > 1) {
                    var same = list_count[0] == list_count[1];
                    if (same) {
                        for (0..list_count[0]) |i| {
                            if (list_idx[0][i] != list_idx[1][i]) same = false;
                        }
                    }
                    if (same) {
                        const tmp = list_idx[1][0];
                        list_idx[1][0] = list_idx[1][1];
                        list_idx[1][1] = tmp;
                    }
                }
                h264ApplyRefMods(state, &list_idx[0], list_count[0], 0, frame_num);
                h264ApplyRefMods(state, &list_idx[1], list_count[1], 1, frame_num);
            }
            pending_col = null;
            pending_col_w = 0;
            pending_col_h = 0;
            pending_col_poc = 0;
            if (slice_type_mod == 1 and list_count[1] > 0 and list_idx[1][0] >= 0) {
                const col_entry = &state.dpb[@intCast(list_idx[1][0])];
                if (col_entry.col) |col| {
                    pending_col = col;
                    pending_col_w = col_entry.col_w;
                    pending_col_h = col_entry.col_h;
                    pending_col_poc = col_entry.poc;
                }
            }
            var refs_l0: [32]?*const H264Frame = @splat(null);
            var refs_l1: [32]?*const H264Frame = @splat(null);
            var poc_l0: [32]i32 = @splat(0);
            var poc_l1: [32]i32 = @splat(0);
            const num_l0: usize = @intCast(@max(0, @min(32, slice.num_ref_idx_l0)));
            const num_l1: usize = @intCast(@max(0, @min(32, slice.num_ref_idx_l1)));
            for (0..num_l0) |i| {
                if (i < list_count[0] and list_idx[0][i] >= 0) {
                    const entry = &state.dpb[@intCast(list_idx[0][i])];
                    refs_l0[i] = &entry.frame;
                    poc_l0[i] = entry.poc;
                } else if (state.have_ref) {
                    refs_l0[i] = &state.ref;
                    poc_l0[i] = poc - 2;
                }
            }
            for (0..num_l1) |i| {
                if (i < list_count[1] and list_idx[1][i] >= 0) {
                    const entry = &state.dpb[@intCast(list_idx[1][i])];
                    refs_l1[i] = &entry.frame;
                    poc_l1[i] = entry.poc;
                } else if (state.have_ref) {
                    refs_l1[i] = &state.ref;
                    poc_l1[i] = poc + 2;
                }
            }
            var frame: H264Frame = undefined;
            const drc = h264DecodeSliceRefs(sample + nal_off, nal_len, &state.sps, &state.pps, &refs_l0, num_l0, &refs_l1, num_l1, &poc_l0, &poc_l1, poc, &frame, err, errcap);
            pending_col = null;
            if (drc != abi.OK) {
                if (saved_col) |col| c.free(@ptrCast(col));
                saved_col = null;
                return drc;
            }
            last_frame = frame;
            state.ref = frame;
            state.have_ref = true;
            state.ref_owned = false;
            if (nal_ref != 0) {
                h264DpbMark(state, frame, poc, frame_num, nal_ref, nal_type);
                state.prev_frame_num = frame_num;
                if (state.sps.pic_order_cnt_type == 0 and slice.pic_order_cnt_lsb >= 0) {
                    state.prev_poc_lsb = slice.pic_order_cnt_lsb;
                    state.prev_poc_msb = poc - slice.pic_order_cnt_lsb;
                }
                state.have_prev_pic = true;
            } else {
                if (saved_col) |col| c.free(@ptrCast(col));
                saved_col = null;
                var owned = frame;
                if (!h264DupFrame(&frame, &state.sps, out)) {
                    if_h264_frame_free(&owned);
                    return abi.ERR_OOM;
                }
                if_h264_frame_free(&owned);
                decoded_any = true;
                if (next <= pos) break;
                pos = next;
                continue;
            }
            decoded_any = true;
        }
        if (next <= pos) break;
        pos = next;
    }
    if (!decoded_any or last_frame == null) {
        abi.setErr(err, errcap, "h264 sample has no slice");
        return abi.ERR_NOT_FOUND;
    }
    if (out.y == null) {
        if (!h264DupFrame(&last_frame.?, &state.sps, out)) return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_mp4_h264_config(data: ?[*]const u8, len: usize, sps: ?*H264Sps, pps: ?*H264Pps, length_size: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    var state = H264StreamState{};
    if (!mp4H264Config(d, len, &state)) return abi.ERR_NOT_FOUND;
    if (sps) |o| o.* = state.sps;
    if (pps) |o| o.* = state.pps;
    if (length_size) |o| o.* = state.length_size;
    return abi.OK;
}
export fn if_mp4_decode_h264_sample(data: ?[*]const u8, len: usize, track_index: usize, sample_index: usize, ref0: ?*const H264Frame, out: ?*H264Frame, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var state = H264StreamState{};
    if (!mp4H264Config(d, len, &state)) {
        abi.setErr(err, errcap, "avcC not found");
        return abi.ERR_NOT_FOUND;
    }
    if (ref0) |r| {
        state.ref = r.*;
        state.have_ref = r.y != null;
        state.ref_owned = false;
        if (r.y != null) {
            state.dpb[0] = .{ .frame = r.*, .poc = -2, .frame_num = -1, .nal_ref = 1, .used = true, .owned = false };
            state.prev_frame_num = -1;
            state.have_prev_pic = true;
        }
    }
    var sample: ?[*]const u8 = null;
    var sample_len: usize = 0;
    var pts: u64 = 0;
    const rc = if_mp4_sample(d, len, track_index, sample_index, &sample, &sample_len, &pts);
    if (rc != abi.OK) return rc;
    const drc = h264DecodeSample(&state, sample.?, sample_len, o, err, errcap);
    h264StreamStateClear(&state);
    return drc;
}
const FragSample = struct { off: usize = 0, len: usize = 0, duration: u32 = 0, decode_time: u64 = 0, count: usize = 0 };
fn mp4FragSample(d: [*]const u8, len: usize, index: usize, def_dur: u32, def_size: u32, result: *FragSample) bool {
    return mp4FragSampleForTrack(d, len, index, def_dur, def_size, 0, result);
}
fn mp4FragSampleForTrack(d: [*]const u8, len: usize, index: usize, def_dur: u32, def_size: u32, known_track_id: u32, result: *FragSample) bool {
    var video_track_id: u32 = known_track_id;
    var info: Mp4Info = undefined;
    var tracks: [16]Mp4Track = undefined;
    if (if_mp4_parse(d, len, &info, &tracks, 16) == abi.OK) {
        for (0..@min(info.track_count, 16)) |ti| {
            if (c.memcmp(&tracks[ti].codec, "avc1", 4) == 0 or c.memcmp(&tracks[ti].codec, "encv", 4) == 0) {
                video_track_id = @intCast(tracks[ti].track_id);
                break;
            }
        }
    }
    var remaining = index;
    var total: usize = 0;
    var found = false;
    var moof_search: usize = 0;
    while (moof_search < len) {
        var moof_off: usize = 0;
        var moof_len: usize = 0;
        if (!mp4FindBox(d, len, moof_search, len, "moof", 0, &moof_off, &moof_len)) break;
        const moof_end = moof_off + moof_len;
        moof_search = moof_end;
        var traf_search = moof_off + 8;
        while (traf_search < moof_end) {
            var traf_off: usize = 0;
            var traf_len: usize = 0;
            if (!mp4FindBox(d, len, traf_search, moof_end, "traf", 0, &traf_off, &traf_len)) break;
            const traf_end = traf_off + traf_len;
            traf_search = traf_end;
            var base_offset: u64 = moof_off;
            var have_base = false;
            var frag_def_dur = def_dur;
            var frag_def_size = def_size;
            var track_id: u32 = 0;
            var tfhd_off: usize = 0;
            var tfhd_len: usize = 0;
            if (mp4FindBox(d, len, traf_off, traf_end, "tfhd", 0, &tfhd_off, &tfhd_len)) {
                var box_end: usize = 0;
                var body: usize = 0;
                if (mp4BoxAt(d, len, tfhd_off, traf_end, &box_end, &body) and body + 8 <= box_end) {
                    const flags = rd32be(d, body) & 0xffffff;
                    track_id = rd32be(d, body + 4);
                    var pos = body + 8;
                    if ((flags & 0x000001) != 0) {
                        if (pos + 8 > box_end) return false;
                        base_offset = rd64be(d, pos);
                        have_base = true;
                        pos += 8;
                    }
                    if ((flags & 0x000002) != 0) pos += 4;
                    if ((flags & 0x000008) != 0) {
                        if (pos + 4 > box_end) return false;
                        frag_def_dur = rd32be(d, pos);
                        pos += 4;
                    }
                    if ((flags & 0x000010) != 0) {
                        if (pos + 4 > box_end) return false;
                        frag_def_size = rd32be(d, pos);
                        pos += 4;
                    }
                }
            }
            if (video_track_id != 0 and track_id != 0 and track_id != video_track_id) continue;
            var decode_time: u64 = 0;
            var tfdt_off: usize = 0;
            var tfdt_len: usize = 0;
            if (mp4FindBox(d, len, traf_off, traf_end, "tfdt", 0, &tfdt_off, &tfdt_len)) {
                var box_end: usize = 0;
                var body: usize = 0;
                if (mp4BoxAt(d, len, tfdt_off, traf_end, &box_end, &body) and body + 4 <= box_end) {
                    if (d[body] == 1) {
                        if (body + 12 <= box_end) decode_time = rd64be(d, body + 4);
                    } else if (body + 8 <= box_end) {
                        decode_time = rd32be(d, body + 4);
                    }
                }
            }
            var trun_search = traf_off + 8;
            while (trun_search < traf_end) {
                var trun_off: usize = 0;
                var trun_len: usize = 0;
                if (!mp4FindBox(d, len, trun_search, traf_end, "trun", 0, &trun_off, &trun_len)) break;
                const trun_end = trun_off + trun_len;
                trun_search = trun_end;
                var box_end: usize = 0;
                var body: usize = 0;
                if (!mp4BoxAt(d, len, trun_off, traf_end, &box_end, &body)) return false;
                if (body + 8 > box_end) return false;
                const flags = rd32be(d, body) & 0xffffff;
                const count = rd32be(d, body + 4);
                total += count;
                if (found) continue;
                if (remaining >= count) {
                    remaining -= count;
                    continue;
                }
                var pos = body + 8;
                var data_offset: i64 = 0;
                var have_data_offset = false;
                if ((flags & 0x000001) != 0) {
                    if (pos + 4 > box_end) return false;
                    data_offset = @as(i32, @bitCast(rd32be(d, pos)));
                    have_data_offset = true;
                    pos += 4;
                }
                if ((flags & 0x000004) != 0) pos += 4;
                var sample_pos: u64 = undefined;
                if (have_data_offset) {
                    sample_pos = @intCast(@as(i64, @intCast(base_offset)) + data_offset);
                } else if (have_base) {
                    sample_pos = base_offset;
                } else {
                    sample_pos = moof_end;
                    var mdat_off: usize = 0;
                    var mdat_len: usize = 0;
                    if (mp4FindBox(d, len, moof_end, len, "mdat", 0, &mdat_off, &mdat_len)) {
                        var mdat_end: usize = 0;
                        var mdat_body: usize = 0;
                        if (mp4BoxAt(d, len, mdat_off, len, &mdat_end, &mdat_body)) sample_pos = mdat_body;
                    }
                }
                var i: usize = 0;
                while (i <= remaining) : (i += 1) {
                    var dur = frag_def_dur;
                    var size = frag_def_size;
                    if ((flags & 0x000100) != 0) {
                        if (pos + 4 > box_end) return false;
                        dur = rd32be(d, pos);
                        pos += 4;
                    }
                    if ((flags & 0x000200) != 0) {
                        if (pos + 4 > box_end) return false;
                        size = rd32be(d, pos);
                        pos += 4;
                    }
                    if ((flags & 0x000400) != 0) pos += 4;
                    if ((flags & 0x000800) != 0) pos += 4;
                    if (pos > box_end) return false;
                    if (i == remaining) {
                        if (size == 0 or sample_pos + size > len) return false;
                        result.off = @intCast(sample_pos);
                        result.len = size;
                        result.duration = dur;
                        result.decode_time = decode_time;
                        found = true;
                        break;
                    }
                    sample_pos += size;
                    decode_time += dur;
                }
            }
        }
    }
    if (!found) return false;
    result.count = total;
    return true;
}
export fn if_mse_decode_next_h264(sb: ?*SourceBuffer, out: ?*H264Frame, timestamp: ?*f64, duration: ?*f64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const buffer = sb orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (buffer.magic != source_buffer_magic) return abi.ERR_INVALID;
    if (buffer.segments == null) return abi.ERR_NOT_FOUND;
    while (buffer.dec_segment < buffer.segment_len) {
        const segment = buffer.segments.?[buffer.dec_segment];
        const d = segment.data orelse {
            buffer.dec_segment += 1;
            buffer.dec_sample = 0;
            continue;
        };
        _ = mp4H264Config(d, segment.len, &buffer.dec);
        const ts = mp4TrackTimescale(d, segment.len);
        if (ts != 0) buffer.dec_timescale = ts;
        mp4TrexDefaults(d, segment.len, &buffer.dec_default_duration, &buffer.dec_default_size);
        var frag = FragSample{};
        if (mp4FragSampleForTrack(d, segment.len, buffer.dec_sample, buffer.dec_default_duration, buffer.dec_default_size, buffer.dec_video_track_id, &frag)) {
            const rc = h264DecodeSample(&buffer.dec, d + frag.off, frag.len, o, err, errcap);
            buffer.dec_sample += 1;
            if (buffer.dec_sample >= frag.count) {
                buffer.dec_segment += 1;
                buffer.dec_sample = 0;
            }
            if (rc != abi.OK) return rc;
            var frame_ts = segment.timestamp;
            if (buffer.dec_timescale != 0 and frag.decode_time != 0) {
                const frag_ts = @as(f64, @floatFromInt(frag.decode_time)) / @as(f64, @floatFromInt(buffer.dec_timescale));
                if (frag_ts > frame_ts) frame_ts = frag_ts;
            }
            if (mseInRemoved(buffer, frame_ts)) {
                if_h264_frame_free(o);
                continue;
            }
            if (timestamp) |t| t.* = frame_ts;
            if (duration) |t| t.* = if (buffer.dec_timescale != 0 and frag.duration != 0) @as(f64, @floatFromInt(frag.duration)) / @as(f64, @floatFromInt(buffer.dec_timescale)) else 0;
            return abi.OK;
        }
        var info: Mp4Info = undefined;
        var tracks: [16]Mp4Track = undefined;
        if (if_mp4_parse(d, segment.len, &info, &tracks, 16) == abi.OK and info.has_moov) {
            var track_index: ?usize = null;
            for (0..@min(info.track_count, 16)) |ti| {
                if (c.memcmp(&tracks[ti].codec, "avc1", 4) == 0 or c.memcmp(&tracks[ti].codec, "encv", 4) == 0) {
                    track_index = ti;
                    buffer.dec_video_track_id = @intCast(tracks[ti].track_id);
                    if (tracks[ti].timescale != 0) buffer.dec_timescale = tracks[ti].timescale;
                    break;
                }
            }
            if (track_index) |ti| {
                var sample: ?[*]const u8 = null;
                var sample_len: usize = 0;
                var pts: u64 = 0;
                const src = if_mp4_sample(d, segment.len, ti, buffer.dec_sample, &sample, &sample_len, &pts);
                if (src == abi.OK) {
                    const rc = h264DecodeSample(&buffer.dec, sample.?, sample_len, o, err, errcap);
                    buffer.dec_sample += 1;
                    if (rc != abi.OK) return rc;
                    const frame_ts = segment.timestamp + if (buffer.dec_timescale != 0) @as(f64, @floatFromInt(pts)) / @as(f64, @floatFromInt(buffer.dec_timescale)) else 0;
                    if (mseInRemoved(buffer, frame_ts)) {
                        if_h264_frame_free(o);
                        continue;
                    }
                    if (timestamp) |t| t.* = frame_ts;
                    if (duration) |t| {
                        t.* = 0;
                        var next_sample: ?[*]const u8 = null;
                        var next_len: usize = 0;
                        var next_pts: u64 = 0;
                        if (buffer.dec_timescale != 0 and if_mp4_sample(d, segment.len, ti, buffer.dec_sample, &next_sample, &next_len, &next_pts) == abi.OK and next_pts > pts) {
                            t.* = @as(f64, @floatFromInt(next_pts - pts)) / @as(f64, @floatFromInt(buffer.dec_timescale));
                        }
                    }
                    return abi.OK;
                }
            }
        }
        buffer.dec_segment += 1;
        buffer.dec_sample = 0;
    }
    abi.setErr(err, errcap, "no h264 frame in mse segments");
    return abi.ERR_NOT_FOUND;
}

const VpxDecodeInfo = extern struct { width: c_int, height: c_int, y_stride: c_int, uv_stride: c_int, keyframe: bool, show_frame: bool };
extern fn if_vp8_decoder_create() ?*anyopaque;
extern fn if_vp8_decoder_destroy(decoder: ?*anyopaque) void;
extern fn if_vp8_decode_frame(decoder: ?*anyopaque, data: ?[*]const u8, len: usize, y: ?[*]u8, u: ?[*]u8, v: ?[*]u8, y_stride: usize, uv_stride: usize, info: ?*VpxDecodeInfo) c_int;
extern fn if_vp9_decoder_create() ?*anyopaque;
extern fn if_vp9_decoder_destroy(decoder: ?*anyopaque) void;
extern fn if_vp9_decode_frame(decoder: ?*anyopaque, data: [*]const u8, len: usize, y: ?[*]u8, u: ?[*]u8, v: ?[*]u8, y_stride: usize, uv_stride: usize, info: ?*VpxDecodeInfo) c_int;
fn yuv420ToRgba(y_plane: [*]const u8, y_stride: usize, u_plane: [*]const u8, v_plane: [*]const u8, uv_stride: usize, w: usize, h: usize) ?[*]u8 {
    if (w == 0 or h == 0 or w > 16384 or h > 16384) return null;
    const raw = c.malloc(w * h * 4) orelse return null;
    const rgba: [*]u8 = @ptrCast(raw);
    var yy: usize = 0;
    while (yy < h) : (yy += 1) {
        var xx: usize = 0;
        while (xx < w) : (xx += 1) {
            const lum: f32 = @floatFromInt(y_plane[yy * y_stride + xx]);
            const uu: f32 = @as(f32, @floatFromInt(u_plane[(yy / 2) * uv_stride + xx / 2])) - 128.0;
            const vv: f32 = @as(f32, @floatFromInt(v_plane[(yy / 2) * uv_stride + xx / 2])) - 128.0;
            const base = 1.164 * (lum - 16.0);
            const idx = (yy * w + xx) * 4;
            rgba[idx] = @intFromFloat(@max(0.0, @min(255.0, base + 1.596 * vv)));
            rgba[idx + 1] = @intFromFloat(@max(0.0, @min(255.0, base - 0.392 * uu - 0.813 * vv)));
            rgba[idx + 2] = @intFromFloat(@max(0.0, @min(255.0, base + 2.017 * uu)));
            rgba[idx + 3] = 255;
        }
    }
    return rgba;
}
fn firstFrameMp4(d: [*]const u8, len: usize, out_rgba: *?[*]u8, out_w: *c_int, out_h: *c_int, err: ?[*]u8, errcap: usize) c_int {
    var info: Mp4Info = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(Mp4Info));
    var tracks: [16]Mp4Track = undefined;
    _ = c.memset(@ptrCast(&tracks), 0, @sizeOf(@TypeOf(tracks)));
    if (if_mp4_parse(d, len, &info, &tracks, 16) != abi.OK) return abi.ERR_PARSE;
    var ti: usize = 0;
    while (ti < @min(info.track_count, 16)) : (ti += 1) {
        const tr = &tracks[ti];
        const is_avc = tr.has_avcc or (tr.codec[0] == 'a' and tr.codec[1] == 'v' and tr.codec[2] == 'c');
        if (!is_avc or tr.sample_count == 0) continue;
        var sample: usize = 0;
        while (sample < @min(tr.sample_count, 16)) : (sample += 1) {
            var frame: H264Frame = undefined;
            _ = c.memset(@ptrCast(&frame), 0, @sizeOf(H264Frame));
            const rc = if_mp4_decode_h264_sample(d, len, ti, sample, null, &frame, err, errcap);
            if (rc == abi.OK and frame.width > 0 and frame.height > 0 and frame.y != null and frame.u != null and frame.v != null) {
                const w: usize = @intCast(frame.width);
                const h: usize = @intCast(frame.height);
                const rgba = yuv420ToRgba(frame.y.?, w, frame.u.?, frame.v.?, (w + 1) / 2, w, h);
                if_h264_frame_free(&frame);
                if (rgba == null) return abi.ERR_OOM;
                out_rgba.* = rgba;
                out_w.* = @intCast(w);
                out_h.* = @intCast(h);
                return abi.OK;
            }
            if_h264_frame_free(&frame);
        }
        return abi.ERR_NOT_FOUND;
    }
    abi.setErr(err, errcap, "no h264 track in mp4");
    return abi.ERR_UNSUPPORTED;
}
fn firstFrameWebm(d: [*]const u8, len: usize, out_rgba: *?[*]u8, out_w: *c_int, out_h: *c_int, err: ?[*]u8, errcap: usize) c_int {
    var info: WebmInfo = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(WebmInfo));
    var tracks: [16]WebmTrack = undefined;
    _ = c.memset(@ptrCast(&tracks), 0, @sizeOf(@TypeOf(tracks)));
    if (if_webm_parse(d, len, &info, &tracks, 16) != abi.OK) return abi.ERR_PARSE;
    var track_number: u64 = 0;
    var is_vp9 = false;
    var tw: c_int = 0;
    var th: c_int = 0;
    var ti: usize = 0;
    while (ti < @min(info.track_count, 16)) : (ti += 1) {
        const tr = &tracks[ti];
        if (c.strcmp(@ptrCast(&tr.codec), "V_VP8") == 0 or c.strcmp(@ptrCast(&tr.codec), "V_VP9") == 0) {
            track_number = tr.number;
            is_vp9 = c.strcmp(@ptrCast(&tr.codec), "V_VP9") == 0;
            tw = tr.width;
            th = tr.height;
            break;
        }
    }
    if (track_number == 0) {
        abi.setErr(err, errcap, "no vp8/vp9 track in webm");
        return abi.ERR_UNSUPPORTED;
    }
    const dec = if (is_vp9) if_vp9_decoder_create() else if_vp8_decoder_create();
    if (dec == null) return abi.ERR_OOM;
    defer if (is_vp9) if_vp9_decoder_destroy(dec) else if_vp8_decoder_destroy(dec);
    var target_block: usize = 256;
    var fw: usize = 0;
    var fh: usize = 0;
    var table_len: usize = 0;
    const block_table = webmCollectBlocks(d, len, 256, &table_len) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(block_table));
    var bi: usize = 0;
    while (bi < table_len) : (bi += 1) {
        const entry = block_table[bi];
        const btrack = entry.track;
        const block: ?[*]const u8 = if (entry.len > 0) d + entry.off else null;
        const block_len = entry.len;
        const keyframe = entry.keyframe;
        if (btrack != track_number or block == null or block_len == 0) continue;
        var dinfo: VpxDecodeInfo = undefined;
        _ = c.memset(@ptrCast(&dinfo), 0, @sizeOf(VpxDecodeInfo));
        const probe_rc = if (is_vp9)
            if_vp9_decode_frame(dec, block.?, block_len, null, null, null, 0, 0, &dinfo)
        else
            if_vp8_decode_frame(dec, block.?, block_len, null, null, null, 0, 0, &dinfo);
        if (probe_rc != abi.OK) {
            if (keyframe) return probe_rc;
            continue;
        }
        if (!dinfo.show_frame) continue;
        fw = if (dinfo.width > 0) @intCast(dinfo.width) else if (tw > 0) @intCast(tw) else return abi.ERR_PARSE;
        fh = if (dinfo.height > 0) @intCast(dinfo.height) else if (th > 0) @intCast(th) else return abi.ERR_PARSE;
        target_block = bi;
        break;
    }
    if (target_block >= 256 or fw == 0 or fh == 0 or fw > 16384 or fh > 16384) {
        abi.setErr(err, errcap, "no decodable frame in webm");
        return abi.ERR_NOT_FOUND;
    }
    const cw = (fw + 1) / 2;
    const ch = (fh + 1) / 2;
    const y_raw = c.malloc(fw * fh) orelse return abi.ERR_OOM;
    defer c.free(y_raw);
    const u_raw = c.malloc(cw * ch) orelse return abi.ERR_OOM;
    defer c.free(u_raw);
    const v_raw = c.malloc(cw * ch) orelse return abi.ERR_OOM;
    defer c.free(v_raw);
    const y_plane: [*]u8 = @ptrCast(y_raw);
    const u_plane: [*]u8 = @ptrCast(u_raw);
    const v_plane: [*]u8 = @ptrCast(v_raw);
    const dec2 = if (is_vp9) if_vp9_decoder_create() else if_vp8_decoder_create();
    if (dec2 == null) return abi.ERR_OOM;
    defer if (is_vp9) if_vp9_decoder_destroy(dec2) else if_vp8_decoder_destroy(dec2);
    bi = 0;
    while (bi <= target_block and bi < table_len) : (bi += 1) {
        const entry = block_table[bi];
        const btrack = entry.track;
        const block: ?[*]const u8 = if (entry.len > 0) d + entry.off else null;
        const block_len = entry.len;
        if (btrack != track_number or block == null or block_len == 0) continue;
        var dinfo: VpxDecodeInfo = undefined;
        _ = c.memset(@ptrCast(&dinfo), 0, @sizeOf(VpxDecodeInfo));
        const rc = if (is_vp9)
            if_vp9_decode_frame(dec2, block.?, block_len, y_plane, u_plane, v_plane, fw, cw, &dinfo)
        else
            if_vp8_decode_frame(dec2, block.?, block_len, y_plane, u_plane, v_plane, fw, cw, &dinfo);
        if (rc != abi.OK) {
            if (bi == target_block) return rc;
            continue;
        }
        if (bi == target_block) {
            const rgba = yuv420ToRgba(y_plane, fw, u_plane, v_plane, cw, fw, fh) orelse return abi.ERR_OOM;
            out_rgba.* = rgba;
            out_w.* = @intCast(fw);
            out_h.* = @intCast(fh);
            return abi.OK;
        }
    }
    abi.setErr(err, errcap, "no decodable frame in webm");
    return abi.ERR_NOT_FOUND;
}
export fn if_video_first_frame_rgba(data: ?[*]const u8, len: usize, out_rgba: ?*?[*]u8, out_w: ?*c_int, out_h: ?*c_int, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const op = out_rgba orelse return abi.ERR_INVALID;
    const ow = out_w orelse return abi.ERR_INVALID;
    const oh = out_h orelse return abi.ERR_INVALID;
    op.* = null;
    ow.* = 0;
    oh.* = 0;
    if (len > 536870912) return abi.ERR_INVALID;
    if (len < 12) return abi.ERR_PARSE;
    if (d[0] == 0x1a and d[1] == 0x45 and d[2] == 0xdf and d[3] == 0xa3) {
        return firstFrameWebm(d, len, op, ow, oh, err, errcap);
    }
    return firstFrameMp4(d, len, op, ow, oh, err, errcap);
}
export fn if_video_frame_rgba_free(rgba: ?[*]u8) callconv(.c) void {
    if (rgba) |p| c.free(@ptrCast(p));
}
const VideoProbe = extern struct { width: c_int, height: c_int, duration_s: f64, codec: c_int, has_audio: bool };
export fn if_video_probe(data: ?[*]const u8, len: usize, out: ?*VideoProbe) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(o), 0, @sizeOf(VideoProbe));
    if (len > 536870912) return abi.ERR_INVALID;
    if (len < 12) return abi.ERR_PARSE;
    if (d[0] == 0x1a and d[1] == 0x45 and d[2] == 0xdf and d[3] == 0xa3) {
        var info: WebmInfo = undefined;
        _ = c.memset(@ptrCast(&info), 0, @sizeOf(WebmInfo));
        var tracks: [16]WebmTrack = undefined;
        _ = c.memset(@ptrCast(&tracks), 0, @sizeOf(@TypeOf(tracks)));
        if (if_webm_parse(d, len, &info, &tracks, 16) != abi.OK) return abi.ERR_PARSE;
        o.duration_s = @as(f64, @floatFromInt(info.duration_ms)) / 1000.0;
        var ti: usize = 0;
        while (ti < @min(info.track_count, 16)) : (ti += 1) {
            const tr = &tracks[ti];
            if (tr.type == 2) o.has_audio = true;
            if (c.strcmp(@ptrCast(&tr.codec), "V_VP8") == 0 or c.strcmp(@ptrCast(&tr.codec), "V_VP9") == 0 or c.strcmp(@ptrCast(&tr.codec), "V_AV1") == 0) {
                o.width = tr.width;
                o.height = tr.height;
                o.codec = if (c.strcmp(@ptrCast(&tr.codec), "V_VP8") == 0) 8 else if (c.strcmp(@ptrCast(&tr.codec), "V_VP9") == 0) 9 else 1;
            }
        }
        return if (o.codec != 0) abi.OK else abi.ERR_UNSUPPORTED;
    }
    var info: Mp4Info = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(Mp4Info));
    var tracks: [16]Mp4Track = undefined;
    _ = c.memset(@ptrCast(&tracks), 0, @sizeOf(@TypeOf(tracks)));
    if (if_mp4_parse(d, len, &info, &tracks, 16) != abi.OK) return abi.ERR_PARSE;
    o.duration_s = @as(f64, @floatFromInt(info.duration_ms)) / 1000.0;
    var ti: usize = 0;
    while (ti < @min(info.track_count, 16)) : (ti += 1) {
        const tr = &tracks[ti];
        if (tr.channels > 0 or tr.sample_rate > 0) o.has_audio = true;
        const is_avc = tr.has_avcc or (tr.codec[0] == 'a' and tr.codec[1] == 'v' and tr.codec[2] == 'c');
        const is_av1 = tr.codec[0] == 'a' and tr.codec[1] == 'v' and tr.codec[2] == '0' and tr.codec[3] == '1';
        if (is_avc or is_av1) {
            o.width = tr.width;
            o.height = tr.height;
            o.codec = if (is_avc) 264 else 1;
            if (o.duration_s == 0 and tr.timescale > 0) o.duration_s = @as(f64, @floatFromInt(tr.duration)) / @as(f64, @floatFromInt(tr.timescale));
            if (o.duration_s == 0) {
                var timing: MseTiming = .{};
                if (mseParseTiming(d, len, &timing) and timing.duration > 0) o.duration_s = timing.timestamp + timing.duration;
                var def_dur: u32 = 0;
                var def_size: u32 = 0;
                mp4TrexDefaults(d, len, &def_dur, &def_size);
                const scale = mp4TrackTimescale(d, len);
                var frag = FragSample{};
                if (scale != 0 and mp4FragSample(d, len, 0, def_dur, def_size, &frag) and frag.count > 0) {
                    var last = FragSample{};
                    if (mp4FragSample(d, len, frag.count - 1, def_dur, def_size, &last)) {
                        const end_s = @as(f64, @floatFromInt(last.decode_time + last.duration)) / @as(f64, @floatFromInt(scale));
                        if (end_s > o.duration_s) o.duration_s = end_s;
                    }
                }
            }
        }
    }
    return if (o.codec != 0) abi.OK else abi.ERR_UNSUPPORTED;
}
fn frameAtWebm(d: [*]const u8, len: usize, time_s: f64, out_rgba: *?[*]u8, out_w: *c_int, out_h: *c_int, out_time: ?*f64, err: ?[*]u8, errcap: usize) c_int {
    var info: WebmInfo = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(WebmInfo));
    var tracks: [16]WebmTrack = undefined;
    _ = c.memset(@ptrCast(&tracks), 0, @sizeOf(@TypeOf(tracks)));
    if (if_webm_parse(d, len, &info, &tracks, 16) != abi.OK) return abi.ERR_PARSE;
    var track_number: u64 = 0;
    var is_vp9 = false;
    var tw: c_int = 0;
    var th: c_int = 0;
    var ti: usize = 0;
    while (ti < @min(info.track_count, 16)) : (ti += 1) {
        const tr = &tracks[ti];
        if (c.strcmp(@ptrCast(&tr.codec), "V_VP8") == 0 or c.strcmp(@ptrCast(&tr.codec), "V_VP9") == 0) {
            track_number = tr.number;
            is_vp9 = c.strcmp(@ptrCast(&tr.codec), "V_VP9") == 0;
            tw = tr.width;
            th = tr.height;
            break;
        }
    }
    if (track_number == 0 or tw <= 0 or th <= 0 or tw > 16384 or th > 16384) {
        abi.setErr(err, errcap, "no vp8/vp9 track in webm");
        return abi.ERR_UNSUPPORTED;
    }
    const fw: usize = @intCast(tw);
    const fh: usize = @intCast(th);
    const cw = (fw + 1) / 2;
    const ch = (fh + 1) / 2;
    const y_raw = c.malloc(fw * fh) orelse return abi.ERR_OOM;
    defer c.free(y_raw);
    const u_raw = c.malloc(cw * ch) orelse return abi.ERR_OOM;
    defer c.free(u_raw);
    const v_raw = c.malloc(cw * ch) orelse return abi.ERR_OOM;
    defer c.free(v_raw);
    const y_plane: [*]u8 = @ptrCast(y_raw);
    const u_plane: [*]u8 = @ptrCast(u_raw);
    const v_plane: [*]u8 = @ptrCast(v_raw);
    _ = c.memset(y_plane, 16, fw * fh);
    _ = c.memset(u_plane, 128, cw * ch);
    _ = c.memset(v_plane, 128, cw * ch);
    const dec = if (is_vp9) if_vp9_decoder_create() else if_vp8_decoder_create();
    if (dec == null) return abi.ERR_OOM;
    defer if (is_vp9) if_vp9_decoder_destroy(dec) else if_vp8_decoder_destroy(dec);
    const target_ms: i64 = ebmlMsClamp((if (time_s > 0) @min(time_s, 10000000) else 0) * 1000.0);
    var have = false;
    var have_ms: i64 = 0;
    var table_len: usize = 0;
    const block_table = webmCollectBlocks(d, len, 200000, &table_len) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(block_table));
    var bi: usize = 0;
    while (bi < table_len) : (bi += 1) {
        const entry = block_table[bi];
        const btrack = entry.track;
        const tc = entry.timecode;
        const block: ?[*]const u8 = if (entry.len > 0) d + entry.off else null;
        const block_len = entry.len;
        const keyframe = entry.keyframe;
        if (btrack != track_number or block == null or block_len == 0) continue;
        if (have and tc > target_ms) break;
        var dinfo: VpxDecodeInfo = undefined;
        _ = c.memset(@ptrCast(&dinfo), 0, @sizeOf(VpxDecodeInfo));
        const rc = if (is_vp9)
            if_vp9_decode_frame(dec, block.?, block_len, y_plane, u_plane, v_plane, fw, cw, &dinfo)
        else
            if_vp8_decode_frame(dec, block.?, block_len, y_plane, u_plane, v_plane, fw, cw, &dinfo);
        if (rc != abi.OK) {
            if (!have and keyframe) return rc;
            continue;
        }
        if (dinfo.show_frame) {
            have = true;
            have_ms = tc;
            if (tc >= target_ms) break;
        }
    }
    if (!have) {
        abi.setErr(err, errcap, "no decodable frame in webm");
        return abi.ERR_NOT_FOUND;
    }
    const rgba = yuv420ToRgba(y_plane, fw, u_plane, v_plane, cw, fw, fh) orelse return abi.ERR_OOM;
    out_rgba.* = rgba;
    out_w.* = tw;
    out_h.* = th;
    if (out_time) |t| t.* = @as(f64, @floatFromInt(have_ms)) / 1000.0;
    return abi.OK;
}
fn frameAtMp4(d: [*]const u8, len: usize, time_s: f64, out_rgba: *?[*]u8, out_w: *c_int, out_h: *c_int, out_time: ?*f64, err: ?[*]u8, errcap: usize) c_int {
    var info: Mp4Info = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(Mp4Info));
    var tracks: [16]Mp4Track = undefined;
    _ = c.memset(@ptrCast(&tracks), 0, @sizeOf(@TypeOf(tracks)));
    if (if_mp4_parse(d, len, &info, &tracks, 16) != abi.OK) return abi.ERR_PARSE;
    var ti: usize = 0;
    while (ti < @min(info.track_count, 16)) : (ti += 1) {
        const tr = &tracks[ti];
        const is_avc = tr.has_avcc or (tr.codec[0] == 'a' and tr.codec[1] == 'v' and tr.codec[2] == 'c');
        if (!is_avc) continue;
        if (tr.sample_count == 0) return frameAtMp4Frag(d, len, time_s, out_rgba, out_w, out_h, out_time, err, errcap);
        const timescale: f64 = if (tr.timescale > 0) @floatFromInt(tr.timescale) else 1;
        var prev: H264Frame = undefined;
        _ = c.memset(@ptrCast(&prev), 0, @sizeOf(H264Frame));
        var have_prev = false;
        var prev_pts_s: f64 = 0;
        defer if (have_prev) if_h264_frame_free(&prev);
        var sample: usize = 0;
        while (sample < tr.sample_count) : (sample += 1) {
            var sdata: ?[*]const u8 = null;
            var slen: usize = 0;
            var pts: u64 = 0;
            if (if_mp4_sample(d, len, ti, sample, &sdata, &slen, &pts) != abi.OK) break;
            const pts_s = @as(f64, @floatFromInt(pts)) / timescale;
            var frame: H264Frame = undefined;
            _ = c.memset(@ptrCast(&frame), 0, @sizeOf(H264Frame));
            const rc = if_mp4_decode_h264_sample(d, len, ti, sample, if (have_prev) &prev else null, &frame, err, errcap);
            if (rc != abi.OK or frame.width <= 0 or frame.height <= 0 or frame.y == null) {
                if_h264_frame_free(&frame);
                if (!have_prev) return if (rc != abi.OK) rc else abi.ERR_PARSE;
                continue;
            }
            const last = sample + 1 >= tr.sample_count;
            if (pts_s > time_s and have_prev) {
                const w: usize = @intCast(prev.width);
                const h: usize = @intCast(prev.height);
                const rgba = yuv420ToRgba(prev.y.?, w, prev.u.?, prev.v.?, (w + 1) / 2, w, h);
                if_h264_frame_free(&frame);
                if (rgba == null) return abi.ERR_OOM;
                out_rgba.* = rgba;
                out_w.* = @intCast(w);
                out_h.* = @intCast(h);
                if (out_time) |t| t.* = prev_pts_s;
                return abi.OK;
            }
            if (pts_s >= time_s or last) {
                const w: usize = @intCast(frame.width);
                const h: usize = @intCast(frame.height);
                const rgba = yuv420ToRgba(frame.y.?, w, frame.u.?, frame.v.?, (w + 1) / 2, w, h);
                if_h264_frame_free(&frame);
                if (rgba == null) return abi.ERR_OOM;
                out_rgba.* = rgba;
                out_w.* = @intCast(w);
                out_h.* = @intCast(h);
                if (out_time) |t| t.* = pts_s;
                return abi.OK;
            }
            if (have_prev) if_h264_frame_free(&prev);
            prev = frame;
            prev_pts_s = pts_s;
            have_prev = true;
        }
        return abi.ERR_NOT_FOUND;
    }
    abi.setErr(err, errcap, "no h264 track in mp4");
    return abi.ERR_UNSUPPORTED;
}
export fn if_video_frame_rgba_at(data: ?[*]const u8, len: usize, time_s: f64, out_rgba: ?*?[*]u8, out_w: ?*c_int, out_h: ?*c_int, out_time: ?*f64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const op = out_rgba orelse return abi.ERR_INVALID;
    const ow = out_w orelse return abi.ERR_INVALID;
    const oh = out_h orelse return abi.ERR_INVALID;
    op.* = null;
    ow.* = 0;
    oh.* = 0;
    if (len > 536870912) return abi.ERR_INVALID;
    if (len < 12) return abi.ERR_PARSE;
    if (d[0] == 0x1a and d[1] == 0x45 and d[2] == 0xdf and d[3] == 0xa3) {
        if (!(time_s >= 0) or time_s > 10000000) return abi.ERR_INVALID;
        return frameAtWebm(d, len, time_s, op, ow, oh, out_time, err, errcap);
    }
    if (!(time_s >= 0) or time_s > 10000000) return abi.ERR_INVALID;
    return frameAtMp4(d, len, time_s, op, ow, oh, out_time, err, errcap);
}
const Av1Seq = extern struct {
    profile: c_int,
    still_picture: bool,
    reduced_still_picture_header: bool,
    level: c_int,
    tier: c_int,
    max_width: c_int,
    max_height: c_int,
    frame_width_bits: c_int,
    frame_height_bits: c_int,
    frame_id_numbers_present: bool,
    delta_frame_id_length: c_int,
    additional_frame_id_length: c_int,
    use_128x128_superblock: bool,
    enable_filter_intra: bool,
    enable_intra_edge_filter: bool,
    enable_interintra_compound: bool,
    enable_masked_compound: bool,
    enable_warped_motion: bool,
    enable_dual_filter: bool,
    enable_order_hint: bool,
    enable_jnt_comp: bool,
    enable_ref_frame_mvs: bool,
    force_screen_content_tools: c_int,
    force_integer_mv: c_int,
    order_hint_bits: c_int,
    enable_superres: bool,
    enable_cdef: bool,
    enable_restoration: bool,
    bit_depth: c_int,
    mono_chrome: bool,
    color_primaries: c_int,
    transfer_characteristics: c_int,
    matrix_coefficients: c_int,
    color_range: bool,
    subsampling_x: c_int,
    subsampling_y: c_int,
    chroma_sample_position: c_int,
    separate_uv_delta_q: bool,
    film_grain_params_present: bool,
    decoder_model_info_present: bool,
    buffer_delay_length: c_int,
    buffer_removal_time_length: c_int,
    equal_picture_count: bool,
};
fn av1Uvlc(br: *Vp9Bits) u32 {
    var leading: u32 = 0;
    while (leading < 32 and br.bit() == 0) leading += 1;
    if (leading >= 32) return 0xffffffff;
    return (@as(u32, 1) << @intCast(leading)) - 1 + br.bits(leading);
}
fn av1ParseSeqPayload(d: [*]const u8, len: usize, seq: *Av1Seq) c_int {
    _ = c.memset(@ptrCast(seq), 0, @sizeOf(Av1Seq));
    seq.force_screen_content_tools = 2;
    seq.force_integer_mv = 2;
    seq.color_primaries = 2;
    seq.transfer_characteristics = 2;
    seq.matrix_coefficients = 2;
    var br = Vp9Bits{ .data = d, .len = len };
    seq.profile = @intCast(br.bits(3));
    seq.still_picture = br.bit() == 1;
    seq.reduced_still_picture_header = br.bit() == 1;
    var initial_display_delay_present = false;
    if (seq.reduced_still_picture_header) {
        seq.level = @intCast(br.bits(5));
        if (seq.level > 7) seq.tier = @intCast(br.bit());
    } else {
        const timing_info_present = br.bit() == 1;
        if (timing_info_present) {
            _ = br.bits(32);
            _ = br.bits(32);
            seq.equal_picture_count = br.bit() == 1;
            if (seq.equal_picture_count) _ = av1Uvlc(&br);
            seq.decoder_model_info_present = br.bit() == 1;
            if (seq.decoder_model_info_present) {
                seq.buffer_delay_length = @intCast(br.bits(5) + 1);
                _ = br.bits(32);
                seq.buffer_removal_time_length = @intCast(br.bits(5) + 1);
                _ = br.bits(5);
            }
        }
        initial_display_delay_present = br.bit() == 1;
        const operating_points = br.bits(5) + 1;
        var op: u32 = 0;
        while (op < operating_points) : (op += 1) {
            _ = br.bits(12);
            const level = br.bits(5);
            var tier: u32 = 0;
            if (level > 7) tier = br.bit();
            if (op == 0) {
                seq.level = @intCast(level);
                seq.tier = @intCast(tier);
            }
            if (seq.decoder_model_info_present) {
                if (br.bit() == 1) {
                    _ = br.bits(@intCast(seq.buffer_delay_length));
                    _ = br.bits(@intCast(seq.buffer_delay_length));
                    _ = br.bit();
                }
            }
            if (initial_display_delay_present) {
                if (br.bit() == 1) _ = br.bits(4);
            }
        }
    }
    seq.frame_width_bits = @intCast(br.bits(4) + 1);
    seq.frame_height_bits = @intCast(br.bits(4) + 1);
    seq.max_width = @intCast(br.bits(@intCast(seq.frame_width_bits)) + 1);
    seq.max_height = @intCast(br.bits(@intCast(seq.frame_height_bits)) + 1);
    if (!seq.reduced_still_picture_header) {
        seq.frame_id_numbers_present = br.bit() == 1;
        if (seq.frame_id_numbers_present) {
            seq.delta_frame_id_length = @intCast(br.bits(4) + 2);
            seq.additional_frame_id_length = @intCast(br.bits(3) + 1);
        }
    }
    seq.use_128x128_superblock = br.bit() == 1;
    seq.enable_filter_intra = br.bit() == 1;
    seq.enable_intra_edge_filter = br.bit() == 1;
    if (!seq.reduced_still_picture_header) {
        seq.enable_interintra_compound = br.bit() == 1;
        seq.enable_masked_compound = br.bit() == 1;
        seq.enable_warped_motion = br.bit() == 1;
        seq.enable_dual_filter = br.bit() == 1;
        seq.enable_order_hint = br.bit() == 1;
        if (seq.enable_order_hint) {
            seq.enable_jnt_comp = br.bit() == 1;
            seq.enable_ref_frame_mvs = br.bit() == 1;
        }
        if (br.bit() == 0) seq.force_screen_content_tools = @intCast(br.bit());
        if (seq.force_screen_content_tools > 0) {
            if (br.bit() == 0) seq.force_integer_mv = @intCast(br.bit());
        }
        if (seq.enable_order_hint) seq.order_hint_bits = @intCast(br.bits(3) + 1);
    }
    seq.enable_superres = br.bit() == 1;
    seq.enable_cdef = br.bit() == 1;
    seq.enable_restoration = br.bit() == 1;
    const high_bitdepth = br.bit() == 1;
    if (seq.profile == 2 and high_bitdepth) {
        seq.bit_depth = if (br.bit() == 1) 12 else 10;
    } else {
        seq.bit_depth = if (high_bitdepth) 10 else 8;
    }
    if (seq.profile != 1) seq.mono_chrome = br.bit() == 1;
    if (br.bit() == 1) {
        seq.color_primaries = @intCast(br.bits(8));
        seq.transfer_characteristics = @intCast(br.bits(8));
        seq.matrix_coefficients = @intCast(br.bits(8));
    }
    if (seq.mono_chrome) {
        seq.color_range = br.bit() == 1;
        seq.subsampling_x = 1;
        seq.subsampling_y = 1;
    } else if (seq.color_primaries == 1 and seq.transfer_characteristics == 13 and seq.matrix_coefficients == 0) {
        seq.color_range = true;
        seq.subsampling_x = 0;
        seq.subsampling_y = 0;
    } else {
        seq.color_range = br.bit() == 1;
        if (seq.profile == 0) {
            seq.subsampling_x = 1;
            seq.subsampling_y = 1;
        } else if (seq.profile == 1) {
            seq.subsampling_x = 0;
            seq.subsampling_y = 0;
        } else if (seq.bit_depth == 12) {
            seq.subsampling_x = @intCast(br.bit());
            if (seq.subsampling_x == 1) seq.subsampling_y = @intCast(br.bit());
        } else {
            seq.subsampling_x = 1;
            seq.subsampling_y = 0;
        }
        if (seq.subsampling_x == 1 and seq.subsampling_y == 1) seq.chroma_sample_position = @intCast(br.bits(2));
    }
    if (!seq.mono_chrome) seq.separate_uv_delta_q = br.bit() == 1;
    seq.film_grain_params_present = br.bit() == 1;
    if (br.bit_pos > len * 8) return abi.ERR_PARSE;
    return abi.OK;
}
const Av1FrameHdr = extern struct {
    show_existing_frame: bool,
    frame_to_show_map_idx: c_int,
    frame_type: c_int,
    show_frame: bool,
    showable_frame: bool,
    error_resilient_mode: bool,
    disable_cdf_update: bool,
    allow_screen_content_tools: bool,
    force_integer_mv: bool,
    frame_size_override_flag: bool,
    order_hint: c_int,
    primary_ref_frame: c_int,
    refresh_frame_flags: c_int,
    ref_frame_idx: [7]c_int,
    width: c_int,
    height: c_int,
    upscaled_width: c_int,
    render_width: c_int,
    render_height: c_int,
    allow_intrabc: bool,
    allow_high_precision_mv: bool,
    interpolation_filter: c_int,
    is_motion_mode_switchable: bool,
    use_ref_frame_mvs: bool,
    disable_frame_end_update_cdf: bool,
    tile_cols: c_int,
    tile_rows: c_int,
    tile_cols_log2: c_int,
    tile_rows_log2: c_int,
    base_q_idx: c_int,
    delta_q_y_dc: c_int,
    delta_q_u_dc: c_int,
    delta_q_u_ac: c_int,
    delta_q_v_dc: c_int,
    delta_q_v_ac: c_int,
    using_qmatrix: bool,
    segmentation_enabled: bool,
    delta_q_present: bool,
    delta_lf_present: bool,
    loop_filter_level: [4]c_int,
    loop_filter_sharpness: c_int,
    cdef_bits: c_int,
    cdef_damping: c_int,
    lr_type: [3]c_int,
    tx_mode: c_int,
    reference_select: bool,
    skip_mode_present: bool,
    allow_warped_motion: bool,
    reduced_tx_set: bool,
    coded_lossless: bool,
    header_bits: usize,
    qm_y: c_int,
    qm_u: c_int,
    qm_v: c_int,
    seg_update_map: bool,
    seg_temporal_update: bool,
    seg_update_data: bool,
    seg_feature_enabled: [8][8]bool,
    seg_feature_value: [8][8]c_int,
    delta_q_res: c_int,
    delta_lf_res: c_int,
    delta_lf_multi: bool,
    lf_delta_enabled: bool,
    lf_delta_ref: [8]c_int,
    lf_delta_mode: [2]c_int,
    cdef_y_pri: [8]c_int,
    cdef_y_sec: [8]c_int,
    cdef_uv_pri: [8]c_int,
    cdef_uv_sec: [8]c_int,
    lr_unit_shift: c_int,
    lr_uv_shift: c_int,
    gm_type: [7]c_int,
    gm_params: [7][6]c_int,
    film_grain_apply: bool,
    grain_seed: c_int,
    update_grain: bool,
    film_grain_ref_idx: c_int,
    num_y_points: c_int,
    num_cb_points: c_int,
    num_cr_points: c_int,
};
fn av1Su(br: *Vp9Bits, n: u32) c_int {
    if (n == 0) return 0;
    const sign = br.bit();
    const v: c_int = @intCast(br.bits(n - 1));
    return if (sign == 1) -v else v;
}
fn av1ReadDeltaQ(br: *Vp9Bits) c_int {
    if (br.bit() == 1) return av1Su(br, 7);
    return 0;
}
fn av1ReadNs(br: *Vp9Bits, n: u32) u32 {
    return av1Ns(br, n);
}
fn av1ReadSubexp(br: *Vp9Bits, num_syms: u32) u32 {
    var i: u32 = 0;
    var mk: u32 = 0;
    const k: u32 = 3;
    while (true) {
        const b2: u32 = if (i == 0) k else k + i - 1;
        const a: u32 = @as(u32, 1) << @intCast(b2);
        if (num_syms <= mk + 3 * a) {
            return av1ReadNs(br, num_syms - mk) + mk;
        }
        if (br.bit() == 1) {
            mk += a;
            i += 1;
            continue;
        }
        return av1ReadNs(br, a) + mk;
    }
}
fn av1DecodeSignedSubexpRef(br: *Vp9Bits, mx: i32, r: i32) i32 {
    const v: i32 = @intCast(av1ReadSubexp(br, @intCast(2 * mx + 1)));
    if ((r << 1) <= mx) {
        return av1InverseRecenter(r, v);
    }
    return mx - av1InverseRecenter(mx - r, v);
}
fn av1InverseRecenter(r: i32, v: i32) i32 {
    if (v > 2 * r) return v;
    if ((v & 1) != 0) return r - ((v + 1) >> 1);
    return r + (v >> 1);
}
fn av1ReadGlobalParam(br: *Vp9Bits, gm_type: c_int, idx: usize, prev: i32) i32 {
    var abs_bits: i32 = 12;
    var prec_bits: i32 = 15;
    if (idx < 2) {
        abs_bits = if (gm_type == 1) 9 else 12;
        prec_bits = if (gm_type == 1) 3 else 6;
    }
    const mx: i32 = @as(i32, 1) << @intCast(abs_bits);
    const r: i32 = @divTrunc(prev, @as(i32, 1) << @intCast(prec_bits));
    return av1DecodeSignedSubexpRef(br, mx, r) * (@as(i32, 1) << @intCast(prec_bits));
}
fn av1GlobalMotion(br: *Vp9Bits, o: *Av1FrameHdr) void {
    for (0..7) |ref| {
        o.gm_type[ref] = 0;
        o.gm_params[ref] = .{ 0, 0, 1 << 16, 0, 0, 1 << 16 };
        if (br.bit() == 0) continue;
        if (br.bit() == 1) {
            o.gm_type[ref] = 2;
        } else {
            o.gm_type[ref] = if (br.bit() == 1) 1 else 3;
        }
        const prev = o.gm_params[ref];
        if (o.gm_type[ref] >= 2) {
            o.gm_params[ref][2] = av1ReadGlobalParam(br, o.gm_type[ref], 2, prev[2]);
            o.gm_params[ref][3] = av1ReadGlobalParam(br, o.gm_type[ref], 3, prev[3]);
            if (o.gm_type[ref] == 3) {
                o.gm_params[ref][4] = av1ReadGlobalParam(br, o.gm_type[ref], 4, prev[4]);
                o.gm_params[ref][5] = av1ReadGlobalParam(br, o.gm_type[ref], 5, prev[5]);
            } else {
                o.gm_params[ref][4] = -o.gm_params[ref][3];
                o.gm_params[ref][5] = o.gm_params[ref][2];
            }
        }
        if (o.gm_type[ref] >= 1) {
            o.gm_params[ref][0] = av1ReadGlobalParam(br, o.gm_type[ref], 0, prev[0]);
            o.gm_params[ref][1] = av1ReadGlobalParam(br, o.gm_type[ref], 1, prev[1]);
        }
    }
}
fn av1FilmGrain(br: *Vp9Bits, seq: *const Av1Seq, o: *Av1FrameHdr) void {
    if (!o.show_frame and !o.showable_frame) return;
    o.film_grain_apply = br.bit() == 1;
    if (!o.film_grain_apply) return;
    o.grain_seed = @intCast(br.bits(16));
    o.update_grain = true;
    if (o.frame_type == 1) {
        o.update_grain = br.bit() == 1;
        if (!o.update_grain) {
            o.film_grain_ref_idx = @intCast(br.bits(3));
            return;
        }
    }
    o.num_y_points = @intCast(br.bits(4));
    for (0..@as(usize, @intCast(@max(o.num_y_points, 0)))) |_| {
        _ = br.bits(8);
        _ = br.bits(8);
    }
    var chroma_scaling_from_luma = false;
    if (!seq.mono_chrome) {
        chroma_scaling_from_luma = br.bit() == 1;
        if (!chroma_scaling_from_luma and !(seq.subsampling_x == 1 and seq.subsampling_y == 1 and o.num_y_points == 0)) {
            o.num_cb_points = @intCast(br.bits(4));
            for (0..@as(usize, @intCast(@max(o.num_cb_points, 0)))) |_| {
                _ = br.bits(8);
                _ = br.bits(8);
            }
            o.num_cr_points = @intCast(br.bits(4));
            for (0..@as(usize, @intCast(@max(o.num_cr_points, 0)))) |_| {
                _ = br.bits(8);
                _ = br.bits(8);
            }
        }
    }
    _ = br.bits(2);
    const ar_coeff_lag: usize = @intCast(br.bits(2));
    const num_pos_luma = 2 * ar_coeff_lag * (ar_coeff_lag + 1);
    for (0..num_pos_luma) |_| _ = br.bits(8);
    const num_pos_chroma = num_pos_luma + @as(usize, if (o.num_cb_points > 0) 1 else 0);
    if (chroma_scaling_from_luma or o.num_cb_points > 0) {
        for (0..num_pos_chroma) |_| _ = br.bits(8);
    }
    if (chroma_scaling_from_luma or o.num_cr_points > 0) {
        for (0..num_pos_chroma) |_| _ = br.bits(8);
    }
    _ = br.bits(2);
    _ = br.bits(2);
    if (o.num_cb_points > 0) {
        _ = br.bits(8);
        _ = br.bits(8);
        _ = br.bits(9);
    }
    if (o.num_cr_points > 0) {
        _ = br.bits(8);
        _ = br.bits(8);
        _ = br.bits(9);
    }
    _ = br.bit();
    _ = br.bit();
}
fn av1Ns(br: *Vp9Bits, n: u32) u32 {
    if (n <= 1) return 0;
    var w: u32 = 0;
    var v = n;
    while (v > 0) {
        w += 1;
        v >>= 1;
    }
    const m = (@as(u32, 1) << @intCast(w)) - n;
    const value = br.bits(w - 1);
    if (value < m) return value;
    return (value << 1) - m + br.bit();
}
fn av1TileLog2(blk_size: c_int, target: c_int) c_int {
    var k: c_int = 0;
    while ((blk_size << @intCast(k)) < target) k += 1;
    return k;
}
export fn if_av1_parse_frame_header(data: ?[*]const u8, len: usize, seq_in: ?*const Av1Seq, ref_widths: ?[*]const c_int, ref_heights: ?[*]const c_int, out: ?*Av1FrameHdr) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const seq = seq_in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(o), 0, @sizeOf(Av1FrameHdr));
    o.primary_ref_frame = 7;
    o.interpolation_filter = 4;
    for (0..7) |i| o.ref_frame_idx[i] = -1;
    var info: Av1Info = undefined;
    const rc = if_av1_parse_obu(d, len, &info);
    if (rc != abi.OK) return rc;
    if (info.obu_type != 3 and info.obu_type != 6) return abi.ERR_PARSE;
    var br = Vp9Bits{ .data = d + info.header_len, .len = info.payload_len };
    const num_planes: c_int = if (seq.mono_chrome) 1 else 3;
    if (seq.reduced_still_picture_header) {
        o.frame_type = 0;
        o.show_frame = true;
    } else {
        o.show_existing_frame = br.bit() == 1;
        if (o.show_existing_frame) {
            o.frame_to_show_map_idx = @intCast(br.bits(3));
            if (seq.decoder_model_info_present and !seq.equal_picture_count) {
                _ = br.bits(@intCast(@max(seq.buffer_removal_time_length, 1)));
            }
            if (seq.frame_id_numbers_present) {
                const id_len: u32 = @intCast(seq.additional_frame_id_length + seq.delta_frame_id_length + 3);
                _ = br.bits(id_len);
            }
            o.header_bits = br.bit_pos;
            return abi.OK;
        }
        o.frame_type = @intCast(br.bits(2));
        o.show_frame = br.bit() == 1;
        if (o.show_frame and seq.decoder_model_info_present and !seq.equal_picture_count) {
            _ = br.bits(@intCast(@max(seq.buffer_removal_time_length, 1)));
        }
        if (o.show_frame) {
            o.showable_frame = o.frame_type != 0;
        } else {
            o.showable_frame = br.bit() == 1;
        }
        if (o.frame_type == 3 or (o.frame_type == 0 and o.show_frame)) {
            o.error_resilient_mode = true;
        } else {
            o.error_resilient_mode = br.bit() == 1;
        }
    }
    const frame_is_intra = o.frame_type == 0 or o.frame_type == 2;
    o.disable_cdf_update = br.bit() == 1;
    o.allow_screen_content_tools = if (seq.force_screen_content_tools == 2) br.bit() == 1 else seq.force_screen_content_tools == 1;
    if (o.allow_screen_content_tools) {
        o.force_integer_mv = if (seq.force_integer_mv == 2) br.bit() == 1 else seq.force_integer_mv == 1;
    }
    if (frame_is_intra) o.force_integer_mv = true;
    if (seq.frame_id_numbers_present) {
        const id_len: u32 = @intCast(seq.additional_frame_id_length + seq.delta_frame_id_length + 3);
        _ = br.bits(id_len);
    }
    if (o.frame_type == 3) {
        o.frame_size_override_flag = true;
    } else if (!seq.reduced_still_picture_header) {
        o.frame_size_override_flag = br.bit() == 1;
    }
    if (seq.order_hint_bits > 0) o.order_hint = @intCast(br.bits(@intCast(seq.order_hint_bits)));
    if (frame_is_intra or o.error_resilient_mode) {
        o.primary_ref_frame = 7;
    } else {
        o.primary_ref_frame = @intCast(br.bits(3));
    }
    if (seq.decoder_model_info_present) {
        if (br.bit() == 1) {
            _ = br.bits(@intCast(@max(seq.buffer_removal_time_length, 1)));
        }
    }
    if (o.frame_type == 3 or (o.frame_type == 0 and o.show_frame)) {
        o.refresh_frame_flags = 0xff;
    } else {
        o.refresh_frame_flags = @intCast(br.bits(8));
    }
    if ((!frame_is_intra or o.refresh_frame_flags != 0xff) and o.error_resilient_mode and seq.enable_order_hint) {
        for (0..8) |_| _ = br.bits(@intCast(@max(seq.order_hint_bits, 1)));
    }
    var found_ref = false;
    if (frame_is_intra) {
        av1FrameSize(&br, seq, o);
        av1RenderSize(&br, o);
        if (o.allow_screen_content_tools and o.upscaled_width == o.width) o.allow_intrabc = br.bit() == 1;
    } else {
        var short_signaling = false;
        if (seq.enable_order_hint) short_signaling = br.bit() == 1;
        if (short_signaling) {
            o.ref_frame_idx[0] = @intCast(br.bits(3));
            o.ref_frame_idx[3] = @intCast(br.bits(3));
        }
        for (0..7) |i| {
            if (!short_signaling) o.ref_frame_idx[i] = @intCast(br.bits(3));
            if (seq.frame_id_numbers_present) _ = br.bits(@intCast(@max(seq.delta_frame_id_length, 1)));
        }
        if (o.frame_size_override_flag and !o.error_resilient_mode) {
            for (0..7) |i| {
                if (br.bit() == 1) {
                    found_ref = true;
                    const idx: usize = @intCast(@max(o.ref_frame_idx[i], 0));
                    if (ref_widths != null and ref_heights != null and ref_widths.?[idx] > 0) {
                        o.upscaled_width = ref_widths.?[idx];
                        o.width = ref_widths.?[idx];
                        o.height = ref_heights.?[idx];
                        o.render_width = o.width;
                        o.render_height = o.height;
                    }
                    break;
                }
            }
            if (!found_ref) {
                av1FrameSize(&br, seq, o);
                av1RenderSize(&br, o);
            } else {
                av1Superres(&br, seq, o);
            }
        } else {
            av1FrameSize(&br, seq, o);
            av1RenderSize(&br, o);
        }
        if (!o.force_integer_mv) o.allow_high_precision_mv = br.bit() == 1;
        if (br.bit() == 0) o.interpolation_filter = @intCast(br.bits(2));
        o.is_motion_mode_switchable = br.bit() == 1;
        if (!o.error_resilient_mode and seq.enable_ref_frame_mvs and seq.enable_order_hint) {
            o.use_ref_frame_mvs = br.bit() == 1;
        }
    }
    if (seq.reduced_still_picture_header or o.disable_cdf_update) {
        o.disable_frame_end_update_cdf = true;
    } else {
        o.disable_frame_end_update_cdf = br.bit() == 1;
    }
    av1TileInfo(&br, seq, o);
    o.base_q_idx = @intCast(br.bits(8));
    o.delta_q_y_dc = av1ReadDeltaQ(&br);
    var diff_uv_delta = false;
    if (num_planes > 1) {
        if (seq.separate_uv_delta_q) diff_uv_delta = br.bit() == 1;
        o.delta_q_u_dc = av1ReadDeltaQ(&br);
        o.delta_q_u_ac = av1ReadDeltaQ(&br);
        if (diff_uv_delta) {
            o.delta_q_v_dc = av1ReadDeltaQ(&br);
            o.delta_q_v_ac = av1ReadDeltaQ(&br);
        } else {
            o.delta_q_v_dc = o.delta_q_u_dc;
            o.delta_q_v_ac = o.delta_q_u_ac;
        }
    }
    o.using_qmatrix = br.bit() == 1;
    if (o.using_qmatrix) {
        o.qm_y = @intCast(br.bits(4));
        o.qm_u = @intCast(br.bits(4));
        o.qm_v = o.qm_u;
        if (seq.separate_uv_delta_q) o.qm_v = @intCast(br.bits(4));
    }
    o.coded_lossless = o.base_q_idx == 0 and o.delta_q_y_dc == 0 and o.delta_q_u_dc == 0 and o.delta_q_u_ac == 0 and o.delta_q_v_dc == 0 and o.delta_q_v_ac == 0;
    o.segmentation_enabled = br.bit() == 1;
    if (o.segmentation_enabled) {
        o.seg_update_map = true;
        o.seg_update_data = true;
        if (o.primary_ref_frame != 7) {
            o.seg_update_map = br.bit() == 1;
            if (o.seg_update_map) o.seg_temporal_update = br.bit() == 1;
            o.seg_update_data = br.bit() == 1;
        }
        if (o.seg_update_data) {
            const feature_bits = [8]u32{ 8, 6, 6, 6, 6, 3, 0, 0 };
            const feature_signed = [8]bool{ true, true, true, true, true, false, false, false };
            for (0..8) |seg| {
                for (0..8) |j| {
                    if (br.bit() == 1) {
                        o.seg_feature_enabled[seg][j] = true;
                        if (feature_signed[j]) {
                            o.seg_feature_value[seg][j] = av1Su(&br, feature_bits[j] + 1);
                        } else if (feature_bits[j] > 0) {
                            o.seg_feature_value[seg][j] = @intCast(br.bits(feature_bits[j]));
                        }
                    }
                }
            }
        }
    }
    o.delta_q_present = br.bit() == 1;
    if (o.delta_q_present) o.delta_q_res = @intCast(br.bits(2));
    if (o.delta_q_present) {
        o.delta_lf_present = br.bit() == 1;
        if (o.delta_lf_present) {
            o.delta_lf_res = @intCast(br.bits(2));
            o.delta_lf_multi = br.bit() == 1;
        }
    }
    if (!o.coded_lossless and !o.allow_intrabc) {
        o.loop_filter_level[0] = @intCast(br.bits(6));
        o.loop_filter_level[1] = @intCast(br.bits(6));
        if (num_planes > 1 and (o.loop_filter_level[0] > 0 or o.loop_filter_level[1] > 0)) {
            o.loop_filter_level[2] = @intCast(br.bits(6));
            o.loop_filter_level[3] = @intCast(br.bits(6));
        }
        o.loop_filter_sharpness = @intCast(br.bits(3));
        o.lf_delta_enabled = br.bit() == 1;
        if (o.lf_delta_enabled) {
            var update = true;
            if (o.primary_ref_frame != 7) update = br.bit() == 1;
            if (update) {
                for (0..8) |i| {
                    if (br.bit() == 1) o.lf_delta_ref[i] = av1Su(&br, 7);
                }
                for (0..2) |i| {
                    if (br.bit() == 1) o.lf_delta_mode[i] = av1Su(&br, 7);
                }
            }
        }
    }
    if (!o.coded_lossless and !o.allow_intrabc and seq.enable_cdef) {
        o.cdef_damping = @intCast(br.bits(2) + 3);
        o.cdef_bits = @intCast(br.bits(2));
        const count: usize = @as(usize, 1) << @intCast(o.cdef_bits);
        for (0..count) |i| {
            o.cdef_y_pri[i] = @intCast(br.bits(4));
            const y_sec: c_int = @intCast(br.bits(2));
            o.cdef_y_sec[i] = if (y_sec == 3) 4 else y_sec;
            if (num_planes > 1) {
                o.cdef_uv_pri[i] = @intCast(br.bits(4));
                const uv_sec: c_int = @intCast(br.bits(2));
                o.cdef_uv_sec[i] = if (uv_sec == 3) 4 else uv_sec;
            }
        }
    }
    if (!o.coded_lossless and !o.allow_intrabc and seq.enable_restoration) {
        var uses_lr = false;
        var uses_chroma_lr = false;
        for (0..3) |plane| {
            if (@as(c_int, @intCast(plane)) >= num_planes) break;
            o.lr_type[plane] = @intCast(br.bits(2));
            if (o.lr_type[plane] != 0) {
                uses_lr = true;
                if (plane > 0) uses_chroma_lr = true;
            }
        }
        if (uses_lr) {
            var lr_unit_shift: u32 = 0;
            if (seq.use_128x128_superblock) {
                lr_unit_shift = br.bit() + 1;
            } else {
                lr_unit_shift = br.bit();
                if (lr_unit_shift == 1) lr_unit_shift += br.bit();
            }
            o.lr_unit_shift = @intCast(lr_unit_shift);
            if (seq.subsampling_x == 1 and seq.subsampling_y == 1 and uses_chroma_lr) o.lr_uv_shift = @intCast(br.bit());
        }
    }
    if (o.coded_lossless) {
        o.tx_mode = 0;
    } else {
        o.tx_mode = if (br.bit() == 1) 2 else 1;
    }
    if (!frame_is_intra) o.reference_select = br.bit() == 1;
    if (!frame_is_intra and o.reference_select and seq.enable_order_hint) {
        o.skip_mode_present = br.bit() == 1;
    }
    if (!o.error_resilient_mode and seq.enable_warped_motion and !frame_is_intra) {
        o.allow_warped_motion = br.bit() == 1;
    }
    o.reduced_tx_set = br.bit() == 1;
    if (!frame_is_intra) av1GlobalMotion(&br, o);
    if (seq.film_grain_params_present) av1FilmGrain(&br, seq, o);
    o.header_bits = br.bit_pos;
    if (br.bit_pos > info.payload_len * 8) return abi.ERR_PARSE;
    return abi.OK;
}
fn av1Superres(br: *Vp9Bits, seq: *const Av1Seq, o: *Av1FrameHdr) void {
    var denom: c_int = 8;
    if (seq.enable_superres and br.bit() == 1) {
        denom = @intCast(br.bits(3) + 9);
    }
    if (o.upscaled_width == 0) o.upscaled_width = o.width;
    o.width = @divTrunc(o.upscaled_width * 8 + @divTrunc(denom, 2), denom);
}
fn av1FrameSize(br: *Vp9Bits, seq: *const Av1Seq, o: *Av1FrameHdr) void {
    if (o.frame_size_override_flag) {
        o.width = @intCast(br.bits(@intCast(seq.frame_width_bits)) + 1);
        o.height = @intCast(br.bits(@intCast(seq.frame_height_bits)) + 1);
    } else {
        o.width = seq.max_width;
        o.height = seq.max_height;
    }
    o.upscaled_width = o.width;
    av1Superres(br, seq, o);
}
fn av1RenderSize(br: *Vp9Bits, o: *Av1FrameHdr) void {
    if (br.bit() == 1) {
        o.render_width = @intCast(br.bits(16) + 1);
        o.render_height = @intCast(br.bits(16) + 1);
    } else {
        o.render_width = o.upscaled_width;
        o.render_height = o.height;
    }
}
fn av1TileInfo(br: *Vp9Bits, seq: *const Av1Seq, o: *Av1FrameHdr) void {
    const sb_size: c_int = if (seq.use_128x128_superblock) 128 else 64;
    const sb_cols = @divTrunc(o.width + sb_size - 1, sb_size);
    const sb_rows = @divTrunc(o.height + sb_size - 1, sb_size);
    const max_tile_width_sb = @divTrunc(4096, sb_size);
    const max_tile_area_sb = @divTrunc(4096 * 2304, sb_size * sb_size);
    const min_log2_tile_cols = av1TileLog2(max_tile_width_sb, sb_cols);
    const max_log2_tile_cols = av1TileLog2(1, @min(sb_cols, 64));
    const max_log2_tile_rows = av1TileLog2(1, @min(sb_rows, 64));
    const min_log2_tiles = @max(min_log2_tile_cols, av1TileLog2(max_tile_area_sb, sb_rows * sb_cols));
    o.tile_cols = 1;
    o.tile_rows = 1;
    if (br.bit() == 1) {
        o.tile_cols_log2 = min_log2_tile_cols;
        while (o.tile_cols_log2 < max_log2_tile_cols) {
            if (br.bit() == 1) {
                o.tile_cols_log2 += 1;
            } else break;
        }
        const min_log2_tile_rows = @max(min_log2_tiles - o.tile_cols_log2, 0);
        o.tile_rows_log2 = min_log2_tile_rows;
        while (o.tile_rows_log2 < max_log2_tile_rows) {
            if (br.bit() == 1) {
                o.tile_rows_log2 += 1;
            } else break;
        }
        o.tile_cols = @as(c_int, 1) << @intCast(o.tile_cols_log2);
        o.tile_rows = @as(c_int, 1) << @intCast(o.tile_rows_log2);
    } else {
        var widest: c_int = 0;
        var start: c_int = 0;
        var cols: c_int = 0;
        while (start < sb_cols) {
            const max_width = @min(sb_cols - start, max_tile_width_sb);
            const width = @as(c_int, @intCast(av1Ns(br, @intCast(max_width)))) + 1;
            widest = @max(widest, width);
            start += width;
            cols += 1;
        }
        o.tile_cols = cols;
        o.tile_cols_log2 = av1TileLog2(1, cols);
        const max_tile_height_sb = if (widest > 0) @max(@divTrunc(max_tile_area_sb, widest), 1) else sb_rows;
        const min_log2_tile_rows = @max(min_log2_tiles - o.tile_cols_log2, 0);
        const max_height = @divTrunc(sb_rows + (@as(c_int, 1) << @intCast(min_log2_tile_rows)) - 1, @as(c_int, 1) << @intCast(min_log2_tile_rows));
        _ = max_height;
        start = 0;
        var rows: c_int = 0;
        while (start < sb_rows) {
            const max_h = @min(sb_rows - start, max_tile_height_sb);
            const height = @as(c_int, @intCast(av1Ns(br, @intCast(max_h)))) + 1;
            start += height;
            rows += 1;
        }
        o.tile_rows = rows;
        o.tile_rows_log2 = av1TileLog2(1, rows);
    }
    if (o.tile_cols * o.tile_rows > 1) {
        const context_update_tile_id_bits = o.tile_rows_log2 + o.tile_cols_log2;
        _ = br.bits(@intCast(context_update_tile_id_bits));
        _ = br.bits(2);
    }
}
export fn if_mse_decode_next_vpx(sb: ?*SourceBuffer, out_rgba: ?*?[*]u8, out_w: ?*c_int, out_h: ?*c_int, timestamp: ?*f64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const buffer = sb orelse return abi.ERR_INVALID;
    if (buffer.magic != source_buffer_magic) return abi.ERR_INVALID;
    const op = out_rgba orelse return abi.ERR_INVALID;
    const ow = out_w orelse return abi.ERR_INVALID;
    const oh = out_h orelse return abi.ERR_INVALID;
    op.* = null;
    ow.* = 0;
    oh.* = 0;
    if (buffer.segments == null or buffer.segment_len == 0) return abi.ERR_NOT_FOUND;
    var total: usize = 0;
    const d = mseConcatSegments(buffer, &total) orelse return abi.ERR_OOM;
    if (buffer.vpx_dec == null) {
        var info: WebmInfo = undefined;
        _ = c.memset(@ptrCast(&info), 0, @sizeOf(WebmInfo));
        var tracks: [16]WebmTrack = undefined;
        _ = c.memset(@ptrCast(&tracks), 0, @sizeOf(@TypeOf(tracks)));
        if (if_webm_parse(d, total, &info, &tracks, 16) != abi.OK) return abi.ERR_PARSE;
        var ti: usize = 0;
        while (ti < @min(info.track_count, 16)) : (ti += 1) {
            const tr = &tracks[ti];
            if (c.strcmp(@ptrCast(&tr.codec), "V_VP8") == 0 or c.strcmp(@ptrCast(&tr.codec), "V_VP9") == 0) {
                buffer.vpx_track = tr.number;
                buffer.vpx_is_vp9 = c.strcmp(@ptrCast(&tr.codec), "V_VP9") == 0;
                buffer.vpx_w = tr.width;
                buffer.vpx_h = tr.height;
                break;
            }
        }
        if (buffer.vpx_track == 0 or buffer.vpx_w <= 0 or buffer.vpx_h <= 0) {
            abi.setErr(err, errcap, "no vp8/vp9 track in mse segment");
            return abi.ERR_UNSUPPORTED;
        }
        buffer.vpx_dec = if (buffer.vpx_is_vp9) if_vp9_decoder_create() else if_vp8_decoder_create();
        if (buffer.vpx_dec == null) return abi.ERR_OOM;
    }
    if (buffer.vpx_w <= 0 or buffer.vpx_h <= 0 or buffer.vpx_w > 16384 or buffer.vpx_h > 16384) return abi.ERR_UNSUPPORTED;
    if (@as(i64, buffer.vpx_w) * @as(i64, buffer.vpx_h) > 33554432) return abi.ERR_UNSUPPORTED;
    const fw: usize = @intCast(buffer.vpx_w);
    const fh: usize = @intCast(buffer.vpx_h);
    const cw = (fw + 1) / 2;
    const ch = (fh + 1) / 2;
    const y_raw = c.malloc(fw * fh) orelse return abi.ERR_OOM;
    defer c.free(y_raw);
    const u_raw = c.malloc(cw * ch) orelse return abi.ERR_OOM;
    defer c.free(u_raw);
    const v_raw = c.malloc(cw * ch) orelse return abi.ERR_OOM;
    defer c.free(v_raw);
    const y_plane: [*]u8 = @ptrCast(y_raw);
    const u_plane: [*]u8 = @ptrCast(u_raw);
    const v_plane: [*]u8 = @ptrCast(v_raw);
    if (buffer.block_table == null or buffer.block_table_generation != buffer.generation) {
        const can_resume = buffer.block_table != null and buffer.block_table_clean and !buffer.block_table_truncated and buffer.block_table_concat_len > 0 and buffer.block_table_concat_len <= total and buffer.vpx_block <= buffer.block_table_len;
        var table_len: usize = 0;
        var table_cap: usize = 0;
        var table_timecode: u64 = 1000000;
        var table_cluster: i64 = 0;
        var table_clean = false;
        var table_truncated = false;
        var table_oom = false;
        if (can_resume) {
            buffer.block_table = webmCollectResume(d, total, 1000000, buffer.block_table_concat_len, buffer.block_table, buffer.block_table_len, buffer.block_table_cap, buffer.block_table_timecode, buffer.block_table_cluster, &table_len, &table_cap, &table_timecode, &table_cluster, &table_clean, &table_truncated, &table_oom);
        } else {
            c.free(@ptrCast(buffer.block_table));
            buffer.block_table = webmCollectResume(d, total, 1000000, 0, null, 0, 0, 1000000, 0, &table_len, &table_cap, &table_timecode, &table_cluster, &table_clean, &table_truncated, &table_oom);
        }
        if (buffer.block_table == null or table_oom) {
            c.free(@ptrCast(buffer.block_table));
            buffer.block_table = null;
            buffer.block_table_len = 0;
            buffer.block_table_cap = 0;
            buffer.block_table_concat_len = 0;
            buffer.block_table_clean = false;
            return abi.ERR_OOM;
        }
        buffer.block_table_len = table_len;
        buffer.block_table_cap = table_cap;
        buffer.block_table_timecode = table_timecode;
        buffer.block_table_cluster = table_cluster;
        buffer.block_table_clean = table_clean;
        buffer.block_table_truncated = table_truncated;
        buffer.block_table_concat_len = total;
        buffer.block_table_generation = buffer.generation;
    }
    const block_table = buffer.block_table.?;
    while (buffer.vpx_block < buffer.block_table_len) {
        const bi = buffer.vpx_block;
        const entry = block_table[bi];
        const btrack = entry.track;
        const tc = entry.timecode;
        const block: ?[*]const u8 = if (entry.len > 0) d + entry.off else null;
        const block_len = entry.len;
        const keyframe = entry.keyframe;
        buffer.vpx_block += 1;
        if (btrack != buffer.vpx_track or block == null or block_len == 0) continue;
        var dinfo: VpxDecodeInfo = undefined;
        _ = c.memset(@ptrCast(&dinfo), 0, @sizeOf(VpxDecodeInfo));
        const rc = if (buffer.vpx_is_vp9)
            if_vp9_decode_frame(buffer.vpx_dec, block.?, block_len, y_plane, u_plane, v_plane, fw, cw, &dinfo)
        else
            if_vp8_decode_frame(buffer.vpx_dec, block.?, block_len, y_plane, u_plane, v_plane, fw, cw, &dinfo);
        if (rc != abi.OK) {
            if (keyframe) return rc;
            continue;
        }
        if (!dinfo.show_frame) continue;
        const frame_ts = @as(f64, @floatFromInt(tc)) / 1000.0 + buffer.timestamp_offset;
        if (mseInRemoved(buffer, frame_ts)) continue;
        const rgba = yuv420ToRgba(y_plane, fw, u_plane, v_plane, cw, fw, fh) orelse return abi.ERR_OOM;
        op.* = rgba;
        ow.* = buffer.vpx_w;
        oh.* = buffer.vpx_h;
        if (timestamp) |t| t.* = @as(f64, @floatFromInt(tc)) / 1000.0 + buffer.timestamp_offset;
        return abi.OK;
    }
    if (buffer.block_table_truncated) return abi.ERR_UNSUPPORTED;
    return abi.ERR_NOT_FOUND;
}
fn mseResetH264State(buffer: *SourceBuffer) void {
    if (buffer.dec.ref_owned) if_h264_frame_free(&buffer.dec.ref);
    for (&buffer.dec.dpb) |*entry| {
        if (entry.owned) if_h264_frame_free(&entry.frame);
        if (entry.col) |col| c.free(@ptrCast(col));
    }
    buffer.dec = .{};
}
fn h264SampleHasIdr(sample: [*]const u8, sample_len: usize, length_size_in: usize) bool {
    const length_size = if (length_size_in >= 1 and length_size_in <= 4) length_size_in else 4;
    var pos: usize = 0;
    while (pos + length_size < sample_len) {
        var nal_len: usize = 0;
        for (0..length_size) |i| nal_len = (nal_len << 8) | sample[pos + i];
        pos += length_size;
        if (nal_len == 0 or pos + nal_len > sample_len) break;
        if ((sample[pos] & 0x1f) == 5) return true;
        pos += nal_len;
    }
    return false;
}
fn mseSeekWebm(buffer: *SourceBuffer, time_s: f64, out_keyframe_time: ?*f64) c_int {
    var total: usize = 0;
    const d = mseConcatSegments(buffer, &total) orelse return abi.ERR_OOM;
    if (buffer.vpx_track == 0) {
        var info: WebmInfo = undefined;
        var tracks: [16]WebmTrack = undefined;
        _ = c.memset(@ptrCast(&tracks), 0, @sizeOf(@TypeOf(tracks)));
        if (if_webm_parse(d, total, &info, &tracks, 16) != abi.OK) return abi.ERR_PARSE;
        for (0..@min(info.track_count, 16)) |ti| {
            const tr = &tracks[ti];
            if (c.strcmp(@ptrCast(&tr.codec), "V_VP8") == 0 or c.strcmp(@ptrCast(&tr.codec), "V_VP9") == 0) {
                buffer.vpx_track = tr.number;
                buffer.vpx_is_vp9 = c.strcmp(@ptrCast(&tr.codec), "V_VP9") == 0;
                buffer.vpx_w = tr.width;
                buffer.vpx_h = tr.height;
                break;
            }
        }
        if (buffer.vpx_track == 0) return abi.ERR_UNSUPPORTED;
    }
    var info: WebmInfo = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(WebmInfo));
    var ctx = WebmCtx{ .data = d, .len = total, .info = &info, .tracks = null, .track_cap = 0, .cur_track = null, .timecode_scale = 1000000, .duration_value = 0, .block_target = -1, .block_found = false, .block_track = 0, .block_timecode = 0, .block_off = 0, .block_len = 0, .block_keyframe = false, .block_counter = 0, .cluster_timestamp = 0 };
    ctx.seek_track = buffer.vpx_track;
    ctx.seek_target_ms = ebmlMsClamp(@floor((time_s - buffer.timestamp_offset) * 1000.0 + 0.5));
    webmWalk(&ctx, 0, total, 0);
    if (ctx.seek_best_index < 0) return abi.ERR_NOT_FOUND;
    if (buffer.vpx_dec) |dec| {
        if (buffer.vpx_is_vp9) if_vp9_decoder_destroy(dec) else if_vp8_decoder_destroy(dec);
        buffer.vpx_dec = null;
    }
    buffer.vpx_block = @intCast(ctx.seek_best_index);
    if (out_keyframe_time) |o| o.* = @as(f64, @floatFromInt(ctx.seek_best_ms)) / 1000.0 + buffer.timestamp_offset;
    return abi.OK;
}
fn mseSeekMp4(buffer: *SourceBuffer, time_s: f64, out_keyframe_time: ?*f64) c_int {
    var best_segment: ?usize = null;
    var best_sample: usize = 0;
    var best_time: f64 = -1;
    for (0..buffer.segment_len) |si| {
        const segment = buffer.segments.?[si];
        const d = segment.data orelse continue;
        _ = mp4H264Config(d, segment.len, &buffer.dec);
        const ts = mp4TrackTimescale(d, segment.len);
        if (ts != 0) buffer.dec_timescale = ts;
        mp4TrexDefaults(d, segment.len, &buffer.dec_default_duration, &buffer.dec_default_size);
        var frag = FragSample{};
        if (mp4FragSampleForTrack(d, segment.len, 0, buffer.dec_default_duration, buffer.dec_default_size, buffer.dec_video_track_id, &frag)) {
            var idx: usize = 0;
            while (idx < frag.count) : (idx += 1) {
                var item = FragSample{};
                if (!mp4FragSampleForTrack(d, segment.len, idx, buffer.dec_default_duration, buffer.dec_default_size, buffer.dec_video_track_id, &item)) break;
                const sample_time = if (buffer.dec_timescale != 0 and item.decode_time != 0)
                    @as(f64, @floatFromInt(item.decode_time)) / @as(f64, @floatFromInt(buffer.dec_timescale))
                else
                    segment.timestamp;
                if (sample_time <= time_s + 0.0005 and sample_time >= best_time and h264SampleHasIdr(d + item.off, item.len, buffer.dec.length_size)) {
                    best_segment = si;
                    best_sample = idx;
                    best_time = sample_time;
                }
            }
            continue;
        }
        var info: Mp4Info = undefined;
        var tracks: [16]Mp4Track = undefined;
        _ = c.memset(@ptrCast(&info), 0, @sizeOf(Mp4Info));
        _ = c.memset(@ptrCast(&tracks), 0, @sizeOf(@TypeOf(tracks)));
        if (if_mp4_parse(d, segment.len, &info, &tracks, 16) != abi.OK or !info.has_moov) continue;
        var track_index: ?usize = null;
        for (0..@min(info.track_count, 16)) |ti| {
            if (c.memcmp(&tracks[ti].codec, "avc1", 4) == 0 or c.memcmp(&tracks[ti].codec, "encv", 4) == 0) {
                track_index = ti;
                buffer.dec_video_track_id = @intCast(tracks[ti].track_id);
                if (tracks[ti].timescale != 0) buffer.dec_timescale = tracks[ti].timescale;
                break;
            }
        }
        const ti = track_index orelse continue;
        var idx: usize = 0;
        while (idx < 1000000) : (idx += 1) {
            var sample: ?[*]const u8 = null;
            var sample_len: usize = 0;
            var pts: u64 = 0;
            if (if_mp4_sample(d, segment.len, ti, idx, &sample, &sample_len, &pts) != abi.OK) break;
            const sample_time = segment.timestamp + if (buffer.dec_timescale != 0) @as(f64, @floatFromInt(pts)) / @as(f64, @floatFromInt(buffer.dec_timescale)) else 0;
            if (sample_time <= time_s + 0.0005 and sample_time >= best_time and sample != null and h264SampleHasIdr(sample.?, sample_len, buffer.dec.length_size)) {
                best_segment = si;
                best_sample = idx;
                best_time = sample_time;
            }
        }
    }
    const si = best_segment orelse return abi.ERR_NOT_FOUND;
    mseResetH264State(buffer);
    buffer.dec_segment = si;
    buffer.dec_sample = best_sample;
    if (out_keyframe_time) |o| o.* = best_time;
    return abi.OK;
}
export fn if_mse_seek(sb: ?*SourceBuffer, time_s: f64, out_keyframe_time: ?*f64) callconv(.c) c_int {
    const buffer = sb orelse return abi.ERR_INVALID;
    if (buffer.magic != source_buffer_magic) return abi.ERR_INVALID;
    if (!(time_s >= 0) or time_s > 10000000) return abi.ERR_INVALID;
    if (buffer.segments == null or buffer.segment_len == 0) return abi.ERR_NOT_FOUND;
    const first = buffer.segments.?[0];
    const fd = first.data orelse return abi.ERR_NOT_FOUND;
    if (first.len >= 4 and fd[0] == 0x1a and fd[1] == 0x45 and fd[2] == 0xdf and fd[3] == 0xa3) {
        return mseSeekWebm(buffer, time_s, out_keyframe_time);
    }
    return mseSeekMp4(buffer, time_s, out_keyframe_time);
}
fn frameAtMp4Frag(d: [*]const u8, len: usize, time_s: f64, out_rgba: *?[*]u8, out_w: *c_int, out_h: *c_int, out_time: ?*f64, err: ?[*]u8, errcap: usize) c_int {
    const ms = if_mse_create() orelse return abi.ERR_OOM;
    defer if_mse_destroy(ms);
    const sb = if_mse_add_source_buffer(ms, "video/mp4", 9) orelse return abi.ERR_OOM;
    if (if_mse_append_buffer_auto(sb, d, len) != abi.OK) return abi.ERR_PARSE;
    var prev: H264Frame = undefined;
    _ = c.memset(@ptrCast(&prev), 0, @sizeOf(H264Frame));
    var have_prev = false;
    var prev_ts: f64 = 0;
    defer if (have_prev) if_h264_frame_free(&prev);
    var guard: usize = 0;
    while (guard < 100000) : (guard += 1) {
        var frame: H264Frame = undefined;
        _ = c.memset(@ptrCast(&frame), 0, @sizeOf(H264Frame));
        var ts: f64 = 0;
        var dur: f64 = 0;
        const rc = if_mse_decode_next_h264(sb, &frame, &ts, &dur, err, errcap);
        if (rc != abi.OK) {
            if_h264_frame_free(&frame);
            if (!have_prev) return rc;
            break;
        }
        if (frame.width <= 0 or frame.height <= 0 or frame.y == null) {
            if_h264_frame_free(&frame);
            continue;
        }
        if (ts > time_s and have_prev) {
            const w: usize = @intCast(prev.width);
            const h: usize = @intCast(prev.height);
            const rgba = yuv420ToRgba(prev.y.?, w, prev.u.?, prev.v.?, (w + 1) / 2, w, h);
            if_h264_frame_free(&frame);
            if (rgba == null) return abi.ERR_OOM;
            out_rgba.* = rgba;
            out_w.* = @intCast(w);
            out_h.* = @intCast(h);
            if (out_time) |t| t.* = prev_ts;
            return abi.OK;
        }
        if (have_prev) if_h264_frame_free(&prev);
        prev = frame;
        prev_ts = ts;
        have_prev = true;
        if (ts >= time_s) break;
    }
    if (!have_prev) return abi.ERR_NOT_FOUND;
    if (err) |e| {
        if (errcap > 0) e[0] = 0;
    }
    const w: usize = @intCast(prev.width);
    const h: usize = @intCast(prev.height);
    const rgba = yuv420ToRgba(prev.y.?, w, prev.u.?, prev.v.?, (w + 1) / 2, w, h) orelse return abi.ERR_OOM;
    out_rgba.* = rgba;
    out_w.* = @intCast(w);
    out_h.* = @intCast(h);
    if (out_time) |t| t.* = prev_ts;
    return abi.OK;
}

const VideoPlayerPcm = extern struct { samples: ?[*]f32, frames: usize, channels: c_int, sample_rate: c_int };
extern fn if_audio_decode_any(data: ?[*]const u8, len: usize, out: ?*VideoPlayerPcm, format_out: ?*c_int, err: ?[*]u8, errcap: usize) callconv(.c) c_int;
extern fn if_audio_decode_slice_any(data: ?[*]const u8, len: usize, start_s: f64, duration_s: f64, out: ?*VideoPlayerPcm, format_out: ?*c_int, err: ?[*]u8, errcap: usize) callconv(.c) c_int;
const VideoPlayerFrame = struct {
    rgba: ?[*]u8 = null,
    w: c_int = 0,
    h: c_int = 0,
    ts: f64 = 0,
    have: bool = false,
};
const video_player_magic: u32 = 0x56504c59;
const VideoPlayer = struct {
    magic: u32 = 0,
    data: [*]u8,
    len: usize,
    data_cap: usize = 0,
    audio_data: ?[*]u8 = null,
    audio_len: usize = 0,
    audio_cap: usize = 0,
    stream_open: bool = false,
    probe: VideoProbe,
    ms: ?*MediaSource = null,
    sb: ?*SourceBuffer = null,
    pending: VideoPlayerFrame = .{},
    peek: VideoPlayerFrame = .{},
    current: VideoPlayerFrame = .{},
    current_dur: f64 = 0,
    eof: bool = false,
    frames_read: usize = 0,
    clock: f64 = 0,
    paused: bool = true,
    ended: bool = false,
    rate: f64 = 1,
    loop: bool = false,
    volume: f64 = 1,
    muted: bool = false,
    presented: usize = 0,
    dropped: usize = 0,
    loops: usize = 0,
};
fn videoPlayerReset(p: *VideoPlayer) c_int {
    if (p.pending.rgba) |r| c.free(@ptrCast(r));
    if (p.peek.rgba) |r| c.free(@ptrCast(r));
    if (p.current.rgba) |r| c.free(@ptrCast(r));
    p.pending = .{};
    p.peek = .{};
    p.current = .{};
    p.current_dur = 0;
    p.eof = false;
    p.frames_read = 0;
    if (p.ms) |ms| if_mse_destroy(ms);
    p.ms = if_mse_create() orelse return abi.ERR_OOM;
    const mime: []const u8 = if (p.probe.codec == 264) "video/mp4" else "video/webm";
    p.sb = if_mse_add_source_buffer(p.ms, mime.ptr, mime.len) orelse return abi.ERR_OOM;
    return if_mse_append_buffer_auto(p.sb, p.data, p.len);
}
fn videoPlayerDecodeOne(p: *VideoPlayer, out: *VideoPlayerFrame, err: ?[*]u8, errcap: usize) c_int {
    out.* = .{};
    if (p.probe.codec == 8 or p.probe.codec == 9) {
        var rgba: ?[*]u8 = null;
        var w: c_int = 0;
        var h: c_int = 0;
        var ts: f64 = 0;
        const rc = if_mse_decode_next_vpx(p.sb, &rgba, &w, &h, &ts, err, errcap);
        if (rc != abi.OK) return rc;
        out.* = .{ .rgba = rgba, .w = w, .h = h, .ts = ts, .have = true };
        return abi.OK;
    }
    if (p.probe.codec == 264) {
        var guard: usize = 0;
        while (guard < 100000) : (guard += 1) {
            var frame: H264Frame = undefined;
            _ = c.memset(@ptrCast(&frame), 0, @sizeOf(H264Frame));
            var ts: f64 = 0;
            var dur: f64 = 0;
            const rc = if_mse_decode_next_h264(p.sb, &frame, &ts, &dur, err, errcap);
            if (rc != abi.OK) {
                if_h264_frame_free(&frame);
                return rc;
            }
            if (frame.width <= 0 or frame.height <= 0 or frame.y == null) {
                if_h264_frame_free(&frame);
                continue;
            }
            const w: usize = @intCast(frame.width);
            const h: usize = @intCast(frame.height);
            const rgba = yuv420ToRgba(frame.y.?, w, frame.u.?, frame.v.?, (w + 1) / 2, w, h);
            if_h264_frame_free(&frame);
            if (rgba == null) return abi.ERR_OOM;
            out.* = .{ .rgba = rgba, .w = @intCast(w), .h = @intCast(h), .ts = ts, .have = true };
            return abi.OK;
        }
        return abi.ERR_NOT_FOUND;
    }
    abi.setErr(err, errcap, "video player codec unsupported");
    return abi.ERR_UNSUPPORTED;
}
fn videoPlayerFill(p: *VideoPlayer, err: ?[*]u8, errcap: usize) void {
    if (!p.pending.have and !p.eof) {
        if (p.peek.have) {
            p.pending = p.peek;
            p.peek = .{};
        } else if (videoPlayerDecodeOne(p, &p.pending, err, errcap) != abi.OK) {
            p.eof = true;
        }
    }
    if (p.pending.have and !p.peek.have and !p.eof) {
        if (videoPlayerDecodeOne(p, &p.peek, err, errcap) != abi.OK) p.eof = true;
    }
}
export fn if_video_player_open(data: ?[*]const u8, len: usize, out_probe: ?*VideoProbe, err: ?[*]u8, errcap: usize) callconv(.c) ?*VideoPlayer {
    const d = data orelse return null;
    if (len > 536870912) return null;
    var probe: VideoProbe = undefined;
    _ = c.memset(@ptrCast(&probe), 0, @sizeOf(VideoProbe));
    if (if_video_probe(d, len, &probe) != abi.OK) {
        abi.setErr(err, errcap, "video player probe failed");
        return null;
    }
    if (probe.codec != 8 and probe.codec != 9 and probe.codec != 264) {
        abi.setErr(err, errcap, if (probe.codec == 1) "av1 pixel decode unsupported" else "video player codec unsupported");
        return null;
    }
    const raw = c.malloc(@sizeOf(VideoPlayer)) orelse return null;
    const p: *VideoPlayer = @ptrCast(@alignCast(raw));
    const copy_raw = c.malloc(if (len == 0) 1 else len) orelse {
        c.free(raw);
        return null;
    };
    const copy: [*]u8 = @ptrCast(copy_raw);
    _ = c.memcpy(copy, d, len);
    p.* = .{ .magic = video_player_magic, .data = copy, .len = len, .data_cap = if (len == 0) 1 else len, .probe = probe };
    if (videoPlayerReset(p) != abi.OK) {
        if_video_player_close(p);
        abi.setErr(err, errcap, "video player append failed");
        return null;
    }
    if (out_probe) |o| o.* = probe;
    return p;
}
export fn if_video_player_close(p_in: ?*VideoPlayer) callconv(.c) void {
    const p = p_in orelse return;
    if (p.magic != video_player_magic) return;
    p.magic = 0;
    if (p.pending.rgba) |r| c.free(@ptrCast(r));
    if (p.peek.rgba) |r| c.free(@ptrCast(r));
    if (p.current.rgba) |r| c.free(@ptrCast(r));
    p.pending = .{};
    p.peek = .{};
    p.current = .{};
    if (p.ms) |ms| if_mse_destroy(ms);
    p.ms = null;
    p.sb = null;
    if (p.audio_data) |ad| c.free(@ptrCast(ad));
    p.audio_data = null;
    p.audio_len = 0;
    p.audio_cap = 0;
    c.free(@ptrCast(p.data));
    p.len = 0;
    p.data_cap = 0;
    p.eof = true;
    p.ended = true;
    quarantineFree(@ptrCast(p));
}
export fn if_video_player_append(p_in: ?*VideoPlayer, data: ?[*]const u8, len: usize, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (len == 0 or len > 268435456 or p.len + len > 536870912 or p.len + p.audio_len + len > 536870912) return abi.ERR_INVALID;
    if (p.len + len > p.data_cap) {
        var new_cap: usize = if (p.data_cap == 0) 65536 else p.data_cap;
        while (new_cap < p.len + len) new_cap *= 2;
        if (new_cap > 536870912) new_cap = 536870912;
        const raw = c.realloc(@ptrCast(p.data), new_cap) orelse return abi.ERR_OOM;
        p.data = @ptrCast(raw);
        p.data_cap = new_cap;
    }
    _ = c.memcpy(p.data + p.len, d, len);
    p.len += len;
    p.stream_open = true;
    p.eof = false;
    if (p.sb) |sb| {
        const rc = if_mse_append_buffer_auto(sb, d, len);
        if (rc != abi.OK) return rc;
    }
    var probe: VideoProbe = undefined;
    _ = c.memset(@ptrCast(&probe), 0, @sizeOf(VideoProbe));
    if (if_video_probe(p.data, p.len, &probe) == abi.OK and probe.duration_s > p.probe.duration_s) p.probe.duration_s = probe.duration_s;
    _ = err;
    _ = errcap;
    return abi.OK;
}
export fn if_video_player_append_audio(p_in: ?*VideoPlayer, data: ?[*]const u8, len: usize, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (len == 0 or len > 268435456 or p.audio_len + len > 536870912 or p.len + p.audio_len + len > 536870912) return abi.ERR_INVALID;
    if (p.audio_len + len > p.audio_cap) {
        var new_cap: usize = if (p.audio_cap == 0) 65536 else p.audio_cap;
        while (new_cap < p.audio_len + len) new_cap *= 2;
        if (new_cap > 536870912) new_cap = 536870912;
        const raw = c.realloc(@ptrCast(p.audio_data), new_cap) orelse return abi.ERR_OOM;
        p.audio_data = @ptrCast(raw);
        p.audio_cap = new_cap;
    }
    _ = c.memcpy(p.audio_data.? + p.audio_len, d, len);
    p.audio_len += len;
    p.probe.has_audio = true;
    p.stream_open = true;
    _ = err;
    _ = errcap;
    return abi.OK;
}
export fn if_video_player_set_stream_open(p_in: ?*VideoPlayer, open: bool) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    p.stream_open = open;
    if (open) p.eof = false;
    return abi.OK;
}
export fn if_video_player_next(p_in: ?*VideoPlayer, out_rgba: ?*?[*]u8, out_w: ?*c_int, out_h: ?*c_int, out_ts: ?*f64, out_dur: ?*f64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    const op = out_rgba orelse return abi.ERR_INVALID;
    op.* = null;
    videoPlayerFill(p, err, errcap);
    if (!p.pending.have) return abi.ERR_NOT_FOUND;
    const frame = p.pending;
    p.pending = .{};
    p.frames_read += 1;
    op.* = frame.rgba;
    if (out_w) |v| v.* = frame.w;
    if (out_h) |v| v.* = frame.h;
    if (out_ts) |v| v.* = frame.ts;
    if (out_dur) |v| {
        v.* = if (p.peek.have) p.peek.ts - frame.ts else if (p.probe.duration_s > frame.ts) p.probe.duration_s - frame.ts else 0;
        if (v.* < 0) v.* = 0;
    }
    return abi.OK;
}
export fn if_video_player_seek(p_in: ?*VideoPlayer, time_s_in: f64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    var time_s = time_s_in;
    if (!(time_s >= 0)) time_s = 0;
    if (time_s > 10000000) time_s = 10000000;
    if (p.probe.duration_s > 0 and time_s > p.probe.duration_s) time_s = p.probe.duration_s;
    p.clock = time_s;
    p.ended = false;
    if (p.sb != null and if_mse_seek(p.sb, time_s, null) == abi.OK) {
        if (p.pending.rgba) |r| c.free(@ptrCast(r));
        if (p.peek.rgba) |r| c.free(@ptrCast(r));
        if (p.current.rgba) |r| c.free(@ptrCast(r));
        p.pending = .{};
        p.peek = .{};
        p.current = .{};
        p.current_dur = 0;
        p.eof = false;
    } else {
        const rc = videoPlayerReset(p);
        if (rc != abi.OK) return rc;
    }
    var guard: usize = 0;
    while (guard < 1000000) : (guard += 1) {
        videoPlayerFill(p, err, errcap);
        if (!p.pending.have) return abi.ERR_NOT_FOUND;
        if (!p.peek.have or p.peek.ts > time_s) return abi.OK;
        if (p.pending.rgba) |r| c.free(@ptrCast(r));
        p.pending = .{};
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_video_player_audio(p_in: ?*VideoPlayer, out: ?*VideoPlayerPcm, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(o), 0, @sizeOf(VideoPlayerPcm));
    if (!p.probe.has_audio) {
        abi.setErr(err, errcap, "video has no audio track");
        return abi.ERR_NOT_FOUND;
    }
    var fmt: c_int = 0;
    const rc = if (p.audio_data) |ad| if_audio_decode_any(ad, p.audio_len, o, &fmt, err, errcap) else if_audio_decode_any(p.data, p.len, o, &fmt, err, errcap);
    if (rc == abi.OK and p.probe.duration_s > 0 and p.probe.duration_s <= 10000000 and o.sample_rate > 0 and o.sample_rate <= 768000) {
        const want: usize = @intFromFloat(@round(p.probe.duration_s * @as(f64, @floatFromInt(o.sample_rate))));
        if (o.frames > want and o.frames - want < @as(usize, @intCast(o.sample_rate)) / 5) o.frames = want;
    }
    return rc;
}
export fn if_video_player_audio_free(pcm: ?*VideoPlayerPcm) callconv(.c) void {
    const o = pcm orelse return;
    if (o.samples) |s| c.free(@ptrCast(s));
    o.samples = null;
    o.frames = 0;
}
export fn if_video_player_audio_slice(p_in: ?*VideoPlayer, start_s: f64, duration_s: f64, out: ?*VideoPlayerPcm, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(o), 0, @sizeOf(VideoPlayerPcm));
    if (!(start_s >= 0) or !(duration_s > 0) or start_s > 10000000 or duration_s > 10000000) return abi.ERR_INVALID;
    if (!p.probe.has_audio) {
        abi.setErr(err, errcap, "video has no audio track");
        return abi.ERR_NOT_FOUND;
    }
    var dur = duration_s;
    if (p.probe.duration_s > 0) {
        if (start_s >= p.probe.duration_s) {
            abi.setErr(err, errcap, "audio slice beyond duration");
            return abi.ERR_NOT_FOUND;
        }
        if (start_s + dur > p.probe.duration_s) dur = p.probe.duration_s - start_s;
    }
    var fmt: c_int = 0;
    if (p.audio_data) |ad| return if_audio_decode_slice_any(ad, p.audio_len, start_s, dur, o, &fmt, err, errcap);
    return if_audio_decode_slice_any(p.data, p.len, start_s, dur, o, &fmt, err, errcap);
}
const VideoPlayerState = extern struct {
    current_time: f64,
    duration: f64,
    playback_rate: f64,
    volume: f64,
    buffered_start: f64,
    buffered_end: f64,
    frame_ts: f64,
    frame_dur: f64,
    paused: bool,
    ended: bool,
    loop: bool,
    muted: bool,
    waiting: bool,
    ready_state: c_int,
    width: c_int,
    height: c_int,
    presented_frames: usize,
    dropped_frames: usize,
    loops: usize,
};
const VideoPlayerTick = extern struct {
    state: VideoPlayerState,
    rgba: ?[*]const u8,
    presented: bool,
    audio_from_s: f64,
    audio_to_s: f64,
    audio_wrapped: bool,
};
fn videoPlayerBuffered(p: *VideoPlayer, start: *f64, end: *f64) void {
    start.* = 0;
    end.* = 0;
    if (p.sb) |sb| {
        var starts: [64]f64 = undefined;
        var ends: [64]f64 = undefined;
        var buffered_count: usize = 0;
        const buffered_rc = if_mse_buffered_ex(sb, &starts, &ends, 64, &buffered_count);
        const n = if (buffered_rc == abi.OK) buffered_count else 0;
        var i: usize = 0;
        while (i < n and i < 64) : (i += 1) {
            if (p.clock >= starts[i] - 0.001 and p.clock <= ends[i] + 0.001) {
                start.* = starts[i];
                end.* = ends[i];
                break;
            }
            if (ends[i] > end.*) {
                start.* = starts[i];
                end.* = ends[i];
            }
        }
    }
    if (end.* <= 0 and p.probe.duration_s > 0) end.* = p.probe.duration_s;
    if (p.probe.duration_s > 0 and end.* > p.probe.duration_s) end.* = p.probe.duration_s;
}
fn videoPlayerFillState(p: *VideoPlayer, out: *VideoPlayerState) void {
    var bs: f64 = 0;
    var be: f64 = 0;
    videoPlayerBuffered(p, &bs, &be);
    const waiting = !p.ended and (p.clock > be + 0.001 or (p.stream_open and be > 0 and p.clock >= be - 0.001 and (p.probe.duration_s <= 0 or be < p.probe.duration_s - 0.001)));
    out.* = .{
        .current_time = p.clock,
        .duration = p.probe.duration_s,
        .playback_rate = p.rate,
        .volume = if (p.muted) 0 else p.volume,
        .buffered_start = bs,
        .buffered_end = be,
        .frame_ts = if (p.current.have) p.current.ts else p.clock,
        .frame_dur = p.current_dur,
        .paused = p.paused,
        .ended = p.ended,
        .loop = p.loop,
        .muted = p.muted,
        .waiting = waiting,
        .ready_state = if (waiting) 2 else if (be - p.clock >= 1 or p.ended) 4 else 3,
        .width = if (p.current.have) p.current.w else p.probe.width,
        .height = if (p.current.have) p.current.h else p.probe.height,
        .presented_frames = p.presented,
        .dropped_frames = p.dropped,
        .loops = p.loops,
    };
}
fn videoPlayerPresent(p: *VideoPlayer, err: ?[*]u8, errcap: usize) bool {
    var presented = false;
    var guard: usize = 0;
    while (guard < 1000000) : (guard += 1) {
        videoPlayerFill(p, err, errcap);
        if (!p.pending.have) break;
        const dur = if (p.peek.have) p.peek.ts - p.pending.ts else if (p.probe.duration_s > p.pending.ts) p.probe.duration_s - p.pending.ts else 0;
        if (p.pending.ts > p.clock + 0.0005) break;
        if (dur > 0 and p.pending.ts + dur <= p.clock + 0.0005 and p.peek.have) {
            if (p.current.have and p.pending.ts > p.current.ts) p.dropped += 1;
            if (p.pending.rgba) |r| c.free(@ptrCast(r));
            p.pending = .{};
            continue;
        }
        if (!p.current.have or p.current.ts != p.pending.ts) {
            if (p.current.rgba) |r| c.free(@ptrCast(r));
            p.current = p.pending;
            p.pending = .{};
            p.current_dur = if (dur > 0) dur else 0;
            p.presented += 1;
            p.frames_read += 1;
            presented = true;
        } else {
            if (p.pending.rgba) |r| c.free(@ptrCast(r));
            p.pending = .{};
        }
        break;
    }
    return presented;
}
export fn if_video_player_play(p_in: ?*VideoPlayer, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    if (p.ended) {
        const rc = if_video_player_seek(p, 0, err, errcap);
        if (rc != abi.OK) return rc;
    }
    p.paused = false;
    p.ended = false;
    return abi.OK;
}
export fn if_video_player_pause(p_in: ?*VideoPlayer) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    p.paused = true;
    return abi.OK;
}
export fn if_video_player_set_rate(p_in: ?*VideoPlayer, rate: f64) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    if (!(rate > 0)) return abi.ERR_INVALID;
    p.rate = if (rate < 0.0625) 0.0625 else if (rate > 16) 16 else rate;
    return abi.OK;
}
export fn if_video_player_set_loop(p_in: ?*VideoPlayer, loop: bool) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    p.loop = loop;
    return abi.OK;
}
export fn if_video_player_set_volume(p_in: ?*VideoPlayer, volume: f64, muted: bool) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    p.volume = if (!(volume >= 0)) 0 else if (volume > 1) 1 else volume;
    p.muted = muted;
    return abi.OK;
}
export fn if_video_player_state(p_in: ?*VideoPlayer, out: ?*VideoPlayerState) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    videoPlayerFillState(p, o);
    return abi.OK;
}
export fn if_video_player_tick(p_in: ?*VideoPlayer, host_dt_s: f64, out: ?*VideoPlayerTick, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(o), 0, @sizeOf(VideoPlayerTick));
    const from = p.clock;
    var wrapped = false;
    if (!p.paused and !p.ended and host_dt_s > 0) {
        p.clock += @min(host_dt_s, 10000000) * p.rate;
        if (p.stream_open) {
            var bs: f64 = 0;
            var be: f64 = 0;
            videoPlayerBuffered(p, &bs, &be);
            if (be > 0 and p.clock > be and (p.probe.duration_s <= 0 or be < p.probe.duration_s - 0.001)) p.clock = be;
        }
        if (p.probe.duration_s > 0 and p.clock >= p.probe.duration_s) {
            if (p.loop) {
                const wraps = @floor(p.clock / p.probe.duration_s);
                p.clock -= wraps * p.probe.duration_s;
                if (p.clock >= p.probe.duration_s) p.clock = 0;
                if (p.clock < 0) p.clock = 0;
                p.loops +|= @as(usize, @intFromFloat(@min(wraps, 1000000000)));
                wrapped = true;
                const target = p.clock;
                const rc = if_video_player_seek(p, target, err, errcap);
                if (rc != abi.OK and rc != abi.ERR_NOT_FOUND) return rc;
                p.paused = false;
            } else {
                p.clock = p.probe.duration_s;
                p.ended = true;
                p.paused = true;
            }
        }
    }
    o.presented = videoPlayerPresent(p, err, errcap);
    o.rgba = if (p.current.have) p.current.rgba else null;
    o.audio_from_s = from;
    o.audio_to_s = p.clock;
    o.audio_wrapped = wrapped;
    videoPlayerFillState(p, &o.state);
    return abi.OK;
}
export fn if_video_player_audio_cursor(p_in: ?*VideoPlayer, sample_rate: c_int, pcm_frames: usize, out_offset: ?*usize, out_gain: ?*f64) callconv(.c) c_int {
    const p = p_in orelse return abi.ERR_INVALID;
    if (p.magic != video_player_magic) return abi.ERR_INVALID;
    if (sample_rate <= 0 or sample_rate > 768000) return abi.ERR_INVALID;
    if (!(p.clock >= 0) or p.clock > 10000000) return abi.ERR_INVALID;
    var offset: usize = @intFromFloat(@round(p.clock * @as(f64, @floatFromInt(sample_rate))));
    if (offset > pcm_frames) offset = pcm_frames;
    if (out_offset) |v| v.* = offset;
    if (out_gain) |v| v.* = if (p.muted) 0 else p.volume;
    return abi.OK;
}

const Av1WalkFrame = extern struct {
    obu_type: c_int,
    frame_type: c_int,
    show_frame: bool,
    showable_frame: bool,
    show_existing: bool,
    order_hint: c_int,
    refresh_flags: c_int,
    width: c_int,
    height: c_int,
    render_width: c_int,
    render_height: c_int,
    base_q_idx: c_int,
    tile_cols: c_int,
    tile_rows: c_int,
    header_bits: usize,
    payload_len: usize,
    tile_bytes: usize,
    ref_valid_mask: c_int,
    temporal_id: c_int,
    spatial_id: c_int,
};
fn av1WalkObus(d: [*]const u8, len: usize, seq: *Av1Seq, have_seq: *bool, ref_w: *[8]c_int, ref_h: *[8]c_int, ref_order: *[8]c_int, ref_valid: *[8]bool, out: ?[*]Av1WalkFrame, cap: usize, count: *usize) void {
    var pos: usize = 0;
    while (pos < len) {
        var info: Av1Info = undefined;
        if (if_av1_parse_obu(d + pos, len - pos, &info) != abi.OK) return;
        const payload = d + pos + info.header_len;
        if (info.obu_type == 1) {
            if (av1ParseSeqPayload(payload, info.payload_len, seq) == abi.OK) have_seq.* = true;
        } else if ((info.obu_type == 3 or info.obu_type == 6) and have_seq.*) {
            var hdr: Av1FrameHdr = undefined;
            const rc = if_av1_parse_frame_header(d + pos, info.header_len + info.payload_len, seq, ref_w, ref_h, &hdr);
            if (rc == abi.OK) {
                if (hdr.show_existing_frame) {
                    const idx: usize = @intCast(@max(0, @min(7, hdr.frame_to_show_map_idx)));
                    if (out != null and count.* < cap) {
                        var mask: c_int = 0;
                        for (0..8) |i| {
                            if (ref_valid[i]) mask |= @as(c_int, 1) << @intCast(i);
                        }
                        out.?[count.*] = .{ .obu_type = info.obu_type, .frame_type = hdr.frame_type, .show_frame = true, .showable_frame = hdr.showable_frame, .show_existing = true, .order_hint = ref_order[idx], .refresh_flags = hdr.refresh_frame_flags, .width = ref_w[idx], .height = ref_h[idx], .render_width = hdr.render_width, .render_height = hdr.render_height, .base_q_idx = hdr.base_q_idx, .tile_cols = hdr.tile_cols, .tile_rows = hdr.tile_rows, .header_bits = hdr.header_bits, .payload_len = info.payload_len, .tile_bytes = 0, .ref_valid_mask = mask, .temporal_id = info.temporal_id, .spatial_id = info.spatial_id };
                    }
                    count.* += 1;
                    if (hdr.frame_type == 0) {
                        for (0..8) |i| {
                            ref_valid[i] = ref_valid[idx];
                            ref_w[i] = ref_w[idx];
                            ref_h[i] = ref_h[idx];
                            ref_order[i] = ref_order[idx];
                        }
                    } else if (hdr.refresh_frame_flags != 0) {
                        for (0..8) |i| {
                            if ((hdr.refresh_frame_flags & (@as(c_int, 1) << @intCast(i))) != 0) {
                                ref_valid[i] = ref_valid[idx];
                                ref_w[i] = ref_w[idx];
                                ref_h[i] = ref_h[idx];
                                ref_order[i] = ref_order[idx];
                            }
                        }
                    }
                } else {
                    for (0..8) |i| {
                        if ((hdr.refresh_frame_flags & (@as(c_int, 1) << @intCast(i))) != 0) {
                            ref_valid[i] = true;
                            ref_w[i] = hdr.width;
                            ref_h[i] = hdr.height;
                            ref_order[i] = hdr.order_hint;
                        }
                    }
                    var mask: c_int = 0;
                    for (0..8) |i| {
                        if (ref_valid[i]) mask |= @as(c_int, 1) << @intCast(i);
                    }
                    const header_bytes = (hdr.header_bits + 8) / 8;
                    if (out != null and count.* < cap) {
                        out.?[count.*] = .{ .obu_type = info.obu_type, .frame_type = hdr.frame_type, .show_frame = hdr.show_frame, .showable_frame = hdr.showable_frame, .show_existing = false, .order_hint = hdr.order_hint, .refresh_flags = hdr.refresh_frame_flags, .width = hdr.width, .height = hdr.height, .render_width = hdr.render_width, .render_height = hdr.render_height, .base_q_idx = hdr.base_q_idx, .tile_cols = hdr.tile_cols, .tile_rows = hdr.tile_rows, .header_bits = hdr.header_bits, .payload_len = info.payload_len, .tile_bytes = if (info.payload_len > header_bytes) info.payload_len - header_bytes else 0, .ref_valid_mask = mask, .temporal_id = info.temporal_id, .spatial_id = info.spatial_id };
                    }
                    count.* += 1;
                }
            }
        }
        pos += info.header_len + info.payload_len;
    }
}
export fn if_av1_walk(data: ?[*]const u8, len: usize, out: ?[*]Av1WalkFrame, cap: usize, out_count: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    var seq: Av1Seq = undefined;
    _ = c.memset(@ptrCast(&seq), 0, @sizeOf(Av1Seq));
    var have_seq = false;
    var ref_w: [8]c_int = @splat(0);
    var ref_h: [8]c_int = @splat(0);
    var ref_order: [8]c_int = @splat(0);
    var ref_valid: [8]bool = @splat(false);
    var count: usize = 0;
    if (len >= 32 and tagEq(d, 0, "DKIF")) {
        var pos: usize = 32;
        while (pos + 12 <= len) {
            const frame_len = rd32le(d, pos);
            pos += 12;
            if (pos + frame_len > len) break;
            av1WalkObus(d + pos, frame_len, &seq, &have_seq, &ref_w, &ref_h, &ref_order, &ref_valid, out, cap, &count);
            pos += frame_len;
        }
    } else {
        av1WalkObus(d, len, &seq, &have_seq, &ref_w, &ref_h, &ref_order, &ref_valid, out, cap, &count);
    }
    if (out_count) |o| o.* = count;
    return if (count > 0) abi.OK else abi.ERR_NOT_FOUND;
}
fn rd32le(d: [*]const u8, off: usize) u32 {
    return @as(u32, d[off]) | (@as(u32, d[off + 1]) << 8) | (@as(u32, d[off + 2]) << 16) | (@as(u32, d[off + 3]) << 24);
}
const Av1TileGroup = extern struct {
    tile_start: c_int,
    tile_end: c_int,
    tile_count: c_int,
    first_tile_len: usize,
    header_bytes: usize,
};
const Av1TileSpan = extern struct {
    tile_index: c_int,
    offset: usize,
    len: usize,
};
fn av1TileGroupSpans(d: [*]const u8, len: usize, num_tiles: c_int, id_bits: u32, spans: ?[*]Av1TileSpan, cap: usize, group: *Av1TileGroup) c_int {
    _ = c.memset(@ptrCast(group), 0, @sizeOf(Av1TileGroup));
    if (len < 1) return abi.ERR_PARSE;
    if (num_tiles < 1 or num_tiles > 4096 or id_bits > 12) return abi.ERR_INVALID;
    if (num_tiles > 1 and id_bits == 0) return abi.ERR_INVALID;
    var br = Vp9Bits{ .data = d, .len = len };
    var tile_start: c_int = 0;
    var tile_end: c_int = num_tiles - 1;
    if (num_tiles > 1 and br.bit() == 1) {
        if (br.bit_pos + 2 * @as(usize, id_bits) > len * 8) return abi.ERR_PARSE;
        tile_start = @intCast(br.bits(id_bits));
        tile_end = @intCast(br.bits(id_bits));
        if (tile_start > tile_end or tile_end >= num_tiles) return abi.ERR_PARSE;
    }
    const header_bytes = (br.bit_pos + 7) / 8;
    if (header_bytes > len) return abi.ERR_PARSE;
    const tile_count = tile_end - tile_start + 1;
    group.tile_start = tile_start;
    group.tile_end = tile_end;
    group.tile_count = tile_count;
    group.header_bytes = header_bytes;
    var pos = header_bytes;
    var i: c_int = 0;
    while (i < tile_count) : (i += 1) {
        var tile_offset = pos;
        var tile_len: usize = 0;
        if (i + 1 < tile_count) {
            var tile_size: u64 = 0;
            const used = av1Leb128(d, len, pos, &tile_size);
            if (used == 0 or tile_size >= len) return abi.ERR_PARSE;
            tile_len = @intCast(tile_size + 1);
            tile_offset = pos + used;
            if (tile_len > len - tile_offset) return abi.ERR_PARSE;
        } else {
            if (pos >= len) return abi.ERR_PARSE;
            tile_len = len - pos;
        }
        if (i == 0) group.first_tile_len = tile_len;
        if (spans) |out_spans| {
            if (cap >= @as(usize, @intCast(tile_count))) {
                out_spans[@intCast(i)] = .{ .tile_index = tile_start + i, .offset = tile_offset, .len = tile_len };
            }
        }
        pos = tile_offset + tile_len;
    }
    if (spans != null and cap < @as(usize, @intCast(tile_count))) return abi.ERR_INVALID;
    return abi.OK;
}
export fn if_av1_parse_tile_group(data: ?[*]const u8, len: usize, num_tiles: c_int, out: ?*Av1TileGroup) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (len < 1 or num_tiles < 1) {
        _ = c.memset(@ptrCast(o), 0, @sizeOf(Av1TileGroup));
        return abi.ERR_PARSE;
    }
    var id_bits: u32 = 0;
    var v: c_int = num_tiles - 1;
    while (v > 0) : (v >>= 1) id_bits += 1;
    return av1TileGroupSpans(d, len, num_tiles, id_bits, null, 0, o);
}
export fn if_av1_tile_spans(data: ?[*]const u8, len: usize, num_tiles: c_int, tile_cols_log2: c_int, tile_rows_log2: c_int, out: ?[*]Av1TileSpan, cap: usize, out_count: ?*usize, out_header_bytes: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (tile_cols_log2 < 0 or tile_cols_log2 > 6 or tile_rows_log2 < 0 or tile_rows_log2 > 6) return abi.ERR_INVALID;
    if (out == null and cap != 0) return abi.ERR_INVALID;
    const id_bits: u32 = @intCast(tile_cols_log2 + tile_rows_log2);
    if (num_tiles > (@as(c_int, 1) << @intCast(id_bits))) return abi.ERR_INVALID;
    var group: Av1TileGroup = undefined;
    const rc = av1TileGroupSpans(d, len, num_tiles, id_bits, out, cap, &group);
    if (group.tile_count > 0) {
        if (out_count) |o| o.* = @intCast(group.tile_count);
        if (out_header_bytes) |o| o.* = group.header_bytes;
    }
    return rc;
}
const Av1Symbol = struct {
    data: [*]const u8,
    len: usize,
    bit_pos: usize = 0,
    value: u32 = 0,
    range: u32 = 1 << 15,
    max_bits: i64 = 0,
    allow_update: bool = true,
    fn readBits(self: *Av1Symbol, n: u32) u32 {
        var x: u32 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            var bit: u32 = 0;
            const byte = self.bit_pos / 8;
            if (byte < self.len) bit = (self.data[byte] >> @intCast(7 - (self.bit_pos % 8))) & 1;
            self.bit_pos += 1;
            x = (x << 1) | bit;
        }
        return x;
    }
    fn init(self: *Av1Symbol, data: [*]const u8, sz: usize, allow_update: bool) void {
        self.* = .{ .data = data, .len = sz, .allow_update = allow_update };
        const num_bits: u32 = @intCast(@min(sz * 8, 15));
        const buf = self.readBits(num_bits);
        const padded = buf << @intCast(15 - num_bits);
        self.value = ((@as(u32, 1) << 15) - 1) ^ padded;
        self.range = 1 << 15;
        self.max_bits = @as(i64, @intCast(sz * 8)) - 15;
    }
    fn readSymbol(self: *Av1Symbol, cdf: [*]u16, n: usize) usize {
        var cur: u32 = self.range;
        var prev: u32 = cur;
        var symbol: usize = 0;
        while (true) {
            prev = cur;
            const f: u32 = (@as(u32, 1) << 15) - cdf[symbol];
            cur = ((self.range >> 8) * (f >> 6)) >> 1;
            cur += 4 * @as(u32, @intCast(n - symbol - 1));
            if (self.value >= cur) break;
            symbol += 1;
        }
        self.range = prev - cur;
        self.value -= cur;
        const bits: u32 = 15 - (31 - @as(u32, @clz(self.range)));
        if (bits > 0) {
            self.range <<= @intCast(bits);
            const avail: u32 = if (self.max_bits > 0) @intCast(self.max_bits) else 0;
            const num_bits = @min(bits, avail);
            const new_data = self.readBits(num_bits);
            const padded = new_data << @intCast(bits - num_bits);
            self.value = padded ^ ((((self.value + 1) << @intCast(bits)) - 1));
            self.max_bits -= bits;
        }
        if (self.allow_update) {
            const count = cdf[n];
            const log2n: u32 = 31 - @as(u32, @clz(@as(u32, @intCast(n))));
            var rate: u32 = 3 + @as(u32, @min(log2n, 2));
            if (count > 15) rate += 1;
            if (count > 31) rate += 1;
            var tmp: u32 = 0;
            var i: usize = 0;
            while (i + 1 < n) : (i += 1) {
                if (i == symbol) tmp = 1 << 15;
                const cur_cdf: u32 = cdf[i];
                if (tmp < cur_cdf) {
                    cdf[i] = @intCast(cur_cdf - ((cur_cdf - tmp) >> @intCast(rate)));
                } else {
                    cdf[i] = @intCast(cur_cdf + ((tmp - cur_cdf) >> @intCast(rate)));
                }
            }
            if (cdf[n] < 32) cdf[n] += 1;
        }
        return symbol;
    }
    fn readBool(self: *Av1Symbol) usize {
        var cdf = [3]u16{ 1 << 14, 1 << 15, 0 };
        const saved = self.allow_update;
        self.allow_update = false;
        const v = self.readSymbol(&cdf, 2);
        self.allow_update = saved;
        return v;
    }
    fn readLiteral(self: *Av1Symbol, n: u32) u32 {
        var x: u32 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) x = (x << 1) | @as(u32, @intCast(self.readBool()));
        return x;
    }
};
export fn if_av1_symbol_decode_batch(data: ?[*]const u8, len: usize, cdf: ?[*]u16, n: usize, allow_update: bool, out_symbols: ?[*]c_int, cap: usize, out_max_bits: ?*i64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const table = cdf orelse return abi.ERR_INVALID;
    const out = out_symbols orelse return abi.ERR_INVALID;
    if (n < 2 or n > 16 or len == 0) return abi.ERR_INVALID;
    if (table[n - 1] != 1 << 15) return abi.ERR_PARSE;
    var dec: Av1Symbol = undefined;
    dec.init(d, len, allow_update);
    var i: usize = 0;
    while (i < cap) : (i += 1) out[i] = @intCast(dec.readSymbol(table, n));
    if (out_max_bits) |p| p.* = dec.max_bits;
    return abi.OK;
}
export fn if_av1_intra_predict(mode: c_int, w: c_int, h: c_int, above: ?[*]const u8, left: ?[*]const u8, corner: c_int, out: ?[*]u8, stride: c_int) callconv(.c) c_int {
    const a = above orelse return abi.ERR_INVALID;
    const l = left orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 128 or h > 128 or stride < w) return abi.ERR_INVALID;
    const width: usize = @intCast(w);
    const height: usize = @intCast(h);
    const st: usize = @intCast(stride);
    if (mode == 0) {
        var sum: u32 = 0;
        for (0..width) |x| sum += a[x];
        for (0..height) |y| sum += l[y];
        const dc: u8 = @intCast((sum + @as(u32, @intCast((width + height) / 2))) / @as(u32, @intCast(width + height)));
        for (0..height) |y| @memset(o[y * st .. y * st + width], dc);
        return abi.OK;
    }
    if (mode == 1) {
        for (0..height) |y| @memcpy(o[y * st .. y * st + width], a[0..width]);
        return abi.OK;
    }
    if (mode == 2) {
        for (0..height) |y| @memset(o[y * st .. y * st + width], l[y]);
        return abi.OK;
    }
    if (mode == 12) {
        const tl: i32 = if (corner < 0) 0 else if (corner > 255) 255 else corner;
        for (0..height) |y| {
            for (0..width) |x| {
                const av: i32 = a[x];
                const lv: i32 = l[y];
                const base = av + lv - tl;
                const pa = if (base > av) base - av else av - base;
                const pl = if (base > lv) base - lv else lv - base;
                const pt = if (base > tl) base - tl else tl - base;
                o[y * st + x] = @intCast(if (pa <= pl and pa <= pt) av else if (pl <= pt) lv else tl);
            }
        }
        return abi.OK;
    }
    return abi.ERR_UNSUPPORTED;
}
fn av1EdgeSample(edge: [*]const u8, edge_len: usize, corner: f64, pos: f64) u8 {
    const p = pos + 1.0;
    if (p <= 0) return @intCast(@as(i32, @intFromFloat(@round(@min(255.0, @max(0.0, corner))))));
    const max_pos: f64 = @floatFromInt(edge_len);
    const clamped = @min(p, max_pos);
    const idx: usize = @intFromFloat(@floor(clamped));
    const frac = clamped - @floor(clamped);
    const v0: f64 = if (idx == 0) corner else @floatFromInt(edge[idx - 1]);
    const v1: f64 = if (idx >= edge_len) v0 else @floatFromInt(edge[idx]);
    const v = v0 * (1.0 - frac) + v1 * frac;
    return @intCast(@as(i32, @intFromFloat(@round(@min(255.0, @max(0.0, v))))));
}
fn av1SmoothWeight(i: usize, n: usize) f64 {
    const t = (@as(f64, @floatFromInt(i)) + 0.5) / @as(f64, @floatFromInt(n));
    const cw = @cos(t * 1.5707963267948966);
    return cw * cw;
}
export fn if_av1_intra_predict_ext(mode: c_int, angle_delta: c_int, w: c_int, h: c_int, above: ?[*]const u8, above_len: usize, left: ?[*]const u8, left_len: usize, corner: c_int, out: ?[*]u8, stride: c_int) callconv(.c) c_int {
    const a = above orelse return abi.ERR_INVALID;
    const l = left orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 128 or h > 128 or stride < w) return abi.ERR_INVALID;
    if (angle_delta < -3 or angle_delta > 3) return abi.ERR_INVALID;
    if (above_len < @as(usize, @intCast(w)) or left_len < @as(usize, @intCast(h))) return abi.ERR_INVALID;
    const width: usize = @intCast(w);
    const height: usize = @intCast(h);
    const st: usize = @intCast(stride);
    const tl: f64 = @floatFromInt(if (corner < 0) 0 else if (corner > 255) 255 else corner);
    if (mode >= 9 and mode <= 11) {
        const bottom: f64 = @floatFromInt(l[height - 1]);
        const right: f64 = @floatFromInt(a[width - 1]);
        for (0..height) |y| {
            const wv = av1SmoothWeight(y, height);
            for (0..width) |x| {
                const wh = av1SmoothWeight(x, width);
                var v: f64 = 0;
                if (mode == 10) {
                    v = wv * @as(f64, @floatFromInt(a[x])) + (1.0 - wv) * bottom;
                } else if (mode == 11) {
                    v = wh * @as(f64, @floatFromInt(l[y])) + (1.0 - wh) * right;
                } else {
                    v = 0.5 * (wv * @as(f64, @floatFromInt(a[x])) + (1.0 - wv) * bottom + wh * @as(f64, @floatFromInt(l[y])) + (1.0 - wh) * right);
                }
                o[y * st + x] = @intCast(@as(i32, @intFromFloat(@round(@min(255.0, @max(0.0, v))))));
            }
        }
        return abi.OK;
    }
    const base_angle: f64 = switch (mode) {
        1 => 90,
        2 => 180,
        3 => 45,
        4 => 135,
        5 => 113,
        6 => 157,
        7 => 203,
        8 => 67,
        else => return abi.ERR_UNSUPPORTED,
    };
    const angle = base_angle + @as(f64, @floatFromInt(angle_delta)) * 3.0;
    const rad = angle * 3.141592653589793 / 180.0;
    const tan_a = @tan(rad);
    for (0..height) |y| {
        for (0..width) |x| {
            const xf: f64 = @floatFromInt(x);
            const yf: f64 = @floatFromInt(y);
            var use_left = angle > 180.0 or angle == 180.0;
            var x_s: f64 = 0;
            if (!use_left) {
                x_s = xf + (yf + 1.0) / tan_a;
                if (x_s < -1.0) use_left = true;
            }
            if (use_left) {
                const y_s = if (angle == 180.0) yf else yf + (xf + 1.0) * tan_a;
                o[y * st + x] = av1EdgeSample(l, left_len, tl, y_s);
            } else {
                o[y * st + x] = av1EdgeSample(a, above_len, tl, x_s);
            }
        }
    }
    return abi.OK;
}
const av1_block_dims = [22][2]c_int{
    .{ 4, 4 },   .{ 4, 8 },   .{ 8, 4 },   .{ 8, 8 },   .{ 8, 16 },  .{ 16, 8 },
    .{ 16, 16 }, .{ 16, 32 }, .{ 32, 16 }, .{ 32, 32 }, .{ 32, 64 }, .{ 64, 32 },
    .{ 64, 64 }, .{ 64, 128 }, .{ 128, 64 }, .{ 128, 128 }, .{ 4, 16 }, .{ 16, 4 },
    .{ 8, 32 },  .{ 32, 8 },  .{ 16, 64 }, .{ 64, 16 },
};
const av1_tx_dims = [19][2]c_int{
    .{ 4, 4 },   .{ 8, 8 },   .{ 16, 16 }, .{ 32, 32 }, .{ 64, 64 }, .{ 4, 8 },
    .{ 8, 4 },   .{ 8, 16 },  .{ 16, 8 },  .{ 16, 32 }, .{ 32, 16 }, .{ 32, 64 },
    .{ 64, 32 }, .{ 4, 16 },  .{ 16, 4 },  .{ 8, 32 },  .{ 32, 8 },  .{ 16, 64 },
    .{ 64, 16 },
};
fn av1BlockIndex(w: c_int, h: c_int) c_int {
    for (av1_block_dims, 0..) |dims, i| {
        if (dims[0] == w and dims[1] == h) return @intCast(i);
    }
    return -1;
}
export fn if_av1_block_dims(bsize: c_int, out_w: ?*c_int, out_h: ?*c_int) callconv(.c) c_int {
    if (bsize < 0 or bsize >= 22) return abi.ERR_INVALID;
    if (out_w) |o| o.* = av1_block_dims[@intCast(bsize)][0];
    if (out_h) |o| o.* = av1_block_dims[@intCast(bsize)][1];
    return abi.OK;
}
export fn if_av1_tx_dims(tx_size: c_int, out_w: ?*c_int, out_h: ?*c_int) callconv(.c) c_int {
    if (tx_size < 0 or tx_size >= 19) return abi.ERR_INVALID;
    if (out_w) |o| o.* = av1_tx_dims[@intCast(tx_size)][0];
    if (out_h) |o| o.* = av1_tx_dims[@intCast(tx_size)][1];
    return abi.OK;
}
export fn if_av1_partition_subsize(bsize: c_int, partition: c_int, out_subsize: ?*c_int, out_count: ?*c_int) callconv(.c) c_int {
    if (bsize < 0 or bsize >= 22 or partition < 0 or partition > 9) return abi.ERR_INVALID;
    const w = av1_block_dims[@intCast(bsize)][0];
    const h = av1_block_dims[@intCast(bsize)][1];
    var sub_w: c_int = w;
    var sub_h: c_int = h;
    var count: c_int = 1;
    switch (partition) {
        0 => {},
        1 => {
            sub_h = @divTrunc(h, 2);
            count = 2;
        },
        2 => {
            sub_w = @divTrunc(w, 2);
            count = 2;
        },
        3 => {
            sub_w = @divTrunc(w, 2);
            sub_h = @divTrunc(h, 2);
            count = 4;
        },
        4, 5, 6, 7 => {
            if (out_subsize) |o| o.* = -1;
            if (out_count) |o| o.* = 3;
            return abi.OK;
        },
        8 => {
            sub_h = @divTrunc(h, 4);
            count = 4;
        },
        9 => {
            sub_w = @divTrunc(w, 4);
            count = 4;
        },
        else => return abi.ERR_INVALID,
    }
    if (sub_w < 4 or sub_h < 4) return abi.ERR_UNSUPPORTED;
    const sub = av1BlockIndex(sub_w, sub_h);
    if (sub < 0) return abi.ERR_UNSUPPORTED;
    if (out_subsize) |o| o.* = sub;
    if (out_count) |o| o.* = count;
    return abi.OK;
}
const Av1TxKernel = enum { dct, adst, flipadst, identity, none };
fn av1TxKernels(tx_type: c_int) ?[2]Av1TxKernel {
    return switch (tx_type) {
        0 => .{ .dct, .dct },
        1 => .{ .adst, .dct },
        2 => .{ .dct, .adst },
        3 => .{ .adst, .adst },
        4 => .{ .flipadst, .dct },
        5 => .{ .dct, .flipadst },
        6 => .{ .flipadst, .flipadst },
        7 => .{ .adst, .flipadst },
        8 => .{ .flipadst, .adst },
        9 => .{ .identity, .identity },
        10 => .{ .dct, .none },
        11 => .{ .none, .dct },
        12 => .{ .adst, .none },
        13 => .{ .none, .adst },
        14 => .{ .flipadst, .none },
        15 => .{ .none, .flipadst },
        else => null,
    };
}
fn av1InverseKernel1d(kernel: Av1TxKernel, n: usize, input: []const f64, output: []f64) void {
    if (kernel == .none or kernel == .identity) {
        for (0..n) |i| output[i] = input[i];
        return;
    }
    const nf: f64 = @floatFromInt(n);
    const limit = if (n == 64) 32 else n;
    for (0..n) |x| {
        var sum: f64 = 0;
        for (0..limit) |k| {
            const coeff = input[k];
            if (coeff == 0) continue;
            const xf: f64 = @floatFromInt(x);
            const kf: f64 = @floatFromInt(k);
            const basis = switch (kernel) {
                .dct => blk: {
                    const scale = @sqrt(2.0 / nf) * (if (k == 0) @as(f64, 0.7071067811865476) else 1.0);
                    break :blk scale * @cos(3.141592653589793 * (2.0 * xf + 1.0) * kf / (2.0 * nf));
                },
                .adst, .flipadst => blk: {
                    const pos = if (kernel == .flipadst) nf - 1.0 - xf else xf;
                    break :blk 2.0 / @sqrt(2.0 * nf + 1.0) * @sin(3.141592653589793 * (2.0 * pos + 1.0) * (kf + 1.0) / (2.0 * nf + 1.0));
                },
                else => 0,
            };
            sum += coeff * basis;
        }
        output[x] = sum;
    }
}
export fn if_av1_inverse_transform(tx_type: c_int, w: c_int, h: c_int, coeffs: ?[*]const i32, coeff_stride: c_int, out: ?[*]i32, out_stride: c_int) callconv(.c) c_int {
    const kernels = av1TxKernels(tx_type) orelse return abi.ERR_UNSUPPORTED;
    const src = coeffs orelse return abi.ERR_INVALID;
    const dst = out orelse return abi.ERR_INVALID;
    const valid = struct {
        fn dim(v: c_int) bool {
            return v == 4 or v == 8 or v == 16 or v == 32 or v == 64;
        }
    };
    if (!valid.dim(w) or !valid.dim(h)) return abi.ERR_UNSUPPORTED;
    if (coeff_stride < w or out_stride < w) return abi.ERR_INVALID;
    const uw: usize = @intCast(w);
    const uh: usize = @intCast(h);
    const cs: usize = @intCast(coeff_stride);
    const os: usize = @intCast(out_stride);
    var tmp: [64 * 64]f64 = @splat(0);
    var line_in: [64]f64 = @splat(0);
    var line_out: [64]f64 = @splat(0);
    for (0..uh) |y| {
        for (0..uw) |x| line_in[x] = @floatFromInt(src[y * cs + x]);
        av1InverseKernel1d(kernels[1], uw, line_in[0..uw], line_out[0..uw]);
        for (0..uw) |x| tmp[y * uw + x] = line_out[x];
    }
    for (0..uw) |x| {
        for (0..uh) |y| line_in[y] = tmp[y * uw + x];
        av1InverseKernel1d(kernels[0], uh, line_in[0..uh], line_out[0..uh]);
        for (0..uh) |y| dst[y * os + x] = @intFromFloat(@round(line_out[y]));
    }
    return abi.OK;
}

export fn if_av1_reconstruct_block(mode: c_int, angle_delta: c_int, w: c_int, h: c_int, above: ?[*]const u8, above_len: usize, left: ?[*]const u8, left_len: usize, corner: c_int, tx_type: c_int, coeffs: ?[*]const i32, coeff_stride: c_int, out: ?[*]u8, out_stride: c_int) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 64 or h > 64 or out_stride < w) return abi.ERR_INVALID;
    var pred: [64 * 64]u8 = @splat(0);
    var rc: c_int = abi.OK;
    if (mode == 0 or mode == 12) {
        rc = if_av1_intra_predict(mode, w, h, above, left, corner, &pred, w);
    } else {
        rc = if_av1_intra_predict_ext(mode, angle_delta, w, h, above, above_len, left, left_len, corner, &pred, w);
    }
    if (rc != abi.OK) return rc;
    var residual: [64 * 64]i32 = @splat(0);
    if (coeffs != null) {
        rc = if_av1_inverse_transform(tx_type, w, h, coeffs, coeff_stride, &residual, w);
        if (rc != abi.OK) return rc;
    }
    const uw: usize = @intCast(w);
    const uh: usize = @intCast(h);
    const os: usize = @intCast(out_stride);
    for (0..uh) |y| {
        for (0..uw) |x| {
            const v: i32 = @as(i32, pred[y * uw + x]) + residual[y * uw + x];
            o[y * os + x] = @intCast(if (v < 0) 0 else if (v > 255) 255 else v);
        }
    }
    return abi.OK;
}

export fn if_av1_cdf_init(cdf: ?[*]u16, n: usize) callconv(.c) c_int {
    const table = cdf orelse return abi.ERR_INVALID;
    if (n < 2 or n > 16) return abi.ERR_INVALID;
    for (0..n) |i| table[i] = @intCast((32768 * (n - 1 - i)) / n);
    table[n - 1] = 32768;
    table[n] = 0;
    return abi.OK;
}
export fn if_av1_dequant_level(level: i32, quant: i32, shift: c_int, out: ?*i32) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (quant <= 0 or shift < 0 or shift > 16) return abi.ERR_INVALID;
    const mag: i64 = if (level < 0) -@as(i64, level) else level;
    var v: i64 = mag * quant;
    if (shift > 0) v = (v + (@as(i64, 1) << @intCast(shift - 1))) >> @intCast(shift);
    if (v > 0x7fffff) v = 0x7fffff;
    o.* = @intCast(if (level < 0) -v else v);
    return abi.OK;
}
fn av1ClampPx(v: i32) u8 {
    return @intCast(if (v < 0) 0 else if (v > 255) 255 else v);
}
export fn if_av1_loop_filter_edge(pixels: ?[*]u8, stride: c_int, count: c_int, vertical_edge: bool, limit: c_int, blimit: c_int, thresh: c_int) callconv(.c) c_int {
    const px = pixels orelse return abi.ERR_INVALID;
    if (stride <= 0 or count <= 0 or limit < 0 or blimit < 0 or thresh < 0) return abi.ERR_INVALID;
    const st: usize = @intCast(stride);
    const n: usize = @intCast(count);
    for (0..n) |i| {
        const base = if (vertical_edge) i * st + 2 else 2 * st + i;
        const step: usize = if (vertical_edge) 1 else st;
        const p1: i32 = px[base - 2 * step];
        const p0: i32 = px[base - step];
        const q0: i32 = px[base];
        const q1: i32 = px[base + step];
        const edge = if (q0 > p0) q0 - p0 else p0 - q0;
        const outer = if (p1 > p0) p1 - p0 else p0 - p1;
        const outer2 = if (q1 > q0) q1 - q0 else q0 - q1;
        if (edge * 2 + (outer >> 1) + (outer2 >> 1) > blimit) continue;
        if (outer > limit or outer2 > limit) continue;
        const hev = outer > thresh or outer2 > thresh;
        var f: i32 = (p1 - q1) + 3 * (q0 - p0);
        if (f > limit * 8) f = limit * 8;
        if (f < -limit * 8) f = -limit * 8;
        const f1: i32 = @divTrunc(f + 3, 8);
        const f2: i32 = @divTrunc(f + 4, 8);
        px[base] = av1ClampPx(q0 - f1);
        px[base - step] = av1ClampPx(p0 + f2);
        if (!hev) {
            px[base + step] = av1ClampPx(q1 - @divTrunc(f2, 2));
            px[base - 2 * step] = av1ClampPx(p1 + @divTrunc(f1, 2));
        }
    }
    return abi.OK;
}
fn av1CdefConstrain(diff: i32, strength: i32, damping: i32) i32 {
    if (strength == 0) return 0;
    const mag = if (diff < 0) -diff else diff;
    var cap = strength - (mag >> @intCast(damping));
    if (cap < 0) cap = 0;
    const v = if (mag < cap) mag else cap;
    return if (diff < 0) -v else v;
}
export fn if_av1_cdef_block(src: ?[*]const u8, src_stride: c_int, w: c_int, h: c_int, pri_strength: c_int, sec_strength: c_int, damping: c_int, direction: c_int, out: ?[*]u8, out_stride: c_int) callconv(.c) c_int {
    const s = src orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 64 or h > 64 or src_stride < w or out_stride < w) return abi.ERR_INVALID;
    if (pri_strength < 0 or pri_strength > 15 or sec_strength < 0 or sec_strength > 4 or damping < 0 or damping > 6 or direction < 0 or direction > 7) return abi.ERR_INVALID;
    const dirs = [8][2]i32{ .{ 1, -1 }, .{ 1, 0 }, .{ 1, 1 }, .{ 0, 1 }, .{ -1, 1 }, .{ -1, 0 }, .{ -1, -1 }, .{ 0, -1 } };
    const pri_taps: [2]i32 = if (@rem(pri_strength, 2) == 0) .{ 4, 2 } else .{ 3, 3 };
    const sec_taps = [2]i32{ 2, 1 };
    const uw: usize = @intCast(w);
    const uh: usize = @intCast(h);
    const ss: usize = @intCast(src_stride);
    const os: usize = @intCast(out_stride);
    const d = dirs[@intCast(direction)];
    const pd = dirs[@intCast(@mod(direction + 2, 8))];
    for (0..uh) |y| {
        for (0..uw) |x| {
            const center: i32 = s[y * ss + x];
            var sum: i32 = 0;
            var weight: i32 = 0;
            for (0..2) |k| {
                const dist: i32 = @intCast(k + 1);
                for ([_]i32{ 1, -1 }) |sign| {
                    const px_x = @as(i32, @intCast(x)) + sign * dist * d[0];
                    const px_y = @as(i32, @intCast(y)) + sign * dist * d[1];
                    if (px_x >= 0 and px_y >= 0 and px_x < w and px_y < h) {
                        const v: i32 = s[@as(usize, @intCast(px_y)) * ss + @as(usize, @intCast(px_x))];
                        sum += pri_taps[k] * av1CdefConstrain(v - center, pri_strength, damping);
                        weight += pri_taps[k];
                    }
                    const sx = @as(i32, @intCast(x)) + sign * dist * pd[0] + d[0];
                    const sy = @as(i32, @intCast(y)) + sign * dist * pd[1] + d[1];
                    if (sx >= 0 and sy >= 0 and sx < w and sy < h) {
                        const v: i32 = s[@as(usize, @intCast(sy)) * ss + @as(usize, @intCast(sx))];
                        sum += sec_taps[k] * av1CdefConstrain(v - center, sec_strength, damping);
                        weight += sec_taps[k];
                    }
                    const tx = @as(i32, @intCast(x)) + sign * dist * pd[0] - d[0];
                    const ty = @as(i32, @intCast(y)) + sign * dist * pd[1] - d[1];
                    if (tx >= 0 and ty >= 0 and tx < w and ty < h) {
                        const v: i32 = s[@as(usize, @intCast(ty)) * ss + @as(usize, @intCast(tx))];
                        sum += sec_taps[k] * av1CdefConstrain(v - center, sec_strength, damping);
                        weight += sec_taps[k];
                    }
                }
            }
            const adj: i32 = if (weight > 0) @divTrunc(sum + (if (sum >= 0) @as(i32, 8) else -8), 16) else 0;
            o[y * os + x] = av1ClampPx(center + adj);
        }
    }
    return abi.OK;
}
export fn if_av1_wiener_filter(src: ?[*]const u8, src_stride: c_int, w: c_int, h: c_int, h_taps: ?[*]const i32, v_taps: ?[*]const i32, out: ?[*]u8, out_stride: c_int) callconv(.c) c_int {
    const s = src orelse return abi.ERR_INVALID;
    const ht = h_taps orelse return abi.ERR_INVALID;
    const vt = v_taps orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 256 or h > 256 or src_stride < w or out_stride < w) return abi.ERR_INVALID;
    const uw: usize = @intCast(w);
    const uh: usize = @intCast(h);
    const ss: usize = @intCast(src_stride);
    const os: usize = @intCast(out_stride);
    var tmp: [256 * 256]i32 = @splat(0);
    for (0..uh) |y| {
        for (0..uw) |x| {
            var acc: i32 = 0;
            for (0..7) |k| {
                var sx: i32 = @as(i32, @intCast(x)) + @as(i32, @intCast(k)) - 3;
                if (sx < 0) sx = 0;
                if (sx >= w) sx = w - 1;
                acc += ht[k] * @as(i32, s[y * ss + @as(usize, @intCast(sx))]);
            }
            tmp[y * uw + x] = acc;
        }
    }
    for (0..uh) |y| {
        for (0..uw) |x| {
            var acc: i64 = 0;
            for (0..7) |k| {
                var sy: i32 = @as(i32, @intCast(y)) + @as(i32, @intCast(k)) - 3;
                if (sy < 0) sy = 0;
                if (sy >= h) sy = h - 1;
                acc += @as(i64, vt[k]) * tmp[@as(usize, @intCast(sy)) * uw + x];
            }
            const v: i32 = @intCast(@divTrunc(acc + 8192, 16384));
            o[y * os + x] = av1ClampPx(v);
        }
    }
    return abi.OK;
}
export fn if_av1_coeff_level_decode(data: ?[*]const u8, len: usize, base_cdf: ?[*]u16, base_n: usize, br_cdf: ?[*]u16, br_n: usize, quant: i32, shift: c_int, out_levels: ?[*]i32, cap: usize, out_nonzero: ?*usize, out_max_bits: ?*i64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const base = base_cdf orelse return abi.ERR_INVALID;
    const br = br_cdf orelse return abi.ERR_INVALID;
    const out = out_levels orelse return abi.ERR_INVALID;
    if (len == 0 or cap == 0 or cap > 4096) return abi.ERR_INVALID;
    if (base_n < 2 or base_n > 16 or br_n < 2 or br_n > 16) return abi.ERR_INVALID;
    if (base[base_n - 1] != 1 << 15 or br[br_n - 1] != 1 << 15) return abi.ERR_PARSE;
    if (quant <= 0 or shift < 0 or shift > 16) return abi.ERR_INVALID;
    var dec: Av1Symbol = undefined;
    dec.init(d, len, true);
    var nonzero: usize = 0;
    for (0..cap) |i| {
        const symbol = dec.readSymbol(base, base_n);
        var level: i64 = @intCast(symbol);
        if (symbol == base_n - 1) {
            var rounds: usize = 0;
            while (rounds < 8) : (rounds += 1) {
                const extra = dec.readSymbol(br, br_n);
                level += @intCast(extra);
                if (extra < br_n - 1) break;
                if (level > 0x7fffff) break;
            }
        }
        if (level > 0x7fffff) level = 0x7fffff;
        var signed_level: i32 = @intCast(level);
        if (level > 0 and dec.readBool() == 1) signed_level = -signed_level;
        var dq: i32 = 0;
        const rc = if_av1_dequant_level(signed_level, quant, shift, &dq);
        if (rc != abi.OK) return rc;
        out[i] = dq;
        if (dq != 0) nonzero += 1;
    }
    if (out_nonzero) |p| p.* = nonzero;
    if (out_max_bits) |p| p.* = dec.max_bits;
    return abi.OK;
}
export fn if_av1_integer_inverse_transform(n: c_int, coeffs: ?[*]const i32, coeff_stride: c_int, out: ?[*]i32, out_stride: c_int) callconv(.c) c_int {
    const src = coeffs orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (n != 4 and n != 8 and n != 16 and n != 32) return abi.ERR_INVALID;
    if (coeff_stride < n or out_stride < n) return abi.ERR_INVALID;
    const size: usize = @intCast(n);
    const cs: usize = @intCast(coeff_stride);
    const os: usize = @intCast(out_stride);
    var basis: [32][32]i32 = @splat(@splat(0));
    for (0..size) |k| {
        for (0..size) |x| {
            const angle = (2.0 * @as(f64, @floatFromInt(x)) + 1.0) * @as(f64, @floatFromInt(k)) * 3.141592653589793 / (2.0 * @as(f64, @floatFromInt(size)));
            const scale: f64 = if (k == 0) 1.0 / @sqrt(@as(f64, @floatFromInt(size))) else @sqrt(2.0 / @as(f64, @floatFromInt(size)));
            basis[k][x] = @intFromFloat(@round(scale * @cos(angle) * 16384.0));
        }
    }
    var tmp: [1024]i64 = @splat(0);
    for (0..size) |y| {
        for (0..size) |x| {
            var acc: i64 = 0;
            for (0..size) |k| acc += @as(i64, src[y * cs + k]) * basis[k][x];
            tmp[y * size + x] = (acc + 8192) >> 14;
        }
    }
    for (0..size) |y| {
        for (0..size) |x| {
            var acc: i64 = 0;
            for (0..size) |k| acc += tmp[k * size + x] * basis[k][y];
            var v: i64 = (acc + 8192) >> 14;
            if (v > 0x7fffff) v = 0x7fffff;
            if (v < -0x7fffff) v = -0x7fffff;
            o[y * os + x] = @intCast(v);
        }
    }
    return abi.OK;
}
export fn if_av1_filter_plane(pixels: ?[*]u8, stride: c_int, w: c_int, h: c_int, lf_limit: c_int, lf_blimit: c_int, lf_thresh: c_int, cdef_pri: c_int, cdef_sec: c_int, cdef_damping: c_int, cdef_dir: c_int, wiener_h: ?[*]const i32, wiener_v: ?[*]const i32, scratch: ?[*]u8, scratch_stride: c_int) callconv(.c) c_int {
    const px = pixels orelse return abi.ERR_INVALID;
    const sc = scratch orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 256 or h > 256 or stride < w or scratch_stride < w) return abi.ERR_INVALID;
    const uw: usize = @intCast(w);
    const uh: usize = @intCast(h);
    const st: usize = @intCast(stride);
    const ss: usize = @intCast(scratch_stride);
    if (lf_limit > 0) {
        var x: usize = 4;
        while (x < uw) : (x += 4) {
            const rc = if_av1_loop_filter_edge(px + (x - 2), stride, h, true, lf_limit, lf_blimit, lf_thresh);
            if (rc != abi.OK) return rc;
        }
        var y: usize = 4;
        while (y < uh) : (y += 4) {
            const rc = if_av1_loop_filter_edge(px + (y - 2) * st, stride, w, false, lf_limit, lf_blimit, lf_thresh);
            if (rc != abi.OK) return rc;
        }
    }
    if (cdef_pri > 0 or cdef_sec > 0) {
        var by: usize = 0;
        while (by < uh) : (by += 8) {
            const bh: usize = @min(8, uh - by);
            var bx: usize = 0;
            while (bx < uw) : (bx += 8) {
                const bw: usize = @min(8, uw - bx);
                const rc = if_av1_cdef_block(px + by * st + bx, stride, @intCast(bw), @intCast(bh), cdef_pri, cdef_sec, cdef_damping, cdef_dir, sc + by * ss + bx, scratch_stride);
                if (rc != abi.OK) return rc;
            }
        }
        for (0..uh) |y| @memcpy(px[y * st .. y * st + uw], sc[y * ss .. y * ss + uw]);
    }
    if (wiener_h != null and wiener_v != null) {
        const rc = if_av1_wiener_filter(px, stride, w, h, wiener_h, wiener_v, sc, scratch_stride);
        if (rc != abi.OK) return rc;
        for (0..uh) |y| @memcpy(px[y * st .. y * st + uw], sc[y * ss .. y * ss + uw]);
    }
    return abi.OK;
}

fn av1ScanPos(w: usize, h: usize, index: usize, out_x: *usize, out_y: *usize) bool {
    if (index >= w * h) return false;
    var seen: usize = 0;
    var diag: usize = 0;
    while (diag + 1 < w + h) : (diag += 1) {
        var y: usize = 0;
        while (y <= diag) : (y += 1) {
            const x = diag - y;
            if (x < w and y < h) {
                if (seen == index) {
                    out_x.* = x;
                    out_y.* = y;
                    return true;
                }
                seen += 1;
            }
        }
    }
    return false;
}
export fn if_av1_scan_order(w: c_int, h: c_int, out_xs: ?[*]c_int, out_ys: ?[*]c_int, cap: usize, out_count: ?*usize) callconv(.c) c_int {
    const xs = out_xs orelse return abi.ERR_INVALID;
    const ys = out_ys orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 64 or h > 64) return abi.ERR_INVALID;
    const uw: usize = @intCast(w);
    const uh: usize = @intCast(h);
    if (out_count) |p| p.* = uw * uh;
    if (cap < uw * uh) return abi.ERR_INVALID;
    for (0..uw * uh) |i| {
        var x: usize = 0;
        var y: usize = 0;
        if (!av1ScanPos(uw, uh, i, &x, &y)) return abi.ERR_PARSE;
        xs[i] = @intCast(x);
        ys[i] = @intCast(y);
    }
    return abi.OK;
}
export fn if_av1_eob_class(eob: c_int, max_eob: c_int, out_pt: ?*c_int, out_extra_bits: ?*c_int, out_base: ?*c_int) callconv(.c) c_int {
    if (eob < 1 or max_eob < 1 or eob > max_eob) return abi.ERR_INVALID;
    var pt: c_int = 0;
    var limit: c_int = 1;
    while (eob > limit) {
        limit *= 2;
        pt += 1;
    }
    if (out_pt) |p| p.* = pt;
    if (out_extra_bits) |p| p.* = if (pt == 0) 0 else pt - 1;
    if (out_base) |p| p.* = if (pt == 0) 1 else (@as(c_int, 1) << @intCast(pt - 1)) + 1;
    return abi.OK;
}
export fn if_av1_coeff_context(levels: ?[*]const i32, w: c_int, h: c_int, x: c_int, y: c_int, out_ctx: ?*c_int) callconv(.c) c_int {
    const lv = levels orelse return abi.ERR_INVALID;
    const o = out_ctx orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 64 or h > 64 or x < 0 or y < 0 or x >= w or y >= h) return abi.ERR_INVALID;
    if (x == 0 and y == 0) {
        o.* = 0;
        return abi.OK;
    }
    const uw: usize = @intCast(w);
    const ux: usize = @intCast(x);
    const uy: usize = @intCast(y);
    var sum: i32 = 0;
    const offsets = [3][2]i32{ .{ 1, 0 }, .{ 0, 1 }, .{ 1, 1 } };
    for (offsets) |off| {
        const nx = x + off[0];
        const ny = y + off[1];
        if (nx < w and ny < h) {
            const v = lv[@as(usize, @intCast(ny)) * uw + @as(usize, @intCast(nx))];
            const mag: i32 = if (v < 0) -v else v;
            sum += if (mag > 3) 3 else mag;
        }
    }
    _ = ux;
    _ = uy;
    var ctx: c_int = 1;
    if (sum >= 1) ctx = 2;
    if (sum >= 3) ctx = 3;
    if (sum >= 6) ctx = 4;
    if (x + y >= 4 and ctx > 1) ctx -= 1;
    o.* = ctx;
    return abi.OK;
}
fn av1DecodeIntraBlockScanDec(dec: *Av1Symbol, ecdf: [*]u16, eob_n: usize, bases: [*]u16, base_n: usize, ctx_count: usize, br: [*]u16, br_n: usize, quant_dc: i32, quant_ac: i32, shift: c_int, mode: c_int, angle_delta: c_int, w: c_int, h: c_int, a: [*]const u8, l: [*]const u8, corner: c_int, o: [*]u8, out_stride: c_int, out_eob: ?*c_int, out_nonzero: ?*usize) c_int {
    const uw: usize = @intCast(w);
    const max_eob: c_int = @intCast(uw * uw);
    const pt = dec.readSymbol(ecdf, eob_n);
    var eob: c_int = 1;
    if (pt > 0) {
        if (pt > 10) return abi.ERR_PARSE;
        const extra_bits: u32 = @intCast(pt - 1);
        const extra: c_int = if (extra_bits > 0) @intCast(dec.readLiteral(extra_bits)) else 0;
        eob = (@as(c_int, 1) << @intCast(pt - 1)) + 1 + extra;
    }
    if (eob > max_eob) eob = max_eob;
    var levels: [64]i32 = @splat(0);
    var raw_levels: [64]i32 = @splat(0);
    var nonzero: usize = 0;
    var scan_index: usize = @intCast(eob);
    while (scan_index > 0) {
        scan_index -= 1;
        var x: usize = 0;
        var y: usize = 0;
        if (!av1ScanPos(uw, uw, scan_index, &x, &y)) return abi.ERR_PARSE;
        var ctx_value: c_int = 0;
        const crc = if_av1_coeff_context(&raw_levels, w, h, @intCast(x), @intCast(y), &ctx_value);
        if (crc != abi.OK) return crc;
        var ctx: usize = if (ctx_value < 0) 0 else @intCast(ctx_value);
        if (ctx >= ctx_count) ctx = ctx_count - 1;
        const base = bases + ctx * (base_n + 1);
        const symbol = dec.readSymbol(base, base_n);
        var level: i64 = @intCast(symbol);
        if (symbol == base_n - 1) {
            var rounds: usize = 0;
            while (rounds < 8) : (rounds += 1) {
                const extra = dec.readSymbol(br, br_n);
                level += @intCast(extra);
                if (extra < br_n - 1) break;
                if (level > 0x7fffff) break;
            }
        }
        if (level > 0x7fffff) level = 0x7fffff;
        var signed_level: i32 = @intCast(level);
        if (level > 0 and dec.readBool() == 1) signed_level = -signed_level;
        raw_levels[y * uw + x] = signed_level;
        var dq: i32 = 0;
        const rc = if_av1_dequant_level(signed_level, if (x == 0 and y == 0) quant_dc else quant_ac, shift, &dq);
        if (rc != abi.OK) return rc;
        levels[y * uw + x] = dq;
        if (dq != 0) nonzero += 1;
    }
    var pred: [64]u8 = @splat(0);
    var rc: c_int = abi.OK;
    if (mode == 0 or mode == 12) {
        rc = if_av1_intra_predict(mode, w, h, a, l, corner, &pred, w);
    } else {
        rc = if_av1_intra_predict_ext(mode, angle_delta, w, h, a, uw, l, uw, corner, &pred, w);
    }
    if (rc != abi.OK) return rc;
    var residual: [64]i32 = @splat(0);
    rc = if_av1_integer_inverse_transform(w, &levels, w, &residual, w);
    if (rc != abi.OK) return rc;
    const os: usize = @intCast(out_stride);
    for (0..uw) |y| {
        for (0..uw) |x| {
            o[y * os + x] = av1ClampPx(@as(i32, pred[y * uw + x]) + residual[y * uw + x]);
        }
    }
    if (out_eob) |p| p.* = eob;
    if (out_nonzero) |p| p.* = nonzero;
    return abi.OK;
}
fn av1CheckBlockCdfs(ecdf: [*]u16, eob_n: usize, bases: [*]u16, base_n: usize, ctx_count: usize, br: [*]u16, br_n: usize) bool {
    if (eob_n < 2 or eob_n > 16 or base_n < 2 or base_n > 16 or br_n < 2 or br_n > 16) return false;
    if (ctx_count < 1 or ctx_count > 8) return false;
    if (ecdf[eob_n - 1] != 1 << 15 or br[br_n - 1] != 1 << 15) return false;
    for (0..ctx_count) |ctx| {
        if (bases[ctx * (base_n + 1) + base_n - 1] != 1 << 15) return false;
    }
    return true;
}
export fn if_av1_decode_intra_block_scan(data: ?[*]const u8, len: usize, eob_cdf: ?[*]u16, eob_n: usize, base_cdfs: ?[*]u16, base_n: usize, ctx_count: usize, br_cdf: ?[*]u16, br_n: usize, quant: i32, shift: c_int, mode: c_int, angle_delta: c_int, w: c_int, h: c_int, above: ?[*]const u8, left: ?[*]const u8, corner: c_int, out: ?[*]u8, out_stride: c_int, out_eob: ?*c_int, out_nonzero: ?*usize, out_max_bits: ?*i64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const ecdf = eob_cdf orelse return abi.ERR_INVALID;
    const bases = base_cdfs orelse return abi.ERR_INVALID;
    const br = br_cdf orelse return abi.ERR_INVALID;
    const a = above orelse return abi.ERR_INVALID;
    const l = left orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (len == 0 or (w != 4 and w != 8) or h != w or out_stride < w) return abi.ERR_INVALID;
    if (!av1CheckBlockCdfs(ecdf, eob_n, bases, base_n, ctx_count, br, br_n)) return abi.ERR_PARSE;
    if (quant <= 0 or shift < 0 or shift > 16) return abi.ERR_INVALID;
    var dec: Av1Symbol = undefined;
    dec.init(d, len, true);
    const rc = av1DecodeIntraBlockScanDec(&dec, ecdf, eob_n, bases, base_n, ctx_count, br, br_n, quant, quant, shift, mode, angle_delta, w, h, a, l, corner, o, out_stride, out_eob, out_nonzero);
    if (out_max_bits) |p| p.* = dec.max_bits;
    return rc;
}
export fn if_av1_prior_cdf(kind: c_int, cdf: ?[*]u16, n: usize) callconv(.c) c_int {
    const table = cdf orelse return abi.ERR_INVALID;
    if (kind < 0 or kind > 2 or n < 2 or n > 16) return abi.ERR_INVALID;
    const decay: f64 = if (kind == 0) 0.55 else if (kind == 1) 0.35 else 0.5;
    var weights: [16]f64 = @splat(0);
    var total: f64 = 0;
    var wgt: f64 = 1;
    for (0..n) |i| {
        weights[i] = wgt;
        total += wgt;
        wgt *= decay;
    }
    var cum: f64 = 0;
    for (0..n - 1) |i| {
        cum += weights[i] / total;
        var v: i64 = @intFromFloat(@round(32768.0 * (1.0 - cum)));
        if (v < 1) v = 1;
        if (v > 32767) v = 32767;
        if (i > 0 and v >= table[i - 1]) v = @as(i64, table[i - 1]) - 1;
        if (v < 1) return abi.ERR_INVALID;
        table[i] = @intCast(v);
    }
    table[n - 1] = 1 << 15;
    table[n] = 0;
    return abi.OK;
}
export fn if_av1_quant_from_qindex(qindex: c_int, out_dc: ?*i32, out_ac: ?*i32) callconv(.c) c_int {
    if (qindex < 0 or qindex > 255) return abi.ERR_INVALID;
    const t: f64 = @as(f64, @floatFromInt(qindex)) / 255.0;
    if (out_dc) |p| p.* = @intFromFloat(@round(4.0 * @exp(t * 5.785)));
    if (out_ac) |p| p.* = @intFromFloat(@round(4.0 * @exp(t * 6.109)));
    return abi.OK;
}
export fn if_av1_quant_from_qindex_delta(qindex: c_int, dc_delta: c_int, ac_delta: c_int, out_dc: ?*i32, out_ac: ?*i32) callconv(.c) c_int {
    if (qindex < 0 or qindex > 255) return abi.ERR_INVALID;
    if (dc_delta < -255 or dc_delta > 255 or ac_delta < -255 or ac_delta > 255) return abi.ERR_INVALID;
    var dc_q: c_int = qindex + dc_delta;
    var ac_q: c_int = qindex + ac_delta;
    if (dc_q < 0) dc_q = 0;
    if (dc_q > 255) dc_q = 255;
    if (ac_q < 0) ac_q = 0;
    if (ac_q > 255) ac_q = 255;
    var dc: i32 = 0;
    var ac: i32 = 0;
    var rc = if_av1_quant_from_qindex(dc_q, &dc, null);
    if (rc != abi.OK) return rc;
    rc = if_av1_quant_from_qindex(ac_q, null, &ac);
    if (rc != abi.OK) return rc;
    if (out_dc) |p| p.* = dc;
    if (out_ac) |p| p.* = ac;
    return abi.OK;
}
export fn if_av1_context_prior_cdf(kind: c_int, ctx: c_int, cdf: ?[*]u16, n: usize) callconv(.c) c_int {
    const table = cdf orelse return abi.ERR_INVALID;
    if (kind < 0 or kind > 2 or ctx < 0 or ctx > 15 or n < 2 or n > 16) return abi.ERR_INVALID;
    const base_decay: f64 = if (kind == 0) 0.55 else if (kind == 1) 0.35 else 0.5;
    const decay: f64 = @min(0.92, base_decay + 0.07 * @as(f64, @floatFromInt(ctx)));
    var weights: [16]f64 = @splat(0);
    var total: f64 = 0;
    var wgt: f64 = 1;
    for (0..n) |i| {
        weights[i] = wgt;
        total += wgt;
        wgt *= decay;
    }
    var cum: f64 = 0;
    for (0..n - 1) |i| {
        cum += weights[i] / total;
        var v: i64 = @intFromFloat(@round(32768.0 * (1.0 - cum)));
        if (v < 1) v = 1;
        if (v > 32767) v = 32767;
        if (i > 0 and v >= table[i - 1]) v = @as(i64, table[i - 1]) - 1;
        if (v < 1) return abi.ERR_INVALID;
        table[i] = @intCast(v);
    }
    table[n - 1] = 1 << 15;
    table[n] = 0;
    return abi.OK;
}
export fn if_av1_sgr_filter(src: ?[*]const u8, src_stride: c_int, w: c_int, h: c_int, radius: c_int, eps: c_int, strength: c_int, out: ?[*]u8, out_stride: c_int) callconv(.c) c_int {
    const sp = src orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 256 or h > 256) return abi.ERR_INVALID;
    if (src_stride < w or out_stride < w) return abi.ERR_INVALID;
    if (radius < 1 or radius > 4 or eps <= 0 or strength < 0 or strength > 256) return abi.ERR_INVALID;
    const uw: usize = @intCast(w);
    const uh: usize = @intCast(h);
    const ss: usize = @intCast(src_stride);
    const os: usize = @intCast(out_stride);
    const r: i32 = radius;
    for (0..uh) |y| {
        for (0..uw) |x| {
            var sum: i64 = 0;
            var sum_sq: i64 = 0;
            var count: i64 = 0;
            var dy: i32 = -r;
            while (dy <= r) : (dy += 1) {
                var dx: i32 = -r;
                while (dx <= r) : (dx += 1) {
                    var nx: i32 = @as(i32, @intCast(x)) + dx;
                    var ny: i32 = @as(i32, @intCast(y)) + dy;
                    if (nx < 0) nx = 0;
                    if (ny < 0) ny = 0;
                    if (nx >= w) nx = w - 1;
                    if (ny >= h) ny = h - 1;
                    const px: i64 = sp[@as(usize, @intCast(ny)) * ss + @as(usize, @intCast(nx))];
                    sum += px;
                    sum_sq += px * px;
                    count += 1;
                }
            }
            const mean: f64 = @as(f64, @floatFromInt(sum)) / @as(f64, @floatFromInt(count));
            var variance: f64 = @as(f64, @floatFromInt(sum_sq)) / @as(f64, @floatFromInt(count)) - mean * mean;
            if (variance < 0) variance = 0;
            const guide: f64 = variance / (variance + @as(f64, @floatFromInt(eps)));
            const center: f64 = @floatFromInt(sp[y * ss + x]);
            const guided: f64 = mean + guide * (center - mean);
            const mix: f64 = @as(f64, @floatFromInt(strength)) / 256.0;
            var value: i64 = @intFromFloat(@round(center + mix * (guided - center)));
            if (value < 0) value = 0;
            if (value > 255) value = 255;
            o[y * os + x] = @intCast(value);
        }
    }
    return abi.OK;
}
export fn if_av1_decode_intra_tile(data: ?[*]const u8, len: usize, eob_cdf: ?[*]u16, eob_n: usize, base_cdfs: ?[*]u16, base_n: usize, ctx_count: usize, br_cdf: ?[*]u16, br_n: usize, quant: i32, shift: c_int, mode: c_int, angle_delta: c_int, block: c_int, plane_w: c_int, plane_h: c_int, out: ?[*]u8, out_stride: c_int, scratch: ?[*]u8, scratch_stride: c_int, lf_limit: c_int, lf_blimit: c_int, lf_thresh: c_int, cdef_pri: c_int, cdef_sec: c_int, cdef_damping: c_int, cdef_dir: c_int, out_blocks: ?*usize, out_nonzero: ?*usize, out_max_bits: ?*i64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const ecdf = eob_cdf orelse return abi.ERR_INVALID;
    const bases = base_cdfs orelse return abi.ERR_INVALID;
    const br = br_cdf orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (len == 0 or (block != 4 and block != 8)) return abi.ERR_INVALID;
    if (plane_w <= 0 or plane_h <= 0 or plane_w > 128 or plane_h > 128) return abi.ERR_INVALID;
    if (@mod(plane_w, block) != 0 or @mod(plane_h, block) != 0 or out_stride < plane_w) return abi.ERR_INVALID;
    if (!av1CheckBlockCdfs(ecdf, eob_n, bases, base_n, ctx_count, br, br_n)) return abi.ERR_PARSE;
    if (quant <= 0 or shift < 0 or shift > 16) return abi.ERR_INVALID;
    const ub: usize = @intCast(block);
    const uw: usize = @intCast(plane_w);
    const uh: usize = @intCast(plane_h);
    const os: usize = @intCast(out_stride);
    var dec: Av1Symbol = undefined;
    dec.init(d, len, true);
    var blocks: usize = 0;
    var nonzero_total: usize = 0;
    var by: usize = 0;
    while (by < uh) : (by += ub) {
        var bx: usize = 0;
        while (bx < uw) : (bx += ub) {
            var above: [8]u8 = @splat(128);
            var left: [8]u8 = @splat(128);
            if (by > 0) {
                for (0..ub) |i| above[i] = o[(by - 1) * os + bx + i];
            }
            if (bx > 0) {
                for (0..ub) |i| left[i] = o[(by + i) * os + bx - 1];
            }
            const corner: c_int = if (bx > 0 and by > 0) o[(by - 1) * os + bx - 1] else if (by > 0) above[0] else if (bx > 0) left[0] else 128;
            var nz: usize = 0;
            const rc = av1DecodeIntraBlockScanDec(&dec, ecdf, eob_n, bases, base_n, ctx_count, br, br_n, quant, quant, shift, mode, angle_delta, block, block, &above, &left, corner, o + by * os + bx, out_stride, null, &nz);
            if (rc != abi.OK) return rc;
            blocks += 1;
            nonzero_total += nz;
        }
    }
    if (scratch != null and (lf_limit > 0 or cdef_pri > 0 or cdef_sec > 0)) {
        const rc = if_av1_filter_plane(o, out_stride, plane_w, plane_h, lf_limit, lf_blimit, lf_thresh, cdef_pri, cdef_sec, cdef_damping, cdef_dir, null, null, scratch, scratch_stride);
        if (rc != abi.OK) return rc;
    }
    if (out_blocks) |p| p.* = blocks;
    if (out_nonzero) |p| p.* = nonzero_total;
    if (out_max_bits) |p| p.* = dec.max_bits;
    return abi.OK;
}

export fn if_av1_coeff_context2(levels: ?[*]const i32, w: c_int, h: c_int, x: c_int, y: c_int, plane: c_int, tx_class: c_int, out_ctx: ?*c_int) callconv(.c) c_int {
    const lv = levels orelse return abi.ERR_INVALID;
    const o = out_ctx orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 64 or h > 64 or x < 0 or y < 0 or x >= w or y >= h) return abi.ERR_INVALID;
    if (plane < 0 or plane > 2 or tx_class < 0 or tx_class > 4) return abi.ERR_INVALID;
    if (x == 0 and y == 0) {
        o.* = if (plane == 0) 0 else 1;
        return abi.OK;
    }
    const uw: usize = @intCast(w);
    const offsets = [5][2]i32{ .{ 1, 0 }, .{ 0, 1 }, .{ 1, 1 }, .{ 2, 0 }, .{ 0, 2 } };
    const weights = [5]i32{ 2, 2, 1, 1, 1 };
    var sum: i32 = 0;
    for (offsets, weights) |off, wgt| {
        const nx = x + off[0];
        const ny = y + off[1];
        if (nx < w and ny < h) {
            const val = lv[@as(usize, @intCast(ny)) * uw + @as(usize, @intCast(nx))];
            const mag: i32 = if (val < 0) -val else val;
            sum += wgt * (if (mag > 3) 3 else mag);
        }
    }
    var ctx: c_int = 1;
    if (sum >= 2) ctx = 2;
    if (sum >= 6) ctx = 3;
    if (sum >= 12) ctx = 4;
    if (x + y >= 2 * (tx_class + 2) and ctx > 1) ctx -= 1;
    if (plane != 0 and ctx > 1) ctx -= 1;
    o.* = ctx;
    return abi.OK;
}
fn av1DecodeIntraTileDec(dec: *Av1Symbol, ecdf: [*]u16, eob_n: usize, bases: [*]u16, base_n: usize, ctx_count: usize, br: [*]u16, br_n: usize, quant_dc: i32, quant_ac: i32, shift: c_int, mode: c_int, angle_delta: c_int, block: c_int, plane_w: c_int, plane_h: c_int, o: [*]u8, out_stride: c_int, blocks: *usize, nonzero_total: *usize) c_int {
    const ub: usize = @intCast(block);
    const uw: usize = @intCast(plane_w);
    const uh: usize = @intCast(plane_h);
    const os: usize = @intCast(out_stride);
    var by: usize = 0;
    while (by < uh) : (by += ub) {
        var bx: usize = 0;
        while (bx < uw) : (bx += ub) {
            var above: [8]u8 = @splat(128);
            var left: [8]u8 = @splat(128);
            if (by > 0) {
                for (0..ub) |i| above[i] = o[(by - 1) * os + bx + i];
            }
            if (bx > 0) {
                for (0..ub) |i| left[i] = o[(by + i) * os + bx - 1];
            }
            const corner: c_int = if (bx > 0 and by > 0) o[(by - 1) * os + bx - 1] else if (by > 0) above[0] else if (bx > 0) left[0] else 128;
            var nz: usize = 0;
            const rc = av1DecodeIntraBlockScanDec(dec, ecdf, eob_n, bases, base_n, ctx_count, br, br_n, quant_dc, quant_ac, shift, mode, angle_delta, block, block, &above, &left, corner, o + by * os + bx, out_stride, null, &nz);
            if (rc != abi.OK) return rc;
            blocks.* += 1;
            nonzero_total.* += nz;
        }
    }
    return abi.OK;
}
export fn if_av1_decode_intra_frame(data: ?[*]const u8, len: usize, qindex: c_int, block: c_int, width: c_int, height: c_int, sub_x: c_int, sub_y: c_int, y_mode: c_int, uv_mode: c_int, angle_delta: c_int, y_out: ?[*]u8, y_stride: c_int, u_out: ?[*]u8, u_stride: c_int, v_out: ?[*]u8, v_stride: c_int, scratch: ?[*]u8, scratch_stride: c_int, lf_limit: c_int, lf_blimit: c_int, lf_thresh: c_int, cdef_pri: c_int, cdef_sec: c_int, cdef_damping: c_int, cdef_dir: c_int, out_blocks: ?*usize, out_nonzero: ?*usize, out_max_bits: ?*i64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const yo = y_out orelse return abi.ERR_INVALID;
    const uo = u_out orelse return abi.ERR_INVALID;
    const vo = v_out orelse return abi.ERR_INVALID;
    if (len == 0 or (block != 4 and block != 8)) return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 128 or height > 128) return abi.ERR_INVALID;
    if (@mod(width, block) != 0 or @mod(height, block) != 0 or y_stride < width) return abi.ERR_INVALID;
    if (sub_x < 0 or sub_x > 1 or sub_y < 0 or sub_y > 1) return abi.ERR_INVALID;
    const cw: c_int = @divTrunc(width, @as(c_int, 1) << @intCast(sub_x));
    const ch: c_int = @divTrunc(height, @as(c_int, 1) << @intCast(sub_y));
    if (cw <= 0 or ch <= 0 or @mod(cw, block) != 0 or @mod(ch, block) != 0) return abi.ERR_INVALID;
    if (u_stride < cw or v_stride < cw) return abi.ERR_INVALID;
    var quant_dc: i32 = 0;
    var quant_ac: i32 = 0;
    var rc = if_av1_quant_from_qindex(qindex, &quant_dc, &quant_ac);
    if (rc != abi.OK) return rc;
    var eob_cdf: [9]u16 = @splat(0);
    rc = if_av1_prior_cdf(0, &eob_cdf, 8);
    if (rc != abi.OK) return rc;
    var base_cdfs: [5 * 6]u16 = @splat(0);
    for (0..5) |ctx| {
        rc = if_av1_context_prior_cdf(1, @intCast(ctx), @ptrCast(&base_cdfs[ctx * 6]), 5);
        if (rc != abi.OK) return rc;
    }
    var br_cdf: [5]u16 = @splat(0);
    rc = if_av1_prior_cdf(2, &br_cdf, 4);
    if (rc != abi.OK) return rc;
    var dec: Av1Symbol = undefined;
    dec.init(d, len, true);
    var blocks: usize = 0;
    var nonzero: usize = 0;
    rc = av1DecodeIntraTileDec(&dec, &eob_cdf, 8, &base_cdfs, 5, 5, &br_cdf, 4, quant_dc, quant_ac, 0, y_mode, angle_delta, block, width, height, yo, y_stride, &blocks, &nonzero);
    if (rc != abi.OK) return rc;
    rc = av1DecodeIntraTileDec(&dec, &eob_cdf, 8, &base_cdfs, 5, 5, &br_cdf, 4, quant_dc, quant_ac, 0, uv_mode, angle_delta, block, cw, ch, uo, u_stride, &blocks, &nonzero);
    if (rc != abi.OK) return rc;
    rc = av1DecodeIntraTileDec(&dec, &eob_cdf, 8, &base_cdfs, 5, 5, &br_cdf, 4, quant_dc, quant_ac, 0, uv_mode, angle_delta, block, cw, ch, vo, v_stride, &blocks, &nonzero);
    if (rc != abi.OK) return rc;
    if (scratch != null and (lf_limit > 0 or cdef_pri > 0 or cdef_sec > 0)) {
        rc = if_av1_filter_plane(yo, y_stride, width, height, lf_limit, lf_blimit, lf_thresh, cdef_pri, cdef_sec, cdef_damping, cdef_dir, null, null, scratch, scratch_stride);
        if (rc != abi.OK) return rc;
    }
    if (out_blocks) |p| p.* = blocks;
    if (out_nonzero) |p| p.* = nonzero;
    if (out_max_bits) |p| p.* = dec.max_bits;
    return abi.OK;
}

export fn if_av1_quant_table(dc_out: ?[*]i32, ac_out: ?[*]i32, cap: usize) callconv(.c) c_int {
    if (cap < 256) return abi.ERR_INVALID;
    if (dc_out == null and ac_out == null) return abi.ERR_INVALID;
    for (0..256) |q| {
        var dc: i32 = 0;
        var ac: i32 = 0;
        const rc = if_av1_quant_from_qindex(@intCast(q), &dc, &ac);
        if (rc != abi.OK) return rc;
        if (dc_out) |o| o[q] = dc;
        if (ac_out) |o| o[q] = ac;
    }
    return abi.OK;
}
export fn if_av1_restore_plane(pixels: ?[*]u8, stride: c_int, w: c_int, h: c_int, mode: c_int, lf_limit: c_int, lf_blimit: c_int, lf_thresh: c_int, cdef_pri: c_int, cdef_sec: c_int, cdef_damping: c_int, cdef_dir: c_int, wiener_h: ?[*]const i32, wiener_v: ?[*]const i32, sgr_radius: c_int, sgr_eps: c_int, sgr_strength: c_int, scratch: ?[*]u8, scratch_stride: c_int) callconv(.c) c_int {
    const px = pixels orelse return abi.ERR_INVALID;
    const sc = scratch orelse return abi.ERR_INVALID;
    if (mode < 0 or mode > 3) return abi.ERR_INVALID;
    if ((mode == 1 or mode == 3) and (wiener_h == null or wiener_v == null)) return abi.ERR_INVALID;
    var rc = if_av1_filter_plane(px, stride, w, h, lf_limit, lf_blimit, lf_thresh, cdef_pri, cdef_sec, cdef_damping, cdef_dir, if (mode == 1 or mode == 3) wiener_h else null, if (mode == 1 or mode == 3) wiener_v else null, sc, scratch_stride);
    if (rc != abi.OK) return rc;
    if (mode == 2 or mode == 3) {
        rc = if_av1_sgr_filter(px, stride, w, h, sgr_radius, sgr_eps, sgr_strength, sc, scratch_stride);
        if (rc != abi.OK) return rc;
        const uw: usize = @intCast(w);
        const uh: usize = @intCast(h);
        const st: usize = @intCast(stride);
        const ss: usize = @intCast(scratch_stride);
        for (0..uh) |y| @memcpy(px[y * st .. y * st + uw], sc[y * ss .. y * ss + uw]);
    }
    return abi.OK;
}
export fn if_av1_decode_tile_group_frame(data: ?[*]const u8, len: usize, num_tiles: c_int, tile_cols_log2: c_int, tile_rows_log2: c_int, qindex: c_int, block: c_int, width: c_int, height: c_int, sub_x: c_int, sub_y: c_int, y_mode: c_int, uv_mode: c_int, angle_delta: c_int, y_out: ?[*]u8, y_stride: c_int, u_out: ?[*]u8, u_stride: c_int, v_out: ?[*]u8, v_stride: c_int, scratch: ?[*]u8, scratch_stride: c_int, lf_limit: c_int, lf_blimit: c_int, lf_thresh: c_int, cdef_pri: c_int, cdef_sec: c_int, cdef_damping: c_int, cdef_dir: c_int, out_tiles: ?*usize, out_blocks: ?*usize, out_nonzero: ?*usize, out_max_bits: ?*i64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const yo = y_out orelse return abi.ERR_INVALID;
    const uo = u_out orelse return abi.ERR_INVALID;
    const vo = v_out orelse return abi.ERR_INVALID;
    if (tile_cols_log2 < 0 or tile_cols_log2 > 3 or tile_rows_log2 < 0 or tile_rows_log2 > 3) return abi.ERR_INVALID;
    const cols: c_int = @as(c_int, 1) << @intCast(tile_cols_log2);
    const rows: c_int = @as(c_int, 1) << @intCast(tile_rows_log2);
    if (num_tiles != cols * rows or num_tiles > 64) return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or @mod(width, cols) != 0 or @mod(height, rows) != 0) return abi.ERR_INVALID;
    const tile_w: c_int = @divTrunc(width, cols);
    const tile_h: c_int = @divTrunc(height, rows);
    if (sub_x < 0 or sub_x > 1 or sub_y < 0 or sub_y > 1) return abi.ERR_INVALID;
    const ctile_w: c_int = @divTrunc(tile_w, @as(c_int, 1) << @intCast(sub_x));
    const ctile_h: c_int = @divTrunc(tile_h, @as(c_int, 1) << @intCast(sub_y));
    if (ctile_w <= 0 or ctile_h <= 0) return abi.ERR_INVALID;
    var spans: [64]Av1TileSpan = @splat(.{ .tile_index = 0, .offset = 0, .len = 0 });
    var count: usize = 0;
    var header_bytes: usize = 0;
    var rc = if_av1_tile_spans(d, len, num_tiles, tile_cols_log2, tile_rows_log2, &spans, spans.len, &count, &header_bytes);
    if (rc != abi.OK) return rc;
    if (count == 0 or count > @as(usize, @intCast(num_tiles))) return abi.ERR_PARSE;
    var blocks_total: usize = 0;
    var nonzero_total: usize = 0;
    var max_bits_total: i64 = 0;
    for (0..count) |i| {
        const span = spans[i];
        if (span.tile_index < 0 or span.tile_index >= num_tiles or span.len == 0 or span.offset + span.len > len) return abi.ERR_PARSE;
        const tx: c_int = @mod(span.tile_index, cols);
        const ty: c_int = @divTrunc(span.tile_index, cols);
        const y_off: usize = @intCast(ty * tile_h * y_stride + tx * tile_w);
        const u_off: usize = @intCast(ty * ctile_h * u_stride + tx * ctile_w);
        const v_off: usize = @intCast(ty * ctile_h * v_stride + tx * ctile_w);
        var blocks: usize = 0;
        var nonzero: usize = 0;
        var max_bits: i64 = 0;
        rc = if_av1_decode_intra_frame(d + span.offset, span.len, qindex, block, tile_w, tile_h, sub_x, sub_y, y_mode, uv_mode, angle_delta, yo + y_off, y_stride, uo + u_off, u_stride, vo + v_off, v_stride, scratch, scratch_stride, lf_limit, lf_blimit, lf_thresh, cdef_pri, cdef_sec, cdef_damping, cdef_dir, &blocks, &nonzero, &max_bits);
        if (rc != abi.OK) return rc;
        blocks_total += blocks;
        nonzero_total += nonzero;
        max_bits_total += max_bits;
    }
    if (out_tiles) |p| p.* = count;
    if (out_blocks) |p| p.* = blocks_total;
    if (out_nonzero) |p| p.* = nonzero_total;
    if (out_max_bits) |p| p.* = max_bits_total;
    return abi.OK;
}

const SeekPos = struct {
    offset: u64 = 0,
    block_offset: i64 = -1,
    time_s: f64 = 0,
    init_end: u64 = 0,
    found: bool = false,
};
fn webmSeekScanInfo(d: [*]const u8, start: usize, end: usize, scale: *u64) void {
    var pos = start;
    while (pos < end) {
        var elem: EbmlElem = undefined;
        if (!ebmlParse(d, end, pos, end, &elem)) return;
        if (elem.id == 0x2ad7b1) scale.* = ebmlUintClamp(d, elem.body_off, @intCast(elem.size), 1000000000);
        pos = elem.body_off + @as(usize, @intCast(elem.size));
        if (elem.unknown_size) return;
    }
}
fn webmSeekScanTracks(d: [*]const u8, start: usize, end: usize, video_track: *u64, audio_track: *u64) void {
    var pos = start;
    while (pos < end) {
        var elem: EbmlElem = undefined;
        if (!ebmlParse(d, end, pos, end, &elem)) return;
        const elem_end = if (elem.unknown_size) end else elem.body_off + @as(usize, @intCast(elem.size));
        if (elem.id == 0xae) {
            var number: u64 = 0;
            var track_type: u64 = 0;
            var p = elem.body_off;
            while (p < elem_end) {
                var sub: EbmlElem = undefined;
                if (!ebmlParse(d, elem_end, p, elem_end, &sub)) break;
                if (sub.id == 0xd7) number = ebmlUint(d, sub.body_off, @intCast(sub.size));
                if (sub.id == 0x83) track_type = ebmlUint(d, sub.body_off, @intCast(sub.size));
                if (sub.unknown_size) break;
                p = sub.body_off + @as(usize, @intCast(sub.size));
            }
            if (track_type == 1 and video_track.* == 0) video_track.* = number;
            if (track_type == 2 and audio_track.* == 0) audio_track.* = number;
        }
        if (elem.unknown_size) return;
        pos = elem_end;
    }
}
fn webmSeekParseCues(d: [*]const u8, start: usize, end: usize, seg_base: usize, scale: u64, target_s: f64, want_track: u64, best: *SeekPos) void {
    var pos = start;
    while (pos < end) {
        var elem: EbmlElem = undefined;
        if (!ebmlParse(d, end, pos, end, &elem)) return;
        const elem_end = if (elem.unknown_size) end else elem.body_off + @as(usize, @intCast(elem.size));
        if (elem.id == 0xbb) {
            var cue_time: ?u64 = null;
            var p = elem.body_off;
            while (p < elem_end) {
                var sub: EbmlElem = undefined;
                if (!ebmlParse(d, elem_end, p, elem_end, &sub)) break;
                const sub_end = if (sub.unknown_size) elem_end else sub.body_off + @as(usize, @intCast(sub.size));
                if (sub.id == 0xb3) {
                    cue_time = ebmlUint(d, sub.body_off, @intCast(sub.size));
                } else if (sub.id == 0xb7 and cue_time != null) {
                    var cue_track: u64 = 0;
                    var cluster_pos: ?u64 = null;
                    var relative_pos: ?u64 = null;
                    var q = sub.body_off;
                    while (q < sub_end) {
                        var item: EbmlElem = undefined;
                        if (!ebmlParse(d, sub_end, q, sub_end, &item)) break;
                        if (item.id == 0xf7) cue_track = ebmlUint(d, item.body_off, @intCast(item.size));
                        if (item.id == 0xf1) cluster_pos = ebmlUint(d, item.body_off, @intCast(item.size));
                        if (item.id == 0xf0) relative_pos = ebmlUint(d, item.body_off, @intCast(item.size));
                        if (item.unknown_size) break;
                        q = item.body_off + @as(usize, @intCast(item.size));
                    }
                    if (cluster_pos) |cp| {
                        const time_s = @as(f64, @floatFromInt(cue_time.?)) * @as(f64, @floatFromInt(scale)) / 1e9;
                        const track_ok = want_track == 0 or cue_track == 0 or cue_track == want_track;
                        if (track_ok and time_s <= target_s + 0.0005 and (!best.found or time_s >= best.time_s)) {
                            best.offset = seg_base + cp;
                            best.block_offset = if (relative_pos) |rp| @intCast(seg_base + cp + rp) else -1;
                            best.time_s = time_s;
                            best.found = true;
                        }
                    }
                }
                if (sub.unknown_size) break;
                p = sub_end;
            }
        }
        if (elem.unknown_size) return;
        pos = elem_end;
    }
}
fn webmSeekScanClusters(d: [*]const u8, start: usize, end: usize, scale: u64, target_s: f64, want_track: u64, best: *SeekPos, first_cluster: *?usize) void {
    var pos = start;
    while (pos < end) {
        var elem: EbmlElem = undefined;
        if (!ebmlParse(d, end, pos, end, &elem)) return;
        const elem_end = if (elem.unknown_size) end else elem.body_off + @as(usize, @intCast(elem.size));
        if (elem.id == 0x1f43b675) {
            if (first_cluster.* == null) first_cluster.* = pos;
            var cluster_ts: i64 = 0;
            var keyframe_time: ?f64 = null;
            var p = elem.body_off;
            while (p < elem_end) {
                var sub: EbmlElem = undefined;
                if (!ebmlParse(d, elem_end, p, elem_end, &sub)) break;
                const sub_end = if (sub.unknown_size) elem_end else sub.body_off + @as(usize, @intCast(sub.size));
                if (sub.id == 0xe7) {
                    cluster_ts = @intCast(ebmlUintClamp(d, sub.body_off, @intCast(sub.size), 9007199254740992));
                } else if ((sub.id == 0xa3 or sub.id == 0xa1) and keyframe_time == null) {
                    var track_no: u64 = 0;
                    var unknown = false;
                    const vint_len = ebmlReadSize(d, elem_end, sub.body_off, &track_no, &unknown);
                    if (vint_len > 0 and sub.body_off + vint_len + 3 <= sub_end) {
                        const flags = d[sub.body_off + vint_len + 2];
                        if ((flags & 0x80) != 0 and (want_track == 0 or track_no == want_track)) {
                            const tc_raw = rd16be(d, sub.body_off + vint_len);
                            const tc_rel: i64 = if (tc_raw >= 32768) @as(i64, tc_raw) - 65536 else tc_raw;
                            keyframe_time = @as(f64, @floatFromInt(cluster_ts + tc_rel)) * @as(f64, @floatFromInt(scale)) / 1e9;
                        }
                    }
                }
                if (sub.unknown_size) break;
                p = sub_end;
            }
            const cluster_time = keyframe_time orelse @as(f64, @floatFromInt(cluster_ts)) * @as(f64, @floatFromInt(scale)) / 1e9;
            if (cluster_time <= target_s + 0.0005 and (!best.found or cluster_time >= best.time_s)) {
                best.offset = pos;
                best.block_offset = -1;
                best.time_s = cluster_time;
                best.found = true;
            }
        }
        if (elem.unknown_size) return;
        pos = elem_end;
    }
}
fn webmSeekPosition(d: [*]const u8, len: usize, target_s: f64, want_track_in: u64, out: *SeekPos) c_int {
    var scale: u64 = 1000000;
    var video_track: u64 = 0;
    var audio_track: u64 = 0;
    var seg_base: ?usize = null;
    var seg_start: usize = 0;
    var seg_end: usize = len;
    var pos: usize = 0;
    while (pos < len) {
        var elem: EbmlElem = undefined;
        if (!ebmlParse(d, len, pos, len, &elem)) break;
        if (elem.id == 0x18538067) {
            seg_base = elem.body_off;
            seg_start = elem.body_off;
            seg_end = if (elem.unknown_size) len else elem.body_off + @as(usize, @intCast(elem.size));
            break;
        }
        if (elem.unknown_size) break;
        pos = elem.body_off + @as(usize, @intCast(elem.size));
    }
    const base = seg_base orelse return abi.ERR_PARSE;
    var cues_range: ?struct { start: usize, end: usize } = null;
    var first_cluster: ?usize = null;
    pos = seg_start;
    while (pos < seg_end) {
        var elem: EbmlElem = undefined;
        if (!ebmlParse(d, seg_end, pos, seg_end, &elem)) break;
        const elem_end = if (elem.unknown_size) seg_end else elem.body_off + @as(usize, @intCast(elem.size));
        switch (elem.id) {
            0x1549a966 => webmSeekScanInfo(d, elem.body_off, elem_end, &scale),
            0x1654ae6b => webmSeekScanTracks(d, elem.body_off, elem_end, &video_track, &audio_track),
            0x1c53bb6b => cues_range = .{ .start = elem.body_off, .end = elem_end },
            0x1f43b675 => {
                if (first_cluster == null) first_cluster = pos;
            },
            else => {},
        }
        if (elem.unknown_size) {
            if (elem.id == 0x1f43b675) {
                var scan_best = SeekPos{};
                webmSeekScanClusters(d, seg_start, seg_end, scale, target_s, if (want_track_in != 0) want_track_in else video_track, &scan_best, &first_cluster);
                if (scan_best.found) out.* = scan_best;
            }
            break;
        }
        pos = elem_end;
    }
    out.init_end = first_cluster orelse seg_end;
    const want_track = if (want_track_in != 0) want_track_in else video_track;
    if (cues_range) |cr| {
        var cue_best = SeekPos{};
        webmSeekParseCues(d, cr.start, cr.end, base, scale, target_s, want_track, &cue_best);
        if (cue_best.found) {
            cue_best.init_end = out.init_end;
            out.* = cue_best;
            return abi.OK;
        }
    }
    if (out.found) {
        out.init_end = first_cluster orelse seg_end;
        return abi.OK;
    }
    var scan_best = SeekPos{};
    webmSeekScanClusters(d, seg_start, seg_end, scale, target_s, want_track, &scan_best, &first_cluster);
    out.init_end = first_cluster orelse seg_end;
    if (scan_best.found) {
        scan_best.init_end = out.init_end;
        out.* = scan_best;
        return abi.OK;
    }
    out.offset = first_cluster orelse seg_start;
    out.time_s = 0;
    out.found = first_cluster != null;
    return if (out.found) abi.OK else abi.ERR_NOT_FOUND;
}
const Mp4SeekBox = struct { typ: [4]u8, start: usize, body: usize, end: usize };
fn mp4SeekReadBox(d: [*]const u8, len: usize, pos: usize, end: usize, box: *Mp4SeekBox) bool {
    if (pos + 8 > end or pos + 8 > len) return false;
    var size: u64 = rd32be(d, pos);
    var header: usize = 8;
    if (size == 1) {
        if (pos + 16 > end) return false;
        size = rd64be(d, pos + 8);
        header = 16;
    } else if (size == 0) {
        size = end - pos;
    }
    if (size < header or pos + size > end) return false;
    box.typ = .{ d[pos + 4], d[pos + 5], d[pos + 6], d[pos + 7] };
    box.start = pos;
    box.body = pos + header;
    box.end = pos + @as(usize, @intCast(size));
    return true;
}
fn mp4SeekTypeIs(box: *const Mp4SeekBox, name: *const [4]u8) bool {
    return c.memcmp(&box.typ, name, 4) == 0;
}
fn mp4SeekFindBox(d: [*]const u8, len: usize, start: usize, end: usize, name: *const [4]u8, out: *Mp4SeekBox) bool {
    var pos = start;
    while (pos < end) {
        var box: Mp4SeekBox = undefined;
        if (!mp4SeekReadBox(d, len, pos, end, &box)) return false;
        if (mp4SeekTypeIs(&box, name)) {
            out.* = box;
            return true;
        }
        pos = box.end;
    }
    return false;
}
const Mp4TrackTables = struct {
    track_id: u32 = 0,
    timescale: u32 = 0,
    is_video: bool = false,
    stts: ?Mp4SeekBox = null,
    ctts: ?Mp4SeekBox = null,
    stss: ?Mp4SeekBox = null,
    stsc: ?Mp4SeekBox = null,
    stsz: ?Mp4SeekBox = null,
    stco: ?Mp4SeekBox = null,
    co64: bool = false,
};
fn mp4ParseTrack(d: [*]const u8, len: usize, trak: Mp4SeekBox, track: *Mp4TrackTables) void {
    var box: Mp4SeekBox = undefined;
    if (mp4SeekFindBox(d, len, trak.body, trak.end, "tkhd", &box)) {
        const version = d[box.body];
        const id_off = box.body + 4 + if (version == 1) @as(usize, 16) else @as(usize, 8);
        if (id_off + 4 <= box.end) track.track_id = rd32be(d, id_off);
    }
    var mdia: Mp4SeekBox = undefined;
    if (!mp4SeekFindBox(d, len, trak.body, trak.end, "mdia", &mdia)) return;
    if (mp4SeekFindBox(d, len, mdia.body, mdia.end, "mdhd", &box)) {
        const version = d[box.body];
        const ts_off = box.body + 4 + if (version == 1) @as(usize, 16) else @as(usize, 8);
        if (ts_off + 4 <= box.end) track.timescale = rd32be(d, ts_off);
    }
    if (mp4SeekFindBox(d, len, mdia.body, mdia.end, "hdlr", &box)) {
        if (box.body + 12 <= box.end) track.is_video = c.memcmp(d + box.body + 8, "vide", 4) == 0;
    }
    var minf: Mp4SeekBox = undefined;
    if (!mp4SeekFindBox(d, len, mdia.body, mdia.end, "minf", &minf)) return;
    var stbl: Mp4SeekBox = undefined;
    if (!mp4SeekFindBox(d, len, minf.body, minf.end, "stbl", &stbl)) return;
    if (mp4SeekFindBox(d, len, stbl.body, stbl.end, "stts", &box)) track.stts = box;
    if (mp4SeekFindBox(d, len, stbl.body, stbl.end, "ctts", &box)) track.ctts = box;
    if (mp4SeekFindBox(d, len, stbl.body, stbl.end, "stss", &box)) track.stss = box;
    if (mp4SeekFindBox(d, len, stbl.body, stbl.end, "stsc", &box)) track.stsc = box;
    if (mp4SeekFindBox(d, len, stbl.body, stbl.end, "stsz", &box)) track.stsz = box;
    if (mp4SeekFindBox(d, len, stbl.body, stbl.end, "stco", &box)) track.stco = box;
    if (mp4SeekFindBox(d, len, stbl.body, stbl.end, "co64", &box)) {
        track.stco = box;
        track.co64 = true;
    }
}
fn mp4SampleSeek(d: [*]const u8, len: usize, track: *const Mp4TrackTables, target_s: f64, out: *SeekPos) bool {
    _ = len;
    const stts = track.stts orelse return false;
    const stsc = track.stsc orelse return false;
    const stsz = track.stsz orelse return false;
    const stco = track.stco orelse return false;
    if (track.timescale == 0) return false;
    if (stts.body + 8 > stts.end or stsc.body + 8 > stsc.end or stsz.body + 12 > stsz.end or stco.body + 8 > stco.end) return false;
    const stts_count = rd32be(d, stts.body + 4);
    const stsc_count = rd32be(d, stsc.body + 4);
    const sample_size_fixed = rd32be(d, stsz.body + 4);
    const sample_count = rd32be(d, stsz.body + 8);
    const chunk_count = rd32be(d, stco.body + 4);
    if (sample_count == 0 or chunk_count == 0 or stsc_count == 0) return false;
    const ctts_count: u32 = if (track.ctts) |ct| (if (ct.body + 8 <= ct.end) rd32be(d, ct.body + 4) else 0) else 0;
    const ctts_version: u8 = if (track.ctts) |ct| d[ct.body] else 0;
    const stss_count: u32 = if (track.stss) |ss| (if (ss.body + 8 <= ss.end) rd32be(d, ss.body + 4) else 0) else 0;
    var sample: u32 = 0;
    var decode_time: i64 = 0;
    var stts_idx: u32 = 0;
    var stts_left: u32 = 0;
    var stts_delta: u32 = 0;
    var ctts_idx: u32 = 0;
    var ctts_left: u32 = 0;
    var ctts_offset: i64 = 0;
    var stss_idx: u32 = 0;
    var chunk: u32 = 1;
    var stsc_idx: u32 = 0;
    var samples_per_chunk: u32 = 0;
    var in_chunk: u32 = 0;
    var chunk_offset: u64 = 0;
    var offset_in_chunk: u64 = 0;
    while (sample < sample_count) : (sample += 1) {
        if (stts_left == 0) {
            if (stts_idx >= stts_count) break;
            const at = stts.body + 8 + @as(usize, stts_idx) * 8;
            if (at + 8 > stts.end) break;
            stts_left = rd32be(d, at);
            stts_delta = rd32be(d, at + 4);
            stts_idx += 1;
            if (stts_left == 0) continue;
        }
        if (track.ctts != null and ctts_left == 0 and ctts_idx < ctts_count) {
            const at = track.ctts.?.body + 8 + @as(usize, ctts_idx) * 8;
            if (at + 8 <= track.ctts.?.end) {
                ctts_left = rd32be(d, at);
                const raw = rd32be(d, at + 4);
                ctts_offset = if (ctts_version == 1) @as(i32, @bitCast(raw)) else raw;
                ctts_idx += 1;
            }
        }
        if (in_chunk == 0) {
            if (chunk > chunk_count) break;
            while (stsc_idx + 1 < stsc_count) {
                const next_at = stsc.body + 8 + @as(usize, stsc_idx + 1) * 12;
                if (next_at + 12 > stsc.end) break;
                if (rd32be(d, next_at) > chunk) break;
                stsc_idx += 1;
            }
            const sc_at = stsc.body + 8 + @as(usize, stsc_idx) * 12;
            if (sc_at + 12 > stsc.end) break;
            samples_per_chunk = rd32be(d, sc_at + 4);
            if (samples_per_chunk == 0) break;
            if (track.co64) {
                const at = stco.body + 8 + @as(usize, chunk - 1) * 8;
                if (at + 8 > stco.end) break;
                chunk_offset = rd64be(d, at);
            } else {
                const at = stco.body + 8 + @as(usize, chunk - 1) * 4;
                if (at + 4 > stco.end) break;
                chunk_offset = rd32be(d, at);
            }
            offset_in_chunk = 0;
        }
        const sample_size: u64 = if (sample_size_fixed != 0) sample_size_fixed else blk: {
            const at = stsz.body + 12 + @as(usize, sample) * 4;
            if (at + 4 > stsz.end) break :blk 0;
            break :blk rd32be(d, at);
        };
        var is_sync = true;
        if (track.stss != null) {
            is_sync = false;
            while (stss_idx < stss_count) {
                const at = track.stss.?.body + 8 + @as(usize, stss_idx) * 4;
                if (at + 4 > track.stss.?.end) break;
                const sync_sample = rd32be(d, at);
                if (sync_sample == sample + 1) {
                    is_sync = true;
                    break;
                }
                if (sync_sample > sample + 1) break;
                stss_idx += 1;
            }
        }
        if (is_sync) {
            const pres_time = @as(f64, @floatFromInt(decode_time + ctts_offset)) / @as(f64, @floatFromInt(track.timescale));
            if (pres_time <= target_s + 0.0005 and (!out.found or pres_time >= out.time_s)) {
                out.offset = chunk_offset + offset_in_chunk;
                out.block_offset = @intCast(chunk_offset + offset_in_chunk);
                out.time_s = pres_time;
                out.found = true;
            }
        }
        decode_time += stts_delta;
        stts_left -= 1;
        if (ctts_left > 0) ctts_left -= 1;
        offset_in_chunk += sample_size;
        in_chunk += 1;
        if (in_chunk >= samples_per_chunk) {
            in_chunk = 0;
            chunk += 1;
        }
    }
    return out.found;
}
fn mp4SeekPosition(d: [*]const u8, len: usize, target_s: f64, want_track_id: u64, out: *SeekPos) c_int {
    var moov: ?Mp4SeekBox = null;
    var first_moof: ?usize = null;
    var pos: usize = 0;
    while (pos < len) {
        var box: Mp4SeekBox = undefined;
        if (!mp4SeekReadBox(d, len, pos, len, &box)) break;
        if (mp4SeekTypeIs(&box, "moov")) moov = box;
        if (mp4SeekTypeIs(&box, "moof") and first_moof == null) first_moof = box.start;
        pos = box.end;
    }
    const mv = moov orelse return abi.ERR_PARSE;
    out.init_end = first_moof orelse mv.end;
    var tracks: [16]Mp4TrackTables = @splat(.{});
    var track_count: usize = 0;
    pos = mv.body;
    while (pos < mv.end and track_count < tracks.len) {
        var box: Mp4SeekBox = undefined;
        if (!mp4SeekReadBox(d, len, pos, mv.end, &box)) break;
        if (mp4SeekTypeIs(&box, "trak")) {
            mp4ParseTrack(d, len, box, &tracks[track_count]);
            track_count += 1;
        }
        pos = box.end;
    }
    var chosen: ?*Mp4TrackTables = null;
    for (0..track_count) |i| {
        if (want_track_id != 0 and tracks[i].track_id == want_track_id) chosen = &tracks[i];
    }
    if (chosen == null) {
        for (0..track_count) |i| {
            if (tracks[i].is_video) {
                chosen = &tracks[i];
                break;
            }
        }
    }
    if (chosen == null and track_count > 0) chosen = &tracks[0];
    const track = chosen orelse return abi.ERR_NOT_FOUND;
    if (first_moof != null) {
        var best = SeekPos{};
        pos = 0;
        while (pos < len) {
            var box: Mp4SeekBox = undefined;
            if (!mp4SeekReadBox(d, len, pos, len, &box)) break;
            if (mp4SeekTypeIs(&box, "moof")) {
                var traf: Mp4SeekBox = undefined;
                if (mp4SeekFindBox(d, len, box.body, box.end, "traf", &traf)) {
                    var tfhd: Mp4SeekBox = undefined;
                    var tfdt: Mp4SeekBox = undefined;
                    var track_ok = true;
                    if (mp4SeekFindBox(d, len, traf.body, traf.end, "tfhd", &tfhd) and tfhd.body + 8 <= tfhd.end) {
                        track_ok = rd32be(d, tfhd.body + 4) == track.track_id;
                    }
                    if (track_ok and mp4SeekFindBox(d, len, traf.body, traf.end, "tfdt", &tfdt) and track.timescale > 0) {
                        const version = d[tfdt.body];
                        const decode_time: u64 = if (version == 1) (if (tfdt.body + 12 <= tfdt.end) rd64be(d, tfdt.body + 4) else 0) else (if (tfdt.body + 8 <= tfdt.end) rd32be(d, tfdt.body + 4) else 0);
                        const time_s = @as(f64, @floatFromInt(decode_time)) / @as(f64, @floatFromInt(track.timescale));
                        if (time_s <= target_s + 0.0005 and (!best.found or time_s >= best.time_s)) {
                            best.offset = box.start;
                            best.block_offset = @intCast(box.start);
                            best.time_s = time_s;
                            best.found = true;
                        }
                    }
                }
            }
            pos = box.end;
        }
        if (best.found) {
            best.init_end = out.init_end;
            out.* = best;
            return abi.OK;
        }
    }
    var sample_best = SeekPos{};
    if (mp4SampleSeek(d, len, track, target_s, &sample_best)) {
        sample_best.init_end = out.init_end;
        out.* = sample_best;
        return abi.OK;
    }
    out.offset = 0;
    out.time_s = 0;
    out.found = true;
    return abi.OK;
}
export fn if_media_seek_position(data: ?[*]const u8, len: usize, time_s: f64, track: u64, offset_out: ?*u64, block_offset_out: ?*i64, time_out: ?*f64, init_end_out: ?*u64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (len < 8 or !(time_s >= 0)) return abi.ERR_INVALID;
    var result = SeekPos{};
    var rc: c_int = abi.ERR_UNSUPPORTED;
    if (d[0] == 0x1a and d[1] == 0x45 and d[2] == 0xdf and d[3] == 0xa3) {
        rc = webmSeekPosition(d, len, time_s, track, &result);
    } else if (len >= 12 and c.memcmp(d + 4, "ftyp", 4) == 0) {
        rc = mp4SeekPosition(d, len, time_s, track, &result);
    }
    if (rc != abi.OK) return rc;
    if (offset_out) |o| o.* = result.offset;
    if (block_offset_out) |o| o.* = result.block_offset;
    if (time_out) |o| o.* = result.time_s;
    if (init_end_out) |o| o.* = result.init_end;
    return abi.OK;
}
