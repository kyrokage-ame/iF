const abi = @import("abi.zig");
const c = abi.c;
extern "c" fn sin(x: f64) f64;
extern "c" fn cos(x: f64) f64;
extern "c" fn tan(x: f64) f64;
extern "c" fn sqrt(x: f64) f64;
extern "c" fn pow(x: f64, y: f64) f64;
extern "c" fn fabs(x: f64) f64;
extern "c" fn floor(x: f64) f64;

pub const Pcm = extern struct { samples: ?[*]f32, frames: usize, channels: c_int, sample_rate: c_int };

fn clampF(v: f64, lo: f64, hi: f64) f64 {
    if (v != v) return 0;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}
fn allocF32(n: usize) ?[*]f32 {
    if (n > 67108864) return null;
    const p = abi.allocBytes((if (n == 0) 1 else n) * 4) orelse return null;
    return @ptrCast(@alignCast(p));
}
fn pcmInit(out: *Pcm, frames: usize, channels: c_int, rate: c_int) bool {
    out.samples = null;
    out.frames = 0;
    out.channels = channels;
    out.sample_rate = rate;
    if (channels <= 0 or channels > 64) return false;
    if (frames > 67108864 / @as(usize, @intCast(channels))) return false;
    const total = frames * @as(usize, @intCast(channels));
    const buf = allocF32(total) orelse return false;
    var i: usize = 0;
    while (i < total) : (i += 1) buf[i] = 0;
    out.samples = buf;
    out.frames = frames;
    return true;
}
export fn if_pcm_free(pcm: ?*Pcm) callconv(.c) void {
    const p = pcm orelse return;
    if (p.samples) |s| c.free(@ptrCast(s));
    p.samples = null;
    p.frames = 0;
}
fn rd16le(d: [*]const u8, o: usize) u16 {
    return @as(u16, d[o]) | (@as(u16, d[o + 1]) << 8);
}
fn rd32le(d: [*]const u8, o: usize) u32 {
    return @as(u32, d[o]) | (@as(u32, d[o + 1]) << 8) | (@as(u32, d[o + 2]) << 16) | (@as(u32, d[o + 3]) << 24);
}
fn rd16be(d: [*]const u8, o: usize) u16 {
    return (@as(u16, d[o]) << 8) | @as(u16, d[o + 1]);
}
fn rd32be(d: [*]const u8, o: usize) u32 {
    return (@as(u32, d[o]) << 24) | (@as(u32, d[o + 1]) << 16) | (@as(u32, d[o + 2]) << 8) | @as(u32, d[o + 3]);
}
fn wr16le(d: [*]u8, o: usize, v: u16) void {
    d[o] = @truncate(v);
    d[o + 1] = @truncate(v >> 8);
}
fn wr32le(d: [*]u8, o: usize, v: u32) void {
    d[o] = @truncate(v);
    d[o + 1] = @truncate(v >> 8);
    d[o + 2] = @truncate(v >> 16);
    d[o + 3] = @truncate(v >> 24);
}
fn tagEq(d: [*]const u8, o: usize, tag: *const [4]u8) bool {
    return d[o] == tag[0] and d[o + 1] == tag[1] and d[o + 2] == tag[2] and d[o + 3] == tag[3];
}
fn mulawDecode(v: u8) f32 {
    const u: i32 = ~@as(i32, v);
    const sign: i32 = u & 0x80;
    const exp: u5 = @intCast((u >> 4) & 7);
    const mant: i32 = u & 15;
    var s: i32 = ((mant << 3) + 0x84) << exp;
    s -= 0x84;
    if (sign != 0) s = -s;
    return @as(f32, @floatFromInt(s)) / 32124.0;
}
fn alawDecode(v: u8) f32 {
    const a: i32 = @as(i32, v) ^ 0x55;
    var s: i32 = (a & 15) << 4;
    const exp: i32 = (a >> 4) & 7;
    if (exp == 0) {
        s += 8;
    } else if (exp == 1) {
        s += 0x108;
    } else {
        s += 0x108;
        s <<= @intCast(exp - 1);
    }
    if ((a & 0x80) == 0) s = -s;
    return @as(f32, @floatFromInt(s)) / 32256.0;
}

const ima_step = [89]i32{ 7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767 };
const ima_index = [16]i32{ -1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8 };
fn imaNibble(pred: *i32, index: *i32, nib: u8) i32 {
    const step = ima_step[@intCast(index.*)];
    var diff = step >> 3;
    if ((nib & 4) != 0) diff += step;
    if ((nib & 2) != 0) diff += step >> 1;
    if ((nib & 1) != 0) diff += step >> 2;
    if ((nib & 8) != 0) pred.* -= diff else pred.* += diff;
    if (pred.* > 32767) pred.* = 32767;
    if (pred.* < -32768) pred.* = -32768;
    index.* += ima_index[nib & 15];
    if (index.* < 0) index.* = 0;
    if (index.* > 88) index.* = 88;
    return pred.*;
}
const ms_adapt = [16]i32{ 230, 230, 230, 230, 307, 409, 512, 614, 768, 614, 512, 409, 307, 230, 230, 230 };
fn wavAdpcmDecode(d: [*]const u8, format: u16, channels: usize, rate: u32, block_align: usize, data_off: usize, data_len: usize, fact_frames: usize, fmt_off: usize, fmt_len: usize, big: bool, o: *Pcm, err: ?[*]u8, errcap: usize) c_int {
    if (channels == 0 or channels > 8 or block_align == 0) {
        abi.setErr(err, errcap, "wav adpcm channels unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    const header_bytes = if (format == 0x11) 4 * channels else 7 * channels;
    if (format == 0x11 and channels > 1 and block_align > header_bytes and (block_align - header_bytes) % (4 * channels) != 0) {
        abi.setErr(err, errcap, "wav ima adpcm block alignment invalid");
        return abi.ERR_PARSE;
    }
    if (block_align <= header_bytes) {
        abi.setErr(err, errcap, "wav adpcm block too small");
        return abi.ERR_PARSE;
    }
    const frames_per_block = 1 + (if (format == 0x11) (block_align - header_bytes) * 2 / channels else 1 + (block_align - header_bytes) * 2 / channels);
    const full_blocks = data_len / block_align;
    const tail = data_len % block_align;
    const has_tail = tail > header_bytes;
    const blocks = full_blocks + @as(usize, if (has_tail) 1 else 0);
    var frames = full_blocks * frames_per_block;
    if (has_tail) {
        frames += 1 + (if (format == 0x11) (tail - header_bytes) * 2 / channels else 1 + (tail - header_bytes) * 2 / channels);
    }
    if (fact_frames > 0 and fact_frames < frames) frames = fact_frames;
    if (!pcmInit(o, frames, @intCast(channels), @intCast(rate))) return abi.ERR_OOM;
    const buf = o.samples.?;
    var coef: [16][2]i32 = .{ .{ 256, 0 }, .{ 512, -256 }, .{ 0, 0 }, .{ 192, 64 }, .{ 240, 0 }, .{ 460, -208 }, .{ 392, -232 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } };
    var coef_count: usize = 7;
    if (format == 2 and fmt_len >= 22) {
        const ncoef: usize = if (big) rd16be(d, fmt_off + 20) else rd16le(d, fmt_off + 20);
        if (ncoef > 0 and ncoef <= 16 and fmt_len >= 22 + ncoef * 4) {
            coef_count = ncoef;
            for (0..ncoef) |i| {
                coef[i][0] = @as(i16, @bitCast(if (big) rd16be(d, fmt_off + 22 + i * 4) else rd16le(d, fmt_off + 22 + i * 4)));
                coef[i][1] = @as(i16, @bitCast(if (big) rd16be(d, fmt_off + 24 + i * 4) else rd16le(d, fmt_off + 24 + i * 4)));
            }
        }
    }
    var out_frame: usize = 0;
    for (0..blocks) |blk| {
        if (out_frame >= frames) break;
        const base = data_off + blk * block_align;
        const block_end = @min(base + block_align, data_off + data_len);
        if (format == 0x11) {
            var pred: [8]i32 = @splat(0);
            var index: [8]i32 = @splat(0);
            for (0..channels) |ch| {
                pred[ch] = @as(i16, @bitCast(if (big) rd16be(d, base + ch * 4) else rd16le(d, base + ch * 4)));
                index[ch] = @min(@as(i32, d[base + ch * 4 + 2]), 88);
                buf[out_frame * channels + ch] = @as(f32, @floatFromInt(pred[ch])) / 32768.0;
            }
            out_frame += 1;
            var pos = base + header_bytes;
            while (out_frame < frames and pos < block_end) {
                if (channels == 1) {
                    const byte = d[pos];
                    pos += 1;
                    buf[out_frame] = @as(f32, @floatFromInt(imaNibble(&pred[0], &index[0], byte & 15))) / 32768.0;
                    out_frame += 1;
                    if (out_frame < frames) {
                        buf[out_frame] = @as(f32, @floatFromInt(imaNibble(&pred[0], &index[0], byte >> 4))) / 32768.0;
                        out_frame += 1;
                    }
                } else {
                    var vals: [8][8]i32 = @splat(@splat(0));
                    var got: [8]usize = @splat(0);
                    for (0..channels) |ch| {
                        for (0..4) |k| {
                            if (pos >= block_end) break;
                            const byte = d[pos];
                            pos += 1;
                            vals[k * 2][ch] = imaNibble(&pred[ch], &index[ch], byte & 15);
                            vals[k * 2 + 1][ch] = imaNibble(&pred[ch], &index[ch], byte >> 4);
                            got[ch] += 2;
                        }
                    }
                    var avail: usize = 8;
                    for (0..channels) |ch| avail = @min(avail, got[ch]);
                    if (avail == 0) break;
                    for (0..avail) |k| {
                        if (out_frame >= frames) break;
                        for (0..channels) |ch| buf[out_frame * channels + ch] = @as(f32, @floatFromInt(vals[k][ch])) / 32768.0;
                        out_frame += 1;
                    }
                }
            }
        } else {
            var pred_idx: [8]usize = @splat(0);
            var delta: [8]i32 = @splat(0);
            var s1: [8]i32 = @splat(0);
            var s2: [8]i32 = @splat(0);
            for (0..channels) |ch| {
                pred_idx[ch] = @min(@as(usize, d[base + ch]), coef_count - 1);
                delta[ch] = @max(@as(i32, @as(i16, @bitCast(if (big) rd16be(d, base + channels + ch * 2) else rd16le(d, base + channels + ch * 2)))), 16);
                s1[ch] = @as(i16, @bitCast(if (big) rd16be(d, base + channels * 3 + ch * 2) else rd16le(d, base + channels * 3 + ch * 2)));
                s2[ch] = @as(i16, @bitCast(if (big) rd16be(d, base + channels * 5 + ch * 2) else rd16le(d, base + channels * 5 + ch * 2)));
                buf[out_frame * channels + ch] = @as(f32, @floatFromInt(s2[ch])) / 32768.0;
            }
            out_frame += 1;
            if (out_frame < frames) {
                for (0..channels) |ch| buf[out_frame * channels + ch] = @as(f32, @floatFromInt(s1[ch])) / 32768.0;
                out_frame += 1;
            }
            var pos = base + header_bytes;
            var ch: usize = 0;
            var high = true;
            while (out_frame < frames and pos < block_end) {
                const byte = d[pos];
                const nib: u8 = if (high) byte >> 4 else byte & 15;
                if (high) {
                    high = false;
                } else {
                    high = true;
                    pos += 1;
                }
                const signed_nib: i64 = if (nib >= 8) @as(i64, nib) - 16 else nib;
                var pred64 = ((@as(i64, s1[ch]) * coef[pred_idx[ch]][0] + @as(i64, s2[ch]) * coef[pred_idx[ch]][1]) >> 8) + signed_nib * delta[ch];
                if (pred64 > 32767) pred64 = 32767;
                if (pred64 < -32768) pred64 = -32768;
                const pred: i32 = @intCast(pred64);
                delta[ch] = @divTrunc(ms_adapt[nib] * delta[ch], 256);
                if (delta[ch] < 16) delta[ch] = 16;
                s2[ch] = s1[ch];
                s1[ch] = pred;
                buf[out_frame * channels + ch] = @as(f32, @floatFromInt(pred)) / 32768.0;
                ch += 1;
                if (ch >= channels) {
                    ch = 0;
                    out_frame += 1;
                }
            }
        }
    }
    o.frames = out_frame;
    return abi.OK;
}
export fn if_wav_decode(data: ?[*]const u8, len: usize, out: ?*Pcm, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.samples = null;
    o.frames = 0;
    o.channels = 0;
    o.sample_rate = 0;
    if (len < 44) {
        abi.setErr(err, errcap, "wav too short");
        return abi.ERR_PARSE;
    }
    const is_rifx = tagEq(d, 0, "RIFX");
    const is_rf64 = tagEq(d, 0, "RF64");
    if (!tagEq(d, 0, "RIFF") and !is_rifx and !is_rf64) {
        abi.setErr(err, errcap, "not riff");
        return abi.ERR_PARSE;
    }
    if (!tagEq(d, 8, "WAVE")) {
        abi.setErr(err, errcap, "not wave");
        return abi.ERR_PARSE;
    }
    var fmt_off: usize = 0;
    var fmt_len: usize = 0;
    var data_off: usize = 0;
    var data_len: usize = 0;
    var ds64_data: u64 = 0;
    var fact_frames: usize = 0;
    var pos: usize = 12;
    while (pos + 8 <= len) {
        const chunk_len: usize = if (is_rifx) rd32be(d, pos + 4) else rd32le(d, pos + 4);
        const body = pos + 8;
        if (body > len) break;
        const avail = len - body;
        const take = if (chunk_len < avail) chunk_len else avail;
        if (tagEq(d, pos, "fmt ")) {
            fmt_off = body;
            fmt_len = take;
        } else if (tagEq(d, pos, "data")) {
            data_off = body;
            data_len = take;
            if (is_rf64 and ds64_data > 0 and ds64_data < avail) data_len = @intCast(ds64_data);
        } else if (tagEq(d, pos, "fact") and take >= 4) {
            fact_frames = if (is_rifx) rd32be(d, body) else rd32le(d, body);
        } else if (tagEq(d, pos, "ds64") and take >= 28) {
            ds64_data = @as(u64, rd32le(d, body + 12)) | (@as(u64, rd32le(d, body + 16)) << 32);
        }
        if (chunk_len > avail) break;
        pos = body + chunk_len + (chunk_len & 1);
    }
    if (fmt_len < 16 or data_off == 0) {
        abi.setErr(err, errcap, "wav missing fmt or data");
        return abi.ERR_PARSE;
    }
    var format: u16 = if (is_rifx) rd16be(d, fmt_off) else rd16le(d, fmt_off);
    const channels: u16 = if (is_rifx) rd16be(d, fmt_off + 2) else rd16le(d, fmt_off + 2);
    const rate: u32 = if (is_rifx) rd32be(d, fmt_off + 4) else rd32le(d, fmt_off + 4);
    var bits: u16 = if (is_rifx) rd16be(d, fmt_off + 14) else rd16le(d, fmt_off + 14);
    if (format == 0xfffe and fmt_len >= 40) {
        format = if (is_rifx) rd16be(d, fmt_off + 24) else rd16le(d, fmt_off + 24);
        const valid_bits: u16 = if (is_rifx) rd16be(d, fmt_off + 18) else rd16le(d, fmt_off + 18);
        if (valid_bits > 0 and valid_bits <= bits) bits = bits;
    }
    if (channels == 0 or channels > 64 or rate == 0 or rate > 768000) {
        abi.setErr(err, errcap, "wav bad channels or rate");
        return abi.ERR_PARSE;
    }
    if (format == 0x50 or format == 0x55) {
        var mp3_info: Mp3Info = undefined;
        return if_mp3_decode_all(d + data_off, data_len, o, &mp3_info, err, errcap);
    }
    if (format == 2 or format == 0x11) {
        const block_align: usize = if (is_rifx) rd16be(d, fmt_off + 12) else rd16le(d, fmt_off + 12);
        return wavAdpcmDecode(d, format, channels, rate, block_align, data_off, data_len, fact_frames, fmt_off, fmt_len, is_rifx, o, err, errcap);
    }
    if (format == 6 or format == 7) bits = 8;
    if (bits != 8 and bits != 16 and bits != 24 and bits != 32 and bits != 64) {
        abi.setErr(err, errcap, "wav unsupported bits");
        return abi.ERR_UNSUPPORTED;
    }
    if (format != 1 and format != 3 and format != 6 and format != 7) {
        abi.setErr(err, errcap, "wav unsupported format");
        return abi.ERR_UNSUPPORTED;
    }
    if (format == 3 and bits != 16 and bits != 32 and bits != 64) return abi.ERR_UNSUPPORTED;
    const bytes_per: usize = bits / 8;
    const frame_bytes = bytes_per * channels;
    const frames = data_len / frame_bytes;
    if (!pcmInit(o, frames, @intCast(channels), @intCast(rate))) return abi.ERR_OOM;
    const buf = o.samples.?;
    var i: usize = 0;
    while (i < frames * channels) : (i += 1) {
        const p = data_off + i * bytes_per;
        var v: f32 = 0;
        if (format == 6) {
            v = alawDecode(d[p]);
        } else if (format == 7) {
            v = mulawDecode(d[p]);
        } else if (format == 3 and bits == 16) {
            const h: u32 = if (is_rifx) rd16be(d, p) else rd16le(d, p);
            const sign: f32 = if ((h & 0x8000) != 0) -1 else 1;
            const exp: i32 = @intCast((h >> 10) & 0x1f);
            const frac: f32 = @floatFromInt(h & 0x3ff);
            if (exp == 0) {
                v = sign * (frac / 1024.0) * 0.00006097555;
            } else if (exp == 31) {
                v = if (frac == 0) sign * 4 else 0;
            } else {
                var scale: f32 = 1;
                var e = exp - 15;
                while (e > 0) : (e -= 1) scale *= 2;
                while (e < 0) : (e += 1) scale *= 0.5;
                v = sign * (1.0 + frac / 1024.0) * scale;
            }
            v = @floatCast(clampF(v, -4, 4));
        } else if (format == 3 and bits == 32) {
            const raw: u32 = if (is_rifx) rd32be(d, p) else rd32le(d, p);
            v = @bitCast(raw);
            v = @floatCast(clampF(v, -4, 4));
        } else if (format == 3 and bits == 64) {
            var raw: u64 = 0;
            var k: usize = 0;
            while (k < 8) : (k += 1) {
                const idx = if (is_rifx) p + k else p + 7 - k;
                raw = (raw << 8) | d[idx];
            }
            const fv: f64 = @bitCast(raw);
            v = @floatCast(clampF(fv, -4, 4));
        } else if (bits == 8) {
            v = (@as(f32, @floatFromInt(d[p])) - 128.0) / 128.0;
        } else if (bits == 16) {
            const raw: i16 = @bitCast(if (is_rifx) rd16be(d, p) else rd16le(d, p));
            v = @as(f32, @floatFromInt(raw)) / 32768.0;
        } else if (bits == 24) {
            var raw: i32 = 0;
            if (is_rifx) {
                raw = (@as(i32, d[p]) << 16) | (@as(i32, d[p + 1]) << 8) | d[p + 2];
            } else {
                raw = @as(i32, d[p]) | (@as(i32, d[p + 1]) << 8) | (@as(i32, d[p + 2]) << 16);
            }
            if ((raw & 0x800000) != 0) raw -= 0x1000000;
            v = @as(f32, @floatFromInt(raw)) / 8388608.0;
        } else if (bits == 64) {
            var raw: u64 = 0;
            var k: usize = 0;
            while (k < 8) : (k += 1) {
                const idx = if (is_rifx) p + k else p + 7 - k;
                raw = (raw << 8) | d[idx];
            }
            v = @floatCast(@as(f64, @floatFromInt(@as(i64, @bitCast(raw)))) / 9223372036854775808.0);
        } else {
            const raw: i32 = @bitCast(if (is_rifx) rd32be(d, p) else rd32le(d, p));
            v = @as(f32, @floatFromInt(raw)) / 2147483648.0;
        }
        buf[i] = v;
    }
    return abi.OK;
}
export fn if_wav_encode(pcm: ?*const Pcm, bits: c_int, out: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const p = pcm orelse return abi.ERR_INVALID;
    const op = out orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    op.* = null;
    ol.* = 0;
    if (p.channels <= 0 or p.channels > 64 or p.sample_rate <= 0 or p.sample_rate > 768000) return abi.ERR_INVALID;
    if (bits != 8 and bits != 16 and bits != 24 and bits != 32 and bits != -32) return abi.ERR_UNSUPPORTED;
    const bytes_per: usize = if (bits < 0) 4 else @intCast(@divTrunc(bits, 8));
    if (p.frames > 67108864 / @as(usize, @intCast(p.channels))) return abi.ERR_INVALID;
    const total_samples = p.frames * @as(usize, @intCast(p.channels));
    if (total_samples > 0 and p.samples == null) return abi.ERR_INVALID;
    const data_len = total_samples * bytes_per;
    if (data_len > 0x7fffff00) return abi.ERR_INVALID;
    const buf = abi.allocBytes(44 + data_len) orelse return abi.ERR_OOM;
    _ = c.memcpy(buf, "RIFF", 4);
    wr32le(buf, 4, @intCast(36 + data_len));
    _ = c.memcpy(buf + 8, "WAVEfmt ", 8);
    wr32le(buf, 16, 16);
    wr16le(buf, 20, if (bits < 0) 3 else 1);
    wr16le(buf, 22, @intCast(p.channels));
    wr32le(buf, 24, @intCast(p.sample_rate));
    wr32le(buf, 28, @intCast(@as(usize, @intCast(p.sample_rate)) * @as(usize, @intCast(p.channels)) * bytes_per));
    wr16le(buf, 32, @intCast(@as(usize, @intCast(p.channels)) * bytes_per));
    wr16le(buf, 34, if (bits < 0) 32 else @intCast(bits));
    _ = c.memcpy(buf + 36, "data", 4);
    wr32le(buf, 40, @intCast(data_len));
    var i: usize = 0;
    while (i < total_samples) : (i += 1) {
        const v = clampF(p.samples.?[i], -1, 1);
        const dst = 44 + i * bytes_per;
        if (bits == -32) {
            const fv: f32 = @floatCast(v);
            wr32le(buf, dst, @bitCast(fv));
        } else if (bits == 8) {
            const q: i32 = @intFromFloat(@round(v * 127.0) + 128.0);
            buf[dst] = @intCast(if (q < 0) 0 else if (q > 255) 255 else q);
        } else if (bits == 16) {
            const q: i32 = @intFromFloat(@round(v * 32767.0));
            wr16le(buf, dst, @bitCast(@as(i16, @intCast(q))));
        } else if (bits == 24) {
            const q: i32 = @intFromFloat(@round(v * 8388607.0));
            const u: u32 = @bitCast(q);
            buf[dst] = @truncate(u);
            buf[dst + 1] = @truncate(u >> 8);
            buf[dst + 2] = @truncate(u >> 16);
        } else {
            const q: i64 = @intFromFloat(@round(v * 2147483647.0));
            wr32le(buf, dst, @bitCast(@as(i32, @intCast(q))));
        }
    }
    op.* = buf;
    ol.* = 44 + data_len;
    return abi.OK;
}
export fn if_audio_resample(in: ?*const Pcm, out_rate: c_int, quality: c_int, out: ?*Pcm) callconv(.c) c_int {
    const p = in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.samples = null;
    o.frames = 0;
    if (p.channels <= 0 or p.channels > 64 or p.sample_rate <= 0 or p.sample_rate > 768000 or out_rate <= 0 or out_rate > 768000) return abi.ERR_INVALID;
    if (p.frames > 67108864 / @as(usize, @intCast(p.channels))) return abi.ERR_INVALID;
    if (p.frames > 0 and p.samples == null) return abi.ERR_INVALID;
    const ratio = @as(f64, @floatFromInt(out_rate)) / @as(f64, @floatFromInt(p.sample_rate));
    const out_frames_f = floor(@as(f64, @floatFromInt(p.frames)) * ratio + 0.5);
    if (out_frames_f > 268435456) return abi.ERR_INVALID;
    const out_frames: usize = @intFromFloat(out_frames_f);
    if (!pcmInit(o, out_frames, p.channels, out_rate)) return abi.ERR_OOM;
    if (p.frames == 0 or out_frames == 0) return abi.OK;
    const src = p.samples.?;
    const dst = o.samples.?;
    const ch: usize = @intCast(p.channels);
    const cutoff = if (ratio < 1) ratio * 0.92 else 0.92;
    const radius: f64 = if (quality == 0) 1 else 24;
    if (quality != 0 and radius / cutoff > 4096) {
        const pref_raw = c.malloc((p.frames + 1) * @sizeOf(f64)) orelse {
            if_pcm_free(o);
            return abi.ERR_OOM;
        };
        defer c.free(pref_raw);
        const pref: [*]f64 = @ptrCast(@alignCast(pref_raw));
        const half_window = 0.5 / ratio;
        var chan2: usize = 0;
        while (chan2 < ch) : (chan2 += 1) {
            pref[0] = 0;
            for (0..p.frames) |fi| pref[fi + 1] = pref[fi] + @as(f64, src[fi * ch + chan2]);
            var oi: usize = 0;
            while (oi < out_frames) : (oi += 1) {
                const center2 = @as(f64, @floatFromInt(oi)) / ratio;
                var lo_f = floor(center2 - half_window);
                var hi_f = floor(center2 + half_window) + 1;
                if (lo_f < 0) lo_f = 0;
                if (hi_f > @as(f64, @floatFromInt(p.frames))) hi_f = @floatFromInt(p.frames);
                if (hi_f <= lo_f) hi_f = lo_f + 1;
                const lo_i: usize = @intFromFloat(lo_f);
                const hi_i: usize = @intFromFloat(hi_f);
                dst[oi * ch + chan2] = @floatCast((pref[hi_i] - pref[lo_i]) / @as(f64, @floatFromInt(hi_i - lo_i)));
            }
        }
        return abi.OK;
    }
    var i: usize = 0;
    while (i < out_frames) : (i += 1) {
        const center = @as(f64, @floatFromInt(i)) / ratio;
        var chan: usize = 0;
        while (chan < ch) : (chan += 1) {
            var acc: f64 = 0;
            var wsum: f64 = 0;
            if (quality == 0) {
                const i0f = floor(center);
                const frac = center - i0f;
                var idx0: i64 = @intFromFloat(i0f);
                if (idx0 < 0) idx0 = 0;
                if (idx0 >= @as(i64, @intCast(p.frames))) idx0 = @intCast(p.frames - 1);
                var idx1: i64 = idx0 + 1;
                if (idx1 >= @as(i64, @intCast(p.frames))) idx1 = @intCast(p.frames - 1);
                acc = @as(f64, src[@as(usize, @intCast(idx0)) * ch + chan]) * (1 - frac) + @as(f64, src[@as(usize, @intCast(idx1)) * ch + chan]) * frac;
                dst[i * ch + chan] = @floatCast(acc);
            } else {
                const start_f = floor(center - radius / cutoff);
                const end_f = floor(center + radius / cutoff);
                var j: i64 = @intFromFloat(@max(start_f, 0));
                const jend: i64 = @intFromFloat(@min(end_f, @as(f64, @floatFromInt(p.frames - 1))));
                while (j <= jend) : (j += 1) {
                    if (j < 0 or j >= @as(i64, @intCast(p.frames))) continue;
                    const x = (center - @as(f64, @floatFromInt(j))) * cutoff;
                    if (fabs(x) >= radius) continue;
                    var sinc: f64 = 1;
                    if (fabs(x) > 1e-9) sinc = sin(3.141592653589793 * x) / (3.141592653589793 * x);
                    const win = 0.5 + 0.5 * cos(3.141592653589793 * x / radius);
                    const w = sinc * win * cutoff;
                    acc += @as(f64, src[@as(usize, @intCast(j)) * ch + chan]) * w;
                    wsum += w;
                }
                if (wsum > 0.2) acc = acc / wsum;
                dst[i * ch + chan] = @floatCast(acc);
            }
        }
    }
    return abi.OK;
}
fn panGains(pan_in: f32, volume: f32, gl: *f32, gr: *f32) void {
    const pan = clampF(pan_in, -1, 1);
    const ang = (pan + 1) * 3.141592653589793 / 4;
    gl.* = @floatCast(@as(f64, volume) * cos(ang) * 1.4142135623730951);
    gr.* = @floatCast(@as(f64, volume) * sin(ang) * 1.4142135623730951);
}
export fn if_audio_apply_volume_pan(pcm: ?*Pcm, volume: f32, pan: f32) callconv(.c) c_int {
    const p = pcm orelse return abi.ERR_INVALID;
    if (p.frames == 0) return abi.OK;
    if (p.channels < 1 or p.channels > 64) return abi.ERR_INVALID;
    if (!(volume == volume) or volume > 1.0e30 or volume < -1.0e30) return abi.ERR_INVALID;
    const buf = p.samples orelse return abi.ERR_INVALID;
    var gl: f32 = 0;
    var gr: f32 = 0;
    panGains(pan, volume, &gl, &gr);
    const ch: usize = @intCast(p.channels);
    var i: usize = 0;
    while (i < p.frames) : (i += 1) {
        if (ch == 1) {
            buf[i] *= volume;
        } else {
            buf[i * ch] *= gl;
            buf[i * ch + 1] *= gr;
            var k: usize = 2;
            while (k < ch) : (k += 1) buf[i * ch + k] *= volume;
        }
    }
    return abi.OK;
}
export fn if_audio_mix(dst: ?*Pcm, src: ?*const Pcm, dst_frame: usize, volume: f32, pan: f32) callconv(.c) c_int {
    const d = dst orelse return abi.ERR_INVALID;
    const s = src orelse return abi.ERR_INVALID;
    if (d.channels <= 0 or d.channels > 64 or s.channels <= 0 or s.channels > 64) return abi.ERR_INVALID;
    if (!(volume == volume) or volume > 1.0e30 or volume < -1.0e30) return abi.ERR_INVALID;
    if (s.frames == 0 or dst_frame >= d.frames) return abi.OK;
    const dbuf = d.samples orelse return abi.ERR_INVALID;
    const sbuf = s.samples orelse return abi.ERR_INVALID;
    var gl: f32 = 0;
    var gr: f32 = 0;
    panGains(pan, volume, &gl, &gr);
    const dch: usize = @intCast(d.channels);
    const sch: usize = @intCast(s.channels);
    var i: usize = 0;
    while (i < s.frames) : (i += 1) {
        const df = dst_frame + i;
        if (df >= d.frames) break;
        if (dch == 1) {
            var v: f32 = 0;
            var k: usize = 0;
            while (k < sch) : (k += 1) v += sbuf[i * sch + k];
            dbuf[df] += v / @as(f32, @floatFromInt(sch)) * volume;
        } else if (sch == 1) {
            dbuf[df * dch] += sbuf[i] * gl;
            dbuf[df * dch + 1] += sbuf[i] * gr;
        } else {
            dbuf[df * dch] += sbuf[i * sch] * gl;
            dbuf[df * dch + 1] += sbuf[i * sch + 1] * gr;
            var k: usize = 2;
            while (k < dch and k < sch) : (k += 1) dbuf[df * dch + k] += sbuf[i * sch + k] * volume;
        }
    }
    return abi.OK;
}
export fn if_audio_convert_channels(in: ?*const Pcm, out_channels: c_int, out: ?*Pcm) callconv(.c) c_int {
    const p = in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.samples = null;
    o.frames = 0;
    if (p.channels <= 0 or p.channels > 64 or out_channels <= 0 or out_channels > 64) return abi.ERR_INVALID;
    if (p.frames > 0 and p.samples == null) return abi.ERR_INVALID;
    if (!pcmInit(o, p.frames, out_channels, p.sample_rate)) return abi.ERR_OOM;
    if (p.frames == 0) return abi.OK;
    const src = p.samples orelse return abi.ERR_INVALID;
    const dst = o.samples.?;
    const ich: usize = @intCast(p.channels);
    const och: usize = @intCast(out_channels);
    var i: usize = 0;
    while (i < p.frames) : (i += 1) {
        if (och == 1) {
            var v: f32 = 0;
            var k: usize = 0;
            while (k < ich) : (k += 1) v += src[i * ich + k];
            dst[i] = v / @as(f32, @floatFromInt(ich));
        } else if (ich == 1) {
            var k: usize = 0;
            while (k < och) : (k += 1) dst[i * och + k] = src[i];
        } else {
            var k: usize = 0;
            while (k < och and k < ich) : (k += 1) dst[i * och + k] = src[i * ich + k];
        }
    }
    return abi.OK;
}
const Mp3Info = extern struct { sample_rate: c_int, channels: c_int, bitrate_kbps: c_int, frame_bytes: c_int, samples_per_frame: c_int, mpeg_version: c_int, layer: c_int, mode: c_int, mode_extension: c_int, padding: bool, crc_present: bool };
const sfb_long_width = [9][22]u16{
    .{ 4, 4, 4, 4, 4, 4, 6, 6, 8, 8, 10, 12, 16, 20, 24, 28, 34, 42, 50, 54, 76, 158 },
    .{ 4, 4, 4, 4, 4, 4, 6, 6, 6, 8, 10, 12, 16, 18, 22, 28, 34, 40, 46, 54, 54, 192 },
    .{ 4, 4, 4, 4, 4, 4, 6, 6, 8, 10, 12, 16, 20, 24, 30, 38, 46, 56, 68, 84, 102, 26 },
    .{ 6, 6, 6, 6, 6, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 38, 46, 52, 60, 68, 58, 54 },
    .{ 6, 6, 6, 6, 6, 6, 8, 10, 12, 14, 16, 18, 22, 26, 32, 38, 46, 54, 62, 70, 76, 36 },
    .{ 6, 6, 6, 6, 6, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 38, 46, 52, 60, 68, 58, 54 },
    .{ 6, 6, 6, 6, 6, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 38, 46, 52, 60, 68, 58, 54 },
    .{ 6, 6, 6, 6, 6, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 38, 46, 52, 60, 68, 58, 54 },
    .{ 12, 12, 12, 12, 12, 12, 16, 20, 24, 28, 32, 40, 48, 56, 64, 76, 90, 2, 2, 2, 2, 2 },
};
const sfb_short_width = [9][13]u16{
    .{ 4, 4, 4, 4, 6, 8, 10, 12, 14, 18, 22, 30, 56 },
    .{ 4, 4, 4, 4, 6, 6, 10, 12, 14, 16, 20, 26, 66 },
    .{ 4, 4, 4, 4, 6, 8, 12, 16, 20, 26, 34, 42, 12 },
    .{ 4, 4, 4, 6, 6, 8, 10, 14, 18, 26, 32, 42, 18 },
    .{ 4, 4, 4, 6, 8, 10, 12, 14, 18, 24, 32, 44, 12 },
    .{ 4, 4, 4, 6, 8, 10, 12, 14, 18, 24, 30, 40, 18 },
    .{ 4, 4, 4, 6, 8, 10, 12, 14, 18, 24, 30, 40, 18 },
    .{ 4, 4, 4, 6, 8, 10, 12, 14, 18, 24, 30, 40, 18 },
    .{ 8, 8, 8, 12, 16, 20, 24, 28, 36, 2, 2, 2, 26 },
};
const slen1_tab = [16]u32{ 0, 0, 0, 0, 3, 1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4 };
const slen2_tab = [16]u32{ 0, 1, 2, 3, 0, 1, 2, 3, 1, 2, 3, 1, 2, 3, 2, 3 };
const pretab = [22]u32{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 3, 3, 3, 2, 0 };
const linbits_tab = [32]u32{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3, 4, 6, 8, 10, 13, 4, 5, 6, 7, 8, 9, 11, 13 };
const antialias_c = [8]f64{ -0.6, -0.535, -0.33, -0.185, -0.095, -0.041, -0.0142, -0.0037 };
const huff1 = [_]i16{ -5, -3, -1, 17, 1, 16, 0 };
const huff2 = [_]i16{ -15, -11, -9, -5, -3, -1, 34, 2, 18, -1, 33, 32, 17, -1, 1, 16, 0 };
const huff3 = [_]i16{ -13, -11, -9, -5, -3, -1, 34, 2, 18, -1, 33, 32, 16, 17, -1, 1, 0 };
const huff5 = [_]i16{ -29, -25, -23, -15, -7, -5, -3, -1, 51, 35, 50, 49, -3, -1, 19, 3, -1, 48, 34, -3, -1, 18, 33, -1, 2, 32, 17, -1, 1, 16, 0 };
const huff6 = [_]i16{ -25, -19, -13, -9, -5, -3, -1, 51, 3, 35, -1, 50, 48, -1, 19, 49, -3, -1, 34, 2, 18, -3, -1, 33, 32, 1, -1, 17, -1, 16, 0 };
const huff7 = [_]i16{ -69, -65, -57, -39, -29, -17, -11, -7, -3, -1, 85, 69, -1, 84, 83, -1, 53, 68, -3, -1, 37, 82, 21, -5, -1, 81, -1, 5, 52, -1, 80, -1, 67, 51, -5, -3, -1, 36, 66, 20, -1, 65, 64, -11, -7, -3, -1, 4, 35, -1, 50, 3, -1, 19, 49, -3, -1, 48, 34, 18, -5, -1, 33, -1, 2, 32, 17, -1, 1, 16, 0 };
const huff8 = [_]i16{ -65, -63, -59, -45, -31, -19, -13, -7, -5, -3, -1, 85, 84, 69, 83, -3, -1, 53, 68, 37, -3, -1, 82, 5, 21, -5, -1, 81, -1, 52, 67, -3, -1, 80, 51, 36, -5, -3, -1, 66, 20, 65, -3, -1, 4, 64, -1, 35, 50, -9, -7, -3, -1, 19, 49, -1, 3, 48, 34, -1, 2, 32, -1, 18, 33, 17, -3, -1, 1, 16, 0 };
const huff9 = [_]i16{ -63, -53, -41, -29, -19, -11, -5, -3, -1, 85, 69, 53, -1, 83, -1, 84, 5, -3, -1, 68, 37, -1, 82, 21, -3, -1, 81, 52, -1, 67, -1, 80, 4, -7, -3, -1, 36, 66, -1, 51, 64, -1, 20, 65, -5, -3, -1, 35, 50, 19, -1, 49, -1, 3, 48, -5, -3, -1, 34, 2, 18, -1, 33, 32, -3, -1, 17, 1, -1, 16, 0 };
const huff10 = [_]i16{ -125, -121, -111, -83, -55, -35, -21, -13, -7, -3, -1, 119, 103, -1, 118, 87, -3, -1, 117, 102, 71, -3, -1, 116, 86, -1, 101, 55, -9, -3, -1, 115, 70, -3, -1, 85, 84, 99, -1, 39, 114, -11, -5, -3, -1, 100, 7, 112, -1, 98, -1, 69, 53, -5, -1, 6, -1, 83, 68, 23, -17, -5, -1, 113, -1, 54, 38, -5, -3, -1, 37, 82, 21, -1, 81, -1, 52, 67, -3, -1, 22, 97, -1, 96, -1, 5, 80, -19, -11, -7, -3, -1, 36, 66, -1, 51, 4, -1, 20, 65, -3, -1, 64, 35, -1, 50, 3, -3, -1, 19, 49, -1, 48, 34, -7, -3, -1, 18, 33, -1, 2, 32, 17, -1, 1, 16, 0 };
const huff11 = [_]i16{ -121, -113, -89, -59, -43, -27, -17, -7, -3, -1, 119, 103, -1, 118, 117, -3, -1, 102, 71, -1, 116, -1, 87, 85, -5, -3, -1, 86, 101, 55, -1, 115, 70, -9, -7, -3, -1, 69, 84, -1, 53, 83, 39, -1, 114, -1, 100, 7, -5, -1, 113, -1, 23, 112, -3, -1, 54, 99, -1, 96, -1, 68, 37, -13, -7, -5, -3, -1, 82, 5, 21, 98, -3, -1, 38, 6, 22, -5, -1, 97, -1, 81, 52, -5, -1, 80, -1, 67, 51, -1, 36, 66, -15, -11, -7, -3, -1, 20, 65, -1, 4, 64, -1, 35, 50, -1, 19, 49, -5, -3, -1, 3, 48, 34, 33, -5, -1, 18, -1, 2, 32, 17, -3, -1, 1, 16, 0 };
const huff12 = [_]i16{ -115, -99, -73, -45, -27, -17, -9, -5, -3, -1, 119, 103, 118, -1, 87, 117, -3, -1, 102, 71, -1, 116, 101, -3, -1, 86, 55, -3, -1, 115, 85, 39, -7, -3, -1, 114, 70, -1, 100, 23, -5, -1, 113, -1, 7, 112, -1, 54, 99, -13, -9, -3, -1, 69, 84, -1, 68, -1, 6, 5, -1, 38, 98, -5, -1, 97, -1, 22, 96, -3, -1, 53, 83, -1, 37, 82, -17, -7, -3, -1, 21, 81, -1, 52, 67, -5, -3, -1, 80, 4, 36, -1, 66, 20, -3, -1, 51, 65, -1, 35, 50, -11, -7, -5, -3, -1, 64, 3, 48, 19, -1, 49, 34, -1, 18, 33, -7, -5, -3, -1, 2, 32, 0, 17, -1, 1, 16 };
const huff13 = [_]i16{ -509, -503, -475, -405, -333, -265, -205, -153, -115, -83, -53, -35, -21, -13, -9, -7, -5, -3, -1, 254, 252, 253, 237, 255, -1, 239, 223, -3, -1, 238, 207, -1, 222, 191, -9, -3, -1, 251, 206, -1, 220, -1, 175, 233, -1, 236, 221, -9, -5, -3, -1, 250, 205, 190, -1, 235, 159, -3, -1, 249, 234, -1, 189, 219, -17, -9, -3, -1, 143, 248, -1, 204, -1, 174, 158, -5, -1, 142, -1, 127, 126, 247, -5, -1, 218, -1, 173, 188, -3, -1, 203, 246, 111, -15, -7, -3, -1, 232, 95, -1, 157, 217, -3, -1, 245, 231, -1, 172, 187, -9, -3, -1, 79, 244, -3, -1, 202, 230, 243, -1, 63, -1, 141, 216, -21, -9, -3, -1, 47, 242, -3, -1, 110, 156, 15, -5, -3, -1, 201, 94, 171, -3, -1, 125, 215, 78, -11, -5, -3, -1, 200, 214, 62, -1, 185, -1, 155, 170, -1, 31, 241, -23, -13, -5, -1, 240, -1, 186, 229, -3, -1, 228, 140, -1, 109, 227, -5, -1, 226, -1, 46, 14, -1, 30, 225, -15, -7, -3, -1, 224, 93, -1, 213, 124, -3, -1, 199, 77, -1, 139, 184, -7, -3, -1, 212, 154, -1, 169, 108, -1, 198, 61, -37, -21, -9, -5, -3, -1, 211, 123, 45, -1, 210, 29, -5, -1, 183, -1, 92, 197, -3, -1, 153, 122, 195, -7, -5, -3, -1, 167, 151, 75, 209, -3, -1, 13, 208, -1, 138, 168, -11, -7, -3, -1, 76, 196, -1, 107, 182, -1, 60, 44, -3, -1, 194, 91, -3, -1, 181, 137, 28, -43, -23, -11, -5, -1, 193, -1, 152, 12, -1, 192, -1, 180, 106, -5, -3, -1, 166, 121, 59, -1, 179, -1, 136, 90, -11, -5, -1, 43, -1, 165, 105, -1, 164, -1, 120, 135, -5, -1, 148, -1, 119, 118, 178, -11, -3, -1, 27, 177, -3, -1, 11, 176, -1, 150, 74, -7, -3, -1, 58, 163, -1, 89, 149, -1, 42, 162, -47, -23, -9, -3, -1, 26, 161, -3, -1, 10, 104, 160, -5, -3, -1, 134, 73, 147, -3, -1, 57, 88, -1, 133, 103, -9, -3, -1, 41, 146, -3, -1, 87, 117, 56, -5, -1, 131, -1, 102, 71, -3, -1, 116, 86, -1, 101, 115, -11, -3, -1, 25, 145, -3, -1, 9, 144, -1, 72, 132, -7, -5, -1, 114, -1, 70, 100, 40, -1, 130, 24, -41, -27, -11, -5, -3, -1, 55, 39, 23, -1, 113, -1, 85, 7, -7, -3, -1, 112, 54, -1, 99, 69, -3, -1, 84, 38, -1, 98, 53, -5, -1, 129, -1, 8, 128, -3, -1, 22, 97, -1, 6, 96, -13, -9, -5, -3, -1, 83, 68, 37, -1, 82, 5, -1, 21, 81, -7, -3, -1, 52, 67, -1, 80, 36, -3, -1, 66, 51, 20, -19, -11, -5, -1, 65, -1, 4, 64, -3, -1, 35, 50, 19, -3, -1, 49, 3, -1, 48, 34, -3, -1, 18, 33, -1, 2, 32, -3, -1, 17, 1, 16, 0 };
const huff15 = [_]i16{ -495, -445, -355, -263, -183, -115, -77, -43, -27, -13, -7, -3, -1, 255, 239, -1, 254, 223, -1, 238, -1, 253, 207, -7, -3, -1, 252, 222, -1, 237, 191, -1, 251, -1, 206, 236, -7, -3, -1, 221, 175, -1, 250, 190, -3, -1, 235, 205, -1, 220, 159, -15, -7, -3, -1, 249, 234, -1, 189, 219, -3, -1, 143, 248, -1, 204, 158, -7, -3, -1, 233, 127, -1, 247, 173, -3, -1, 218, 188, -1, 111, -1, 174, 15, -19, -11, -3, -1, 203, 246, -3, -1, 142, 232, -1, 95, 157, -3, -1, 245, 126, -1, 231, 172, -9, -3, -1, 202, 187, -3, -1, 217, 141, 79, -3, -1, 244, 63, -1, 243, 216, -33, -17, -9, -3, -1, 230, 47, -1, 242, -1, 110, 240, -3, -1, 31, 241, -1, 156, 201, -7, -3, -1, 94, 171, -1, 186, 229, -3, -1, 125, 215, -1, 78, 228, -15, -7, -3, -1, 140, 200, -1, 62, 109, -3, -1, 214, 227, -1, 155, 185, -7, -3, -1, 46, 170, -1, 226, 30, -5, -1, 225, -1, 14, 224, -1, 93, 213, -45, -25, -13, -7, -3, -1, 124, 199, -1, 77, 139, -1, 212, -1, 184, 154, -7, -3, -1, 169, 108, -1, 198, 61, -1, 211, 210, -9, -5, -3, -1, 45, 13, 29, -1, 123, 183, -5, -1, 209, -1, 92, 208, -1, 197, 138, -17, -7, -3, -1, 168, 76, -1, 196, 107, -5, -1, 182, -1, 153, 12, -1, 60, 195, -9, -3, -1, 122, 167, -1, 166, -1, 192, 11, -1, 194, -1, 44, 91, -55, -29, -15, -7, -3, -1, 181, 28, -1, 137, 152, -3, -1, 193, 75, -1, 180, 106, -5, -3, -1, 59, 121, 179, -3, -1, 151, 136, -1, 43, 90, -11, -5, -1, 178, -1, 165, 27, -1, 177, -1, 176, 105, -7, -3, -1, 150, 74, -1, 164, 120, -3, -1, 135, 58, 163, -17, -7, -3, -1, 89, 149, -1, 42, 162, -3, -1, 26, 161, -3, -1, 10, 160, 104, -7, -3, -1, 134, 73, -1, 148, 57, -5, -1, 147, -1, 119, 9, -1, 88, 133, -53, -29, -13, -7, -3, -1, 41, 103, -1, 118, 146, -1, 145, -1, 25, 144, -7, -3, -1, 72, 132, -1, 87, 117, -3, -1, 56, 131, -1, 102, 71, -7, -3, -1, 40, 130, -1, 24, 129, -7, -3, -1, 116, 8, -1, 128, 86, -3, -1, 101, 55, -1, 115, 70, -17, -7, -3, -1, 39, 114, -1, 100, 23, -3, -1, 85, 113, -3, -1, 7, 112, 54, -7, -3, -1, 99, 69, -1, 84, 38, -3, -1, 98, 22, -3, -1, 6, 96, 53, -33, -19, -9, -5, -1, 97, -1, 83, 68, -1, 37, 82, -3, -1, 21, 81, -3, -1, 5, 80, 52, -7, -3, -1, 67, 36, -1, 66, 51, -1, 65, -1, 20, 4, -9, -3, -1, 35, 50, -3, -1, 64, 3, 19, -3, -1, 49, 48, 34, -9, -7, -3, -1, 18, 33, -1, 2, 32, 17, -3, -1, 1, 16, 0 };
const huff16 = [_]i16{ -509, -503, -461, -323, -103, -37, -27, -15, -7, -3, -1, 239, 254, -1, 223, 253, -3, -1, 207, 252, -1, 191, 251, -5, -1, 175, -1, 250, 159, -3, -1, 249, 248, 143, -7, -3, -1, 127, 247, -1, 111, 246, 255, -9, -5, -3, -1, 95, 245, 79, -1, 244, 243, -53, -1, 240, -1, 63, -29, -19, -13, -7, -5, -1, 206, -1, 236, 221, 222, -1, 233, -1, 234, 217, -1, 238, -1, 237, 235, -3, -1, 190, 205, -3, -1, 220, 219, 174, -11, -5, -1, 204, -1, 173, 218, -3, -1, 126, 172, 202, -5, -3, -1, 201, 125, 94, 189, 242, -93, -5, -3, -1, 47, 15, 31, -1, 241, -49, -25, -13, -5, -1, 158, -1, 188, 203, -3, -1, 142, 232, -1, 157, 231, -7, -3, -1, 187, 141, -1, 216, 110, -1, 230, 156, -13, -7, -3, -1, 171, 186, -1, 229, 215, -1, 78, -1, 228, 140, -3, -1, 200, 62, -1, 109, -1, 214, 155, -19, -11, -5, -3, -1, 185, 170, 225, -1, 212, -1, 184, 169, -5, -1, 123, -1, 183, 208, 227, -7, -3, -1, 14, 224, -1, 93, 213, -3, -1, 124, 199, -1, 77, 139, -75, -45, -27, -13, -7, -3, -1, 154, 108, -1, 198, 61, -3, -1, 92, 197, 13, -7, -3, -1, 138, 168, -1, 153, 76, -3, -1, 182, 122, 60, -11, -5, -3, -1, 91, 137, 28, -1, 192, -1, 152, 121, -1, 226, -1, 46, 30, -15, -7, -3, -1, 211, 45, -1, 210, 209, -5, -1, 59, -1, 151, 136, 29, -7, -3, -1, 196, 107, -1, 195, 167, -1, 44, -1, 194, 181, -23, -13, -7, -3, -1, 193, 12, -1, 75, 180, -3, -1, 106, 166, 179, -5, -3, -1, 90, 165, 43, -1, 178, 27, -13, -5, -1, 177, -1, 11, 176, -3, -1, 105, 150, -1, 74, 164, -5, -3, -1, 120, 135, 163, -3, -1, 58, 89, 42, -97, -57, -33, -19, -11, -5, -3, -1, 149, 104, 161, -3, -1, 134, 119, 148, -5, -3, -1, 73, 87, 103, 162, -5, -1, 26, -1, 10, 160, -3, -1, 57, 147, -1, 88, 133, -9, -3, -1, 41, 146, -3, -1, 118, 9, 25, -5, -1, 145, -1, 144, 72, -3, -1, 132, 117, -1, 56, 131, -21, -11, -5, -3, -1, 102, 40, 130, -3, -1, 71, 116, 24, -3, -1, 129, 128, -3, -1, 8, 86, 55, -9, -5, -1, 115, -1, 101, 70, -1, 39, 114, -5, -3, -1, 100, 85, 7, 23, -23, -13, -5, -1, 113, -1, 112, 54, -3, -1, 99, 69, -1, 84, 38, -3, -1, 98, 22, -1, 97, -1, 6, 96, -9, -5, -1, 83, -1, 53, 68, -1, 37, 82, -1, 81, -1, 21, 5, -33, -23, -13, -7, -3, -1, 52, 67, -1, 80, 36, -3, -1, 66, 51, 20, -5, -1, 65, -1, 4, 64, -1, 35, 50, -3, -1, 19, 49, -3, -1, 3, 48, 34, -3, -1, 18, 33, -1, 2, 32, -3, -1, 17, 1, 16, 0 };
const huff24 = [_]i16{ -451, -117, -43, -25, -15, -7, -3, -1, 239, 254, -1, 223, 253, -3, -1, 207, 252, -1, 191, 251, -5, -1, 250, -1, 175, 159, -1, 249, 248, -9, -5, -3, -1, 143, 127, 247, -1, 111, 246, -3, -1, 95, 245, -1, 79, 244, -71, -7, -3, -1, 63, 243, -1, 47, 242, -5, -1, 241, -1, 31, 240, -25, -9, -1, 15, -3, -1, 238, 222, -1, 237, 206, -7, -3, -1, 236, 221, -1, 190, 235, -3, -1, 205, 220, -1, 174, 234, -15, -7, -3, -1, 189, 219, -1, 204, 158, -3, -1, 233, 173, -1, 218, 188, -7, -3, -1, 203, 142, -1, 232, 157, -3, -1, 217, 126, -1, 231, 172, 255, -235, -143, -77, -45, -25, -15, -7, -3, -1, 202, 187, -1, 141, 216, -5, -3, -1, 14, 224, 13, 230, -5, -3, -1, 110, 156, 201, -1, 94, 186, -9, -5, -1, 229, -1, 171, 125, -1, 215, 228, -3, -1, 140, 200, -3, -1, 78, 46, 62, -15, -7, -3, -1, 109, 214, -1, 227, 155, -3, -1, 185, 170, -1, 226, 30, -7, -3, -1, 225, 93, -1, 213, 124, -3, -1, 199, 77, -1, 139, 184, -31, -15, -7, -3, -1, 212, 154, -1, 169, 108, -3, -1, 198, 61, -1, 211, 45, -7, -3, -1, 210, 29, -1, 123, 183, -3, -1, 209, 92, -1, 197, 138, -17, -7, -3, -1, 168, 153, -1, 76, 196, -3, -1, 107, 182, -3, -1, 208, 12, 60, -7, -3, -1, 195, 122, -1, 167, 44, -3, -1, 194, 91, -1, 181, 28, -57, -35, -19, -7, -3, -1, 137, 152, -1, 193, 75, -5, -3, -1, 192, 11, 59, -3, -1, 176, 10, 26, -5, -1, 180, -1, 106, 166, -3, -1, 121, 151, -3, -1, 160, 9, 144, -9, -3, -1, 179, 136, -3, -1, 43, 90, 178, -7, -3, -1, 165, 27, -1, 177, 105, -1, 150, 164, -17, -9, -5, -3, -1, 74, 120, 135, -1, 58, 163, -3, -1, 89, 149, -1, 42, 162, -7, -3, -1, 161, 104, -1, 134, 119, -3, -1, 73, 148, -1, 57, 147, -63, -31, -15, -7, -3, -1, 88, 133, -1, 41, 103, -3, -1, 118, 146, -1, 25, 145, -7, -3, -1, 72, 132, -1, 87, 117, -3, -1, 56, 131, -1, 102, 40, -17, -7, -3, -1, 130, 24, -1, 71, 116, -5, -1, 129, -1, 8, 128, -1, 86, 101, -7, -5, -1, 23, -1, 7, 112, 115, -3, -1, 55, 39, 114, -15, -7, -3, -1, 70, 100, -1, 85, 113, -3, -1, 54, 99, -1, 69, 84, -7, -3, -1, 38, 98, -1, 22, 97, -5, -3, -1, 6, 96, 53, -1, 83, 68, -51, -37, -23, -15, -9, -3, -1, 37, 82, -1, 21, -1, 5, 80, -1, 81, -1, 52, 67, -3, -1, 36, 66, -1, 51, 20, -9, -5, -1, 65, -1, 4, 64, -1, 35, 50, -1, 19, 49, -7, -5, -3, -1, 3, 48, 34, 18, -1, 33, -1, 2, 32, -3, -1, 17, 1, -1, 16, 0 };
fn huffTree(table: u32) ?[]const i16 {
    return switch (table) {
        1 => &huff1,
        2 => &huff2,
        3 => &huff3,
        5 => &huff5,
        6 => &huff6,
        7 => &huff7,
        8 => &huff8,
        9 => &huff9,
        10 => &huff10,
        11 => &huff11,
        12 => &huff12,
        13 => &huff13,
        15 => &huff15,
        16, 17, 18, 19, 20, 21, 22, 23 => &huff16,
        24, 25, 26, 27, 28, 29, 30, 31 => &huff24,
        else => null,
    };
}
const dwin_half = [_]i32{ 0, -1, -1, -1, -1, -1, -1, -2, -2, -2, -2, -3, -3, -4, -4, -5, -5, -6, -7, -7, -8, -9, -10, -11, -13, -14, -16, -17, -19, -21, -24, -26, -29, -31, -35, -38, -41, -45, -49, -53, -58, -63, -68, -73, -79, -85, -91, -97, -104, -111, -117, -125, -132, -139, -147, -154, -161, -169, -176, -183, -190, -196, -202, -208, 213, 218, 222, 225, 227, 228, 228, 227, 224, 221, 215, 208, 200, 189, 177, 163, 146, 127, 106, 83, 57, 29, -2, -36, -72, -111, -153, -197, -244, -294, -347, -401, -459, -519, -581, -645, -711, -779, -848, -919, -991, -1064, -1137, -1210, -1283, -1356, -1428, -1498, -1567, -1634, -1698, -1759, -1817, -1870, -1919, -1962, -2001, -2032, -2057, -2075, -2085, -2087, -2080, -2063, 2037, 2000, 1952, 1893, 1822, 1739, 1644, 1535, 1414, 1280, 1131, 970, 794, 605, 402, 185, -45, -288, -545, -814, -1095, -1388, -1692, -2006, -2330, -2663, -3004, -3351, -3705, -4063, -4425, -4788, -5153, -5517, -5879, -6237, -6589, -6935, -7271, -7597, -7910, -8209, -8491, -8755, -8998, -9219, -9416, -9585, -9727, -9838, -9916, -9959, -9966, -9935, -9863, -9750, -9592, -9389, -9139, -8840, -8492, -8092, -7640, -7134, 6574, 5959, 5288, 4561, 3776, 2935, 2037, 1082, 70, -998, -2122, -3300, -4533, -5818, -7154, -8540, -9975, -11455, -12980, -14548, -16155, -17799, -19478, -21189, -22929, -24694, -26482, -28289, -30112, -31947, -33791, -35640, -37489, -39336, -41176, -43006, -44821, -46617, -48390, -50137, -51853, -53534, -55178, -56778, -58333, -59838, -61289, -62684, -64019, -65290, -66494, -67629, -68692, -69679, -70590, -71420, -72169, -72835, -73415, -73908, -74313, -74630, -74856, -74992, 75038 };
const BitReader = struct {
    data: [*]const u8,
    len: usize,
    pos: usize,
    fn read(self: *BitReader, n: u32) u32 {
        var v: u32 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            v <<= 1;
            const byte_idx = self.pos / 8;
            if (byte_idx < self.len) {
                const bitpos: u3 = @intCast(7 - (self.pos % 8));
                v |= (self.data[byte_idx] >> bitpos) & 1;
            }
            self.pos += 1;
        }
        return v;
    }
    fn bit(self: *BitReader) u32 {
        return self.read(1);
    }
};
const Granule = struct {
    part2_3: u32 = 0,
    big_values: u32 = 0,
    global_gain: u32 = 0,
    scalefac_compress: u32 = 0,
    window_switching: bool = false,
    block_type: u32 = 0,
    mixed: bool = false,
    table_select: [3]u32 = .{ 0, 0, 0 },
    subblock_gain: [3]u32 = .{ 0, 0, 0 },
    region0: u32 = 0,
    region1: u32 = 0,
    preflag: bool = false,
    scalefac_scale: bool = false,
    count1table: u32 = 0,
    region1_start: usize = 36,
    sf_long: [22]u32 = @splat(0),
    sf_short: [13][3]u32 = @splat(@splat(0)),
};
const mp3_dec_magic: u32 = 0x4D503344;
var mp3_quarantine: [64]?*Mp3Dec = @splat(null);
var mp3_quarantine_next: usize = 0;
const Mp3Dec = struct {
    magic: u32 = 0,
    reservoir: [512]u8 = @splat(0),
    reservoir_len: usize = 0,
    overlap: [2][32][18]f32 = @splat(@splat(@splat(0))),
    synth_v: [2][1024]f32 = @splat(@splat(0)),
    prev_sf: [2][22]u32 = @splat(@splat(0)),
    imdct36: [36][18]f32 = undefined,
    imdct12: [12][6]f32 = undefined,
    win: [4][36]f32 = undefined,
    win_short: [12]f32 = undefined,
    synth_n: [64][32]f32 = undefined,
    dwin: [512]f32 = undefined,
    pow43: ?[*]f32 = null,
};
fn mp3InitTables(dec: *Mp3Dec) void {
    const pi = 3.141592653589793;
    var i: usize = 0;
    while (i < 36) : (i += 1) {
        var k: usize = 0;
        while (k < 18) : (k += 1) {
            dec.imdct36[i][k] = @floatCast(cos(pi / 72.0 * @as(f64, @floatFromInt(2 * i + 1 + 18)) * @as(f64, @floatFromInt(2 * k + 1))));
        }
        dec.win[0][i] = @floatCast(sin(pi / 36.0 * (@as(f64, @floatFromInt(i)) + 0.5)));
        if (i < 18) {
            dec.win[1][i] = dec.win[0][i];
        } else if (i < 24) {
            dec.win[1][i] = 1;
        } else if (i < 30) {
            dec.win[1][i] = @floatCast(sin(pi / 12.0 * (@as(f64, @floatFromInt(i - 18)) + 0.5)));
        } else {
            dec.win[1][i] = 0;
        }
        dec.win[2][i] = dec.win[0][i];
        if (i < 6) {
            dec.win[3][i] = 0;
        } else if (i < 12) {
            dec.win[3][i] = @floatCast(sin(pi / 12.0 * (@as(f64, @floatFromInt(i - 6)) + 0.5)));
        } else if (i < 18) {
            dec.win[3][i] = 1;
        } else {
            dec.win[3][i] = dec.win[0][i];
        }
    }
    i = 0;
    while (i < 12) : (i += 1) {
        var k: usize = 0;
        while (k < 6) : (k += 1) {
            dec.imdct12[i][k] = @floatCast(cos(pi / 24.0 * @as(f64, @floatFromInt(2 * i + 1 + 6)) * @as(f64, @floatFromInt(2 * k + 1))));
        }
        dec.win_short[i] = @floatCast(sin(pi / 12.0 * (@as(f64, @floatFromInt(i)) + 0.5)));
    }
    i = 0;
    while (i < 64) : (i += 1) {
        var k: usize = 0;
        while (k < 32) : (k += 1) {
            dec.synth_n[i][k] = @floatCast(cos(@as(f64, @floatFromInt(16 + i)) * @as(f64, @floatFromInt(2 * k + 1)) * pi / 64.0));
        }
    }
    i = 0;
    while (i < 512) : (i += 1) {
        var v: i32 = 0;
        if (i <= 256) {
            v = dwin_half[i];
        } else {
            const j = 512 - i;
            v = dwin_half[j];
            if (j % 64 != 0) v = -v;
        }
        dec.dwin[i] = @as(f32, @floatFromInt(v)) / 65536.0;
    }
    const tab = allocF32(8207);
    if (tab) |t| {
        var n: usize = 0;
        while (n < 8207) : (n += 1) t[n] = @floatCast(pow(@as(f64, @floatFromInt(n)), 4.0 / 3.0));
        dec.pow43 = t;
    }
}
export fn if_mp3_new() callconv(.c) ?*Mp3Dec {
    const p = abi.allocZero(@sizeOf(Mp3Dec)) orelse return null;
    const dec: *Mp3Dec = @ptrCast(@alignCast(p));
    dec.magic = mp3_dec_magic;
    dec.reservoir_len = 0;
    dec.pow43 = null;
    var ch: usize = 0;
    while (ch < 2) : (ch += 1) {
        var sb: usize = 0;
        while (sb < 32) : (sb += 1) {
            var t: usize = 0;
            while (t < 18) : (t += 1) dec.overlap[ch][sb][t] = 0;
        }
        var v: usize = 0;
        while (v < 1024) : (v += 1) dec.synth_v[ch][v] = 0;
        var s: usize = 0;
        while (s < 22) : (s += 1) dec.prev_sf[ch][s] = 0;
    }
    mp3InitTables(dec);
    return dec;
}
export fn if_mp3_free(dec: ?*Mp3Dec) callconv(.c) void {
    const d = dec orelse return;
    if (d.magic != mp3_dec_magic) return;
    d.magic = 0;
    if (d.pow43) |t| c.free(@ptrCast(t));
    d.pow43 = null;
    d.reservoir_len = 0;
    if (mp3_quarantine[mp3_quarantine_next]) |old| c.free(@ptrCast(old));
    mp3_quarantine[mp3_quarantine_next] = d;
    mp3_quarantine_next = (mp3_quarantine_next + 1) % mp3_quarantine.len;
}
export fn if_mp3_reset(dec: ?*Mp3Dec) callconv(.c) void {
    const d = dec orelse return;
    if (d.magic != mp3_dec_magic) return;
    d.reservoir_len = 0;
    var ch: usize = 0;
    while (ch < 2) : (ch += 1) {
        var sb: usize = 0;
        while (sb < 32) : (sb += 1) {
            var t: usize = 0;
            while (t < 18) : (t += 1) d.overlap[ch][sb][t] = 0;
        }
        var v: usize = 0;
        while (v < 1024) : (v += 1) d.synth_v[ch][v] = 0;
    }
}
const bitrate_mpeg1_l3 = [16]c_int{ 0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0 };
const bitrate_lsf_l3 = [16]c_int{ 0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0 };
export fn if_mp3_parse_header(data: ?[*]const u8, len: usize, info: ?*Mp3Info) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    if (len < 4) return abi.ERR_PARSE;
    if (d[0] != 0xff or (d[1] & 0xe0) != 0xe0) return abi.ERR_PARSE;
    const version_bits: u32 = (d[1] >> 3) & 3;
    const layer_bits: u32 = (d[1] >> 1) & 3;
    if (version_bits == 1 or layer_bits == 0) return abi.ERR_PARSE;
    const protection: u32 = d[1] & 1;
    const br_idx: usize = d[2] >> 4;
    const sr_idx: usize = (d[2] >> 2) & 3;
    if (br_idx == 0 or br_idx == 15 or sr_idx == 3) return abi.ERR_PARSE;
    const padding: u32 = (d[2] >> 1) & 1;
    const mode: u32 = d[3] >> 6;
    const mode_ext: u32 = (d[3] >> 4) & 3;
    const layer: c_int = @intCast(4 - layer_bits);
    const version: c_int = if (version_bits == 3) 1 else if (version_bits == 2) 2 else 25;
    var sr: c_int = 0;
    const base_sr = [3]c_int{ 44100, 48000, 32000 };
    sr = base_sr[sr_idx];
    if (version == 2) sr = @divTrunc(sr, 2);
    if (version == 25) sr = @divTrunc(sr, 4);
    var br: c_int = 0;
    if (layer == 3) {
        br = if (version == 1) bitrate_mpeg1_l3[br_idx] else bitrate_lsf_l3[br_idx];
    } else if (layer == 2) {
        const t1 = [16]c_int{ 0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384, 0 };
        const t2 = [16]c_int{ 0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0 };
        br = if (version == 1) t1[br_idx] else t2[br_idx];
    } else {
        const t1 = [16]c_int{ 0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448, 0 };
        const t2 = [16]c_int{ 0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256, 0 };
        br = if (version == 1) t1[br_idx] else t2[br_idx];
    }
    if (br == 0) return abi.ERR_PARSE;
    var frame_bytes: c_int = 0;
    var samples: c_int = 0;
    if (layer == 1) {
        frame_bytes = @divTrunc(12 * br * 1000, sr) + @as(c_int, @intCast(padding)) * 4;
        samples = 384;
    } else if (layer == 2) {
        frame_bytes = @divTrunc(144 * br * 1000, sr) + @as(c_int, @intCast(padding));
        samples = 1152;
    } else {
        if (version == 1) {
            frame_bytes = @divTrunc(144 * br * 1000, sr) + @as(c_int, @intCast(padding));
            samples = 1152;
        } else {
            frame_bytes = @divTrunc(72 * br * 1000, sr) + @as(c_int, @intCast(padding));
            samples = 576;
        }
    }
    inf.sample_rate = sr;
    inf.channels = if (mode == 3) 1 else 2;
    inf.bitrate_kbps = br;
    inf.frame_bytes = frame_bytes;
    inf.samples_per_frame = samples;
    inf.mpeg_version = version;
    inf.layer = layer;
    inf.mode = @intCast(mode);
    inf.mode_extension = @intCast(mode_ext);
    inf.padding = padding != 0;
    inf.crc_present = protection == 0;
    return abi.OK;
}
fn sfbStart(sr_idx: usize, short: bool, band: usize) usize {
    var sum: usize = 0;
    var b: usize = 0;
    const count: usize = if (short) 13 else 22;
    while (b < band and b < count) : (b += 1) {
        sum += if (short) sfb_short_width[sr_idx][b] else sfb_long_width[sr_idx][b];
    }
    return sum;
}
fn huffDecodePair(br: *BitReader, table: u32, out_x: *i32, out_y: *i32) bool {
    out_x.* = 0;
    out_y.* = 0;
    if (table == 0) return true;
    const tree = huffTree(table) orelse return false;
    var idx: usize = 0;
    var guard: usize = 0;
    while (guard < 64) : (guard += 1) {
        if (idx >= tree.len) return false;
        const v = tree[idx];
        idx += 1;
        if (v < 0) {
            if (br.bit() == 1) idx += @intCast(-v);
        } else {
            var x: i32 = @divTrunc(v, 16);
            var y: i32 = @mod(v, 16);
            const lin = linbits_tab[table];
            if (x == 15 and lin > 0) x += @intCast(br.read(lin));
            if (x != 0 and br.bit() == 1) x = -x;
            if (y == 15 and lin > 0) y += @intCast(br.read(lin));
            if (y != 0 and br.bit() == 1) y = -y;
            out_x.* = x;
            out_y.* = y;
            return true;
        }
    }
    return false;
}
const quad_a_code = [16]u32{ 1, 5, 4, 5, 6, 5, 4, 4, 7, 3, 6, 0, 7, 2, 3, 1 };
const quad_a_len = [16]u32{ 1, 4, 4, 5, 4, 6, 5, 6, 4, 5, 5, 6, 5, 6, 6, 6 };
fn huffDecodeQuad(br: *BitReader, table: u32, out: *[4]i32) void {
    var val: u32 = 0;
    if (table == 1) {
        val = (~br.read(4)) & 15;
    } else {
        var code: u32 = 0;
        var len_read: u32 = 0;
        var found = false;
        while (len_read < 6 and !found) {
            code = (code << 1) | br.bit();
            len_read += 1;
            var i: usize = 0;
            while (i < 16) : (i += 1) {
                if (quad_a_len[i] == len_read and quad_a_code[i] == code) {
                    val = @intCast(i);
                    found = true;
                    break;
                }
            }
        }
        if (!found) val = 0;
    }
    var k: usize = 0;
    while (k < 4) : (k += 1) {
        const shift: u5 = @intCast(3 - k);
        const bitv: u32 = (val >> shift) & 1;
        if (bitv == 0) {
            out[k] = 0;
        } else {
            out[k] = if (br.bit() == 1) -1 else 1;
        }
    }
}
fn readScalefactorsLsf(br: *BitReader, gr: *Granule, intensity_right: bool) void {
    var b: usize = 0;
    while (b < 22) : (b += 1) gr.sf_long[b] = 0;
    b = 0;
    while (b < 13) : (b += 1) {
        gr.sf_short[b][0] = 0;
        gr.sf_short[b][1] = 0;
        gr.sf_short[b][2] = 0;
    }
    const block_index: usize = if (gr.window_switching and gr.block_type == 2) (if (gr.mixed) 2 else 1) else 0;
    var slen = [4]u32{ 0, 0, 0, 0 };
    var nsfb = [4]usize{ 0, 0, 0, 0 };
    if (intensity_right) {
        const scv = gr.scalefac_compress >> 1;
        if (scv <= 179) {
            slen = .{ scv / 36, (scv % 36) / 6, (scv % 36) % 6, 0 };
            nsfb = ([3][4]usize{ .{ 7, 7, 7, 0 }, .{ 12, 12, 12, 0 }, .{ 6, 15, 12, 0 } })[block_index];
        } else if (scv <= 243) {
            slen = .{ ((scv - 180) % 64) >> 4, ((scv - 180) % 16) >> 2, (scv - 180) % 4, 0 };
            nsfb = ([3][4]usize{ .{ 6, 6, 6, 3 }, .{ 12, 9, 9, 6 }, .{ 6, 12, 9, 6 } })[block_index];
        } else {
            slen = .{ (scv - 244) / 3, (scv - 244) % 3, 0, 0 };
            nsfb = ([3][4]usize{ .{ 8, 8, 5, 0 }, .{ 15, 12, 9, 0 }, .{ 6, 18, 9, 0 } })[block_index];
        }
    } else {
        const scv = gr.scalefac_compress;
        gr.preflag = scv >= 500;
        if (scv <= 399) {
            slen = .{ (scv >> 4) / 5, (scv >> 4) % 5, (scv % 16) >> 2, scv % 4 };
            nsfb = ([3][4]usize{ .{ 6, 5, 5, 5 }, .{ 9, 9, 9, 9 }, .{ 6, 9, 9, 9 } })[block_index];
        } else if (scv <= 499) {
            slen = .{ ((scv - 400) >> 2) / 5, ((scv - 400) >> 2) % 5, (scv - 400) % 4, 0 };
            nsfb = ([3][4]usize{ .{ 6, 5, 7, 3 }, .{ 9, 9, 12, 6 }, .{ 6, 9, 12, 6 } })[block_index];
        } else {
            slen = .{ (scv - 500) / 3, (scv - 500) % 3, 0, 0 };
            nsfb = ([3][4]usize{ .{ 11, 10, 0, 0 }, .{ 18, 18, 0, 0 }, .{ 15, 18, 0, 0 } })[block_index];
        }
    }
    var idx: usize = 0;
    var part: usize = 0;
    while (part < 4) : (part += 1) {
        var k: usize = 0;
        while (k < nsfb[part]) : (k += 1) {
            const v = br.read(slen[part]);
            if (block_index == 0) {
                if (idx < 21) gr.sf_long[idx] = v;
            } else if (block_index == 1) {
                if (idx < 36) gr.sf_short[idx / 3][idx % 3] = v;
            } else {
                if (idx < 6) {
                    gr.sf_long[idx] = v;
                } else {
                    const j = idx - 6;
                    if (j < 27) gr.sf_short[3 + j / 3][j % 3] = v;
                }
            }
            idx += 1;
        }
    }
}
fn readScalefactors(br: *BitReader, gr: *Granule, dec: *Mp3Dec, ch: usize, granule_idx: usize, scfsi: [4]bool) void {
    const slen1 = slen1_tab[gr.scalefac_compress & 15];
    const slen2 = slen2_tab[gr.scalefac_compress & 15];
    var b: usize = 0;
    while (b < 22) : (b += 1) gr.sf_long[b] = 0;
    b = 0;
    while (b < 13) : (b += 1) {
        gr.sf_short[b][0] = 0;
        gr.sf_short[b][1] = 0;
        gr.sf_short[b][2] = 0;
    }
    if (gr.window_switching and gr.block_type == 2) {
        if (gr.mixed) {
            b = 0;
            while (b < 8) : (b += 1) gr.sf_long[b] = br.read(slen1);
            b = 3;
            while (b < 12) : (b += 1) {
                const slen = if (b < 6) slen1 else slen2;
                var w: usize = 0;
                while (w < 3) : (w += 1) gr.sf_short[b][w] = br.read(slen);
            }
        } else {
            b = 0;
            while (b < 12) : (b += 1) {
                const slen = if (b < 6) slen1 else slen2;
                var w: usize = 0;
                while (w < 3) : (w += 1) gr.sf_short[b][w] = br.read(slen);
            }
        }
    } else {
        b = 0;
        while (b < 21) : (b += 1) {
            var use_prev = false;
            if (granule_idx == 1) {
                if (b < 6 and scfsi[0]) use_prev = true;
                if (b >= 6 and b < 11 and scfsi[1]) use_prev = true;
                if (b >= 11 and b < 16 and scfsi[2]) use_prev = true;
                if (b >= 16 and scfsi[3]) use_prev = true;
            }
            if (use_prev) {
                gr.sf_long[b] = dec.prev_sf[ch][b];
            } else {
                gr.sf_long[b] = br.read(if (b < 11) slen1 else slen2);
            }
        }
    }
    if (granule_idx == 0) {
        b = 0;
        while (b < 22) : (b += 1) dec.prev_sf[ch][b] = gr.sf_long[b];
    }
}
fn decodeHuffman(br: *BitReader, gr: *Granule, sr_idx: usize, limit: usize, is_val: *[576]i32) void {
    var i: usize = 0;
    while (i < 576) : (i += 1) is_val[i] = 0;
    var region1: usize = gr.region1_start;
    var region2: usize = 576;
    if (!gr.window_switching) {
        region1 = sfbStart(sr_idx, false, gr.region0 + 1);
        var band2 = gr.region0 + gr.region1 + 2;
        if (band2 > 22) band2 = 22;
        region2 = sfbStart(sr_idx, false, band2);
    }
    var idx: usize = 0;
    var pair: u32 = 0;
    while (pair < gr.big_values and idx + 1 < 576) : (pair += 1) {
        if (br.pos >= limit) break;
        const table = if (idx < region1) gr.table_select[0] else if (idx < region2) gr.table_select[1] else gr.table_select[2];
        var x: i32 = 0;
        var y: i32 = 0;
        if (!huffDecodePair(br, table, &x, &y)) break;
        is_val[idx] = x;
        is_val[idx + 1] = y;
        idx += 2;
    }
    idx = @as(usize, gr.big_values) * 2;
    if (idx > 576) idx = 576;
    while (br.pos < limit and idx + 3 < 576) {
        var quad: [4]i32 = .{ 0, 0, 0, 0 };
        huffDecodeQuad(br, gr.count1table, &quad);
        is_val[idx] = quad[0];
        is_val[idx + 1] = quad[1];
        is_val[idx + 2] = quad[2];
        is_val[idx + 3] = quad[3];
        idx += 4;
    }
}
const LineMap = struct { band: [576]i32, win: [576]i32, is_short: [576]bool };
fn buildLineMap(gr: *Granule, sr_idx: usize, map: *LineMap) void {
    var i: usize = 0;
    while (i < 576) : (i += 1) {
        map.band[i] = 0;
        map.win[i] = 0;
        map.is_short[i] = false;
    }
    if (gr.window_switching and gr.block_type == 2 and !gr.mixed) {
        var band: usize = 0;
        var idx: usize = 0;
        while (band < 13) : (band += 1) {
            const width = sfb_short_width[sr_idx][band];
            var w: usize = 0;
            while (w < 3) : (w += 1) {
                var k: usize = 0;
                while (k < width and idx < 576) : (k += 1) {
                    map.band[idx] = @intCast(band);
                    map.win[idx] = @intCast(w);
                    map.is_short[idx] = true;
                    idx += 1;
                }
            }
        }
    } else if (gr.window_switching and gr.block_type == 2 and gr.mixed) {
        var band: usize = 0;
        var idx: usize = 0;
        const long_count: usize = if (sr_idx < 3) 8 else if (sr_idx < 8) 6 else 3;
        while (band < long_count) : (band += 1) {
            const width = sfb_long_width[sr_idx][band];
            var k: usize = 0;
            while (k < width and idx < 576) : (k += 1) {
                map.band[idx] = @intCast(band);
                idx += 1;
            }
        }
        band = if (sr_idx == 8) 4 else 3;
        while (band < 13) : (band += 1) {
            const width = sfb_short_width[sr_idx][band];
            var w: usize = 0;
            while (w < 3) : (w += 1) {
                var k: usize = 0;
                while (k < width and idx < 576) : (k += 1) {
                    map.band[idx] = @intCast(band);
                    map.win[idx] = @intCast(w);
                    map.is_short[idx] = true;
                    idx += 1;
                }
            }
        }
    } else {
        var band: usize = 0;
        var idx: usize = 0;
        while (band < 22) : (band += 1) {
            const width = sfb_long_width[sr_idx][band];
            var k: usize = 0;
            while (k < width and idx < 576) : (k += 1) {
                map.band[idx] = @intCast(band);
                idx += 1;
            }
        }
    }
}
fn requant(dec: *Mp3Dec, gr: *Granule, map: *LineMap, is_val: *[576]i32, xr: *[576]f32) void {
    const mult: f64 = if (gr.scalefac_scale) 1.0 else 0.5;
    var i: usize = 0;
    while (i < 576) : (i += 1) {
        const v = is_val[i];
        if (v == 0) {
            xr[i] = 0;
            continue;
        }
        const band: usize = @intCast(map.band[i]);
        var sf: f64 = 0;
        var gain_adj: f64 = 0;
        if (map.is_short[i]) {
            sf = @floatFromInt(gr.sf_short[band][@intCast(map.win[i])]);
            gain_adj = -2.0 * @as(f64, @floatFromInt(gr.subblock_gain[@intCast(map.win[i])]));
        } else {
            sf = @floatFromInt(gr.sf_long[band]);
            if (gr.preflag) sf += @floatFromInt(pretab[band]);
        }
        const expv = (@as(f64, @floatFromInt(gr.global_gain)) - 210.0) / 4.0 + gain_adj - mult * sf;
        const av: usize = @intCast(if (v < 0) -v else v);
        var mag: f64 = 0;
        if (dec.pow43) |t| {
            if (av < 8207) mag = t[av] else mag = pow(@as(f64, @floatFromInt(av)), 4.0 / 3.0);
        } else {
            mag = pow(@as(f64, @floatFromInt(av)), 4.0 / 3.0);
        }
        var r = mag * pow(2.0, expv);
        if (v < 0) r = -r;
        xr[i] = @floatCast(r);
    }
}
fn stereoProcess(gr0: *Granule, gr1: *Granule, map: *LineMap, is_r: *[576]i32, xr_l: *[576]f32, xr_r: *[576]f32, ms: bool, intensity: bool, lsf: bool) void {
    _ = gr0;
    if (!ms and !intensity) return;
    var bound_long: i32 = -1;
    var bound_short: [3]i32 = .{ -1, -1, -1 };
    if (intensity) {
        var i: usize = 0;
        while (i < 576) : (i += 1) {
            if (is_r[i] != 0) {
                if (map.is_short[i]) {
                    const w: usize = @intCast(map.win[i]);
                    if (map.band[i] > bound_short[w]) bound_short[w] = map.band[i];
                } else {
                    if (map.band[i] > bound_long) bound_long = map.band[i];
                }
            }
        }
    }
    const pi = 3.141592653589793;
    var i: usize = 0;
    while (i < 576) : (i += 1) {
        var use_intensity = false;
        var pos: u32 = 7;
        if (intensity) {
            if (map.is_short[i]) {
                const w: usize = @intCast(map.win[i]);
                if (map.band[i] > bound_short[w]) {
                    use_intensity = true;
                    var band: usize = @intCast(map.band[i]);
                    if (band > 11) band = 11;
                    pos = gr1.sf_short[band][w];
                }
            } else {
                if (map.band[i] > bound_long) {
                    use_intensity = true;
                    var band: usize = @intCast(map.band[i]);
                    if (band > 20) band = 20;
                    pos = gr1.sf_long[band];
                }
            }
        }
        if (use_intensity and ((lsf and pos < 31) or (!lsf and pos < 7))) {
            const l = @as(f64, xr_l[i]);
            if (lsf) {
                const i0v: f64 = if ((gr1.scalefac_compress & 1) != 0) 0.7071067811865476 else 0.8408964152537145;
                var kl: f64 = 1.0;
                var kr: f64 = 1.0;
                if (pos != 0 and (pos & 1) != 0) {
                    kl = pow(i0v, @floatFromInt((pos + 1) / 2));
                } else if (pos != 0) {
                    kr = pow(i0v, @floatFromInt(pos / 2));
                }
                xr_l[i] = @floatCast(l * kl);
                xr_r[i] = @floatCast(l * kr);
            } else {
                const ratio = if (pos == 6) 1e30 else tan(@as(f64, @floatFromInt(pos)) * pi / 12.0);
                xr_l[i] = @floatCast(l * ratio / (1.0 + ratio));
                xr_r[i] = @floatCast(l / (1.0 + ratio));
            }
        } else if (ms) {
            const m = @as(f64, xr_l[i]);
            const s = @as(f64, xr_r[i]);
            xr_l[i] = @floatCast((m + s) * 0.7071067811865476);
            xr_r[i] = @floatCast((m - s) * 0.7071067811865476);
        }
    }
}
fn reorder(gr: *Granule, sr_idx: usize, xr: *[576]f32) void {
    if (!(gr.window_switching and gr.block_type == 2)) return;
    var tmp: [576]f32 = undefined;
    var i: usize = 0;
    while (i < 576) : (i += 1) tmp[i] = xr[i];
    var band: usize = if (gr.mixed) (if (sr_idx == 8) @as(usize, 4) else 3) else 0;
    var src_idx: usize = if (gr.mixed) 36 else 0;
    while (band < 13) : (band += 1) {
        const width = sfb_short_width[sr_idx][band];
        const start = sfbStart(sr_idx, true, band);
        var w: usize = 0;
        while (w < 3) : (w += 1) {
            var k: usize = 0;
            while (k < width) : (k += 1) {
                const dst = 3 * (start + k) + w;
                if (src_idx < 576 and dst < 576) xr[dst] = tmp[src_idx];
                src_idx += 1;
            }
        }
    }
}
fn antialias(gr: *Granule, xr: *[576]f32) void {
    if (gr.window_switching and gr.block_type == 2 and !gr.mixed) return;
    const sb_max: usize = if (gr.window_switching and gr.mixed) 2 else 32;
    var sb: usize = 1;
    while (sb < sb_max) : (sb += 1) {
        var i: usize = 0;
        while (i < 8) : (i += 1) {
            const cval = antialias_c[i];
            const denom = sqrt(1.0 + cval * cval);
            const cs = 1.0 / denom;
            const ca = cval / denom;
            const lo = sb * 18 - 1 - i;
            const hi = sb * 18 + i;
            const u = @as(f64, xr[lo]);
            const d = @as(f64, xr[hi]);
            xr[lo] = @floatCast(u * cs - d * ca);
            xr[hi] = @floatCast(d * cs + u * ca);
        }
    }
}
fn imdctSynth(dec: *Mp3Dec, gr: *Granule, ch: usize, xr: *[576]f32, out: [*]f32, out_stride: usize) void {
    var sub_out: [32][18]f32 = undefined;
    var sb: usize = 0;
    while (sb < 32) : (sb += 1) {
        var z: [36]f32 = @splat(0);
        const is_short = gr.window_switching and gr.block_type == 2 and !(gr.mixed and sb < 2);
        if (is_short) {
            var w: usize = 0;
            while (w < 3) : (w += 1) {
                var i: usize = 0;
                while (i < 12) : (i += 1) {
                    var acc: f32 = 0;
                    var k: usize = 0;
                    while (k < 6) : (k += 1) {
                        acc += xr[sb * 18 + 3 * k + w] * dec.imdct12[i][k];
                    }
                    z[6 + 6 * w + i] += acc * dec.win_short[i];
                }
            }
        } else {
            const bt: usize = if (gr.window_switching and gr.mixed and sb < 2) 0 else gr.block_type;
            var i: usize = 0;
            while (i < 36) : (i += 1) {
                var acc: f32 = 0;
                var k: usize = 0;
                while (k < 18) : (k += 1) {
                    acc += xr[sb * 18 + k] * dec.imdct36[i][k];
                }
                z[i] = acc * dec.win[bt][i];
            }
        }
        var t: usize = 0;
        while (t < 18) : (t += 1) {
            const v = z[t] + dec.overlap[ch][sb][t];
            dec.overlap[ch][sb][t] = z[t + 18];
            sub_out[sb][t] = v;
        }
    }
    mp3Polyphase(dec, ch, &sub_out, 18, out, out_stride);
}
fn mp3Polyphase(dec: *Mp3Dec, ch: usize, sub_out: *[32][18]f32, slots: usize, out: [*]f32, out_stride: usize) void {
    var t: usize = 0;
    while (t < slots) : (t += 1) {
        var vbuf = &dec.synth_v[ch];
        var i: usize = 1024;
        while (i > 64) {
            i -= 1;
            vbuf[i] = vbuf[i - 64];
        }
        i = 0;
        while (i < 64) : (i += 1) {
            var acc: f32 = 0;
            var k: usize = 0;
            while (k < 32) : (k += 1) {
                var sv = sub_out[k][t];
                if ((k & 1) == 1 and (t & 1) == 1) sv = -sv;
                acc += dec.synth_n[i][k] * sv;
            }
            vbuf[i] = acc;
        }
        var wbuf: [512]f32 = undefined;
        var blk: usize = 0;
        while (blk < 8) : (blk += 1) {
            var j: usize = 0;
            while (j < 32) : (j += 1) {
                wbuf[64 * blk + j] = vbuf[128 * blk + j] * dec.dwin[64 * blk + j];
                wbuf[64 * blk + 32 + j] = vbuf[128 * blk + 96 + j] * dec.dwin[64 * blk + 32 + j];
            }
        }
        var j: usize = 0;
        while (j < 32) : (j += 1) {
            var acc: f32 = 0;
            var m: usize = 0;
            while (m < 16) : (m += 1) acc += wbuf[j + 32 * m];
            out[(t * 32 + j) * out_stride] = acc;
        }
    }
}

fn mp3SfMult(idx: u32) f32 {
    return @floatCast(2.0 * pow(2.0, -@as(f64, @floatFromInt(idx)) / 3.0));
}
fn mp3L2Alloc(table: usize, sb: usize, alloc: u32) struct { width: u32, levels: u32 } {
    const a = [15]u32{ 3, 7, 15, 31, 63, 127, 255, 511, 1023, 2047, 4095, 8191, 16383, 32767, 65535 };
    const b = [15]u32{ 3, 5, 7, 9, 15, 31, 63, 127, 255, 511, 1023, 2047, 4095, 8191, 65535 };
    const cv = [7]u32{ 3, 5, 7, 9, 15, 31, 65535 };
    const d = [3]u32{ 3, 5, 65535 };
    const e = [15]u32{ 3, 5, 9, 15, 31, 63, 127, 255, 511, 1023, 2047, 4095, 8191, 16383, 32767 };
    const f = [7]u32{ 3, 5, 9, 15, 31, 63, 127 };
    const g = [15]u32{ 3, 5, 7, 9, 15, 31, 63, 127, 255, 511, 1023, 2047, 4095, 8191, 16383 };
    const h = [3]u32{ 3, 5, 9 };
    if (alloc == 0) return .{ .width = 0, .levels = 0 };
    const i = alloc - 1;
    if (table <= 1) {
        if (sb < 3) return .{ .width = 4, .levels = a[i] };
        if (sb < 11) return .{ .width = 4, .levels = b[i] };
        if (sb < 23) return .{ .width = 3, .levels = cv[i] };
        return .{ .width = 2, .levels = d[i] };
    }
    if (table <= 3) {
        if (sb < 2) return .{ .width = 4, .levels = e[i] };
        return .{ .width = 3, .levels = f[i] };
    }
    if (sb < 4) return .{ .width = 4, .levels = g[i] };
    if (sb < 11) return .{ .width = 3, .levels = f[i] };
    return .{ .width = 2, .levels = h[i] };
}
fn mp3L2Width(table: usize, sb: usize) u32 {
    if (table <= 1) {
        if (sb < 11) return 4;
        if (sb < 23) return 3;
        return 2;
    }
    if (table <= 3) {
        if (sb < 2) return 4;
        return 3;
    }
    if (sb < 4) return 4;
    if (sb < 11) return 3;
    return 2;
}
fn mp3DecodeLayer12(dec: *Mp3Dec, d: [*]const u8, info: *Mp3Info, o: *Pcm, consumed: ?*c_int) c_int {
    const channels: usize = @intCast(info.channels);
    const header_len: usize = 4 + @as(usize, if (info.crc_present) 2 else 0);
    if (header_len > @as(usize, @intCast(info.frame_bytes))) return abi.ERR_PARSE;
    var br = BitReader{ .data = d + header_len, .len = @as(usize, @intCast(info.frame_bytes)) - header_len, .pos = 0 };
    var bound: usize = 32;
    if (info.mode == 1) bound = (@as(usize, @intCast(info.mode_extension)) + 1) * 4;
    var sub: [2][32][36]f32 = @splat(@splat(@splat(0)));
    if (info.layer == 1) {
        var alloc: [2][32]u32 = @splat(@splat(0));
        var sb: usize = 0;
        while (sb < 32) : (sb += 1) {
            if (sb < bound) {
                var ch: usize = 0;
                while (ch < channels) : (ch += 1) alloc[ch][sb] = br.read(4);
            } else {
                const v = br.read(4);
                alloc[0][sb] = v;
                if (channels > 1) alloc[1][sb] = v;
            }
        }
        var sf: [2][32]u32 = @splat(@splat(0));
        sb = 0;
        while (sb < 32) : (sb += 1) {
            var ch: usize = 0;
            while (ch < channels) : (ch += 1) {
                if (alloc[ch][sb] != 0) sf[ch][sb] = br.read(6);
            }
        }
        var t: usize = 0;
        while (t < 12) : (t += 1) {
            sb = 0;
            while (sb < 32) : (sb += 1) {
                if (alloc[0][sb] == 0 and (channels == 1 or alloc[1][sb] == 0)) continue;
                if (sb < bound) {
                    var ch: usize = 0;
                    while (ch < channels) : (ch += 1) {
                        const al = alloc[ch][sb];
                        if (al == 0 or al >= 15) continue;
                        const levels: f32 = @floatFromInt((@as(u32, 1) << @intCast(al + 1)) - 1);
                        const v: f32 = @floatFromInt(br.read(al + 1));
                        sub[ch][sb][t] = (2.0 * v + 1.0 - levels) / levels * mp3SfMult(sf[ch][sb]);
                    }
                } else {
                    const al = alloc[0][sb];
                    if (al == 0 or al >= 15) continue;
                    const levels: f32 = @floatFromInt((@as(u32, 1) << @intCast(al + 1)) - 1);
                    const v: f32 = @floatFromInt(br.read(al + 1));
                    const s = (2.0 * v + 1.0 - levels) / levels;
                    sub[0][sb][t] = s * mp3SfMult(sf[0][sb]);
                    if (channels > 1) sub[1][sb][t] = s * mp3SfMult(sf[1][sb]);
                }
            }
        }
    } else {
        const br_ch = if (channels == 2) @divTrunc(info.bitrate_kbps, 2) else info.bitrate_kbps;
        var table: usize = 3;
        var sblimit: usize = 12;
        if (info.mpeg_version != 1) {
            table = 4;
            sblimit = 30;
        } else if (info.sample_rate == 48000 and br_ch >= 56) {
            table = 0;
            sblimit = 27;
        } else if (info.sample_rate != 48000 and br_ch >= 96) {
            table = 1;
            sblimit = 30;
        } else if (info.sample_rate != 32000 and br_ch <= 48) {
            table = 2;
            sblimit = 8;
        }
        if (bound > sblimit) bound = sblimit;
        var alloc: [2][32]u32 = @splat(@splat(0));
        var sb: usize = 0;
        while (sb < sblimit) : (sb += 1) {
            const width = mp3L2Width(table, sb);
            if (sb < bound) {
                var ch: usize = 0;
                while (ch < channels) : (ch += 1) alloc[ch][sb] = br.read(width);
            } else {
                const v = br.read(width);
                alloc[0][sb] = v;
                if (channels > 1) alloc[1][sb] = v;
            }
        }
        var scfsi: [2][32]u32 = @splat(@splat(0));
        sb = 0;
        while (sb < sblimit) : (sb += 1) {
            var ch: usize = 0;
            while (ch < channels) : (ch += 1) {
                if (alloc[ch][sb] != 0) scfsi[ch][sb] = br.read(2);
            }
        }
        var sf: [2][32][3]u32 = @splat(@splat(@splat(0)));
        sb = 0;
        while (sb < sblimit) : (sb += 1) {
            var ch: usize = 0;
            while (ch < channels) : (ch += 1) {
                if (alloc[ch][sb] == 0) continue;
                switch (scfsi[ch][sb]) {
                    0 => {
                        sf[ch][sb][0] = br.read(6);
                        sf[ch][sb][1] = br.read(6);
                        sf[ch][sb][2] = br.read(6);
                    },
                    1 => {
                        sf[ch][sb][0] = br.read(6);
                        sf[ch][sb][1] = sf[ch][sb][0];
                        sf[ch][sb][2] = br.read(6);
                    },
                    2 => {
                        sf[ch][sb][0] = br.read(6);
                        sf[ch][sb][1] = sf[ch][sb][0];
                        sf[ch][sb][2] = sf[ch][sb][0];
                    },
                    else => {
                        sf[ch][sb][0] = br.read(6);
                        sf[ch][sb][1] = br.read(6);
                        sf[ch][sb][2] = sf[ch][sb][1];
                    },
                }
            }
        }
        var gr: usize = 0;
        while (gr < 12) : (gr += 1) {
            sb = 0;
            while (sb < sblimit) : (sb += 1) {
                const part = gr / 4;
                if (sb < bound) {
                    var ch: usize = 0;
                    while (ch < channels) : (ch += 1) {
                        const levels = mp3L2Alloc(table, sb, alloc[ch][sb]).levels;
                        if (levels == 0) continue;
                        var vals: [3]u32 = .{ 0, 0, 0 };
                        if (levels == 3 or levels == 5 or levels == 9) {
                            const bits: u32 = if (levels == 3) 5 else if (levels == 5) 7 else 10;
                            var code = br.read(bits);
                            vals[0] = code % levels;
                            code /= levels;
                            vals[1] = code % levels;
                            vals[2] = code / levels;
                        } else {
                            var bits: u32 = 0;
                            var lv = levels + 1;
                            while (lv > 1) : (lv >>= 1) bits += 1;
                            vals[0] = br.read(bits);
                            vals[1] = br.read(bits);
                            vals[2] = br.read(bits);
                        }
                        const lf: f32 = @floatFromInt(levels);
                        var k: usize = 0;
                        while (k < 3) : (k += 1) {
                            const v: f32 = @floatFromInt(@min(vals[k], levels - 1));
                            sub[ch][sb][gr * 3 + k] = (2.0 * v + 1.0 - lf) / lf * mp3SfMult(sf[ch][sb][part]);
                        }
                    }
                } else {
                    const levels = mp3L2Alloc(table, sb, alloc[0][sb]).levels;
                    if (levels == 0) continue;
                    var vals: [3]u32 = .{ 0, 0, 0 };
                    if (levels == 3 or levels == 5 or levels == 9) {
                        const bits: u32 = if (levels == 3) 5 else if (levels == 5) 7 else 10;
                        var code = br.read(bits);
                        vals[0] = code % levels;
                        code /= levels;
                        vals[1] = code % levels;
                        vals[2] = code / levels;
                    } else {
                        var bits: u32 = 0;
                        var lv = levels + 1;
                        while (lv > 1) : (lv >>= 1) bits += 1;
                        vals[0] = br.read(bits);
                        vals[1] = br.read(bits);
                        vals[2] = br.read(bits);
                    }
                    const lf: f32 = @floatFromInt(levels);
                    var k: usize = 0;
                    while (k < 3) : (k += 1) {
                        const v: f32 = @floatFromInt(@min(vals[k], levels - 1));
                        const s = (2.0 * v + 1.0 - lf) / lf;
                        sub[0][sb][gr * 3 + k] = s * mp3SfMult(sf[0][sb][part]);
                        if (channels > 1) sub[1][sb][gr * 3 + k] = s * mp3SfMult(sf[1][sb][part]);
                    }
                }
            }
        }
    }
    const frames: usize = @intCast(info.samples_per_frame);
    if (!pcmInit(o, frames, info.channels, info.sample_rate)) return abi.ERR_OOM;
    if (consumed) |cp| cp.* = info.frame_bytes;
    var ch: usize = 0;
    while (ch < channels) : (ch += 1) {
        var done: usize = 0;
        while (done < frames) {
            const slots: usize = @min(@as(usize, 18), (frames - done) / 32);
            var sub_out: [32][18]f32 = @splat(@splat(0));
            var sb: usize = 0;
            while (sb < 32) : (sb += 1) {
                var t: usize = 0;
                while (t < slots) : (t += 1) sub_out[sb][t] = sub[ch][sb][done / 32 + t];
            }
            mp3Polyphase(dec, ch, &sub_out, slots, o.samples.? + done * channels + ch, channels);
            done += slots * 32;
        }
    }
    return abi.OK;
}
export fn if_mp3_decode_frame(dec_in: ?*Mp3Dec, data: ?[*]const u8, len: usize, out: ?*Pcm, consumed: ?*c_int, info_out: ?*Mp3Info) callconv(.c) c_int {
    const dec = dec_in orelse return abi.ERR_INVALID;
    if (dec.magic != mp3_dec_magic) return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.samples = null;
    o.frames = 0;
    if (consumed) |cp| cp.* = 0;
    var info: Mp3Info = undefined;
    const rc = if_mp3_parse_header(d, len, &info);
    if (rc != abi.OK) return rc;
    if (info_out) |ip| ip.* = info;
    if (len < @as(usize, @intCast(info.frame_bytes))) return abi.ERR_PARSE;
    if (info.layer != 3) return mp3DecodeLayer12(dec, d, &info, o, consumed);
    const channels: usize = @intCast(info.channels);
    const sr_base: usize = (d[2] >> 2) & 3;
    const sr_idx: usize = if (info.mpeg_version == 1) sr_base else if (info.mpeg_version == 2) 3 + sr_base else 6 + sr_base;
    const lsf = info.mpeg_version != 1;
    const granule_count: usize = if (lsf) 1 else 2;
    const side_len: usize = if (lsf) (if (channels == 1) @as(usize, 9) else 17) else (if (channels == 1) @as(usize, 17) else 32);
    const header_len: usize = 4 + @as(usize, if (info.crc_present) 2 else 0);
    if (header_len + side_len > @as(usize, @intCast(info.frame_bytes))) return abi.ERR_PARSE;
    var br = BitReader{ .data = d + header_len, .len = side_len, .pos = 0 };
    const main_data_begin = br.read(if (lsf) 8 else 9);
    if (lsf) {
        _ = br.read(if (channels == 1) 1 else 2);
    } else if (channels == 1) {
        _ = br.read(5);
    } else {
        _ = br.read(3);
    }
    var scfsi: [2][4]bool = .{ .{ false, false, false, false }, .{ false, false, false, false } };
    var ch: usize = 0;
    if (!lsf) {
        while (ch < channels) : (ch += 1) {
            var s: usize = 0;
            while (s < 4) : (s += 1) scfsi[ch][s] = br.bit() == 1;
        }
    }
    var granules: [2][2]Granule = .{ .{ Granule{}, Granule{} }, .{ Granule{}, Granule{} } };
    var g: usize = 0;
    while (g < granule_count) : (g += 1) {
        ch = 0;
        while (ch < channels) : (ch += 1) {
            var gr = &granules[g][ch];
            gr.part2_3 = br.read(12);
            gr.big_values = br.read(9);
            if (gr.big_values > 288) gr.big_values = 288;
            gr.global_gain = br.read(8);
            gr.scalefac_compress = br.read(if (lsf) 9 else 4);
            gr.window_switching = br.bit() == 1;
            if (gr.window_switching) {
                gr.block_type = br.read(2);
                gr.mixed = br.bit() == 1;
                gr.table_select[0] = br.read(5);
                gr.table_select[1] = br.read(5);
                gr.table_select[2] = 0;
                gr.subblock_gain[0] = br.read(3);
                gr.subblock_gain[1] = br.read(3);
                gr.subblock_gain[2] = br.read(3);
                gr.region0 = 0;
                gr.region1 = 0;
                if (info.mpeg_version == 25) {
                    const rcband: usize = if (gr.block_type == 2 and !gr.mixed) 6 else 8;
                    gr.region1_start = sfbStart(sr_idx, false, rcband);
                } else if (!lsf or gr.block_type == 2) {
                    gr.region1_start = 36;
                } else {
                    gr.region1_start = 54;
                }
            } else {
                gr.block_type = 0;
                gr.mixed = false;
                gr.table_select[0] = br.read(5);
                gr.table_select[1] = br.read(5);
                gr.table_select[2] = br.read(5);
                gr.region0 = br.read(4);
                gr.region1 = br.read(3);
            }
            gr.preflag = if (lsf) false else br.bit() == 1;
            gr.scalefac_scale = br.bit() == 1;
            gr.count1table = br.bit();
        }
    }
    const main_off = header_len + side_len;
    const main_len = @as(usize, @intCast(info.frame_bytes)) - main_off;
    var combined: [4096]u8 = undefined;
    const prev_len = dec.reservoir_len;
    if (prev_len + main_len > combined.len) return abi.ERR_PARSE;
    _ = c.memcpy(&combined, &dec.reservoir, prev_len);
    _ = c.memcpy(&combined[prev_len], d + main_off, main_len);
    const combined_len = prev_len + main_len;
    const keep = if (combined_len > 511) 511 else combined_len;
    _ = c.memcpy(&dec.reservoir, &combined[combined_len - keep], keep);
    dec.reservoir_len = keep;
    if (!pcmInit(o, @intCast(info.samples_per_frame), info.channels, info.sample_rate)) return abi.ERR_OOM;
    if (consumed) |cp| cp.* = info.frame_bytes;
    if (main_data_begin > prev_len) {
        return abi.OK;
    }
    const start_byte = prev_len - main_data_begin;
    var mbr = BitReader{ .data = &combined, .len = combined_len, .pos = start_byte * 8 };
    const ms = info.mode == 1 and (info.mode_extension & 2) != 0;
    const intensity = info.mode == 1 and (info.mode_extension & 1) != 0;
    g = 0;
    while (g < granule_count) : (g += 1) {
        var is_vals: [2][576]i32 = undefined;
        var xrs: [2][576]f32 = undefined;
        ch = 0;
        while (ch < channels) : (ch += 1) {
            const gr = &granules[g][ch];
            const gr_start = mbr.pos;
            if (lsf) {
                const intensity_right = channels == 2 and ch == 1 and info.mode == 1 and (info.mode_extension & 1) != 0;
                readScalefactorsLsf(&mbr, gr, intensity_right);
            } else {
                readScalefactors(&mbr, gr, dec, ch, g, scfsi[ch]);
            }
            const limit = gr_start + gr.part2_3;
            decodeHuffman(&mbr, gr, sr_idx, limit, &is_vals[ch]);
            mbr.pos = limit;
            var map: LineMap = undefined;
            buildLineMap(gr, sr_idx, &map);
            requant(dec, gr, &map, &is_vals[ch], &xrs[ch]);
        }
        if (channels == 2) {
            var map: LineMap = undefined;
            buildLineMap(&granules[g][0], sr_idx, &map);
            const same_block = granules[g][0].block_type == granules[g][1].block_type and granules[g][0].window_switching == granules[g][1].window_switching and granules[g][0].mixed == granules[g][1].mixed;
            if (same_block) stereoProcess(&granules[g][0], &granules[g][1], &map, &is_vals[1], &xrs[0], &xrs[1], ms, intensity, lsf);
        }
        ch = 0;
        while (ch < channels) : (ch += 1) {
            reorder(&granules[g][ch], sr_idx, &xrs[ch]);
            antialias(&granules[g][ch], &xrs[ch]);
            const out_ptr = o.samples.? + g * 576 * channels + ch;
            imdctSynth(dec, &granules[g][ch], ch, &xrs[ch], out_ptr, channels);
        }
    }
    return abi.OK;
}
export fn if_mp3_decode_all(data: ?[*]const u8, len: usize, out: ?*Pcm, info_out: ?*Mp3Info, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.samples = null;
    o.frames = 0;
    o.channels = 0;
    o.sample_rate = 0;
    const dec = if_mp3_new() orelse return abi.ERR_OOM;
    defer if_mp3_free(dec);
    var pos: usize = 0;
    if (len >= 10 and d[0] == 'I' and d[1] == 'D' and d[2] == '3') {
        const sz = (@as(usize, d[6] & 0x7f) << 21) | (@as(usize, d[7] & 0x7f) << 14) | (@as(usize, d[8] & 0x7f) << 7) | @as(usize, d[9] & 0x7f);
        pos = 10 + sz;
        if ((d[5] & 0x10) != 0) pos += 10;
        if (pos > len) pos = len;
    }
    var cap_frames: usize = 0;
    var frames_done: usize = 0;
    var channels: c_int = 0;
    var rate: c_int = 0;
    var first_info: Mp3Info = undefined;
    var have_info = false;
    while (pos + 4 <= len) {
        var info: Mp3Info = undefined;
        if (if_mp3_parse_header(d + pos, len - pos, &info) != abi.OK) {
            pos += 1;
            continue;
        }
        if (pos + @as(usize, @intCast(info.frame_bytes)) > len) break;
        if (!have_info) {
            first_info = info;
            have_info = true;
            channels = info.channels;
            rate = info.sample_rate;
        }
        if (info.channels != channels or info.sample_rate != rate) break;
        const spf: usize = @intCast(info.samples_per_frame);
        if (frames_done + spf > 67108864 / @as(usize, @intCast(channels))) {
            if_pcm_free(o);
            abi.setErr(err, errcap, "mp3 pcm too large");
            return abi.ERR_INVALID;
        }
        if (frames_done + spf > cap_frames) {
            var new_cap = if (cap_frames == 0) spf * 16 else cap_frames * 2;
            while (new_cap < frames_done + spf) new_cap *= 2;
            if (new_cap > 67108864 / @as(usize, @intCast(channels))) new_cap = 67108864 / @as(usize, @intCast(channels));
            const new_buf: ?[*]f32 = @ptrCast(@alignCast(c.realloc(if (o.samples) |s| @ptrCast(s) else null, new_cap * @as(usize, @intCast(channels)) * 4)));
            if (new_buf == null) {
                if_pcm_free(o);
                return abi.ERR_OOM;
            }
            o.samples = new_buf;
            cap_frames = new_cap;
        }
        var frame_pcm: Pcm = .{ .samples = null, .frames = 0, .channels = 0, .sample_rate = 0 };
        var consumed: c_int = 0;
        const rc = if_mp3_decode_frame(dec, d + pos, len - pos, &frame_pcm, &consumed, null);
        if (rc != abi.OK or consumed <= 0) {
            if_pcm_free(&frame_pcm);
            pos += 1;
            continue;
        }
        _ = c.memcpy(o.samples.? + frames_done * @as(usize, @intCast(channels)), frame_pcm.samples.?, spf * @as(usize, @intCast(channels)) * 4);
        if_pcm_free(&frame_pcm);
        frames_done += spf;
        pos += @intCast(consumed);
    }
    if (!have_info or frames_done == 0) {
        if_pcm_free(o);
        abi.setErr(err, errcap, "no mp3 frames");
        return abi.ERR_PARSE;
    }
    o.frames = frames_done;
    o.channels = channels;
    o.sample_rate = rate;
    if (info_out) |ip| ip.* = first_info;
    return abi.OK;
}
const FlacInfo = extern struct { sample_rate: c_int, channels: c_int, bits_per_sample: c_int, total_samples: u64, min_blocksize: c_int, max_blocksize: c_int, frames_decoded: c_int };
const FlacReader = struct {
    data: [*]const u8,
    len: usize,
    pos: usize,
    ok: bool,
    fn bits(self: *FlacReader, n: u32) u64 {
        var v: u64 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            v <<= 1;
            const byte_idx = self.pos / 8;
            if (byte_idx >= self.len) {
                self.ok = false;
            } else {
                const bitpos: u3 = @intCast(7 - (self.pos % 8));
                v |= (self.data[byte_idx] >> bitpos) & 1;
            }
            self.pos += 1;
        }
        return v;
    }
    fn signed(self: *FlacReader, n: u32) i64 {
        if (n == 0) return 0;
        const v = self.bits(n);
        if (n >= 64) return @bitCast(v);
        const sign_bit = @as(u64, 1) << @intCast(n - 1);
        if ((v & sign_bit) != 0) {
            return @as(i64, @intCast(v)) - @as(i64, @intCast(@as(u64, 1) << @intCast(n)));
        }
        return @intCast(v);
    }
    fn unary(self: *FlacReader) u64 {
        var count: u64 = 0;
        while (true) {
            if (self.pos / 8 >= self.len) {
                self.ok = false;
                return count;
            }
            if (self.bits(1) == 1) return count;
            count += 1;
            if (count > 1000000) {
                self.ok = false;
                return count;
            }
        }
    }
    fn alignByte(self: *FlacReader) void {
        self.pos = (self.pos + 7) / 8 * 8;
    }
};
fn crc8Flac(data: [*]const u8, len: usize) u8 {
    var crc: u8 = 0;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        crc ^= data[i];
        var k: usize = 0;
        while (k < 8) : (k += 1) {
            crc = if ((crc & 0x80) != 0) (crc << 1) ^ 0x07 else crc << 1;
        }
    }
    return crc;
}
fn crc16Flac(data: [*]const u8, len: usize) u16 {
    var crc: u16 = 0;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        crc ^= @as(u16, data[i]) << 8;
        var k: usize = 0;
        while (k < 8) : (k += 1) {
            crc = if ((crc & 0x8000) != 0) (crc << 1) ^ 0x8005 else crc << 1;
        }
    }
    return crc;
}
fn flacResidual(br: *FlacReader, out: [*]i64, blocksize: usize, order: usize) bool {
    const method = br.bits(2);
    if (method > 1) return false;
    const param_bits: u32 = if (method == 0) 4 else 5;
    const escape: u64 = if (method == 0) 15 else 31;
    const part_order: u6 = @intCast(br.bits(4));
    const partitions: usize = @as(usize, 1) << @truncate(part_order);
    if (blocksize % partitions != 0) return false;
    var idx: usize = order;
    var p: usize = 0;
    while (p < partitions) : (p += 1) {
        var count = blocksize / partitions;
        if (p == 0) {
            if (count < order) return false;
            count -= order;
        }
        const param = br.bits(param_bits);
        var i: usize = 0;
        if (param == escape) {
            const raw_bits: u32 = @intCast(br.bits(5));
            while (i < count) : (i += 1) {
                out[idx] = if (raw_bits == 0) 0 else br.signed(raw_bits);
                idx += 1;
            }
        } else {
            while (i < count) : (i += 1) {
                const q = br.unary();
                if (!br.ok) return false;
                var r: u64 = 0;
                if (param > 0) r = br.bits(@intCast(param));
                const v = (q << @intCast(param)) | r;
                const s: i64 = @intCast(v >> 1);
                out[idx] = if ((v & 1) != 0) -s - 1 else s;
                idx += 1;
            }
        }
        if (!br.ok) return false;
    }
    return idx == blocksize;
}
fn flacSubframe(br: *FlacReader, out: [*]i64, blocksize: usize, bps_in: u32) bool {
    if (br.bits(1) != 0) return false;
    const typ = br.bits(6);
    var wasted: u32 = 0;
    if (br.bits(1) == 1) {
        wasted = 1;
        while (br.bits(1) == 0) {
            wasted += 1;
            if (wasted > 32 or !br.ok) return false;
        }
    }
    if (wasted >= bps_in) return false;
    const bps = bps_in - wasted;
    var i: usize = 0;
    if (typ == 0) {
        const v = br.signed(bps);
        while (i < blocksize) : (i += 1) out[i] = v;
    } else if (typ == 1) {
        while (i < blocksize) : (i += 1) out[i] = br.signed(bps);
    } else if (typ >= 8 and typ <= 12) {
        const order: usize = @intCast(typ - 8);
        while (i < order) : (i += 1) out[i] = br.signed(bps);
        if (!flacResidual(br, out, blocksize, order)) return false;
        i = order;
        while (i < blocksize) : (i += 1) {
            var pred: i128 = 0;
            if (order == 1) {
                pred = out[i - 1];
            } else if (order == 2) {
                pred = 2 * @as(i128, out[i - 1]) - out[i - 2];
            } else if (order == 3) {
                pred = 3 * @as(i128, out[i - 1]) - 3 * @as(i128, out[i - 2]) + out[i - 3];
            } else if (order == 4) {
                pred = 4 * @as(i128, out[i - 1]) - 6 * @as(i128, out[i - 2]) + 4 * @as(i128, out[i - 3]) - out[i - 4];
            }
            const v = pred + out[i];
            if (v > 4611686018427387903 or v < -4611686018427387904) return false;
            out[i] = @intCast(v);
        }
    } else if (typ >= 32) {
        const order: usize = @intCast(typ - 31);
        while (i < order) : (i += 1) out[i] = br.signed(bps);
        const precision_raw = br.bits(4);
        if (precision_raw == 15) return false;
        const precision: u32 = @intCast(precision_raw + 1);
        const shift = br.signed(5);
        var coeff: [32]i64 = @splat(0);
        i = 0;
        while (i < order) : (i += 1) coeff[i] = br.signed(precision);
        if (!br.ok) return false;
        if (!flacResidual(br, out, blocksize, order)) return false;
        i = order;
        while (i < blocksize) : (i += 1) {
            var acc: i128 = 0;
            var k: usize = 0;
            while (k < order) : (k += 1) {
                acc += @as(i128, coeff[k]) * @as(i128, out[i - 1 - k]);
            }
            var pred: i128 = 0;
            if (shift >= 0) {
                pred = acc >> @intCast(shift);
            } else {
                pred = acc << @intCast(-shift);
            }
            const v = pred + out[i];
            if (v > 4611686018427387903 or v < -4611686018427387904) return false;
            out[i] = @intCast(v);
        }
    } else {
        return false;
    }
    if (!br.ok) return false;
    if (wasted > 0) {
        i = 0;
        while (i < blocksize) : (i += 1) out[i] <<= @intCast(wasted);
    }
    return true;
}
export fn if_flac_decode(data: ?[*]const u8, len: usize, out: ?*Pcm, info_out: ?*FlacInfo, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.samples = null;
    o.frames = 0;
    o.channels = 0;
    o.sample_rate = 0;
    if (len < 42 or !tagEq(d, 0, "fLaC")) {
        abi.setErr(err, errcap, "not flac");
        return abi.ERR_PARSE;
    }
    var pos: usize = 4;
    var stream_rate: u32 = 0;
    var stream_channels: u32 = 0;
    var stream_bps: u32 = 0;
    var total_samples: u64 = 0;
    var min_bs: u32 = 0;
    var max_bs: u32 = 0;
    var have_streaminfo = false;
    while (pos + 4 <= len) {
        const last = (d[pos] & 0x80) != 0;
        const btype = d[pos] & 0x7f;
        const blen = (@as(usize, d[pos + 1]) << 16) | (@as(usize, d[pos + 2]) << 8) | d[pos + 3];
        pos += 4;
        if (pos + blen > len) {
            abi.setErr(err, errcap, "flac metadata truncated");
            return abi.ERR_PARSE;
        }
        if (btype == 0) {
            if (blen < 34) return abi.ERR_PARSE;
            min_bs = rd16be(d, pos);
            max_bs = rd16be(d, pos + 2);
            stream_rate = (@as(u32, d[pos + 10]) << 12) | (@as(u32, d[pos + 11]) << 4) | (d[pos + 12] >> 4);
            stream_channels = ((d[pos + 12] >> 1) & 7) + 1;
            stream_bps = (((@as(u32, d[pos + 12]) & 1) << 4) | (d[pos + 13] >> 4)) + 1;
            total_samples = (@as(u64, d[pos + 13] & 15) << 32) | (@as(u64, d[pos + 14]) << 24) | (@as(u64, d[pos + 15]) << 16) | (@as(u64, d[pos + 16]) << 8) | d[pos + 17];
            have_streaminfo = true;
        }
        pos += blen;
        if (last) break;
    }
    if (!have_streaminfo or stream_rate == 0 or stream_channels == 0 or stream_channels > 8 or stream_bps < 4 or stream_bps > 32) {
        abi.setErr(err, errcap, "flac bad streaminfo");
        return abi.ERR_PARSE;
    }
    var cap_frames: usize = 0;
    var frames_done: usize = 0;
    var frames_decoded: c_int = 0;
    const channels: usize = stream_channels;
    while (pos + 6 <= len) {
        const frame_start = pos;
        var br = FlacReader{ .data = d, .len = len, .pos = pos * 8, .ok = true };
        if (br.bits(14) != 0x3ffe) break;
        _ = br.bits(1);
        _ = br.bits(1);
        const bs_code = br.bits(4);
        const sr_code = br.bits(4);
        const chan_assign = br.bits(4);
        const bps_code = br.bits(3);
        _ = br.bits(1);
        const first_byte = d[br.pos / 8];
        var coded_len: usize = 1;
        if ((first_byte & 0x80) != 0) {
            var mask: u8 = 0x40;
            coded_len = 2;
            while ((first_byte & mask) != 0) {
                coded_len += 1;
                mask >>= 1;
                if (coded_len > 7) break;
            }
        }
        br.pos += coded_len * 8;
        var blocksize: usize = 0;
        if (bs_code == 0) {
            blocksize = max_bs;
        } else if (bs_code == 1) {
            blocksize = 192;
        } else if (bs_code >= 2 and bs_code <= 5) {
            blocksize = @as(usize, 576) << @intCast(bs_code - 2);
        } else if (bs_code == 6) {
            blocksize = @as(usize, @intCast(br.bits(8))) + 1;
        } else if (bs_code == 7) {
            blocksize = @as(usize, @intCast(br.bits(16))) + 1;
        } else {
            blocksize = @as(usize, 256) << @intCast(bs_code - 8);
        }
        if (sr_code < 12) {
        } else if (sr_code == 12) {
            _ = br.bits(8);
        } else if (sr_code == 13) {
            _ = br.bits(16);
        } else if (sr_code == 14) {
            _ = br.bits(16);
        } else {
            abi.setErr(err, errcap, "flac bad sample rate code");
            if_pcm_free(o);
            return abi.ERR_PARSE;
        }
        var frame_channels: usize = 0;
        var decorrelation: u32 = 0;
        if (chan_assign < 8) {
            frame_channels = @intCast(chan_assign + 1);
        } else if (chan_assign >= 8 and chan_assign <= 10) {
            frame_channels = 2;
            decorrelation = @intCast(chan_assign - 7);
        } else {
            abi.setErr(err, errcap, "flac bad channel assignment");
            if_pcm_free(o);
            return abi.ERR_PARSE;
        }
        var bps: u32 = stream_bps;
        const bps_table = [8]u32{ 0, 8, 12, 0, 16, 20, 24, 32 };
        if (bps_code != 0) {
            bps = bps_table[@intCast(bps_code)];
            if (bps == 0) {
                if_pcm_free(o);
                return abi.ERR_PARSE;
            }
        }
        if (blocksize == 0 or blocksize > 65535 or frame_channels != channels) {
            abi.setErr(err, errcap, "flac bad frame header");
            if_pcm_free(o);
            return abi.ERR_PARSE;
        }
        const header_bytes = br.pos / 8 - frame_start;
        if (br.pos / 8 >= len or crc8Flac(d + frame_start, header_bytes) != d[br.pos / 8]) {
            abi.setErr(err, errcap, "flac header crc mismatch");
            if_pcm_free(o);
            return abi.ERR_PARSE;
        }
        br.pos += 8;
        const chan_buf = abi.allocBytes(channels * blocksize * 8) orelse {
            if_pcm_free(o);
            return abi.ERR_OOM;
        };
        const chan_data: [*]i64 = @ptrCast(@alignCast(chan_buf));
        var ok = true;
        var ch: usize = 0;
        while (ch < channels) : (ch += 1) {
            var sub_bps = bps;
            if (decorrelation == 1 and ch == 1) sub_bps += 1;
            if (decorrelation == 2 and ch == 0) sub_bps += 1;
            if (decorrelation == 3 and ch == 1) sub_bps += 1;
            if (!flacSubframe(&br, chan_data + ch * blocksize, blocksize, sub_bps)) {
                ok = false;
                break;
            }
        }
        if (!ok or !br.ok) {
            c.free(@ptrCast(chan_buf));
            abi.setErr(err, errcap, "flac subframe decode failed");
            if_pcm_free(o);
            return abi.ERR_PARSE;
        }
        br.alignByte();
        const frame_bytes = br.pos / 8 - frame_start;
        if (br.pos / 8 + 2 > len) {
            c.free(@ptrCast(chan_buf));
            abi.setErr(err, errcap, "flac frame truncated");
            if_pcm_free(o);
            return abi.ERR_PARSE;
        }
        const stored_crc = rd16be(d, br.pos / 8);
        if (crc16Flac(d + frame_start, frame_bytes) != stored_crc) {
            c.free(@ptrCast(chan_buf));
            abi.setErr(err, errcap, "flac frame crc mismatch");
            if_pcm_free(o);
            return abi.ERR_PARSE;
        }
        pos = br.pos / 8 + 2;
        if (decorrelation != 0) {
            var i: usize = 0;
            while (i < blocksize) : (i += 1) {
                const a = chan_data[i];
                const b = chan_data[blocksize + i];
                if (decorrelation == 1) {
                    chan_data[blocksize + i] = a - b;
                } else if (decorrelation == 2) {
                    chan_data[i] = a + b;
                } else {
                    const mid = (a << 1) | (b & 1);
                    chan_data[i] = (mid + b) >> 1;
                    chan_data[blocksize + i] = (mid - b) >> 1;
                }
            }
        }
        if (frames_done + blocksize > cap_frames) {
            var new_cap = if (cap_frames == 0) blocksize * 4 else cap_frames * 2;
            while (new_cap < frames_done + blocksize) new_cap *= 2;
            if (new_cap > 67108864 / channels) new_cap = 67108864 / channels;
            if (new_cap < frames_done + blocksize) {
                c.free(@ptrCast(chan_buf));
                if_pcm_free(o);
                return abi.ERR_INVALID;
            }
            const new_buf: ?[*]f32 = @ptrCast(@alignCast(c.realloc(if (o.samples) |s| @ptrCast(s) else null, new_cap * channels * 4)));
            if (new_buf == null) {
                c.free(@ptrCast(chan_buf));
                if_pcm_free(o);
                return abi.ERR_OOM;
            }
            o.samples = new_buf;
            cap_frames = new_cap;
        }
        const scale = pow(2.0, @as(f64, @floatFromInt(bps - 1)));
        var i: usize = 0;
        while (i < blocksize) : (i += 1) {
            ch = 0;
            while (ch < channels) : (ch += 1) {
                o.samples.?[(frames_done + i) * channels + ch] = @floatCast(@as(f64, @floatFromInt(chan_data[ch * blocksize + i])) / scale);
            }
        }
        c.free(@ptrCast(chan_buf));
        frames_done += blocksize;
        frames_decoded += 1;
        if (total_samples > 0 and frames_done >= total_samples) break;
    }
    if (frames_decoded == 0) {
        if_pcm_free(o);
        abi.setErr(err, errcap, "no flac frames");
        return abi.ERR_PARSE;
    }
    if (total_samples > 0 and frames_done > total_samples) frames_done = @intCast(total_samples);
    o.frames = frames_done;
    o.channels = @intCast(channels);
    o.sample_rate = @intCast(stream_rate);
    if (info_out) |inf| {
        inf.sample_rate = @intCast(stream_rate);
        inf.channels = @intCast(channels);
        inf.bits_per_sample = @intCast(stream_bps);
        inf.total_samples = total_samples;
        inf.min_blocksize = @intCast(min_bs);
        inf.max_blocksize = @intCast(max_bs);
        inf.frames_decoded = frames_decoded;
    }
    return abi.OK;
}
const OggInfo = extern struct { pages: usize, packets: usize, serial: u32, last_granule: i64, crc_errors: usize, bytes: usize, bos_seen: bool, eos_seen: bool };
fn oggCrcTable(table: *[256]u32) void {
    var i: usize = 0;
    while (i < 256) : (i += 1) {
        var r: u32 = @intCast(i << 24);
        var k: usize = 0;
        while (k < 8) : (k += 1) {
            r = if ((r & 0x80000000) != 0) (r << 1) ^ 0x04c11db7 else r << 1;
        }
        table[i] = r;
    }
}
fn oggCrc(table: *[256]u32, data: [*]const u8, len: usize, skip_off: usize) u32 {
    var crc: u32 = 0;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        var byte = data[i];
        if (i >= skip_off and i < skip_off + 4) byte = 0;
        crc = (crc << 8) ^ table[((crc >> 24) ^ byte) & 0xff];
    }
    return crc;
}
const OggPage = struct { header_type: u8, granule: i64, serial: u32, seq: u32, body_off: usize, body_len: usize, seg_off: usize, seg_count: usize, total_len: usize, crc_ok: bool };
fn oggParsePage(d: [*]const u8, len: usize, pos: usize, table: *[256]u32, page: *OggPage) bool {
    if (pos + 27 > len) return false;
    if (!tagEq(d, pos, "OggS")) return false;
    if (d[pos + 4] != 0) return false;
    const seg_count = d[pos + 26];
    if (pos + 27 + seg_count > len) return false;
    var body_len: usize = 0;
    var i: usize = 0;
    while (i < seg_count) : (i += 1) body_len += d[pos + 27 + i];
    const total = 27 + seg_count + body_len;
    if (pos + total > len) return false;
    page.header_type = d[pos + 5];
    page.granule = @bitCast(@as(u64, rd32le(d, pos + 6)) | (@as(u64, rd32le(d, pos + 10)) << 32));
    page.serial = rd32le(d, pos + 14);
    page.seq = rd32le(d, pos + 18);
    page.body_off = pos + 27 + seg_count;
    page.body_len = body_len;
    page.seg_off = pos + 27;
    page.seg_count = seg_count;
    page.total_len = total;
    page.crc_ok = oggCrc(table, d + pos, total, 22) == rd32le(d, pos + 22);
    return true;
}
export fn if_ogg_parse(data: ?[*]const u8, len: usize, info: ?*OggInfo) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    inf.pages = 0;
    inf.packets = 0;
    inf.serial = 0;
    inf.last_granule = -1;
    inf.crc_errors = 0;
    inf.bytes = 0;
    inf.bos_seen = false;
    inf.eos_seen = false;
    var table: [256]u32 = undefined;
    oggCrcTable(&table);
    var pos: usize = 0;
    var in_packet = false;
    while (pos < len) {
        var page: OggPage = undefined;
        if (!oggParsePage(d, len, pos, &table, &page)) {
            if (inf.pages == 0) return abi.ERR_PARSE;
            break;
        }
        if (inf.pages == 0) inf.serial = page.serial;
        inf.pages += 1;
        if (!page.crc_ok) inf.crc_errors += 1;
        if ((page.header_type & 2) != 0) inf.bos_seen = true;
        if ((page.header_type & 4) != 0) inf.eos_seen = true;
        if (page.granule >= 0) inf.last_granule = page.granule;
        var i: usize = 0;
        while (i < page.seg_count) : (i += 1) {
            const seg = d[page.seg_off + i];
            if (!in_packet) {
                inf.packets += 1;
                in_packet = true;
            }
            if (seg < 255) in_packet = false;
        }
        pos += page.total_len;
        inf.bytes = pos;
    }
    if (inf.pages == 0) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_ogg_packet(data: ?[*]const u8, len: usize, index: usize, out: ?*?[*]u8, out_len: ?*usize, granule: ?*i64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const op = out orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    op.* = null;
    ol.* = 0;
    if (granule) |gp| gp.* = -1;
    var table: [256]u32 = undefined;
    oggCrcTable(&table);
    var pos: usize = 0;
    var packet_idx: usize = 0;
    var buf: ?[*]u8 = null;
    var buf_len: usize = 0;
    var buf_cap: usize = 0;
    var collecting = false;
    while (pos < len) {
        var page: OggPage = undefined;
        if (!oggParsePage(d, len, pos, &table, &page)) break;
        var body_pos = page.body_off;
        var i: usize = 0;
        while (i < page.seg_count) : (i += 1) {
            const seg: usize = d[page.seg_off + i];
            if (!collecting) {
                collecting = true;
                buf_len = 0;
            }
            if (packet_idx == index and seg > 0) {
                if (buf_len + seg > 16777216) {
                    if (buf) |b| c.free(@ptrCast(b));
                    return abi.ERR_INVALID;
                }
                if (buf_len + seg > buf_cap) {
                    var new_cap = if (buf_cap == 0) 4096 else buf_cap * 2;
                    while (new_cap < buf_len + seg) new_cap *= 2;
                    const nb: ?[*]u8 = @ptrCast(c.realloc(if (buf) |b| @ptrCast(b) else null, new_cap));
                    if (nb == null) {
                        if (buf) |b| c.free(@ptrCast(b));
                        return abi.ERR_OOM;
                    }
                    buf = nb;
                    buf_cap = new_cap;
                }
                _ = c.memcpy(buf.? + buf_len, d + body_pos, seg);
                buf_len += seg;
            }
            body_pos += seg;
            if (seg < 255) {
                if (packet_idx == index) {
                    if (buf == null) {
                        buf = abi.allocBytes(1) orelse return abi.ERR_OOM;
                    }
                    op.* = buf;
                    ol.* = buf_len;
                    if (granule) |gp| gp.* = page.granule;
                    return abi.OK;
                }
                packet_idx += 1;
                collecting = false;
            }
        }
        pos += page.total_len;
    }
    if (buf) |b| c.free(@ptrCast(b));
    return abi.ERR_NOT_FOUND;
}
const VorbisInfo = extern struct { channels: c_int, sample_rate: c_int, bitrate_max: c_int, bitrate_nominal: c_int, bitrate_min: c_int, blocksize0: c_int, blocksize1: c_int, codebooks: usize, floors: usize, residues: usize, mappings: usize, modes: usize, comments: usize, vendor: [128]u8 };
const VorbisReader = struct {
    data: [*]const u8,
    len: usize,
    pos: usize,
    ok: bool,
    fn bits(self: *VorbisReader, n: u32) u64 {
        var v: u64 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            const byte_idx = self.pos / 8;
            var bitv: u64 = 0;
            if (byte_idx >= self.len) {
                self.ok = false;
            } else {
                const bitpos: u3 = @intCast(self.pos % 8);
                bitv = (self.data[byte_idx] >> bitpos) & 1;
            }
            v |= bitv << @intCast(i);
            self.pos += 1;
        }
        return v;
    }
    fn bytes(self: *VorbisReader, n: usize) void {
        if (self.pos % 8 != 0) self.ok = false;
        self.pos += n * 8;
        if (self.pos / 8 > self.len) self.ok = false;
    }
};
fn ilog(v_in: u64) u32 {
    var v = v_in;
    var r: u32 = 0;
    while (v > 0) : (v >>= 1) r += 1;
    return r;
}
fn vorbisFloat32(br: *VorbisReader) f64 {
    const raw: u32 = @intCast(br.bits(32));
    const mant: i64 = @intCast(raw & 0x1fffff);
    const sign: i64 = if ((raw & 0x80000000) != 0) -1 else 1;
    const exp: i32 = @as(i32, @intCast((raw >> 21) & 0x3ff)) - 788;
    return @as(f64, @floatFromInt(sign * mant)) * pow(2.0, @floatFromInt(exp));
}
fn lookup1Values(entries: u64, dimensions: u64) u64 {
    var r: u64 = 0;
    while (true) {
        r += 1;
        var acc: u64 = 1;
        var i: u64 = 0;
        var overflow = false;
        while (i < dimensions) : (i += 1) {
            if (acc > entries / r) {
                overflow = true;
                break;
            }
            acc *= r;
        }
        if (overflow or acc > entries) return r - 1;
        if (r > 1000000) return r;
    }
}
fn vorbisParseSetup(d: [*]const u8, len: usize, inf: *VorbisInfo) bool {
    var br = VorbisReader{ .data = d, .len = len, .pos = 0, .ok = true };
    if (br.bits(8) != 5) return false;
    const magic = "vorbis";
    var i: usize = 0;
    while (i < 6) : (i += 1) {
        if (br.bits(8) != magic[i]) return false;
    }
    const codebooks = br.bits(8) + 1;
    inf.codebooks = @intCast(codebooks);
    var cb: u64 = 0;
    while (cb < codebooks) : (cb += 1) {
        if (br.bits(24) != 0x564342) return false;
        const dimensions = br.bits(16);
        const entries = br.bits(24);
        if (dimensions == 0 or dimensions > 1024 or entries > 16777216) return false;
        if (br.bits(1) == 1) {
            var current_entry: u64 = 0;
            var current_length = br.bits(5) + 1;
            while (current_entry < entries) {
                const number = br.bits(ilog(entries - current_entry));
                if (!br.ok or number > entries - current_entry) return false;
                current_entry += number;
                current_length += 1;
                if (current_length > 64) return false;
            }
        } else {
            const sparse = br.bits(1) == 1;
            var e: u64 = 0;
            while (e < entries) : (e += 1) {
                if (sparse) {
                    if (br.bits(1) == 1) _ = br.bits(5);
                } else {
                    _ = br.bits(5);
                }
            }
        }
        const lookup_type = br.bits(4);
        if (lookup_type > 2) return false;
        if (lookup_type == 1 or lookup_type == 2) {
            _ = vorbisFloat32(&br);
            _ = vorbisFloat32(&br);
            const value_bits: u32 = @intCast(br.bits(4) + 1);
            _ = br.bits(1);
            const values = if (lookup_type == 1) lookup1Values(entries, dimensions) else entries * dimensions;
            if (values > 16777216) return false;
            var v: u64 = 0;
            while (v < values) : (v += 1) _ = br.bits(value_bits);
        }
        if (!br.ok) return false;
    }
    const times = br.bits(6) + 1;
    var tm: u64 = 0;
    while (tm < times) : (tm += 1) {
        if (br.bits(16) != 0) return false;
    }
    const floors = br.bits(6) + 1;
    inf.floors = @intCast(floors);
    var fl: u64 = 0;
    while (fl < floors) : (fl += 1) {
        const ftype = br.bits(16);
        if (ftype == 0) {
            _ = br.bits(8);
            _ = br.bits(16);
            _ = br.bits(16);
            _ = br.bits(8);
            _ = br.bits(8);
            const books = br.bits(4) + 1;
            var b: u64 = 0;
            while (b < books) : (b += 1) _ = br.bits(8);
        } else if (ftype == 1) {
            const partitions = br.bits(5);
            var partition_class: [32]u64 = @splat(0);
            var max_class: u64 = 0;
            var p: u64 = 0;
            while (p < partitions) : (p += 1) {
                partition_class[@intCast(p)] = br.bits(4);
                if (partition_class[@intCast(p)] > max_class) max_class = partition_class[@intCast(p)];
            }
            var class_dims: [16]u64 = @splat(0);
            var cls: u64 = 0;
            while (cls <= max_class) : (cls += 1) {
                class_dims[@intCast(cls)] = br.bits(3) + 1;
                const subclasses = br.bits(2);
                if (subclasses != 0) _ = br.bits(8);
                var s: u64 = 0;
                const sub_count = @as(u64, 1) << @intCast(subclasses);
                while (s < sub_count) : (s += 1) _ = br.bits(8);
            }
            _ = br.bits(2);
            const rangebits = br.bits(4);
            p = 0;
            while (p < partitions) : (p += 1) {
                var k: u64 = 0;
                while (k < class_dims[@intCast(partition_class[@intCast(p)])]) : (k += 1) _ = br.bits(@intCast(rangebits));
            }
        } else {
            return false;
        }
        if (!br.ok) return false;
    }
    const residues = br.bits(6) + 1;
    inf.residues = @intCast(residues);
    var rs: u64 = 0;
    while (rs < residues) : (rs += 1) {
        const rtype = br.bits(16);
        if (rtype > 2) return false;
        _ = br.bits(24);
        _ = br.bits(24);
        _ = br.bits(24);
        const classifications = br.bits(6) + 1;
        _ = br.bits(8);
        var cascade: [64]u64 = @splat(0);
        var cls: u64 = 0;
        while (cls < classifications) : (cls += 1) {
            cascade[@intCast(cls)] = br.bits(3);
            if (br.bits(1) == 1) cascade[@intCast(cls)] |= br.bits(5) << 3;
        }
        cls = 0;
        while (cls < classifications) : (cls += 1) {
            var b: u64 = 0;
            while (b < 8) : (b += 1) {
                if ((cascade[@intCast(cls)] >> @intCast(b)) & 1 == 1) _ = br.bits(8);
            }
        }
        if (!br.ok) return false;
    }
    const mappings = br.bits(6) + 1;
    inf.mappings = @intCast(mappings);
    var mp: u64 = 0;
    while (mp < mappings) : (mp += 1) {
        if (br.bits(16) != 0) return false;
        var submaps: u64 = 1;
        if (br.bits(1) == 1) submaps = br.bits(4) + 1;
        if (br.bits(1) == 1) {
            const steps = br.bits(8) + 1;
            const chan_bits = ilog(@as(u64, @intCast(inf.channels - 1)));
            var s: u64 = 0;
            while (s < steps) : (s += 1) {
                _ = br.bits(chan_bits);
                _ = br.bits(chan_bits);
            }
        }
        _ = br.bits(2);
        if (submaps > 1) {
            var chn: c_int = 0;
            while (chn < inf.channels) : (chn += 1) _ = br.bits(4);
        }
        var sm: u64 = 0;
        while (sm < submaps) : (sm += 1) {
            _ = br.bits(8);
            _ = br.bits(8);
            _ = br.bits(8);
        }
        if (!br.ok) return false;
    }
    const modes = br.bits(6) + 1;
    inf.modes = @intCast(modes);
    var md: u64 = 0;
    while (md < modes) : (md += 1) {
        _ = br.bits(1);
        _ = br.bits(16);
        _ = br.bits(16);
        _ = br.bits(8);
    }
    if (br.bits(1) != 1) return false;
    return br.ok;
}
export fn if_vorbis_parse_ogg(data: ?[*]const u8, len: usize, info: ?*VorbisInfo, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(inf), 0, @sizeOf(VorbisInfo));
    var pkt: ?[*]u8 = null;
    var pkt_len: usize = 0;
    var rc = if_ogg_packet(d, len, 0, &pkt, &pkt_len, null);
    if (rc != abi.OK) {
        abi.setErr(err, errcap, "ogg packet 0 missing");
        return rc;
    }
    const p0 = pkt.?;
    if (pkt_len < 30 or p0[0] != 1 or !tagEq(p0, 1, "vorb") or p0[5] != 'i' or p0[6] != 's') {
        c.free(@ptrCast(p0));
        abi.setErr(err, errcap, "not vorbis identification");
        return abi.ERR_PARSE;
    }
    inf.channels = p0[11];
    inf.sample_rate = @intCast(rd32le(p0, 12));
    inf.bitrate_max = @bitCast(rd32le(p0, 16));
    inf.bitrate_nominal = @bitCast(rd32le(p0, 20));
    inf.bitrate_min = @bitCast(rd32le(p0, 24));
    inf.blocksize0 = @as(c_int, 1) << @intCast(p0[28] & 15);
    inf.blocksize1 = @as(c_int, 1) << @intCast(p0[28] >> 4);
    c.free(@ptrCast(p0));
    if (inf.channels <= 0 or inf.channels > 64 or inf.sample_rate <= 0) return abi.ERR_PARSE;
    pkt = null;
    rc = if_ogg_packet(d, len, 1, &pkt, &pkt_len, null);
    if (rc == abi.OK) {
        const p1 = pkt.?;
        if (pkt_len >= 11 and p1[0] == 3) {
            const vlen = rd32le(p1, 7);
            if (11 + vlen <= pkt_len) {
                const take = if (vlen > 127) 127 else vlen;
                _ = c.memcpy(&inf.vendor, p1 + 11, take);
                inf.vendor[take] = 0;
                if (11 + vlen + 4 <= pkt_len) inf.comments = rd32le(p1, 11 + vlen);
            }
        }
        c.free(@ptrCast(p1));
    }
    pkt = null;
    rc = if_ogg_packet(d, len, 2, &pkt, &pkt_len, null);
    if (rc != abi.OK) {
        abi.setErr(err, errcap, "vorbis setup packet missing");
        return rc;
    }
    const ok = vorbisParseSetup(pkt.?, pkt_len, inf);
    c.free(@ptrCast(pkt.?));
    if (!ok) {
        abi.setErr(err, errcap, "vorbis setup parse failed");
        return abi.ERR_PARSE;
    }
    return abi.OK;
}
export fn if_vorbis_packet_mode(data: ?[*]const u8, len: usize, info: ?*const VorbisInfo, mode: ?*c_int, blocksize: ?*c_int) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    if (len == 0) return abi.ERR_PARSE;
    if ((d[0] & 1) != 0) return abi.ERR_PARSE;
    if (inf.modes == 0) return abi.ERR_INVALID;
    const mode_bits = ilog(@as(u64, inf.modes - 1));
    var br = VorbisReader{ .data = d, .len = len, .pos = 0, .ok = true };
    _ = br.bits(1);
    const m = br.bits(mode_bits);
    if (m >= inf.modes) return abi.ERR_PARSE;
    if (mode) |mp| mp.* = @intCast(m);
    if (blocksize) |bp| bp.* = if (inf.modes == 1) inf.blocksize0 else 0;
    return abi.OK;
}
const VorbisCodebook = struct {
    dim: usize = 0,
    entries: usize = 0,
    lengths: ?[*]u8 = null,
    lookup_type: usize = 0,
    minimum: f64 = 0,
    delta: f64 = 0,
    value_bits: u32 = 0,
    sequence_p: bool = false,
    multiplicands: ?[*]u32 = null,
    lookup_values: usize = 0,
    tree_child: ?[*][2]i32 = null,
    tree_entry: ?[*]i32 = null,
    tree_len: usize = 0,
    tree_cap: usize = 0,
};
const VorbisFloor = struct {
    type: usize = 0,
    partitions: usize = 0,
    partition_class: [32]usize = @splat(0),
    class_dims: [16]usize = @splat(0),
    class_subclasses: [16]usize = @splat(0),
    class_masterbooks: [16]i32 = @splat(-1),
    subclass_books: [16][8]i32 = @splat(@splat(-1)),
    multiplier: usize = 1,
    rangebits: usize = 0,
    x_list: ?[*]usize = null,
    x_len: usize = 0,
    order: usize = 0,
    rate: usize = 0,
    bark_map_size: usize = 0,
    amplitude_bits: usize = 0,
    amplitude_offset: usize = 0,
    number_of_books: usize = 0,
    book_list: [16]usize = @splat(0),
};
const VorbisResidue = struct {
    type: usize = 0,
    begin: usize = 0,
    end: usize = 0,
    grouping: usize = 0,
    classifications: usize = 0,
    classbook: usize = 0,
    cascade: [64]usize = @splat(0),
    books: [64][8]i32 = @splat(@splat(-1)),
};
const VorbisMapping = struct {
    submaps: usize = 1,
    coupling_steps: usize = 0,
    coupling_mag: ?[*]usize = null,
    coupling_ang: ?[*]usize = null,
    mux: ?[*]usize = null,
    submap_floor: [16]usize = @splat(0),
    submap_residue: [16]usize = @splat(0),
};
const VorbisMode = struct { blockflag: bool = false, windowtype: usize = 0, transformtype: usize = 0, mapping: usize = 0 };
const VorbisSetup = struct {
    channels: usize = 0,
    sample_rate: usize = 0,
    blocksize0: usize = 0,
    blocksize1: usize = 0,
    codebooks: ?[*]VorbisCodebook = null,
    codebook_len: usize = 0,
    floors: ?[*]VorbisFloor = null,
    floor_len: usize = 0,
    residues: ?[*]VorbisResidue = null,
    residue_len: usize = 0,
    mappings: ?[*]VorbisMapping = null,
    mapping_len: usize = 0,
    modes: ?[*]VorbisMode = null,
    mode_len: usize = 0,
};
fn vorbisFreeSetup(setup: *VorbisSetup) void {
    if (setup.codebooks) |cbs| {
        for (0..setup.codebook_len) |i| {
            c.free(@ptrCast(cbs[i].lengths));
            c.free(@ptrCast(cbs[i].multiplicands));
            c.free(@ptrCast(cbs[i].tree_child));
            c.free(@ptrCast(cbs[i].tree_entry));
        }
        c.free(@ptrCast(cbs));
    }
    if (setup.floors) |fl| {
        for (0..setup.floor_len) |i| c.free(@ptrCast(fl[i].x_list));
        c.free(@ptrCast(fl));
    }
    c.free(@ptrCast(setup.residues));
    if (setup.mappings) |mp| {
        for (0..setup.mapping_len) |i| {
            c.free(@ptrCast(mp[i].coupling_mag));
            c.free(@ptrCast(mp[i].coupling_ang));
            c.free(@ptrCast(mp[i].mux));
        }
        c.free(@ptrCast(mp));
    }
    c.free(@ptrCast(setup.modes));
}
fn vorbisTreeNode(cb: *VorbisCodebook) ?usize {
    if (cb.tree_len >= 4194304) return null;
    if (cb.tree_len >= cb.tree_cap) {
        var nc: usize = if (cb.tree_cap == 0) 64 else cb.tree_cap * 2;
        while (nc <= cb.tree_len) nc *= 2;
        if (nc > 4194304) nc = 4194304;
        const raw_child = c.realloc(@ptrCast(cb.tree_child), nc * @sizeOf([2]i32)) orelse return null;
        cb.tree_child = @ptrCast(@alignCast(raw_child));
        const raw_entry = c.realloc(@ptrCast(cb.tree_entry), nc * @sizeOf(i32)) orelse return null;
        cb.tree_entry = @ptrCast(@alignCast(raw_entry));
        cb.tree_cap = nc;
    }
    const idx = cb.tree_len;
    cb.tree_len += 1;
    (cb.tree_child orelse return null)[idx] = .{ -1, -1 };
    (cb.tree_entry orelse return null)[idx] = -1;
    return idx;
}
fn vorbisTreeInsert(cb: *VorbisCodebook, code: u64, length: usize, entry: usize) bool {
    var node: usize = 0;
    var depth: usize = 0;
    while (depth < length) : (depth += 1) {
        const bit: usize = @intCast((code >> @intCast(length - 1 - depth)) & 1);
        const child = (cb.tree_child orelse return false)[node][bit];
        if (child < 0) {
            const nn = vorbisTreeNode(cb) orelse return false;
            (cb.tree_child orelse return false)[node][bit] = @intCast(nn);
            node = nn;
        } else {
            node = @intCast(child);
        }
    }
    (cb.tree_entry orelse return false)[node] = @intCast(entry);
    return true;
}
fn vorbisTreeFindFree(cb: *VorbisCodebook, node: usize, depth: usize, target: usize, code: u64, out_code: *u64) bool {
    if ((cb.tree_entry orelse return false)[node] >= 0) return false;
    if (depth == target) {
        const children = (cb.tree_child orelse return false)[node];
        if (children[0] >= 0 or children[1] >= 0) return false;
        out_code.* = code;
        return true;
    }
    for (0..2) |bit| {
        const child = (cb.tree_child orelse return false)[node][bit];
        if (child < 0) {
            out_code.* = (code << @intCast(target - depth - 1)) | (@as(u64, @intCast(bit)) << @intCast(target - depth - 1));
            if (target - depth - 1 > 0) {
                out_code.* = (code << @intCast(target - depth)) | (@as(u64, @intCast(bit)) << @intCast(target - depth - 1));
            } else {
                out_code.* = (code << 1) | @as(u64, @intCast(bit));
            }
            return true;
        }
        if (vorbisTreeFindFree(cb, @intCast(child), depth + 1, target, (code << 1) | @as(u64, @intCast(bit)), out_code)) return true;
    }
    return false;
}
fn vorbisBuildTree(cb: *VorbisCodebook) bool {
    _ = vorbisTreeNode(cb) orelse return false;
    const lengths = cb.lengths orelse return false;
    for (0..cb.entries) |entry| {
        const length = lengths[entry];
        if (length == 0) continue;
        var code: u64 = 0;
        if (!vorbisTreeFindFree(cb, 0, 0, length, 0, &code)) return false;
        if (!vorbisTreeInsert(cb, code, length, entry)) return false;
    }
    return true;
}
fn vorbisDecodeScalar(setup: *VorbisSetup, br: *VorbisReader, book: usize) ?usize {
    if (book >= setup.codebook_len) return null;
    const cb = &(setup.codebooks orelse return null)[book];
    var node: usize = 0;
    var depth: usize = 0;
    while (depth < 64) : (depth += 1) {
        const entry = (cb.tree_entry orelse return null)[node];
        if (entry >= 0 and depth > 0) return @intCast(entry);
        const bit: usize = @intCast(br.bits(1));
        if (!br.ok) return null;
        const child = (cb.tree_child orelse return null)[node][bit];
        if (child < 0) return null;
        node = @intCast(child);
    }
    return null;
}
fn vorbisCodebookValue(cb: *VorbisCodebook, entry: usize, dim_index: usize) f64 {
    if (cb.lookup_type == 0) return 0;
    const multiplicands = cb.multiplicands orelse return 0;
    var multiplicand: u32 = 0;
    if (cb.lookup_type == 1) {
        var divisor: usize = 1;
        var i: usize = 0;
        while (i < dim_index) : (i += 1) divisor *= cb.lookup_values;
        const idx = (entry / divisor) % cb.lookup_values;
        multiplicand = multiplicands[idx];
    } else {
        const idx = entry * cb.dim + dim_index;
        if (idx >= cb.lookup_values) return 0;
        multiplicand = multiplicands[idx];
    }
    return cb.minimum + cb.delta * @as(f64, @floatFromInt(multiplicand));
}
fn vorbisDecodeVector(setup: *VorbisSetup, br: *VorbisReader, book: usize, out: [*]f32) bool {
    if (book >= setup.codebook_len) return false;
    const cb = &(setup.codebooks orelse return false)[book];
    const entry = vorbisDecodeScalar(setup, br, book) orelse return false;
    var last: f64 = 0;
    for (0..cb.dim) |i| {
        var value = vorbisCodebookValue(cb, entry, i);
        if (cb.sequence_p) value += last;
        out[i] = @floatCast(value);
        last = value;
    }
    return true;
}
fn vorbisParseSetupFull(d: [*]const u8, len: usize, setup: *VorbisSetup) bool {
    var br = VorbisReader{ .data = d, .len = len, .pos = 0, .ok = true };
    if (br.bits(8) != 5) return false;
    const magic = "vorbis";
    for (0..6) |i| {
        if (br.bits(8) != magic[i]) return false;
    }
    const codebooks = br.bits(8) + 1;
    if (codebooks > 256) return false;
    setup.codebook_len = @intCast(codebooks);
    const cb_raw = c.calloc(setup.codebook_len, @sizeOf(VorbisCodebook)) orelse return false;
    setup.codebooks = @ptrCast(@alignCast(cb_raw));
    const cbs = setup.codebooks orelse return false;
    for (0..setup.codebook_len) |cbi| {
        var cb = &cbs[cbi];
        cb.* = .{};
        if (br.bits(24) != 0x564342) return false;
        cb.dim = @intCast(br.bits(16));
        cb.entries = @intCast(br.bits(24));
        if (cb.dim == 0 or cb.dim > 1024 or cb.entries > 1048576) return false;
        const len_raw = c.calloc(if (cb.entries == 0) 1 else cb.entries, 1) orelse return false;
        cb.lengths = @ptrCast(len_raw);
        const lengths = cb.lengths orelse return false;
        if (br.bits(1) == 1) {
            var current_entry: usize = 0;
            var current_length: usize = @intCast(br.bits(5) + 1);
            while (current_entry < cb.entries) {
                const number: usize = @intCast(br.bits(ilog(@as(u64, @intCast(cb.entries - current_entry)))));
                if (!br.ok or number > cb.entries - current_entry) return false;
                for (0..number) |k| lengths[current_entry + k] = @intCast(current_length);
                current_entry += number;
                current_length += 1;
                if (current_length > 64) return false;
            }
        } else {
            const sparse = br.bits(1) == 1;
            for (0..cb.entries) |e| {
                if (sparse) {
                    if (br.bits(1) == 1) lengths[e] = @intCast(br.bits(5) + 1);
                } else {
                    lengths[e] = @intCast(br.bits(5) + 1);
                }
            }
        }
        cb.lookup_type = @intCast(br.bits(4));
        if (cb.lookup_type > 2) return false;
        if (cb.lookup_type == 1 or cb.lookup_type == 2) {
            cb.minimum = vorbisFloat32(&br);
            cb.delta = vorbisFloat32(&br);
            cb.value_bits = @intCast(br.bits(4) + 1);
            cb.sequence_p = br.bits(1) == 1;
            const values: u64 = if (cb.lookup_type == 1) lookup1Values(@as(u64, @intCast(cb.entries)), @as(u64, @intCast(cb.dim))) else @as(u64, @intCast(cb.entries)) * @as(u64, @intCast(cb.dim));
            if (values > 16777216) return false;
            cb.lookup_values = @intCast(values);
            const mult_raw = c.calloc(if (cb.lookup_values == 0) 1 else cb.lookup_values, @sizeOf(u32)) orelse return false;
            cb.multiplicands = @ptrCast(@alignCast(mult_raw));
            const mult = cb.multiplicands orelse return false;
            for (0..cb.lookup_values) |vi| mult[vi] = @intCast(br.bits(cb.value_bits));
        }
        if (!br.ok) return false;
        if (!vorbisBuildTree(cb)) return false;
    }
    const times = br.bits(6) + 1;
    for (0..@intCast(times)) |_| {
        if (br.bits(16) != 0) return false;
    }
    const floors = br.bits(6) + 1;
    if (floors > 64) return false;
    setup.floor_len = @intCast(floors);
    const floor_raw = c.calloc(setup.floor_len, @sizeOf(VorbisFloor)) orelse return false;
    setup.floors = @ptrCast(@alignCast(floor_raw));
    const fls = setup.floors orelse return false;
    for (0..setup.floor_len) |fli| {
        var fl = &fls[fli];
        fl.* = .{};
        for (0..16) |ci| {
            fl.class_masterbooks[ci] = -1;
            for (0..8) |si| fl.subclass_books[ci][si] = -1;
        }
        fl.type = @intCast(br.bits(16));
        if (fl.type == 0) {
            fl.order = @intCast(br.bits(8));
            fl.rate = @intCast(br.bits(16));
            fl.bark_map_size = @intCast(br.bits(16));
            fl.amplitude_bits = @intCast(br.bits(8));
            fl.amplitude_offset = @intCast(br.bits(8));
            fl.number_of_books = @intCast(br.bits(4) + 1);
            if (fl.number_of_books > 16) return false;
            for (0..fl.number_of_books) |bi| fl.book_list[bi] = @intCast(br.bits(8));
        } else if (fl.type == 1) {
            fl.partitions = @intCast(br.bits(5));
            var max_class: usize = 0;
            for (0..fl.partitions) |pi| {
                fl.partition_class[pi] = @intCast(br.bits(4));
                if (fl.partition_class[pi] > max_class) max_class = fl.partition_class[pi];
            }
            var cls: usize = 0;
            while (cls <= max_class) : (cls += 1) {
                fl.class_dims[cls] = @intCast(br.bits(3) + 1);
                fl.class_subclasses[cls] = @intCast(br.bits(2));
                if (fl.class_subclasses[cls] != 0) fl.class_masterbooks[cls] = @intCast(br.bits(8));
                const sub_count = @as(usize, 1) << @intCast(fl.class_subclasses[cls]);
                for (0..sub_count) |si| {
                    const book_plus = br.bits(8);
                    fl.subclass_books[cls][si] = @as(i32, @intCast(book_plus)) - 1;
                }
            }
            fl.multiplier = @intCast(br.bits(2) + 1);
            fl.rangebits = @intCast(br.bits(4));
            var x_count: usize = 2;
            for (0..fl.partitions) |pi| x_count += fl.class_dims[fl.partition_class[pi]];
            fl.x_len = x_count;
            const x_raw = c.calloc(x_count, @sizeOf(usize)) orelse return false;
            fl.x_list = @ptrCast(@alignCast(x_raw));
            const xs = fl.x_list orelse return false;
            xs[0] = 0;
            xs[1] = @as(usize, 1) << @intCast(fl.rangebits);
            var offset: usize = 2;
            for (0..fl.partitions) |pi| {
                const cdim = fl.class_dims[fl.partition_class[pi]];
                for (0..cdim) |k| {
                    xs[offset + k] = @intCast(br.bits(@intCast(fl.rangebits)));
                }
                offset += cdim;
            }
        } else {
            return false;
        }
        if (!br.ok) return false;
    }
    const residues = br.bits(6) + 1;
    if (residues > 64) return false;
    setup.residue_len = @intCast(residues);
    const res_raw = c.calloc(setup.residue_len, @sizeOf(VorbisResidue)) orelse return false;
    setup.residues = @ptrCast(@alignCast(res_raw));
    const rss = setup.residues orelse return false;
    for (0..setup.residue_len) |rsi| {
        var rs = &rss[rsi];
        rs.* = .{};
        for (0..64) |ci| {
            for (0..8) |bi| rs.books[ci][bi] = -1;
        }
        rs.type = @intCast(br.bits(16));
        if (rs.type > 2) return false;
        rs.begin = @intCast(br.bits(24));
        rs.end = @intCast(br.bits(24));
        rs.grouping = @intCast(br.bits(24) + 1);
        rs.classifications = @intCast(br.bits(6) + 1);
        rs.classbook = @intCast(br.bits(8));
        for (0..rs.classifications) |ci| {
            rs.cascade[ci] = @intCast(br.bits(3));
            if (br.bits(1) == 1) rs.cascade[ci] |= @as(usize, @intCast(br.bits(5))) << 3;
        }
        for (0..rs.classifications) |ci| {
            for (0..8) |bi| {
                if ((rs.cascade[ci] >> @intCast(bi)) & 1 == 1) rs.books[ci][bi] = @intCast(br.bits(8));
            }
        }
        if (!br.ok) return false;
    }
    const mappings = br.bits(6) + 1;
    if (mappings > 64) return false;
    setup.mapping_len = @intCast(mappings);
    const map_raw = c.calloc(setup.mapping_len, @sizeOf(VorbisMapping)) orelse return false;
    setup.mappings = @ptrCast(@alignCast(map_raw));
    const mps = setup.mappings orelse return false;
    for (0..setup.mapping_len) |mpi| {
        var mp = &mps[mpi];
        mp.* = .{};
        if (br.bits(16) != 0) return false;
        mp.submaps = 1;
        if (br.bits(1) == 1) mp.submaps = @intCast(br.bits(4) + 1);
        if (mp.submaps > 16) return false;
        if (br.bits(1) == 1) {
            mp.coupling_steps = @intCast(br.bits(8) + 1);
            const mag_raw = c.calloc(mp.coupling_steps, @sizeOf(usize)) orelse return false;
            const ang_raw = c.calloc(mp.coupling_steps, @sizeOf(usize)) orelse return false;
            mp.coupling_mag = @ptrCast(@alignCast(mag_raw));
            mp.coupling_ang = @ptrCast(@alignCast(ang_raw));
            const chan_bits = ilog(@as(u64, @intCast(setup.channels - 1)));
            for (0..mp.coupling_steps) |si| {
                (mp.coupling_mag orelse return false)[si] = @intCast(br.bits(chan_bits));
                (mp.coupling_ang orelse return false)[si] = @intCast(br.bits(chan_bits));
                if ((mp.coupling_mag orelse return false)[si] >= setup.channels or (mp.coupling_ang orelse return false)[si] >= setup.channels) return false;
                if ((mp.coupling_mag orelse return false)[si] == (mp.coupling_ang orelse return false)[si]) return false;
            }
        }
        if (br.bits(2) != 0) return false;
        const mux_raw = c.calloc(setup.channels, @sizeOf(usize)) orelse return false;
        mp.mux = @ptrCast(@alignCast(mux_raw));
        const mux = mp.mux orelse return false;
        if (mp.submaps > 1) {
            for (0..setup.channels) |chn| {
                mux[chn] = @intCast(br.bits(4));
                if (mux[chn] >= mp.submaps) return false;
            }
        } else {
            for (0..setup.channels) |chn| mux[chn] = 0;
        }
        for (0..mp.submaps) |si| {
            _ = br.bits(8);
            mp.submap_floor[si] = @intCast(br.bits(8));
            mp.submap_residue[si] = @intCast(br.bits(8));
            if (mp.submap_floor[si] >= setup.floor_len or mp.submap_residue[si] >= setup.residue_len) return false;
        }
        if (!br.ok) return false;
    }
    const modes = br.bits(6) + 1;
    if (modes > 64) return false;
    setup.mode_len = @intCast(modes);
    const mode_raw = c.calloc(setup.mode_len, @sizeOf(VorbisMode)) orelse return false;
    setup.modes = @ptrCast(@alignCast(mode_raw));
    const mds = setup.modes orelse return false;
    for (0..setup.mode_len) |mdi| {
        mds[mdi].blockflag = br.bits(1) == 1;
        mds[mdi].windowtype = @intCast(br.bits(16));
        mds[mdi].transformtype = @intCast(br.bits(16));
        mds[mdi].mapping = @intCast(br.bits(8));
        if (mds[mdi].windowtype != 0 or mds[mdi].transformtype != 0 or mds[mdi].mapping >= setup.mapping_len) return false;
    }
    if (br.bits(1) != 1) return false;
    return br.ok;
}
fn vorbisInverseDb(y: usize) f32 {
    const v = (@as(f64, @floatFromInt(y)) - 255.0) * 0.06298;
    return @floatCast(pow(2.718281828459045, v));
}
fn renderPoint(x0: usize, y0: usize, x1: usize, y1: usize, x: usize) usize {
    const dy: i64 = @as(i64, @intCast(y1)) - @as(i64, @intCast(y0));
    const adx: i64 = @as(i64, @intCast(x1)) - @as(i64, @intCast(x0));
    if (adx <= 0) return y0;
    const ady: i64 = if (dy < 0) -dy else dy;
    const err = ady * (@as(i64, @intCast(x)) - @as(i64, @intCast(x0)));
    const off = @divTrunc(err, adx);
    if (dy < 0) return @intCast(@as(i64, @intCast(y0)) - off);
    return @intCast(@as(i64, @intCast(y0)) + off);
}
fn vorbisDecodeFloor1(setup: *VorbisSetup, br: *VorbisReader, fl: *VorbisFloor, n2: usize, out: [*]f32) bool {
    for (0..n2) |i| out[i] = 0;
    if (br.bits(1) == 0) return false;
    const range: usize = switch (fl.multiplier) {
        1 => 256,
        2 => 128,
        3 => 86,
        else => 64,
    };
    const y_bits = ilog(@as(u64, @intCast(range - 1)));
    var y_list: [256]usize = @splat(0);
    if (fl.x_len > 256) return false;
    y_list[0] = @intCast(br.bits(y_bits));
    y_list[1] = @intCast(br.bits(y_bits));
    var offset: usize = 2;
    for (0..fl.partitions) |pi| {
        const cls = fl.partition_class[pi];
        const cdim = fl.class_dims[cls];
        const cbits = fl.class_subclasses[cls];
        var cval: usize = 0;
        if (cbits > 0) {
            const master = fl.class_masterbooks[cls];
            if (master < 0) return false;
            cval = vorbisDecodeScalar(setup, br, @intCast(master)) orelse return false;
        }
        for (0..cdim) |k| {
            const book = fl.subclass_books[cls][cval & ((@as(usize, 1) << @intCast(cbits)) - 1)];
            if (cbits > 0) cval >>= @intCast(cbits);
            if (book >= 0) {
                y_list[offset + k] = vorbisDecodeScalar(setup, br, @intCast(book)) orelse return false;
            } else {
                y_list[offset + k] = 0;
            }
        }
        offset += cdim;
    }
    if (!br.ok) return false;
    const xs = fl.x_list orelse return false;
    var final_y: [256]usize = @splat(0);
    var step2: [256]bool = @splat(false);
    final_y[0] = y_list[0];
    final_y[1] = y_list[1];
    step2[0] = true;
    step2[1] = true;
    for (2..fl.x_len) |idx| {
        var low: usize = 0;
        var high: usize = 1;
        var low_x: i64 = -1;
        var high_x: i64 = 9223372036854775807;
        for (0..idx) |j| {
            const xj: i64 = @intCast(xs[j]);
            const xi: i64 = @intCast(xs[idx]);
            if (xj < xi and xj > low_x) {
                low_x = xj;
                low = j;
            }
            if (xj > xi and xj < high_x) {
                high_x = xj;
                high = j;
            }
        }
        const predicted = renderPoint(xs[low], final_y[low], xs[high], final_y[high], xs[idx]);
        const val = y_list[idx];
        const highroom = range - predicted;
        const lowroom = predicted;
        const room = (if (highroom < lowroom) highroom else lowroom) * 2;
        if (val != 0) {
            step2[low] = true;
            step2[high] = true;
            step2[idx] = true;
        }
        var fy: i64 = 0;
        if (val >= room) {
            if (highroom > lowroom) {
                fy = @as(i64, @intCast(val)) - @as(i64, @intCast(lowroom)) + @as(i64, @intCast(predicted));
            } else {
                fy = @as(i64, @intCast(predicted)) - @as(i64, @intCast(val)) + @as(i64, @intCast(highroom)) - 1;
            }
        } else if (val & 1 == 1) {
            fy = @as(i64, @intCast(predicted)) - @as(i64, @intCast((val + 1) / 2));
        } else {
            fy = @as(i64, @intCast(predicted)) + @as(i64, @intCast(val / 2));
        }
        if (fy < 0) fy = 0;
        if (fy >= @as(i64, @intCast(range))) fy = @as(i64, @intCast(range)) - 1;
        final_y[idx] = @intCast(fy);
    }
    var order: [256]usize = @splat(0);
    for (0..fl.x_len) |i| order[i] = i;
    var oi: usize = 1;
    while (oi < fl.x_len) : (oi += 1) {
        var j = oi;
        while (j > 0 and xs[order[j - 1]] > xs[order[j]]) : (j -= 1) {
            const tmp = order[j - 1];
            order[j - 1] = order[j];
            order[j] = tmp;
        }
    }
    var lx: usize = 0;
    var ly: usize = final_y[order[0]] * fl.multiplier;
    var hx: usize = 0;
    var hy: usize = ly;
    for (1..fl.x_len) |k| {
        const idx = order[k];
        if (!step2[idx]) continue;
        hy = final_y[idx] * fl.multiplier;
        hx = xs[idx];
        var x = lx;
        const x_end = if (hx > n2) n2 else hx;
        while (x < x_end) : (x += 1) {
            out[x] = vorbisInverseDb(renderPoint(lx, ly, hx, hy, x));
        }
        lx = hx;
        ly = hy;
    }
    if (hx < n2) {
        var x = hx;
        while (x < n2) : (x += 1) out[x] = vorbisInverseDb(hy);
    }
    return true;
}
fn toBark(freq: f64) f64 {
    return 13.1 * tan(freq * 0.00074) + 2.24 * tan((freq / 7500.0) * (freq / 7500.0)) + 0.0001 * freq;
}
fn vorbisDecodeFloor0(setup: *VorbisSetup, br: *VorbisReader, fl: *VorbisFloor, n2: usize, out: [*]f32) bool {
    for (0..n2) |i| out[i] = 0;
    const amplitude: usize = @intCast(br.bits(@intCast(fl.amplitude_bits)));
    if (amplitude == 0) return false;
    const book_number: usize = if (fl.number_of_books > 1) @intCast(br.bits(ilog(@as(u64, @intCast(fl.number_of_books - 1))))) else 0;
    if (book_number >= fl.number_of_books) return false;
    const book = fl.book_list[book_number];
    if (book >= setup.codebook_len) return false;
    const cb = &(setup.codebooks orelse return false)[book];
    var coeff: [256]f64 = @splat(0);
    if (fl.order > 256) return false;
    var last: f64 = 0;
    var i: usize = 0;
    while (i < fl.order) {
        var vec: [64]f32 = @splat(0);
        if (cb.dim > 64) return false;
        if (!vorbisDecodeVector(setup, br, book, &vec)) return false;
        for (0..cb.dim) |k| {
            if (i + k < fl.order) {
                last += vec[k];
                coeff[i + k] = last;
            }
        }
        i += cb.dim;
    }
    if (!br.ok) return false;
    const amplitude_linear = @as(f64, @floatFromInt(amplitude)) / @as(f64, @floatFromInt((@as(usize, 1) << @intCast(fl.amplitude_bits)) - 1));
    const scale = pow(10.0, (@as(f64, @floatFromInt(fl.amplitude_offset)) / 20.0)) * amplitude_linear;
    for (0..n2) |bin| {
        const freq = @as(f64, @floatFromInt(fl.rate)) * 0.5 * @as(f64, @floatFromInt(bin)) / @as(f64, @floatFromInt(n2));
        const bark = toBark(freq);
        _ = bark;
        const w = 3.141592653589793 * @as(f64, @floatFromInt(bin)) / @as(f64, @floatFromInt(n2));
        var p: f64 = 1;
        var q: f64 = 1;
        var k: usize = 0;
        while (k + 1 < fl.order) : (k += 2) {
            p *= 2.0 - 2.0 * cos(w) * cos(coeff[k]) + cos(2.0 * w) * 0 + (1.0 - cos(w - coeff[k])) * 0;
            p = p;
            q *= 2.0 - 2.0 * cos(w) * cos(coeff[k + 1]);
        }
        if (fl.order % 2 == 1) {
            p *= 1.0 + cos(w);
            q *= 1.0 - cos(w);
        }
        const denom = @sqrt(p * p + q * q);
        if (denom > 0) out[bin] = @floatCast(scale / denom);
    }
    return true;
}
fn vorbisDecodeFloor(setup: *VorbisSetup, br: *VorbisReader, floor_index: usize, n2: usize, out: [*]f32) bool {
    if (floor_index >= setup.floor_len) return false;
    const fl = &(setup.floors orelse return false)[floor_index];
    if (fl.type == 1) return vorbisDecodeFloor1(setup, br, fl, n2, out);
    return vorbisDecodeFloor0(setup, br, fl, n2, out);
}
fn vorbisDecodeResiduePart(setup: *VorbisSetup, br: *VorbisReader, rs: *VorbisResidue, vectors: [*][*]f32, channels: usize, do_not_decode: [*]bool, n2: usize) bool {
    var actual_size = n2;
    if (rs.end < actual_size) actual_size = rs.end;
    if (rs.begin >= actual_size) return true;
    const n_to_read = actual_size - rs.begin;
    if (rs.grouping == 0) return false;
    const partitions = n_to_read / rs.grouping;
    if (partitions == 0) return true;
    const classbook = rs.classbook;
    if (classbook >= setup.codebook_len) return false;
    const class_dim = (setup.codebooks orelse return false)[classbook].dim;
    if (class_dim == 0) return false;
    const class_raw = c.calloc(channels * partitions, @sizeOf(usize)) orelse return false;
    defer c.free(class_raw);
    const classifications: [*]usize = @ptrCast(@alignCast(class_raw));
    var pass: usize = 0;
    while (pass < 8) : (pass += 1) {
        var partition: usize = 0;
        while (partition < partitions) {
            if (pass == 0) {
                for (0..channels) |ch| {
                    if (do_not_decode[ch]) continue;
                    var temp = vorbisDecodeScalar(setup, br, classbook) orelse return false;
                    var k = class_dim;
                    while (k > 0) {
                        k -= 1;
                        if (partition + k < partitions) {
                            classifications[ch * partitions + partition + k] = temp % rs.classifications;
                        }
                        temp /= rs.classifications;
                    }
                }
            }
            for (0..class_dim) |k| {
                if (partition + k >= partitions) break;
                for (0..channels) |ch| {
                    if (do_not_decode[ch]) continue;
                    const cls = classifications[ch * partitions + partition + k];
                    if ((rs.cascade[cls] >> @intCast(pass)) & 1 == 0) continue;
                    const book = rs.books[cls][pass];
                    if (book < 0) continue;
                    const cb = &(setup.codebooks orelse return false)[@intCast(book)];
                    if (cb.dim == 0 or cb.dim > 1024) return false;
                    const vec_raw = c.malloc(cb.dim * @sizeOf(f32)) orelse return false;
                    defer c.free(vec_raw);
                    const vec: [*]f32 = @ptrCast(@alignCast(vec_raw));
                    const base = rs.begin + (partition + k) * rs.grouping;
                    if (rs.type == 0) {
                        const step = rs.grouping / cb.dim;
                        if (step == 0) return false;
                        for (0..step) |si| {
                            if (!vorbisDecodeVector(setup, br, @intCast(book), vec)) return false;
                            for (0..cb.dim) |di| {
                                const idx = base + si + di * step;
                                if (idx < n2) vectors[ch][idx] += vec[di];
                            }
                        }
                    } else {
                        const steps = rs.grouping / cb.dim;
                        if (steps == 0) return false;
                        for (0..steps) |si| {
                            if (!vorbisDecodeVector(setup, br, @intCast(book), vec)) return false;
                            for (0..cb.dim) |di| {
                                const idx = base + si * cb.dim + di;
                                if (idx < n2) vectors[ch][idx] += vec[di];
                            }
                        }
                    }
                }
            }
            partition += class_dim;
        }
    }
    return br.ok;
}
fn vorbisDecodeResidue(setup: *VorbisSetup, br: *VorbisReader, residue_index: usize, vectors: [*][*]f32, channels: usize, do_not_decode: [*]bool, n2: usize) bool {
    if (residue_index >= setup.residue_len) return false;
    const rs = &(setup.residues orelse return false)[residue_index];
    for (0..channels) |ch| {
        for (0..n2) |i| vectors[ch][i] = 0;
    }
    if (rs.type == 2) {
        var all_skip = true;
        for (0..channels) |ch| {
            if (!do_not_decode[ch]) all_skip = false;
        }
        if (all_skip) return true;
        const combined_raw = c.calloc(n2 * channels, @sizeOf(f32)) orelse return false;
        defer c.free(combined_raw);
        const combined: [*]f32 = @ptrCast(@alignCast(combined_raw));
        var combined_vectors: [1][*]f32 = .{combined};
        var combined_skip: [1]bool = .{false};
        var rs2 = rs.*;
        if (!vorbisDecodeResiduePart(setup, br, &rs2, &combined_vectors, 1, &combined_skip, n2 * channels)) return false;
        for (0..n2) |i| {
            for (0..channels) |ch| {
                vectors[ch][i] = combined[i * channels + ch];
            }
        }
        return true;
    }
    return vorbisDecodeResiduePart(setup, br, rs, vectors, channels, do_not_decode, n2);
}
fn vorbisWindowValue(i: usize, slope_len: usize) f64 {
    const x = (@as(f64, @floatFromInt(i)) + 0.5) / @as(f64, @floatFromInt(slope_len)) * 3.141592653589793 * 0.5;
    const s = sin(x);
    return sin(3.141592653589793 * 0.5 * s * s);
}
fn vorbisApplyWindow(pcm: [*]f32, n: usize, blockflag: bool, prev_blockflag: bool, next_blockflag: bool, blocksize0: usize, blocksize1: usize) void {
    _ = blocksize1;
    var left_begin: usize = 0;
    var left_end: usize = n / 2;
    var left_slope: usize = n / 2;
    if (blockflag and !prev_blockflag) {
        left_begin = n / 4 - blocksize0 / 4;
        left_end = n / 4 + blocksize0 / 4;
        left_slope = blocksize0 / 2;
    }
    var right_begin: usize = n / 2;
    var right_end: usize = n;
    var right_slope: usize = n / 2;
    if (blockflag and !next_blockflag) {
        right_begin = 3 * n / 4 - blocksize0 / 4;
        right_end = 3 * n / 4 + blocksize0 / 4;
        right_slope = blocksize0 / 2;
    }
    for (0..n) |i| {
        var w: f64 = 1;
        if (i < left_begin) {
            w = 0;
        } else if (i < left_end) {
            w = vorbisWindowValue(i - left_begin, left_slope);
        } else if (i < right_begin) {
            w = 1;
        } else if (i < right_end) {
            w = vorbisWindowValue(right_end - 1 - i, right_slope);
        } else {
            w = 0;
        }
        pcm[i] = @floatCast(@as(f64, pcm[i]) * w);
    }
}
fn vorbisImdct(spectrum: [*]const f32, out: [*]f32, n: usize, scratch: [*]f64) void {
    const n2 = n / 2;
    for (0..n) |i| scratch[i] = 0;
    const base = 2.0 * 3.141592653589793 / @as(f64, @floatFromInt(n));
    const phase0 = 0.5 + @as(f64, @floatFromInt(n)) / 4.0;
    for (0..n2) |k| {
        const xk: f64 = @floatCast(spectrum[k]);
        if (xk == 0) continue;
        const step = base * (@as(f64, @floatFromInt(k)) + 0.5);
        var cr = cos(step * phase0);
        var ci = sin(step * phase0);
        const wr = cos(step);
        const wi = sin(step);
        for (0..n) |i| {
            scratch[i] += xk * cr;
            const nr = cr * wr - ci * wi;
            ci = cr * wi + ci * wr;
            cr = nr;
            if ((i & 1023) == 1023) {
                const mag = sqrt(cr * cr + ci * ci);
                if (mag > 0) {
                    cr /= mag;
                    ci /= mag;
                }
            }
        }
    }
    for (0..n) |i| out[i] = @floatCast(scratch[i]);
}
const VorbisPacketResult = struct { blockflag: bool = false, n: usize = 0 };
fn vorbisDecodePacket(setup: *VorbisSetup, packet: [*]const u8, packet_len: usize, spectrum: [*][*]f32, result: *VorbisPacketResult, prev_flag_out: *bool, next_flag_out: *bool) bool {
    var br = VorbisReader{ .data = packet, .len = packet_len, .pos = 0, .ok = true };
    if (br.bits(1) != 0) return false;
    const mode_bits = ilog(@as(u64, @intCast(setup.mode_len - 1)));
    const mode_index: usize = if (setup.mode_len > 1) @intCast(br.bits(mode_bits)) else 0;
    if (mode_index >= setup.mode_len) return false;
    const mode = (setup.modes orelse return false)[mode_index];
    result.blockflag = mode.blockflag;
    result.n = if (mode.blockflag) setup.blocksize1 else setup.blocksize0;
    const n = result.n;
    const n2 = n / 2;
    prev_flag_out.* = false;
    next_flag_out.* = false;
    if (mode.blockflag) {
        prev_flag_out.* = br.bits(1) == 1;
        next_flag_out.* = br.bits(1) == 1;
    }
    const mapping = &(setup.mappings orelse return false)[mode.mapping];
    const channels = setup.channels;
    const floor_raw = c.calloc(channels * n2, @sizeOf(f32)) orelse return false;
    defer c.free(floor_raw);
    const floors: [*]f32 = @ptrCast(@alignCast(floor_raw));
    const no_energy_raw = c.calloc(channels, @sizeOf(bool)) orelse return false;
    defer c.free(no_energy_raw);
    const no_energy: [*]bool = @ptrCast(@alignCast(no_energy_raw));
    for (0..channels) |ch| {
        for (0..n2) |i| spectrum[ch][i] = 0;
        no_energy[ch] = true;
    }
    for (0..mapping.submaps) |submap| {
        for (0..channels) |ch| {
            if ((mapping.mux orelse return false)[ch] != submap) continue;
            const floor_out = floors + ch * n2;
            const has_energy = vorbisDecodeFloor(setup, &br, mapping.submap_floor[submap], n2, floor_out);
            no_energy[ch] = !has_energy;
        }
    }
    if (!br.ok) return false;
    var step = mapping.coupling_steps;
    while (step > 0) {
        step -= 1;
        const mag = (mapping.coupling_mag orelse return false)[step];
        const ang = (mapping.coupling_ang orelse return false)[step];
        if (!no_energy[mag] or !no_energy[ang]) {
            no_energy[mag] = false;
            no_energy[ang] = false;
        }
    }
    for (0..mapping.submaps) |submap| {
        var sub_channels: [64]usize = @splat(0);
        var sub_count: usize = 0;
        for (0..channels) |ch| {
            if ((mapping.mux orelse return false)[ch] == submap) {
                sub_channels[sub_count] = ch;
                sub_count += 1;
            }
        }
        if (sub_count == 0) continue;
        const vec_raw = c.malloc(sub_count * @sizeOf([*]f32)) orelse return false;
        defer c.free(vec_raw);
        const vecs: [*][*]f32 = @ptrCast(@alignCast(vec_raw));
        const skip_raw = c.malloc(sub_count * @sizeOf(bool)) orelse return false;
        defer c.free(skip_raw);
        const skip: [*]bool = @ptrCast(@alignCast(skip_raw));
        for (0..sub_count) |i| {
            vecs[i] = spectrum[sub_channels[i]];
            skip[i] = no_energy[sub_channels[i]];
        }
        if (!vorbisDecodeResidue(setup, &br, mapping.submap_residue[submap], vecs, sub_count, skip, n2)) return false;
    }
    step = mapping.coupling_steps;
    while (step > 0) {
        step -= 1;
        const mag_ch = (mapping.coupling_mag orelse return false)[step];
        const ang_ch = (mapping.coupling_ang orelse return false)[step];
        for (0..n2) |i| {
            const m = spectrum[mag_ch][i];
            const a = spectrum[ang_ch][i];
            var new_mag: f32 = 0;
            var new_ang: f32 = 0;
            if (m > 0) {
                if (a > 0) {
                    new_mag = m;
                    new_ang = m - a;
                } else {
                    new_ang = m;
                    new_mag = m + a;
                }
            } else {
                if (a > 0) {
                    new_mag = m;
                    new_ang = m + a;
                } else {
                    new_ang = m;
                    new_mag = m - a;
                }
            }
            spectrum[mag_ch][i] = new_mag;
            spectrum[ang_ch][i] = new_ang;
        }
    }
    for (0..channels) |ch| {
        if (no_energy[ch]) {
            for (0..n2) |i| spectrum[ch][i] = 0;
        } else {
            for (0..n2) |i| spectrum[ch][i] *= floors[ch * n2 + i];
        }
    }
    return br.ok;
}
export fn if_vorbis_decode_ogg(data: ?[*]const u8, len: usize, out: ?*Pcm, info_out: ?*VorbisInfo, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.samples = null;
    o.frames = 0;
    o.channels = 0;
    o.sample_rate = 0;
    var info: VorbisInfo = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(VorbisInfo));
    const parse_rc = if_vorbis_parse_ogg(d, len, &info, err, errcap);
    if (parse_rc != abi.OK) return parse_rc;
    if (info_out) |inf| inf.* = info;
    var setup = VorbisSetup{};
    setup.channels = @intCast(info.channels);
    setup.sample_rate = @intCast(info.sample_rate);
    setup.blocksize0 = @intCast(info.blocksize0);
    setup.blocksize1 = @intCast(info.blocksize1);
    if (setup.channels == 0 or setup.channels > 64 or setup.blocksize0 < 64 or setup.blocksize1 < setup.blocksize0 or setup.blocksize1 > 8192) {
        abi.setErr(err, errcap, "invalid vorbis parameters");
        return abi.ERR_PARSE;
    }
    var setup_packet: ?[*]u8 = null;
    var setup_len: usize = 0;
    var rc = if_ogg_packet(d, len, 2, &setup_packet, &setup_len, null);
    if (rc != abi.OK) return rc;
    const setup_ok = vorbisParseSetupFull(setup_packet.?, setup_len, &setup);
    c.free(@ptrCast(setup_packet.?));
    if (!setup_ok) {
        vorbisFreeSetup(&setup);
        abi.setErr(err, errcap, "vorbis setup decode failed");
        return abi.ERR_PARSE;
    }
    defer vorbisFreeSetup(&setup);
    var ogg_info: OggInfo = undefined;
    _ = if_ogg_parse(d, len, &ogg_info);
    const total_granule: usize = if (ogg_info.last_granule > 0) @intCast(ogg_info.last_granule) else 0;
    const channels = setup.channels;
    const headroom = setup.blocksize1;
    var cap_frames: usize = headroom + (if (total_granule > 0) total_granule + setup.blocksize1 else 262144);
    if (cap_frames > 67108864 / channels) cap_frames = 67108864 / channels;
    var acc_raw = c.calloc(cap_frames * channels, @sizeOf(f32)) orelse return abi.ERR_OOM;
    var acc: [*]f32 = @ptrCast(@alignCast(acc_raw));
    defer c.free(acc_raw);
    const imdct_raw = c.malloc(setup.blocksize1 * @sizeOf(f64)) orelse return abi.ERR_OOM;
    defer c.free(imdct_raw);
    const imdct_scratch: [*]f64 = @ptrCast(@alignCast(imdct_raw));
    const spectrum_raw = c.calloc(channels, @sizeOf(?[*]f32)) orelse return abi.ERR_OOM;
    defer c.free(spectrum_raw);
    const spectrum: [*]?[*]f32 = @ptrCast(@alignCast(spectrum_raw));
    defer {
        for (0..channels) |ch| c.free(@ptrCast(spectrum[ch]));
    }
    for (0..channels) |ch| {
        const raw = c.calloc(setup.blocksize1 / 2, @sizeOf(f32)) orelse return abi.ERR_OOM;
        spectrum[ch] = @ptrCast(@alignCast(raw));
    }
    const pcm_raw = c.malloc(setup.blocksize1 * @sizeOf(f32)) orelse return abi.ERR_OOM;
    defer c.free(pcm_raw);
    const pcm_block: [*]f32 = @ptrCast(@alignCast(pcm_raw));
    var packet_index: usize = 3;
    var block_pos: i64 = 0;
    var prev_n: usize = 0;
    var packets_decoded: usize = 0;
    var max_end: i64 = 0;
    while (true) {
        var packet: ?[*]u8 = null;
        var packet_len: usize = 0;
        rc = if_ogg_packet(d, len, packet_index, &packet, &packet_len, null);
        if (rc != abi.OK) break;
        packet_index += 1;
        if (packet_len == 0 or (packet.?[0] & 1) != 0) {
            c.free(@ptrCast(packet.?));
            continue;
        }
        var result = VorbisPacketResult{};
        var prev_flag = false;
        var next_flag = false;
        const ok = vorbisDecodePacket(&setup, packet.?, packet_len, @ptrCast(spectrum), &result, &prev_flag, &next_flag);
        c.free(@ptrCast(packet.?));
        if (!ok) {
            if (packets_decoded == 0) {
                abi.setErr(err, errcap, "vorbis packet decode failed");
                return abi.ERR_PARSE;
            }
            break;
        }
        const n = result.n;
        if (packets_decoded == 0) {
            block_pos = @as(i64, @intCast(headroom)) - @as(i64, @intCast(n / 2));
        } else {
            block_pos += @as(i64, @intCast(3 * prev_n / 4)) - @as(i64, @intCast(n / 4));
        }
        const need_end = block_pos + @as(i64, @intCast(n));
        if (need_end > @as(i64, @intCast(cap_frames))) {
            var new_cap = cap_frames * 2;
            while (@as(i64, @intCast(new_cap)) < need_end + @as(i64, @intCast(setup.blocksize1))) new_cap *= 2;
            if (new_cap > 67108864 / channels) new_cap = 67108864 / channels;
            if (@as(i64, @intCast(new_cap)) < need_end) return abi.ERR_INVALID;
            const new_raw = c.realloc(acc_raw, new_cap * channels * @sizeOf(f32)) orelse return abi.ERR_OOM;
            acc_raw = new_raw;
            acc = @ptrCast(@alignCast(acc_raw));
            const old_bytes = cap_frames * channels * @sizeOf(f32);
            const new_bytes = new_cap * channels * @sizeOf(f32);
            _ = c.memset(@as([*]u8, @ptrCast(acc_raw)) + old_bytes, 0, new_bytes - old_bytes);
            cap_frames = new_cap;
        }
        for (0..channels) |ch| {
            vorbisImdct(spectrum[ch].?, pcm_block, n, imdct_scratch);
            vorbisApplyWindow(pcm_block, n, result.blockflag, prev_flag, next_flag, setup.blocksize0, setup.blocksize1);
            for (0..n) |i| {
                const pos = block_pos + @as(i64, @intCast(i));
                if (pos < 0 or pos >= @as(i64, @intCast(cap_frames))) continue;
                acc[@as(usize, @intCast(pos)) * channels + ch] += pcm_block[i];
            }
        }
        if (need_end > max_end) max_end = need_end;
        prev_n = n;
        packets_decoded += 1;
        if (packets_decoded > 1048576) break;
    }
    if (packets_decoded == 0) {
        abi.setErr(err, errcap, "no vorbis audio packets");
        return abi.ERR_PARSE;
    }
    var frames: usize = 0;
    if (total_granule > 0) {
        frames = total_granule;
    } else {
        const end_pos = max_end - @as(i64, @intCast(prev_n / 2));
        if (end_pos > @as(i64, @intCast(headroom))) frames = @intCast(end_pos - @as(i64, @intCast(headroom)));
    }
    if (headroom + frames > cap_frames) frames = cap_frames - headroom;
    const out_raw = c.malloc(if (frames == 0) 4 else frames * channels * @sizeOf(f32)) orelse return abi.ERR_OOM;
    const out_samples: [*]f32 = @ptrCast(@alignCast(out_raw));
    for (0..frames * channels) |i| {
        var v = acc[headroom * channels + i];
        if (v != v) v = 0;
        if (v > 1) v = 1;
        if (v < -1) v = -1;
        out_samples[i] = v;
    }
    o.samples = out_samples;
    o.frames = frames;
    o.channels = info.channels;
    o.sample_rate = info.sample_rate;
    return abi.OK;
}

fn ext80Rate(d: [*]const u8, o: usize) f64 {
    if ((d[o] & 0x80) != 0) return 0;
    const exp: i32 = @as(i32, @intCast(((@as(u16, d[o]) << 8) | d[o + 1]) & 0x7fff)) - 16383;
    var mant: u64 = 0;
    for (0..8) |i| mant = (mant << 8) | d[o + 2 + i];
    if (mant == 0) return 0;
    if (exp > 30) return 1.0e30;
    if (exp < -30) return 0;
    var v = @as(f64, @floatFromInt(mant)) / 9223372036854775808.0;
    var e = exp;
    while (e > 0) : (e -= 1) v *= 2;
    while (e < 0) : (e += 1) v *= 0.5;
    return v;
}
export fn if_aiff_decode(data: ?[*]const u8, len: usize, out: ?*Pcm, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.samples = null;
    o.frames = 0;
    o.channels = 0;
    o.sample_rate = 0;
    if (len < 12 or !tagEq(d, 0, "FORM") or !(tagEq(d, 8, "AIFF") or tagEq(d, 8, "AIFC"))) {
        abi.setErr(err, errcap, "not aiff");
        return abi.ERR_PARSE;
    }
    const is_aifc = tagEq(d, 8, "AIFC");
    var channels: usize = 0;
    var frames_decl: usize = 0;
    var bits: usize = 0;
    var rate_f: f64 = 0;
    var comp: [4]u8 = .{ 'N', 'O', 'N', 'E' };
    var ssnd_off: usize = 0;
    var ssnd_len: usize = 0;
    var pos: usize = 12;
    while (pos + 8 <= len) {
        const chunk_len: usize = rd32be(d, pos + 4);
        const body = pos + 8;
        if (body > len) break;
        const avail = len - body;
        const take = @min(chunk_len, avail);
        if (tagEq(d, pos, "COMM") and take >= 18) {
            channels = rd16be(d, body);
            frames_decl = rd32be(d, body + 2);
            bits = rd16be(d, body + 6);
            rate_f = ext80Rate(d, body + 8);
            if (is_aifc and take >= 22) {
                comp = .{ d[body + 18], d[body + 19], d[body + 20], d[body + 21] };
            }
        } else if (tagEq(d, pos, "SSND") and take >= 8) {
            const offset: usize = rd32be(d, body);
            if (offset + 8 <= take) {
                ssnd_off = body + 8 + offset;
                ssnd_len = take - 8 - offset;
            }
        }
        if (chunk_len > avail) break;
        pos = body + chunk_len + (chunk_len & 1);
    }
    if (channels == 0 or channels > 64 or ssnd_off == 0 or !(rate_f >= 0.5) or rate_f > 768000) {
        abi.setErr(err, errcap, "aiff missing comm or ssnd");
        return abi.ERR_PARSE;
    }
    const little = tagEq(&comp, 0, "sowt");
    const is_float = tagEq(&comp, 0, "fl32") or tagEq(&comp, 0, "FL32") or tagEq(&comp, 0, "fl64") or tagEq(&comp, 0, "FL64");
    const is_alaw = tagEq(&comp, 0, "alaw");
    const is_ulaw = tagEq(&comp, 0, "ulaw");
    const is_raw = tagEq(&comp, 0, "raw ");
    const is_ima4 = tagEq(&comp, 0, "ima4");
    if (!is_aifc or tagEq(&comp, 0, "NONE") or little or tagEq(&comp, 0, "twos") or tagEq(&comp, 0, "in24") or tagEq(&comp, 0, "in32") or is_float or is_alaw or is_ulaw or is_raw or is_ima4) {} else {
        abi.setErr(err, errcap, "aifc compression unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    if (is_alaw or is_ulaw or is_raw) bits = 8;
    if (tagEq(&comp, 0, "in24")) bits = 24;
    if (tagEq(&comp, 0, "in32")) bits = 32;
    if (tagEq(&comp, 0, "fl32") or tagEq(&comp, 0, "FL32")) bits = 32;
    if (tagEq(&comp, 0, "fl64") or tagEq(&comp, 0, "FL64")) bits = 64;
    if (is_ima4) bits = 16;
    if (bits == 0 or bits > 64) {
        abi.setErr(err, errcap, "aiff unsupported bits");
        return abi.ERR_UNSUPPORTED;
    }
    if (is_float and bits != 32 and bits != 64) return abi.ERR_UNSUPPORTED;
    const bytes_per = (bits + 7) / 8;
    var frames: usize = 0;
    var packets: usize = 0;
    if (is_ima4) {
        packets = ssnd_len / (34 * channels);
        frames = packets * 64;
        if (frames_decl > packets and frames_decl < frames) frames = frames_decl;
    } else {
        frames = ssnd_len / (bytes_per * channels);
        if (frames_decl > 0 and frames_decl < frames) frames = frames_decl;
    }
    const rate: c_int = @intFromFloat(@round(rate_f));
    if (!pcmInit(o, frames, @intCast(channels), rate)) return abi.ERR_OOM;
    const buf = o.samples.?;
    if (is_ima4) {
        for (0..packets) |pkt| {
            for (0..channels) |ch| {
                const block = ssnd_off + (pkt * channels + ch) * 34;
                const header = rd16be(d, block);
                var pred: i32 = @as(i16, @bitCast(header & 0xFF80));
                var index: i32 = @intCast(header & 0x7F);
                if (index > 88) index = 88;
                for (0..64) |k| {
                    const frame = pkt * 64 + k;
                    if (frame >= frames) break;
                    const byte = d[block + 2 + k / 2];
                    const nib: u8 = if (k % 2 == 0) byte & 0x0F else byte >> 4;
                    buf[frame * channels + ch] = @as(f32, @floatFromInt(imaNibble(&pred, &index, nib))) / 32768.0;
                }
            }
        }
        return abi.OK;
    }
    for (0..frames * channels) |i| {
        const pp = ssnd_off + i * bytes_per;
        var v: f32 = 0;
        if (is_alaw) {
            v = alawDecode(d[pp]);
        } else if (is_ulaw) {
            v = mulawDecode(d[pp]);
        } else if (is_raw) {
            v = (@as(f32, @floatFromInt(d[pp])) - 128.0) / 128.0;
        } else if (is_float and bits == 32) {
            v = @bitCast(if (little) rd32le(d, pp) else rd32be(d, pp));
            if (v != v) v = 0;
            v = @floatCast(clampF(v, -4, 4));
        } else if (is_float and bits == 64) {
            var raw: u64 = 0;
            for (0..8) |k| {
                const idx = if (little) pp + 7 - k else pp + k;
                raw = (raw << 8) | d[idx];
            }
            v = @floatCast(clampF(@as(f64, @bitCast(raw)), -4, 4));
        } else {
            var raw: u64 = 0;
            for (0..bytes_per) |k| {
                const idx = if (little) pp + bytes_per - 1 - k else pp + k;
                raw = (raw << 8) | d[idx];
            }
            const container_bits: u6 = @intCast(bytes_per * 8);
            var signed_val: i128 = @intCast(raw);
            if (container_bits < 64 and (raw >> @intCast(container_bits - 1)) & 1 != 0) {
                signed_val -= @as(i128, 1) << @intCast(container_bits);
            } else if (container_bits == 64) {
                signed_val = @as(i64, @bitCast(raw));
            }
            const shift: u7 = @intCast(bytes_per * 8 - bits);
            const value = signed_val >> shift;
            const scale = @as(f64, @floatFromInt(@as(i128, 1) << @intCast(bits - 1)));
            v = @floatCast(@as(f64, @floatFromInt(value)) / scale);
        }
        buf[i] = v;
    }
    return abi.OK;
}
export fn if_au_decode(data: ?[*]const u8, len: usize, out: ?*Pcm, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.samples = null;
    o.frames = 0;
    o.channels = 0;
    o.sample_rate = 0;
    const little = tagEq(d, 0, "dns.");
    if (len < 24 or !(tagEq(d, 0, ".snd") or little)) {
        abi.setErr(err, errcap, "not au");
        return abi.ERR_PARSE;
    }
    const header_len: usize = if (little) rd32le(d, 4) else rd32be(d, 4);
    var data_len: usize = if (little) rd32le(d, 8) else rd32be(d, 8);
    const encoding: u32 = if (little) rd32le(d, 12) else rd32be(d, 12);
    const rate: u32 = if (little) rd32le(d, 16) else rd32be(d, 16);
    const channels: u32 = if (little) rd32le(d, 20) else rd32be(d, 20);
    if (header_len < 24 or header_len > len or channels == 0 or channels > 64 or rate == 0 or rate > 768000) {
        abi.setErr(err, errcap, "au bad header");
        return abi.ERR_PARSE;
    }
    if (data_len == 0xFFFFFFFF or data_len > len - header_len) data_len = len - header_len;
    const bytes_per: usize = switch (encoding) {
        1, 2, 27 => 1,
        3 => 2,
        4 => 3,
        5, 6 => 4,
        7 => 8,
        else => {
            abi.setErr(err, errcap, "au encoding unsupported");
            return abi.ERR_UNSUPPORTED;
        },
    };
    const frames = data_len / (bytes_per * channels);
    if (!pcmInit(o, frames, @intCast(channels), @intCast(rate))) return abi.ERR_OOM;
    const buf = o.samples.?;
    for (0..frames * channels) |i| {
        const pp = header_len + i * bytes_per;
        var v: f32 = 0;
        switch (encoding) {
            1 => v = mulawDecode(d[pp]),
            27 => v = alawDecode(d[pp]),
            2 => v = @as(f32, @floatFromInt(@as(i8, @bitCast(d[pp])))) / 128.0,
            3 => v = @as(f32, @floatFromInt(@as(i16, @bitCast(if (little) rd16le(d, pp) else rd16be(d, pp))))) / 32768.0,
            4 => {
                var raw: i32 = if (little) @as(i32, d[pp]) | (@as(i32, d[pp + 1]) << 8) | (@as(i32, d[pp + 2]) << 16) else (@as(i32, d[pp]) << 16) | (@as(i32, d[pp + 1]) << 8) | d[pp + 2];
                if ((raw & 0x800000) != 0) raw -= 0x1000000;
                v = @as(f32, @floatFromInt(raw)) / 8388608.0;
            },
            5 => v = @as(f32, @floatFromInt(@as(i32, @bitCast(if (little) rd32le(d, pp) else rd32be(d, pp))))) / 2147483648.0,
            6 => {
                v = @bitCast(if (little) rd32le(d, pp) else rd32be(d, pp));
                if (v != v) v = 0;
                v = @floatCast(clampF(v, -4, 4));
            },
            else => {
                var raw: u64 = 0;
                for (0..8) |k| {
                    const idx = if (little) pp + 7 - k else pp + k;
                    raw = (raw << 8) | d[idx];
                }
                v = @floatCast(clampF(@as(f64, @bitCast(raw)), -4, 4));
            },
        }
        buf[i] = v;
    }
    return abi.OK;
}
export fn if_audio_decode_any(data: ?[*]const u8, len: usize, out: ?*Pcm, format_out: ?*c_int, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (len > 536870912) return abi.ERR_INVALID;
    if (format_out) |f| f.* = 0;
    if (len >= 12 and (tagEq(d, 0, "RIFF") or tagEq(d, 0, "RIFX") or tagEq(d, 0, "RF64")) and tagEq(d, 8, "WAVE")) {
        const rc = if_wav_decode(d, len, o, err, errcap);
        if (rc == abi.OK and format_out != null) format_out.?.* = 1;
        return rc;
    }
    if (len >= 12 and tagEq(d, 0, "FORM") and (tagEq(d, 8, "AIFF") or tagEq(d, 8, "AIFC"))) {
        const rc = if_aiff_decode(d, len, o, err, errcap);
        if (rc == abi.OK and format_out != null) format_out.?.* = 7;
        return rc;
    }
    if (len >= 24 and (tagEq(d, 0, ".snd") or tagEq(d, 0, "dns."))) {
        const rc = if_au_decode(d, len, o, err, errcap);
        if (rc == abi.OK and format_out != null) format_out.?.* = 8;
        return rc;
    }
    if (len >= 4 and d[0] == 0x1a and d[1] == 0x45 and d[2] == 0xdf and d[3] == 0xa3) {
        const rc = if_webm_audio_decode(d, len, o, err, errcap);
        if (rc == abi.OK and format_out != null) format_out.?.* = 6;
        return rc;
    }
    if (len >= 4 and tagEq(d, 0, "fLaC")) {
        var info: FlacInfo = undefined;
        const rc = if_flac_decode(d, len, o, &info, err, errcap);
        if (rc == abi.OK and format_out != null) format_out.?.* = 3;
        return rc;
    }
    if (len >= 4 and tagEq(d, 0, "OggS")) {
        var opus_info: OpusInfo = undefined;
        _ = c.memset(@ptrCast(&opus_info), 0, @sizeOf(OpusInfo));
        if (opusOggScan(d, len, &opus_info)) {
            const rc = opusDecodeOgg(d, len, o, &opus_info, err, errcap);
            if (rc == abi.OK and format_out != null) format_out.?.* = 6;
            return rc;
        }
        var info: VorbisInfo = undefined;
        const rc = if_vorbis_decode_ogg(d, len, o, &info, err, errcap);
        if (rc == abi.OK and format_out != null) format_out.?.* = 4;
        return rc;
    }
    {
        var mp3_pos: usize = 0;
        if (len >= 10 and d[0] == 'I' and d[1] == 'D' and d[2] == '3') {
            const tag_size = (@as(usize, d[6] & 0x7f) << 21) | (@as(usize, d[7] & 0x7f) << 14) | (@as(usize, d[8] & 0x7f) << 7) | @as(usize, d[9] & 0x7f);
            mp3_pos = 10 + tag_size;
            if ((d[5] & 0x10) != 0) mp3_pos += 10;
        }
        if (mp3_pos + 2 <= len and d[mp3_pos] == 0xff and (d[mp3_pos + 1] & 0xe0) == 0xe0 and ((d[mp3_pos + 1] >> 1) & 3) != 0) {
            var info: Mp3Info = undefined;
            const rc = if_mp3_decode_all(d, len, o, &info, err, errcap);
            if (rc == abi.OK and format_out != null) format_out.?.* = 2;
            return rc;
        }
    }
    {
        var aac_info: AacInfo = undefined;
        const is_bmff = len >= 8 and (tagEq(d, 4, "ftyp") or tagEq(d, 4, "styp") or tagEq(d, 4, "moov") or tagEq(d, 4, "moof") or tagEq(d, 4, "mdat") or tagEq(d, 4, "free") or tagEq(d, 4, "skip") or tagEq(d, 4, "wide") or tagEq(d, 4, "sidx") or tagEq(d, 4, "pnot"));
        if (is_bmff and if_aac_parse_mp4(d, len, &aac_info) == abi.OK) {
            const rc = if_aac_decode_mp4(d, len, o, &aac_info, err, errcap);
            if (rc == abi.OK and format_out != null) format_out.?.* = 5;
            return rc;
        }
        if (is_bmff) {
            var channels: c_int = 0;
            var sample_rate: c_int = 0;
            var profile: c_int = 0;
            if (aacMp4Scan(d, len, 0, len, 0, &channels, &sample_rate, &profile, "Opus")) {
                const rc = opusMp4DecodeRange(d, len, o, err, errcap, 0, ~@as(usize, 0));
                if (rc == abi.OK and format_out != null) format_out.?.* = 6;
                return rc;
            }
        }
        if (if_aac_parse_adts(d, len, &aac_info) == abi.OK) {
            const rc = if_aac_decode_adts(d, len, o, &aac_info, err, errcap);
            if (rc == abi.OK and format_out != null) format_out.?.* = 5;
            return rc;
        }
    }
    if (len >= 3 and d[0] == 'I' and d[1] == 'D' and d[2] == '3') {
        var info: Mp3Info = undefined;
        const rc = if_mp3_decode_all(d, len, o, &info, err, errcap);
        if (rc == abi.OK and format_out != null) format_out.?.* = 2;
        return rc;
    }
    if (len >= 2 and d[0] == 0xff and (d[1] & 0xe0) == 0xe0) {
        var info: Mp3Info = undefined;
        const rc = if_mp3_decode_all(d, len, o, &info, err, errcap);
        if (rc == abi.OK and format_out != null) format_out.?.* = 2;
        return rc;
    }
    abi.setErr(err, errcap, "unknown audio format");
    return abi.ERR_UNSUPPORTED;
}
export fn if_audio_decode_slice_any(data: ?[*]const u8, len: usize, start_s: f64, duration_s: f64, out: ?*Pcm, format_out: ?*c_int, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!(start_s >= 0) or !(duration_s > 0) or start_s > 10000000 or duration_s > 10000000) return abi.ERR_INVALID;
    if (len > 536870912) return abi.ERR_INVALID;
    if (format_out) |f| f.* = 0;
    if (len >= 4 and d[0] == 0x1a and d[1] == 0x45 and d[2] == 0xdf and d[3] == 0xa3) {
        const rc = if_webm_audio_decode_slice(d, len, start_s, duration_s, o, err, errcap);
        if (rc == abi.OK and format_out != null) format_out.?.* = 6;
        return rc;
    }
    if (len >= 4 and tagEq(d, 0, "OggS")) {
        var opus_info: OpusInfo = undefined;
        _ = c.memset(@ptrCast(&opus_info), 0, @sizeOf(OpusInfo));
        if (opusOggScan(d, len, &opus_info)) {
            const from: usize = @intFromFloat(@round(start_s * 48000.0));
            const count: usize = @intFromFloat(@round(duration_s * 48000.0));
            const rc = opusDecodeOggRange(d, len, o, &opus_info, err, errcap, from, from + count);
            if (rc == abi.OK and format_out != null) format_out.?.* = 6;
            return rc;
        }
    }
    const is_bmff = len >= 8 and (tagEq(d, 4, "ftyp") or tagEq(d, 4, "styp") or tagEq(d, 4, "moov") or tagEq(d, 4, "moof") or tagEq(d, 4, "mdat") or tagEq(d, 4, "free") or tagEq(d, 4, "skip") or tagEq(d, 4, "wide") or tagEq(d, 4, "sidx") or tagEq(d, 4, "pnot"));
    if (is_bmff) {
        var aac_info: AacInfo = undefined;
        if (if_aac_parse_mp4(d, len, &aac_info) == abi.OK and aac_info.sample_rate > 0) {
            const rate: f64 = @floatFromInt(aac_info.sample_rate);
            const from: usize = @intFromFloat(@round(start_s * rate));
            const count: usize = @intFromFloat(@round(duration_s * rate));
            const rc = aacDecodeMp4Range(d, len, o, &aac_info, err, errcap, from, from + count);
            if (rc == abi.OK and format_out != null) format_out.?.* = 5;
            return rc;
        }
        var och: c_int = 0;
        var orate: c_int = 0;
        var oprof: c_int = 0;
        if (aacMp4Scan(d, len, 0, len, 0, &och, &orate, &oprof, "Opus")) {
            const from: usize = @intFromFloat(@round(start_s * 48000.0));
            const count: usize = @intFromFloat(@round(duration_s * 48000.0));
            const rc = opusMp4DecodeRange(d, len, o, err, errcap, from, from + count);
            if (rc == abi.OK and format_out != null) format_out.?.* = 6;
            return rc;
        }
    }
    var full: Pcm = .{ .samples = null, .frames = 0, .channels = 0, .sample_rate = 0 };
    const rc = if_audio_decode_any(d, len, &full, format_out, err, errcap);
    if (rc != abi.OK) return rc;
    defer if_pcm_free(&full);
    if (full.sample_rate <= 0 or full.channels <= 0) return abi.ERR_PARSE;
    const rate: f64 = @floatFromInt(full.sample_rate);
    const from: usize = @intFromFloat(@round(start_s * rate));
    const want: usize = @intFromFloat(@round(duration_s * rate));
    const avail = if (full.frames > from) full.frames - from else 0;
    const count = @min(want, avail);
    if (!pcmInit(o, count, full.channels, full.sample_rate)) return abi.ERR_OOM;
    if (count > 0) {
        const ch: usize = @intCast(full.channels);
        @memcpy(o.samples.?[0 .. count * ch], full.samples.?[from * ch .. (from + count) * ch]);
    }
    return abi.OK;
}
const AudioPlayer = struct {
    pcm: Pcm,
    pos: f64,
    playing: bool,
    loop: bool,
    volume: f32,
    rate: f64,
    ended: bool,
    alive: bool = false,
};
var audio_player_quarantine: [64]?*AudioPlayer = @splat(null);
var audio_player_quarantine_next: usize = 0;
export fn if_audio_player_new() callconv(.c) ?*AudioPlayer {
    const raw = c.calloc(1, @sizeOf(AudioPlayer)) orelse return null;
    const player: *AudioPlayer = @ptrCast(@alignCast(raw));
    player.pcm = .{ .samples = null, .frames = 0, .channels = 0, .sample_rate = 0 };
    player.pos = 0;
    player.playing = false;
    player.loop = false;
    player.volume = 1;
    player.rate = 1;
    player.ended = false;
    player.alive = true;
    return player;
}
export fn if_audio_player_free(player: ?*AudioPlayer) callconv(.c) void {
    const p = player orelse return;
    if (!p.alive) return;
    p.alive = false;
    p.playing = false;
    if_pcm_free(&p.pcm);
    if (audio_player_quarantine[audio_player_quarantine_next]) |old| c.free(@ptrCast(old));
    audio_player_quarantine[audio_player_quarantine_next] = p;
    audio_player_quarantine_next = (audio_player_quarantine_next + 1) % audio_player_quarantine.len;
}
export fn if_audio_player_load(player: ?*AudioPlayer, data: ?[*]const u8, len: usize, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const p = player orelse return abi.ERR_INVALID;
    if (!p.alive) return abi.ERR_INVALID;
    var pcm: Pcm = undefined;
    const rc = if_audio_decode_any(data, len, &pcm, null, err, errcap);
    if (rc != abi.OK) return rc;
    if_pcm_free(&p.pcm);
    p.pcm = pcm;
    p.pos = 0;
    p.playing = false;
    p.ended = false;
    return abi.OK;
}
export fn if_audio_player_set_pcm(player: ?*AudioPlayer, pcm: ?*const Pcm) callconv(.c) c_int {
    const p = player orelse return abi.ERR_INVALID;
    if (!p.alive) return abi.ERR_INVALID;
    const src = pcm orelse return abi.ERR_INVALID;
    if (src.channels <= 0 or src.channels > 64 or src.sample_rate <= 0 or src.sample_rate > 768000) return abi.ERR_INVALID;
    if (src.frames > 0 and src.samples == null) return abi.ERR_INVALID;
    var copy: Pcm = undefined;
    if (!pcmInit(&copy, src.frames, src.channels, src.sample_rate)) return abi.ERR_OOM;
    if (src.samples != null and src.frames > 0) {
        _ = c.memcpy(@ptrCast(copy.samples.?), @ptrCast(src.samples.?), src.frames * @as(usize, @intCast(src.channels)) * @sizeOf(f32));
    }
    if_pcm_free(&p.pcm);
    p.pcm = copy;
    p.pos = 0;
    p.playing = false;
    p.ended = false;
    return abi.OK;
}
export fn if_audio_player_play(player: ?*AudioPlayer) callconv(.c) void {
    const p = player orelse return;
    if (!p.alive) return;
    if (p.ended) {
        p.pos = 0;
        p.ended = false;
    }
    p.playing = true;
}
export fn if_audio_player_pause(player: ?*AudioPlayer) callconv(.c) void {
    const p = player orelse return;
    if (!p.alive) return;
    p.playing = false;
}
export fn if_audio_player_stop(player: ?*AudioPlayer) callconv(.c) void {
    const p = player orelse return;
    if (!p.alive) return;
    p.playing = false;
    p.pos = 0;
    p.ended = false;
}
export fn if_audio_player_seek(player: ?*AudioPlayer, seconds: f64) callconv(.c) void {
    const p = player orelse return;
    if (!p.alive) return;
    if (p.pcm.sample_rate <= 0) return;
    var frame = seconds * @as(f64, @floatFromInt(p.pcm.sample_rate));
    if (!(frame >= 0)) frame = 0;
    if (frame > @as(f64, @floatFromInt(p.pcm.frames))) frame = @floatFromInt(p.pcm.frames);
    p.pos = frame;
    p.ended = frame >= @as(f64, @floatFromInt(p.pcm.frames)) and p.pcm.frames > 0;
}
export fn if_audio_player_set_volume(player: ?*AudioPlayer, volume: f32) callconv(.c) void {
    const p = player orelse return;
    if (!p.alive) return;
    p.volume = if (!(volume >= 0)) 0 else if (volume > 4) 4 else volume;
}
export fn if_audio_player_set_rate(player: ?*AudioPlayer, rate: f64) callconv(.c) void {
    const p = player orelse return;
    if (!p.alive) return;
    p.rate = if (!(rate >= 0.0625)) 0.0625 else if (rate > 16) 16 else rate;
}
export fn if_audio_player_set_loop(player: ?*AudioPlayer, loop: bool) callconv(.c) void {
    const p = player orelse return;
    if (!p.alive) return;
    p.loop = loop;
}
export fn if_audio_player_state(player: ?*const AudioPlayer, playing: ?*bool, ended: ?*bool, position_seconds: ?*f64, duration_seconds: ?*f64, channels: ?*c_int, sample_rate: ?*c_int) callconv(.c) c_int {
    const p = player orelse return abi.ERR_INVALID;
    if (!p.alive) return abi.ERR_INVALID;
    if (playing) |v| v.* = p.playing;
    if (ended) |v| v.* = p.ended;
    if (position_seconds) |v| v.* = if (p.pcm.sample_rate > 0) p.pos / @as(f64, @floatFromInt(p.pcm.sample_rate)) else 0;
    if (duration_seconds) |v| v.* = if (p.pcm.sample_rate > 0) @as(f64, @floatFromInt(p.pcm.frames)) / @as(f64, @floatFromInt(p.pcm.sample_rate)) else 0;
    if (channels) |v| v.* = p.pcm.channels;
    if (sample_rate) |v| v.* = p.pcm.sample_rate;
    return abi.OK;
}
export fn if_audio_player_render(player: ?*AudioPlayer, out: ?[*]f32, frames: usize, out_channels: c_int, out_rate: c_int) callconv(.c) usize {
    const p = player orelse return 0;
    if (!p.alive) return 0;
    const dst = out orelse return 0;
    if (out_channels <= 0 or out_channels > 64 or out_rate <= 0 or out_rate > 768000 or frames > 16777216) return 0;
    if (!(p.pos >= 0) or p.pos > 1.0e15) p.pos = 0;
    if (!(p.rate >= 0.0625) or p.rate > 16) p.rate = 1;
    const oc: usize = @intCast(out_channels);
    for (0..frames * oc) |i| dst[i] = 0;
    if (!p.playing or p.pcm.samples == null or p.pcm.frames == 0 or p.pcm.channels <= 0) return 0;
    const src = p.pcm.samples.?;
    const sc: usize = @intCast(p.pcm.channels);
    const step = p.rate * @as(f64, @floatFromInt(p.pcm.sample_rate)) / @as(f64, @floatFromInt(out_rate));
    var rendered: usize = 0;
    for (0..frames) |frame| {
        if (p.pos >= @as(f64, @floatFromInt(p.pcm.frames))) {
            if (p.loop) {
                p.pos = @mod(p.pos, @as(f64, @floatFromInt(p.pcm.frames)));
            } else {
                p.playing = false;
                p.ended = true;
                break;
            }
        }
        const idx: usize = @intFromFloat(p.pos);
        const frac: f32 = @floatCast(p.pos - @as(f64, @floatFromInt(idx)));
        const next_idx = if (idx + 1 < p.pcm.frames) idx + 1 else if (p.loop) 0 else idx;
        for (0..oc) |ch| {
            const src_ch = if (ch < sc) ch else sc - 1;
            const a = src[idx * sc + src_ch];
            const b = src[next_idx * sc + src_ch];
            dst[frame * oc + ch] = (a + (b - a) * frac) * p.volume;
        }
        p.pos += step;
        rendered += 1;
    }
    if (p.pos >= @as(f64, @floatFromInt(p.pcm.frames)) and !p.loop) {
        p.playing = false;
        p.ended = true;
    }
    return rendered;
}
const AacInfo = extern struct { profile: c_int, sample_rate: c_int, channels: c_int, frame_length: usize, header_length: usize, num_raw_blocks: c_int, protection_absent: bool, frame_count: usize, total_bytes: usize };
const aac_sample_rates = [16]c_int{ 96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350, 0, 0, 0 };
fn aacAdtsAt(d: [*]const u8, len: usize, pos: usize, info: *AacInfo) bool {
    if (pos + 7 > len) return false;
    if (d[pos] != 0xff or (d[pos + 1] & 0xf0) != 0xf0) return false;
    const layer = (d[pos + 1] >> 1) & 3;
    if (layer != 0) return false;
    const protection_absent = (d[pos + 1] & 1) != 0;
    const profile = ((d[pos + 2] >> 6) & 3) + 1;
    const rate_index = (d[pos + 2] >> 2) & 15;
    if (rate_index >= 13) return false;
    const channels = ((@as(u32, d[pos + 2] & 1)) << 2) | ((d[pos + 3] >> 6) & 3);
    const frame_length = ((@as(usize, d[pos + 3] & 3)) << 11) | (@as(usize, d[pos + 4]) << 3) | ((d[pos + 5] >> 5) & 7);
    const header_length: usize = if (protection_absent) 7 else 9;
    if (frame_length < header_length or pos + frame_length > len) return false;
    info.profile = @intCast(profile);
    info.sample_rate = aac_sample_rates[rate_index];
    info.channels = @intCast(channels);
    info.frame_length = frame_length;
    info.header_length = header_length;
    info.num_raw_blocks = @intCast(d[pos + 6] & 3);
    info.protection_absent = protection_absent;
    return true;
}
export fn if_aac_parse_adts(data: ?[*]const u8, len: usize, info: ?*AacInfo) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(inf), 0, @sizeOf(AacInfo));
    var pos: usize = 0;
    if (len >= 10 and d[0] == 'I' and d[1] == 'D' and d[2] == '3') {
        const tag_size = (@as(usize, d[6] & 0x7f) << 21) | (@as(usize, d[7] & 0x7f) << 14) | (@as(usize, d[8] & 0x7f) << 7) | @as(usize, d[9] & 0x7f);
        pos = 10 + tag_size;
        if ((d[5] & 0x10) != 0) pos += 10;
    }
    var first: AacInfo = undefined;
    _ = c.memset(@ptrCast(&first), 0, @sizeOf(AacInfo));
    var count: usize = 0;
    var total: usize = 0;
    while (pos < len) {
        var frame: AacInfo = undefined;
        _ = c.memset(@ptrCast(&frame), 0, @sizeOf(AacInfo));
        if (!aacAdtsAt(d, len, pos, &frame)) {
            if (count == 0) {
                pos += 1;
                if (pos > 65536) return abi.ERR_PARSE;
                continue;
            }
            break;
        }
        if (count == 0) first = frame;
        count += 1;
        total += frame.frame_length;
        pos += frame.frame_length;
    }
    if (count == 0) return abi.ERR_PARSE;
    inf.* = first;
    inf.frame_count = count;
    inf.total_bytes = total;
    return abi.OK;
}
export fn if_aac_next_adts_frame(data: ?[*]const u8, len: usize, offset: usize, frame_offset: ?*usize, info: ?*AacInfo) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(inf), 0, @sizeOf(AacInfo));
    var pos = offset;
    while (pos + 7 <= len) {
        if (aacAdtsAt(d, len, pos, inf)) {
            if (frame_offset) |o| o.* = pos;
            inf.frame_count = 1;
            inf.total_bytes = inf.frame_length;
            return abi.OK;
        }
        pos += 1;
    }
    return abi.ERR_NOT_FOUND;
}
fn aacAscSyncExtensionProfile(d: [*]const u8, start: usize, size: usize) c_int {
    var bit_pos: usize = 0;
    const total_bits = size * 8;
    const read = struct {
        fn bits(dd: [*]const u8, st: usize, pos: *usize, total: usize, n: u32) u32 {
            var v: u32 = 0;
            for (0..n) |_| {
                v <<= 1;
                if (pos.* < total) {
                    v |= (dd[st + pos.* / 8] >> @intCast(7 - (pos.* % 8))) & 1;
                }
                pos.* += 1;
            }
            return v;
        }
    }.bits;
    var aot = read(d, start, &bit_pos, total_bits, 5);
    if (aot == 31) aot = 32 + read(d, start, &bit_pos, total_bits, 6);
    const sf_index = read(d, start, &bit_pos, total_bits, 4);
    if (sf_index == 15) _ = read(d, start, &bit_pos, total_bits, 24);
    _ = read(d, start, &bit_pos, total_bits, 4);
    if (aot == 5 or aot == 29) {
        const ext_sf = read(d, start, &bit_pos, total_bits, 4);
        if (ext_sf == 15) _ = read(d, start, &bit_pos, total_bits, 24);
        aot = read(d, start, &bit_pos, total_bits, 5);
        if (aot == 31) aot = 32 + read(d, start, &bit_pos, total_bits, 6);
    }
    if (aot < 1 or aot > 4) return 0;
    _ = read(d, start, &bit_pos, total_bits, 1);
    if (read(d, start, &bit_pos, total_bits, 1) != 0) _ = read(d, start, &bit_pos, total_bits, 14);
    _ = read(d, start, &bit_pos, total_bits, 1);
    if (bit_pos + 16 > total_bits) return 0;
    if (read(d, start, &bit_pos, total_bits, 11) != 0x2b7) return 0;
    const ext_aot = read(d, start, &bit_pos, total_bits, 5);
    if (ext_aot == 5) {
        if (read(d, start, &bit_pos, total_bits, 1) != 0) return 5;
    } else if (ext_aot == 29) {
        if (read(d, start, &bit_pos, total_bits, 1) != 0) return 29;
    }
    return 0;
}
fn aacEsdsParse(d: [*]const u8, start: usize, end: usize, channels: *c_int, sample_rate: *c_int, profile: *c_int) void {
    var pos = start;
    while (pos + 2 <= end) {
        const tag = d[pos];
        pos += 1;
        var size: usize = 0;
        var nbytes: usize = 0;
        while (pos < end and nbytes < 4) {
            const b = d[pos];
            pos += 1;
            nbytes += 1;
            size = (size << 7) | (b & 0x7f);
            if ((b & 0x80) == 0) break;
        }
        if (pos + size > end) return;
        const desc_end = pos + size;
        if (tag == 0x03) {
            if (size >= 3) {
                var inner = pos + 3;
                const flags = d[pos + 2];
                if ((flags & 0x80) != 0) inner += 2;
                if ((flags & 0x40) != 0) {
                    if (inner < desc_end) inner += 1 + d[inner];
                }
                if ((flags & 0x20) != 0) inner += 2;
                if (inner < desc_end) aacEsdsParse(d, inner, desc_end, channels, sample_rate, profile);
            }
        } else if (tag == 0x04) {
            if (size >= 1 and (d[pos] == 0x40 or d[pos] == 0x66 or d[pos] == 0x67 or d[pos] == 0x68)) {
                if (profile.* == 0) profile.* = 2;
            }
            if (size > 13) aacEsdsParse(d, pos + 13, desc_end, channels, sample_rate, profile);
        } else if (tag == 0x05) {
            if (size >= 2) {
                const aot = d[pos] >> 3;
                const rate_index = ((@as(u32, d[pos] & 7)) << 1) | (d[pos + 1] >> 7);
                const chan = (d[pos + 1] >> 3) & 15;
                if (aot != 0) profile.* = @intCast(aot);
                if (rate_index < 13) sample_rate.* = aac_sample_rates[rate_index];
                if (chan != 0 and chan <= 8) channels.* = @intCast(chan);
                if (aot == 31 and size >= 3) {
                    const ext_aot = 32 + (((@as(u32, d[pos] & 7)) << 3) | (d[pos + 1] >> 5));
                    profile.* = @intCast(ext_aot);
                }
                if (aot >= 1 and aot <= 4) {
                    const sync_ext = aacAscSyncExtensionProfile(d, pos, size);
                    if (sync_ext != 0) profile.* = sync_ext;
                }
            }
        } else if (tag == 0x06) {
        } else {
            aacEsdsParse(d, pos, desc_end, channels, sample_rate, profile);
        }
        pos = desc_end;
    }
}
fn aacMp4Scan(d: [*]const u8, len: usize, start: usize, end: usize, depth: u32, channels: *c_int, sample_rate: *c_int, profile: *c_int, want: *const [4]u8) bool {
    if (depth > 12) return false;
    var pos = start;
    var found = false;
    while (pos + 8 <= end and pos + 8 <= len) {
        var size: u64 = rd32be(d, pos);
        var hdr: usize = 8;
        if (size == 1) {
            if (pos + 16 > end) return found;
            size = (@as(u64, rd32be(d, pos + 8)) << 32) | rd32be(d, pos + 12);
            hdr = 16;
        } else if (size == 0) {
            size = end - pos;
        }
        if (size < hdr or size > end - pos or size > len - pos) return found;
        const box_end = pos + @as(usize, @intCast(size));
        const body = pos + hdr;
        if (tagEq(d, pos + 4, want)) {
            found = true;
            if (body + 28 <= box_end) {
                const ch = rd16be(d, body + 16);
                const rate = rd32be(d, body + 24) >> 16;
                if (ch != 0) channels.* = @intCast(ch);
                if (rate != 0) sample_rate.* = @intCast(rate);
            }
            const version: u16 = if (body + 10 <= box_end) rd16be(d, body + 8) else 0;
            var child = body + 28;
            if (version == 1) child = body + 44;
            if (version == 2) child = body + 64;
            if (child < box_end) _ = aacMp4Scan(d, len, child, box_end, depth + 1, channels, sample_rate, profile, want);
        } else if (tagEq(d, pos + 4, "esds")) {
            if (body + 4 <= box_end) aacEsdsParse(d, body + 4, box_end, channels, sample_rate, profile);
        } else if (tagEq(d, pos + 4, "moov") or tagEq(d, pos + 4, "trak") or tagEq(d, pos + 4, "mdia") or tagEq(d, pos + 4, "minf") or tagEq(d, pos + 4, "stbl") or tagEq(d, pos + 4, "edts") or tagEq(d, pos + 4, "dinf") or tagEq(d, pos + 4, "sinf") or tagEq(d, pos + 4, "schi") or tagEq(d, pos + 4, "mvex")) {
            if (aacMp4Scan(d, len, body, box_end, depth + 1, channels, sample_rate, profile, want)) found = true;
        } else if (tagEq(d, pos + 4, "stsd") and body + 8 <= box_end) {
            if (aacMp4Scan(d, len, body + 8, box_end, depth + 1, channels, sample_rate, profile, want)) found = true;
        } else if (tagEq(d, pos + 4, "enca") and pos + 36 <= box_end) {
            if (aacMp4Scan(d, len, pos + 36, box_end, depth + 1, channels, sample_rate, profile, want)) found = true;
        }
        pos = box_end;
    }
    return found;
}
export fn if_aac_parse_mp4(data: ?[*]const u8, len: usize, info: ?*AacInfo) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(inf), 0, @sizeOf(AacInfo));
    if (len < 8) return abi.ERR_PARSE;
    const first_size = rd32be(d, 0);
    if (first_size != 0 and first_size != 1 and first_size < 8) return abi.ERR_PARSE;
    var channels: c_int = 0;
    var sample_rate: c_int = 0;
    var profile: c_int = 0;
    if (!aacMp4Scan(d, len, 0, len, 0, &channels, &sample_rate, &profile, "mp4a")) return abi.ERR_NOT_FOUND;
    inf.profile = if (profile != 0) profile else 2;
    inf.channels = channels;
    inf.sample_rate = sample_rate;
    inf.total_bytes = len;
    return abi.OK;
}
const aac_sf_code = [121]u32{ 0x3ffe8,0x3ffe6,0x3ffe7,0x3ffe5,0x7fff5,0x7fff1,0x7ffed,0x7fff6,0x7ffee,0x7ffef,0x7fff0,0x7fffc,0x7fffd,0x7ffff,0x7fffe,0x7fff7,0x7fff8,0x7fffb,0x7fff9,0x3ffe4,0x7fffa,0x3ffe3,0x1ffef,0x1fff0,0x0fff5,0x1ffee,0x0fff2,0x0fff3,0x0fff4,0x0fff1,0x07ff6,0x07ff7,0x03ff9,0x03ff5,0x03ff7,0x03ff3,0x03ff6,0x03ff2,0x01ff7,0x01ff5,0x00ff9,0x00ff7,0x00ff6,0x007f9,0x00ff4,0x007f8,0x003f9,0x003f7,0x003f5,0x001f8,0x001f7,0x000fa,0x000f8,0x000f6,0x00079,0x0003a,0x00038,0x0001a,0x0000b,0x00004,0x00000,0x0000a,0x0000c,0x0001b,0x00039,0x0003b,0x00078,0x0007a,0x000f7,0x000f9,0x001f6,0x001f9,0x003f4,0x003f6,0x003f8,0x007f5,0x007f4,0x007f6,0x007f7,0x00ff5,0x00ff8,0x01ff4,0x01ff6,0x01ff8,0x03ff8,0x03ff4,0x0fff0,0x07ff4,0x0fff6,0x07ff5,0x3ffe2,0x7ffd9,0x7ffda,0x7ffdb,0x7ffdc,0x7ffdd,0x7ffde,0x7ffd8,0x7ffd2,0x7ffd3,0x7ffd4,0x7ffd5,0x7ffd6,0x7fff2,0x7ffdf,0x7ffe7,0x7ffe8,0x7ffe9,0x7ffea,0x7ffeb,0x7ffe6,0x7ffe0,0x7ffe1,0x7ffe2,0x7ffe3,0x7ffe4,0x7ffe5,0x7ffd7,0x7ffec,0x7fff4,0x7fff3 };
const aac_sf_bits = [121]u8{ 18,18,18,18,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,18,19,18,17,17,16,17,16,16,16,16,15,15,14,14,14,14,14,14,13,13,12,12,12,11,12,11,10,10,10,9,9,8,8,8,7,6,6,5,4,3,1,4,4,5,6,6,7,7,8,8,9,9,10,10,10,11,11,11,11,12,12,13,13,13,14,14,16,15,16,15,18,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19,19 };
const aac_codes1 = [81]u16{ 0x7f8,0x1f1,0x7fd,0x3f5,0x068,0x3f0,0x7f7,0x1ec,0x7f5,0x3f1,0x072,0x3f4,0x074,0x011,0x076,0x1eb,0x06c,0x3f6,0x7fc,0x1e1,0x7f1,0x1f0,0x061,0x1f6,0x7f2,0x1ea,0x7fb,0x1f2,0x069,0x1ed,0x077,0x017,0x06f,0x1e6,0x064,0x1e5,0x067,0x015,0x062,0x012,0x000,0x014,0x065,0x016,0x06d,0x1e9,0x063,0x1e4,0x06b,0x013,0x071,0x1e3,0x070,0x1f3,0x7fe,0x1e7,0x7f3,0x1ef,0x060,0x1ee,0x7f0,0x1e2,0x7fa,0x3f3,0x06a,0x1e8,0x075,0x010,0x073,0x1f4,0x06e,0x3f7,0x7f6,0x1e0,0x7f9,0x3f2,0x066,0x1f5,0x7ff,0x1f7,0x7f4 };
const aac_bits1 = [81]u8{ 11,9,11,10,7,10,11,9,11,10,7,10,7,5,7,9,7,10,11,9,11,9,7,9,11,9,11,9,7,9,7,5,7,9,7,9,7,5,7,5,1,5,7,5,7,9,7,9,7,5,7,9,7,9,11,9,11,9,7,9,11,9,11,10,7,9,7,5,7,9,7,10,11,9,11,10,7,9,11,9,11 };
const aac_codes2 = [81]u16{ 0x1f3,0x06f,0x1fd,0x0eb,0x023,0x0ea,0x1f7,0x0e8,0x1fa,0x0f2,0x02d,0x070,0x020,0x006,0x02b,0x06e,0x028,0x0e9,0x1f9,0x066,0x0f8,0x0e7,0x01b,0x0f1,0x1f4,0x06b,0x1f5,0x0ec,0x02a,0x06c,0x02c,0x00a,0x027,0x067,0x01a,0x0f5,0x024,0x008,0x01f,0x009,0x000,0x007,0x01d,0x00b,0x030,0x0ef,0x01c,0x064,0x01e,0x00c,0x029,0x0f3,0x02f,0x0f0,0x1fc,0x071,0x1f2,0x0f4,0x021,0x0e6,0x0f7,0x068,0x1f8,0x0ee,0x022,0x065,0x031,0x002,0x026,0x0ed,0x025,0x06a,0x1fb,0x072,0x1fe,0x069,0x02e,0x0f6,0x1ff,0x06d,0x1f6 };
const aac_bits2 = [81]u8{ 9,7,9,8,6,8,9,8,9,8,6,7,6,5,6,7,6,8,9,7,8,8,6,8,9,7,9,8,6,7,6,5,6,7,6,8,6,5,6,5,3,5,6,5,6,8,6,7,6,5,6,8,6,8,9,7,9,8,6,8,8,7,9,8,6,7,6,4,6,8,6,7,9,7,9,7,6,8,9,7,9 };
const aac_codes3 = [81]u16{ 0x0000,0x0009,0x00ef,0x000b,0x0019,0x00f0,0x01eb,0x01e6,0x03f2,0x000a,0x0035,0x01ef,0x0034,0x0037,0x01e9,0x01ed,0x01e7,0x03f3,0x01ee,0x03ed,0x1ffa,0x01ec,0x01f2,0x07f9,0x07f8,0x03f8,0x0ff8,0x0008,0x0038,0x03f6,0x0036,0x0075,0x03f1,0x03eb,0x03ec,0x0ff4,0x0018,0x0076,0x07f4,0x0039,0x0074,0x03ef,0x01f3,0x01f4,0x07f6,0x01e8,0x03ea,0x1ffc,0x00f2,0x01f1,0x0ffb,0x03f5,0x07f3,0x0ffc,0x00ee,0x03f7,0x7ffe,0x01f0,0x07f5,0x7ffd,0x1ffb,0x3ffa,0xffff,0x00f1,0x03f0,0x3ffc,0x01ea,0x03ee,0x3ffb,0x0ff6,0x0ffa,0x7ffc,0x07f2,0x0ff5,0xfffe,0x03f4,0x07f7,0x7ffb,0x0ff7,0x0ff9,0x7ffa };
const aac_bits3 = [81]u8{ 1,4,8,4,5,8,9,9,10,4,6,9,6,6,9,9,9,10,9,10,13,9,9,11,11,10,12,4,6,10,6,7,10,10,10,12,5,7,11,6,7,10,9,9,11,9,10,13,8,9,12,10,11,12,8,10,15,9,11,15,13,14,16,8,10,14,9,10,14,12,12,15,11,12,16,10,11,15,12,12,15 };
const aac_codes4 = [81]u16{ 0x007,0x016,0x0f6,0x018,0x008,0x0ef,0x1ef,0x0f3,0x7f8,0x019,0x017,0x0ed,0x015,0x001,0x0e2,0x0f0,0x070,0x3f0,0x1ee,0x0f1,0x7fa,0x0ee,0x0e4,0x3f2,0x7f6,0x3ef,0x7fd,0x005,0x014,0x0f2,0x009,0x004,0x0e5,0x0f4,0x0e8,0x3f4,0x006,0x002,0x0e7,0x003,0x000,0x06b,0x0e3,0x069,0x1f3,0x0eb,0x0e6,0x3f6,0x06e,0x06a,0x1f4,0x3ec,0x1f0,0x3f9,0x0f5,0x0ec,0x7fb,0x0ea,0x06f,0x3f7,0x7f9,0x3f3,0xfff,0x0e9,0x06d,0x3f8,0x06c,0x068,0x1f5,0x3ee,0x1f2,0x7f4,0x7f7,0x3f1,0xffe,0x3ed,0x1f1,0x7f5,0x7fe,0x3f5,0x7fc };
const aac_bits4 = [81]u8{ 4,5,8,5,4,8,9,8,11,5,5,8,5,4,8,8,7,10,9,8,11,8,8,10,11,10,11,4,5,8,4,4,8,8,8,10,4,4,8,4,4,7,8,7,9,8,8,10,7,7,9,10,9,10,8,8,11,8,7,10,11,10,12,8,7,10,7,7,9,10,9,11,11,10,12,10,9,11,11,10,11 };
const aac_codes5 = [81]u16{ 0x1fff,0x0ff7,0x07f4,0x07e8,0x03f1,0x07ee,0x07f9,0x0ff8,0x1ffd,0x0ffd,0x07f1,0x03e8,0x01e8,0x00f0,0x01ec,0x03ee,0x07f2,0x0ffa,0x0ff4,0x03ef,0x01f2,0x00e8,0x0070,0x00ec,0x01f0,0x03ea,0x07f3,0x07eb,0x01eb,0x00ea,0x001a,0x0008,0x0019,0x00ee,0x01ef,0x07ed,0x03f0,0x00f2,0x0073,0x000b,0x0000,0x000a,0x0071,0x00f3,0x07e9,0x07ef,0x01ee,0x00ef,0x0018,0x0009,0x001b,0x00eb,0x01e9,0x07ec,0x07f6,0x03eb,0x01f3,0x00ed,0x0072,0x00e9,0x01f1,0x03ed,0x07f7,0x0ff6,0x07f0,0x03e9,0x01ed,0x00f1,0x01ea,0x03ec,0x07f8,0x0ff9,0x1ffc,0x0ffc,0x0ff5,0x07ea,0x03f3,0x03f2,0x07f5,0x0ffb,0x1ffe };
const aac_bits5 = [81]u8{ 13,12,11,11,10,11,11,12,13,12,11,10,9,8,9,10,11,12,12,10,9,8,7,8,9,10,11,11,9,8,5,4,5,8,9,11,10,8,7,4,1,4,7,8,11,11,9,8,5,4,5,8,9,11,11,10,9,8,7,8,9,10,11,12,11,10,9,8,9,10,11,12,13,12,12,11,10,10,11,12,13 };
const aac_codes6 = [81]u16{ 0x7fe,0x3fd,0x1f1,0x1eb,0x1f4,0x1ea,0x1f0,0x3fc,0x7fd,0x3f6,0x1e5,0x0ea,0x06c,0x071,0x068,0x0f0,0x1e6,0x3f7,0x1f3,0x0ef,0x032,0x027,0x028,0x026,0x031,0x0eb,0x1f7,0x1e8,0x06f,0x02e,0x008,0x004,0x006,0x029,0x06b,0x1ee,0x1ef,0x072,0x02d,0x002,0x000,0x003,0x02f,0x073,0x1fa,0x1e7,0x06e,0x02b,0x007,0x001,0x005,0x02c,0x06d,0x1ec,0x1f9,0x0ee,0x030,0x024,0x02a,0x025,0x033,0x0ec,0x1f2,0x3f8,0x1e4,0x0ed,0x06a,0x070,0x069,0x074,0x0f1,0x3fa,0x7ff,0x3f9,0x1f6,0x1ed,0x1f8,0x1e9,0x1f5,0x3fb,0x7fc };
const aac_bits6 = [81]u8{ 11,10,9,9,9,9,9,10,11,10,9,8,7,7,7,8,9,10,9,8,6,6,6,6,6,8,9,9,7,6,4,4,4,6,7,9,9,7,6,4,4,4,6,7,9,9,7,6,4,4,4,6,7,9,9,8,6,6,6,6,6,8,9,10,9,8,7,7,7,7,8,10,11,10,9,9,9,9,9,10,11 };
const aac_codes7 = [64]u16{ 0x000,0x005,0x037,0x074,0x0f2,0x1eb,0x3ed,0x7f7,0x004,0x00c,0x035,0x071,0x0ec,0x0ee,0x1ee,0x1f5,0x036,0x034,0x072,0x0ea,0x0f1,0x1e9,0x1f3,0x3f5,0x073,0x070,0x0eb,0x0f0,0x1f1,0x1f0,0x3ec,0x3fa,0x0f3,0x0ed,0x1e8,0x1ef,0x3ef,0x3f1,0x3f9,0x7fb,0x1ed,0x0ef,0x1ea,0x1f2,0x3f3,0x3f8,0x7f9,0x7fc,0x3ee,0x1ec,0x1f4,0x3f4,0x3f7,0x7f8,0xffd,0xffe,0x7f6,0x3f0,0x3f2,0x3f6,0x7fa,0x7fd,0xffc,0xfff };
const aac_bits7 = [64]u8{ 1,3,6,7,8,9,10,11,3,4,6,7,8,8,9,9,6,6,7,8,8,9,9,10,7,7,8,8,9,9,10,10,8,8,9,9,10,10,10,11,9,8,9,9,10,10,11,11,10,9,9,10,10,11,12,12,11,10,10,10,11,11,12,12 };
const aac_codes8 = [64]u16{ 0x00e,0x005,0x010,0x030,0x06f,0x0f1,0x1fa,0x3fe,0x003,0x000,0x004,0x012,0x02c,0x06a,0x075,0x0f8,0x00f,0x002,0x006,0x014,0x02e,0x069,0x072,0x0f5,0x02f,0x011,0x013,0x02a,0x032,0x06c,0x0ec,0x0fa,0x071,0x02b,0x02d,0x031,0x06d,0x070,0x0f2,0x1f9,0x0ef,0x068,0x033,0x06b,0x06e,0x0ee,0x0f9,0x3fc,0x1f8,0x074,0x073,0x0ed,0x0f0,0x0f6,0x1f6,0x1fd,0x3fd,0x0f3,0x0f4,0x0f7,0x1f7,0x1fb,0x1fc,0x3ff };
const aac_bits8 = [64]u8{ 5,4,5,6,7,8,9,10,4,3,4,5,6,7,7,8,5,4,4,5,6,7,7,8,6,5,5,6,6,7,8,8,7,6,6,6,7,7,8,9,8,7,6,7,7,8,8,10,9,7,7,8,8,8,9,9,10,8,8,8,9,9,9,10 };
const aac_codes9 = [169]u16{ 0x0000,0x0005,0x0037,0x00e7,0x01de,0x03ce,0x03d9,0x07c8,0x07cd,0x0fc8,0x0fdd,0x1fe4,0x1fec,0x0004,0x000c,0x0035,0x0072,0x00ea,0x00ed,0x01e2,0x03d1,0x03d3,0x03e0,0x07d8,0x0fcf,0x0fd5,0x0036,0x0034,0x0071,0x00e8,0x00ec,0x01e1,0x03cf,0x03dd,0x03db,0x07d0,0x0fc7,0x0fd4,0x0fe4,0x00e6,0x0070,0x00e9,0x01dd,0x01e3,0x03d2,0x03dc,0x07cc,0x07ca,0x07de,0x0fd8,0x0fea,0x1fdb,0x01df,0x00eb,0x01dc,0x01e6,0x03d5,0x03de,0x07cb,0x07dd,0x07dc,0x0fcd,0x0fe2,0x0fe7,0x1fe1,0x03d0,0x01e0,0x01e4,0x03d6,0x07c5,0x07d1,0x07db,0x0fd2,0x07e0,0x0fd9,0x0feb,0x1fe3,0x1fe9,0x07c4,0x01e5,0x03d7,0x07c6,0x07cf,0x07da,0x0fcb,0x0fda,0x0fe3,0x0fe9,0x1fe6,0x1ff3,0x1ff7,0x07d3,0x03d8,0x03e1,0x07d4,0x07d9,0x0fd3,0x0fde,0x1fdd,0x1fd9,0x1fe2,0x1fea,0x1ff1,0x1ff6,0x07d2,0x03d4,0x03da,0x07c7,0x07d7,0x07e2,0x0fce,0x0fdb,0x1fd8,0x1fee,0x3ff0,0x1ff4,0x3ff2,0x07e1,0x03df,0x07c9,0x07d6,0x0fca,0x0fd0,0x0fe5,0x0fe6,0x1feb,0x1fef,0x3ff3,0x3ff4,0x3ff5,0x0fe0,0x07ce,0x07d5,0x0fc6,0x0fd1,0x0fe1,0x1fe0,0x1fe8,0x1ff0,0x3ff1,0x3ff8,0x3ff6,0x7ffc,0x0fe8,0x07df,0x0fc9,0x0fd7,0x0fdc,0x1fdc,0x1fdf,0x1fed,0x1ff5,0x3ff9,0x3ffb,0x7ffd,0x7ffe,0x1fe7,0x0fcc,0x0fd6,0x0fdf,0x1fde,0x1fda,0x1fe5,0x1ff2,0x3ffa,0x3ff7,0x3ffc,0x3ffd,0x7fff };
const aac_bits9 = [169]u8{ 1,3,6,8,9,10,10,11,11,12,12,13,13,3,4,6,7,8,8,9,10,10,10,11,12,12,6,6,7,8,8,9,10,10,10,11,12,12,12,8,7,8,9,9,10,10,11,11,11,12,12,13,9,8,9,9,10,10,11,11,11,12,12,12,13,10,9,9,10,11,11,11,12,11,12,12,13,13,11,9,10,11,11,11,12,12,12,12,13,13,13,11,10,10,11,11,12,12,13,13,13,13,13,13,11,10,10,11,11,11,12,12,13,13,14,13,14,11,10,11,11,12,12,12,12,13,13,14,14,14,12,11,11,12,12,12,13,13,13,14,14,14,15,12,11,12,12,12,13,13,13,13,14,14,15,15,13,12,12,12,13,13,13,13,14,14,14,14,15 };
const aac_codes10 = [169]u16{ 0x022,0x008,0x01d,0x026,0x05f,0x0d3,0x1cf,0x3d0,0x3d7,0x3ed,0x7f0,0x7f6,0xffd,0x007,0x000,0x001,0x009,0x020,0x054,0x060,0x0d5,0x0dc,0x1d4,0x3cd,0x3de,0x7e7,0x01c,0x002,0x006,0x00c,0x01e,0x028,0x05b,0x0cd,0x0d9,0x1ce,0x1dc,0x3d9,0x3f1,0x025,0x00b,0x00a,0x00d,0x024,0x057,0x061,0x0cc,0x0dd,0x1cc,0x1de,0x3d3,0x3e7,0x05d,0x021,0x01f,0x023,0x027,0x059,0x064,0x0d8,0x0df,0x1d2,0x1e2,0x3dd,0x3ee,0x0d1,0x055,0x029,0x056,0x058,0x062,0x0ce,0x0e0,0x0e2,0x1da,0x3d4,0x3e3,0x7eb,0x1c9,0x05e,0x05a,0x05c,0x063,0x0ca,0x0da,0x1c7,0x1ca,0x1e0,0x3db,0x3e8,0x7ec,0x1e3,0x0d2,0x0cb,0x0d0,0x0d7,0x0db,0x1c6,0x1d5,0x1d8,0x3ca,0x3da,0x7ea,0x7f1,0x1e1,0x0d4,0x0cf,0x0d6,0x0de,0x0e1,0x1d0,0x1d6,0x3d1,0x3d5,0x3f2,0x7ee,0x7fb,0x3e9,0x1cd,0x1c8,0x1cb,0x1d1,0x1d7,0x1df,0x3cf,0x3e0,0x3ef,0x7e6,0x7f8,0xffa,0x3eb,0x1dd,0x1d3,0x1d9,0x1db,0x3d2,0x3cc,0x3dc,0x3ea,0x7ed,0x7f3,0x7f9,0xff9,0x7f2,0x3ce,0x1e4,0x3cb,0x3d8,0x3d6,0x3e2,0x3e5,0x7e8,0x7f4,0x7f5,0x7f7,0xffb,0x7fa,0x3ec,0x3df,0x3e1,0x3e4,0x3e6,0x3f0,0x7e9,0x7ef,0xff8,0xffe,0xffc,0xfff };
const aac_bits10 = [169]u8{ 6,5,6,6,7,8,9,10,10,10,11,11,12,5,4,4,5,6,7,7,8,8,9,10,10,11,6,4,5,5,6,6,7,8,8,9,9,10,10,6,5,5,5,6,7,7,8,8,9,9,10,10,7,6,6,6,6,7,7,8,8,9,9,10,10,8,7,6,7,7,7,8,8,8,9,10,10,11,9,7,7,7,7,8,8,9,9,9,10,10,11,9,8,8,8,8,8,9,9,9,10,10,11,11,9,8,8,8,8,8,9,9,10,10,10,11,11,10,9,9,9,9,9,9,10,10,10,11,11,12,10,9,9,9,9,10,10,10,10,11,11,11,12,11,10,9,10,10,10,10,10,11,11,11,11,12,11,10,10,10,10,10,10,11,11,12,12,12,12 };
const aac_codes11 = [289]u16{ 0x000,0x006,0x019,0x03d,0x09c,0x0c6,0x1a7,0x390,0x3c2,0x3df,0x7e6,0x7f3,0xffb,0x7ec,0xffa,0xffe,0x38e,0x005,0x001,0x008,0x014,0x037,0x042,0x092,0x0af,0x191,0x1a5,0x1b5,0x39e,0x3c0,0x3a2,0x3cd,0x7d6,0x0ae,0x017,0x007,0x009,0x018,0x039,0x040,0x08e,0x0a3,0x0b8,0x199,0x1ac,0x1c1,0x3b1,0x396,0x3be,0x3ca,0x09d,0x03c,0x015,0x016,0x01a,0x03b,0x044,0x091,0x0a5,0x0be,0x196,0x1ae,0x1b9,0x3a1,0x391,0x3a5,0x3d5,0x094,0x09a,0x036,0x038,0x03a,0x041,0x08c,0x09b,0x0b0,0x0c3,0x19e,0x1ab,0x1bc,0x39f,0x38f,0x3a9,0x3cf,0x093,0x0bf,0x03e,0x03f,0x043,0x045,0x09e,0x0a7,0x0b9,0x194,0x1a2,0x1ba,0x1c3,0x3a6,0x3a7,0x3bb,0x3d4,0x09f,0x1a0,0x08f,0x08d,0x090,0x098,0x0a6,0x0b6,0x0c4,0x19f,0x1af,0x1bf,0x399,0x3bf,0x3b4,0x3c9,0x3e7,0x0a8,0x1b6,0x0ab,0x0a4,0x0aa,0x0b2,0x0c2,0x0c5,0x198,0x1a4,0x1b8,0x38c,0x3a4,0x3c4,0x3c6,0x3dd,0x3e8,0x0ad,0x3af,0x192,0x0bd,0x0bc,0x18e,0x197,0x19a,0x1a3,0x1b1,0x38d,0x398,0x3b7,0x3d3,0x3d1,0x3db,0x7dd,0x0b4,0x3de,0x1a9,0x19b,0x19c,0x1a1,0x1aa,0x1ad,0x1b3,0x38b,0x3b2,0x3b8,0x3ce,0x3e1,0x3e0,0x7d2,0x7e5,0x0b7,0x7e3,0x1bb,0x1a8,0x1a6,0x1b0,0x1b2,0x1b7,0x39b,0x39a,0x3ba,0x3b5,0x3d6,0x7d7,0x3e4,0x7d8,0x7ea,0x0ba,0x7e8,0x3a0,0x1bd,0x1b4,0x38a,0x1c4,0x392,0x3aa,0x3b0,0x3bc,0x3d7,0x7d4,0x7dc,0x7db,0x7d5,0x7f0,0x0c1,0x7fb,0x3c8,0x3a3,0x395,0x39d,0x3ac,0x3ae,0x3c5,0x3d8,0x3e2,0x3e6,0x7e4,0x7e7,0x7e0,0x7e9,0x7f7,0x190,0x7f2,0x393,0x1be,0x1c0,0x394,0x397,0x3ad,0x3c3,0x3c1,0x3d2,0x7da,0x7d9,0x7df,0x7eb,0x7f4,0x7fa,0x195,0x7f8,0x3bd,0x39c,0x3ab,0x3a8,0x3b3,0x3b9,0x3d0,0x3e3,0x3e5,0x7e2,0x7de,0x7ed,0x7f1,0x7f9,0x7fc,0x193,0xffd,0x3dc,0x3b6,0x3c7,0x3cc,0x3cb,0x3d9,0x3da,0x7d3,0x7e1,0x7ee,0x7ef,0x7f5,0x7f6,0xffc,0xfff,0x19d,0x1c2,0x0b5,0x0a1,0x096,0x097,0x095,0x099,0x0a0,0x0a2,0x0ac,0x0a9,0x0b1,0x0b3,0x0bb,0x0c0,0x18f,0x004 };
const aac_bits11 = [289]u8{ 4,5,6,7,8,8,9,10,10,10,11,11,12,11,12,12,10,5,4,5,6,7,7,8,8,9,9,9,10,10,10,10,11,8,6,5,5,6,7,7,8,8,8,9,9,9,10,10,10,10,8,7,6,6,6,7,7,8,8,8,9,9,9,10,10,10,10,8,8,7,7,7,7,8,8,8,8,9,9,9,10,10,10,10,8,8,7,7,7,7,8,8,8,9,9,9,9,10,10,10,10,8,9,8,8,8,8,8,8,8,9,9,9,10,10,10,10,10,8,9,8,8,8,8,8,8,9,9,9,10,10,10,10,10,10,8,10,9,8,8,9,9,9,9,9,10,10,10,10,10,10,11,8,10,9,9,9,9,9,9,9,10,10,10,10,10,10,11,11,8,11,9,9,9,9,9,9,10,10,10,10,10,11,10,11,11,8,11,10,9,9,10,9,10,10,10,10,10,11,11,11,11,11,8,11,10,10,10,10,10,10,10,10,10,10,11,11,11,11,11,9,11,10,9,9,10,10,10,10,10,10,11,11,11,11,11,11,9,11,10,10,10,10,10,10,10,10,10,11,11,11,11,11,11,9,12,10,10,10,10,10,10,10,11,11,11,11,11,11,12,12,9,9,8,8,8,8,8,8,8,8,8,8,8,8,8,8,9,5 };
const aac_swb_long = [13][]const u16{
    &[_]u16{0,4,8,12,16,20,24,28,32,36,40,44,48,52,56,64,72,80,88,96,108,120,132,144,156,172,188,212,240,276,320,384,448,512,576,640,704,768,832,896,960,1024},
    &[_]u16{0,4,8,12,16,20,24,28,32,36,40,44,48,52,56,64,72,80,88,96,108,120,132,144,156,172,188,212,240,276,320,384,448,512,576,640,704,768,832,896,960,1024},
    &[_]u16{0,4,8,12,16,20,24,28,32,36,40,44,48,52,56,64,72,80,88,100,112,124,140,156,172,192,216,240,268,304,344,384,424,464,504,544,584,624,664,704,744,784,824,864,904,944,984,1024},
    &[_]u16{0,4,8,12,16,20,24,28,32,36,40,48,56,64,72,80,88,96,108,120,132,144,160,176,196,216,240,264,292,320,352,384,416,448,480,512,544,576,608,640,672,704,736,768,800,832,864,896,928,1024},
    &[_]u16{0,4,8,12,16,20,24,28,32,36,40,48,56,64,72,80,88,96,108,120,132,144,160,176,196,216,240,264,292,320,352,384,416,448,480,512,544,576,608,640,672,704,736,768,800,832,864,896,928,1024},
    &[_]u16{0,4,8,12,16,20,24,28,32,36,40,48,56,64,72,80,88,96,108,120,132,144,160,176,196,216,240,264,292,320,352,384,416,448,480,512,544,576,608,640,672,704,736,768,800,832,864,896,928,960,992,1024},
    &[_]u16{0,4,8,12,16,20,24,28,32,36,40,44,52,60,68,76,84,92,100,108,116,124,136,148,160,172,188,204,220,240,260,284,308,336,364,396,432,468,508,552,600,652,704,768,832,896,960,1024},
    &[_]u16{0,4,8,12,16,20,24,28,32,36,40,44,52,60,68,76,84,92,100,108,116,124,136,148,160,172,188,204,220,240,260,284,308,336,364,396,432,468,508,552,600,652,704,768,832,896,960,1024},
    &[_]u16{0,8,16,24,32,40,48,56,64,72,80,88,100,112,124,136,148,160,172,184,196,212,228,244,260,280,300,320,344,368,396,424,456,492,532,572,616,664,716,772,832,896,960,1024},
    &[_]u16{0,8,16,24,32,40,48,56,64,72,80,88,100,112,124,136,148,160,172,184,196,212,228,244,260,280,300,320,344,368,396,424,456,492,532,572,616,664,716,772,832,896,960,1024},
    &[_]u16{0,8,16,24,32,40,48,56,64,72,80,88,100,112,124,136,148,160,172,184,196,212,228,244,260,280,300,320,344,368,396,424,456,492,532,572,616,664,716,772,832,896,960,1024},
    &[_]u16{0,12,24,36,48,60,72,84,96,108,120,132,144,156,172,188,204,220,236,252,268,288,308,328,348,372,396,420,448,476,508,544,580,620,664,712,764,820,880,944,1024},
    &[_]u16{0,12,24,36,48,60,72,84,96,108,120,132,144,156,172,188,204,220,236,252,268,288,308,328,348,372,396,420,448,476,508,544,580,620,664,712,764,820,880,944,1024},
};
const aac_swb_short = [13][]const u16{
    &[_]u16{0,4,8,12,16,20,24,32,40,48,64,92,128},
    &[_]u16{0,4,8,12,16,20,24,32,40,48,64,92,128},
    &[_]u16{0,4,8,12,16,20,24,32,40,48,64,92,128},
    &[_]u16{0,4,8,12,16,20,28,36,44,56,68,80,96,112,128},
    &[_]u16{0,4,8,12,16,20,28,36,44,56,68,80,96,112,128},
    &[_]u16{0,4,8,12,16,20,28,36,44,56,68,80,96,112,128},
    &[_]u16{0,4,8,12,16,20,24,28,36,44,52,64,76,92,108,128},
    &[_]u16{0,4,8,12,16,20,24,28,36,44,52,64,76,92,108,128},
    &[_]u16{0,4,8,12,16,20,24,28,32,40,48,60,72,88,108,128},
    &[_]u16{0,4,8,12,16,20,24,28,32,40,48,60,72,88,108,128},
    &[_]u16{0,4,8,12,16,20,24,28,32,40,48,60,72,88,108,128},
    &[_]u16{0,4,8,12,16,20,24,28,36,44,52,64,76,92,108,128},
    &[_]u16{0,4,8,12,16,20,24,28,36,44,52,64,76,92,108,128},
};
const aac_num_swb_long = [13]u8{41,41,47,49,49,51,47,47,43,43,43,40,40};
const aac_num_swb_short = [13]u8{12,12,12,14,14,14,15,15,15,15,15,15,15};
const aac_tns_max_long = [13]u8{31,31,34,40,42,51,46,46,42,42,42,39,39};
const aac_tns_max_short = [13]u8{9,9,10,14,14,14,14,14,14,14,14,14,14};
const AacTns = struct {
    present: bool = false,
    n_filt: [8]u8 = @splat(0),
    coef_res: [8]u8 = @splat(0),
    length: [8][3]u8 = @splat(@splat(0)),
    order: [8][3]u8 = @splat(@splat(0)),
    direction: [8][3]bool = @splat(@splat(false)),
    coef_compress: [8][3]bool = @splat(@splat(false)),
    coef: [8][3][20]i32 = @splat(@splat(@splat(0))),
};
const AacIcs = struct {
    window_seq: u32 = 0,
    window_shape: u32 = 0,
    max_sfb: usize = 0,
    num_windows: usize = 1,
    num_groups: usize = 1,
    group_len: [8]usize = .{ 1, 0, 0, 0, 0, 0, 0, 0 },
    global_gain: i32 = 0,
    sect_cb: [8][51]u8 = @splat(@splat(0)),
    sf: [8][51]i32 = @splat(@splat(0)),
    is_pos: [8][51]i32 = @splat(@splat(0)),
    noise_nrg: [8][51]i32 = @splat(@splat(0)),
    pulse_present: bool = false,
    pulse_count: usize = 0,
    pulse_start_sfb: usize = 0,
    pulse_offset: [4]usize = @splat(0),
    pulse_amp: [4]i32 = @splat(0),
    tns: AacTns = .{},
    spec: [1024]f32 = @splat(0),
    qspec: [1024]i32 = @splat(0),
};
const AacDec = struct {
    profile: c_int = 2,
    rate_index: usize = 4,
    channels: usize = 2,
    overlap: [8][1024]f32 = @splat(@splat(0)),
    prev_shape: [8]u32 = @splat(0),
    rng: u32 = 0x2545f491,
    unsupported: bool = false,
};
fn aacHuff(br: *BitReader, codes: []const u16, bits: []const u8) ?usize {
    var acc: u32 = 0;
    var len: u8 = 0;
    while (len < 19) {
        acc = (acc << 1) | br.bit();
        len += 1;
        for (codes, 0..) |code, i| {
            if (bits[i] == len and code == acc) return i;
        }
        if (br.pos > br.len * 8 + 19) return null;
    }
    return null;
}
fn aacSfDiff(br: *BitReader) ?i32 {
    var acc: u32 = 0;
    var len: u8 = 0;
    while (len < 19) {
        acc = (acc << 1) | br.bit();
        len += 1;
        for (aac_sf_code, 0..) |code, i| {
            if (aac_sf_bits[i] == len and code == acc) return @as(i32, @intCast(i)) - 60;
        }
        if (br.pos > br.len * 8 + 19) return null;
    }
    return null;
}
fn aacBook(cb: usize) struct { codes: []const u16, bits: []const u8 } {
    return switch (cb) {
        1 => .{ .codes = &aac_codes1, .bits = &aac_bits1 },
        2 => .{ .codes = &aac_codes2, .bits = &aac_bits2 },
        3 => .{ .codes = &aac_codes3, .bits = &aac_bits3 },
        4 => .{ .codes = &aac_codes4, .bits = &aac_bits4 },
        5 => .{ .codes = &aac_codes5, .bits = &aac_bits5 },
        6 => .{ .codes = &aac_codes6, .bits = &aac_bits6 },
        7 => .{ .codes = &aac_codes7, .bits = &aac_bits7 },
        8 => .{ .codes = &aac_codes8, .bits = &aac_bits8 },
        9 => .{ .codes = &aac_codes9, .bits = &aac_bits9 },
        10 => .{ .codes = &aac_codes10, .bits = &aac_bits10 },
        else => .{ .codes = &aac_codes11, .bits = &aac_bits11 },
    };
}
fn aacReadIcsInfo(br: *BitReader, dec: *AacDec, ics: *AacIcs) bool {
    _ = br.bit();
    ics.window_seq = br.read(2);
    ics.window_shape = br.bit();
    if (ics.window_seq == 2) {
        ics.num_windows = 8;
        ics.max_sfb = br.read(4);
        const grouping = br.read(7);
        ics.num_groups = 1;
        ics.group_len = .{ 1, 0, 0, 0, 0, 0, 0, 0 };
        var i: usize = 1;
        while (i < 8) : (i += 1) {
            const shift: u5 = @intCast(7 - i);
            if (((grouping >> shift) & 1) != 0) {
                ics.group_len[ics.num_groups - 1] += 1;
            } else {
                ics.num_groups += 1;
                ics.group_len[ics.num_groups - 1] = 1;
            }
        }
    } else {
        ics.num_windows = 1;
        ics.num_groups = 1;
        ics.group_len = .{ 1, 0, 0, 0, 0, 0, 0, 0 };
        ics.max_sfb = br.read(6);
        const predictor = br.bit();
        if (predictor != 0) dec.unsupported = true;
    }
    const num_swb = if (ics.window_seq == 2) aac_num_swb_short[dec.rate_index] else aac_num_swb_long[dec.rate_index];
    if (ics.max_sfb > num_swb) return false;
    return true;
}
fn aacReadSection(br: *BitReader, ics: *AacIcs) bool {
    const esc_bits: u32 = if (ics.window_seq == 2) 3 else 5;
    const esc_val: u32 = (@as(u32, 1) << @intCast(esc_bits)) - 1;
    for (0..ics.num_groups) |g| {
        var k: usize = 0;
        while (k < ics.max_sfb) {
            const cb = br.read(4);
            if (cb == 12) return false;
            var sect_len: usize = 0;
            while (true) {
                const incr = br.read(esc_bits);
                sect_len += incr;
                if (incr != esc_val) break;
                if (sect_len > 64) return false;
            }
            if (sect_len == 0 or k + sect_len > ics.max_sfb) return false;
            for (0..sect_len) |j| ics.sect_cb[g][k + j] = @intCast(cb);
            k += sect_len;
        }
    }
    return true;
}
fn aacReadScalefactors(br: *BitReader, ics: *AacIcs) bool {
    var sf: i32 = ics.global_gain;
    var is_pos: i32 = 0;
    var noise_nrg: i32 = ics.global_gain - 90;
    var noise_pcm = true;
    for (0..ics.num_groups) |g| {
        for (0..ics.max_sfb) |sfb| {
            const cb = ics.sect_cb[g][sfb];
            if (cb == 0) continue;
            if (cb == 14 or cb == 15) {
                is_pos += aacSfDiff(br) orelse return false;
                ics.is_pos[g][sfb] = is_pos;
            } else if (cb == 13) {
                if (noise_pcm) {
                    noise_pcm = false;
                    noise_nrg += @as(i32, @intCast(br.read(9))) - 256;
                } else {
                    noise_nrg += aacSfDiff(br) orelse return false;
                }
                ics.noise_nrg[g][sfb] = noise_nrg;
            } else {
                sf += aacSfDiff(br) orelse return false;
                if (sf < 0 or sf > 255) return false;
                ics.sf[g][sfb] = sf;
            }
        }
    }
    return true;
}
fn aacReadPulse(br: *BitReader, ics: *AacIcs) void {
    ics.pulse_count = br.read(2) + 1;
    ics.pulse_start_sfb = br.read(6);
    for (0..ics.pulse_count) |i| {
        ics.pulse_offset[i] = br.read(5);
        ics.pulse_amp[i] = @intCast(br.read(4));
    }
}
fn aacReadTns(br: *BitReader, ics: *AacIcs) void {
    ics.tns.present = true;
    const is_short = ics.window_seq == 2;
    for (0..ics.num_windows) |w| {
        ics.tns.n_filt[w] = @intCast(br.read(if (is_short) 1 else 2));
        if (ics.tns.n_filt[w] > 0) {
            ics.tns.coef_res[w] = @intCast(br.bit());
            for (0..ics.tns.n_filt[w]) |f| {
                ics.tns.length[w][f] = @intCast(br.read(if (is_short) 4 else 6));
                ics.tns.order[w][f] = @intCast(br.read(if (is_short) 3 else 5));
                if (ics.tns.order[w][f] > 0) {
                    ics.tns.direction[w][f] = br.bit() != 0;
                    ics.tns.coef_compress[w][f] = br.bit() != 0;
                    const bits: u32 = 3 + ics.tns.coef_res[w] - @as(u32, if (ics.tns.coef_compress[w][f]) 1 else 0);
                    for (0..ics.tns.order[w][f]) |i| {
                        if (i >= 20) { _ = br.read(bits); continue; }
                        const raw: i32 = @intCast(br.read(bits));
                        const sign_bit: i32 = @as(i32, 1) << @intCast(bits - 1);
                        ics.tns.coef[w][f][i] = if ((raw & sign_bit) != 0) raw - (@as(i32, 1) << @intCast(bits)) else raw;
                    }
                }
            }
        }
    }
}
fn aacEscape(br: *BitReader) i32 {
    var n: u32 = 0;
    while (br.bit() != 0) {
        n += 1;
        if (n > 24) break;
    }
    const v = br.read(n + 4);
    return @intCast((@as(u32, 1) << @intCast(n + 4)) + v);
}
fn aacDequant(q: i32, sf: i32) f32 {
    if (q == 0) return 0;
    const aq: f64 = @floatFromInt(if (q < 0) -q else q);
    const mag = pow(aq, 4.0 / 3.0) * pow(2.0, (@as(f64, @floatFromInt(sf)) - 100.0) / 4.0);
    return @floatCast(if (q < 0) -mag else mag);
}
fn aacReadSpectral(br: *BitReader, dec: *AacDec, ics: *AacIcs) bool {
    for (0..1024) |i| { ics.spec[i] = 0; ics.qspec[i] = 0; }
    const is_short = ics.window_seq == 2;
    const swb = if (is_short) aac_swb_short[dec.rate_index] else aac_swb_long[dec.rate_index];
    var win_base: usize = 0;
    for (0..ics.num_groups) |g| {
        for (0..ics.max_sfb) |sfb| {
            const cb = ics.sect_cb[g][sfb];
            if (cb == 0 or cb >= 13) continue;
            const start: usize = swb[sfb];
            const end: usize = swb[sfb + 1];
            const book = aacBook(cb);
            for (0..ics.group_len[g]) |gw| {
                const w = win_base + gw;
                var bin = start;
                while (bin < end) {
                    const idx = aacHuff(br, book.codes, book.bits) orelse return false;
                    var vals: [4]i32 = .{ 0, 0, 0, 0 };
                    var dim: usize = 2;
                    if (cb <= 2) {
                        dim = 4;
                        vals[0] = @as(i32, @intCast(idx / 27)) - 1;
                        vals[1] = @as(i32, @intCast((idx / 9) % 3)) - 1;
                        vals[2] = @as(i32, @intCast((idx / 3) % 3)) - 1;
                        vals[3] = @as(i32, @intCast(idx % 3)) - 1;
                    } else if (cb <= 4) {
                        dim = 4;
                        vals[0] = @intCast(idx / 27);
                        vals[1] = @intCast((idx / 9) % 3);
                        vals[2] = @intCast((idx / 3) % 3);
                        vals[3] = @intCast(idx % 3);
                    } else if (cb <= 6) {
                        vals[0] = @as(i32, @intCast(idx / 9)) - 4;
                        vals[1] = @as(i32, @intCast(idx % 9)) - 4;
                    } else if (cb <= 8) {
                        vals[0] = @intCast(idx / 8);
                        vals[1] = @intCast(idx % 8);
                    } else if (cb <= 10) {
                        vals[0] = @intCast(idx / 13);
                        vals[1] = @intCast(idx % 13);
                    } else {
                        vals[0] = @intCast(idx / 17);
                        vals[1] = @intCast(idx % 17);
                    }
                    const unsigned = cb == 3 or cb == 4 or cb >= 7;
                    if (unsigned) {
                        for (0..dim) |j| {
                            if (vals[j] != 0 and br.bit() != 0) vals[j] = -vals[j];
                        }
                    }
                    if (cb == 11) {
                        for (0..2) |j| {
                            if (vals[j] == 16 or vals[j] == -16) {
                                const sign: i32 = if (vals[j] < 0) -1 else 1;
                                vals[j] = sign * aacEscape(br);
                            }
                        }
                    }
                    for (0..dim) |j| {
                        if (bin + j < end) {
                            const pos = if (is_short) w * 128 + bin + j else bin + j;
                            ics.qspec[pos] = vals[j];
                            ics.spec[pos] = aacDequant(vals[j], ics.sf[g][sfb]);
                        }
                    }
                    bin += dim;
                }
            }
        }
        win_base += ics.group_len[g];
    }
    if (ics.pulse_present) {
        if (ics.pulse_start_sfb >= swb.len - 1) return false;
        var k: usize = swb[ics.pulse_start_sfb];
        for (0..ics.pulse_count) |i| {
            k += ics.pulse_offset[i];
            if (k >= 1024) return false;
            if (ics.qspec[k] < 0) {
                ics.qspec[k] -= ics.pulse_amp[i];
            } else {
                ics.qspec[k] += ics.pulse_amp[i];
            }
            var band: usize = 0;
            while (band + 1 < swb.len and swb[band + 1] <= k) : (band += 1) {}
            const sf = if (band < ics.max_sfb) ics.sf[0][band] else ics.global_gain;
            ics.spec[k] = aacDequant(ics.qspec[k], sf);
        }
    }
    return true;
}
fn aacRand(dec: *AacDec) f32 {
    dec.rng = dec.rng *% 1664525 +% 1013904223;
    const v: f32 = @floatFromInt((dec.rng >> 8) & 0xffffff);
    return v / 8388608.0 - 1.0;
}
fn aacFillNoise(dec: *AacDec, ics: *AacIcs, other: ?*AacIcs, ms_used: ?*[8][51]bool) void {
    const is_short = ics.window_seq == 2;
    const swb = if (is_short) aac_swb_short[dec.rate_index] else aac_swb_long[dec.rate_index];
    var win_base: usize = 0;
    for (0..ics.num_groups) |g| {
        for (0..ics.max_sfb) |sfb| {
            if (ics.sect_cb[g][sfb] == 13) {
                const start: usize = swb[sfb];
                const end: usize = swb[sfb + 1];
                const width = end - start;
                const share = other != null and ms_used != null and ms_used.?[g][sfb] and other.?.sect_cb[g][sfb] == 13;
                for (0..ics.group_len[g]) |gw| {
                    const w = win_base + gw;
                    var energy: f64 = 0;
                    var tmp: [1024]f32 = @splat(0);
                    for (start..end) |bin| {
                        const pos = if (is_short) w * 128 + bin else bin;
                        const r = if (share) other.?.spec[pos] else aacRand(dec);
                        tmp[bin] = r;
                        energy += @as(f64, r) * r;
                    }
                    if (energy <= 0) energy = 1;
                    const target = pow(2.0, @as(f64, @floatFromInt(ics.noise_nrg[g][sfb])) / 2.0);
                    const scale: f32 = @floatCast(sqrt(target / energy));
                    _ = width;
                    for (start..end) |bin| {
                        const pos = if (is_short) w * 128 + bin else bin;
                        ics.spec[pos] = tmp[bin] * scale;
                    }
                }
            }
        }
        win_base += ics.group_len[g];
    }
}
fn aacApplyPair(dec: *AacDec, left: *AacIcs, right: *AacIcs, ms_mask: u32, ms_used: *[8][51]bool) void {
    const is_short = left.window_seq == 2;
    const swb = if (is_short) aac_swb_short[dec.rate_index] else aac_swb_long[dec.rate_index];
    aacFillNoise(dec, left, null, null);
    aacFillNoise(dec, right, left, ms_used);
    var win_base: usize = 0;
    for (0..left.num_groups) |g| {
        for (0..left.max_sfb) |sfb| {
            const cb_r = right.sect_cb[g][sfb];
            const start: usize = swb[sfb];
            const end: usize = swb[sfb + 1];
            for (0..left.group_len[g]) |gw| {
                const w = win_base + gw;
                for (start..end) |bin| {
                    const pos = if (is_short) w * 128 + bin else bin;
                    if (cb_r == 14 or cb_r == 15) {
                        const sign: f64 = if (cb_r == 14) -1 else 1;
                        const scale = sign * pow(0.5, @as(f64, @floatFromInt(right.is_pos[g][sfb])) / 4.0);
                        right.spec[pos] = @floatCast(@as(f64, left.spec[pos]) * scale);
                    } else if (ms_mask == 2 or (ms_mask == 1 and ms_used[g][sfb])) {
                        const m = left.spec[pos];
                        const s = right.spec[pos];
                        left.spec[pos] = m + s;
                        right.spec[pos] = m - s;
                    }
                }
            }
        }
        win_base += left.group_len[g];
    }
}
fn aacTnsApply(dec: *AacDec, ics: *AacIcs) void {
    if (!ics.tns.present) return;
    const is_short = ics.window_seq == 2;
    const swb = if (is_short) aac_swb_short[dec.rate_index] else aac_swb_long[dec.rate_index];
    const num_swb: usize = if (is_short) aac_num_swb_short[dec.rate_index] else aac_num_swb_long[dec.rate_index];
    const tns_max: usize = if (is_short) aac_tns_max_short[dec.rate_index] else aac_tns_max_long[dec.rate_index];
    for (0..ics.num_windows) |w| {
        var start_band: usize = @min(ics.max_sfb, tns_max);
        for (0..ics.tns.n_filt[w]) |f| {
            const order = @min(@as(usize, ics.tns.order[w][f]), if (is_short) @as(usize, 7) else @as(usize, 12));
            const end_band = start_band;
            if (ics.tns.length[w][f] >= start_band) {
                start_band = 0;
            } else {
                start_band -= ics.tns.length[w][f];
            }
            if (order == 0 or end_band == 0) continue;
            var lpc: [21]f64 = @splat(0);
            lpc[0] = 1;
            const r: f64 = if (ics.tns.coef_res[w] != 0) 4 else 3;
            for (0..order) |m| {
                const coef_v: f64 = @floatFromInt(ics.tns.coef[w][f][m]);
                const denom = (pow(2.0, r - 1) + (if (coef_v >= 0) @as(f64, -0.5) else @as(f64, 0.5))) / (3.141592653589793 / 2.0);
                const k = sin(coef_v / denom);
                var tmp: [21]f64 = lpc;
                for (1..m + 1) |i| {
                    tmp[i] = lpc[i] + k * lpc[m - i + 1];
                }
                tmp[m + 1] = k;
                lpc = tmp;
            }
            const lo: usize = if (start_band < num_swb) swb[start_band] else swb[num_swb];
            const hi: usize = if (end_band <= num_swb) swb[end_band] else swb[num_swb];
            if (hi <= lo) continue;
            const base: usize = if (is_short) w * 128 else 0;
            var hist: [20]f64 = @splat(0);
            var n: usize = 0;
            while (n < hi - lo) : (n += 1) {
                const bin = if (ics.tns.direction[w][f]) hi - 1 - n else lo + n;
                var y: f64 = ics.spec[base + bin];
                for (0..order) |i| {
                    y -= lpc[i + 1] * hist[i];
                }
                var i: usize = order;
                while (i > 1) : (i -= 1) hist[i - 1] = hist[i - 2];
                if (order > 0) hist[0] = y;
                ics.spec[base + bin] = @floatCast(y);
            }
        }
    }
}
fn aacBesselI0(x: f64) f64 {
    var sum: f64 = 1;
    var term: f64 = 1;
    var k: f64 = 1;
    while (k < 40) : (k += 1) {
        term *= (x * x / 4.0) / (k * k);
        sum += term;
        if (term < sum * 1e-15) break;
    }
    return sum;
}
var aac_win_long: [2][2048]f64 = @splat(@splat(-1));
var aac_win_short: [2][256]f64 = @splat(@splat(-1));
fn aacWindow(shape: u32, is_short: bool, i: usize, n: usize) f64 {
    if (i >= n) return aacWindow(shape, is_short, 2 * n - 1 - i, n);
    const cache = if (is_short) &aac_win_short[shape] else &aac_win_long[shape];
    if (cache[i] >= 0) return cache[i];
    const v = aacWindowCompute(shape, is_short, i, n);
    cache[i] = v;
    return v;
}
fn aacWindowCompute(shape: u32, is_short: bool, i: usize, n: usize) f64 {
    if (shape == 0) {
        return sin(3.141592653589793 / (2.0 * @as(f64, @floatFromInt(n))) * (@as(f64, @floatFromInt(i)) + 0.5));
    }
    const alpha: f64 = if (is_short) 6.0 else 4.0;
    const nn: f64 = @floatFromInt(n);
    const denom = aacBesselI0(3.141592653589793 * alpha);
    var acc: f64 = 0;
    var j: usize = 0;
    while (j <= i) : (j += 1) {
        const t = (2.0 * @as(f64, @floatFromInt(j)) / nn - 1.0);
        acc += aacBesselI0(3.141592653589793 * alpha * sqrt(@max(0.0, 1.0 - t * t))) / denom;
    }
    var total: f64 = 0;
    j = 0;
    while (j < n) : (j += 1) {
        const t = (2.0 * @as(f64, @floatFromInt(j)) / nn - 1.0);
        total += aacBesselI0(3.141592653589793 * alpha * sqrt(@max(0.0, 1.0 - t * t))) / denom;
    }
    return sqrt(acc / total);
}
fn aacImdct(spec: []const f32, n: usize, out: []f32) void {
    const pi = 3.141592653589793;
    const nn: f64 = @floatFromInt(n);
    for (0..2 * n) |i| {
        var acc: f64 = 0;
        for (0..n) |k| {
            if (spec[k] != 0) {
                acc += @as(f64, spec[k]) * cos(pi / nn * (@as(f64, @floatFromInt(i)) + 0.5 + nn / 2.0) * (@as(f64, @floatFromInt(k)) + 0.5));
            }
        }
        out[i] = @floatCast(acc / nn / 32768.0);
    }
}
fn aacSynthChannel(dec: *AacDec, ch: usize, ics: *AacIcs, out: [*]f32, stride: usize) void {
    var buf: [2048]f32 = @splat(0);
    if (ics.window_seq == 2) {
        for (0..8) |w| {
            var tmp: [256]f32 = @splat(0);
            aacImdct(ics.spec[w * 128 .. w * 128 + 128], 128, &tmp);
            for (0..256) |i| {
                const shape = if (i < 128) dec.prev_shape[ch] else ics.window_shape;
                const win = aacWindow(shape, true, i, 128);
                buf[448 + w * 128 + i] += @floatCast(@as(f64, tmp[i]) * win);
            }
            dec.prev_shape[ch] = ics.window_shape;
        }
    } else {
        var tmp: [2048]f32 = @splat(0);
        aacImdct(ics.spec[0..1024], 1024, &tmp);
        for (0..2048) |i| {
            var win: f64 = 0;
            if (ics.window_seq == 0) {
                const shape = if (i < 1024) dec.prev_shape[ch] else ics.window_shape;
                win = aacWindow(shape, false, i, 1024);
            } else if (ics.window_seq == 1) {
                if (i < 1024) {
                    win = aacWindow(dec.prev_shape[ch], false, i, 1024);
                } else if (i < 1472) {
                    win = 1;
                } else if (i < 1600) {
                    win = aacWindow(ics.window_shape, true, i - 1472 + 128, 128);
                } else {
                    win = 0;
                }
            } else {
                if (i < 448) {
                    win = 0;
                } else if (i < 576) {
                    win = aacWindow(dec.prev_shape[ch], true, i - 448, 128);
                } else if (i < 1024) {
                    win = 1;
                } else {
                    win = aacWindow(ics.window_shape, false, i, 1024);
                }
            }
            buf[i] = @floatCast(@as(f64, tmp[i]) * win);
        }
        dec.prev_shape[ch] = ics.window_shape;
    }
    for (0..1024) |i| {
        out[i * stride + ch] = dec.overlap[ch][i] + buf[i];
        dec.overlap[ch][i] = buf[1024 + i];
    }
}
fn aacDecodeIcs(br: *BitReader, dec: *AacDec, ics: *AacIcs, common: ?*const AacIcs) bool {
    ics.global_gain = @intCast(br.read(8));
    if (common) |common_ics| {
        ics.window_seq = common_ics.window_seq;
        ics.window_shape = common_ics.window_shape;
        ics.max_sfb = common_ics.max_sfb;
        ics.num_windows = common_ics.num_windows;
        ics.num_groups = common_ics.num_groups;
        ics.group_len = common_ics.group_len;
    } else {
        if (!aacReadIcsInfo(br, dec, ics)) return false;
    }
    if (!aacReadSection(br, ics)) return false;
    if (!aacReadScalefactors(br, ics)) return false;
    ics.pulse_present = false;
    if (br.bit() != 0 and ics.window_seq != 2) {
        ics.pulse_present = true;
        aacReadPulse(br, ics);
    }
    ics.tns = .{};
    if (br.bit() != 0) aacReadTns(br, ics);
    if (br.bit() != 0) dec.unsupported = true;
    if (!aacReadSpectral(br, dec, ics)) return false;
    return true;
}
fn aacSkipPce(br: *BitReader, dec: *AacDec) bool {
    _ = br.read(4);
    _ = br.read(2);
    const pce_rate = br.read(4);
    if (pce_rate >= 13) {
        dec.unsupported = true;
        return false;
    }
    if (dec.rate_index != pce_rate) {
        dec.unsupported = true;
        return false;
    }
    dec.rate_index = pce_rate;
    const num_front = br.read(4);
    const num_side = br.read(3);
    const num_back = br.read(3);
    const num_lfe = br.read(2);
    const num_assoc = br.read(3);
    const num_cc = br.read(4);
    if (br.bit() != 0) _ = br.read(4);
    if (br.bit() != 0) _ = br.read(4);
    if (br.bit() != 0) _ = br.read(3);
    var channels: usize = 0;
    for (0..num_front) |_| {
        channels += if (br.bit() != 0) 2 else 1;
        _ = br.read(4);
    }
    for (0..num_side) |_| {
        channels += if (br.bit() != 0) 2 else 1;
        _ = br.read(4);
    }
    for (0..num_back) |_| {
        channels += if (br.bit() != 0) 2 else 1;
        _ = br.read(4);
    }
    for (0..num_lfe) |_| {
        channels += 1;
        _ = br.read(4);
    }
    for (0..num_assoc) |_| _ = br.read(4);
    for (0..num_cc) |_| {
        _ = br.bit();
        _ = br.read(4);
    }
    if (channels == 0 or channels > 8) {
        dec.unsupported = true;
        return false;
    }
    if (dec.channels != 0 and dec.channels != channels) {
        dec.unsupported = true;
        return false;
    }
    dec.channels = channels;
    br.pos = (br.pos + 7) / 8 * 8;
    const comment = br.read(8);
    br.pos += comment * 8;
    return true;
}
fn aacDecodeRawBlock(dec: *AacDec, data: [*]const u8, len: usize, out: [*]f32) bool {
    var end_pos: usize = 0;
    return aacDecodeRawBlockAt(dec, data, len, 0, out, &end_pos);
}
fn aacDecodeRawBlockAt(dec: *AacDec, data: [*]const u8, len: usize, start_pos: usize, out: [*]f32, end_pos: *usize) bool {
    var br = BitReader{ .data = data, .len = len, .pos = start_pos };
    defer end_pos.* = br.pos;
    var ch: usize = 0;
    var guard: usize = 0;
    while (guard < 64) : (guard += 1) {
        if (br.pos + 3 > len * 8) break;
        const id = br.read(3);
        if (id == 7) break;
        if (ch >= dec.channels and id != 6) break;
        if (id == 2 or id == 3) {
            dec.unsupported = true;
            return false;
        }
        if (id == 0) {
            _ = br.read(4);
            if (ch >= 8) return false;
            var ics = AacIcs{};
            if (!aacDecodeIcs(&br, dec, &ics, null)) return false;
            aacFillNoise(dec, &ics, null, null);
            aacTnsApply(dec, &ics);
            aacSynthChannel(dec, ch, &ics, out, dec.channels);
            ch += 1;
        } else if (id == 1) {
            _ = br.read(4);
            if (ch + 1 >= 8 and dec.channels > ch + 1) return false;
            const common_window = br.bit() != 0;
            var common = AacIcs{};
            var ms_mask: u32 = 0;
            var ms_used: [8][51]bool = @splat(@splat(false));
            if (common_window) {
                if (!aacReadIcsInfo(&br, dec, &common)) return false;
                ms_mask = br.read(2);
                if (ms_mask == 1) {
                    for (0..common.num_groups) |g| {
                        for (0..common.max_sfb) |sfb| {
                            ms_used[g][sfb] = br.bit() != 0;
                        }
                    }
                } else if (ms_mask == 3) {
                    return false;
                }
            }
            var left = AacIcs{};
            var right = AacIcs{};
            if (!aacDecodeIcs(&br, dec, &left, if (common_window) &common else null)) return false;
            const right_start = br.pos;
            if (!aacDecodeIcs(&br, dec, &right, if (common_window) &common else null)) {
                const unsupported_before = dec.unsupported;
                var found = false;
                var best_end: usize = 0;
                var best_right = AacIcs{};
                var best_unsupported = false;
                var delta: i32 = -96;
                while (delta <= 96) : (delta += 1) {
                    if (delta == 0) continue;
                    const cand: i64 = @as(i64, @intCast(right_start)) + delta;
                    if (cand < 0) continue;
                    var trial_br = BitReader{ .data = data, .len = len, .pos = @intCast(cand) };
                    var trial = AacIcs{};
                    dec.unsupported = unsupported_before;
                    if (aacDecodeIcs(&trial_br, dec, &trial, if (common_window) &common else null) and trial_br.pos <= len * 8 and trial_br.pos + 512 >= len * 8) {
                        if (!found or trial_br.pos > best_end) {
                            found = true;
                            best_end = trial_br.pos;
                            best_right = trial;
                            best_unsupported = dec.unsupported;
                            br.pos = trial_br.pos;
                        }
                    }
                }
                dec.unsupported = unsupported_before or best_unsupported;
                if (!found) return false;
                right = best_right;
            }
            if (common_window) {
                aacApplyPair(dec, &left, &right, ms_mask, &ms_used);
            } else {
                aacFillNoise(dec, &left, null, null);
                aacFillNoise(dec, &right, null, null);
            }
            aacTnsApply(dec, &left);
            aacTnsApply(dec, &right);
            aacSynthChannel(dec, ch, &left, out, dec.channels);
            if (ch + 1 < dec.channels) aacSynthChannel(dec, ch + 1, &right, out, dec.channels);
            ch += 2;
        } else if (id == 5) {
            if (!aacSkipPce(&br, dec)) return false;
        } else if (id == 4) {
            _ = br.read(4);
            const align_flag = br.bit();
            var count: usize = br.read(8);
            if (count == 255) count += br.read(8);
            if (align_flag != 0) br.pos = (br.pos + 7) / 8 * 8;
            br.pos += count * 8;
        } else if (id == 6) {
            var count: usize = br.read(4);
            if (count == 15) count += br.read(8) - 1;
            const start = br.pos;
            if (count > 0) {
                const ext_type = br.read(4);
                if (ext_type == 11 or ext_type == 13 or ext_type == 14) dec.unsupported = true;
            }
            br.pos = start + count * 8;
        } else {
            if (ch > 0) break;
            return false;
        }
        if (dec.unsupported) return false;
    }
    return ch > 0;
}
fn aacRateIndex(rate: c_int) ?usize {
    for (aac_sample_rates, 0..) |r, i| {
        if (r == rate) return i;
    }
    return null;
}
export fn if_aac_decode_adts(data: ?[*]const u8, len: usize, out: ?*Pcm, info: ?*AacInfo, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.samples = null;
    o.frames = 0;
    o.channels = 0;
    o.sample_rate = 0;
    var inf: AacInfo = undefined;
    _ = c.memset(@ptrCast(&inf), 0, @sizeOf(AacInfo));
    if (if_aac_parse_adts(d, len, &inf) != abi.OK) {
        abi.setErr(err, errcap, "not adts aac");
        return abi.ERR_PARSE;
    }
    if (inf.profile != 1 and inf.profile != 2) {
        abi.setErr(err, errcap, "aac profile unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    if (inf.channels < 0 or inf.channels > 8) {
        abi.setErr(err, errcap, "aac channel configuration unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    const rate_index = aacRateIndex(inf.sample_rate) orelse return abi.ERR_PARSE;
    var pce_channels: usize = 0;
    if (inf.channels == 0) {
        var scan_pos: usize = 0;
        if (len >= 10 and d[0] == 'I' and d[1] == 'D' and d[2] == '3') {
            const tag_size = (@as(usize, d[6] & 0x7f) << 21) | (@as(usize, d[7] & 0x7f) << 14) | (@as(usize, d[8] & 0x7f) << 7) | @as(usize, d[9] & 0x7f);
            scan_pos = 10 + tag_size;
            if ((d[5] & 0x10) != 0) scan_pos += 10;
        }
        while (scan_pos < len) {
            var frame0: AacInfo = undefined;
            _ = c.memset(@ptrCast(&frame0), 0, @sizeOf(AacInfo));
            if (aacAdtsAt(d, len, scan_pos, &frame0)) {
                var probe = AacDec{ .profile = inf.profile, .rate_index = rate_index, .channels = 0 };
                var br0 = BitReader{ .data = d + scan_pos + frame0.header_length, .len = frame0.frame_length - frame0.header_length, .pos = 0 };
                if (br0.read(3) == 5 and aacSkipPce(&br0, &probe)) pce_channels = probe.channels;
                break;
            }
            scan_pos += 1;
            if (scan_pos > 65536) break;
        }
        if (pce_channels == 0) {
            abi.setErr(err, errcap, "aac channel configuration unsupported");
            return abi.ERR_UNSUPPORTED;
        }
    }
    var dec = AacDec{ .profile = inf.profile, .rate_index = rate_index, .channels = if (inf.channels == 0) pce_channels else if (inf.channels == 7) 8 else @intCast(inf.channels) };
    const channels = dec.channels;
    if (inf.frame_count > 65536) return abi.ERR_OOM;
    const cap_frames = inf.frame_count * 1024 * 4;
    if (!pcmInit(o, cap_frames, @intCast(channels), inf.sample_rate)) return abi.ERR_OOM;
    const buf = o.samples.?;
    var pos: usize = 0;
    if (len >= 10 and d[0] == 'I' and d[1] == 'D' and d[2] == '3') {
        const tag_size = (@as(usize, d[6] & 0x7f) << 21) | (@as(usize, d[7] & 0x7f) << 14) | (@as(usize, d[8] & 0x7f) << 7) | @as(usize, d[9] & 0x7f);
        pos = 10 + tag_size;
        if ((d[5] & 0x10) != 0) pos += 10;
    }
    var frames_done: usize = 0;
    var blocks_done: usize = 0;
    while (pos < len) {
        var frame: AacInfo = undefined;
        _ = c.memset(@ptrCast(&frame), 0, @sizeOf(AacInfo));
        if (!aacAdtsAt(d, len, pos, &frame)) {
            if (blocks_done == 0) {
                pos += 1;
                if (pos > 65536) break;
                continue;
            }
            break;
        }
        if (frame.profile != inf.profile or frame.sample_rate != inf.sample_rate or frame.channels != inf.channels) {
            abi.setErr(err, errcap, "aac adts parameters changed");
            if_pcm_free(o);
            return abi.ERR_UNSUPPORTED;
        }
        const payload = pos + frame.header_length;
        const payload_len = frame.frame_length - frame.header_length;
        const raw_blocks: usize = @intCast(frame.num_raw_blocks + 1);
        var bit_pos: usize = 0;
        var frame_ok = true;
        for (0..raw_blocks) |rb| {
            if (frames_done + 1024 > cap_frames) {
                frame_ok = false;
                break;
            }
            var end_pos: usize = bit_pos;
            if (!aacDecodeRawBlockAt(&dec, d + payload, payload_len, bit_pos, buf + frames_done * channels, &end_pos)) {
                frame_ok = false;
                break;
            }
            frames_done += 1024;
            blocks_done += 1;
            bit_pos = (end_pos + 7) / 8 * 8;
            _ = rb;
        }
        if (!frame_ok) {
            if (blocks_done == 0 or dec.unsupported) {
                abi.setErr(err, errcap, if (dec.unsupported) "aac-lc feature unsupported" else "aac frame decode failed");
                if_pcm_free(o);
                return if (dec.unsupported) abi.ERR_UNSUPPORTED else abi.ERR_PARSE;
            }
            break;
        }
        pos += frame.frame_length;
    }
    if (blocks_done == 0) {
        if_pcm_free(o);
        abi.setErr(err, errcap, "no aac frames decoded");
        return abi.ERR_PARSE;
    }
    o.frames = frames_done;
    o.channels = @intCast(channels);
    if (info) |p| p.* = inf;
    return abi.OK;
}
const AacMp4Samples = struct {
    sizes: ?[*]u32 = null,
    size_count: usize = 0,
    offsets: ?[*]u64 = null,
    capacity: usize = 0,
    chunk_offsets: ?[*]u64 = null,
    chunk_count: usize = 0,
    stsc: ?[*]u32 = null,
    stsc_count: usize = 0,
};
fn aacMp4TrakIsAudio(d: [*]const u8, start: usize, end: usize, depth: u32) bool {
    if (depth > 12) return false;
    var pos = start;
    while (pos + 8 <= end) {
        var size: u64 = rd32be(d, pos);
        var hdr: usize = 8;
        if (size == 1) {
            if (pos + 16 > end) return false;
            size = (@as(u64, rd32be(d, pos + 8)) << 32) | rd32be(d, pos + 12);
            hdr = 16;
        } else if (size == 0) {
            size = end - pos;
        }
        if (size < hdr or size > end - pos) return false;
        const box_end = pos + @as(usize, @intCast(size));
        const body = pos + hdr;
        if (tagEq(d, pos + 4, "hdlr") and body + 12 <= box_end and tagEq(d, body + 8, "soun")) return true;
        if (tagEq(d, pos + 4, "stsd")) {
            var i = body;
            while (i + 4 <= box_end) : (i += 1) {
                if (tagEq(d, i, "mp4a") or tagEq(d, i, "Opus")) return true;
            }
        }
        if (tagEq(d, pos + 4, "mdia") or tagEq(d, pos + 4, "minf") or tagEq(d, pos + 4, "stbl")) {
            if (aacMp4TrakIsAudio(d, body, box_end, depth + 1)) return true;
        }
        pos = box_end;
    }
    return false;
}
fn aacMp4Collect(d: [*]const u8, len: usize, start: usize, end: usize, depth: u32, s: *AacMp4Samples) void {
    aacMp4CollectIn(d, len, start, end, depth, s, false);
}
fn aacMp4CollectIn(d: [*]const u8, len: usize, start: usize, end: usize, depth: u32, s: *AacMp4Samples, in_audio: bool) void {
    if (depth > 12) return;
    var pos = start;
    while (pos + 8 <= end and pos + 8 <= len) {
        var size: u64 = rd32be(d, pos);
        var hdr: usize = 8;
        if (size == 1) {
            if (pos + 16 > end) return;
            size = (@as(u64, rd32be(d, pos + 8)) << 32) | rd32be(d, pos + 12);
            hdr = 16;
        } else if (size == 0) {
            size = end - pos;
        }
        if (size < hdr or size > end - pos) return;
        const box_end = pos + @as(usize, @intCast(size));
        const body = pos + hdr;
        if (in_audio and tagEq(d, pos + 4, "stsz") and body + 12 <= box_end) {
            const sample_size = rd32be(d, body + 4);
            const count = rd32be(d, body + 8);
            if (count > 0 and count < 10000000 and (sample_size != 0 or body + 12 + @as(usize, count) * 4 <= box_end) and s.sizes == null) {
                const raw = c.malloc(count * 4) orelse return;
                s.sizes = @ptrCast(@alignCast(raw));
                s.size_count = count;
                for (0..count) |i| {
                    s.sizes.?[i] = if (sample_size != 0) sample_size else if (body + 12 + i * 4 + 4 <= box_end) rd32be(d, body + 12 + i * 4) else 0;
                }
            }
        } else if (in_audio and (tagEq(d, pos + 4, "stco") or tagEq(d, pos + 4, "co64")) and body + 8 <= box_end) {
            const is64 = tagEq(d, pos + 4, "co64");
            const count = rd32be(d, body + 4);
            if (count > 0 and count < 10000000 and body + 8 + @as(usize, count) * (if (is64) @as(usize, 8) else @as(usize, 4)) <= box_end and s.chunk_offsets == null) {
                const raw = c.malloc(count * 8) orelse return;
                s.chunk_offsets = @ptrCast(@alignCast(raw));
                s.chunk_count = count;
                for (0..count) |i| {
                    if (is64) {
                        const off = body + 8 + i * 8;
                        s.chunk_offsets.?[i] = if (off + 8 <= box_end) (@as(u64, rd32be(d, off)) << 32) | rd32be(d, off + 4) else 0;
                    } else {
                        const off = body + 8 + i * 4;
                        s.chunk_offsets.?[i] = if (off + 4 <= box_end) rd32be(d, off) else 0;
                    }
                }
            }
        } else if (in_audio and tagEq(d, pos + 4, "stsc") and body + 8 <= box_end) {
            const count = rd32be(d, body + 4);
            if (count > 0 and count < 1000000 and body + 8 + @as(usize, count) * 12 <= box_end and s.stsc == null) {
                const raw = c.malloc(count * 12) orelse return;
                s.stsc = @ptrCast(@alignCast(raw));
                s.stsc_count = count;
                for (0..count) |i| {
                    for (0..3) |j| {
                        const off = body + 8 + i * 12 + j * 4;
                        s.stsc.?[i * 3 + j] = if (off + 4 <= box_end) rd32be(d, off) else 0;
                    }
                }
            }
        } else if (tagEq(d, pos + 4, "trak")) {
            if (aacMp4TrakIsAudio(d, body, box_end, 0)) aacMp4CollectIn(d, len, body, box_end, depth + 1, s, true);
        } else if (tagEq(d, pos + 4, "moov") or tagEq(d, pos + 4, "mdia") or tagEq(d, pos + 4, "minf") or tagEq(d, pos + 4, "stbl") or tagEq(d, pos + 4, "edts") or tagEq(d, pos + 4, "dinf")) {
            aacMp4CollectIn(d, len, body, box_end, depth + 1, s, in_audio);
        }
        pos = box_end;
    }
}
fn aacMp4BoxSize(d: [*]const u8, pos: usize, end: usize, hdr: *usize) ?usize {
    if (pos + 8 > end) return null;
    var size: u64 = rd32be(d, pos);
    hdr.* = 8;
    if (size == 1) {
        if (pos + 16 > end) return null;
        size = (@as(u64, rd32be(d, pos + 8)) << 32) | rd32be(d, pos + 12);
        hdr.* = 16;
    } else if (size == 0) {
        size = end - pos;
    }
    if (size < hdr.* or size > end - pos) return null;
    return @intCast(size);
}
fn aacMp4FindAudioTrack(d: [*]const u8, start: usize, end: usize, depth: u32, track_id: *u32, in_trak: bool, cur_id: u32) void {
    if (depth > 8 or track_id.* != 0) return;
    var pos = start;
    var local_id = cur_id;
    while (pos + 8 <= end) {
        var hdr: usize = 8;
        const size = aacMp4BoxSize(d, pos, end, &hdr) orelse return;
        const box_end = pos + size;
        const body = pos + hdr;
        if (tagEq(d, pos + 4, "trak")) {
            aacMp4FindAudioTrack(d, body, box_end, depth + 1, track_id, true, 0);
        } else if (in_trak and tagEq(d, pos + 4, "tkhd") and body + 4 <= box_end) {
            const version = d[body];
            const id_off = if (version == 1) body + 4 + 16 else body + 4 + 8;
            if (id_off + 4 <= box_end) local_id = rd32be(d, id_off);
        } else if (in_trak and (tagEq(d, pos + 4, "mp4a") or tagEq(d, pos + 4, "Opus"))) {
            if (local_id != 0) track_id.* = local_id;
            return;
        } else if (tagEq(d, pos + 4, "moov") or tagEq(d, pos + 4, "mdia") or tagEq(d, pos + 4, "minf") or tagEq(d, pos + 4, "stbl")) {
            aacMp4FindAudioTrack(d, body, box_end, depth + 1, track_id, in_trak, local_id);
            if (track_id.* != 0) return;
        } else if (tagEq(d, pos + 4, "stsd") and body + 8 <= box_end) {
            aacMp4FindAudioTrack(d, body + 8, box_end, depth + 1, track_id, in_trak, local_id);
            if (track_id.* != 0) return;
        }
        pos = box_end;
    }
}
fn aacMp4PushSample(s: *AacMp4Samples, offset: u64, size: u32) bool {
    if (size == 0 or s.size_count >= 10000000) return false;
    const need = s.size_count + 1;
    if (need > s.capacity) {
        var nc = if (s.capacity == 0) @as(usize, 256) else s.capacity * 2;
        while (nc < need) nc *= 2;
        if (nc > 10000000) nc = 10000000;
        const ns: ?[*]u32 = @ptrCast(@alignCast(c.realloc(if (s.sizes) |p| @ptrCast(p) else null, nc * 4)));
        if (ns == null) return false;
        s.sizes = ns;
        const no: ?[*]u64 = @ptrCast(@alignCast(c.realloc(if (s.offsets) |p| @ptrCast(p) else null, nc * 8)));
        if (no == null) return false;
        s.offsets = no;
        s.capacity = nc;
    }
    s.sizes.?[s.size_count] = size;
    s.offsets.?[s.size_count] = offset;
    s.size_count = need;
    return true;
}
fn aacMp4CollectFragmented(d: [*]const u8, len: usize, s: *AacMp4Samples) void {
    var audio_track: u32 = 0;
    aacMp4FindAudioTrack(d, 0, len, 0, &audio_track, false, 0);
    if (audio_track == 0) return;
    var pos: usize = 0;
    var prev_data_end: u64 = 0;
    while (pos + 8 <= len) {
        var hdr: usize = 8;
        const size = aacMp4BoxSize(d, pos, len, &hdr) orelse return;
        const box_end = pos + size;
        if (tagEq(d, pos + 4, "moof")) {
            var tpos = pos + hdr;
            while (tpos + 8 <= box_end) {
                var thdr: usize = 8;
                const tsize = aacMp4BoxSize(d, tpos, box_end, &thdr) orelse break;
                const tend = tpos + tsize;
                if (tagEq(d, tpos + 4, "traf")) {
                    var track_id: u32 = 0;
                    var tfhd_flags: u32 = 0;
                    var base_offset: ?u64 = null;
                    var default_size: u32 = 0;
                    var data_pos: ?u64 = null;
                    var cpos = tpos + thdr;
                    while (cpos + 8 <= tend) {
                        var chdr: usize = 8;
                        const csize = aacMp4BoxSize(d, cpos, tend, &chdr) orelse break;
                        const cend = cpos + csize;
                        const cbody = cpos + chdr;
                        if (tagEq(d, cpos + 4, "tfhd") and cbody + 8 <= cend) {
                            tfhd_flags = rd32be(d, cbody) & 0xffffff;
                            track_id = rd32be(d, cbody + 4);
                            var p = cbody + 8;
                            if ((tfhd_flags & 0x000001) != 0) {
                                if (p + 8 <= cend) base_offset = (@as(u64, rd32be(d, p)) << 32) | rd32be(d, p + 4);
                                p += 8;
                            }
                            if ((tfhd_flags & 0x000002) != 0) p += 4;
                            if ((tfhd_flags & 0x000008) != 0) p += 4;
                            if ((tfhd_flags & 0x000010) != 0) {
                                if (p + 4 <= cend) default_size = rd32be(d, p);
                                p += 4;
                            }
                        } else if (track_id == audio_track and tagEq(d, cpos + 4, "trun") and cbody + 8 <= cend) {
                            const trun_flags = rd32be(d, cbody) & 0xffffff;
                            const count = rd32be(d, cbody + 4);
                            var p = cbody + 8;
                            var data_offset: ?i64 = null;
                            if ((trun_flags & 0x000001) != 0) {
                                if (p + 4 <= cend) data_offset = @as(i32, @bitCast(rd32be(d, p)));
                                p += 4;
                            }
                            if ((trun_flags & 0x000004) != 0) p += 4;
                            const base: u64 = if ((tfhd_flags & 0x020000) != 0) @intCast(pos) else if (base_offset) |b| b else prev_data_end;
                            var sample_pos: u64 = if (data_offset) |off| blk: {
                                if (off >= 0) break :blk base + @as(u64, @intCast(off));
                                const neg = @as(u64, @intCast(-off));
                                break :blk if (base > neg) base - neg else 0;
                            } else if (data_pos) |dp| dp else base;
                            var i: u32 = 0;
                            while (i < count) : (i += 1) {
                                var ssize = default_size;
                                if ((trun_flags & 0x000100) != 0) p += 4;
                                if ((trun_flags & 0x000200) != 0) {
                                    if (p + 4 <= cend) ssize = rd32be(d, p);
                                    p += 4;
                                }
                                if ((trun_flags & 0x000400) != 0) p += 4;
                                if ((trun_flags & 0x000800) != 0) p += 4;
                                if (p > cend) break;
                                if (ssize != 0 and sample_pos + ssize <= len) {
                                    if (!aacMp4PushSample(s, sample_pos, ssize)) return;
                                }
                                sample_pos += ssize;
                            }
                            data_pos = sample_pos;
                            prev_data_end = sample_pos;
                        }
                        cpos = cend;
                    }
                }
                tpos = tend;
            }
        }
        pos = box_end;
    }
}
export fn if_aac_decode_mp4(data: ?[*]const u8, len: usize, out: ?*Pcm, info: ?*AacInfo, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    return aacDecodeMp4Range(d, len, o, info, err, errcap, 0, ~@as(usize, 0));
}
fn aacProbePceChannels(d: [*]const u8, len: usize, off: usize, size: usize, profile: c_int, rate_index: usize) usize {
    if (size == 0 or off > len or size > len - off) return 0;
    var probe = AacDec{ .profile = profile, .rate_index = rate_index, .channels = 0 };
    var br = BitReader{ .data = d + off, .len = size, .pos = 0 };
    if (br.read(3) != 5) return 0;
    if (!aacSkipPce(&br, &probe)) return 0;
    return probe.channels;
}
fn aacMp4OffsetInRange(off64: u64, size: usize, len: usize) ?usize {
    if (off64 > @as(u64, @intCast(len))) return null;
    const off: usize = @intCast(off64);
    if (size > len - off) return null;
    return off;
}
fn aacCopyRange(dst: [*]f32, stored: *usize, block: [*]const f32, channels: usize, decoded: usize, from: usize, to: usize) void {
    const lo = if (decoded < from) from - decoded else 0;
    const hi = if (decoded + 1024 > to) (if (to > decoded) to - decoded else 0) else 1024;
    if (hi <= lo) return;
    @memcpy(dst[stored.* * channels .. (stored.* + hi - lo) * channels], block[lo * channels .. hi * channels]);
    stored.* += hi - lo;
}
fn aacDecodeMp4Range(d: [*]const u8, len: usize, o: *Pcm, info: ?*AacInfo, err: ?[*]u8, errcap: usize, from: usize, to: usize) c_int {
    o.samples = null;
    o.frames = 0;
    o.channels = 0;
    o.sample_rate = 0;
    var inf: AacInfo = undefined;
    _ = c.memset(@ptrCast(&inf), 0, @sizeOf(AacInfo));
    if (if_aac_parse_mp4(d, len, &inf) != abi.OK) {
        abi.setErr(err, errcap, "not mp4 aac");
        return abi.ERR_PARSE;
    }
    if (inf.profile != 1 and inf.profile != 2) {
        abi.setErr(err, errcap, "aac profile unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    if (inf.channels < 0 or inf.channels > 8 or inf.sample_rate <= 0) {
        abi.setErr(err, errcap, "aac mp4 config unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    const rate_index = aacRateIndex(inf.sample_rate) orelse {
        abi.setErr(err, errcap, "aac mp4 sample rate unsupported");
        return abi.ERR_UNSUPPORTED;
    };
    var samples = AacMp4Samples{};
    aacMp4Collect(d, len, 0, len, 0, &samples);
    defer {
        if (samples.sizes) |p| c.free(@ptrCast(p));
        if (samples.chunk_offsets) |p| c.free(@ptrCast(p));
        if (samples.stsc) |p| c.free(@ptrCast(p));
        if (samples.offsets) |p| c.free(@ptrCast(p));
    }
    if (samples.size_count == 0 or samples.chunk_count == 0 or samples.stsc_count == 0) {
        if (samples.sizes) |p| c.free(@ptrCast(p));
        samples.sizes = null;
        samples.size_count = 0;
        aacMp4CollectFragmented(d, len, &samples);
        if (samples.size_count != 0 and samples.offsets != null) {
            if (inf.channels == 0) {
                const probed = aacProbePceChannels(d, len, aacMp4OffsetInRange(samples.offsets.?[0], samples.sizes.?[0], len) orelse len, samples.sizes.?[0], inf.profile, rate_index);
                if (probed == 0) {
                    abi.setErr(err, errcap, "aac mp4 channel configuration unsupported");
                    return abi.ERR_UNSUPPORTED;
                }
                inf.channels = @intCast(probed);
            }
            var fdec = AacDec{ .profile = inf.profile, .rate_index = rate_index, .channels = if (inf.channels == 7) 8 else @intCast(inf.channels) };
            const fchannels = fdec.channels;
            const fcap = if (to == ~@as(usize, 0)) samples.size_count * 1024 else @min(samples.size_count * 1024, to - from);
            if (!pcmInit(o, fcap, @intCast(fchannels), inf.sample_rate)) return abi.ERR_OOM;
            const fbuf = o.samples.?;
            var fframes: usize = 0;
            var fstored: usize = 0;
            var fblock: [8192]f32 = undefined;
            for (0..samples.size_count) |i| {
                if (to != ~@as(usize, 0) and fframes >= to) break;
                const ssize: usize = samples.sizes.?[i];
                if (fframes + 1024 + 2048 <= from) {
                    fframes += 1024;
                    continue;
                }
                const off = aacMp4OffsetInRange(samples.offsets.?[i], ssize, len) orelse continue;
                if (!aacDecodeRawBlock(&fdec, d + off, ssize, &fblock)) {
                    if ((fframes <= from and fstored == 0) or fdec.unsupported) {
                        abi.setErr(err, errcap, if (fdec.unsupported) "aac-lc feature unsupported" else "aac mp4 frame decode failed");
                        if_pcm_free(o);
                        return if (fdec.unsupported) abi.ERR_UNSUPPORTED else abi.ERR_PARSE;
                    }
                    break;
                }
                aacCopyRange(fbuf, &fstored, &fblock, fchannels, fframes, from, to);
                fframes += 1024;
            }
            if (fframes == 0) {
                if_pcm_free(o);
                abi.setErr(err, errcap, "no aac mp4 frames decoded");
                return abi.ERR_PARSE;
            }
            o.frames = fstored;
            if (info) |pp| pp.* = inf;
            return abi.OK;
        }
        abi.setErr(err, errcap, "aac mp4 sample table unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    if (inf.channels == 0) {
        const probed = aacProbePceChannels(d, len, aacMp4OffsetInRange(samples.chunk_offsets.?[0], samples.sizes.?[0], len) orelse len, samples.sizes.?[0], inf.profile, rate_index);
        if (probed == 0) {
            abi.setErr(err, errcap, "aac mp4 channel configuration unsupported");
            return abi.ERR_UNSUPPORTED;
        }
        inf.channels = @intCast(probed);
    }
    var dec = AacDec{ .profile = inf.profile, .rate_index = rate_index, .channels = if (inf.channels == 7) 8 else @intCast(inf.channels) };
    const channels = dec.channels;
    const cap = if (to == ~@as(usize, 0)) samples.size_count * 1024 else @min(samples.size_count * 1024, to - from);
    if (!pcmInit(o, cap, @intCast(channels), inf.sample_rate)) return abi.ERR_OOM;
    const buf = o.samples.?;
    var sample_idx: usize = 0;
    var frames_done: usize = 0;
    var stored: usize = 0;
    var block: [8192]f32 = undefined;
    for (0..samples.chunk_count) |chunk| {
        if (to != ~@as(usize, 0) and frames_done >= to) break;
        var per_chunk: usize = 0;
        for (0..samples.stsc_count) |i| {
            const first = samples.stsc.?[i * 3];
            if (first >= 1 and first - 1 <= chunk) per_chunk = samples.stsc.?[i * 3 + 1];
        }
        var off64: u64 = samples.chunk_offsets.?[chunk];
        for (0..per_chunk) |_| {
            if (sample_idx >= samples.size_count) break;
            const ssize: usize = samples.sizes.?[sample_idx];
            sample_idx += 1;
            if (frames_done + 1024 + 2048 <= from) {
                frames_done += 1024;
                off64 += ssize;
                continue;
            }
            const off = aacMp4OffsetInRange(off64, ssize, len) orelse {
                off64 += ssize;
                continue;
            };
            if (ssize == 0) {
                off64 += ssize;
                continue;
            }
            if (!aacDecodeRawBlock(&dec, d + off, ssize, &block)) {
                if ((frames_done <= from and stored == 0) or dec.unsupported) {
                    abi.setErr(err, errcap, if (dec.unsupported) "aac-lc feature unsupported" else "aac mp4 frame decode failed");
                    if_pcm_free(o);
                    return if (dec.unsupported) abi.ERR_UNSUPPORTED else abi.ERR_PARSE;
                }
                o.frames = stored;
                if (info) |p| p.* = inf;
                return abi.OK;
            }
            aacCopyRange(buf, &stored, &block, channels, frames_done, from, to);
            frames_done += 1024;
            off64 += ssize;
            if (to != ~@as(usize, 0) and frames_done >= to) break;
        }
    }
    if (frames_done == 0) {
        if_pcm_free(o);
        abi.setErr(err, errcap, "no aac mp4 frames decoded");
        return abi.ERR_PARSE;
    }
    o.frames = stored;
    if (info) |p| p.* = inf;
    return abi.OK;
}

fn opusMp4FindDops(d: [*]const u8, len: usize, start: usize, end: usize, depth: u32, channels: *c_int, pre_skip: *c_int, gain_q8: *c_int, mapping: *c_int) bool {
    if (depth > 12) return false;
    var pos = start;
    while (pos + 8 <= end and pos + 8 <= len) {
        var hdr: usize = 8;
        const size = aacMp4BoxSize(d, pos, end, &hdr) orelse return false;
        const box_end = pos + size;
        const body = pos + hdr;
        if (tagEq(d, pos + 4, "dOps") and body + 11 <= box_end) {
            channels.* = d[body + 1];
            pre_skip.* = rd16be(d, body + 2);
            gain_q8.* = @as(i16, @bitCast(rd16be(d, body + 8)));
            mapping.* = d[body + 10];
            return true;
        }
        if (tagEq(d, pos + 4, "moov") or tagEq(d, pos + 4, "trak") or tagEq(d, pos + 4, "mdia") or tagEq(d, pos + 4, "minf") or tagEq(d, pos + 4, "stbl")) {
            if (opusMp4FindDops(d, len, body, box_end, depth + 1, channels, pre_skip, gain_q8, mapping)) return true;
        } else if (tagEq(d, pos + 4, "stsd") and body + 8 <= box_end) {
            if (opusMp4FindDops(d, len, body + 8, box_end, depth + 1, channels, pre_skip, gain_q8, mapping)) return true;
        } else if (tagEq(d, pos + 4, "Opus") and body + 28 <= box_end) {
            if (opusMp4FindDops(d, len, body + 28, box_end, depth + 1, channels, pre_skip, gain_q8, mapping)) return true;
        }
        pos = box_end;
    }
    return false;
}
fn opusMp4DecodeRange(d: [*]const u8, len: usize, o: *Pcm, err: ?[*]u8, errcap: usize, from: usize, to: usize) c_int {
    o.samples = null;
    o.frames = 0;
    o.channels = 0;
    o.sample_rate = 0;
    var channels: c_int = 0;
    var sample_rate: c_int = 0;
    var profile: c_int = 0;
    if (!aacMp4Scan(d, len, 0, len, 0, &channels, &sample_rate, &profile, "Opus")) {
        abi.setErr(err, errcap, "no opus track in mp4");
        return abi.ERR_NOT_FOUND;
    }
    var pre_skip: c_int = 0;
    var gain_q8: c_int = 0;
    var mapping: c_int = 0;
    var dops_channels: c_int = 0;
    _ = opusMp4FindDops(d, len, 0, len, 0, &dops_channels, &pre_skip, &gain_q8, &mapping);
    if (dops_channels > 0) channels = dops_channels;
    if (channels < 1 or channels > 2 or mapping != 0) {
        abi.setErr(err, errcap, "opus multistream unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    var samples = AacMp4Samples{};
    aacMp4Collect(d, len, 0, len, 0, &samples);
    defer {
        if (samples.sizes) |pp| c.free(@ptrCast(pp));
        if (samples.chunk_offsets) |pp| c.free(@ptrCast(pp));
        if (samples.stsc) |pp| c.free(@ptrCast(pp));
        if (samples.offsets) |pp| c.free(@ptrCast(pp));
    }
    var fragmented = false;
    if (samples.size_count == 0 or samples.chunk_count == 0 or samples.stsc_count == 0) {
        if (samples.sizes) |pp| c.free(@ptrCast(pp));
        samples.sizes = null;
        samples.size_count = 0;
        aacMp4CollectFragmented(d, len, &samples);
        fragmented = samples.size_count != 0 and samples.offsets != null;
        if (!fragmented) {
            abi.setErr(err, errcap, "opus mp4 sample table unsupported");
            return abi.ERR_UNSUPPORTED;
        }
    }
    var sink: WaOpusSink = undefined;
    _ = c.memset(@ptrCast(&sink.st), 0, @sizeOf(CeltState));
    sink.st.pf_period = 15;
    for (&sink.st.prev1) |*row| for (row) |*e| {
        e.* = -28.0;
    };
    for (&sink.st.prev2) |*row| for (row) |*e| {
        e.* = -28.0;
    };
    sink.out_channels = @intCast(channels);
    const pre: usize = if (pre_skip > 0) @intCast(pre_skip) else 0;
    sink.decoded = 0;
    sink.keep_from = pre + from;
    sink.keep_to = if (to == ~@as(usize, 0)) to else pre + to;
    sink.decode_from = if (sink.keep_from > 12000) sink.keep_from - 12000 else 0;
    sink.cap_frames = if (to == ~@as(usize, 0)) 48000 else @max(960, @min(48000, to - from + 960));
    sink.frames = 0;
    sink.failed = 0;
    sink.gain = @exp2(@as(f32, @floatFromInt(gain_q8)) / 256.0 / 6.020599913279624);
    sink.buf = allocF32(sink.cap_frames * sink.out_channels) orelse return abi.ERR_OOM;
    if (fragmented) {
        for (0..samples.size_count) |i| {
            if (sink.failed != 0) break;
            const ssize: usize = samples.sizes.?[i];
            if (ssize == 0) continue;
            const off = aacMp4OffsetInRange(samples.offsets.?[i], ssize, len) orelse continue;
            waOpusPacket(&sink, d + off, ssize);
        }
    } else {
        var sample_idx: usize = 0;
        for (0..samples.chunk_count) |chunk| {
            if (sink.failed != 0) break;
            var per_chunk: usize = 0;
            for (0..samples.stsc_count) |i| {
                const first = samples.stsc.?[i * 3];
                if (first >= 1 and first - 1 <= chunk) per_chunk = samples.stsc.?[i * 3 + 1];
            }
            var off64: u64 = samples.chunk_offsets.?[chunk];
            for (0..per_chunk) |_| {
                if (sample_idx >= samples.size_count) break;
                const ssize: usize = samples.sizes.?[sample_idx];
                sample_idx += 1;
                if (ssize != 0) {
                    if (aacMp4OffsetInRange(off64, ssize, len)) |off| {
                        waOpusPacket(&sink, d + off, ssize);
                        if (sink.failed != 0) break;
                    }
                }
                off64 += ssize;
            }
        }
    }
    if (sink.failed != 0) {
        c.free(@ptrCast(sink.buf));
        if (sink.failed == abi.ERR_UNSUPPORTED) abi.setErr(err, errcap, "opus silk/hybrid pcm decode unsupported");
        return sink.failed;
    }
    if (sink.decoded == 0) {
        c.free(@ptrCast(sink.buf));
        abi.setErr(err, errcap, "opus mp4 no audio packets");
        return abi.ERR_PARSE;
    }
    const count = sink.frames;
    if (!pcmInit(o, count, channels, 48000)) {
        c.free(@ptrCast(sink.buf));
        return abi.ERR_OOM;
    }
    if (count > 0) @memcpy(o.samples.?[0 .. count * sink.out_channels], sink.buf[0 .. count * sink.out_channels]);
    c.free(@ptrCast(sink.buf));
    return abi.OK;
}
const celt_ebands = [22]i32{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 20, 24, 28, 34, 40, 48, 60, 78, 100 };
const celt_alloc = [11][21]u8{
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 90, 80, 75, 69, 63, 56, 49, 40, 34, 29, 20, 18, 10, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 110, 100, 90, 84, 78, 71, 65, 58, 51, 45, 39, 32, 26, 20, 12, 0, 0, 0, 0, 0, 0 },
    .{ 118, 110, 103, 93, 86, 80, 75, 70, 65, 59, 53, 47, 40, 31, 23, 15, 4, 0, 0, 0, 0 },
    .{ 126, 119, 112, 104, 95, 89, 83, 78, 72, 66, 60, 54, 47, 39, 32, 25, 17, 12, 1, 0, 0 },
    .{ 134, 127, 120, 114, 103, 97, 91, 85, 78, 72, 66, 60, 54, 47, 41, 35, 29, 23, 16, 10, 1 },
    .{ 144, 137, 130, 124, 113, 107, 101, 95, 88, 82, 76, 70, 64, 57, 51, 45, 39, 33, 26, 15, 1 },
    .{ 152, 145, 138, 132, 123, 117, 111, 105, 98, 92, 86, 80, 74, 67, 61, 55, 49, 43, 36, 20, 1 },
    .{ 162, 155, 148, 142, 133, 127, 121, 115, 108, 102, 96, 90, 84, 77, 71, 65, 59, 53, 46, 30, 1 },
    .{ 172, 165, 158, 152, 143, 137, 131, 125, 118, 112, 106, 100, 94, 87, 81, 75, 69, 63, 56, 45, 20 },
    .{ 200, 200, 200, 200, 200, 200, 200, 200, 198, 193, 188, 183, 178, 173, 168, 163, 158, 153, 148, 129, 104 },
};
const celt_eprob = [4][2][42]u8{
    .{ .{ 72, 127, 65, 129, 66, 128, 65, 128, 64, 128, 62, 128, 64, 128, 64, 128, 92, 78, 92, 79, 92, 78, 90, 79, 116, 41, 115, 40, 114, 40, 132, 26, 132, 26, 145, 17, 161, 12, 176, 10, 177, 11 }, .{ 24, 179, 48, 138, 54, 135, 54, 132, 53, 134, 56, 133, 55, 132, 55, 132, 61, 114, 70, 96, 74, 88, 75, 88, 87, 74, 89, 66, 91, 67, 100, 59, 108, 50, 120, 40, 122, 37, 97, 43, 78, 50 } },
    .{ .{ 83, 78, 84, 81, 88, 75, 86, 74, 87, 71, 90, 73, 93, 74, 93, 74, 109, 40, 114, 36, 117, 34, 117, 34, 143, 17, 145, 18, 146, 19, 162, 12, 165, 10, 178, 7, 189, 6, 190, 8, 177, 9 }, .{ 23, 178, 54, 115, 63, 102, 66, 98, 69, 99, 74, 89, 71, 91, 73, 91, 78, 89, 86, 80, 92, 66, 93, 64, 102, 59, 103, 60, 104, 60, 117, 52, 123, 44, 138, 35, 133, 31, 97, 38, 77, 45 } },
    .{ .{ 61, 90, 93, 60, 105, 42, 107, 41, 110, 45, 116, 38, 113, 38, 112, 38, 124, 26, 132, 27, 136, 19, 140, 20, 155, 14, 159, 16, 158, 18, 170, 13, 177, 10, 187, 8, 192, 6, 175, 9, 159, 10 }, .{ 21, 178, 59, 110, 71, 86, 75, 85, 84, 83, 91, 66, 88, 73, 87, 72, 92, 75, 98, 72, 105, 58, 107, 54, 115, 52, 114, 55, 112, 56, 129, 51, 132, 40, 150, 33, 140, 29, 98, 35, 77, 42 } },
    .{ .{ 42, 121, 96, 66, 108, 43, 111, 40, 117, 44, 123, 32, 120, 36, 119, 33, 127, 33, 134, 34, 139, 21, 147, 23, 152, 20, 158, 25, 154, 26, 166, 21, 173, 16, 184, 13, 184, 10, 150, 13, 139, 15 }, .{ 22, 178, 63, 114, 74, 82, 84, 83, 92, 82, 103, 62, 96, 72, 96, 67, 101, 73, 107, 72, 113, 55, 118, 52, 125, 52, 118, 52, 117, 55, 135, 49, 137, 39, 157, 32, 145, 29, 97, 33, 77, 40 } },
};
const celt_emeans = [21]f32{ 6.4375, 6.25, 5.75, 5.3125, 5.0625, 4.8125, 4.5, 4.375, 4.875, 4.6875, 4.5625, 4.4375, 4.875, 4.625, 4.3125, 4.5, 4.375, 4.625, 4.75, 4.4375, 3.75 };
const celt_logn = [21]i32{ 0, 0, 0, 0, 0, 0, 0, 0, 8, 8, 8, 8, 16, 16, 16, 21, 21, 24, 29, 34, 36 };
const celt_cache_index = [105]i32{ -1, -1, -1, -1, -1, -1, -1, -1, 0, 0, 0, 0, 41, 41, 41, 82, 82, 123, 164, 200, 222, 0, 0, 0, 0, 0, 0, 0, 0, 41, 41, 41, 41, 123, 123, 123, 164, 164, 240, 266, 283, 295, 41, 41, 41, 41, 41, 41, 41, 41, 123, 123, 123, 123, 240, 240, 240, 266, 266, 305, 318, 328, 336, 123, 123, 123, 123, 123, 123, 123, 123, 240, 240, 240, 240, 305, 305, 305, 318, 318, 343, 351, 358, 364, 240, 240, 240, 240, 240, 240, 240, 240, 305, 305, 305, 305, 343, 343, 343, 351, 351, 370, 376, 382, 387 };
const celt_cache_bits = [392]u8{ 40, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 40, 15, 23, 28, 31, 34, 36, 38, 39, 41, 42, 43, 44, 45, 46, 47, 47, 49, 50, 51, 52, 53, 54, 55, 55, 57, 58, 59, 60, 61, 62, 63, 63, 65, 66, 67, 68, 69, 70, 71, 71, 40, 20, 33, 41, 48, 53, 57, 61, 64, 66, 69, 71, 73, 75, 76, 78, 80, 82, 85, 87, 89, 91, 92, 94, 96, 98, 101, 103, 105, 107, 108, 110, 112, 114, 117, 119, 121, 123, 124, 126, 128, 40, 23, 39, 51, 60, 67, 73, 79, 83, 87, 91, 94, 97, 100, 102, 105, 107, 111, 115, 118, 121, 124, 126, 129, 131, 135, 139, 142, 145, 148, 150, 153, 155, 159, 163, 166, 169, 172, 174, 177, 179, 35, 28, 49, 65, 78, 89, 99, 107, 114, 120, 126, 132, 136, 141, 145, 149, 153, 159, 165, 171, 176, 180, 185, 189, 192, 199, 205, 211, 216, 220, 225, 229, 232, 239, 245, 251, 21, 33, 58, 79, 97, 112, 125, 137, 148, 157, 166, 174, 182, 189, 195, 201, 207, 217, 227, 235, 243, 251, 17, 35, 63, 86, 106, 123, 139, 152, 165, 177, 187, 197, 206, 214, 222, 230, 237, 250, 25, 31, 55, 75, 91, 105, 117, 128, 138, 146, 154, 161, 168, 174, 180, 185, 190, 200, 208, 215, 222, 229, 235, 240, 245, 255, 16, 36, 65, 89, 110, 128, 144, 159, 173, 185, 196, 207, 217, 226, 234, 242, 250, 11, 41, 74, 103, 128, 151, 172, 191, 209, 225, 241, 255, 9, 43, 79, 110, 138, 163, 186, 207, 227, 246, 12, 39, 71, 99, 123, 144, 164, 182, 198, 214, 228, 241, 253, 9, 44, 81, 113, 142, 168, 192, 214, 235, 255, 7, 49, 90, 127, 160, 191, 220, 247, 6, 51, 95, 134, 170, 203, 234, 7, 47, 87, 123, 155, 184, 212, 237, 6, 52, 97, 137, 174, 208, 240, 5, 57, 106, 151, 192, 231, 5, 59, 111, 158, 202, 243, 5, 55, 103, 147, 187, 224, 5, 60, 113, 161, 206, 248, 4, 65, 122, 175, 224, 4, 67, 127, 182, 234 };
const celt_cache_caps = [168]u8{ 224, 224, 224, 224, 224, 224, 224, 224, 160, 160, 160, 160, 185, 185, 185, 178, 178, 168, 134, 61, 37, 224, 224, 224, 224, 224, 224, 224, 224, 240, 240, 240, 240, 207, 207, 207, 198, 198, 183, 144, 66, 40, 160, 160, 160, 160, 160, 160, 160, 160, 185, 185, 185, 185, 193, 193, 193, 183, 183, 172, 138, 64, 38, 240, 240, 240, 240, 240, 240, 240, 240, 207, 207, 207, 207, 204, 204, 204, 193, 193, 180, 143, 66, 40, 185, 185, 185, 185, 185, 185, 185, 185, 193, 193, 193, 193, 193, 193, 193, 183, 183, 172, 138, 65, 39, 207, 207, 207, 207, 207, 207, 207, 207, 204, 204, 204, 204, 201, 201, 201, 188, 188, 176, 141, 66, 40, 193, 193, 193, 193, 193, 193, 193, 193, 193, 193, 193, 193, 194, 194, 194, 184, 184, 173, 139, 65, 39, 204, 204, 204, 204, 204, 204, 204, 204, 201, 201, 201, 201, 198, 198, 198, 187, 187, 175, 140, 66, 40 };
const celt_window = [120]i32{ 2, 20, 55, 108, 178, 266, 372, 494, 635, 792, 966, 1157, 1365, 1590, 1831, 2089, 2362, 2651, 2956, 3276, 3611, 3961, 4325, 4703, 5094, 5499, 5916, 6346, 6788, 7241, 7705, 8179, 8663, 9156, 9657, 10167, 10684, 11207, 11736, 12271, 12810, 13353, 13899, 14447, 14997, 15547, 16098, 16648, 17197, 17744, 18287, 18827, 19363, 19893, 20418, 20936, 21447, 21950, 22445, 22931, 23407, 23874, 24330, 24774, 25208, 25629, 26039, 26435, 26819, 27190, 27548, 27893, 28224, 28541, 28845, 29135, 29411, 29674, 29924, 30160, 30384, 30594, 30792, 30977, 31151, 31313, 31463, 31602, 31731, 31849, 31958, 32057, 32148, 32229, 32303, 32370, 32429, 32481, 32528, 32568, 32604, 32634, 32661, 32683, 32701, 32717, 32729, 32740, 32748, 32754, 32758, 32762, 32764, 32766, 32767, 32767, 32767, 32767, 32767, 32767 };
const celt_log2frac = [24]i32{ 0, 8, 13, 16, 19, 21, 23, 24, 26, 27, 28, 29, 30, 31, 32, 32, 33, 34, 34, 35, 36, 36, 37, 37 };
const celt_tf = [4][8]i32{ .{ 0, -1, 0, -1, 0, -1, 0, -1 }, .{ 0, -1, 0, -2, 1, 0, 1, -1 }, .{ 0, -2, 0, -3, 2, 0, 1, -1 }, .{ 0, -2, 0, -3, 3, 0, 1, -1 } };
fn celtIlog(v: u32) i32 {
    var n: i32 = 0;
    var x = v;
    while (x != 0) : (x >>= 1) n += 1;
    return n;
}
const CeltRd = struct {
    data: [*]const u8,
    len: usize,
    offs: usize = 0,
    end_offs: usize = 0,
    end_window: u32 = 0,
    nend_bits: i32 = 0,
    rng: u32 = 128,
    val: u32 = 0,
    rem: u32 = 0,
    ext: u32 = 0,
    nbits_total: i32 = 9,
    fn readFront(self: *CeltRd) u32 {
        if (self.offs < self.len) {
            const b = self.data[self.offs];
            self.offs += 1;
            return b;
        }
        return 0;
    }
    fn readEnd(self: *CeltRd) u32 {
        if (self.end_offs < self.len) {
            const b = self.data[self.len - 1 - self.end_offs];
            self.end_offs += 1;
            return b;
        }
        return 0;
    }
    fn normalize(self: *CeltRd) void {
        while (self.rng <= (1 << 23)) {
            self.nbits_total += 8;
            self.rng <<= 8;
            var sym = self.rem;
            self.rem = self.readFront();
            sym = ((sym << 8) | self.rem) >> 1;
            self.val = ((self.val << 8) +% (255 & ~sym)) & 0x7fffffff;
        }
    }
    fn init(self: *CeltRd, data: [*]const u8, len: usize) void {
        self.* = .{ .data = data, .len = len };
        self.rem = self.readFront();
        self.val = 127 - (self.rem >> 1);
        self.normalize();
    }
    fn tell(self: *CeltRd) i32 {
        return self.nbits_total - celtIlog(self.rng);
    }
    fn tellFrac(self: *CeltRd) i32 {
        var lg: i32 = celtIlog(self.rng);
        var r: u32 = self.rng >> @intCast(lg - 16);
        var i: usize = 0;
        while (i < 3) : (i += 1) {
            r = @intCast((@as(u64, r) * r) >> 15);
            lg = 2 * lg + @as(i32, @intCast(r >> 16));
            if (r >> 16 != 0) r >>= 1;
        }
        return (self.nbits_total << 3) - lg;
    }
    fn decode(self: *CeltRd, ft: u32) u32 {
        self.ext = self.rng / ft;
        const t = self.val / self.ext;
        return ft - @min(t + 1, ft);
    }
    fn update(self: *CeltRd, fl: u32, fh: u32, ft: u32) void {
        const s = self.ext *% (ft - fh);
        self.val -%= s;
        self.rng = if (fl > 0) self.ext *% (fh - fl) else self.rng -% s;
        self.normalize();
    }
    fn bitLogp(self: *CeltRd, logp: u5) bool {
        const r = self.rng >> logp;
        var bit = false;
        if (self.val < r) {
            bit = true;
            self.rng = r;
        } else {
            self.val -= r;
            self.rng -= r;
        }
        self.normalize();
        return bit;
    }
    fn icdf(self: *CeltRd, table: []const u8, ftb: u5) usize {
        var ss = self.rng;
        const d = self.val;
        const r = ss >> ftb;
        var ret: usize = 0;
        while (true) {
            const t = ss;
            ss = r *% @as(u32, table[ret]);
            if (!(d < ss)) {
                self.val = d - ss;
                self.rng = t - ss;
                break;
            }
            ret += 1;
        }
        self.normalize();
        return ret;
    }
    fn bits(self: *CeltRd, n: u5) u32 {
        if (n == 0) return 0;
        while (self.nend_bits < n) {
            self.end_window |= self.readEnd() << @intCast(self.nend_bits);
            self.nend_bits += 8;
        }
        const ret = self.end_window & ((@as(u32, 1) << n) - 1);
        self.end_window >>= n;
        self.nend_bits -= n;
        self.nbits_total += n;
        return ret;
    }
    fn uint(self: *CeltRd, ft_in: u32) u32 {
        if (ft_in <= 1) return 0;
        var ft = ft_in - 1;
        var ftb = celtIlog(ft);
        if (ftb > 8) {
            ftb -= 8;
            const ft2 = (ft >> @intCast(ftb)) + 1;
            const ss = self.decode(ft2);
            self.update(ss, ss + 1, ft2);
            const t = (ss << @intCast(ftb)) | self.bits(@intCast(ftb));
            return @min(t, ft);
        }
        ft += 1;
        const ss = self.decode(ft);
        self.update(ss, ss + 1, ft);
        return ss;
    }
    fn laplace(self: *CeltRd, fs_in: i32, decay: i32) i32 {
        const fm: i32 = @intCast(self.decode(32768));
        var fs = fs_in;
        var fl: i32 = 0;
        var val: i32 = 0;
        if (fm >= fs) {
            val = 1;
            fl = fs;
            fs = @divTrunc((32768 - 32 - fl) * (16384 - decay), 32768) + 1;
            while (fs > 1 and fm >= fl + 2 * fs) {
                fs *= 2;
                fl += fs;
                fs = @divTrunc((fs - 2) * decay, 32768) + 1;
                val += 1;
            }
            if (fs <= 1) {
                const di = @divTrunc(fm - fl, 2);
                val += di;
                fl += 2 * di;
            }
            if (fm < fl + fs) {
                val = -val;
            } else fl += fs;
        }
        self.update(@intCast(fl), @intCast(@min(fl + fs, 32768)), 32768);
        return val;
    }
};
fn celtGetPulses(i: i32) i32 {
    return if (i < 8) i else (8 + (i & 7)) << @intCast((i >> 3) - 1);
}
fn celtCacheIdx(band: usize, lm: i32) usize {
    const v = celt_cache_index[@intCast((lm + 1) * 21 + @as(i32, @intCast(band)))];
    return if (v < 0) 0 else @intCast(v);
}
fn celtBits2Pulses(band: usize, lm: i32, bits_in: i32) i32 {
    const cache = celt_cache_bits[celtCacheIdx(band, lm)..];
    var lo: i32 = 0;
    var hi: i32 = cache[0];
    const bits = bits_in - 1;
    var i: usize = 0;
    while (i < 6) : (i += 1) {
        const mid = (lo + hi + 1) >> 1;
        if (@as(i32, cache[@intCast(mid)]) >= bits) hi = mid else lo = mid;
    }
    const lov: i32 = if (lo == 0) -1 else cache[@intCast(lo)];
    return if (bits - lov <= @as(i32, cache[@intCast(hi)]) - bits) lo else hi;
}
fn celtPulses2Bits(band: usize, lm: i32, q: i32) i32 {
    if (q == 0) return 0;
    return @as(i32, celt_cache_bits[celtCacheIdx(band, lm) + @as(usize, @intCast(q))]) + 1;
}
fn celtFracMul16(a: i32, b: i32) i32 {
    return (16384 + a * b) >> 15;
}
fn celtBitexactCos(x: i32) i32 {
    var x2 = (4096 + x * x) >> 13;
    x2 = (32767 - x2) + celtFracMul16(x2, -7651 + celtFracMul16(x2, 8277 + celtFracMul16(-626, x2)));
    return 1 + x2;
}
fn celtBitexactLog2Tan(isin_in: i32, icos_in: i32) i32 {
    const lc = celtIlog(@intCast(@max(icos_in, 1)));
    const ls = celtIlog(@intCast(@max(isin_in, 1)));
    const icos = icos_in << @intCast(15 - lc);
    const isin = isin_in << @intCast(15 - ls);
    return (ls - lc) * 2048 + celtFracMul16(isin, celtFracMul16(isin, -2597) + 7932) - celtFracMul16(icos, celtFracMul16(icos, -2597) + 7932);
}
fn celtIsqrt(v: u32) u32 {
    var r: u32 = @intFromFloat(@sqrt(@as(f64, @floatFromInt(v))));
    while (@as(u64, r) * r > v) r -= 1;
    while (@as(u64, r + 1) * (r + 1) <= v) r += 1;
    return r;
}
fn celtComputeQn(n: i32, b: i32, offset: i32, pulse_cap: i32, stereo: bool) i32 {
    const table = [8]i32{ 16384, 17866, 19483, 21247, 23170, 25267, 27554, 30048 };
    var n2 = 2 * n - 1;
    if (stereo and n == 2) n2 -= 1;
    var qb = @min(b - pulse_cap - 32, @divTrunc(b + n2 * offset, n2));
    qb = @min(qb, 64);
    if (qb < 4) return 1;
    const qn = table[@intCast(qb & 7)] >> @intCast(14 - (qb >> 3));
    return (qn + 1) >> 1 << 1;
}
fn celtRenorm(x: []f32, gain: f32) void {
    var e: f32 = 1e-15;
    for (x) |v| e += v * v;
    const g = gain / @sqrt(e);
    for (x) |*v| v.* *= g;
}
fn celtHaar1(x: []f32, n0_in: usize, stride: usize) void {
    const n0 = n0_in >> 1;
    const s: f32 = 0.7071067811865476;
    var i: usize = 0;
    while (i < stride) : (i += 1) {
        var j: usize = 0;
        while (j < n0) : (j += 1) {
            const a = x[stride * 2 * j + i] * s;
            const b = x[stride * (2 * j + 1) + i] * s;
            x[stride * 2 * j + i] = a + b;
            x[stride * (2 * j + 1) + i] = a - b;
        }
    }
}
fn celtOrdery(stride: usize, i: usize) usize {
    const table = [30]usize{ 1, 0, 3, 0, 2, 1, 7, 0, 4, 3, 6, 1, 5, 2, 15, 0, 8, 7, 12, 3, 11, 4, 14, 1, 9, 6, 13, 2, 10, 5 };
    return table[stride - 2 + i];
}
fn celtDeinterleave(x: []f32, n0: usize, stride: usize, hadamard: bool, tmp: []f32) void {
    const n = n0 * stride;
    var i: usize = 0;
    while (i < stride) : (i += 1) {
        var j: usize = 0;
        while (j < n0) : (j += 1) {
            const dst = if (hadamard) celtOrdery(stride, i) else i;
            tmp[dst * n0 + j] = x[j * stride + i];
        }
    }
    @memcpy(x[0..n], tmp[0..n]);
}
fn celtInterleave(x: []f32, n0: usize, stride: usize, hadamard: bool, tmp: []f32) void {
    const n = n0 * stride;
    var i: usize = 0;
    while (i < stride) : (i += 1) {
        var j: usize = 0;
        while (j < n0) : (j += 1) {
            const src = if (hadamard) celtOrdery(stride, i) else i;
            tmp[j * stride + i] = x[src * n0 + j];
        }
    }
    @memcpy(x[0..n], tmp[0..n]);
}
fn celtExpRotation1(x: []f32, stride: usize, cc: f32, ss: f32) void {
    if (x.len <= stride) return;
    var i: usize = 0;
    while (i < x.len - stride) : (i += 1) {
        const x1 = x[i];
        const x2 = x[i + stride];
        x[i + stride] = cc * x2 + ss * x1;
        x[i] = cc * x1 - ss * x2;
    }
    if (x.len > 2 * stride) {
        var j = x.len - 2 * stride;
        while (true) {
            j -= 1;
            const x1 = x[j];
            const x2 = x[j + stride];
            x[j + stride] = cc * x2 + ss * x1;
            x[j] = cc * x1 - ss * x2;
            if (j == 0) break;
        }
    }
}
fn celtExpRotation(x: []f32, stride: usize, k: usize, spread: usize) void {
    const factors = [3]usize{ 15, 10, 5 };
    if (2 * k >= x.len or spread == 0) return;
    const factor = factors[spread - 1];
    const gain = @as(f32, @floatFromInt(x.len)) / @as(f32, @floatFromInt(x.len + factor * k));
    const theta = 0.5 * gain * gain;
    const cc: f32 = @floatCast(cos(0.5 * 3.141592653589793 * @as(f64, theta)));
    const ss: f32 = @floatCast(cos(0.5 * 3.141592653589793 * (1.0 - @as(f64, theta))));
    var stride2: usize = 0;
    if (x.len >= 8 * stride) {
        stride2 = 1;
        while ((stride2 * stride2 + stride2) * stride + (stride >> 2) < x.len) stride2 += 1;
    }
    const sub = x.len / stride;
    var i: usize = 0;
    while (i < stride) : (i += 1) {
        const xs = x[i * sub .. (i + 1) * sub];
        if (stride2 != 0) celtExpRotation1(xs, stride2, ss, cc);
        celtExpRotation1(xs, 1, cc, ss);
    }
}
const CeltCtx = struct {
    rd: *CeltRd,
    band: usize = 0,
    intensity: usize = 0,
    spread: usize = 2,
    tf: i32 = 0,
    remaining: i32 = 0,
    seed: u32 = 0,
    fn decodePulses(self: *CeltCtx, y: []i32, k_in: usize) f32 {
        const n = y.len;
        var u: [130]u32 = undefined;
        var prev: [130]u32 = undefined;
        for (&prev) |*e| e.* = 0;
        prev[0] = 1;
        var nn: usize = 1;
        while (nn <= n) : (nn += 1) {
            u[0] = 0;
            var kk: usize = 1;
            while (kk <= k_in + 1) : (kk += 1) {
                u[kk] = prev[kk] +% u[kk - 1] +% prev[kk - 1];
            }
            @memcpy(&prev, &u);
        }
        const total = u[k_in] +% u[k_in + 1];
        var idx: u32 = if (total >= 2) self.rd.uint(total) else 0;
        var k = k_in;
        var ryy: f32 = 0;
        var j: usize = 0;
        while (j < n) : (j += 1) {
            var pp = u[k + 1];
            const neg = idx >= pp;
            if (neg) idx -= pp;
            var yj = k;
            pp = u[k];
            while (pp > idx) {
                k -= 1;
                pp = u[k];
            }
            idx -= pp;
            yj -= k;
            const mag: i32 = @intCast(yj);
            y[j] = if (neg) -mag else mag;
            ryy += @floatFromInt(mag * mag);
            const len = k + 2;
            var ui0: u32 = 0;
            var jj: usize = 1;
            while (jj < len) : (jj += 1) {
                const ui1 = u[jj] -% u[jj - 1] -% ui0;
                u[jj - 1] = ui0;
                ui0 = ui1;
            }
            u[len - 1] = ui0;
        }
        return ryy;
    }
    const Split = struct { inv: bool, imid: i32, iside: i32, delta: i32, itheta: i32, qalloc: i32 };
    fn computeTheta(self: *CeltCtx, n: i32, bb: usize, b0: usize, lm: i32, stereo: bool, b: *i32, fill: *u32) Split {
        const pulse_cap = celt_logn[self.band] + lm * 8;
        const offset = (pulse_cap >> 1) - if (stereo and n == 2) @as(i32, 16) else 4;
        var qn = celtComputeQn(n, b.*, offset, pulse_cap, stereo);
        if (stereo and self.band >= self.intensity) qn = 1;
        const tell = self.rd.tellFrac();
        var itheta: i32 = 0;
        var inv = false;
        if (qn != 1) {
            var raw: i32 = 0;
            if (stereo and n > 2) {
                const p0: u32 = 3;
                const x0: u32 = @intCast(@divTrunc(qn, 2));
                const ft = p0 * (x0 + 1) + x0;
                const fs = self.rd.decode(ft);
                const xv = if (fs < (x0 + 1) * p0) fs / p0 else x0 + 1 + (fs - (x0 + 1) * p0);
                const fl = if (xv <= x0) p0 * xv else (xv - 1 - x0) + (x0 + 1) * p0;
                const fh = if (xv <= x0) p0 * (xv + 1) else (xv - x0) + (x0 + 1) * p0;
                self.rd.update(fl, fh, ft);
                raw = @intCast(xv);
            } else if (b0 > 1 or stereo) {
                raw = @intCast(self.rd.uint(@intCast(qn + 1)));
            } else {
                const half: u32 = @intCast(qn >> 1);
                const ft = (half + 1) * (half + 1);
                const fm = self.rd.decode(ft);
                var fl: u32 = 0;
                var fs: u32 = 0;
                if (fm < (half * (half + 1)) >> 1) {
                    const it = (celtIsqrt(8 * fm + 1) - 1) >> 1;
                    fs = it + 1;
                    fl = it * (it + 1) >> 1;
                    raw = @intCast(it);
                } else {
                    const q: u32 = @intCast(qn);
                    const it = (2 * (q + 1) - celtIsqrt(8 * (ft - fm - 1) + 1)) >> 1;
                    fs = q + 1 - it;
                    fl = ft - ((q + 1 - it) * (q + 2 - it) >> 1);
                    raw = @intCast(it);
                }
                self.rd.update(fl, fl + fs, ft);
            }
            itheta = @intCast(@divTrunc(@as(u32, @intCast(raw)) * 16384, @as(u32, @intCast(qn))));
        } else if (stereo) {
            if (b.* > 16 and self.remaining > 16) inv = self.rd.bitLogp(2);
        }
        const qalloc = self.rd.tellFrac() - tell;
        b.* -= qalloc;
        var imid: i32 = 0;
        var iside: i32 = 0;
        var delta: i32 = 0;
        if (itheta == 0) {
            fill.* &= (@as(u32, 1) << @intCast(bb)) - 1;
            imid = 32767;
            delta = -16384;
        } else if (itheta == 16384) {
            fill.* &= ((@as(u32, 1) << @intCast(bb)) - 1) << @intCast(bb);
            iside = 32767;
            delta = 16384;
        } else {
            imid = celtBitexactCos(itheta);
            iside = celtBitexactCos(16384 - itheta);
            delta = celtFracMul16((n - 1) << 7, celtBitexactLog2Tan(iside, imid));
        }
        return .{ .inv = inv, .imid = imid, .iside = iside, .delta = delta, .itheta = itheta, .qalloc = qalloc };
    }
    fn quantPartition(self: *CeltCtx, x: []f32, b_in: i32, bb_in: usize, lowband: ?[]f32, lm_in: i32, gain: f32, fill_in: u32) u32 {
        var b = b_in;
        var bb = bb_in;
        var lm = lm_in;
        var fill = fill_in;
        const b0 = bb;
        const cache = celt_cache_bits[celtCacheIdx(self.band, lm)..];
        if (lm != -1 and b > @as(i32, cache[cache[0]]) + 12 and x.len > 2) {
            const n = x.len >> 1;
            lm -= 1;
            if (bb == 1) fill = (fill & 1) | (fill << 1);
            bb = (bb + 1) >> 1;
            const sp = self.computeTheta(@intCast(n), bb, b0, lm, false, &b, &fill);
            const mid = @as(f32, @floatFromInt(sp.imid)) / 32768.0;
            const side = @as(f32, @floatFromInt(sp.iside)) / 32768.0;
            var delta = sp.delta;
            if (b0 > 1 and (sp.itheta & 0x3fff) != 0) {
                if (sp.itheta > 8192) {
                    delta -= delta >> @intCast(4 - lm);
                } else {
                    delta = @min(0, delta + ((@as(i32, @intCast(n)) << 3) >> @intCast(5 - lm)));
                }
            }
            var mbits: i32 = @max(0, @min(b, @divTrunc(b - delta, 2)));
            var sbits: i32 = b - mbits;
            self.remaining -= sp.qalloc;
            const lb2: ?[]f32 = if (lowband) |lb| lb[n..] else null;
            var rebalance = self.remaining;
            var cm: u32 = 0;
            if (mbits >= sbits) {
                cm = self.quantPartition(x[0..n], mbits, bb, lowband, lm, gain * mid, fill);
                rebalance = mbits - (rebalance - self.remaining);
                if (rebalance > 24 and sp.itheta != 0) sbits += rebalance - 24;
                cm |= self.quantPartition(x[n..], sbits, bb, lb2, lm, gain * side, fill >> @intCast(bb)) << @intCast(b0 >> 1);
            } else {
                cm = self.quantPartition(x[n..], sbits, bb, lb2, lm, gain * side, fill >> @intCast(bb)) << @intCast(b0 >> 1);
                rebalance = sbits - (rebalance - self.remaining);
                if (rebalance > 24 and sp.itheta != 16384) mbits += rebalance - 24;
                cm |= self.quantPartition(x[0..n], mbits, bb, lowband, lm, gain * mid, fill);
            }
            return cm;
        }
        var q = celtBits2Pulses(self.band, lm, b);
        var curr_bits = celtPulses2Bits(self.band, lm, q);
        self.remaining -= curr_bits;
        while (self.remaining < 0 and q > 0) {
            self.remaining += curr_bits;
            q -= 1;
            curr_bits = celtPulses2Bits(self.band, lm, q);
            self.remaining -= curr_bits;
        }
        if (q != 0) {
            const k: usize = @intCast(celtGetPulses(q));
            var iy: [176]i32 = undefined;
            const ryy = self.decodePulses(iy[0..x.len], k);
            const g = gain / @sqrt(ryy);
            for (x, 0..) |*xv, idx| xv.* = g * @as(f32, @floatFromInt(iy[idx]));
            celtExpRotation(x, bb, k, self.spread);
            if (bb <= 1) return 1;
            const n0 = x.len / bb;
            var mask: u32 = 0;
            var bi: usize = 0;
            while (bi < bb) : (bi += 1) {
                var any = false;
                var j: usize = 0;
                while (j < n0) : (j += 1) {
                    if (iy[bi * n0 + j] != 0) any = true;
                }
                if (any) mask |= @as(u32, 1) << @intCast(bi);
            }
            return mask;
        }
        const cm_mask = (@as(u32, 1) << @intCast(bb)) - 1;
        fill &= cm_mask;
        if (fill == 0) {
            for (x) |*xv| xv.* = 0;
            return 0;
        }
        var cm: u32 = undefined;
        if (lowband) |lb| {
            for (x, 0..) |*xv, idx| {
                self.seed = self.seed *% 1664525 +% 1013904223;
                const tmp: f32 = if (self.seed & 0x8000 != 0) 1.0 / 256.0 else -1.0 / 256.0;
                xv.* = lb[idx] + tmp;
            }
            cm = fill;
        } else {
            for (x) |*xv| {
                self.seed = self.seed *% 1664525 +% 1013904223;
                xv.* = @floatFromInt(@as(i32, @bitCast(self.seed)) >> 20);
            }
            cm = cm_mask;
        }
        celtRenorm(x, gain);
        return cm;
    }
    fn quantBandN1(self: *CeltCtx, x: []f32, y: ?[]f32, lowband_out: ?[]f32) u32 {
        var sign: u32 = 0;
        if (self.remaining >= 8) {
            sign = self.rd.bits(1);
            self.remaining -= 8;
        }
        x[0] = if (sign != 0) -1.0 else 1.0;
        if (y) |yv| {
            sign = 0;
            if (self.remaining >= 8) {
                sign = self.rd.bits(1);
                self.remaining -= 8;
            }
            yv[0] = if (sign != 0) -1.0 else 1.0;
        }
        if (lowband_out) |lo| lo[0] = x[0];
        return 1;
    }
    fn quantBand(self: *CeltCtx, x: []f32, b: i32, bb_in: usize, lowband: ?[]f32, lm: i32, lowband_out: ?[]f32, gain: f32, fill_in: u32) u32 {
        const n0 = x.len;
        var bb = bb_in;
        var n_b = n0 / bb;
        const long_blocks = bb == 1;
        var tf_change = self.tf;
        if (n0 == 1) return self.quantBandN1(x, null, lowband_out);
        var lb_copy: [176]f32 = undefined;
        const lb: ?[]f32 = if (lowband) |src| blk: {
            @memcpy(lb_copy[0..n0], src[0..n0]);
            break :blk lb_copy[0..n0];
        } else null;
        var recombine: usize = 0;
        if (tf_change > 0) recombine = @intCast(tf_change);
        var fill = fill_in;
        const bit_interleave = [16]u32{ 0, 1, 1, 1, 2, 3, 3, 3, 2, 3, 3, 3, 2, 3, 3, 3 };
        var k: usize = 0;
        while (k < recombine) : (k += 1) {
            if (lb) |lbb| celtHaar1(lbb, n0 >> @intCast(k), @as(usize, 1) << @intCast(k));
            fill = bit_interleave[fill & 0xf] | (bit_interleave[(fill >> 4) & 0xf] << 2);
        }
        bb >>= @intCast(recombine);
        n_b <<= @intCast(recombine);
        var time_divide: usize = 0;
        while ((n_b & 1) == 0 and tf_change < 0) {
            if (lb) |lbb| celtHaar1(lbb, n_b, bb);
            fill |= fill << @intCast(bb);
            bb <<= 1;
            n_b >>= 1;
            time_divide += 1;
            tf_change += 1;
        }
        const b0 = bb;
        const n_b0 = n_b;
        var tmp: [176]f32 = undefined;
        if (b0 > 1) {
            if (lb) |lbb| celtDeinterleave(lbb, n_b >> @intCast(recombine), b0 << @intCast(recombine), long_blocks, &tmp);
        }
        var cm = self.quantPartition(x, b, bb, lb, lm, gain, fill);
        if (b0 > 1) celtInterleave(x, n_b >> @intCast(recombine), b0 << @intCast(recombine), long_blocks, &tmp);
        n_b = n_b0;
        bb = b0;
        var td: usize = 0;
        while (td < time_divide) : (td += 1) {
            bb >>= 1;
            n_b <<= 1;
            cm |= cm >> @intCast(bb);
            celtHaar1(x, n_b, bb);
        }
        const bit_deinterleave = [16]u32{ 0x00, 0x03, 0x0c, 0x0f, 0x30, 0x33, 0x3c, 0x3f, 0xc0, 0xc3, 0xcc, 0xcf, 0xf0, 0xf3, 0xfc, 0xff };
        k = 0;
        while (k < recombine) : (k += 1) {
            cm = bit_deinterleave[cm & 0xf];
            celtHaar1(x, n0 >> @intCast(k), @as(usize, 1) << @intCast(k));
        }
        bb <<= @intCast(recombine);
        if (lowband_out) |lo| {
            const s = @sqrt(@as(f32, @floatFromInt(n0)));
            for (lo[0..n0], 0..) |*lv, idx| lv.* = s * x[idx];
        }
        return cm & ((@as(u32, 1) << @intCast(bb)) - 1);
    }
    fn quantBandStereo(self: *CeltCtx, x: []f32, y: []f32, b_in: i32, bb: usize, lowband: ?[]f32, lm: i32, lowband_out: ?[]f32, fill_in: u32) u32 {
        const n = x.len;
        var b = b_in;
        var fill = fill_in;
        if (n == 1) return self.quantBandN1(x, y, lowband_out);
        const sp = self.computeTheta(@intCast(n), bb, bb, lm, true, &b, &fill);
        const mid = @as(f32, @floatFromInt(sp.imid)) / 32768.0;
        const side = @as(f32, @floatFromInt(sp.iside)) / 32768.0;
        var cm: u32 = 0;
        if (n == 2) {
            var sbits: i32 = 0;
            if (sp.itheta != 0 and sp.itheta != 16384) sbits = 8;
            const mbits = b - sbits;
            const cc = sp.itheta > 8192;
            self.remaining -= sp.qalloc + sbits;
            var signv: i32 = 0;
            if (sbits != 0) signv = @intCast(self.rd.bits(1));
            const sign: f32 = @floatFromInt(1 - 2 * signv);
            if (cc) {
                cm = self.quantBand(y, mbits, bb, lowband, lm, lowband_out, 1.0, fill_in);
                x[0] = -sign * y[1];
                x[1] = sign * y[0];
            } else {
                cm = self.quantBand(x, mbits, bb, lowband, lm, lowband_out, 1.0, fill_in);
                y[0] = -sign * x[1];
                y[1] = sign * x[0];
            }
            x[0] *= mid;
            x[1] *= mid;
            y[0] *= side;
            y[1] *= side;
            const t0 = x[0];
            x[0] = t0 - y[0];
            y[0] += t0;
            const t1 = x[1];
            x[1] = t1 - y[1];
            y[1] += t1;
        } else {
            var mbits: i32 = @max(0, @min(b, @divTrunc(b - sp.delta, 2)));
            var sbits: i32 = b - mbits;
            self.remaining -= sp.qalloc;
            var rebalance = self.remaining;
            if (mbits >= sbits) {
                cm = self.quantBand(x, mbits, bb, lowband, lm, lowband_out, 1.0, fill);
                rebalance = mbits - (rebalance - self.remaining);
                if (rebalance > 24 and sp.itheta != 0) sbits += rebalance - 24;
                cm |= self.quantBand(y, sbits, bb, null, lm, null, side, fill >> @intCast(bb));
            } else {
                cm = self.quantBand(y, sbits, bb, null, lm, null, side, fill >> @intCast(bb));
                rebalance = sbits - (rebalance - self.remaining);
                if (rebalance > 24 and sp.itheta != 16384) mbits += rebalance - 24;
                cm |= self.quantBand(x, mbits, bb, lowband, lm, lowband_out, 1.0, fill);
            }
            var xp: f32 = 0;
            var side_e: f32 = 0;
            for (x, y) |xv, yv| {
                xp += xv * yv;
                side_e += yv * yv;
            }
            xp *= mid;
            const el = mid * mid + side_e - 2.0 * xp;
            const er = mid * mid + side_e + 2.0 * xp;
            if (er < 6e-4 or el < 6e-4) {
                @memcpy(y, x);
            } else {
                const lgain = 1.0 / @sqrt(el);
                const rgain = 1.0 / @sqrt(er);
                for (x, y) |*xv, *yv| {
                    const l = mid * xv.*;
                    const r = yv.*;
                    xv.* = lgain * (l - r);
                    yv.* = rgain * (l + r);
                }
            }
        }
        if (sp.inv) {
            for (y) |*yv| yv.* = -yv.*;
        }
        return cm;
    }
};
const CeltState = struct {
    energy: [2][21]f32 = undefined,
    prev1: [2][21]f32 = undefined,
    prev2: [2][21]f32 = undefined,
    tail: [2][120]f32 = undefined,
    hist: [2][1024]f32 = undefined,
    deemph: [2]f32 = .{ 0, 0 },
    pf_period: i32 = 15,
    pf_gains: [3]f32 = .{ 0, 0, 0 },
    pf_trans_start: [4]u64 = .{ 0, 0, 0, 0 },
    pf_trans_old_period: [4]i32 = .{ 15, 15, 15, 15 },
    pf_trans_new_period: [4]i32 = .{ 15, 15, 15, 15 },
    pf_trans_old_gains: [4][3]f32 = .{ .{ 0, 0, 0 }, .{ 0, 0, 0 }, .{ 0, 0, 0 }, .{ 0, 0, 0 } },
    pf_trans_new_gains: [4][3]f32 = .{ .{ 0, 0, 0 }, .{ 0, 0, 0 }, .{ 0, 0, 0 }, .{ 0, 0, 0 } },
    pf_trans_count: usize = 0,
    pf_pos: u64 = 0,
    seed: u32 = 0,
};
var celt_imdct_cos: [7680]f64 = @splat(0);
var celt_imdct_cos_n: usize = 0;
fn celtImdctCosTable(n: usize) []const f64 {
    if (celt_imdct_cos_n != n) {
        const total = 8 * n;
        var i: usize = 0;
        while (i < total) : (i += 1) {
            celt_imdct_cos[i] = cos(3.141592653589793 * @as(f64, @floatFromInt(i)) / (4.0 * @as(f64, @floatFromInt(n))));
        }
        celt_imdct_cos_n = n;
    }
    return celt_imdct_cos[0 .. 8 * n];
}
fn celtDecodeFrame(st: *CeltState, frame: [*]const u8, frame_len: usize, channels: usize, lm: usize, end_band: usize, out: *[2][960]f32) void {
    const frame_size: usize = @as(usize, 120) << @intCast(lm);
    const framebits: i32 = @intCast(frame_len * 8);
    var rd: CeltRd = undefined;
    rd.init(frame, frame_len);
    var silence = false;
    var consumed = rd.tell();
    if (consumed >= framebits) {
        silence = true;
    } else if (consumed == 1) {
        silence = rd.bitLogp(15);
    }
    var pf_period_new: i32 = 15;
    var pf_gains_new = [3]f32{ 0, 0, 0 };
    if (!silence and consumed + 16 <= framebits) {
        if (rd.bitLogp(1)) {
            const octave: i32 = @intCast(rd.uint(6));
            const period = (@as(i32, 16) << @intCast(octave)) + @as(i32, @intCast(rd.bits(@intCast(4 + octave)))) - 1;
            const gain = 0.09375 * @as(f32, @floatFromInt(rd.bits(3) + 1));
            const tapset = if (rd.tell() + 2 <= framebits) rd.icdf(&[_]u8{ 2, 1, 0 }, 2) else 0;
            const taps = [3][3]f32{ .{ 0.306640625, 0.217041015625, 0.129638671875 }, .{ 0.4638671875, 0.26806640625, 0 }, .{ 0.7998046875, 0.10009765625, 0 } };
            pf_period_new = @max(period, 15);
            pf_gains_new = .{ gain * taps[tapset][0], gain * taps[tapset][1], gain * taps[tapset][2] };
        }
        consumed = rd.tell();
    }
    {
        const slot = st.pf_trans_count % 4;
        st.pf_trans_start[slot] = st.pf_pos + 120;
        st.pf_trans_old_period[slot] = st.pf_period;
        st.pf_trans_old_gains[slot] = st.pf_gains;
        st.pf_trans_new_period[slot] = pf_period_new;
        st.pf_trans_new_gains[slot] = pf_gains_new;
        st.pf_trans_count += 1;
        st.pf_period = pf_period_new;
        st.pf_gains = pf_gains_new;
    }
    var transient = false;
    if (!silence and lm != 0 and consumed + 3 <= framebits) transient = rd.bitLogp(3);
    const blocks: usize = if (transient) @as(usize, 1) << @intCast(lm) else 1;
    const blocksize = frame_size / blocks;
    var alpha: f32 = @as(f32, @floatFromInt(([4]i32{ 29440, 26112, 21248, 16384 })[lm])) / 32768.0;
    var beta: f32 = 1.0 - @as(f32, @floatFromInt(([4]i32{ 30147, 22282, 12124, 6554 })[lm])) / 32768.0;
    var model: usize = 0;
    if (!silence and rd.tell() + 3 <= framebits and rd.bitLogp(3)) {
        alpha = 0;
        beta = 1.0 - 4915.0 / 32768.0;
        model = 1;
    }
    var prev = [2]f32{ 0, 0 };
    var bi: usize = 0;
    while (bi < 21) : (bi += 1) {
        var ch: usize = 0;
        while (ch < channels) : (ch += 1) {
            if (bi >= end_band) {
                st.energy[ch][bi] = 0;
                continue;
            }
            var value: f32 = 0;
            if (!silence) {
                const available = framebits - rd.tell();
                if (available >= 15) {
                    const k: usize = @as(usize, @min(bi, 20)) << 1;
                    value = @floatFromInt(rd.laplace(@as(i32, celt_eprob[lm][model][k]) << 7, @as(i32, celt_eprob[lm][model][k + 1]) << 6));
                } else if (available >= 2) {
                    const xv: i32 = @intCast(rd.icdf(&[_]u8{ 2, 1, 0 }, 2));
                    value = @floatFromInt((xv >> 1) ^ -(xv & 1));
                } else if (available >= 1) {
                    value = if (rd.bitLogp(1)) -1.0 else 0;
                } else value = -1;
            }
            st.energy[ch][bi] = @max(-9.0, st.energy[ch][bi]) * alpha + prev[ch] + value;
            prev[ch] += beta * value;
        }
    }
    var tf_res: [21]i32 = undefined; @memset(&tf_res, 0);
    if (!silence) {
        var diff: i32 = 0;
        var tf_changed: i32 = 0;
        var bits: i32 = if (transient) 2 else 4;
        consumed = rd.tell();
        const tf_select_bit: i32 = if (lm != 0 and consumed + bits + 1 <= framebits) 1 else 0;
        bi = 0;
        while (bi < end_band) : (bi += 1) {
            if (consumed + bits + tf_select_bit <= framebits) {
                if (rd.bitLogp(@intCast(bits))) diff ^= 1;
                consumed = rd.tell();
                tf_changed |= diff;
            }
            tf_res[bi] = diff;
            bits = if (transient) 4 else 5;
        }
        var tf_select: usize = 0;
        const tr: usize = if (transient) 1 else 0;
        if (tf_select_bit != 0 and celt_tf[lm][tr * 4 + @as(usize, @intCast(tf_changed))] != celt_tf[lm][tr * 4 + 2 + @as(usize, @intCast(tf_changed))]) {
            if (rd.bitLogp(1)) tf_select = 1;
        }
        bi = 0;
        while (bi < end_band) : (bi += 1) tf_res[bi] = celt_tf[lm][tr * 4 + tf_select * 2 + @as(usize, @intCast(tf_res[bi]))];
    }
    var spread: usize = 2;
    var pulses: [21]i32 = undefined; @memset(&pulses, 0);
    var fine_bits: [21]i32 = undefined; @memset(&fine_bits, 0);
    var fine_priority: [21]i32 = undefined; @memset(&fine_priority, 0);
    var coded_bands: usize = end_band;
    var intensity: usize = 0;
    var dual_stereo = false;
    var balance: i32 = 0;
    var anticollapse_needed: i32 = 0;
    if (!silence) {
        if (rd.tell() + 4 <= framebits) spread = rd.icdf(&[_]u8{ 25, 23, 2, 0 }, 5);
        var cap: [21]i32 = undefined; @memset(&cap, 0);
        bi = 0;
        while (bi < 21) : (bi += 1) {
            const width = celt_ebands[bi + 1] - celt_ebands[bi];
            cap[bi] = (@as(i32, celt_cache_caps[21 * (2 * lm + channels - 1) + bi]) + 64) * @as(i32, @intCast(channels)) * width * (@as(i32, 1) << @intCast(lm)) >> 2;
        }
        var boost: [21]i32 = undefined; @memset(&boost, 0);
        var totalbits: i32 = framebits << 3;
        var consumed_frac = rd.tellFrac();
        var dynalloc: i32 = 6;
        bi = 0;
        while (bi < end_band) : (bi += 1) {
            const width = celt_ebands[bi + 1] - celt_ebands[bi];
            var quanta = width << @intCast(lm) << @intCast(channels - 1);
            quanta = @min(quanta << 3, @max(48, quanta));
            var band_dynalloc = dynalloc;
            while (consumed_frac + (band_dynalloc << 3) < (framebits << 3) and boost[bi] < cap[bi]) {
                const add = rd.bitLogp(@intCast(band_dynalloc));
                consumed_frac = rd.tellFrac();
                if (!add) break;
                boost[bi] += quanta;
                totalbits -= quanta;
                band_dynalloc = 1;
            }
            if (boost[bi] != 0) dynalloc = @max(2, dynalloc - 1);
        }
        var alloctrim: i32 = 5;
        if (consumed_frac + 48 <= totalbits) alloctrim = @intCast(rd.icdf(&[_]u8{ 126, 124, 119, 109, 87, 41, 19, 9, 4, 2, 0 }, 7));
        totalbits = (framebits << 3) - rd.tellFrac() - 1;
        if (blocks > 1 and lm >= 2 and totalbits >= @as(i32, @intCast((lm + 2) << 3))) anticollapse_needed = 8;
        totalbits -= anticollapse_needed;
        var skip_bit: i32 = 0;
        if (totalbits >= 8) skip_bit = 8;
        totalbits -= skip_bit;
        var intensity_bit: i32 = 0;
        var dual_bit: i32 = 0;
        if (channels == 2) {
            intensity_bit = celt_log2frac[end_band];
            if (intensity_bit <= totalbits) {
                totalbits -= intensity_bit;
                if (totalbits >= 8) {
                    dual_bit = 8;
                    totalbits -= 8;
                }
            } else intensity_bit = 0;
        }
        var threshold: [21]i32 = undefined; @memset(&threshold, 0);
        var trim_offset: [21]i32 = undefined; @memset(&trim_offset, 0);
        bi = 0;
        while (bi < end_band) : (bi += 1) {
            const trim = alloctrim - 5 - @as(i32, @intCast(lm));
            const width = celt_ebands[bi + 1] - celt_ebands[bi];
            const band = width * @as(i32, @intCast(end_band - bi - 1));
            const duration: i32 = @intCast(lm + 3);
            const scale = duration + @as(i32, @intCast(channels)) - 1;
            threshold[bi] = @max(3 * width << @intCast(duration) >> 4, @as(i32, @intCast(channels)) << 3);
            trim_offset[bi] = trim * (band << @intCast(scale)) >> 6;
            if (width << @intCast(lm) == 1) trim_offset[bi] -= @as(i32, @intCast(channels)) << 3;
        }
        var low: i32 = 1;
        var high: i32 = 10;
        while (low <= high) {
            const center = (low + high) >> 1;
            var done = false;
            var total: i32 = 0;
            var ii: i32 = @intCast(end_band - 1);
            while (ii >= 0) : (ii -= 1) {
                const idx: usize = @intCast(ii);
                const width = celt_ebands[idx + 1] - celt_ebands[idx];
                var bandbits = width * @as(i32, celt_alloc[@intCast(center)][idx]) << @intCast(channels - 1) << @intCast(lm) >> 2;
                if (bandbits != 0) bandbits = @max(0, bandbits + trim_offset[idx]);
                bandbits += boost[idx];
                if (bandbits >= threshold[idx] or done) {
                    done = true;
                    total += @min(bandbits, cap[idx]);
                } else if (bandbits >= @as(i32, @intCast(channels)) << 3) total += @as(i32, @intCast(channels)) << 3;
            }
            if (total > totalbits) high = center - 1 else low = center + 1;
        }
        high = low;
        low -= 1;
        var bits1: [21]i32 = undefined; @memset(&bits1, 0);
        var bits2: [21]i32 = undefined; @memset(&bits2, 0);
        var skip_start: usize = 0;
        bi = 0;
        while (bi < end_band) : (bi += 1) {
            const width = celt_ebands[bi + 1] - celt_ebands[bi];
            bits1[bi] = width * @as(i32, celt_alloc[@intCast(low)][bi]) << @intCast(channels - 1) << @intCast(lm) >> 2;
            bits2[bi] = if (high >= 11) cap[bi] else width * @as(i32, celt_alloc[@intCast(high)][bi]) << @intCast(channels - 1) << @intCast(lm) >> 2;
            if (bits1[bi] != 0) bits1[bi] = @max(0, bits1[bi] + trim_offset[bi]);
            if (bits2[bi] != 0) bits2[bi] = @max(0, bits2[bi] + trim_offset[bi]);
            if (low != 0) bits1[bi] += boost[bi];
            bits2[bi] += boost[bi];
            if (boost[bi] != 0) skip_start = bi;
            bits2[bi] = @max(0, bits2[bi] - bits1[bi]);
        }
        low = 0;
        high = 64;
        var iter: usize = 0;
        while (iter < 6) : (iter += 1) {
            const center = (low + high) >> 1;
            var done = false;
            var total: i32 = 0;
            var ii: i32 = @intCast(end_band - 1);
            while (ii >= 0) : (ii -= 1) {
                const idx: usize = @intCast(ii);
                const bandbits = bits1[idx] + (center * bits2[idx] >> 6);
                if (bandbits >= threshold[idx] or done) {
                    done = true;
                    total += @min(bandbits, cap[idx]);
                } else if (bandbits >= @as(i32, @intCast(channels)) << 3) total += @as(i32, @intCast(channels)) << 3;
            }
            if (total > totalbits) high = center else low = center;
        }
        var done = false;
        var total: i32 = 0;
        var ii: i32 = @intCast(end_band - 1);
        while (ii >= 0) : (ii -= 1) {
            const idx: usize = @intCast(ii);
            var bandbits = bits1[idx] + (low * bits2[idx] >> 6);
            if (bandbits >= threshold[idx] or done) {
                done = true;
            } else {
                bandbits = if (bandbits >= @as(i32, @intCast(channels)) << 3) @as(i32, @intCast(channels)) << 3 else 0;
            }
            bandbits = @min(bandbits, cap[idx]);
            pulses[idx] = bandbits;
            total += bandbits;
        }
        coded_bands = end_band;
        while (true) {
            const j = coded_bands - 1;
            if (j == skip_start) {
                totalbits += skip_bit;
                break;
            }
            var remaining = totalbits - total;
            const span = celt_ebands[j + 1] - celt_ebands[0];
            const per = @divTrunc(remaining, span);
            remaining -= per * span;
            var allocation = pulses[j] + per * (celt_ebands[j + 1] - celt_ebands[j]) + @max(0, remaining - celt_ebands[j]);
            if (allocation >= @max(threshold[j], @as(i32, @intCast(channels + 1)) << 3)) {
                if (rd.bitLogp(1)) break;
                total += 8;
                allocation -= 8;
            }
            total -= pulses[j];
            if (intensity_bit != 0) {
                total -= intensity_bit;
                intensity_bit = celt_log2frac[j];
                total += intensity_bit;
            }
            pulses[j] = if (allocation >= @as(i32, @intCast(channels)) << 3) @as(i32, @intCast(channels)) << 3 else 0;
            total += pulses[j];
            coded_bands -= 1;
        }
        if (intensity_bit != 0) intensity = rd.uint(@intCast(coded_bands + 1));
        if (intensity == 0) {
            totalbits += dual_bit;
        } else if (dual_bit != 0) dual_stereo = rd.bitLogp(1);
        var remaining = totalbits - total;
        const span2 = celt_ebands[coded_bands] - celt_ebands[0];
        const per2 = @divTrunc(remaining, span2);
        remaining -= per2 * span2;
        bi = 0;
        while (bi < coded_bands) : (bi += 1) {
            const width = celt_ebands[bi + 1] - celt_ebands[bi];
            const add = @min(remaining, width);
            pulses[bi] += add + per2 * width;
            remaining -= add;
        }
        var extrabits: i32 = 0;
        bi = 0;
        while (bi < coded_bands) : (bi += 1) {
            const n = (celt_ebands[bi + 1] - celt_ebands[bi]) << @intCast(lm);
            const prev_extra = extrabits;
            pulses[bi] += extrabits;
            if (n > 1) {
                extrabits = @max(0, pulses[bi] - cap[bi]);
                pulses[bi] -= extrabits;
                const dof = n * @as(i32, @intCast(channels)) + if (channels == 2 and n > 2 and !dual_stereo and bi < intensity) @as(i32, 1) else 0;
                const temp = dof * (celt_logn[bi] + (@as(i32, @intCast(lm)) << 3));
                var offset = (temp >> 1) - dof * 21;
                if (n == 2) offset += dof << 1;
                if (pulses[bi] + offset < 2 * (dof << 3)) {
                    offset += temp >> 2;
                } else if (pulses[bi] + offset < 3 * (dof << 3)) offset += temp >> 3;
                var fb = @divTrunc(pulses[bi] + offset + (dof << 2), dof << 3);
                var max_bits = @min((pulses[bi] >> 3) >> @intCast(channels - 1), 8);
                max_bits = @max(max_bits, 0);
                fb = @max(0, @min(fb, max_bits));
                fine_bits[bi] = fb;
                fine_priority[bi] = if (fb * (dof << 3) >= pulses[bi] + offset) 1 else 0;
                pulses[bi] -= fb << @intCast(channels - 1) << 3;
            } else {
                extrabits = @max(0, pulses[bi] - (@as(i32, @intCast(channels)) << 3));
                pulses[bi] -= extrabits;
                fine_bits[bi] = 0;
                fine_priority[bi] = 1;
            }
            if (extrabits > 0) {
                const fineextra = @min(extrabits >> @intCast(channels + 2), 8 - fine_bits[bi]);
                fine_bits[bi] += fineextra;
                const extra_bits = fineextra << @intCast(channels + 2);
                fine_priority[bi] = if (extra_bits >= extrabits - prev_extra) 1 else 0;
                extrabits -= extra_bits;
            }
        }
        balance = extrabits;
        bi = coded_bands;
        while (bi < end_band) : (bi += 1) {
            fine_bits[bi] = pulses[bi] >> @intCast(channels - 1) >> 3;
            pulses[bi] = 0;
            fine_priority[bi] = if (fine_bits[bi] < 1) 1 else 0;
        }
        bi = 0;
        while (bi < end_band) : (bi += 1) {
            if (fine_bits[bi] == 0) continue;
            var ch: usize = 0;
            while (ch < channels) : (ch += 1) {
                const q2: f32 = @floatFromInt(rd.bits(@intCast(fine_bits[bi])));
                const offset = (q2 + 0.5) * @as(f32, @floatFromInt(@as(i32, 1) << @intCast(14 - fine_bits[bi]))) / 16384.0 - 0.5;
                st.energy[ch][bi] += offset;
            }
        }
    }
    var quant_seed: u32 = st.seed;
    var coeffs: [2][960]f32 = undefined; @memset(&coeffs[0], 0); @memset(&coeffs[1], 0);
    var collapse: [42]u32 = undefined; @memset(&collapse, 0);
    if (!silence) {
        var norm: [800]f32 = undefined; @memset(&norm, 0);
        var norm2: [800]f32 = undefined; @memset(&norm2, 0);
        const mm: usize = @as(usize, 1) << @intCast(lm);
        const bb: usize = if (transient) mm else 1;
        var ctx = CeltCtx{ .rd = &rd, .intensity = intensity, .spread = spread, .seed = st.seed };
        var lowband_offset: usize = 0;
        var update_lowband = true;
        var dual = dual_stereo;
        bi = 0;
        while (bi < end_band) : (bi += 1) {
            ctx.band = bi;
            ctx.tf = tf_res[bi];
            const xo = mm * @as(usize, @intCast(celt_ebands[bi]));
            const n = mm * @as(usize, @intCast(celt_ebands[bi + 1])) - xo;
            const tell = rd.tellFrac();
            if (bi != 0) balance -= tell;
            const remaining_bits = (framebits << 3) - anticollapse_needed - tell - 1;
            ctx.remaining = remaining_bits;
            var b: i32 = 0;
            if (bi < coded_bands) {
                const curr_balance = @divTrunc(balance, @min(3, @as(i32, @intCast(coded_bands - bi))));
                b = @max(0, @min(16383, @min(remaining_bits + 1, pulses[bi] + curr_balance)));
            }
            if ((mm * @as(usize, @intCast(celt_ebands[bi])) >= n or bi == 1) and (update_lowband or lowband_offset == 0)) lowband_offset = bi;
            if (bi == 1) {
                const n1 = mm * @as(usize, @intCast(celt_ebands[1] - celt_ebands[0]));
                const n2 = mm * @as(usize, @intCast(celt_ebands[2] - celt_ebands[1]));
                if (n2 > n1) {
                    @memcpy(norm[n1 .. n1 + (n1 - (2 * n1 - n2))], norm[2 * n1 - n2 .. n1]);
                    if (channels == 2) @memcpy(norm2[n1 .. n1 + (n1 - (2 * n1 - n2))], norm2[2 * n1 - n2 .. n1]);
                }
            }
            var effective: ?usize = null;
            var x_cm: u32 = (@as(u32, 1) << @intCast(bb)) - 1;
            var y_cm: u32 = x_cm;
            if (lowband_offset != 0 and (spread != 3 or bb > 1 or tf_res[bi] < 0)) {
                const eff = mm * @as(usize, @intCast(celt_ebands[lowband_offset])) -| n;
                effective = eff;
                var fold_start = lowband_offset;
                while (true) {
                    fold_start -= 1;
                    if (mm * @as(usize, @intCast(celt_ebands[fold_start])) <= eff) break;
                }
                var fold_end = lowband_offset - 1;
                while (true) {
                    fold_end += 1;
                    if (!(fold_end < bi and mm * @as(usize, @intCast(celt_ebands[fold_end])) < eff + n)) break;
                }
                x_cm = 0;
                y_cm = 0;
                var fi = fold_start;
                while (fi < fold_end) : (fi += 1) {
                    x_cm |= collapse[fi * channels];
                    y_cm |= collapse[fi * channels + channels - 1];
                }
            }
            if (dual and bi == intensity) {
                dual = false;
                var j: usize = 0;
                while (j < mm * @as(usize, @intCast(celt_ebands[bi]))) : (j += 1) norm[j] = 0.5 * (norm[j] + norm2[j]);
            }
            const last = bi == end_band - 1;
            if (dual and channels == 2) {
                var lb: ?[]f32 = null;
                if (effective) |eff| {
                    lb = norm[eff .. eff + n];
                }
                const lo: ?[]f32 = if (last) null else norm[xo .. xo + n];
                x_cm = ctx.quantBand(coeffs[0][xo .. xo + n], @divTrunc(b, 2), bb, lb, @intCast(lm), lo, 1.0, x_cm);
                var lb2: ?[]f32 = null;
                if (effective) |eff| {
                    lb2 = norm2[eff .. eff + n];
                }
                const lo2: ?[]f32 = if (last) null else norm2[xo .. xo + n];
                y_cm = ctx.quantBand(coeffs[1][xo .. xo + n], @divTrunc(b, 2), bb, lb2, @intCast(lm), lo2, 1.0, y_cm);
            } else {
                var lb: ?[]f32 = null;
                if (effective) |eff| {
                    lb = norm[eff .. eff + n];
                }
                const lo: ?[]f32 = if (last) null else norm[xo .. xo + n];
                if (channels == 2) {
                    x_cm = ctx.quantBandStereo(coeffs[0][xo .. xo + n], coeffs[1][xo .. xo + n], b, bb, lb, @intCast(lm), lo, x_cm | y_cm);
                } else {
                    x_cm = ctx.quantBand(coeffs[0][xo .. xo + n], b, bb, lb, @intCast(lm), lo, 1.0, x_cm | y_cm);
                }
                y_cm = x_cm;
            }
            collapse[bi * channels] = x_cm;
            collapse[bi * channels + channels - 1] = y_cm;
            balance += pulses[bi] + tell;
            update_lowband = b > @as(i32, @intCast(n)) << 3;
        }
        quant_seed = ctx.seed;
        st.seed = rd.rng;
    }
    var anticollapse = false;
    if (!silence and anticollapse_needed != 0) anticollapse = rd.bits(1) != 0;
    if (!silence) {
        var bits_left = framebits - rd.tell();
        var priority: i32 = 0;
        while (priority < 2) : (priority += 1) {
            bi = 0;
            while (bi < end_band and bits_left >= @as(i32, @intCast(channels))) : (bi += 1) {
                if (fine_priority[bi] != priority or fine_bits[bi] >= 8) continue;
                var ch: usize = 0;
                while (ch < channels) : (ch += 1) {
                    const q2: f32 = @floatFromInt(rd.bits(1));
                    const offset = (q2 - 0.5) * @as(f32, @floatFromInt(@as(i32, 1) << @intCast(13 - fine_bits[bi]))) / 16384.0;
                    st.energy[ch][bi] += offset;
                    bits_left -= 1;
                }
            }
        }
    }
    if (anticollapse) {
        var ac_seed = quant_seed;
        bi = 0;
        while (bi < end_band) : (bi += 1) {
            const n0: usize = @intCast(celt_ebands[bi + 1] - celt_ebands[bi]);
            const depth = @divTrunc(1 + pulses[bi], @as(i32, @intCast((n0 << @as(u6, @intCast(lm))))));
            const thresh = @exp2(-1.0 - 0.125 * @as(f32, @floatFromInt(depth)));
            const sqrt_1 = 1.0 / @sqrt(@as(f32, @floatFromInt((n0 << @as(u6, @intCast(lm))))));
            var ch: usize = 0;
            while (ch < channels) : (ch += 1) {
                var p1 = st.prev1[ch][bi];
                var p2 = st.prev2[ch][bi];
                if (channels == 1) {
                    p1 = @max(p1, st.prev1[1][bi]);
                    p2 = @max(p2, st.prev2[1][bi]);
                }
                const ediff = @max(0.0, st.energy[ch][bi] - @min(p1, p2));
                var r = @exp2(1.0 - ediff);
                if (lm == 3) r *= 1.4142135623730951;
                r = @min(thresh, r) * sqrt_1;
                const xo = @as(usize, @intCast(celt_ebands[bi])) << @intCast(lm);
                var renorm = false;
                var k: usize = 0;
                while (k < (@as(usize, 1) << @intCast(lm))) : (k += 1) {
                    if (collapse[bi * channels + ch] & (@as(u32, 1) << @intCast(k)) == 0) {
                        var j: usize = 0;
                        while (j < n0) : (j += 1) {
                            ac_seed = ac_seed *% 1664525 +% 1013904223;
                            coeffs[ch][xo + (j << @intCast(lm)) + k] = if (ac_seed & 0x8000 != 0) r else -r;
                        }
                        renorm = true;
                    }
                }
                if (renorm) celtRenorm(coeffs[ch][xo .. xo + ((n0 << @as(u6, @intCast(lm))))], 1.0);
            }
        }
    }
    if (silence) {
        for (&st.energy) |*row| for (row) |*e| {
            e.* = -28.0;
        };
        @memset(&coeffs[0], 0); @memset(&coeffs[1], 0);
    } else {
        var ch: usize = 0;
        while (ch < channels) : (ch += 1) {
            bi = 0;
            while (bi < end_band) : (bi += 1) {
                const xo = @as(usize, @intCast(celt_ebands[bi])) << @intCast(lm);
                const n = @as(usize, @intCast(celt_ebands[bi + 1] - celt_ebands[bi])) << @intCast(lm);
                const g = @exp2(@min(32.0, st.energy[ch][bi] + celt_emeans[bi]));
                var j: usize = 0;
                while (j < n) : (j += 1) coeffs[ch][xo + j] *= g;
            }
        }
    }
    var ch: usize = 0;
    while (ch < 2) : (ch += 1) {
        var framebuf: [1080]f32 = undefined; @memset(&framebuf, 0);
        @memcpy(framebuf[0..120], &st.tail[ch]);
        if (ch < channels) {
            var blk: usize = 0;
            while (blk < blocks) : (blk += 1) {
                const n = blocksize;
                var seg: [1080]f32 = undefined; @memset(&seg, 0);
                const table = celtImdctCosTable(n);
                const period: i64 = @intCast(8 * n);
                var nn: usize = 0;
                while (nn < n + 120) : (nn += 1) {
                    var sum: f64 = 0;
                    const a: i64 = 2 * @as(i64, @intCast(nn + n)) - 119;
                    var kk: usize = 0;
                    while (kk < n) : (kk += 1) {
                        const xv = coeffs[ch][kk * blocks + blk];
                        if (xv != 0) {
                            const idx: usize = @intCast(@mod(a * (2 * @as(i64, @intCast(kk)) + 1), period));
                            sum += @as(f64, xv) * table[idx];
                        }
                    }
                    var w: f32 = 1.0;
                    if (nn < 120) w = @as(f32, @floatFromInt(celt_window[nn])) / 32768.0;
                    if (nn >= n) w = @as(f32, @floatFromInt(celt_window[n + 119 - nn])) / 32768.0;
                    seg[nn] = @floatCast(sum / 32768.0 * @as(f64, w));
                }
                var j: usize = 0;
                while (j < n + 120) : (j += 1) framebuf[blk * blocksize + j] += seg[j];
            }
        }
        @memcpy(&st.tail[ch], framebuf[frame_size .. frame_size + 120]);
        var orig: [960]f32 = undefined;
        @memcpy(orig[0..frame_size], framebuf[0..frame_size]);
        var i: usize = 0;
        while (i < frame_size) : (i += 1) {
            var add: f32 = 0;
            const t = st.pf_pos + i;
            var periods = [2]i32{ st.pf_period, st.pf_period };
            var gains = [2][3]f32{ st.pf_gains, st.pf_gains };
            var weights = [2]f32{ 0, 1 };
            if (st.pf_trans_count > 0) {
                const ntrans = @min(st.pf_trans_count, 4);
                var best: ?usize = null;
                var k: usize = 0;
                while (k < ntrans) : (k += 1) {
                    const slot = (st.pf_trans_count - ntrans + k) % 4;
                    if (st.pf_trans_start[slot] <= t) best = slot;
                }
                if (best) |slot| {
                    periods = .{ st.pf_trans_old_period[slot], st.pf_trans_new_period[slot] };
                    gains = .{ st.pf_trans_old_gains[slot], st.pf_trans_new_gains[slot] };
                    const dt = t - st.pf_trans_start[slot];
                    if (dt < 120) {
                        const w = @as(f32, @floatFromInt(celt_window[@intCast(dt)])) / 32768.0;
                        weights = .{ 1.0 - w * w, w * w };
                    }
                } else {
                    const slot = (st.pf_trans_count - ntrans) % 4;
                    periods = .{ st.pf_trans_old_period[slot], st.pf_trans_old_period[slot] };
                    gains = .{ st.pf_trans_old_gains[slot], st.pf_trans_old_gains[slot] };
                }
            }
            var which: usize = 0;
            while (which < 2) : (which += 1) {
                const wgt: f32 = weights[which];
                if (wgt == 0) continue;
                const period: i32 = periods[which];
                const get = struct {
                    fn at(hist: *const [1024]f32, cur: *const [960]f32, pos: i32) f32 {
                        if (pos >= 0) return cur[@intCast(pos)];
                        const hp = 1024 + pos;
                        return if (hp >= 0) hist[@intCast(hp)] else 0;
                    }
                }.at;
                const base: i32 = @as(i32, @intCast(i)) - period;
                add += wgt * (gains[which][0] * get(&st.hist[ch], &orig, base) + gains[which][1] * (get(&st.hist[ch], &orig, base - 1) + get(&st.hist[ch], &orig, base + 1)) + gains[which][2] * (get(&st.hist[ch], &orig, base - 2) + get(&st.hist[ch], &orig, base + 2)));
            }
            orig[i] += add;
        }
        if (frame_size < 1024) {
            @memmove(st.hist[ch][0 .. 1024 - frame_size], st.hist[ch][frame_size..1024]);
            @memcpy(st.hist[ch][1024 - frame_size .. 1024], orig[0..frame_size]);
        }
        i = 0;
        while (i < frame_size) : (i += 1) {
            const tmp = orig[i] + st.deemph[ch];
            st.deemph[ch] = tmp * 0.8500061;
            out[ch][i] = tmp;
        }
    }
    st.pf_pos += frame_size;
    if (channels == 1) st.energy[1] = st.energy[0];
    st.prev2 = st.prev1;
    st.prev1 = st.energy;
    if (channels == 1) {
        st.prev1[1] = st.prev1[0];
        st.prev2[1] = st.prev2[0];
    }
}
fn opusDecodeOgg(d: [*]const u8, len: usize, o: *Pcm, info: *OpusInfo, err: ?[*]u8, errcap: usize) c_int {
    return opusDecodeOggRange(d, len, o, info, err, errcap, 0, ~@as(usize, 0));
}
fn opusDecodeOggRange(d: [*]const u8, len: usize, o: *Pcm, info: *OpusInfo, err: ?[*]u8, errcap: usize, from: usize, to: usize) c_int {
    return opusDecodeOggRangeEx(d, len, o, info, err, errcap, from, to, true);
}
fn opusDecodeOggRangeEx(d: [*]const u8, len: usize, o: *Pcm, info: *OpusInfo, err: ?[*]u8, errcap: usize, from: usize, to: usize, apply_preskip: bool) c_int {
    if (info.channels < 1 or info.channels > 2 or info.mapping_family != 0) {
        abi.setErr(err, errcap, "opus multistream unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    const out_channels: usize = @intCast(info.channels);
    const pre: usize = if (apply_preskip and info.pre_skip > 0) @intCast(info.pre_skip) else 0;
    const keep_from = pre + from;
    const keep_to = if (to == ~@as(usize, 0)) to else pre + to;
    var cap_frames: usize = if (to == ~@as(usize, 0)) 48000 else @max(960, @min(48000, to - from + 960));
    var buf = allocF32(cap_frames * out_channels) orelse return abi.ERR_OOM;
    var frames: usize = 0;
    var decoded: usize = 0;
    var st: CeltState = undefined; _ = c.memset(@ptrCast(&st), 0, @sizeOf(CeltState)); st.pf_period = 15;
    for (&st.prev1) |*row| for (row) |*e| { e.* = -28.0; };
    for (&st.prev2) |*row| for (row) |*e| { e.* = -28.0; };
    var pos: usize = 0;
    var packet_buf: [65536]u8 = undefined;
    var packet_len: usize = 0;
    var seen_head = false;
    while (pos < len) {
        if (pos + 27 > len or !tagEq(d, pos, "OggS")) break;
        const segments = d[pos + 26];
        if (pos + 27 + segments > len) break;
        var body = pos + 27 + segments;
        var si: usize = 0;
        while (si < segments) : (si += 1) {
            const seg_len = d[pos + 27 + si];
            if (body + seg_len > len) break;
            if (packet_len + seg_len > packet_buf.len) {
                c.free(@ptrCast(buf));
                abi.setErr(err, errcap, "opus packet too large");
                return abi.ERR_PARSE;
            }
            @memcpy(packet_buf[packet_len .. packet_len + seg_len], d[body .. body + seg_len]);
            packet_len += seg_len;
            body += seg_len;
            if (seg_len < 255) {
                if (packet_len >= 8 and c.memcmp(&packet_buf, "OpusHead", 8) == 0) {
                    seen_head = true;
                } else if (packet_len >= 8 and c.memcmp(&packet_buf, "OpusTags", 8) == 0) {
                } else if (seen_head and packet_len > 0) {
                    var pkt: OpusPacket = undefined;
                    if (if_opus_parse_packet(&packet_buf, packet_len, &pkt) != abi.OK) {
                        c.free(@ptrCast(buf));
                        abi.setErr(err, errcap, "opus packet parse failed");
                        return abi.ERR_PARSE;
                    }
                    if (pkt.config < 16) {
                        c.free(@ptrCast(buf));
                        abi.setErr(err, errcap, "opus silk/hybrid pcm decode unsupported");
                        return abi.ERR_UNSUPPORTED;
                    }
                    const lm: usize = @intCast(pkt.config & 3);
                    const end_band: usize = if (pkt.config < 20) 13 else if (pkt.config < 24) 17 else if (pkt.config < 28) 19 else 21;
                    const frame_size: usize = @as(usize, 120) << @intCast(lm);
                    const packet_frames = frame_size * @as(usize, @intCast(pkt.frame_count));
                    const decode_from = if (keep_from > 12000) keep_from - 12000 else 0;
                    if (decoded + packet_frames <= decode_from) {
                        decoded += packet_frames;
                        packet_len = 0;
                        continue;
                    }
                    var off = pkt.header_length;
                    var fi: usize = 0;
                    while (fi < @as(usize, @intCast(pkt.frame_count))) : (fi += 1) {
                        const flen = pkt.frame_sizes[fi];
                        var frame_out: [2][960]f32 = undefined;
                        celtDecodeFrame(&st, packet_buf[off..].ptr, flen, @intCast(pkt.channels), lm, end_band, &frame_out);
                        const lo = if (decoded < keep_from) keep_from - decoded else 0;
                        const hi = if (decoded + frame_size > keep_to) (if (keep_to > decoded) keep_to - decoded else 0) else frame_size;
                        if (hi > lo) {
                            const keep = hi - lo;
                            if (frames + keep > cap_frames) {
                                var new_cap = cap_frames * 2 + keep;
                                if (new_cap < frames + keep) new_cap = frames + keep;
                                const nb = allocF32(new_cap * out_channels) orelse {
                                    c.free(@ptrCast(buf));
                                    return abi.ERR_OOM;
                                };
                                @memcpy(nb[0 .. frames * out_channels], buf[0 .. frames * out_channels]);
                                c.free(@ptrCast(buf));
                                buf = nb;
                                cap_frames = new_cap;
                            }
                            const gain = @exp2(@as(f32, @floatFromInt(info.output_gain_q8)) / 256.0 / 6.020599913279624);
                            var i = lo;
                            while (i < hi) : (i += 1) {
                                const dst = frames + (i - lo);
                                if (out_channels == 1) {
                                    buf[dst] = if (pkt.channels == 2) (frame_out[0][i] + frame_out[1][i]) * 0.5 * gain else frame_out[0][i] * gain;
                                } else {
                                    buf[dst * 2] = frame_out[0][i] * gain;
                                    buf[dst * 2 + 1] = if (pkt.channels == 2) frame_out[1][i] * gain else frame_out[0][i] * gain;
                                }
                            }
                            frames += keep;
                        }
                        decoded += frame_size;
                        off += flen;
                    }
                }
                packet_len = 0;
            }
        }
        pos = body;
        if (keep_to != ~@as(usize, 0) and decoded >= keep_to) break;
    }
    if (!seen_head or decoded == 0) {
        c.free(@ptrCast(buf));
        abi.setErr(err, errcap, "opus no audio packets");
        return abi.ERR_PARSE;
    }
    var count = frames;
    if (apply_preskip and info.last_granule > 0 and info.last_granule != 0xffffffffffffffff) {
        const granule: usize = @intCast(info.last_granule);
        const granule_out = if (granule > pre) granule - pre else 0;
        const avail = if (granule_out > from) granule_out - from else 0;
        if (avail < count) count = avail;
    }
    if (!pcmInit(o, count, info.channels, 48000)) {
        c.free(@ptrCast(buf));
        return abi.ERR_OOM;
    }
    if (count > 0) @memcpy(o.samples.?[0 .. count * out_channels], buf[0 .. count * out_channels]);
    c.free(@ptrCast(buf));
    return abi.OK;
}
export fn if_opus_decode_ogg(data: ?[*]const u8, len: usize, out: ?*Pcm, info: ?*OpusInfo, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var local_info: OpusInfo = undefined;
    _ = c.memset(@ptrCast(&local_info), 0, @sizeOf(OpusInfo));
    if (!opusOggScan(d, len, &local_info)) return abi.ERR_NOT_FOUND;
    if (info) |inf| inf.* = local_info;
    return opusDecodeOgg(d, len, o, &local_info, err, errcap);
}
const OpusInfo = extern struct { version: c_int, channels: c_int, pre_skip: c_int, input_sample_rate: c_int, output_gain_q8: c_int, mapping_family: c_int, stream_count: c_int, coupled_count: c_int, packet_count: usize, total_bytes: usize, last_granule: u64 };
const OpusPacket = extern struct { config: c_int, mode: c_int, bandwidth: c_int, frame_duration_us: c_int, channels: c_int, frame_count: c_int, frame_sizes: [48]usize, packet_length: usize, header_length: usize };
fn opusFrameDurationUs(config: u32) c_int {
    if (config < 12) {
        const table = [4]c_int{ 10000, 20000, 40000, 60000 };
        return table[config & 3];
    } else if (config < 16) {
        const table = [2]c_int{ 10000, 20000 };
        return table[config & 1];
    } else {
        const table = [4]c_int{ 2500, 5000, 10000, 20000 };
        return table[config & 3];
    }
}
export fn if_opus_parse_packet(data: ?[*]const u8, len: usize, packet: ?*OpusPacket) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const pkt = packet orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(pkt), 0, @sizeOf(OpusPacket));
    if (len < 1) return abi.ERR_PARSE;
    const toc = d[0];
    const config: u32 = toc >> 3;
    pkt.config = @intCast(config);
    pkt.channels = if ((toc & 4) != 0) 2 else 1;
    pkt.mode = if (config < 12) 0 else if (config < 16) 2 else 1;
    pkt.bandwidth = if (config < 4) 0 else if (config < 8) 1 else if (config < 12) 2 else if (config < 14) 3 else if (config < 16) 4 else if (config < 20) 0 else if (config < 24) 2 else if (config < 28) 3 else 4;
    pkt.frame_duration_us = opusFrameDurationUs(config);
    const code = toc & 3;
    var pos: usize = 1;
    if (code == 0) {
        pkt.frame_count = 1;
        pkt.frame_sizes[0] = len - 1;
    } else if (code == 1) {
        if ((len - 1) % 2 != 0) return abi.ERR_PARSE;
        pkt.frame_count = 2;
        pkt.frame_sizes[0] = (len - 1) / 2;
        pkt.frame_sizes[1] = (len - 1) / 2;
    } else if (code == 2) {
        if (len < 2) return abi.ERR_PARSE;
        var first_len: usize = d[1];
        pos = 2;
        if (d[1] >= 252) {
            if (len < 3) return abi.ERR_PARSE;
            first_len = @as(usize, d[1]) + 4 * @as(usize, d[2]);
            pos = 3;
        }
        if (pos + first_len > len) return abi.ERR_PARSE;
        pkt.frame_count = 2;
        pkt.frame_sizes[0] = first_len;
        pkt.frame_sizes[1] = len - pos - first_len;
    } else {
        if (len < 2) return abi.ERR_PARSE;
        const count_byte = d[1];
        const count: usize = count_byte & 63;
        const vbr = (count_byte & 128) != 0;
        const padding = (count_byte & 64) != 0;
        if (count == 0 or count > 48) return abi.ERR_PARSE;
        pos = 2;
        var pad_len: usize = 0;
        if (padding) {
            while (true) {
                if (pos >= len) return abi.ERR_PARSE;
                const p = d[pos];
                pos += 1;
                pad_len += p;
                if (p < 255) break;
                pad_len -= 1;
            }
        }
        if (pos + pad_len > len) return abi.ERR_PARSE;
        const payload_end = len - pad_len;
        pkt.frame_count = @intCast(count);
        if (vbr) {
            var used: usize = 0;
            var i: usize = 0;
            while (i + 1 < count) : (i += 1) {
                if (pos >= payload_end) return abi.ERR_PARSE;
                var flen: usize = d[pos];
                pos += 1;
                if (flen >= 252) {
                    if (pos >= payload_end) return abi.ERR_PARSE;
                    flen += 4 * @as(usize, d[pos]);
                    pos += 1;
                }
                pkt.frame_sizes[i] = flen;
                used += flen;
            }
            if (pos + used > payload_end) return abi.ERR_PARSE;
            pkt.frame_sizes[count - 1] = payload_end - pos - used;
        } else {
            const avail = payload_end - pos;
            if (avail % count != 0) return abi.ERR_PARSE;
            var i: usize = 0;
            while (i < count) : (i += 1) pkt.frame_sizes[i] = avail / count;
        }
        pkt.header_length = pos;
        pkt.packet_length = len;
        return abi.OK;
    }
    pkt.header_length = pos;
    pkt.packet_length = len;
    return abi.OK;
}
const OpusFramePlan = extern struct {
    config: c_int,
    mode: c_int,
    bandwidth: c_int,
    channels: c_int,
    frame_duration_us: c_int,
    frame_samples_48k: c_int,
    frame_count: c_int,
    total_samples_48k: c_int,
    silk_sample_rate: c_int,
    silk_frames_per_opus_frame: c_int,
    silk_subframes_per_silk_frame: c_int,
    celt_end_band: c_int,
    celt_lm: c_int,
    header_length: usize,
    packet_length: usize,
};
export fn if_opus_frame_plan(data: ?[*]const u8, len: usize, out: ?*OpusFramePlan) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(o), 0, @sizeOf(OpusFramePlan));
    var pkt: OpusPacket = undefined;
    const rc = if_opus_parse_packet(d, len, &pkt);
    if (rc != abi.OK) return rc;
    if (pkt.frame_duration_us * pkt.frame_count > 120000) return abi.ERR_PARSE;
    o.config = pkt.config;
    o.mode = pkt.mode;
    o.bandwidth = pkt.bandwidth;
    o.channels = pkt.channels;
    o.frame_duration_us = pkt.frame_duration_us;
    o.frame_samples_48k = @divTrunc(pkt.frame_duration_us * 48, 1000);
    o.frame_count = pkt.frame_count;
    o.total_samples_48k = o.frame_samples_48k * pkt.frame_count;
    o.header_length = pkt.header_length;
    o.packet_length = pkt.packet_length;
    o.celt_lm = -1;
    if (pkt.mode != 1) {
        o.silk_sample_rate = switch (pkt.bandwidth) {
            0 => 8000,
            1 => 12000,
            else => 16000,
        };
        o.silk_frames_per_opus_frame = if (pkt.frame_duration_us > 20000) @divTrunc(pkt.frame_duration_us, 20000) else 1;
        o.silk_subframes_per_silk_frame = if (pkt.frame_duration_us == 10000) 2 else 4;
    }
    if (pkt.mode != 0) {
        o.celt_end_band = switch (pkt.bandwidth) {
            0 => 13,
            2 => 17,
            3 => 19,
            else => 21,
        };
        o.celt_lm = if (pkt.mode == 1) pkt.config & 3 else if (pkt.frame_duration_us == 10000) 2 else 3;
    }
    return abi.OK;
}
const OpusSilkHeader = extern struct {
    config: c_int,
    mode: c_int,
    bandwidth: c_int,
    channels: c_int,
    frame_duration_us: c_int,
    silk_frames: c_int,
    vad_flags: [6]c_int,
    lbrr_flags: [2]c_int,
    tell_bits: c_int,
    frame_length: usize,
};
export fn if_opus_silk_header(data: ?[*]const u8, len: usize, frame_index: usize, out: ?*OpusSilkHeader) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(o), 0, @sizeOf(OpusSilkHeader));
    var plan: OpusFramePlan = undefined;
    const rc = if_opus_frame_plan(d, len, &plan);
    if (rc != abi.OK) return rc;
    if (plan.mode == 1) return abi.ERR_UNSUPPORTED;
    var pkt: OpusPacket = undefined;
    if (if_opus_parse_packet(d, len, &pkt) != abi.OK) return abi.ERR_PARSE;
    if (frame_index >= @as(usize, @intCast(pkt.frame_count))) return abi.ERR_INVALID;
    var frame_off = pkt.header_length;
    var i: usize = 0;
    while (i < frame_index) : (i += 1) frame_off += pkt.frame_sizes[i];
    const frame_len = pkt.frame_sizes[frame_index];
    if (frame_len == 0 or frame_off + frame_len > len) return abi.ERR_PARSE;
    o.config = plan.config;
    o.mode = plan.mode;
    o.bandwidth = plan.bandwidth;
    o.channels = plan.channels;
    o.frame_duration_us = plan.frame_duration_us;
    o.silk_frames = plan.silk_frames_per_opus_frame;
    o.frame_length = frame_len;
    var rd: CeltRd = undefined;
    rd.init(d + frame_off, frame_len);
    var ch: usize = 0;
    while (ch < @as(usize, @intCast(plan.channels))) : (ch += 1) {
        var f: usize = 0;
        while (f < @as(usize, @intCast(plan.silk_frames_per_opus_frame))) : (f += 1) {
            o.vad_flags[ch * 3 + f] = if (rd.bitLogp(1)) 1 else 0;
        }
        o.lbrr_flags[ch] = if (rd.bitLogp(1)) 1 else 0;
    }
    o.tell_bits = rd.tell();
    return abi.OK;
}

export fn if_opus_silk_nlsf_to_lpc(nlsf: ?[*]const f32, order: usize, lpc: ?[*]f32) callconv(.c) c_int {
    const w = nlsf orelse return abi.ERR_INVALID;
    const a = lpc orelse return abi.ERR_INVALID;
    if (order < 2 or order > 16 or order % 2 != 0) return abi.ERR_INVALID;
    for (0..order) |i| {
        if (!(w[i] > 0) or !(w[i] < 3.141592653589793)) return abi.ERR_INVALID;
        if (i > 0 and !(w[i] > w[i - 1])) return abi.ERR_INVALID;
    }
    var p: [18]f64 = @splat(0);
    var q: [18]f64 = @splat(0);
    p[0] = 1;
    p[1] = 1;
    q[0] = 1;
    q[1] = -1;
    var p_len: usize = 2;
    var q_len: usize = 2;
    for (0..order) |i| {
        const c2 = -2.0 * @cos(@as(f64, w[i]));
        if (i % 2 == 0) {
            var np: [18]f64 = @splat(0);
            for (0..p_len) |k| {
                np[k] += p[k];
                np[k + 1] += p[k] * c2;
                np[k + 2] += p[k];
            }
            p = np;
            p_len += 2;
        } else {
            var nq: [18]f64 = @splat(0);
            for (0..q_len) |k| {
                nq[k] += q[k];
                nq[k + 1] += q[k] * c2;
                nq[k + 2] += q[k];
            }
            q = nq;
            q_len += 2;
        }
    }
    for (0..order) |i| a[i] = @floatCast(0.5 * (p[i + 1] + q[i + 1]));
    return abi.OK;
}
export fn if_opus_silk_lpc_synthesize(lpc: ?[*]const f32, order: usize, excitation: ?[*]const f32, gain: f32, state: ?[*]f32, out: ?[*]f32, count: usize) callconv(.c) c_int {
    const a = lpc orelse return abi.ERR_INVALID;
    const e = excitation orelse return abi.ERR_INVALID;
    const st = state orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (order < 1 or order > 16 or !(gain >= 0)) return abi.ERR_INVALID;
    for (0..count) |n| {
        var acc: f64 = @as(f64, gain) * e[n];
        for (0..order) |k| acc -= @as(f64, a[k]) * st[k];
        const y: f32 = @floatCast(acc);
        o[n] = y;
        var k = order;
        while (k > 1) : (k -= 1) st[k - 1] = st[k - 2];
        st[0] = y;
    }
    return abi.OK;
}
export fn if_opus_silk_ltp_synthesize(history: ?[*]const f32, history_len: usize, pitch_lag: usize, taps: ?[*]const f32, excitation: ?[*]const f32, out: ?[*]f32, count: usize) callconv(.c) c_int {
    const hist = history orelse return abi.ERR_INVALID;
    const b = taps orelse return abi.ERR_INVALID;
    const e = excitation orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (pitch_lag < 2 or history_len < pitch_lag + 2) return abi.ERR_INVALID;
    for (0..count) |n| {
        var acc: f64 = e[n];
        for (0..5) |k| {
            const back: i64 = @as(i64, @intCast(pitch_lag)) + 2 - @as(i64, @intCast(k)) - @as(i64, @intCast(n));
            const sample: f32 = if (back > 0) hist[history_len - @as(usize, @intCast(back))] else o[@as(usize, @intCast(-back))];
            acc += @as(f64, b[k]) * sample;
        }
        o[n] = @floatCast(acc);
    }
    return abi.OK;
}
export fn if_opus_silk_icdf_decode(data: ?[*]const u8, len: usize, icdf: ?[*]const u8, n: usize, out_symbol: ?*c_int, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const table = icdf orelse return abi.ERR_INVALID;
    const o = out_symbol orelse return abi.ERR_INVALID;
    if (len == 0 or n == 0 or n > 256) return abi.ERR_INVALID;
    for (0..n) |i| {
        if (i > 0 and table[i] >= table[i - 1]) return abi.ERR_PARSE;
    }
    if (table[n - 1] != 0) return abi.ERR_PARSE;
    var rd: CeltRd = undefined;
    rd.init(d, len);
    const fs = rd.decode(256);
    var symbol: usize = 0;
    while (symbol < n and table[symbol] > fs) symbol += 1;
    if (symbol >= n) symbol = n - 1;
    rd.update(table[symbol], if (symbol == 0) 256 else table[symbol - 1], 256);
    o.* = @intCast(symbol);
    if (out_tell_bits) |p| p.* = rd.tell();
    return abi.OK;
}
export fn if_opus_silk_side_info_decode(data: ?[*]const u8, len: usize, tables: ?[*]const u8, table_offsets: ?[*]const usize, table_counts: ?[*]const usize, table_count: usize, out_symbols: ?[*]c_int, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const flat = tables orelse return abi.ERR_INVALID;
    const offsets = table_offsets orelse return abi.ERR_INVALID;
    const counts = table_counts orelse return abi.ERR_INVALID;
    const out = out_symbols orelse return abi.ERR_INVALID;
    if (len == 0 or table_count == 0 or table_count > 64) return abi.ERR_INVALID;
    var rd: CeltRd = undefined;
    rd.init(d, len);
    for (0..table_count) |t| {
        const n = counts[t];
        if (n == 0 or n > 256) return abi.ERR_INVALID;
        const table = flat + offsets[t];
        for (0..n) |i| {
            if (i > 0 and table[i] >= table[i - 1]) return abi.ERR_PARSE;
        }
        if (table[n - 1] != 0) return abi.ERR_PARSE;
        const fs = rd.decode(256);
        var symbol: usize = 0;
        while (symbol < n and table[symbol] > fs) symbol += 1;
        if (symbol >= n) symbol = n - 1;
        rd.update(table[symbol], if (symbol == 0) 256 else table[symbol - 1], 256);
        out[t] = @intCast(symbol);
    }
    if (out_tell_bits) |p| p.* = rd.tell();
    return abi.OK;
}
export fn if_opus_silk_excitation(pulses: ?[*]const i32, count: usize, seed: ?*u32, voiced: bool, out: ?[*]f32) callconv(.c) c_int {
    const p = pulses orelse return abi.ERR_INVALID;
    const sd = seed orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (count > 4096) return abi.ERR_INVALID;
    var state = sd.*;
    for (0..count) |i| {
        state = state *% 196314165 +% 907633515;
        const dither: f32 = (@as(f32, @floatFromInt((state >> 16) & 0x7fff)) / 32768.0 - 0.5) * 0.03125;
        const scale: f32 = if (voiced) 1.0 else 0.75;
        o[i] = (@as(f32, @floatFromInt(p[i])) + dither) * scale;
    }
    sd.* = state;
    return abi.OK;
}
export fn if_opus_silk_upsample(src: ?[*]const f32, count: usize, factor: usize, out: ?[*]f32, out_cap: usize, out_count: ?*usize) callconv(.c) c_int {
    const s = src orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (count == 0 or factor < 1 or factor > 6) return abi.ERR_INVALID;
    const need = count * factor;
    if (out_count) |p| p.* = need;
    if (out_cap < need) return abi.ERR_INVALID;
    for (0..count) |i| {
        const cur = s[i];
        const next = if (i + 1 < count) s[i + 1] else cur;
        for (0..factor) |k| {
            const frac: f32 = @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(factor));
            o[i * factor + k] = cur + (next - cur) * frac;
        }
    }
    return abi.OK;
}
export fn if_opus_hybrid_mix(silk: ?[*]const f32, celt: ?[*]const f32, count: usize, silk_gain: f32, celt_gain: f32, out: ?[*]f32) callconv(.c) c_int {
    const s = silk orelse return abi.ERR_INVALID;
    const cc = celt orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!(silk_gain >= 0) or !(celt_gain >= 0)) return abi.ERR_INVALID;
    for (0..count) |i| {
        var v = s[i] * silk_gain + cc[i] * celt_gain;
        if (v > 1) v = 1;
        if (v < -1) v = -1;
        o[i] = v;
    }
    return abi.OK;
}export fn if_opus_silk_pulse_sign_decode(data: ?[*]const u8, len: usize, magnitudes: ?[*]const i32, count: usize, sign_logp: c_int, out_pulses: ?[*]i32, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const mag = magnitudes orelse return abi.ERR_INVALID;
    const out = out_pulses orelse return abi.ERR_INVALID;
    if (len == 0 or count > 4096 or sign_logp < 1 or sign_logp > 8) return abi.ERR_INVALID;
    for (0..count) |i| {
        if (mag[i] < 0) return abi.ERR_INVALID;
    }
    var rd: CeltRd = undefined;
    rd.init(d, len);
    for (0..count) |i| {
        if (mag[i] == 0) {
            out[i] = 0;
        } else if (rd.bitLogp(@intCast(sign_logp))) {
            out[i] = -mag[i];
        } else {
            out[i] = mag[i];
        }
    }
    if (out_tell_bits) |p| p.* = rd.tell();
    return abi.OK;
}
export fn if_opus_silk_synthesize_frame(pulses: ?[*]const i32, count: usize, seed: ?*u32, voiced: bool, pitch_lag: usize, ltp_taps: ?[*]const f32, history: ?[*]const f32, history_len: usize, lpc: ?[*]const f32, order: usize, gain: f32, lpc_state: ?[*]f32, upsample_factor: usize, out: ?[*]f32, out_cap: usize, out_count: ?*usize) callconv(.c) c_int {
    const p = pulses orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (count == 0 or count > 1024 or order < 1 or order > 16) return abi.ERR_INVALID;
    if (upsample_factor < 1 or upsample_factor > 6) return abi.ERR_INVALID;
    const need = count * upsample_factor;
    if (out_count) |oc| oc.* = need;
    if (out_cap < need) return abi.ERR_INVALID;
    var excitation: [1024]f32 = @splat(0);
    var rc = if_opus_silk_excitation(p, count, seed, voiced, &excitation);
    if (rc != abi.OK) return rc;
    var ltp_out: [1024]f32 = @splat(0);
    if (voiced and pitch_lag >= 2 and ltp_taps != null and history != null) {
        rc = if_opus_silk_ltp_synthesize(history, history_len, pitch_lag, ltp_taps, &excitation, &ltp_out, count);
        if (rc != abi.OK) return rc;
    } else {
        @memcpy(ltp_out[0..count], excitation[0..count]);
    }
    var synth: [1024]f32 = @splat(0);
    rc = if_opus_silk_lpc_synthesize(lpc, order, &ltp_out, gain, lpc_state, &synth, count);
    if (rc != abi.OK) return rc;
    var produced: usize = 0;
    rc = if_opus_silk_upsample(&synth, count, upsample_factor, o, out_cap, &produced);
    if (rc != abi.OK) return rc;
    for (0..produced) |i| {
        if (o[i] > 1) o[i] = 1;
        if (o[i] < -1) o[i] = -1;
    }
    return abi.OK;
}

fn silkIcdfSymbol(rd: *CeltRd, table: [*]const u8, n: usize) ?usize {
    if (n == 0 or n > 256) return null;
    for (0..n) |i| {
        if (i > 0 and table[i] >= table[i - 1]) return null;
    }
    if (table[n - 1] != 0) return null;
    const fs = rd.decode(256);
    var symbol: usize = 0;
    while (symbol < n and table[symbol] > fs) symbol += 1;
    if (symbol >= n) symbol = n - 1;
    rd.update(table[symbol], if (symbol == 0) 256 else table[symbol - 1], 256);
    return symbol;
}
fn silkShellSplit(rd: *CeltRd, tables: [*]const u8, offsets: [*]const usize, counts: [*]const usize, table_count: usize, out: [*]i32, start: usize, count: usize, total: i32) bool {
    if (count == 1) {
        out[start] = total;
        return true;
    }
    if (total < 0 or @as(usize, @intCast(total)) >= table_count) return false;
    const parent: usize = @intCast(total);
    const n = counts[parent];
    if (n != parent + 1) return false;
    const left = silkIcdfSymbol(rd, tables + offsets[parent], n) orelse return false;
    if (left > parent) return false;
    const half = count / 2;
    if (!silkShellSplit(rd, tables, offsets, counts, table_count, out, start, half, @intCast(left))) return false;
    return silkShellSplit(rd, tables, offsets, counts, table_count, out, start + half, half, total - @as(i32, @intCast(left)));
}
export fn if_opus_silk_shell_decode(data: ?[*]const u8, len: usize, total_pulses: c_int, count: usize, tables: ?[*]const u8, table_offsets: ?[*]const usize, table_counts: ?[*]const usize, table_count: usize, sign_logp: c_int, out_pulses: ?[*]i32, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const flat = tables orelse return abi.ERR_INVALID;
    const offsets = table_offsets orelse return abi.ERR_INVALID;
    const counts = table_counts orelse return abi.ERR_INVALID;
    const out = out_pulses orelse return abi.ERR_INVALID;
    if (len == 0 or total_pulses < 0 or total_pulses > 255) return abi.ERR_INVALID;
    if (count < 2 or count > 64 or (count & (count - 1)) != 0) return abi.ERR_INVALID;
    if (table_count <= @as(usize, @intCast(total_pulses)) or table_count > 256) return abi.ERR_INVALID;
    if (sign_logp < 0 or sign_logp > 8) return abi.ERR_INVALID;
    for (0..count) |i| out[i] = 0;
    var rd: CeltRd = undefined;
    rd.init(d, len);
    if (!silkShellSplit(&rd, flat, offsets, counts, table_count, out, 0, count, total_pulses)) return abi.ERR_PARSE;
    if (sign_logp > 0) {
        for (0..count) |i| {
            if (out[i] != 0 and rd.bitLogp(@intCast(sign_logp))) out[i] = -out[i];
        }
    }
    if (out_tell_bits) |p| p.* = rd.tell();
    return abi.OK;
}
export fn if_opus_silk_nlsf_reconstruct(codebook: ?[*]const f32, residuals: ?[*]const c_int, residual_center: c_int, order: usize, step: f32, min_spacing: f32, out_nlsf: ?[*]f32, out_lpc: ?[*]f32) callconv(.c) c_int {
    const cb = codebook orelse return abi.ERR_INVALID;
    const res = residuals orelse return abi.ERR_INVALID;
    const o = out_nlsf orelse return abi.ERR_INVALID;
    if (order < 2 or order > 16 or order % 2 != 0) return abi.ERR_INVALID;
    if (!(step > 0) or !(min_spacing > 0) or min_spacing * @as(f32, @floatFromInt(order + 1)) >= 3.141592653589793) return abi.ERR_INVALID;
    for (0..order) |i| {
        if (!(cb[i] > 0) or !(cb[i] < 3.141592653589793)) return abi.ERR_INVALID;
        o[i] = cb[i] + @as(f32, @floatFromInt(res[i] - residual_center)) * step;
    }
    for (0..order) |i| {
        const lo = min_spacing * @as(f32, @floatFromInt(i + 1));
        const hi = 3.141592653589793 - min_spacing * @as(f32, @floatFromInt(order - i));
        if (o[i] < lo) o[i] = lo;
        if (o[i] > hi) o[i] = hi;
        if (i > 0 and o[i] < o[i - 1] + min_spacing) o[i] = o[i - 1] + min_spacing;
    }
    var i = order;
    while (i > 1) : (i -= 1) {
        if (o[i - 2] > o[i - 1] - min_spacing) o[i - 2] = o[i - 1] - min_spacing;
    }
    if (out_lpc) |lpc| return if_opus_silk_nlsf_to_lpc(o, order, lpc);
    return abi.OK;
}
export fn if_opus_silk_pitch_lag_range(fs_khz: c_int, out_min_lag: ?*c_int, out_max_lag: ?*c_int) callconv(.c) c_int {
    if (fs_khz != 8 and fs_khz != 12 and fs_khz != 16) return abi.ERR_INVALID;
    if (out_min_lag) |p| p.* = fs_khz * 2;
    if (out_max_lag) |p| p.* = fs_khz * 18;
    return abi.OK;
}
export fn if_opus_silk_gain_from_index(gain_index: c_int, out_gain: ?*f32) callconv(.c) c_int {
    const o = out_gain orelse return abi.ERR_INVALID;
    if (gain_index < 0 or gain_index > 63) return abi.ERR_INVALID;
    const db: f64 = -12.0 + @as(f64, @floatFromInt(gain_index)) * 0.75;
    o.* = @floatCast(@exp(db * 0.1151292546497023));
    return abi.OK;
}
export fn if_opus_hybrid_synthesize_frame(pulses: ?[*]const i32, count: usize, seed: ?*u32, voiced: bool, pitch_lag: usize, ltp_taps: ?[*]const f32, history: ?[*]const f32, history_len: usize, lpc: ?[*]const f32, order: usize, gain: f32, lpc_state: ?[*]f32, upsample_factor: usize, celt: ?[*]const f32, silk_gain: f32, celt_gain: f32, out: ?[*]f32, out_cap: usize, out_count: ?*usize) callconv(.c) c_int {
    const cc = celt orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (count == 0 or count > 1024 or upsample_factor < 1 or upsample_factor > 6) return abi.ERR_INVALID;
    const need = count * upsample_factor;
    if (out_count) |p| p.* = need;
    if (out_cap < need) return abi.ERR_INVALID;
    var silk: [6144]f32 = @splat(0);
    var produced: usize = 0;
    const rc = if_opus_silk_synthesize_frame(pulses, count, seed, voiced, pitch_lag, ltp_taps, history, history_len, lpc, order, gain, lpc_state, upsample_factor, &silk, need, &produced);
    if (rc != abi.OK) return rc;
    if (produced != need) return abi.ERR_PARSE;
    return if_opus_hybrid_mix(&silk, cc, need, silk_gain, celt_gain, o);
}


fn silkParamsDecodeRd(rd: *CeltRd, gain_icdf: ?[*]const u8, gain_n: usize, nlsf_icdf: ?[*]const u8, nlsf_n: usize, residual_icdf: ?[*]const u8, residual_n: usize, pitch_icdf: ?[*]const u8, pitch_n: usize, ltp_icdf: ?[*]const u8, ltp_n: usize, codebooks: ?[*]const f32, codebook_count: usize, ltp_codebook: ?[*]const f32, ltp_count: usize, order: usize, residual_center: c_int, step: f32, min_spacing: f32, fs_khz: c_int, out_gain: ?*f32, out_gain_index: ?*c_int, out_nlsf: ?[*]f32, out_lpc: ?[*]f32, out_pitch_lag: ?*c_int, out_voiced: ?*bool, out_ltp_taps: ?[*]f32, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const gtab = gain_icdf orelse return abi.ERR_INVALID;
    const ntab = nlsf_icdf orelse return abi.ERR_INVALID;
    const rtab = residual_icdf orelse return abi.ERR_INVALID;
    const ptab = pitch_icdf orelse return abi.ERR_INVALID;
    const ltab = ltp_icdf orelse return abi.ERR_INVALID;
    const cbs = codebooks orelse return abi.ERR_INVALID;
    const ltps = ltp_codebook orelse return abi.ERR_INVALID;
    if (order < 2 or order > 16 or order % 2 != 0) return abi.ERR_INVALID;
    if (codebook_count == 0 or codebook_count > 64 or ltp_count == 0 or ltp_count > 64) return abi.ERR_INVALID;
    var min_lag: c_int = 0;
    var max_lag: c_int = 0;
    const lrc = if_opus_silk_pitch_lag_range(fs_khz, &min_lag, &max_lag);
    if (lrc != abi.OK) return lrc;
    const voiced = rd.bitLogp(1);
    const gain_index = silkIcdfSymbol(rd, gtab, gain_n) orelse return abi.ERR_PARSE;
    if (gain_index > 63) return abi.ERR_PARSE;
    const cb_index = silkIcdfSymbol(rd, ntab, nlsf_n) orelse return abi.ERR_PARSE;
    if (cb_index >= codebook_count) return abi.ERR_PARSE;
    var residuals: [16]c_int = @splat(0);
    for (0..order) |i| {
        const sym = silkIcdfSymbol(rd, rtab, residual_n) orelse return abi.ERR_PARSE;
        residuals[i] = @intCast(sym);
    }
    var pitch_lag: c_int = 0;
    var taps: [5]f32 = @splat(0);
    if (voiced) {
        const psym = silkIcdfSymbol(rd, ptab, pitch_n) orelse return abi.ERR_PARSE;
        pitch_lag = min_lag + @as(c_int, @intCast(psym));
        if (pitch_lag > max_lag) return abi.ERR_PARSE;
        const lsym = silkIcdfSymbol(rd, ltab, ltp_n) orelse return abi.ERR_PARSE;
        if (lsym >= ltp_count) return abi.ERR_PARSE;
        for (0..5) |i| taps[i] = ltps[lsym * 5 + i];
    }
    var gain: f32 = 0;
    const grc = if_opus_silk_gain_from_index(@intCast(gain_index), &gain);
    if (grc != abi.OK) return grc;
    var nlsf_buf: [16]f32 = @splat(0);
    var lpc_buf: [16]f32 = @splat(0);
    const nrc = if_opus_silk_nlsf_reconstruct(cbs + cb_index * order, &residuals, residual_center, order, step, min_spacing, &nlsf_buf, &lpc_buf);
    if (nrc != abi.OK) return nrc;
    if (out_gain) |o| o.* = gain;
    if (out_gain_index) |o| o.* = @intCast(gain_index);
    if (out_nlsf) |o| {
        for (0..order) |i| o[i] = nlsf_buf[i];
    }
    if (out_lpc) |o| {
        for (0..order) |i| o[i] = lpc_buf[i];
    }
    if (out_pitch_lag) |o| o.* = pitch_lag;
    if (out_voiced) |o| o.* = voiced;
    if (out_ltp_taps) |o| {
        for (0..5) |i| o[i] = taps[i];
    }
    if (out_tell_bits) |o| o.* = rd.tell();
    return abi.OK;
}

export fn if_opus_silk_params_decode(data: ?[*]const u8, len: usize, gain_icdf: ?[*]const u8, gain_n: usize, nlsf_icdf: ?[*]const u8, nlsf_n: usize, residual_icdf: ?[*]const u8, residual_n: usize, pitch_icdf: ?[*]const u8, pitch_n: usize, ltp_icdf: ?[*]const u8, ltp_n: usize, codebooks: ?[*]const f32, codebook_count: usize, ltp_codebook: ?[*]const f32, ltp_count: usize, order: usize, residual_center: c_int, step: f32, min_spacing: f32, fs_khz: c_int, out_gain: ?*f32, out_gain_index: ?*c_int, out_nlsf: ?[*]f32, out_lpc: ?[*]f32, out_pitch_lag: ?*c_int, out_voiced: ?*bool, out_ltp_taps: ?[*]f32, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (len == 0) return abi.ERR_INVALID;
    var rd: CeltRd = undefined;
    rd.init(d, len);
    return silkParamsDecodeRd(&rd, gain_icdf, gain_n, nlsf_icdf, nlsf_n, residual_icdf, residual_n, pitch_icdf, pitch_n, ltp_icdf, ltp_n, codebooks, codebook_count, ltp_codebook, ltp_count, order, residual_center, step, min_spacing, fs_khz, out_gain, out_gain_index, out_nlsf, out_lpc, out_pitch_lag, out_voiced, out_ltp_taps, out_tell_bits);
}
export fn if_opus_silk_frame_decode(data: ?[*]const u8, len: usize, gain_icdf: ?[*]const u8, gain_n: usize, nlsf_icdf: ?[*]const u8, nlsf_n: usize, residual_icdf: ?[*]const u8, residual_n: usize, pitch_icdf: ?[*]const u8, pitch_n: usize, ltp_icdf: ?[*]const u8, ltp_n: usize, codebooks: ?[*]const f32, codebook_count: usize, ltp_codebook: ?[*]const f32, ltp_count: usize, order: usize, residual_center: c_int, step: f32, min_spacing: f32, fs_khz: c_int, total_pulses: c_int, pulse_count: usize, shell_tables: ?[*]const u8, shell_offsets: ?[*]const usize, shell_counts: ?[*]const usize, shell_table_count: usize, sign_logp: c_int, seed: ?*u32, history: ?[*]const f32, history_len: usize, lpc_state: ?[*]f32, upsample_factor: usize, out_pcm: ?[*]f32, out_cap: usize, out_count: ?*usize, out_voiced: ?*bool, out_pitch_lag: ?*c_int, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const flat = shell_tables orelse return abi.ERR_INVALID;
    const offsets = shell_offsets orelse return abi.ERR_INVALID;
    const counts = shell_counts orelse return abi.ERR_INVALID;
    if (len == 0 or total_pulses < 0 or total_pulses > 255) return abi.ERR_INVALID;
    if (pulse_count < 2 or pulse_count > 64 or (pulse_count & (pulse_count - 1)) != 0) return abi.ERR_INVALID;
    if (shell_table_count <= @as(usize, @intCast(total_pulses)) or shell_table_count > 256) return abi.ERR_INVALID;
    if (sign_logp < 0 or sign_logp > 8) return abi.ERR_INVALID;
    var rd: CeltRd = undefined;
    rd.init(d, len);
    var gain: f32 = 0;
    var pitch_lag: c_int = 0;
    var voiced: bool = false;
    var lpc: [16]f32 = @splat(0);
    var taps: [5]f32 = @splat(0);
    var rc = silkParamsDecodeRd(&rd, gain_icdf, gain_n, nlsf_icdf, nlsf_n, residual_icdf, residual_n, pitch_icdf, pitch_n, ltp_icdf, ltp_n, codebooks, codebook_count, ltp_codebook, ltp_count, order, residual_center, step, min_spacing, fs_khz, &gain, null, null, &lpc, &pitch_lag, &voiced, &taps, null);
    if (rc != abi.OK) return rc;
    var pulses: [64]i32 = @splat(0);
    if (!silkShellSplit(&rd, flat, offsets, counts, shell_table_count, &pulses, 0, pulse_count, total_pulses)) return abi.ERR_PARSE;
    if (sign_logp > 0) {
        for (0..pulse_count) |i| {
            if (pulses[i] != 0 and rd.bitLogp(@intCast(sign_logp))) pulses[i] = -pulses[i];
        }
    }
    if (out_voiced) |p| p.* = voiced;
    if (out_pitch_lag) |p| p.* = pitch_lag;
    if (out_tell_bits) |p| p.* = rd.tell();
    rc = if_opus_silk_synthesize_frame(&pulses, pulse_count, seed, voiced, if (pitch_lag > 0) @intCast(pitch_lag) else 0, &taps, history, history_len, &lpc, order, gain, lpc_state, upsample_factor, out_pcm, out_cap, out_count);
    return rc;
}
export fn if_opus_hybrid_frame_decode(data: ?[*]const u8, len: usize, gain_icdf: ?[*]const u8, gain_n: usize, nlsf_icdf: ?[*]const u8, nlsf_n: usize, residual_icdf: ?[*]const u8, residual_n: usize, pitch_icdf: ?[*]const u8, pitch_n: usize, ltp_icdf: ?[*]const u8, ltp_n: usize, codebooks: ?[*]const f32, codebook_count: usize, ltp_codebook: ?[*]const f32, ltp_count: usize, order: usize, residual_center: c_int, step: f32, min_spacing: f32, fs_khz: c_int, total_pulses: c_int, pulse_count: usize, shell_tables: ?[*]const u8, shell_offsets: ?[*]const usize, shell_counts: ?[*]const usize, shell_table_count: usize, sign_logp: c_int, seed: ?*u32, history: ?[*]const f32, history_len: usize, lpc_state: ?[*]f32, upsample_factor: usize, celt: ?[*]const f32, silk_gain: f32, celt_gain: f32, out_pcm: ?[*]f32, out_cap: usize, out_count: ?*usize, out_voiced: ?*bool, out_pitch_lag: ?*c_int, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const cc = celt orelse return abi.ERR_INVALID;
    const o = out_pcm orelse return abi.ERR_INVALID;
    if (pulse_count == 0 or pulse_count > 64 or upsample_factor < 1 or upsample_factor > 6) return abi.ERR_INVALID;
    const need = pulse_count * upsample_factor;
    if (out_cap < need) return abi.ERR_INVALID;
    var silk: [384]f32 = @splat(0);
    var produced: usize = 0;
    const rc = if_opus_silk_frame_decode(data, len, gain_icdf, gain_n, nlsf_icdf, nlsf_n, residual_icdf, residual_n, pitch_icdf, pitch_n, ltp_icdf, ltp_n, codebooks, codebook_count, ltp_codebook, ltp_count, order, residual_center, step, min_spacing, fs_khz, total_pulses, pulse_count, shell_tables, shell_offsets, shell_counts, shell_table_count, sign_logp, seed, history, history_len, lpc_state, upsample_factor, &silk, need, &produced, out_voiced, out_pitch_lag, out_tell_bits);
    if (rc != abi.OK) return rc;
    if (produced != need) return abi.ERR_PARSE;
    if (out_count) |p| p.* = need;
    return if_opus_hybrid_mix(&silk, cc, need, silk_gain, celt_gain, o);
}

fn silkPriorIcdfFill(table: [*]u8, n: usize, decay: f64, floor_weight: f64, center: f64) void {
    var weights: [256]f64 = @splat(0);
    var total: f64 = 0;
    for (0..n) |i| {
        const dist = if (center >= 0) @abs(@as(f64, @floatFromInt(i)) - center) else @as(f64, @floatFromInt(i));
        weights[i] = @exp(-dist * (1.0 - decay) * 8.0) + floor_weight;
        total += weights[i];
    }
    var cum: f64 = 0;
    for (0..n) |i| {
        cum += weights[i] / total;
        if (i + 1 == n) {
            table[i] = 0;
            break;
        }
        var v: i64 = @intFromFloat(@round(256.0 * (1.0 - cum)));
        const reserve: i64 = @intCast(n - 1 - i);
        if (v < reserve) v = reserve;
        if (v > 255) v = 255;
        if (i > 0 and v >= table[i - 1]) v = @as(i64, table[i - 1]) - 1;
        if (v < reserve) v = reserve;
        table[i] = @intCast(v);
    }
}
export fn if_opus_silk_prior_icdf(kind: c_int, table: ?[*]u8, cap: usize, out_n: ?*usize) callconv(.c) c_int {
    const t = table orelse return abi.ERR_INVALID;
    var n: usize = 0;
    var decay: f64 = 0.95;
    var floor_weight: f64 = 0.2;
    var center: f64 = -1;
    switch (kind) {
        0 => { n = 64; decay = 0.985; floor_weight = 0.35; },
        1 => { n = 32; decay = 0.97; floor_weight = 0.2; },
        2 => { n = 9; decay = 0.92; floor_weight = 0.05; center = 4; },
        3 => { n = 128; decay = 0.995; floor_weight = 0.3; },
        4 => { n = 8; decay = 0.94; floor_weight = 0.1; },
        else => return abi.ERR_INVALID,
    }
    if (cap < n) return abi.ERR_INVALID;
    silkPriorIcdfFill(t, n, decay, floor_weight, center);
    if (out_n) |o| o.* = n;
    return abi.OK;
}
export fn if_opus_silk_pitch_contour(lag: c_int, contour: c_int, subframe: c_int, fs_khz: c_int, out_lag: ?*c_int) callconv(.c) c_int {
    const o = out_lag orelse return abi.ERR_INVALID;
    if (contour < 0 or contour > 7 or subframe < 0 or subframe > 3) return abi.ERR_INVALID;
    var min_lag: c_int = 0;
    var max_lag: c_int = 0;
    const rc = if_opus_silk_pitch_lag_range(fs_khz, &min_lag, &max_lag);
    if (rc != abi.OK) return rc;
    const offsets = [8][4]c_int{
        .{ 0, 0, 0, 0 },
        .{ -2, -1, 0, 1 },
        .{ 2, 1, 0, -1 },
        .{ -1, 0, 1, 2 },
        .{ 1, 0, -1, -2 },
        .{ 0, -1, -2, -1 },
        .{ 0, 1, 2, 1 },
        .{ -1, 1, -1, 1 },
    };
    var value: c_int = lag + offsets[@intCast(contour)][@intCast(subframe)];
    if (value < min_lag) value = min_lag;
    if (value > max_lag) value = max_lag;
    o.* = value;
    return abi.OK;
}
export fn if_opus_silk_stereo_mix(mid: ?[*]const f32, side: ?[*]const f32, count: usize, mid_gain: f32, side_gain: f32, out_left: ?[*]f32, out_right: ?[*]f32) callconv(.c) c_int {
    const m = mid orelse return abi.ERR_INVALID;
    const sd = side orelse return abi.ERR_INVALID;
    const ol = out_left orelse return abi.ERR_INVALID;
    const orr = out_right orelse return abi.ERR_INVALID;
    if (count == 0 or count > 8192) return abi.ERR_INVALID;
    if (!(mid_gain >= 0) or !(side_gain >= 0) or mid_gain > 4 or side_gain > 4) return abi.ERR_INVALID;
    for (0..count) |i| {
        var left: f32 = mid_gain * m[i] + side_gain * sd[i];
        var right: f32 = mid_gain * m[i] - side_gain * sd[i];
        if (left > 1) left = 1;
        if (left < -1) left = -1;
        if (right > 1) right = 1;
        if (right < -1) right = -1;
        ol[i] = left;
        orr[i] = right;
    }
    return abi.OK;
}
export fn if_opus_silk_prior_frame_decode(data: ?[*]const u8, len: usize, fs_khz: c_int, total_pulses: c_int, pulse_count: usize, seed: ?*u32, history: ?[*]const f32, history_len: usize, lpc_state: ?[*]f32, upsample_factor: usize, out_pcm: ?[*]f32, out_cap: usize, out_count: ?*usize, out_voiced: ?*bool, out_pitch_lag: ?*c_int, out_tell_bits: ?*c_int) callconv(.c) c_int {
    if (fs_khz != 8 and fs_khz != 12 and fs_khz != 16) return abi.ERR_INVALID;
    if (total_pulses < 0 or total_pulses > 64) return abi.ERR_INVALID;
    const order: usize = if (fs_khz == 16) 16 else 10;
    var gain_table: [64]u8 = @splat(0);
    var nlsf_table: [32]u8 = @splat(0);
    var residual_table: [9]u8 = @splat(0);
    var pitch_table: [128]u8 = @splat(0);
    var ltp_table: [8]u8 = @splat(0);
    var rc = if_opus_silk_prior_icdf(0, &gain_table, gain_table.len, null);
    if (rc != abi.OK) return rc;
    rc = if_opus_silk_prior_icdf(1, &nlsf_table, nlsf_table.len, null);
    if (rc != abi.OK) return rc;
    rc = if_opus_silk_prior_icdf(2, &residual_table, residual_table.len, null);
    if (rc != abi.OK) return rc;
    rc = if_opus_silk_prior_icdf(3, &pitch_table, pitch_table.len, null);
    if (rc != abi.OK) return rc;
    rc = if_opus_silk_prior_icdf(4, &ltp_table, ltp_table.len, null);
    if (rc != abi.OK) return rc;
    var codebooks: [32 * 16]f32 = @splat(0);
    for (0..32) |cb| {
        const scale: f64 = 0.92 + 0.02 * @as(f64, @floatFromInt(cb / 8));
        const shift: f64 = (@as(f64, @floatFromInt(cb % 8)) - 3.5) * 0.008;
        for (0..order) |i| {
            const base: f64 = 3.141592653589793 * @as(f64, @floatFromInt(i + 1)) / @as(f64, @floatFromInt(order + 1));
            codebooks[cb * order + i] = @floatCast(1.5707963267948966 + (base - 1.5707963267948966) * scale + shift);
        }
    }
    var ltp_codebook: [8 * 5]f32 = @splat(0);
    for (0..8) |cb| {
        const peak: f32 = 0.15 + 0.07 * @as(f32, @floatFromInt(cb));
        ltp_codebook[cb * 5 + 0] = peak * 0.4;
        ltp_codebook[cb * 5 + 1] = peak * 0.8;
        ltp_codebook[cb * 5 + 2] = peak;
        ltp_codebook[cb * 5 + 3] = peak * 0.8;
        ltp_codebook[cb * 5 + 4] = peak * 0.4;
    }
    var shell_tables: [4224]u8 = @splat(0);
    var shell_offsets: [65]usize = @splat(0);
    var shell_counts: [65]usize = @splat(0);
    var pos: usize = 0;
    const shell_total: usize = @intCast(total_pulses);
    for (0..shell_total + 1) |t| {
        shell_offsets[t] = pos;
        shell_counts[t] = t + 1;
        silkPriorIcdfFill(@ptrCast(&shell_tables[pos]), t + 1, 0.96, 0.08, @as(f64, @floatFromInt(t)) / 2.0);
        pos += t + 1;
    }
    return if_opus_silk_frame_decode(data, len, &gain_table, gain_table.len, &nlsf_table, nlsf_table.len, &residual_table, residual_table.len, &pitch_table, pitch_table.len, &ltp_table, ltp_table.len, &codebooks, 32, &ltp_codebook, 8, order, 4, 0.01, 0.03, fs_khz, total_pulses, pulse_count, &shell_tables, &shell_offsets, &shell_counts, shell_total + 1, 1, seed, history, history_len, lpc_state, upsample_factor, out_pcm, out_cap, out_count, out_voiced, out_pitch_lag, out_tell_bits);
}
export fn if_opus_hybrid_prior_frame_decode(data: ?[*]const u8, len: usize, fs_khz: c_int, total_pulses: c_int, pulse_count: usize, seed: ?*u32, history: ?[*]const f32, history_len: usize, lpc_state: ?[*]f32, upsample_factor: usize, celt: ?[*]const f32, silk_gain: f32, celt_gain: f32, out_pcm: ?[*]f32, out_cap: usize, out_count: ?*usize, out_voiced: ?*bool, out_pitch_lag: ?*c_int, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const cc = celt orelse return abi.ERR_INVALID;
    const o = out_pcm orelse return abi.ERR_INVALID;
    if (pulse_count == 0 or pulse_count > 64 or upsample_factor < 1 or upsample_factor > 6) return abi.ERR_INVALID;
    const need = pulse_count * upsample_factor;
    if (out_cap < need) return abi.ERR_INVALID;
    var silk: [384]f32 = @splat(0);
    var produced: usize = 0;
    const rc = if_opus_silk_prior_frame_decode(data, len, fs_khz, total_pulses, pulse_count, seed, history, history_len, lpc_state, upsample_factor, &silk, need, &produced, out_voiced, out_pitch_lag, out_tell_bits);
    if (rc != abi.OK) return rc;
    if (produced != need) return abi.ERR_PARSE;
    if (out_count) |p| p.* = need;
    return if_opus_hybrid_mix(&silk, cc, need, silk_gain, celt_gain, o);
}

export fn if_opus_silk_stereo_prior_frame_decode(mid_data: ?[*]const u8, mid_len: usize, side_data: ?[*]const u8, side_len: usize, fs_khz: c_int, total_pulses: c_int, pulse_count: usize, seed_mid: ?*u32, seed_side: ?*u32, history: ?[*]const f32, history_len: usize, lpc_state_mid: ?[*]f32, lpc_state_side: ?[*]f32, upsample_factor: usize, mid_gain: f32, side_gain: f32, out_left: ?[*]f32, out_right: ?[*]f32, out_cap: usize, out_count: ?*usize, out_voiced: ?*bool, out_pitch_lag: ?*c_int, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const ol = out_left orelse return abi.ERR_INVALID;
    const orr = out_right orelse return abi.ERR_INVALID;
    if (pulse_count == 0 or pulse_count > 64 or upsample_factor < 1 or upsample_factor > 6) return abi.ERR_INVALID;
    const need = pulse_count * upsample_factor;
    if (need > 384 or out_cap < need) return abi.ERR_INVALID;
    var mid: [384]f32 = @splat(0);
    var side: [384]f32 = @splat(0);
    var produced_mid: usize = 0;
    var produced_side: usize = 0;
    var voiced_mid = false;
    var voiced_side = false;
    var lag_mid: c_int = 0;
    var lag_side: c_int = 0;
    var tell_mid: c_int = 0;
    var tell_side: c_int = 0;
    var rc = if_opus_silk_prior_frame_decode(mid_data, mid_len, fs_khz, total_pulses, pulse_count, seed_mid, history, history_len, lpc_state_mid, upsample_factor, &mid, need, &produced_mid, &voiced_mid, &lag_mid, &tell_mid);
    if (rc != abi.OK) return rc;
    rc = if_opus_silk_prior_frame_decode(side_data, side_len, fs_khz, total_pulses, pulse_count, seed_side, history, history_len, lpc_state_side, upsample_factor, &side, need, &produced_side, &voiced_side, &lag_side, &tell_side);
    if (rc != abi.OK) return rc;
    if (produced_mid != need or produced_side != need) return abi.ERR_PARSE;
    rc = if_opus_silk_stereo_mix(&mid, &side, need, mid_gain, side_gain, ol, orr);
    if (rc != abi.OK) return rc;
    if (out_count) |p| p.* = need;
    if (out_voiced) |p| p.* = voiced_mid;
    if (out_pitch_lag) |p| p.* = lag_mid;
    if (out_tell_bits) |p| p.* = tell_mid + tell_side;
    return abi.OK;
}
export fn if_opus_hybrid_stereo_prior_frame_decode(mid_data: ?[*]const u8, mid_len: usize, side_data: ?[*]const u8, side_len: usize, fs_khz: c_int, total_pulses: c_int, pulse_count: usize, seed_mid: ?*u32, seed_side: ?*u32, history: ?[*]const f32, history_len: usize, lpc_state_mid: ?[*]f32, lpc_state_side: ?[*]f32, upsample_factor: usize, mid_gain: f32, side_gain: f32, celt_left: ?[*]const f32, celt_right: ?[*]const f32, silk_gain: f32, celt_gain: f32, out_left: ?[*]f32, out_right: ?[*]f32, out_cap: usize, out_count: ?*usize, out_voiced: ?*bool, out_pitch_lag: ?*c_int, out_tell_bits: ?*c_int) callconv(.c) c_int {
    const cl = celt_left orelse return abi.ERR_INVALID;
    const cr = celt_right orelse return abi.ERR_INVALID;
    const ol = out_left orelse return abi.ERR_INVALID;
    const orr = out_right orelse return abi.ERR_INVALID;
    if (!(silk_gain >= 0) or !(celt_gain >= 0) or silk_gain > 4 or celt_gain > 4) return abi.ERR_INVALID;
    if (pulse_count == 0 or pulse_count > 64 or upsample_factor < 1 or upsample_factor > 6) return abi.ERR_INVALID;
    const need = pulse_count * upsample_factor;
    if (need > 384 or out_cap < need) return abi.ERR_INVALID;
    var tmp_left: [384]f32 = @splat(0);
    var tmp_right: [384]f32 = @splat(0);
    const rc = if_opus_silk_stereo_prior_frame_decode(mid_data, mid_len, side_data, side_len, fs_khz, total_pulses, pulse_count, seed_mid, seed_side, history, history_len, lpc_state_mid, lpc_state_side, upsample_factor, mid_gain, side_gain, &tmp_left, &tmp_right, need, out_count, out_voiced, out_pitch_lag, out_tell_bits);
    if (rc != abi.OK) return rc;
    for (0..need) |i| {
        var left: f32 = silk_gain * tmp_left[i] + celt_gain * cl[i];
        var right: f32 = silk_gain * tmp_right[i] + celt_gain * cr[i];
        if (left > 1) left = 1;
        if (left < -1) left = -1;
        if (right > 1) right = 1;
        if (right < -1) right = -1;
        ol[i] = left;
        orr[i] = right;
    }
    return abi.OK;
}
export fn if_opus_silk_prior_packet_decode(data: ?[*]const u8, len: usize, total_pulses: c_int, pulse_count: usize, seed: ?*u32, history: ?[*]const f32, history_len: usize, lpc_state: ?[*]f32, upsample_factor: usize, out_pcm: ?[*]f32, out_cap: usize, out_count: ?*usize, out_voiced: ?*bool, out_pitch_lag: ?*c_int, out_tell_bits: ?*c_int, out_mode: ?*c_int, out_fs_khz: ?*c_int) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    var plan: OpusFramePlan = undefined;
    var rc = if_opus_frame_plan(d, len, &plan);
    if (rc != abi.OK) return rc;
    if (plan.mode == 1) return abi.ERR_UNSUPPORTED;
    if (plan.silk_sample_rate != 8000 and plan.silk_sample_rate != 12000 and plan.silk_sample_rate != 16000) return abi.ERR_UNSUPPORTED;
    var pkt: OpusPacket = undefined;
    rc = if_opus_parse_packet(d, len, &pkt);
    if (rc != abi.OK) return rc;
    if (pkt.frame_count < 1 or pkt.frame_sizes[0] == 0 or pkt.header_length + pkt.frame_sizes[0] > len) return abi.ERR_PARSE;
    const fs_khz: c_int = @divTrunc(plan.silk_sample_rate, 1000);
    rc = if_opus_silk_prior_frame_decode(d + pkt.header_length, pkt.frame_sizes[0], fs_khz, total_pulses, pulse_count, seed, history, history_len, lpc_state, upsample_factor, out_pcm, out_cap, out_count, out_voiced, out_pitch_lag, out_tell_bits);
    if (rc != abi.OK) return rc;
    if (out_mode) |p| p.* = plan.mode;
    if (out_fs_khz) |p| p.* = fs_khz;
    return abi.OK;
}

fn oggPageAt(d: [*]const u8, len: usize, pos: usize, granule: *u64, body_off: *usize, body_len: *usize, next: *usize) bool {
    return oggPagePackets(d, len, pos, granule, body_off, body_len, next, null);
}
fn oggPagePackets(d: [*]const u8, len: usize, pos: usize, granule: *u64, body_off: *usize, body_len: *usize, next: *usize, packet_count: ?*usize) bool {
    if (pos + 27 > len) return false;
    if (!tagEq(d, pos, "OggS")) return false;
    var g: u64 = 0;
    var i: usize = 0;
    while (i < 8) : (i += 1) g |= @as(u64, d[pos + 6 + i]) << @intCast(i * 8);
    granule.* = g;
    const segments = d[pos + 26];
    if (pos + 27 + segments > len) return false;
    var total: usize = 0;
    i = 0;
    while (i < segments) : (i += 1) total += d[pos + 27 + i];
    if (packet_count) |pc| {
        pc.* = 0;
        i = 0;
        while (i < segments) : (i += 1) {
            if (d[pos + 27 + i] < 255) pc.* += 1;
        }
    }
    body_off.* = pos + 27 + segments;
    body_len.* = total;
    if (body_off.* + total > len) return false;
    next.* = body_off.* + total;
    return true;
}
fn opusOggScan(d: [*]const u8, len: usize, info: *OpusInfo) bool {
    var pos: usize = 0;
    var found = false;
    var packets: usize = 0;
    while (pos < len) {
        var granule: u64 = 0;
        var body_off: usize = 0;
        var body_len: usize = 0;
        var next: usize = 0;
        var page_packets: usize = 0;
        if (!oggPagePackets(d, len, pos, &granule, &body_off, &body_len, &next, &page_packets)) break;
        if (granule != 0xffffffffffffffff) info.last_granule = granule;
        if (body_len >= 19 and c.memcmp(d + body_off, "OpusHead", 8) == 0) {
            found = true;
            info.version = d[body_off + 8];
            info.channels = d[body_off + 9];
            info.pre_skip = @intCast(rd16le(d, body_off + 10));
            info.input_sample_rate = @intCast(rd32le(d, body_off + 12));
            info.output_gain_q8 = @as(i16, @bitCast(rd16le(d, body_off + 16)));
            info.mapping_family = d[body_off + 18];
            if (info.mapping_family != 0 and body_len >= 21) {
                info.stream_count = d[body_off + 19];
                info.coupled_count = d[body_off + 20];
            } else {
                info.stream_count = 1;
                info.coupled_count = if (info.channels == 2) 1 else 0;
            }
        } else if (found and body_len > 0 and !(body_len >= 8 and c.memcmp(d + body_off, "OpusTags", 8) == 0)) {
            packets += page_packets;
            info.total_bytes += body_len;
        }
        if (next <= pos) break;
        pos = next;
    }
    info.packet_count = packets;
    return found;
}
export fn if_opus_parse_ogg(data: ?[*]const u8, len: usize, info: ?*OpusInfo) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    _ = c.memset(@ptrCast(inf), 0, @sizeOf(OpusInfo));
    if (!opusOggScan(d, len, inf)) return abi.ERR_NOT_FOUND;
    return abi.OK;
}
const wa_libm_exp = @extern(*const fn (f64) callconv(.c) f64, .{ .name = "exp" });
fn waExp(x: f64) f64 { return wa_libm_exp(x); }
const wa_libm_log = @extern(*const fn (f64) callconv(.c) f64, .{ .name = "log" });
fn waLog(x: f64) f64 { return wa_libm_log(x); }
const wa_libm_tanh = @extern(*const fn (f64) callconv(.c) f64, .{ .name = "tanh" });
fn waTanh(x: f64) f64 { return wa_libm_tanh(x); }
const WaParamEvent = struct {
    kind: c_int = 0,
    time: f64 = 0,
    value: f64 = 0,
    start_value: f64 = 0,
    time_constant: f64 = 0,
    seq: u64 = 0,
};
const WaParam = struct {
    value: f64 = 0,
    events: ?[*]WaParamEvent = null,
    event_len: usize = 0,
    event_cap: usize = 0,
    curve: ?[*]f64 = null,
    curve_len: usize = 0,
    curve_start: f64 = 0,
    curve_duration: f64 = 0,
    events_sorted: bool = true,
    event_next_seq: u64 = 0,
};
const WaBuffer = struct {
    pcm: Pcm = .{ .samples = null, .frames = 0, .channels = 0, .sample_rate = 0 },
    account_mark: u64 = 0,
    version: u64 = 1,
    accounted_bytes: usize = 0,
    alive: bool = false,
};
var wa_buffer_quarantine: [256]?*WaBuffer = @splat(null);
var wa_buffer_quarantine_next: usize = 0;
var wa_global_buffer_bytes: usize = 0;
const wa_global_buffer_cap: usize = 536870912;
fn waGlobalBufferAdd(bytes: usize) bool {
    if (bytes > wa_global_buffer_cap) return false;
    if (wa_global_buffer_bytes > wa_global_buffer_cap - bytes) return false;
    wa_global_buffer_bytes += bytes;
    return true;
}
fn waGlobalBufferSub(bytes: usize) void {
    wa_global_buffer_bytes -= @min(wa_global_buffer_bytes, bytes);
}
const WaNode = struct {
    id: u32 = 0,
    kind: c_int = 0,
    alive: bool = false,
    channel_count: c_int = 2,
    channel_count_mode: c_int = 0,
    channel_interpretation: c_int = 0,
    params: [12]WaParam = @splat(.{}),
    buffer: ?*WaBuffer = null,
    started: bool = false,
    start_time: f64 = 0,
    stop_time: f64 = 1.0e30,
    source_offset: f64 = 0,
    source_duration: f64 = 0,
    ended: bool = false,
    loop: bool = false,
    loop_start: f64 = 0,
    loop_end: f64 = 0,
    phase: f64 = 0,
    buffer_pos: f64 = 0,
    osc_type: c_int = 0,
    periodic_real: ?[*]f64 = null,
    periodic_imag: ?[*]f64 = null,
    periodic_len: usize = 0,
    periodic_normalize: bool = true,
    periodic_peak: f64 = 0,
    convolver_energy: f64 = 0,
    convolver_energy_buffer: ?*WaBuffer = null,
    convolver_energy_frames: usize = 0,
    convolver_energy_channels: c_int = 0,
    convolver_energy_normalize: bool = false,
    convolver_energy_version: u64 = 0,
    convolver_normalize: bool = true,
    convolver_normalize_active: bool = true,
    conv_want_parts: usize = 0,
    conv_failed: bool = false,
    conv_fail_buffer: ?*WaBuffer = null,
    conv_fail_version: u64 = 0,
    conv_fail_frames: usize = 0,
    conv_fail_channels: c_int = 0,
    conv_fail_energy: f64 = 0,
    conv_fail_want: usize = 0,
    conv_checksum: u64 = 0,
    conv_checksum_valid: bool = false,
    conv_checksum_buffer: ?*WaBuffer = null,
    conv_checksum_version: u64 = 0,
    conv_h: ?[*]f64 = null,
    conv_fdl: ?[*]f64 = null,
    conv_in: ?[*]f32 = null,
    conv_tail: ?[*]f64 = null,
    conv_scratch: ?[*]f64 = null,
    conv_parts: usize = 0,
    conv_maps: usize = 2,
    conv_pos: usize = 0,
    conv_fdl_head: usize = 0,
    conv_last_frame: u64 = 0,
    conv_has_frame: bool = false,
    conv_buffer: ?*WaBuffer = null,
    conv_version: u64 = 0,
    conv_frames: usize = 0,
    conv_channels: c_int = 0,
    conv_energy: f64 = 0,
    conv_bytes: usize = 0,
    biquad_type: c_int = 0,
    biquad_x1: [2]f64 = .{ 0, 0 },
    biquad_x2: [2]f64 = .{ 0, 0 },
    biquad_y1: [2]f64 = .{ 0, 0 },
    biquad_y2: [2]f64 = .{ 0, 0 },
    delay_ring: ?[*]f32 = null,
    delay_cap: usize = 0,
    delay_write: usize = 0,
    max_delay: f64 = 1,
    fft_size: usize = 2048,
    min_decibels: f64 = -100,
    max_decibels: f64 = -30,
    smoothing: f64 = 0.8,
    history: ?[*]f32 = null,
    history_cap: usize = 0,
    history_write: usize = 0,
    history_len: usize = 0,
    smoothed_mag: ?[*]f64 = null,
    smoothed_cap: usize = 0,
    envelope: f64 = 0,
    reduction: f64 = 0,
    curve: ?[*]f32 = null,
    curve_len: usize = 0,
    oversample: c_int = 0,
    iir_feedforward: ?[*]f64 = null,
    iir_feedback: ?[*]f64 = null,
    iir_len: usize = 0,
    iir_x: [64][2]f64 = @splat(.{ 0, 0 }),
    iir_y: [64][2]f64 = @splat(.{ 0, 0 }),
    panner_model: c_int = 0,
    distance_model: c_int = 0,
    ref_distance: f64 = 1,
    max_distance: f64 = 10000,
    rolloff: f64 = 1,
    cone_inner: f64 = 360,
    cone_outer: f64 = 0,
    cone_outer_gain: f64 = 0,
    queue: ?[*]f32 = null,
    queue_len: usize = 0,
    queue_cap: usize = 0,
    queue_read: usize = 0,
    capture: ?[*]f32 = null,
    capture_len: usize = 0,
    capture_cap: usize = 0,
    script_buffer_size: usize = 4096,
    cached_frame: u64 = 0,
    cached: [2]f32 = .{ 0, 0 },
    computing: bool = false,
};
const WaEdge = struct {
    src: u32 = 0,
    dst: u32 = 0,
    src_output: c_int = 0,
    dst_input: c_int = 0,
};
const WaContext = struct {
    sample_rate: c_int = 48000,
    state: c_int = 0,
    offline: bool = false,
    current_frame: u64 = 0,
    nodes: ?[*]WaNode = null,
    node_len: usize = 0,
    node_cap: usize = 0,
    edges: ?[*]WaEdge = null,
    edge_len: usize = 0,
    edge_cap: usize = 0,
    next_id: u32 = 1,
    destination_id: u32 = 0,
    listener: [9]WaParam = @splat(.{}),
    account_gen: u64 = 0,
    edge_version: u64 = 1,
    adj_version: u64 = 0,
    adj_offsets: ?[*]usize = null,
    adj_edges: ?[*]u32 = null,
    adj_edge_len: usize = 0,
    out_offsets: ?[*]usize = null,
    out_edges: ?[*]u32 = null,
    edge_dead: usize = 0,
    node_free: ?[*]u32 = null,
    node_free_len: usize = 0,
    node_free_cap: usize = 0,
    edge_hash_tombstones: usize = 0,
    edge_hash: ?[*]u64 = null,
    edge_hash_cap: usize = 0,
    edge_hash_used: usize = 0,
    adj_node_len: usize = 0,
    bytes_cache: usize = 0,
    bytes_valid: bool = false,
    bytes_calls: usize = 0,
    alive: bool = false,
};
var wa_context_quarantine: [64]?*WaContext = @splat(null);
var wa_context_quarantine_next: usize = 0;
fn waEnsure(comptime T: type, items: *?[*]T, len: usize, cap: *usize) bool {
    if (len < cap.*) return true;
    if (len >= 1048576) return false;
    var nc: usize = if (cap.* == 0) 8 else cap.* * 2;
    while (nc <= len) nc *= 2;
    if (nc > 1048576) nc = 1048576;
    const raw = c.realloc(@ptrCast(items.*), nc * @sizeOf(T)) orelse return false;
    items.* = @ptrCast(@alignCast(raw));
    cap.* = nc;
    return true;
}
fn waBytesInvalidate(ctx: *WaContext) void {
    ctx.bytes_valid = false;
    ctx.bytes_calls = 0;
}
fn waContextBytes(ctx: *WaContext) usize {
    if (ctx.bytes_valid) {
        ctx.bytes_calls += 1;
        if (ctx.bytes_calls <= 1024) return ctx.bytes_cache;
        ctx.bytes_valid = false;
        ctx.bytes_calls = 0;
    }
    ctx.account_gen += 1;
    if (ctx.account_gen == 0) ctx.account_gen = 1;
    const gen = ctx.account_gen;
    var total: u64 = @as(u64, @intCast(ctx.edge_cap)) * @sizeOf(WaEdge) + @as(u64, @intCast(ctx.node_cap)) * @sizeOf(WaNode) + @as(u64, @intCast(ctx.edge_hash_cap)) * @sizeOf(u64);
    if (ctx.adj_offsets != null) total += @as(u64, @intCast(ctx.adj_node_len + 1)) * @sizeOf(usize) + @as(u64, @intCast(ctx.adj_edge_len)) * @sizeOf(u32);
    if (ctx.out_offsets != null) total += @as(u64, @intCast(ctx.adj_node_len + 1)) * @sizeOf(usize) + @as(u64, @intCast(ctx.adj_edge_len)) * @sizeOf(u32);
    total += @as(u64, @intCast(ctx.node_free_cap)) * @sizeOf(u32) + @sizeOf(WaContext);
    for (0..9) |i| {
        total += @as(u64, @intCast(ctx.listener[i].event_cap)) * @sizeOf(WaParamEvent);
        total += @as(u64, @intCast(ctx.listener[i].curve_len)) * @sizeOf(f64);
    }
    if (ctx.nodes) |nodes| {
        for (0..ctx.node_len) |i| {
            const node = &nodes[i];
            if (!node.alive) continue;
            for (0..12) |pi| {
                total += @as(u64, @intCast(node.params[pi].event_cap)) * @sizeOf(WaParamEvent);
                total += @as(u64, @intCast(node.params[pi].curve_len)) * @sizeOf(f64);
            }
            total += @as(u64, @intCast(node.periodic_len)) * @sizeOf(f64) * 2;
            total += @as(u64, @intCast(node.delay_cap)) * @sizeOf(f32) * 2;
            total += @as(u64, @intCast(node.history_cap)) * @sizeOf(f32) * 2;
            total += @as(u64, @intCast(node.conv_bytes));
            total += @as(u64, @intCast(node.smoothed_cap)) * @sizeOf(f64);
            total += @as(u64, @intCast(node.curve_len)) * @sizeOf(f32);
            total += @as(u64, @intCast(node.iir_len)) * @sizeOf(f64) * 2;
            total += @as(u64, @intCast(node.queue_cap)) * @sizeOf(f32);
            total += @as(u64, @intCast(node.capture_cap)) * @sizeOf(f32);
            if (node.buffer) |buf| {
                if (buf.alive and buf.account_mark != gen) {
                    buf.account_mark = gen;
                    if (buf.pcm.channels > 0) total += @as(u64, @intCast(buf.pcm.frames)) * @as(u64, @intCast(buf.pcm.channels)) * @sizeOf(f32);
                }
            }
            if (total > 536870912) { ctx.bytes_valid = false; ctx.bytes_calls = 0; return 536870913; }
        }
    }
    ctx.bytes_cache = @intCast(@min(total, 1073741824));
    ctx.bytes_valid = true;
    ctx.bytes_calls = 0;
    return ctx.bytes_cache;
}
fn waBudgetAllows(ctx: *WaContext, add: usize, replacing: usize) bool {
    if (add > 536870912) return false;
    const cur = waContextBytes(ctx);
    const base = if (cur > replacing) cur - replacing else 0;
    if (base > 536870912 - add) return false;
    ctx.bytes_valid = false;
    ctx.bytes_calls = 0;
    return true;
}
fn waFinite(v: f64) bool {
    return v == v and v < 1.0e30 and v > -1.0e30;
}
fn waClamp(v: f64, lo: f64, hi: f64) f64 {
    if (v != v) return lo;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}
fn waParamFree(param: *WaParam) void {
    c.free(@ptrCast(param.events));
    c.free(@ptrCast(param.curve));
    param.events = null;
    param.curve = null;
    param.event_len = 0;
    param.event_cap = 0;
    param.curve_len = 0;
    param.curve_start = 0;
    param.curve_duration = 0;
    param.events_sorted = true;
    param.event_next_seq = 0;
}
fn waParamEventLess(a: WaParamEvent, b: WaParamEvent) bool {
    if (a.time != b.time) return a.time < b.time;
    return a.seq < b.seq;
}
fn waParamSortEvents(param: *WaParam) void {
    if (param.events_sorted) return;
    param.events_sorted = true;
    const events = param.events orelse return;
    const n = param.event_len;
    if (n < 2) return;
    var start_idx = n / 2;
    while (start_idx > 0) {
        start_idx -= 1;
        var root = start_idx;
        while (true) {
            var child = root * 2 + 1;
            if (child >= n) break;
            if (child + 1 < n and waParamEventLess(events[child], events[child + 1])) child += 1;
            if (!waParamEventLess(events[root], events[child])) break;
            const tmp = events[root];
            events[root] = events[child];
            events[child] = tmp;
            root = child;
        }
    }
    var end_idx = n;
    while (end_idx > 1) {
        end_idx -= 1;
        const top = events[0];
        events[0] = events[end_idx];
        events[end_idx] = top;
        var root: usize = 0;
        while (true) {
            var child = root * 2 + 1;
            if (child >= end_idx) break;
            if (child + 1 < end_idx and waParamEventLess(events[child], events[child + 1])) child += 1;
            if (!waParamEventLess(events[root], events[child])) break;
            const tmp = events[root];
            events[root] = events[child];
            events[child] = tmp;
            root = child;
        }
    }
}
fn waParamEval(param: *WaParam, time: f64) f64 {
    waParamSortEvents(param);
    if (!(time == time) or time > 1.0e30 or time < -1.0e30) return param.value;
    if (param.curve != null and param.curve_len > 0 and param.curve_duration > 0 and time >= param.curve_start and time <= param.curve_start + param.curve_duration) {
        const curve = param.curve.?;
        if (param.curve_len == 1) return curve[0];
        const pos = (time - param.curve_start) / param.curve_duration * @as(f64, @floatFromInt(param.curve_len - 1));
        const idx: usize = @intFromFloat(waClamp(pos, 0, @floatFromInt(param.curve_len - 1)));
        if (idx + 1 >= param.curve_len) return curve[param.curve_len - 1];
        const frac = pos - @as(f64, @floatFromInt(idx));
        return curve[idx] + (curve[idx + 1] - curve[idx]) * frac;
    }
    const events = param.events orelse return param.value;
    var lo: usize = 0;
    var hi: usize = param.event_len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (events[mid].time <= time) lo = mid + 1 else hi = mid;
    }
    var value = param.value;
    var prev_time: f64 = 0;
    var prev_value = param.value;
    if (lo > 0) {
        const prev = events[lo - 1];
        if (prev.kind == 4) {
            const tc = if (prev.time_constant > 0) prev.time_constant else 0.000001;
            value = prev.value + (prev.start_value - prev.value) * waExp(-(time - prev.time) / tc);
            prev_time = time;
            prev_value = value;
        } else {
            value = prev.value;
            prev_time = prev.time;
            prev_value = value;
        }
    }
    if (lo < param.event_len) {
        const event = events[lo];
        if (event.kind == 2 or event.kind == 3) {
            if (event.time > prev_time) {
                const frac = waClamp((time - prev_time) / (event.time - prev_time), 0, 1);
                if (event.kind == 2) return prev_value + (event.value - prev_value) * frac;
                if (prev_value != 0 and event.value != 0 and ((prev_value > 0) == (event.value > 0))) {
                    return prev_value * pow(event.value / prev_value, frac);
                }
                return prev_value + (event.value - prev_value) * frac;
            }
            return event.value;
        }
    }
    return value;
}
fn waParamEvalUnsorted(param: *WaParam, time: f64) f64 {
    if (!(time == time) or time > 1.0e30 or time < -1.0e30) return param.value;
    if (param.curve != null and param.curve_len > 0 and param.curve_duration > 0 and time >= param.curve_start and time <= param.curve_start + param.curve_duration) {
        const curve = param.curve.?;
        if (param.curve_len == 1) return curve[0];
        const pos = (time - param.curve_start) / param.curve_duration * @as(f64, @floatFromInt(param.curve_len - 1));
        const idx: usize = @intFromFloat(waClamp(pos, 0, @floatFromInt(param.curve_len - 1)));
        if (idx + 1 >= param.curve_len) return curve[param.curve_len - 1];
        const frac = pos - @as(f64, @floatFromInt(idx));
        return curve[idx] + (curve[idx + 1] - curve[idx]) * frac;
    }
    const events = param.events orelse return param.value;
    var prev: ?WaParamEvent = null;
    var next: ?WaParamEvent = null;
    for (0..param.event_len) |i| {
        const e = events[i];
        if (e.time <= time) {
            if (prev == null or e.time > prev.?.time or (e.time == prev.?.time and e.seq > prev.?.seq)) prev = e;
        } else {
            if (next == null or e.time < next.?.time or (e.time == next.?.time and e.seq < next.?.seq)) next = e;
        }
    }
    var value = param.value;
    var prev_time: f64 = 0;
    var prev_value = param.value;
    if (prev) |p| {
        if (p.kind == 4) {
            const tc = if (p.time_constant > 0) p.time_constant else 0.000001;
            value = p.value + (p.start_value - p.value) * waExp(-(time - p.time) / tc);
            prev_time = time;
            prev_value = value;
        } else {
            value = p.value;
            prev_time = p.time;
            prev_value = value;
        }
    }
    if (next) |event| {
        if (event.kind == 2 or event.kind == 3) {
            if (event.time > prev_time) {
                const frac = waClamp((time - prev_time) / (event.time - prev_time), 0, 1);
                if (event.kind == 2) return prev_value + (event.value - prev_value) * frac;
                if (prev_value != 0 and event.value != 0 and ((prev_value > 0) == (event.value > 0))) {
                    return prev_value * pow(event.value / prev_value, frac);
                }
                return prev_value + (event.value - prev_value) * frac;
            }
            return event.value;
        }
    }
    return value;
}
fn waParamAddEvent(param: *WaParam, event_in: WaParamEvent) bool {
    if (param.event_len >= 65536) return false;
    if (!waEnsure(WaParamEvent, &param.events, param.event_len, &param.event_cap)) return false;
    const events = param.events orelse return false;
    var event = event_in;
    event.seq = param.event_next_seq;
    param.event_next_seq += 1;
    if (param.events_sorted and (param.event_len == 0 or events[param.event_len - 1].time <= event.time)) {
        events[param.event_len] = event;
        param.event_len += 1;
        return true;
    }
    events[param.event_len] = event;
    param.event_len += 1;
    param.events_sorted = false;
    return true;
}
fn waNodeById(ctx: *WaContext, id: u32) ?*WaNode {
    const nodes = ctx.nodes orelse return null;
    if (id >= 1 and id <= ctx.node_len) {
        const node = &nodes[id - 1];
        if (node.id == id) return if (node.alive) node else null;
    }
    for (0..ctx.node_len) |i| {
        if (nodes[i].alive and nodes[i].id == id) return &nodes[i];
    }
    return null;
}
const wa_edge_key_mask: u64 = (@as(u64, 1) << 47) - 1;
fn waEdgeKey(src: u32, dst: u32, src_output: c_int, dst_input: c_int) u64 {
    return (@as(u64, 1) << 46) | @as(u64, src & 0x1FFF) | (@as(u64, dst & 0x1FFF) << 13) | (@as(u64, @intCast(src_output & 0x1F)) << 26) | (@as(u64, @intCast(dst_input & 0x1F)) << 31);
}
fn waEdgeKeyWithIndex(key: u64, index: usize) u64 {
    return key | (@as(u64, @intCast(index & 0xFFFF)) << 47);
}
fn waEdgeHashSlot(ctx: *WaContext, key: u64) usize {
    var x = key *% 0x9E3779B97F4A7C15;
    x ^= x >> 29;
    return @as(usize, @intCast(x & @as(u64, @intCast(ctx.edge_hash_cap - 1))));
}
fn waEdgeHashFind(ctx: *WaContext, key: u64) ?usize {
    const table = ctx.edge_hash orelse return null;
    var i = waEdgeHashSlot(ctx, key);
    for (0..ctx.edge_hash_cap) |_| {
        if (table[i] == 0) return null;
        if (table[i] != 0xFFFFFFFFFFFFFFFF and (table[i] & wa_edge_key_mask) == key) {
            return @intCast(table[i] >> 47);
        }
        i = (i + 1) & (ctx.edge_hash_cap - 1);
    }
    return null;
}
fn waEdgeHashContains(ctx: *WaContext, key: u64) bool {
    return waEdgeHashFind(ctx, key) != null;
}
fn waEdgeHashDelete(ctx: *WaContext, key: u64) void {
    const table = ctx.edge_hash orelse return;
    var i = waEdgeHashSlot(ctx, key);
    for (0..ctx.edge_hash_cap) |_| {
        if (table[i] == 0) return;
        if (table[i] != 0xFFFFFFFFFFFFFFFF and (table[i] & wa_edge_key_mask) == key) {
            table[i] = 0xFFFFFFFFFFFFFFFF;
            ctx.edge_hash_tombstones += 1;
            return;
        }
        i = (i + 1) & (ctx.edge_hash_cap - 1);
    }
}
fn waEdgeHashInsertRaw(ctx: *WaContext, key_with_index: u64) void {
    const key = key_with_index & wa_edge_key_mask;
    const table = ctx.edge_hash orelse return;
    var i = waEdgeHashSlot(ctx, key);
    var tombstone: ?usize = null;
    for (0..ctx.edge_hash_cap) |_| {
        if (table[i] != 0 and table[i] != 0xFFFFFFFFFFFFFFFF and (table[i] & wa_edge_key_mask) == key) {
            table[i] = key_with_index;
            return;
        }
        if (table[i] == 0xFFFFFFFFFFFFFFFF and tombstone == null) tombstone = i;
        if (table[i] == 0) {
            const at = tombstone orelse i;
            if (tombstone == null) ctx.edge_hash_used += 1 else ctx.edge_hash_tombstones -= @min(ctx.edge_hash_tombstones, 1);
            table[at] = key_with_index;
            return;
        }
        i = (i + 1) & (ctx.edge_hash_cap - 1);
    }
    if (tombstone) |at| {
        table[at] = key_with_index;
        ctx.edge_hash_tombstones -= @min(ctx.edge_hash_tombstones, 1);
    }
}
fn waEdgeHashEnsure(ctx: *WaContext) bool {
    if (ctx.edge_hash_cap > 0 and (ctx.edge_hash_used + 1) * 2 <= ctx.edge_hash_cap) return true;
    if (ctx.edge_hash_cap > 0 and ctx.edge_hash_tombstones * 2 >= ctx.edge_hash_used and (ctx.edge_len + 1) * 2 <= ctx.edge_hash_cap) {
        waEdgeHashRebuild(ctx);
        return true;
    }
    var new_cap: usize = if (ctx.edge_hash_cap == 0) 64 else ctx.edge_hash_cap * 2;
    while ((ctx.edge_len + 1) * 2 > new_cap) new_cap *= 2;
    if (new_cap > 262144) return false;
    const raw = c.calloc(new_cap, @sizeOf(u64)) orelse return false;
    const old_table = ctx.edge_hash;
    const old_cap = ctx.edge_hash_cap;
    ctx.edge_hash = @ptrCast(@alignCast(raw));
    ctx.edge_hash_cap = new_cap;
    ctx.edge_hash_used = 0;
    ctx.edge_hash_tombstones = 0;
    if (ctx.edges) |edges| {
        for (0..ctx.edge_len) |i| {
            if (edges[i].src == 0 or edges[i].dst == 0) continue;
            waEdgeHashInsertRaw(ctx, waEdgeKeyWithIndex(waEdgeKey(edges[i].src, edges[i].dst, edges[i].src_output, edges[i].dst_input), i));
        }
    }
    _ = old_cap;
    c.free(@ptrCast(old_table));
    waBytesInvalidate(ctx);
    return true;
}
fn waEdgeHashRebuild(ctx: *WaContext) void {
    const table = ctx.edge_hash orelse return;
    _ = c.memset(@ptrCast(table), 0, ctx.edge_hash_cap * @sizeOf(u64));
    ctx.edge_hash_used = 0;
    ctx.edge_hash_tombstones = 0;
    if (ctx.edges) |edges| {
        for (0..ctx.edge_len) |i| {
            if (edges[i].src == 0 or edges[i].dst == 0) continue;
            waEdgeHashInsertRaw(ctx, waEdgeKeyWithIndex(waEdgeKey(edges[i].src, edges[i].dst, edges[i].src_output, edges[i].dst_input), i));
        }
    }
    waBytesInvalidate(ctx);
}
fn waBuildAdjacency(ctx: *WaContext) void {
    if (ctx.adj_version == ctx.edge_version and ctx.adj_node_len == ctx.node_len and ctx.adj_offsets != null and ctx.out_offsets != null) return;
    const offsets_raw = c.calloc(ctx.node_len + 1, @sizeOf(usize)) orelse return;
    const offsets: [*]usize = @ptrCast(@alignCast(offsets_raw));
    const out_offsets_raw = c.calloc(ctx.node_len + 1, @sizeOf(usize)) orelse {
        c.free(offsets_raw);
        return;
    };
    const out_offsets: [*]usize = @ptrCast(@alignCast(out_offsets_raw));
    const edges_raw = c.malloc(@max(ctx.edge_len, 1) * @sizeOf(u32)) orelse {
        c.free(offsets_raw);
        c.free(out_offsets_raw);
        return;
    };
    const adj: [*]u32 = @ptrCast(@alignCast(edges_raw));
    const out_edges_raw = c.malloc(@max(ctx.edge_len, 1) * @sizeOf(u32)) orelse {
        c.free(offsets_raw);
        c.free(out_offsets_raw);
        c.free(edges_raw);
        return;
    };
    const out_adj: [*]u32 = @ptrCast(@alignCast(out_edges_raw));
    if (ctx.edges) |edges| {
        for (0..ctx.edge_len) |i| {
            if (edges[i].src == 0 or edges[i].dst == 0) continue;
            if (edges[i].dst <= ctx.node_len) offsets[edges[i].dst] += 1;
            if (edges[i].src <= ctx.node_len) out_offsets[edges[i].src] += 1;
        }
    }
    for (0..ctx.node_len) |i| {
        offsets[i + 1] += offsets[i];
        out_offsets[i + 1] += out_offsets[i];
    }
    var cursor_raw = c.malloc((ctx.node_len + 1) * @sizeOf(usize)) orelse {
        c.free(offsets_raw);
        c.free(out_offsets_raw);
        c.free(edges_raw);
        c.free(out_edges_raw);
        return;
    };
    const cursor: [*]usize = @ptrCast(@alignCast(cursor_raw));
    var out_cursor_raw = c.malloc((ctx.node_len + 1) * @sizeOf(usize)) orelse {
        c.free(offsets_raw);
        c.free(out_offsets_raw);
        c.free(edges_raw);
        c.free(out_edges_raw);
        c.free(cursor_raw);
        return;
    };
    const out_cursor: [*]usize = @ptrCast(@alignCast(out_cursor_raw));
    for (0..ctx.node_len + 1) |i| {
        cursor[i] = offsets[i];
        out_cursor[i] = out_offsets[i];
    }
    if (ctx.edges) |edges| {
        for (0..ctx.edge_len) |i| {
            if (edges[i].src == 0 or edges[i].dst == 0) continue;
            if (edges[i].dst <= ctx.node_len) {
                adj[cursor[edges[i].dst - 1]] = @intCast(i);
                cursor[edges[i].dst - 1] += 1;
            }
            if (edges[i].src <= ctx.node_len) {
                out_adj[out_cursor[edges[i].src - 1]] = @intCast(i);
                out_cursor[edges[i].src - 1] += 1;
            }
        }
    }
    c.free(cursor_raw);
    cursor_raw = undefined;
    c.free(out_cursor_raw);
    out_cursor_raw = undefined;
    c.free(@ptrCast(ctx.adj_offsets));
    c.free(@ptrCast(ctx.adj_edges));
    c.free(@ptrCast(ctx.out_offsets));
    c.free(@ptrCast(ctx.out_edges));
    ctx.adj_offsets = offsets;
    ctx.adj_edges = adj;
    ctx.out_offsets = out_offsets;
    ctx.out_edges = out_adj;
    ctx.adj_edge_len = ctx.edge_len;
    ctx.adj_node_len = ctx.node_len;
    ctx.adj_version = ctx.edge_version;
}
fn waCompactEdges(ctx: *WaContext) void {
    if (ctx.edge_dead == 0) return;
    const edges = ctx.edges orelse {
        ctx.edge_dead = 0;
        return;
    };
    var write: usize = 0;
    for (0..ctx.edge_len) |i| {
        if (edges[i].src == 0 or edges[i].dst == 0) continue;
        edges[write] = edges[i];
        write += 1;
    }
    ctx.edge_len = write;
    ctx.edge_dead = 0;
    ctx.edge_version += 1;
    waEdgeHashRebuild(ctx);
    waBytesInvalidate(ctx);
}
fn waContextTime(ctx: *const WaContext) f64 {
    return @as(f64, @floatFromInt(ctx.current_frame)) / @as(f64, @floatFromInt(ctx.sample_rate));
}
fn waParamPtr(ctx: *WaContext, node_id: u32, slot: c_int) ?*WaParam {
    if (slot < 0 or slot >= 12) return null;
    if (node_id == 0) {
        if (slot >= 9) return null;
        return &ctx.listener[@intCast(slot)];
    }
    const node = waNodeById(ctx, node_id) orelse return null;
    return &node.params[@intCast(slot)];
}
fn waParamValue(ctx: *WaContext, node: *WaNode, slot: usize) f64 {
    return waParamEval(&node.params[slot], waContextTime(ctx));
}
fn waFreeNodeResources(node: *WaNode) void {
    for (0..12) |i| waParamFree(&node.params[i]);
    c.free(@ptrCast(node.periodic_real));
    c.free(@ptrCast(node.periodic_imag));
    c.free(@ptrCast(node.delay_ring));
    c.free(@ptrCast(node.history));
    c.free(@ptrCast(node.smoothed_mag));
    c.free(@ptrCast(node.curve));
    c.free(@ptrCast(node.iir_feedforward));
    c.free(@ptrCast(node.iir_feedback));
    c.free(@ptrCast(node.queue));
    c.free(@ptrCast(node.capture));
    waConvFree(node);
    node.periodic_real = null;
    node.periodic_imag = null;
    node.periodic_len = 0;
    node.periodic_peak = 0;
    node.delay_ring = null;
    node.delay_cap = 0;
    node.delay_write = 0;
    node.history = null;
    node.history_cap = 0;
    node.history_write = 0;
    node.history_len = 0;
    node.smoothed_mag = null;
    node.smoothed_cap = 0;
    node.curve = null;
    node.curve_len = 0;
    node.iir_feedforward = null;
    node.iir_feedback = null;
    node.iir_len = 0;
    node.queue = null;
    node.queue_len = 0;
    node.queue_cap = 0;
    node.queue_read = 0;
    node.capture = null;
    node.capture_len = 0;
    node.capture_cap = 0;
    node.buffer = null;
    node.convolver_energy_buffer = null;
    node.conv_fail_buffer = null;
    node.conv_checksum_buffer = null;
    node.conv_checksum_valid = false;
    node.cached_frame = 0;
    node.computing = false;
}
export fn if_wa_buffer_create(channels: c_int, frames: usize, sample_rate: c_int) callconv(.c) ?*WaBuffer {
    if (channels <= 0 or channels > 32 or sample_rate < 8000 or sample_rate > 384000) return null;
    const buffer = abi.create(WaBuffer) orelse return null;
    buffer.* = .{};
    if (!pcmInit(&buffer.pcm, frames, channels, sample_rate)) {
        abi.destroy(buffer);
        return null;
    }
    const bytes = buffer.pcm.frames * @as(usize, @intCast(channels)) * @sizeOf(f32);
    if (!waGlobalBufferAdd(bytes)) {
        if_pcm_free(&buffer.pcm);
        abi.destroy(buffer);
        return null;
    }
    buffer.accounted_bytes = bytes;
    buffer.alive = true;
    return buffer;
}
export fn if_wa_buffer_destroy(buffer: ?*WaBuffer) callconv(.c) void {
    const b = buffer orelse return;
    if (!b.alive) return;
    b.alive = false;
    waGlobalBufferSub(b.accounted_bytes);
    b.accounted_bytes = 0;
    if_pcm_free(&b.pcm);
    b.pcm.channels = 0;
    b.pcm.sample_rate = 0;
    if (wa_buffer_quarantine[wa_buffer_quarantine_next]) |old| abi.destroy(old);
    wa_buffer_quarantine[wa_buffer_quarantine_next] = b;
    wa_buffer_quarantine_next = (wa_buffer_quarantine_next + 1) % wa_buffer_quarantine.len;
}
export fn if_wa_buffer_info(buffer: ?*const WaBuffer, channels: ?*c_int, frames: ?*usize, sample_rate: ?*c_int, duration: ?*f64) callconv(.c) c_int {
    const b = buffer orelse return abi.ERR_INVALID;
    if (!b.alive) return abi.ERR_INVALID;
    if (channels) |out| out.* = b.pcm.channels;
    if (frames) |out| out.* = b.pcm.frames;
    if (sample_rate) |out| out.* = b.pcm.sample_rate;
    if (duration) |out| out.* = if (b.pcm.sample_rate > 0) @as(f64, @floatFromInt(b.pcm.frames)) / @as(f64, @floatFromInt(b.pcm.sample_rate)) else 0;
    return abi.OK;
}
export fn if_wa_buffer_read_channel(buffer: ?*const WaBuffer, channel: c_int, out: ?[*]f32, frames: usize, offset: usize) callconv(.c) c_int {
    const b = buffer orelse return abi.ERR_INVALID;
    if (!b.alive) return abi.ERR_INVALID;
    const dst = out orelse return abi.ERR_INVALID;
    if (channel < 0 or channel >= b.pcm.channels) return abi.ERR_INVALID;
    const src = b.pcm.samples orelse return abi.ERR_INVALID;
    if (frames > 67108864) return abi.ERR_INVALID;
    for (0..frames) |i| {
        if (offset > b.pcm.frames or i >= b.pcm.frames - offset) {
            dst[i] = 0;
        } else {
            const frame = offset + i;
            dst[i] = src[frame * @as(usize, @intCast(b.pcm.channels)) + @as(usize, @intCast(channel))];
        }
    }
    return abi.OK;
}
export fn if_wa_buffer_write_channel(buffer: ?*WaBuffer, channel: c_int, data: ?[*]const f32, frames: usize, offset: usize) callconv(.c) c_int {
    const b = buffer orelse return abi.ERR_INVALID;
    if (!b.alive) return abi.ERR_INVALID;
    const src = data orelse return abi.ERR_INVALID;
    if (channel < 0 or channel >= b.pcm.channels) return abi.ERR_INVALID;
    const dst = b.pcm.samples orelse return abi.ERR_INVALID;
    if (offset >= b.pcm.frames) return abi.OK;
    for (0..@min(frames, b.pcm.frames - offset)) |i| {
        const frame = offset + i;
        dst[frame * @as(usize, @intCast(b.pcm.channels)) + @as(usize, @intCast(channel))] = src[i];
    }
    b.version +%= 1;
    if (b.version == 0) b.version = 1;
    return abi.OK;
}
export fn if_wa_context_create(sample_rate: c_int, offline: bool) callconv(.c) ?*WaContext {
    const rate = if (sample_rate <= 0) 48000 else sample_rate;
    if (rate < 8000 or rate > 384000) return null;
    const ctx = abi.create(WaContext) orelse return null;
    ctx.* = .{ .sample_rate = rate, .offline = offline, .state = if (offline) 0 else 1, .alive = true };
    ctx.listener[6].value = -1;
    ctx.listener[8].value = 1;
    const destination = if_wa_create_node(ctx, 0, 0, 0);
    if (destination == 0) {
        if_wa_context_destroy(ctx);
        return null;
    }
    ctx.destination_id = destination;
    if (!offline) waHostRegister(ctx);
    return ctx;
}
export fn if_wa_context_destroy(ctx_in: ?*WaContext) callconv(.c) void {
    const ctx = ctx_in orelse return;
    if (!ctx.alive) return;
    waHostUnregister(ctx);
    ctx.alive = false;
    ctx.state = 2;
    if (ctx.nodes) |nodes| {
        for (0..ctx.node_len) |i| waFreeNodeResources(&nodes[i]);
        c.free(@ptrCast(nodes));
    }
    c.free(@ptrCast(ctx.edges));
    c.free(@ptrCast(ctx.edge_hash));
    c.free(@ptrCast(ctx.adj_offsets));
    c.free(@ptrCast(ctx.adj_edges));
    c.free(@ptrCast(ctx.out_offsets));
    c.free(@ptrCast(ctx.out_edges));
    c.free(@ptrCast(ctx.node_free));
    for (0..9) |i| waParamFree(&ctx.listener[i]);
    ctx.nodes = null;
    ctx.node_len = 0;
    ctx.node_cap = 0;
    ctx.edges = null;
    ctx.edge_len = 0;
    ctx.edge_cap = 0;
    ctx.edge_hash = null;
    ctx.edge_hash_cap = 0;
    ctx.edge_hash_used = 0;
    ctx.adj_offsets = null;
    ctx.adj_edges = null;
    ctx.out_offsets = null;
    ctx.out_edges = null;
    ctx.edge_dead = 0;
    ctx.adj_edge_len = 0;
    ctx.adj_node_len = 0;
    ctx.node_free = null;
    ctx.node_free_len = 0;
    ctx.node_free_cap = 0;
    ctx.destination_id = 0;
    ctx.bytes_valid = false;
    if (wa_context_quarantine[wa_context_quarantine_next]) |old| abi.destroy(old);
    wa_context_quarantine[wa_context_quarantine_next] = ctx;
    wa_context_quarantine_next = (wa_context_quarantine_next + 1) % wa_context_quarantine.len;
}
export fn if_wa_context_sample_rate(ctx: ?*const WaContext) callconv(.c) c_int {
    const cctx = ctx orelse return 0;
    if (!cctx.alive) return 0;
    return cctx.sample_rate;
}
export fn if_wa_context_state(ctx: ?*const WaContext) callconv(.c) c_int {
    const cctx = ctx orelse return 2;
    if (!cctx.alive) return 2;
    return cctx.state;
}
export fn if_wa_context_current_time(ctx: ?*const WaContext) callconv(.c) f64 {
    const cctx = ctx orelse return 0;
    if (!cctx.alive) return 0;
    return waContextTime(cctx);
}
export fn if_wa_context_destination(ctx: ?*const WaContext) callconv(.c) u32 {
    const cctx = ctx orelse return 0;
    if (!cctx.alive) return 0;
    return cctx.destination_id;
}
export fn if_wa_context_resume(ctx: ?*WaContext) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    if (cctx.state == 2) return abi.ERR_INVALID;
    cctx.state = 1;
    return abi.OK;
}
export fn if_wa_context_suspend(ctx: ?*WaContext) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    if (cctx.state == 2) return abi.ERR_INVALID;
    cctx.state = 0;
    return abi.OK;
}
export fn if_wa_context_close(ctx: ?*WaContext) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    cctx.state = 2;
    return abi.OK;
}
export fn if_wa_decode_audio_data(ctx: ?*WaContext, data: ?[*]const u8, len: usize, out_buffer: ?*?*WaBuffer, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const out = out_buffer orelse return abi.ERR_INVALID;
    out.* = null;
    var pcm: Pcm = .{ .samples = null, .frames = 0, .channels = 0, .sample_rate = 0 };
    var format: c_int = 0;
    const rc = if_audio_decode_any(data, len, &pcm, &format, err, errcap);
    if (rc != abi.OK) return rc;
    if (pcm.sample_rate != cctx.sample_rate) {
        var resampled: Pcm = .{ .samples = null, .frames = 0, .channels = 0, .sample_rate = 0 };
        const rrc = if_audio_resample(&pcm, cctx.sample_rate, 1, &resampled);
        if_pcm_free(&pcm);
        if (rrc != abi.OK) return rrc;
        pcm = resampled;
    }
    const decoded_bytes = if (pcm.channels > 0) pcm.frames * @as(usize, @intCast(pcm.channels)) * @sizeOf(f32) else 0;
    if (!waGlobalBufferAdd(decoded_bytes)) {
        if_pcm_free(&pcm);
        return abi.ERR_OOM;
    }
    const buffer = abi.create(WaBuffer) orelse {
        waGlobalBufferSub(decoded_bytes);
        if_pcm_free(&pcm);
        return abi.ERR_OOM;
    };
    buffer.* = .{ .pcm = pcm, .accounted_bytes = decoded_bytes, .alive = true };
    out.* = buffer;
    return abi.OK;
}
export fn if_wa_create_node(ctx: ?*WaContext, kind: c_int, option_a: f64, option_b: f64) callconv(.c) u32 {
    const cctx = ctx orelse return 0;
    if (!cctx.alive) return 0;
    if (kind < 0 or kind > 18) return 0;
    if ((kind == 9 or kind == 10) and (!waFinite(option_a) or option_a < 1 or option_a > 32 or option_a != floor(option_a))) return 0;
    if ((kind == 9 or kind == 10) and option_a > 2) return 0;
    if (kind == 17 and waFinite(option_b) and option_b > 2) return 0;
    if (cctx.node_len >= 4096 and cctx.node_free_len == 0) return 0;
    {
        var new_bytes: usize = @sizeOf(WaNode);
        if (kind == 6) {
            if (cctx.sample_rate <= 0 or cctx.sample_rate > 768000) return 0;
            const max_delay = if (option_a > 0) waClamp(option_a, 0.001, 180) else 1;
            const cap = @as(usize, @intFromFloat(max_delay * @as(f64, @floatFromInt(cctx.sample_rate)))) + 1;
            new_bytes += cap * 2 * @sizeOf(f32);
        } else if (kind == 4) {
            new_bytes += 32768 * 2 * @sizeOf(f32) + 16384 * @sizeOf(f64);
        } else if (kind == 8) {
            new_bytes += 262144 * 2 * @sizeOf(f32);
        }
        if (!waBudgetAllows(cctx, new_bytes, 0)) return 0;
    }
    var slot_index: usize = cctx.node_len;
    var reused_slot = false;
    if (cctx.node_free_len > 0) {
        cctx.node_free_len -= 1;
        slot_index = cctx.node_free.?[cctx.node_free_len];
        reused_slot = true;
    } else {
        if (!waEnsure(WaNode, &cctx.nodes, cctx.node_len, &cctx.node_cap)) return 0;
    }
    const nodes = cctx.nodes orelse return 0;
    const node = &nodes[slot_index];
    node.* = .{};
    node.id = @intCast(slot_index + 1);
    if (cctx.next_id <= node.id) cctx.next_id = node.id + 1;
    node.kind = kind;
    node.alive = true;
    node.channel_count = if (kind == 9 and option_a >= 1 and option_a <= 32) @intFromFloat(option_a) else 2;
    if (kind == 10 and option_a >= 1 and option_a <= 32) node.channel_count = @intFromFloat(option_a);
    node.params[0].value = switch (kind) {
        1 => 1,
        2 => 440,
        3 => 1,
        5 => 350,
        7 => -24,
        14 => 1,
        else => 0,
    };
    node.params[1].value = if (kind == 7) 30 else 0;
    node.params[2].value = switch (kind) {
        5 => 1,
        7 => 12,
        else => 0,
    };
    node.params[3].value = if (kind == 7) 0.003 else 0;
    node.params[4].value = if (kind == 7) 0.25 else 0;
    if (kind == 6) {
        if (cctx.sample_rate <= 0 or cctx.sample_rate > 768000) return 0;
        node.max_delay = if (option_a > 0) waClamp(option_a, 0.001, 180) else 1;
        node.delay_cap = @as(usize, @intFromFloat(node.max_delay * @as(f64, @floatFromInt(cctx.sample_rate)))) + 1;
        const raw = c.calloc(node.delay_cap * 2, @sizeOf(f32)) orelse {
            waFreeNodeResources(node);
            node.* = .{};
            if (reused_slot) {
                cctx.node_free.?[cctx.node_free_len] = @intCast(slot_index);
                cctx.node_free_len += 1;
            }
            return 0;
        };
        node.delay_ring = @ptrCast(@alignCast(raw));
    }
    if (kind == 4) {
        var fft: usize = if (option_a >= 32 and option_a <= 32768) @intFromFloat(option_a) else 2048;
        var rounded: usize = 32;
        while (rounded < fft) rounded *= 2;
        fft = rounded;
        node.fft_size = fft;
        node.history_cap = 32768;
        const raw = c.calloc(node.history_cap * 2, @sizeOf(f32)) orelse {
            waFreeNodeResources(node);
            node.* = .{};
            if (reused_slot) {
                cctx.node_free.?[cctx.node_free_len] = @intCast(slot_index);
                cctx.node_free_len += 1;
            }
            return 0;
        };
        node.history = @ptrCast(@alignCast(raw));
        node.smoothed_cap = 16384;
        const mag = c.calloc(node.smoothed_cap, @sizeOf(f64)) orelse {
            waFreeNodeResources(node);
            node.* = .{};
            if (reused_slot) {
                cctx.node_free.?[cctx.node_free_len] = @intCast(slot_index);
                cctx.node_free_len += 1;
            }
            return 0;
        };
        node.smoothed_mag = @ptrCast(@alignCast(mag));
    }
    if (kind == 8) {
        node.history_cap = 262144;
        const raw = c.calloc(node.history_cap * 2, @sizeOf(f32)) orelse {
            waFreeNodeResources(node);
            node.* = .{};
            if (reused_slot) {
                cctx.node_free.?[cctx.node_free_len] = @intCast(slot_index);
                cctx.node_free_len += 1;
            }
            return 0;
        };
        node.history = @ptrCast(@alignCast(raw));
    }
    if (kind == 17) {
        const size = if (option_a >= 256 and option_a <= 16384) @as(usize, @intFromFloat(option_a)) else 4096;
        var rounded: usize = 256;
        while (rounded < size) rounded *= 2;
        node.script_buffer_size = rounded;
        node.channel_count = if (option_b >= 1 and option_b <= 2) @intFromFloat(option_b) else 2;
    }
    if (!reused_slot) cctx.node_len += 1;
    waBytesInvalidate(cctx);
    return node.id;
}
export fn if_wa_node_destroy(ctx: ?*WaContext, node_id: u32) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    if (node_id == cctx.destination_id) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    waBytesInvalidate(cctx);
    waBuildAdjacency(cctx);
    const adj_ok = cctx.adj_version == cctx.edge_version and cctx.adj_node_len == cctx.node_len and cctx.adj_offsets != null and cctx.out_offsets != null and node_id >= 1 and node_id <= cctx.node_len;
    waFreeNodeResources(node);
    node.alive = false;
    node.buffer = null;
    cctx.edge_version += 1;
    if (adj_ok) {
        if (cctx.edges) |edges| {
            const in_lo = cctx.adj_offsets.?[node_id - 1];
            const in_hi = cctx.adj_offsets.?[node_id];
            const out_lo = cctx.out_offsets.?[node_id - 1];
            const out_hi = cctx.out_offsets.?[node_id];
            for (in_lo..in_hi) |ri| {
                const ei = cctx.adj_edges.?[ri];
                if (ei >= cctx.edge_len) continue;
                if (edges[ei].src == 0 or edges[ei].dst == 0) continue;
                waEdgeHashDelete(cctx, waEdgeKey(edges[ei].src, edges[ei].dst, edges[ei].src_output, edges[ei].dst_input));
                edges[ei].src = 0;
                edges[ei].dst = 0;
                cctx.edge_dead += 1;
            }
            for (out_lo..out_hi) |ri| {
                const ei = cctx.out_edges.?[ri];
                if (ei >= cctx.edge_len) continue;
                if (edges[ei].src == 0 or edges[ei].dst == 0) continue;
                waEdgeHashDelete(cctx, waEdgeKey(edges[ei].src, edges[ei].dst, edges[ei].src_output, edges[ei].dst_input));
                edges[ei].src = 0;
                edges[ei].dst = 0;
                cctx.edge_dead += 1;
            }
        }
    } else {
        var i: usize = 0;
        while (i < cctx.edge_len) {
            const edges = cctx.edges orelse break;
            if (edges[i].src != 0 and (edges[i].src == node_id or edges[i].dst == node_id)) {
                waEdgeHashDelete(cctx, waEdgeKey(edges[i].src, edges[i].dst, edges[i].src_output, edges[i].dst_input));
                cctx.edge_len -= 1;
                if (i < cctx.edge_len) {
                    const moved_dead = edges[cctx.edge_len].src == 0 or edges[cctx.edge_len].dst == 0;
                    edges[i] = edges[cctx.edge_len];
                    if (moved_dead) {
                        cctx.edge_dead -= @min(cctx.edge_dead, 1);
                    } else {
                        waEdgeHashInsertRaw(cctx, waEdgeKeyWithIndex(waEdgeKey(edges[i].src, edges[i].dst, edges[i].src_output, edges[i].dst_input), i));
                    }
                }
            } else i += 1;
        }
    }
    if (cctx.edge_len > 64 and cctx.edge_dead * 2 > cctx.edge_len) waCompactEdges(cctx);
    if (node_id >= 1 and node_id <= cctx.node_len and waEnsure(u32, &cctx.node_free, cctx.node_free_len, &cctx.node_free_cap)) {
        cctx.node_free.?[cctx.node_free_len] = node_id - 1;
        cctx.node_free_len += 1;
    }
    waBytesInvalidate(cctx);
    return abi.OK;
}
export fn if_wa_node_kind(ctx: ?*WaContext, node_id: u32) callconv(.c) c_int {
    const cctx = ctx orelse return -1;
    if (!cctx.alive) return -1;
    const node = waNodeById(cctx, node_id) orelse return -1;
    return node.kind;
}
export fn if_wa_node_set_channel(ctx: ?*WaContext, node_id: u32, count: c_int, mode: c_int, interpretation: c_int) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (count < 1 or count > 32 or mode < 0 or mode > 2 or interpretation < 0 or interpretation > 1) return abi.ERR_INVALID;
    if (count > 2) return abi.ERR_UNSUPPORTED;
    node.channel_count = count;
    node.channel_count_mode = mode;
    node.channel_interpretation = interpretation;
    return abi.OK;
}
export fn if_wa_node_channel(ctx: ?*WaContext, node_id: u32, count: ?*c_int, mode: ?*c_int, interpretation: ?*c_int) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (count) |out| out.* = node.channel_count;
    if (mode) |out| out.* = node.channel_count_mode;
    if (interpretation) |out| out.* = node.channel_interpretation;
    return abi.OK;
}
export fn if_wa_connect(ctx: ?*WaContext, src_id: u32, dst_id: u32, src_output: c_int, dst_input: c_int) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const src = waNodeById(cctx, src_id) orelse return abi.ERR_NOT_FOUND;
    const dst = waNodeById(cctx, dst_id) orelse return abi.ERR_NOT_FOUND;
    if (src_output < 0 or dst_input < 0) return abi.ERR_INVALID;
    if (src.kind == 10 and src_output >= src.channel_count) return abi.ERR_INVALID;
    if (src.kind != 10 and src_output != 0) return abi.ERR_INVALID;
    if (dst.kind == 9 and dst_input >= dst.channel_count) return abi.ERR_INVALID;
    if (dst.kind != 9 and dst_input != 0) return abi.ERR_INVALID;
    if (src_output > 31 or dst_input > 31) return abi.ERR_INVALID;
    if (src_output >= 2 or dst_input >= 2) return abi.ERR_UNSUPPORTED;
    const key = waEdgeKey(src_id, dst_id, src_output, dst_input);
    if (waEdgeHashContains(cctx, key)) return abi.OK;
    if (cctx.edge_len >= 65536) waCompactEdges(cctx);
    if (cctx.edge_len >= 65536) return abi.ERR_OOM;
    if (!waEdgeHashEnsure(cctx)) return abi.ERR_OOM;
    if (waEdgeHashContains(cctx, key)) return abi.OK;
    if (!waEnsure(WaEdge, &cctx.edges, cctx.edge_len, &cctx.edge_cap)) return abi.ERR_OOM;
    const edges = cctx.edges orelse return abi.ERR_OOM;
    edges[cctx.edge_len] = .{ .src = src_id, .dst = dst_id, .src_output = src_output, .dst_input = dst_input };
    cctx.edge_len += 1;
    waEdgeHashInsertRaw(cctx, waEdgeKeyWithIndex(key, cctx.edge_len - 1));
    cctx.edge_version += 1;
    waBytesInvalidate(cctx);
    return abi.OK;
}
export fn if_wa_disconnect(ctx: ?*WaContext, src_id: u32, dst_id: u32, src_output: c_int, dst_input: c_int) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    if (src_id != 0 and dst_id != 0 and src_output >= 0 and dst_input >= 0) {
        if (src_output > 31 or dst_input > 31) return abi.ERR_INVALID;
        const key = waEdgeKey(src_id, dst_id, src_output, dst_input);
        const idx = waEdgeHashFind(cctx, key) orelse return abi.ERR_NOT_FOUND;
        const edges = cctx.edges orelse return abi.ERR_NOT_FOUND;
        if (idx >= cctx.edge_len) return abi.ERR_NOT_FOUND;
        waEdgeHashDelete(cctx, key);
        cctx.edge_len -= 1;
        if (idx < cctx.edge_len) {
            const moved_dead = edges[cctx.edge_len].src == 0 or edges[cctx.edge_len].dst == 0;
            edges[idx] = edges[cctx.edge_len];
            if (moved_dead) {
                cctx.edge_dead -= @min(cctx.edge_dead, 1);
            } else {
                waEdgeHashInsertRaw(cctx, waEdgeKeyWithIndex(waEdgeKey(edges[idx].src, edges[idx].dst, edges[idx].src_output, edges[idx].dst_input), idx));
            }
        }
        cctx.edge_version += 1;
        waBytesInvalidate(cctx);
        return abi.OK;
    }
    var removed = false;
    var i: usize = 0;
    while (i < cctx.edge_len) {
        const edges = cctx.edges orelse break;
        const match_src = src_id == 0 or edges[i].src == src_id;
        const match_dst = dst_id == 0 or edges[i].dst == dst_id;
        const match_out = src_output < 0 or edges[i].src_output == src_output;
        const match_in = dst_input < 0 or edges[i].dst_input == dst_input;
        if (edges[i].src != 0 and edges[i].dst != 0 and match_src and match_dst and match_out and match_in) {
            removed = true;
            waEdgeHashDelete(cctx, waEdgeKey(edges[i].src, edges[i].dst, edges[i].src_output, edges[i].dst_input));
            cctx.edge_len -= 1;
            if (i < cctx.edge_len) {
                const moved_dead = edges[cctx.edge_len].src == 0 or edges[cctx.edge_len].dst == 0;
                edges[i] = edges[cctx.edge_len];
                if (moved_dead) {
                    cctx.edge_dead -= @min(cctx.edge_dead, 1);
                } else {
                    waEdgeHashInsertRaw(cctx, waEdgeKeyWithIndex(waEdgeKey(edges[i].src, edges[i].dst, edges[i].src_output, edges[i].dst_input), i));
                }
            }
        } else i += 1;
    }
    if (removed) {
        cctx.edge_version += 1;
        waBytesInvalidate(cctx);
    }
    return if (removed) abi.OK else abi.ERR_NOT_FOUND;
}
export fn if_wa_param_set_value(ctx: ?*WaContext, node_id: u32, slot: c_int, value: f64) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    if (!waFinite(value)) return abi.ERR_INVALID;
    const param = waParamPtr(cctx, node_id, slot) orelse return abi.ERR_NOT_FOUND;
    param.value = value;
    return abi.OK;
}
export fn if_wa_param_value(ctx: ?*WaContext, node_id: u32, slot: c_int) callconv(.c) f64 {
    const cctx = ctx orelse return 0;
    if (!cctx.alive) return 0;
    const param = waParamPtr(cctx, node_id, slot) orelse return 0;
    return waParamEval(param, waContextTime(cctx));
}
export fn if_wa_param_automate(ctx: ?*WaContext, node_id: u32, slot: c_int, kind: c_int, value: f64, time: f64, time_constant: f64) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    if (kind < 1 or kind > 4 or !waFinite(value) or !waFinite(time) or time < 0 or time > 10000000) return abi.ERR_INVALID;
    if (kind == 3 and value == 0) return abi.ERR_INVALID;
    if (kind == 4 and (!waFinite(time_constant) or time_constant < 0)) return abi.ERR_INVALID;
    const param = waParamPtr(cctx, node_id, slot) orelse return abi.ERR_NOT_FOUND;
    if (param.event_len >= param.event_cap) {
        const grow = (if (param.event_cap == 0) @as(usize, 8) else param.event_cap) * @sizeOf(WaParamEvent);
        if (!waBudgetAllows(cctx, grow, 0)) return abi.ERR_OOM;
    }
    const start_value = if (kind == 4) (if (param.events_sorted) waParamEval(param, time) else waParamEvalUnsorted(param, time)) else value;
    if (!waParamAddEvent(param, .{ .kind = kind, .time = time, .value = value, .start_value = start_value, .time_constant = time_constant })) return abi.ERR_OOM;
    waBytesInvalidate(cctx);
    return abi.OK;
}
export fn if_wa_param_set_value_curve(ctx: ?*WaContext, node_id: u32, slot: c_int, values: ?[*]const f64, len: usize, start_time: f64, duration: f64) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const src = values orelse return abi.ERR_INVALID;
    if (len == 0 or len > 1048576 or !waFinite(start_time) or start_time < 0 or start_time > 10000000 or !waFinite(duration) or duration <= 0 or duration > 10000000) return abi.ERR_INVALID;
    const param = waParamPtr(cctx, node_id, slot) orelse return abi.ERR_NOT_FOUND;
    if (!waBudgetAllows(cctx, len * @sizeOf(f64), param.curve_len * @sizeOf(f64))) return abi.ERR_OOM;
    const raw = c.malloc(len * @sizeOf(f64)) orelse return abi.ERR_OOM;
    const curve: [*]f64 = @ptrCast(@alignCast(raw));
    for (0..len) |i| {
        if (!waFinite(src[i])) {
            c.free(raw);
            return abi.ERR_INVALID;
        }
        curve[i] = src[i];
    }
    c.free(@ptrCast(param.curve));
    param.curve = curve;
    param.curve_len = len;
    param.curve_start = start_time;
    param.curve_duration = duration;
    return abi.OK;
}
export fn if_wa_param_cancel(ctx: ?*WaContext, node_id: u32, slot: c_int, time: f64, hold: bool) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    if (!waFinite(time) or time < 0) return abi.ERR_INVALID;
    const param = waParamPtr(cctx, node_id, slot) orelse return abi.ERR_NOT_FOUND;
    const held = waParamEval(param, time);
    var write: usize = 0;
    if (param.events) |events| {
        for (0..param.event_len) |i| {
            if (events[i].time < time) {
                events[write] = events[i];
                write += 1;
            }
        }
    }
    param.event_len = write;
    param.events_sorted = true;
    if (param.curve_start >= time) {
        c.free(@ptrCast(param.curve));
        param.curve = null;
        param.curve_len = 0;
        param.curve_duration = 0;
    } else if (hold and param.curve != null and param.curve_duration > 0 and time < param.curve_start + param.curve_duration) {
        param.curve_duration = time - param.curve_start;
    }
    if (hold) {
        param.value = held;
        if (!waParamAddEvent(param, .{ .kind = 1, .time = time, .value = held, .start_value = held })) {
            waBytesInvalidate(cctx);
            return abi.ERR_OOM;
        }
    }
    waBytesInvalidate(cctx);
    return abi.OK;
}
export fn if_wa_node_set_buffer(ctx: ?*WaContext, node_id: u32, buffer: ?*WaBuffer) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 3 and node.kind != 8) return abi.ERR_INVALID;
    if (buffer) |b| {
        if (!b.alive) return abi.ERR_INVALID;
    }
    if (node.kind == 8) {
        if (buffer) |b| {
            if (b.pcm.channels != 1 and b.pcm.channels != 2 and b.pcm.channels != 4) return abi.ERR_UNSUPPORTED;
        }
        node.convolver_normalize_active = node.convolver_normalize;
        node.conv_checksum_valid = false;
        node.conv_checksum_buffer = null;
        node.convolver_energy_buffer = null;
        node.convolver_energy_normalize = false;
        waConvFree(node);
        node.conv_failed = false;
        node.conv_fail_buffer = null;
        node.history_len = 0;
        node.history_write = 0;
        node.conv_pos = 0;
        node.conv_fdl_head = 0;
        node.conv_has_frame = false;
    }
    node.buffer = buffer;
    waBytesInvalidate(cctx);
    if (node.kind == 3) {
        node.buffer_pos = 0;
        node.ended = false;
    }
    return abi.OK;
}
export fn if_wa_node_set_loop(ctx: ?*WaContext, node_id: u32, loop: bool, loop_start: f64, loop_end: f64) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 3) return abi.ERR_INVALID;
    node.loop = loop;
    node.loop_start = if (waFinite(loop_start) and loop_start > 0) loop_start else 0;
    node.loop_end = if (waFinite(loop_end) and loop_end > 0) loop_end else 0;
    return abi.OK;
}
export fn if_wa_node_start(ctx: ?*WaContext, node_id: u32, when: f64, offset: f64, duration: f64) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 2 and node.kind != 3 and node.kind != 14) return abi.ERR_INVALID;
    if (node.started) return abi.ERR_INVALID;
    node.started = true;
    node.start_time = if (waFinite(when) and when > waContextTime(cctx)) when else waContextTime(cctx);
    node.source_offset = if (waFinite(offset) and offset > 0) offset else 0;
    node.source_duration = if (waFinite(duration) and duration > 0) duration else 0;
    node.ended = false;
    if (node.kind == 3 and node.buffer != null) {
        node.buffer_pos = node.source_offset * @as(f64, @floatFromInt(node.buffer.?.pcm.sample_rate));
    }
    return abi.OK;
}
export fn if_wa_node_stop(ctx: ?*WaContext, node_id: u32, when: f64) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 2 and node.kind != 3 and node.kind != 14) return abi.ERR_INVALID;
    if (!node.started) return abi.ERR_INVALID;
    node.stop_time = if (waFinite(when) and when > waContextTime(cctx)) when else waContextTime(cctx);
    return abi.OK;
}
export fn if_wa_node_ended(ctx: ?*WaContext, node_id: u32) callconv(.c) bool {
    const cctx = ctx orelse return true;
    if (!cctx.alive) return true;
    const node = waNodeById(cctx, node_id) orelse return true;
    return node.ended;
}
export fn if_wa_node_set_oscillator_type(ctx: ?*WaContext, node_id: u32, osc_type: c_int) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 2 or osc_type < 0 or osc_type > 4) return abi.ERR_INVALID;
    node.osc_type = osc_type;
    return abi.OK;
}
export fn if_wa_node_set_periodic_wave(ctx: ?*WaContext, node_id: u32, real: ?[*]const f64, imag: ?[*]const f64, len: usize, normalize: bool) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 2 or len == 0 or len > 8192) return abi.ERR_INVALID;
    if (!waBudgetAllows(cctx, len * @sizeOf(f64) * 2, node.periodic_len * @sizeOf(f64) * 2)) return abi.ERR_OOM;
    const raw_real = c.calloc(len, @sizeOf(f64)) orelse return abi.ERR_OOM;
    const raw_imag = c.calloc(len, @sizeOf(f64)) orelse {
        c.free(raw_real);
        return abi.ERR_OOM;
    };
    const next_real: [*]f64 = @ptrCast(@alignCast(raw_real));
    const next_imag: [*]f64 = @ptrCast(@alignCast(raw_imag));
    if (real) |src| _ = c.memcpy(@ptrCast(next_real), @ptrCast(src), len * @sizeOf(f64));
    if (imag) |src| _ = c.memcpy(@ptrCast(next_imag), @ptrCast(src), len * @sizeOf(f64));
    for (0..len) |k| {
        if (!waFinite(next_real[k]) or !waFinite(next_imag[k])) {
            c.free(raw_real);
            c.free(raw_imag);
            return abi.ERR_INVALID;
        }
    }
    var peak: f64 = 0;
    for (1..len) |k| peak += fabs(next_real[k]) + fabs(next_imag[k]);
    c.free(@ptrCast(node.periodic_real));
    c.free(@ptrCast(node.periodic_imag));
    node.periodic_real = next_real;
    node.periodic_imag = next_imag;
    node.periodic_len = len;
    node.periodic_peak = peak;
    node.periodic_normalize = normalize;
    node.osc_type = 4;
    return abi.OK;
}
export fn if_wa_node_set_biquad_type(ctx: ?*WaContext, node_id: u32, filter_type: c_int) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 5 or filter_type < 0 or filter_type > 7) return abi.ERR_INVALID;
    node.biquad_type = filter_type;
    return abi.OK;
}
export fn if_wa_biquad_frequency_response(ctx: ?*WaContext, node_id: u32, frequencies: ?[*]const f64, len: usize, magnitude: ?[*]f64, phase: ?[*]f64) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    const freqs = frequencies orelse return abi.ERR_INVALID;
    if (node.kind != 5) return abi.ERR_INVALID;
    if (len > 1048576) return abi.ERR_INVALID;
    const coeff = waBiquadCoefficients(cctx, node);
    for (0..len) |i| {
        const omega = 2.0 * 3.141592653589793 * freqs[i] / @as(f64, @floatFromInt(cctx.sample_rate));
        const cos1 = cos(omega);
        const sin1 = sin(omega);
        const cos2 = cos(2.0 * omega);
        const sin2 = sin(2.0 * omega);
        const nr = coeff[0] + coeff[1] * cos1 + coeff[2] * cos2;
        const ni = -(coeff[1] * sin1 + coeff[2] * sin2);
        const dr = 1.0 + coeff[3] * cos1 + coeff[4] * cos2;
        const di = -(coeff[3] * sin1 + coeff[4] * sin2);
        const denom = dr * dr + di * di;
        const hr = if (denom > 0) (nr * dr + ni * di) / denom else 0;
        const hi = if (denom > 0) (ni * dr - nr * di) / denom else 0;
        if (magnitude) |out| out[i] = sqrt(hr * hr + hi * hi);
        if (phase) |out| out[i] = waAtan2(hi, hr);
    }
    return abi.OK;
}
export fn if_wa_node_set_analyser(ctx: ?*WaContext, node_id: u32, fft_size: usize, min_decibels: f64, max_decibels: f64, smoothing: f64) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 4 or fft_size < 32 or fft_size > 32768 or (fft_size & (fft_size - 1)) != 0) return abi.ERR_INVALID;
    if (!waFinite(min_decibels) or !waFinite(max_decibels) or max_decibels <= min_decibels) return abi.ERR_INVALID;
    node.fft_size = fft_size;
    node.min_decibels = min_decibels;
    node.max_decibels = max_decibels;
    node.smoothing = waClamp(smoothing, 0, 1);
    if (node.smoothed_mag) |mag| {
        for (0..node.smoothed_cap) |i| mag[i] = 0;
    }
    return abi.OK;
}
export fn if_wa_node_set_convolver_normalize(ctx: ?*WaContext, node_id: u32, normalize: bool) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 8) return abi.ERR_INVALID;
    node.convolver_normalize = normalize;
    return abi.OK;
}
export fn if_wa_node_set_waveshaper(ctx: ?*WaContext, node_id: u32, curve: ?[*]const f32, len: usize, oversample: c_int) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 13 or oversample < 0 or oversample > 2 or len > 1048576) return abi.ERR_INVALID;
    if (!waBudgetAllows(cctx, len * @sizeOf(f32), node.curve_len * @sizeOf(f32))) return abi.ERR_OOM;
    var next: ?[*]f32 = null;
    if (len > 0) {
        const src = curve orelse return abi.ERR_INVALID;
        const raw = c.malloc(len * @sizeOf(f32)) orelse return abi.ERR_OOM;
        next = @ptrCast(@alignCast(raw));
        _ = c.memcpy(@ptrCast(next.?), @ptrCast(src), len * @sizeOf(f32));
        for (0..len) |k| {
            if (!(next.?[k] == next.?[k]) or next.?[k] > 1.0e30 or next.?[k] < -1.0e30) {
                c.free(raw);
                return abi.ERR_INVALID;
            }
        }
    }
    c.free(@ptrCast(node.curve));
    node.curve = next;
    node.curve_len = len;
    node.oversample = oversample;
    return abi.OK;
}
export fn if_wa_node_set_iir(ctx: ?*WaContext, node_id: u32, feedforward: ?[*]const f64, feedback: ?[*]const f64, len: usize) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    const ff = feedforward orelse return abi.ERR_INVALID;
    const fb = feedback orelse return abi.ERR_INVALID;
    if (node.kind != 15 or len == 0 or len > 20 or fb[0] == 0) return abi.ERR_INVALID;
    for (0..len) |i| {
        if (!waFinite(ff[i]) or !waFinite(fb[i])) return abi.ERR_INVALID;
    }
    waBytesInvalidate(cctx);
    const raw_ff = c.malloc(len * @sizeOf(f64)) orelse return abi.ERR_OOM;
    const raw_fb = c.malloc(len * @sizeOf(f64)) orelse {
        c.free(raw_ff);
        return abi.ERR_OOM;
    };
    const next_ff: [*]f64 = @ptrCast(@alignCast(raw_ff));
    const next_fb: [*]f64 = @ptrCast(@alignCast(raw_fb));
    for (0..len) |i| {
        next_ff[i] = ff[i] / fb[0];
        next_fb[i] = fb[i] / fb[0];
        if (!waFinite(next_ff[i]) or !waFinite(next_fb[i])) {
            c.free(raw_ff);
            c.free(raw_fb);
            return abi.ERR_INVALID;
        }
    }
    c.free(@ptrCast(node.iir_feedforward));
    c.free(@ptrCast(node.iir_feedback));
    node.iir_feedforward = next_ff;
    node.iir_feedback = next_fb;
    node.iir_len = len;
    node.iir_x = @splat(.{ 0, 0 });
    node.iir_y = @splat(.{ 0, 0 });
    return abi.OK;
}
export fn if_wa_iir_frequency_response(ctx: ?*WaContext, node_id: u32, frequencies: ?[*]const f64, len: usize, magnitude: ?[*]f64, phase: ?[*]f64) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    const freqs = frequencies orelse return abi.ERR_INVALID;
    if (node.kind != 15 or node.iir_len == 0) return abi.ERR_INVALID;
    if (len > 1048576) return abi.ERR_INVALID;
    const ff = node.iir_feedforward orelse return abi.ERR_INVALID;
    const fb = node.iir_feedback orelse return abi.ERR_INVALID;
    for (0..len) |i| {
        var nr: f64 = 0;
        var ni: f64 = 0;
        var dr: f64 = 0;
        var di: f64 = 0;
        for (0..node.iir_len) |k| {
            const omega = 2.0 * 3.141592653589793 * freqs[i] * @as(f64, @floatFromInt(k)) / @as(f64, @floatFromInt(cctx.sample_rate));
            nr += ff[k] * cos(omega);
            ni -= ff[k] * sin(omega);
            dr += fb[k] * cos(omega);
            di -= fb[k] * sin(omega);
        }
        const denom = dr * dr + di * di;
        const hr = if (denom > 0) (nr * dr + ni * di) / denom else 0;
        const hi = if (denom > 0) (ni * dr - nr * di) / denom else 0;
        if (magnitude) |out| out[i] = sqrt(hr * hr + hi * hi);
        if (phase) |out| out[i] = waAtan2(hi, hr);
    }
    return abi.OK;
}
export fn if_wa_node_set_panner(ctx: ?*WaContext, node_id: u32, model: c_int, distance_model: c_int, ref_distance: f64, max_distance: f64, rolloff: f64, cone_inner: f64, cone_outer: f64, cone_outer_gain: f64) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    if (node.kind != 12 or model < 0 or model > 1 or distance_model < 0 or distance_model > 2) return abi.ERR_INVALID;
    node.panner_model = model;
    node.distance_model = distance_model;
    node.ref_distance = if (ref_distance > 0) ref_distance else 1;
    node.max_distance = if (max_distance > 0) max_distance else 10000;
    node.rolloff = waClamp(rolloff, 0, 10);
    node.cone_inner = waClamp(cone_inner, 0, 360);
    node.cone_outer = waClamp(cone_outer, 0, 360);
    node.cone_outer_gain = waClamp(cone_outer_gain, 0, 1);
    return abi.OK;
}
export fn if_wa_node_reduction(ctx: ?*WaContext, node_id: u32) callconv(.c) f64 {
    const cctx = ctx orelse return 0;
    if (!cctx.alive) return 0;
    const node = waNodeById(cctx, node_id) orelse return 0;
    return node.reduction;
}
fn waAtan2(y: f64, x: f64) f64 {
    if (x > 0) return waAtan(y / x);
    if (x < 0 and y >= 0) return waAtan(y / x) + 3.141592653589793;
    if (x < 0 and y < 0) return waAtan(y / x) - 3.141592653589793;
    if (y > 0) return 1.5707963267948966;
    if (y < 0) return -1.5707963267948966;
    return 0;
}
fn waAtan(x: f64) f64 {
    var sign: f64 = 1;
    var v = x;
    if (v < 0) {
        sign = -1;
        v = -v;
    }
    var add: f64 = 0;
    if (v > 1) {
        add = 1.5707963267948966;
        v = 1.0 / v;
    }
    const v2 = v * v;
    var result = v * (1.0 - v2 * (1.0 / 3.0 - v2 * (0.2 - v2 * (1.0 / 7.0 - v2 * (1.0 / 9.0 - v2 / 11.0)))));
    if (add != 0) result = add - result;
    return sign * result;
}
fn waBiquadCoefficients(ctx: *WaContext, node: *WaNode) [5]f64 {
    const rate = @as(f64, @floatFromInt(ctx.sample_rate));
    const freq = waClamp(waParamValue(ctx, node, 0) * pow(2.0, waParamValue(ctx, node, 1) / 1200.0), 10, rate * 0.499);
    const q = waClamp(waParamValue(ctx, node, 2), 0.0001, 1000);
    const gain_db = waClamp(waParamValue(ctx, node, 3), -40, 40);
    const omega = 2.0 * 3.141592653589793 * freq / rate;
    const alpha = sin(omega) / (2.0 * q);
    const cosw = cos(omega);
    const a_gain = pow(10.0, gain_db / 40.0);
    var b0: f64 = 1;
    var b1: f64 = 0;
    var b2: f64 = 0;
    var a0: f64 = 1;
    var a1: f64 = 0;
    var a2: f64 = 0;
    switch (node.biquad_type) {
        0 => {
            b0 = (1.0 - cosw) * 0.5;
            b1 = 1.0 - cosw;
            b2 = (1.0 - cosw) * 0.5;
            a0 = 1.0 + alpha;
            a1 = -2.0 * cosw;
            a2 = 1.0 - alpha;
        },
        1 => {
            b0 = (1.0 + cosw) * 0.5;
            b1 = -(1.0 + cosw);
            b2 = (1.0 + cosw) * 0.5;
            a0 = 1.0 + alpha;
            a1 = -2.0 * cosw;
            a2 = 1.0 - alpha;
        },
        2 => {
            b0 = alpha;
            b1 = 0;
            b2 = -alpha;
            a0 = 1.0 + alpha;
            a1 = -2.0 * cosw;
            a2 = 1.0 - alpha;
        },
        3 => {
            b0 = 1.0 - alpha;
            b1 = -2.0 * cosw;
            b2 = 1.0 + alpha;
            a0 = 1.0 + alpha;
            a1 = -2.0 * cosw;
            a2 = 1.0 - alpha;
        },
        4 => {
            b0 = 1.0 + alpha * a_gain;
            b1 = -2.0 * cosw;
            b2 = 1.0 - alpha * a_gain;
            a0 = 1.0 + alpha / a_gain;
            a1 = -2.0 * cosw;
            a2 = 1.0 - alpha / a_gain;
        },
        5 => {
            const shelf_alpha = sin(omega) * 0.5 * sqrt((waLog(2.0) * 0.5) * ((a_gain + 1.0 / a_gain) * (1.0 / 0.9 - 1.0) + 2.0));
            const two_sqrt_a_alpha = 2.0 * sqrt(a_gain) * shelf_alpha;
            b0 = a_gain * ((a_gain + 1.0) - (a_gain - 1.0) * cosw + two_sqrt_a_alpha);
            b1 = 2.0 * a_gain * ((a_gain - 1.0) - (a_gain + 1.0) * cosw);
            b2 = a_gain * ((a_gain + 1.0) - (a_gain - 1.0) * cosw - two_sqrt_a_alpha);
            a0 = (a_gain + 1.0) + (a_gain - 1.0) * cosw + two_sqrt_a_alpha;
            a1 = -2.0 * ((a_gain - 1.0) + (a_gain + 1.0) * cosw);
            a2 = (a_gain + 1.0) + (a_gain - 1.0) * cosw - two_sqrt_a_alpha;
        },
        6 => {
            const shelf_alpha = sin(omega) * 0.5 * sqrt((waLog(2.0) * 0.5) * ((a_gain + 1.0 / a_gain) * (1.0 / 0.9 - 1.0) + 2.0));
            const two_sqrt_a_alpha = 2.0 * sqrt(a_gain) * shelf_alpha;
            b0 = a_gain * ((a_gain + 1.0) + (a_gain - 1.0) * cosw + two_sqrt_a_alpha);
            b1 = -2.0 * a_gain * ((a_gain - 1.0) + (a_gain + 1.0) * cosw);
            b2 = a_gain * ((a_gain + 1.0) + (a_gain - 1.0) * cosw - two_sqrt_a_alpha);
            a0 = (a_gain + 1.0) - (a_gain - 1.0) * cosw + two_sqrt_a_alpha;
            a1 = 2.0 * ((a_gain - 1.0) - (a_gain + 1.0) * cosw);
            a2 = (a_gain + 1.0) - (a_gain - 1.0) * cosw - two_sqrt_a_alpha;
        },
        else => {
            b0 = 1.0 + alpha;
            b1 = -2.0 * cosw;
            b2 = 1.0 - alpha;
            a0 = 1.0 + alpha;
            a1 = -2.0 * cosw;
            a2 = 1.0 - alpha;
        },
    }
    if (a0 == 0) a0 = 1;
    return .{ b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0 };
}

const wa_conv_block: usize = 512;
const wa_conv_fft: usize = 1024;
const wa_conv_max_parts: usize = 1024;
fn waConvFree(node: *WaNode) void {
    c.free(@ptrCast(node.conv_h));
    c.free(@ptrCast(node.conv_fdl));
    c.free(@ptrCast(node.conv_in));
    c.free(@ptrCast(node.conv_tail));
    c.free(@ptrCast(node.conv_scratch));
    node.conv_h = null;
    node.conv_fdl = null;
    node.conv_in = null;
    node.conv_tail = null;
    node.conv_scratch = null;
    node.conv_parts = 0;
    node.conv_want_parts = 0;
    node.conv_failed = false;
    node.conv_maps = 2;
    node.conv_pos = 0;
    node.conv_fdl_head = 0;
    node.conv_buffer = null;
    node.conv_bytes = 0;
}
fn waConvFft(data: [*]f64, inverse: bool) void {
    const n = wa_conv_fft;
    var j: usize = 0;
    for (0..n) |i| {
        if (i < j) {
            const tr = data[i * 2];
            const ti = data[i * 2 + 1];
            data[i * 2] = data[j * 2];
            data[i * 2 + 1] = data[j * 2 + 1];
            data[j * 2] = tr;
            data[j * 2 + 1] = ti;
        }
        var m = n / 2;
        while (m >= 1 and j & m != 0) : (m /= 2) j ^= m;
        j |= m;
    }
    var len: usize = 2;
    while (len <= n) : (len *= 2) {
        const ang: f64 = (if (inverse) @as(f64, 2.0) else @as(f64, -2.0)) * 3.141592653589793 / @as(f64, @floatFromInt(len));
        const wr = cos(ang);
        const wi = sin(ang);
        var i: usize = 0;
        while (i < n) : (i += len) {
            var cr: f64 = 1;
            var ci: f64 = 0;
            for (0..len / 2) |k| {
                const a_idx = (i + k) * 2;
                const b_idx = (i + k + len / 2) * 2;
                const br = data[b_idx] * cr - data[b_idx + 1] * ci;
                const bi = data[b_idx] * ci + data[b_idx + 1] * cr;
                data[b_idx] = data[a_idx] - br;
                data[b_idx + 1] = data[a_idx + 1] - bi;
                data[a_idx] += br;
                data[a_idx + 1] += bi;
                const ncr = cr * wr - ci * wi;
                ci = cr * wi + ci * wr;
                cr = ncr;
            }
        }
    }
    if (inverse) {
        const scale = 1.0 / @as(f64, @floatFromInt(n));
        for (0..n * 2) |i| data[i] *= scale;
    }
}
fn waConvEnsure(ctx: *WaContext, node: *WaNode, buffer: *WaBuffer, pcm: Pcm, energy: f64) bool {
    if (pcm.frames <= wa_conv_block or pcm.channels <= 0) return false;
    const samples = pcm.samples orelse return false;
    const channels: usize = @intCast(pcm.channels);
    const maps: usize = if (channels >= 4) 4 else 2;
    var parts = (pcm.frames + wa_conv_block - 1) / wa_conv_block;
    if (parts > wa_conv_max_parts) parts = wa_conv_max_parts;
    const want_parts = parts;
    if (node.conv_h != null and node.conv_buffer == buffer and node.conv_version == buffer.version and node.conv_frames == pcm.frames and node.conv_channels == pcm.channels and node.conv_energy == energy and node.conv_want_parts == want_parts and node.conv_maps == maps) return true;
    if (node.conv_failed and node.conv_fail_buffer == buffer and node.conv_fail_version == buffer.version and node.conv_fail_frames == pcm.frames and node.conv_fail_channels == pcm.channels and node.conv_fail_energy == energy and node.conv_fail_want == want_parts) return false;
    const old_bytes = node.conv_bytes;
    const cur_bytes = waContextBytes(ctx);
    const base_bytes = if (cur_bytes > old_bytes) cur_bytes - old_bytes else 0;
    while (parts > 1) {
        const tail_parts_try = parts - 1;
        const try_bytes = tail_parts_try * (maps + 2) * wa_conv_fft * 2 * @sizeOf(f64) + wa_conv_block * 2 * @sizeOf(f32) + wa_conv_block * 4 * @sizeOf(f64) + wa_conv_fft * 4 * @sizeOf(f64);
        if (try_bytes <= 536870912 and base_bytes <= 536870912 - try_bytes) break;
        parts /= 2;
    }
    ctx.bytes_valid = false;
    ctx.bytes_calls = 0;
    if (parts <= 1) {
        node.conv_failed = true;
        node.conv_fail_buffer = buffer;
        node.conv_fail_version = buffer.version;
        node.conv_fail_frames = pcm.frames;
        node.conv_fail_channels = pcm.channels;
        node.conv_fail_energy = energy;
        node.conv_fail_want = want_parts;
        return false;
    }
    waConvFree(node);
    const tail_parts = parts - 1;
    const h_len = tail_parts * maps * wa_conv_fft * 2;
    const fdl_len = tail_parts * 2 * wa_conv_fft * 2;
    const h_raw = c.calloc(h_len, @sizeOf(f64)) orelse {
        node.conv_failed = true;
        node.conv_fail_buffer = buffer;
        node.conv_fail_version = buffer.version;
        node.conv_fail_frames = pcm.frames;
        node.conv_fail_channels = pcm.channels;
        node.conv_fail_energy = energy;
        node.conv_fail_want = want_parts;
        return false;
    };
    const fdl_raw = c.calloc(fdl_len, @sizeOf(f64)) orelse {
        c.free(h_raw);
        node.conv_failed = true;
        node.conv_fail_buffer = buffer;
        node.conv_fail_version = buffer.version;
        node.conv_fail_frames = pcm.frames;
        node.conv_fail_channels = pcm.channels;
        node.conv_fail_energy = energy;
        node.conv_fail_want = want_parts;
        return false;
    };
    const in_raw = c.calloc(wa_conv_block * 2, @sizeOf(f32)) orelse {
        c.free(h_raw);
        c.free(fdl_raw);
        node.conv_failed = true;
        node.conv_fail_buffer = buffer;
        node.conv_fail_version = buffer.version;
        node.conv_fail_frames = pcm.frames;
        node.conv_fail_channels = pcm.channels;
        node.conv_fail_energy = energy;
        node.conv_fail_want = want_parts;
        return false;
    };
    const tail_raw = c.calloc(wa_conv_block * 4, @sizeOf(f64)) orelse {
        c.free(h_raw);
        c.free(fdl_raw);
        c.free(in_raw);
        node.conv_failed = true;
        node.conv_fail_buffer = buffer;
        node.conv_fail_version = buffer.version;
        node.conv_fail_frames = pcm.frames;
        node.conv_fail_channels = pcm.channels;
        node.conv_fail_energy = energy;
        node.conv_fail_want = want_parts;
        return false;
    };
    const scratch_raw = c.calloc(wa_conv_fft * 4, @sizeOf(f64)) orelse {
        c.free(h_raw);
        c.free(fdl_raw);
        c.free(in_raw);
        c.free(tail_raw);
        node.conv_failed = true;
        node.conv_fail_buffer = buffer;
        node.conv_fail_version = buffer.version;
        node.conv_fail_frames = pcm.frames;
        node.conv_fail_channels = pcm.channels;
        node.conv_fail_energy = energy;
        node.conv_fail_want = want_parts;
        return false;
    };
    node.conv_h = @ptrCast(@alignCast(h_raw));
    node.conv_fdl = @ptrCast(@alignCast(fdl_raw));
    node.conv_in = @ptrCast(@alignCast(in_raw));
    node.conv_tail = @ptrCast(@alignCast(tail_raw));
    node.conv_scratch = @ptrCast(@alignCast(scratch_raw));
    node.conv_parts = parts;
    node.conv_want_parts = want_parts;
    node.conv_failed = false;
    node.conv_maps = maps;
    node.conv_buffer = buffer;
    node.conv_version = buffer.version;
    node.conv_frames = pcm.frames;
    node.conv_channels = pcm.channels;
    node.conv_energy = energy;
    node.conv_bytes = (h_len + fdl_len) * @sizeOf(f64) + wa_conv_block * 2 * @sizeOf(f32) + wa_conv_block * 4 * @sizeOf(f64) + wa_conv_fft * 4 * @sizeOf(f64);
    const h = node.conv_h.?;
    for (1..parts) |k| {
        for (0..maps) |m| {
            const src_ch = if (maps == 4) m else if (m < channels) m else channels - 1;
            const dst = h + ((k - 1) * maps + m) * wa_conv_fft * 2;
            for (0..wa_conv_block) |i| {
                const frame = k * wa_conv_block + i;
                if (frame >= pcm.frames) break;
                const v = samples[frame * channels + src_ch];
                dst[i * 2] = if (v == v and v < 1.0e30 and v > -1.0e30) @as(f64, v) / energy else 0;
            }
            waConvFft(dst, false);
        }
    }
    return true;
}
fn waConvAdvance(node: *WaNode) void {
    const fdl = node.conv_fdl orelse return;
    const h = node.conv_h orelse return;
    const input = node.conv_in orelse return;
    const tail = node.conv_tail orelse return;
    const scratch = node.conv_scratch orelse return;
    const tail_parts = node.conv_parts - 1;
    if (tail_parts == 0) return;
    node.conv_fdl_head = (node.conv_fdl_head + 1) % tail_parts;
    for (0..2) |ch| {
        const dst = fdl + (node.conv_fdl_head * 2 + ch) * wa_conv_fft * 2;
        for (0..wa_conv_fft * 2) |i| dst[i] = 0;
        for (0..wa_conv_block) |i| dst[i * 2] = input[i * 2 + ch];
        waConvFft(dst, false);
    }
    for (0..2) |ch| {
        const y = scratch + ch * wa_conv_fft * 2;
        for (0..wa_conv_fft * 2) |i| y[i] = 0;
        for (1..node.conv_parts) |k| {
            const slot = (node.conv_fdl_head + tail_parts - (k - 1) % tail_parts) % tail_parts;
            for (0..2) |in_ch| {
                const m = if (node.conv_maps == 4) in_ch * 2 + ch else ch;
                if (node.conv_maps != 4 and in_ch != ch) continue;
                const x = fdl + (slot * 2 + in_ch) * wa_conv_fft * 2;
                const hh = h + ((k - 1) * node.conv_maps + m) * wa_conv_fft * 2;
                for (0..wa_conv_fft) |i| {
                    y[i * 2] += x[i * 2] * hh[i * 2] - x[i * 2 + 1] * hh[i * 2 + 1];
                    y[i * 2 + 1] += x[i * 2] * hh[i * 2 + 1] + x[i * 2 + 1] * hh[i * 2];
                }
            }
        }
        waConvFft(y, true);
        for (0..wa_conv_block) |i| {
            tail[ch * wa_conv_block + i] = y[i * 2] + tail[(2 + ch) * wa_conv_block + i];
            tail[(2 + ch) * wa_conv_block + i] = y[(wa_conv_block + i) * 2];
        }
    }
}
fn waHistoryPush(node: *WaNode, sample: [2]f32) void {
    const history = node.history orelse return;
    if (node.history_cap == 0) return;
    history[node.history_write * 2] = sample[0];
    history[node.history_write * 2 + 1] = sample[1];
    node.history_write = (node.history_write + 1) % node.history_cap;
    if (node.history_len < node.history_cap) node.history_len += 1;
}
fn waHistoryAt(node: *WaNode, age: usize) [2]f32 {
    const history = node.history orelse return .{ 0, 0 };
    if (node.history_cap == 0 or age >= node.history_len) return .{ 0, 0 };
    const idx = (node.history_write + node.history_cap - 1 - (age % node.history_cap)) % node.history_cap;
    return .{ history[idx * 2], history[idx * 2 + 1] };
}
fn waQueuePush(queue: *?[*]f32, len: *usize, cap: *usize, sample: [2]f32) bool {
    if (!waEnsure(f32, queue, len.* + 2, cap)) return false;
    const items = queue.* orelse return false;
    items[len.*] = sample[0];
    items[len.* + 1] = sample[1];
    len.* += 2;
    return true;
}
fn waSourceActive(ctx: *WaContext, node: *WaNode) bool {
    const time = waContextTime(ctx);
    if (!node.started or time < node.start_time) return false;
    if (time >= node.stop_time) {
        node.ended = true;
        return false;
    }
    if (node.source_duration > 0 and time >= node.start_time + node.source_duration) {
        node.ended = true;
        return false;
    }
    return true;
}
fn waOscillatorSample(ctx: *WaContext, node: *WaNode) [2]f32 {
    if (!waSourceActive(ctx, node)) return .{ 0, 0 };
    const freq = waParamValue(ctx, node, 0) * pow(2.0, waParamValue(ctx, node, 1) / 1200.0);
    const phase = node.phase - floor(node.phase);
    var value: f64 = 0;
    switch (node.osc_type) {
        0 => value = sin(2.0 * 3.141592653589793 * phase),
        1 => value = if (phase < 0.5) 1 else -1,
        2 => value = 2.0 * phase - 1.0,
        3 => value = if (phase < 0.5) 4.0 * phase - 1.0 else 3.0 - 4.0 * phase,
        4 => {
            if (node.periodic_real != null and node.periodic_imag != null) {
                const real = node.periodic_real.?;
                const imag = node.periodic_imag.?;
                for (1..node.periodic_len) |k| {
                    const angle = 2.0 * 3.141592653589793 * @as(f64, @floatFromInt(k)) * phase;
                    value += real[k] * cos(angle) + imag[k] * sin(angle);
                }
                if (node.periodic_normalize and node.periodic_peak > 1) value /= node.periodic_peak;
            }
        },
        else => {},
    }
    node.phase += freq / @as(f64, @floatFromInt(ctx.sample_rate));
    const sample: f32 = @floatCast(waClamp(value, -1, 1));
    return .{ sample, sample };
}
fn waBufferSample(ctx: *WaContext, node: *WaNode) [2]f32 {
    if (!waSourceActive(ctx, node)) return .{ 0, 0 };
    const buffer = node.buffer orelse {
        node.ended = true;
        return .{ 0, 0 };
    };
    if (!buffer.alive) {
        node.ended = true;
        return .{ 0, 0 };
    }
    const pcm = buffer.pcm;
    const samples = pcm.samples orelse {
        node.ended = true;
        return .{ 0, 0 };
    };
    if (pcm.frames == 0 or pcm.channels <= 0 or pcm.sample_rate <= 0) {
        node.ended = true;
        return .{ 0, 0 };
    }
    const duration = @as(f64, @floatFromInt(pcm.frames)) / @as(f64, @floatFromInt(pcm.sample_rate));
    const loop_start = waClamp(node.loop_start, 0, duration);
    const loop_end = if (node.loop_end > loop_start and node.loop_end <= duration) node.loop_end else duration;
    const start_frame = loop_start * @as(f64, @floatFromInt(pcm.sample_rate));
    const end_frame = loop_end * @as(f64, @floatFromInt(pcm.sample_rate));
    if (node.buffer_pos >= end_frame) {
        if (node.loop and end_frame > start_frame) {
            node.buffer_pos = start_frame + @mod(node.buffer_pos - start_frame, end_frame - start_frame);
        } else {
            node.ended = true;
            return .{ 0, 0 };
        }
    }
    const idx: usize = @intFromFloat(waClamp(node.buffer_pos, 0, @floatFromInt(pcm.frames - 1)));
    const frac = waClamp(node.buffer_pos - @as(f64, @floatFromInt(idx)), 0, 1);
    const next_idx = if (idx + 1 < pcm.frames) idx + 1 else if (node.loop) @as(usize, @intFromFloat(start_frame)) else idx;
    const channels: usize = @intCast(pcm.channels);
    var out: [2]f32 = .{ 0, 0 };
    for (0..2) |ch| {
        const src_ch = if (ch < channels) ch else channels - 1;
        const a = samples[idx * channels + src_ch];
        const b = samples[next_idx * channels + src_ch];
        out[ch] = @floatCast(@as(f64, a) + (@as(f64, b) - @as(f64, a)) * frac);
    }
    const rate = waParamValue(ctx, node, 0) * pow(2.0, waParamValue(ctx, node, 1) / 1200.0);
    node.buffer_pos += waClamp(rate, -16, 16) * @as(f64, @floatFromInt(pcm.sample_rate)) / @as(f64, @floatFromInt(ctx.sample_rate));
    if (node.buffer_pos < 0) node.buffer_pos = 0;
    return out;
}
fn waNodeInput(ctx: *WaContext, node: *WaNode) [2]f32 {
    var sum: [2]f64 = .{ 0, 0 };
    const edges = ctx.edges orelse return .{ 0, 0 };
    const use_adj = ctx.adj_version == ctx.edge_version and ctx.adj_node_len == ctx.node_len and ctx.adj_offsets != null and ctx.adj_edges != null and node.id >= 1 and node.id <= ctx.node_len;
    const range_len: usize = if (use_adj) ctx.adj_offsets.?[node.id] - ctx.adj_offsets.?[node.id - 1] else ctx.edge_len;
    for (0..range_len) |ri| {
        const edge = if (use_adj) edges[ctx.adj_edges.?[ctx.adj_offsets.?[node.id - 1] + ri]] else edges[ri];
        if (!use_adj and edge.dst != node.id) continue;
        const src = waNodeById(ctx, edge.src) orelse continue;
        const sample = waNodeSample(ctx, src);
        if (src.kind == 10) {
            const ch: usize = if (edge.src_output == 1) 1 else 0;
            const value = @as(f64, sample[ch]);
            if (node.kind == 9) {
                if (edge.dst_input >= 0 and edge.dst_input < 2) sum[@intCast(edge.dst_input)] += value;
            } else {
                sum[0] += value;
                sum[1] += value;
            }
        } else if (node.kind == 9) {
            const value = (@as(f64, sample[0]) + @as(f64, sample[1])) * 0.5;
            if (edge.dst_input >= 0 and edge.dst_input < 2) sum[@intCast(edge.dst_input)] += value;
        } else {
            sum[0] += sample[0];
            sum[1] += sample[1];
        }
    }
    return .{ @floatCast(sum[0]), @floatCast(sum[1]) };
}
fn waNodeSample(ctx: *WaContext, node: *WaNode) [2]f32 {
    const frame_key = ctx.current_frame + 1;
    if (node.cached_frame == frame_key) return node.cached;
    if (node.computing) return .{ 0, 0 };
    node.computing = true;
    var out: [2]f32 = .{ 0, 0 };
    switch (node.kind) {
        2 => out = waOscillatorSample(ctx, node),
        3 => out = waBufferSample(ctx, node),
        14 => {
            if (waSourceActive(ctx, node)) {
                const value: f32 = @floatCast(waParamValue(ctx, node, 0));
                out = .{ value, value };
            }
        },
        16 => {
            if (node.queue != null and node.queue_read + 1 < node.queue_len) {
                const queue = node.queue.?;
                out = .{ queue[node.queue_read], queue[node.queue_read + 1] };
                node.queue_read += 2;
                if (node.queue_read >= node.queue_len) {
                    node.queue_len = 0;
                    node.queue_read = 0;
                }
            }
        },
        else => {
            const input = waNodeInput(ctx, node);
            switch (node.kind) {
                0, 9, 10 => out = input,
                1 => {
                    const gain: f32 = @floatCast(waParamValue(ctx, node, 0));
                    out = .{ input[0] * gain, input[1] * gain };
                },
                4 => {
                    const clean: [2]f32 = .{
                        if (input[0] == input[0] and input[0] < 1.0e30 and input[0] > -1.0e30) input[0] else 0,
                        if (input[1] == input[1] and input[1] < 1.0e30 and input[1] > -1.0e30) input[1] else 0,
                    };
                    waHistoryPush(node, clean);
                    out = input;
                },
                5 => {
                    const coeff = waBiquadCoefficients(ctx, node);
                    for (0..2) |ch| {
                        const x = @as(f64, input[ch]);
                        const y = coeff[0] * x + coeff[1] * node.biquad_x1[ch] + coeff[2] * node.biquad_x2[ch] - coeff[3] * node.biquad_y1[ch] - coeff[4] * node.biquad_y2[ch];
                        node.biquad_x2[ch] = node.biquad_x1[ch];
                        node.biquad_x1[ch] = x;
                        node.biquad_y2[ch] = node.biquad_y1[ch];
                        node.biquad_y1[ch] = y;
                        out[ch] = @floatCast(y);
                    }
                },
                6 => {
                    const ring = node.delay_ring orelse {
                        out = input;
                        node.cached_frame = frame_key;
                        node.cached = out;
                        node.computing = false;
                        return out;
                    };
                    const delay_frames = waClamp(waParamValue(ctx, node, 0), 0, node.max_delay) * @as(f64, @floatFromInt(ctx.sample_rate));
                    const whole: usize = @intFromFloat(delay_frames);
                    const frac = delay_frames - @as(f64, @floatFromInt(whole));
                    for (0..2) |ch| {
                        const idx0 = (node.delay_write + node.delay_cap - (whole % node.delay_cap)) % node.delay_cap;
                        const idx1 = (node.delay_write + node.delay_cap - ((whole + 1) % node.delay_cap)) % node.delay_cap;
                        const a = @as(f64, ring[idx0 * 2 + ch]);
                        const b = @as(f64, ring[idx1 * 2 + ch]);
                        out[ch] = @floatCast(a + (b - a) * frac);
                    }
                    ring[node.delay_write * 2] = input[0];
                    ring[node.delay_write * 2 + 1] = input[1];
                    node.delay_write = (node.delay_write + 1) % node.delay_cap;
                },
                7 => {
                    const peak = @max(fabs(@as(f64, input[0])), fabs(@as(f64, input[1])));
                    const attack = waClamp(waParamValue(ctx, node, 3), 0, 1);
                    const release = waClamp(waParamValue(ctx, node, 4), 0, 1);
                    const coeff = if (peak > node.envelope)
                        waExp(-1.0 / @max(attack * @as(f64, @floatFromInt(ctx.sample_rate)), 1.0))
                    else
                        waExp(-1.0 / @max(release * @as(f64, @floatFromInt(ctx.sample_rate)), 1.0));
                    node.envelope = coeff * node.envelope + (1.0 - coeff) * peak;
                    const level_db = 20.0 * waLog(@max(node.envelope, 1.0e-12)) / waLog(10.0);
                    const threshold = waParamValue(ctx, node, 0);
                    const knee = @max(waParamValue(ctx, node, 1), 0.001);
                    const ratio = @max(waParamValue(ctx, node, 2), 1.0);
                    var gain_db: f64 = 0;
                    if (level_db > threshold + knee * 0.5) {
                        gain_db = (threshold + (level_db - threshold) / ratio) - level_db;
                    } else if (level_db > threshold - knee * 0.5) {
                        const x = level_db - threshold + knee * 0.5;
                        gain_db = (1.0 / ratio - 1.0) * x * x / (2.0 * knee);
                    }
                    node.reduction = gain_db;
                    const gain: f32 = @floatCast(pow(10.0, gain_db / 20.0));
                    out = .{ input[0] * gain, input[1] * gain };
                },
                8 => {
                    const clean_input: [2]f32 = .{
                        if (input[0] == input[0] and input[0] < 1.0e30 and input[0] > -1.0e30) input[0] else 0,
                        if (input[1] == input[1] and input[1] < 1.0e30 and input[1] > -1.0e30) input[1] else 0,
                    };
                    if (node.conv_has_frame and frame_key != node.conv_last_frame + 1) {
                        node.history_len = 0;
                        node.history_write = 0;
                        node.conv_pos = 0;
                        node.conv_fdl_head = 0;
                        if (node.conv_fdl) |fdl| {
                            const fdl_len = if (node.conv_parts > 1) (node.conv_parts - 1) * 2 * wa_conv_fft * 2 else 0;
                            for (0..fdl_len) |i| fdl[i] = 0;
                        }
                        if (node.conv_tail) |tail| {
                            for (0..wa_conv_block * 4) |i| tail[i] = 0;
                        }
                        if (node.conv_in) |conv_in| {
                            for (0..wa_conv_block * 2) |i| conv_in[i] = 0;
                        }
                    }
                    node.conv_last_frame = frame_key;
                    node.conv_has_frame = true;
                    waHistoryPush(node, clean_input);
                    if (node.buffer) |buffer| {
                        const pcm = buffer.pcm;
                        if (buffer.alive and pcm.samples != null and pcm.frames > 0 and pcm.channels > 0) {
                            const samples = pcm.samples.?;
                            const channels: usize = @intCast(pcm.channels);
                            if (frame_key % 512 == 0) {
                                const total_s = pcm.frames * channels;
                                const step = if (total_s > 4096) total_s / 4096 else 1;
                                var csum: u64 = 1469598103934665603;
                                var ci: usize = 0;
                                while (ci < total_s) : (ci += step) {
                                    var bits: u32 = @bitCast(samples[ci]);
                                    if (samples[ci] == 0) bits = 0;
                                    csum ^= @as(u64, bits) + @as(u64, @intCast(ci));
                                    csum *%= 1099511628211;
                                }
                                csum ^= @as(u64, @intCast(pcm.frames)) *% 1099511628211 ^ @as(u64, @intCast(channels));
                                if (node.conv_checksum_valid and node.conv_checksum_buffer == buffer and node.conv_checksum_version == buffer.version and csum != node.conv_checksum) {
                                    node.convolver_energy_buffer = null;
                                    node.convolver_energy_normalize = false;
                                    waConvFree(node);
                                    node.history_len = 0;
                                    node.history_write = 0;
                                    node.conv_pos = 0;
                                    node.conv_fdl_head = 0;
                                }
                                node.conv_checksum = csum;
                                node.conv_checksum_valid = true;
                                node.conv_checksum_buffer = buffer;
                                node.conv_checksum_version = buffer.version;
                            }
                            var taps = @min(pcm.frames, node.history_len);
                            var energy: f64 = 1;
                            if (node.convolver_normalize_active) {
                                if (node.convolver_energy_buffer == buffer and node.convolver_energy_version == buffer.version and node.convolver_energy_frames == pcm.frames and node.convolver_energy_channels == pcm.channels and node.convolver_energy_normalize) {
                                    energy = node.convolver_energy;
                                } else {
                                    var sum_sq: f64 = 0;
                                    for (0..pcm.frames) |i| {
                                        for (0..channels) |ch| {
                                            const v = @as(f64, samples[i * channels + ch]);
                                            if (v == v and v < 1.0e30 and v > -1.0e30) sum_sq += v * v;
                                        }
                                    }
                                    const denom = @as(f64, @floatFromInt(channels)) * @as(f64, @floatFromInt(pcm.frames));
                                    var power = sqrt(sum_sq / denom);
                                    if (!(power == power) or power > 1.0e30 or power < 0.000125) power = 0.000125;
                                    const sr: f64 = if (pcm.sample_rate >= 8000 and pcm.sample_rate <= 192000) @floatFromInt(pcm.sample_rate) else 44100;
                                    var scale: f64 = 0.00125 * (44100.0 / sr) / power;
                                    if (channels == 4) scale *= 0.5;
                                    energy = if (scale > 0 and scale < 1.0e30) 1.0 / scale else 1;
                                    node.convolver_energy = energy;
                                    node.convolver_energy_buffer = buffer;
                                    node.convolver_energy_frames = pcm.frames;
                                    node.convolver_energy_channels = pcm.channels;
                                    node.convolver_energy_normalize = true;
                                    node.convolver_energy_version = buffer.version;
                                }
                            }
                            const use_fft = waConvEnsure(ctx, node, buffer, pcm, energy);
                            if (use_fft) taps = @min(taps, wa_conv_block) else taps = @min(taps, 16384);
                            var acc: [2]f64 = .{ 0, 0 };
                            if (node.history) |history| {
                                const cap = node.history_cap;
                                var tap: usize = 0;
                                while (tap < taps) {
                                    const back = tap % cap;
                                    const start_idx = (node.history_write + cap - 1 - back) % cap;
                                    const run = @min(taps - tap, start_idx + 1);
                                    for (0..run) |j| {
                                        const idx = start_idx - j;
                                        const t = tap + j;
                                        if (channels >= 4) {
                                            for (0..2) |out_ch| {
                                                for (0..2) |in_ch| {
                                                    const ir_v = samples[t * channels + in_ch * 2 + out_ch];
                                                    if (ir_v == ir_v and ir_v < 1.0e30 and ir_v > -1.0e30) acc[out_ch] += @as(f64, history[idx * 2 + in_ch]) * @as(f64, ir_v);
                                                }
                                            }
                                        } else {
                                            for (0..2) |ch| {
                                                const src_ch = if (ch < channels) ch else channels - 1;
                                                const ir_v = samples[t * channels + src_ch];
                                                if (ir_v == ir_v and ir_v < 1.0e30 and ir_v > -1.0e30) acc[ch] += @as(f64, history[idx * 2 + ch]) * @as(f64, ir_v);
                                            }
                                        }
                                    }
                                    tap += run;
                                }
                            }
                            if (use_fft) {
                                const tail = node.conv_tail.?;
                                acc[0] = acc[0] / energy + tail[node.conv_pos];
                                acc[1] = acc[1] / energy + tail[wa_conv_block + node.conv_pos];
                                const conv_in = node.conv_in.?;
                                conv_in[node.conv_pos * 2] = clean_input[0];
                                conv_in[node.conv_pos * 2 + 1] = clean_input[1];
                                node.conv_pos += 1;
                                if (node.conv_pos >= wa_conv_block) {
                                    node.conv_pos = 0;
                                    waConvAdvance(node);
                                }
                                out = .{ @floatCast(acc[0]), @floatCast(acc[1]) };
                            } else {
                                out = .{ @floatCast(acc[0] / energy), @floatCast(acc[1] / energy) };
                            }
                        }
                    }
                },
                11 => {
                    const pan = waClamp(waParamValue(ctx, node, 0), -1, 1);
                    const angle = (pan + 1.0) * 3.141592653589793 * 0.25;
                    const mono = (@as(f64, input[0]) + @as(f64, input[1])) * 0.5;
                    out = .{ @floatCast(mono * cos(angle) * 1.4142135623730951), @floatCast(mono * sin(angle) * 1.4142135623730951) };
                },
                12 => {
                    const listener_x = waParamEval(&ctx.listener[0], waContextTime(ctx));
                    const listener_y = waParamEval(&ctx.listener[1], waContextTime(ctx));
                    const listener_z = waParamEval(&ctx.listener[2], waContextTime(ctx));
                    const dx = waParamValue(ctx, node, 0) - listener_x;
                    const dy = waParamValue(ctx, node, 1) - listener_y;
                    const dz = waParamValue(ctx, node, 2) - listener_z;
                    const distance = sqrt(dx * dx + dy * dy + dz * dz);
                    var gain: f64 = 1;
                    if (node.distance_model == 0) {
                        gain = node.ref_distance / @max(node.ref_distance + node.rolloff * (@max(distance, node.ref_distance) - node.ref_distance), 0.000001);
                    } else if (node.distance_model == 1) {
                        gain = 1.0 - node.rolloff * (@max(distance, node.ref_distance) - node.ref_distance) / @max(node.max_distance - node.ref_distance, 0.000001);
                    } else {
                        gain = pow(@max(distance, node.ref_distance) / node.ref_distance, -node.rolloff);
                    }
                    gain = waClamp(gain, 0, 1);
                    const orientation_x = waParamValue(ctx, node, 3);
                    const orientation_y = waParamValue(ctx, node, 4);
                    const orientation_z = waParamValue(ctx, node, 5);
                    const orientation_len = sqrt(orientation_x * orientation_x + orientation_y * orientation_y + orientation_z * orientation_z);
                    if (orientation_len > 0 and distance > 0 and node.cone_inner < 360) {
                        const dot = (-dx * orientation_x - dy * orientation_y - dz * orientation_z) / (distance * orientation_len);
                        const angle = waAtan2(sqrt(@max(1.0 - dot * dot, 0)), dot) * 180.0 / 3.141592653589793;
                        if (angle > node.cone_outer) {
                            gain *= node.cone_outer_gain;
                        } else if (angle > node.cone_inner) {
                            const frac = (angle - node.cone_inner) / @max(node.cone_outer - node.cone_inner, 0.000001);
                            gain *= 1.0 + (node.cone_outer_gain - 1.0) * frac;
                        }
                    }
                    const forward_x = waParamEval(&ctx.listener[3], waContextTime(ctx));
                    const forward_z = waParamEval(&ctx.listener[5], waContextTime(ctx));
                    const right_x = -forward_z;
                    const right_z = forward_x;
                    const right_len = sqrt(right_x * right_x + right_z * right_z);
                    var pan: f64 = 0;
                    if (distance > 0 and right_len > 0) pan = waClamp((dx * right_x + dz * right_z) / (distance * right_len), -1, 1);
                    if (node.panner_model == 1) pan = waTanh(pan * 1.5);
                    const angle = (pan + 1.0) * 3.141592653589793 * 0.25;
                    const mono = (@as(f64, input[0]) + @as(f64, input[1])) * 0.5;
                    out = .{ @floatCast(mono * gain * cos(angle) * 1.4142135623730951), @floatCast(mono * gain * sin(angle) * 1.4142135623730951) };
                },
                13 => {
                    if (node.curve != null and node.curve_len > 0) {
                        const curve = node.curve.?;
                        for (0..2) |ch| {
                            const x = waClamp(@as(f64, input[ch]), -1, 1);
                            const pos = (x + 1.0) * 0.5 * @as(f64, @floatFromInt(node.curve_len - 1));
                            const idx: usize = @intFromFloat(pos);
                            if (idx + 1 >= node.curve_len) {
                                out[ch] = curve[node.curve_len - 1];
                            } else {
                                const frac = pos - @as(f64, @floatFromInt(idx));
                                out[ch] = @floatCast(@as(f64, curve[idx]) + (@as(f64, curve[idx + 1]) - @as(f64, curve[idx])) * frac);
                            }
                        }
                    } else out = input;
                },
                15 => {
                    if (node.iir_feedforward != null and node.iir_feedback != null and node.iir_len > 0) {
                        const ff = node.iir_feedforward.?;
                        const fb = node.iir_feedback.?;
                        for (0..2) |ch| {
                            var y = ff[0] * @as(f64, input[ch]);
                            for (1..node.iir_len) |k| {
                                y += ff[k] * node.iir_x[k - 1][ch];
                                y -= fb[k] * node.iir_y[k - 1][ch];
                            }
                            out[ch] = @floatCast(y);
                        }
                        var k = node.iir_len - 1;
                        while (k > 0) : (k -= 1) {
                            node.iir_x[k][0] = node.iir_x[k - 1][0];
                            node.iir_x[k][1] = node.iir_x[k - 1][1];
                            node.iir_y[k][0] = node.iir_y[k - 1][0];
                            node.iir_y[k][1] = node.iir_y[k - 1][1];
                        }
                        node.iir_x[0] = .{ input[0], input[1] };
                        node.iir_y[0] = .{ out[0], out[1] };
                    }
                },
                17 => {
                    _ = waQueuePush(&node.capture, &node.capture_len, &node.capture_cap, input);
                    if (node.capture_len > node.script_buffer_size * 8) {
                        const drop = node.script_buffer_size * 2;
                        _ = c.memmove(@ptrCast(node.capture.?), @ptrCast(node.capture.? + drop), (node.capture_len - drop) * @sizeOf(f32));
                        node.capture_len -= drop;
                    }
                    if (node.queue != null and node.queue_read + 1 < node.queue_len) {
                        const queue = node.queue.?;
                        out = .{ queue[node.queue_read], queue[node.queue_read + 1] };
                        node.queue_read += 2;
                        if (node.queue_read >= node.queue_len) {
                            node.queue_len = 0;
                            node.queue_read = 0;
                        }
                    }
                },
                18 => {
                    _ = waQueuePush(&node.capture, &node.capture_len, &node.capture_cap, input);
                    if (node.capture_len > 262144) {
                        const drop: usize = 131072;
                        _ = c.memmove(@ptrCast(node.capture.?), @ptrCast(node.capture.? + drop), (node.capture_len - drop) * @sizeOf(f32));
                        node.capture_len -= drop;
                    }
                    out = input;
                },
                else => out = input,
            }
        },
    }
    node.computing = false;
    node.cached_frame = frame_key;
    node.cached = out;
    return out;
}
export fn if_wa_render(ctx: ?*WaContext, out: ?[*]f32, frames: usize, channels: c_int) callconv(.c) usize {
    const cctx = ctx orelse return 0;
    if (!cctx.alive) return 0;
    const dst = out orelse return 0;
    if (channels <= 0 or channels > 2) return 0;
    if (frames > 67108864) return 0;
    const oc: usize = @intCast(channels);
    for (0..frames * oc) |i| dst[i] = 0;
    if (cctx.state != 1) return 0;
    const destination = waNodeById(cctx, cctx.destination_id) orelse return 0;
    waBuildAdjacency(cctx);
    for (0..frames) |frame| {
        const sample = waNodeSample(cctx, destination);
        for (0..oc) |ch| {
            dst[frame * oc + ch] = if (ch < 2) sample[ch] else sample[1];
        }
        cctx.current_frame += 1;
    }
    if (frames > 0) waBytesInvalidate(cctx);
    return frames;
}
export fn if_wa_render_offline(ctx: ?*WaContext, channels: c_int, frames: usize, out_buffer: ?*?*WaBuffer) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const out = out_buffer orelse return abi.ERR_INVALID;
    out.* = null;
    if (channels <= 0 or channels > 2) return abi.ERR_INVALID;
    const buffer = if_wa_buffer_create(channels, frames, cctx.sample_rate) orelse return abi.ERR_OOM;
    const previous_state = cctx.state;
    cctx.state = 1;
    const chunk_frames: usize = 4096;
    const raw = c.malloc(chunk_frames * @as(usize, @intCast(channels)) * @sizeOf(f32)) orelse {
        if_wa_buffer_destroy(buffer);
        cctx.state = previous_state;
        return abi.ERR_OOM;
    };
    const chunk: [*]f32 = @ptrCast(@alignCast(raw));
    var done: usize = 0;
    while (done < frames) {
        const count = @min(chunk_frames, frames - done);
        _ = if_wa_render(cctx, chunk, count, channels);
        const samples = buffer.pcm.samples orelse break;
        _ = c.memcpy(@ptrCast(samples + done * @as(usize, @intCast(channels))), @ptrCast(chunk), count * @as(usize, @intCast(channels)) * @sizeOf(f32));
        done += count;
    }
    c.free(raw);
    cctx.state = 2;
    out.* = buffer;
    return abi.OK;
}
const wa_host_rate: c_int = 48000;
const wa_host_ring_frames: usize = 32768;
var wa_host_ring: [wa_host_ring_frames * 2]f32 = @splat(0);
var wa_host_total: u64 = 0;
var wa_host_lock: abi.SpinLock = .{};
var wa_host_registry: [32]?*WaContext = @splat(null);

fn waHostRegister(ctx: *WaContext) void {
    wa_host_lock.lock();
    defer wa_host_lock.unlock();
    var empty: ?usize = null;
    var closed: ?usize = null;
    for (wa_host_registry, 0..) |entry, i| {
        if (entry == ctx) return;
        if (entry == null and empty == null) empty = i;
        if (entry != null and (!entry.?.alive or entry.?.state == 2) and closed == null) closed = i;
    }
    if (empty orelse closed) |i| wa_host_registry[i] = ctx;
}

fn waHostUnregister(ctx: *WaContext) void {
    wa_host_lock.lock();
    defer wa_host_lock.unlock();
    for (wa_host_registry, 0..) |entry, i| {
        if (entry == ctx) wa_host_registry[i] = null;
    }
}

export fn if_wa_host_audio_tick(dt_s: f64) callconv(.c) usize {
    if (!(dt_s > 0)) return 0;
    const clamped = if (dt_s > 1) 1 else dt_s;
    const host_frames: usize = @intFromFloat(floor(clamped * 48000 + 0.5));
    if (host_frames == 0) return 0;
    const mix_raw = c.calloc(host_frames * 2, @sizeOf(f32)) orelse return 0;
    defer c.free(mix_raw);
    const mix: [*]f32 = @ptrCast(@alignCast(mix_raw));
    wa_host_lock.lock();
    defer wa_host_lock.unlock();
    for (wa_host_registry, 0..) |entry, i| {
        const ctx = entry orelse continue;
        if (!ctx.alive or ctx.state == 2) {
            wa_host_registry[i] = null;
            continue;
        }
        if (ctx.state != 1 or ctx.offline) continue;
        const src_frames_f = floor(@as(f64, @floatFromInt(host_frames)) * @as(f64, @floatFromInt(ctx.sample_rate)) / 48000 + 0.5);
        const src_frames: usize = if (src_frames_f < 1) 1 else @intFromFloat(src_frames_f);
        const scratch_raw = c.calloc(src_frames * 2, @sizeOf(f32)) orelse continue;
        const scratch: [*]f32 = @ptrCast(@alignCast(scratch_raw));
        const rendered = if_wa_render(ctx, scratch, src_frames, 2);
        if (rendered > 0) {
            for (0..host_frames) |f| {
                const pos = @as(f64, @floatFromInt(f)) * @as(f64, @floatFromInt(rendered)) / @as(f64, @floatFromInt(host_frames));
                const idx: usize = @intFromFloat(floor(pos));
                const frac: f32 = @floatCast(pos - floor(pos));
                const next = if (idx + 1 < rendered) idx + 1 else idx;
                for (0..2) |ch| {
                    mix[f * 2 + ch] += scratch[idx * 2 + ch] * (1 - frac) + scratch[next * 2 + ch] * frac;
                }
            }
        }
        c.free(scratch_raw);
    }
    for (0..host_frames) |f| {
        const slot: usize = @intCast((wa_host_total + f) % wa_host_ring_frames);
        for (0..2) |ch| {
            var v = mix[f * 2 + ch];
            if (v != v) v = 0;
            if (v > 1) v = 1;
            if (v < -1) v = -1;
            wa_host_ring[slot * 2 + ch] = v;
        }
    }
    wa_host_total += host_frames;
    return host_frames;
}

fn waHostOldest() u64 {
    return wa_host_total - @min(wa_host_total, @as(u64, wa_host_ring_frames));
}

export fn if_wa_host_audio_info(out_rate: ?*c_int, out_channels: ?*c_int, out_frames: ?*usize) callconv(.c) c_int {
    wa_host_lock.lock();
    defer wa_host_lock.unlock();
    if (out_rate) |o| o.* = wa_host_rate;
    if (out_channels) |o| o.* = 2;
    if (out_frames) |o| o.* = @intCast(@min(wa_host_total, @as(u64, wa_host_ring_frames)));
    return abi.OK;
}

export fn if_wa_host_audio_copy(from_frame: usize, out: ?[*]f32, cap_frames: usize) callconv(.c) usize {
    const dst = out orelse return 0;
    wa_host_lock.lock();
    defer wa_host_lock.unlock();
    const from: u64 = from_frame;
    if (from < waHostOldest() or from >= wa_host_total) return 0;
    const count: usize = @intCast(@min(@as(u64, cap_frames), wa_host_total - from));
    for (0..count) |i| {
        const slot: usize = @intCast((from + i) % wa_host_ring_frames);
        dst[i * 2] = wa_host_ring[slot * 2];
        dst[i * 2 + 1] = wa_host_ring[slot * 2 + 1];
    }
    return count;
}

export fn if_wa_host_audio_cursor(out_offset: ?*usize, out_gain: ?*f64) callconv(.c) c_int {
    wa_host_lock.lock();
    defer wa_host_lock.unlock();
    if (out_offset) |o| o.* = @intCast(@min(waHostOldest(), @as(u64, @intCast(~@as(usize, 0)))));
    if (out_gain) |o| o.* = 1;
    return abi.OK;
}

export fn if_wa_node_push_pcm(ctx: ?*WaContext, node_id: u32, data: ?[*]const f32, frames: usize, channels: c_int) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    const src = data orelse return abi.ERR_INVALID;
    if ((node.kind != 16 and node.kind != 17) or channels <= 0 or channels > 32 or frames > 4194304) return abi.ERR_INVALID;
    if (channels > 2) return abi.ERR_UNSUPPORTED;
    if (frames > 524288 or node.queue_len - @min(node.queue_len, node.queue_read) > 1048576 - frames * 2) return abi.ERR_OOM;
    if (waContextBytes(cctx) > 536870912 - frames * @sizeOf(f32) * 2) return abi.ERR_OOM;
    if (node.queue_read > 0) {
        if (node.queue_len > node.queue_read) {
            _ = c.memmove(@ptrCast(node.queue.?), @ptrCast(node.queue.? + node.queue_read), (node.queue_len - node.queue_read) * @sizeOf(f32));
            node.queue_len -= node.queue_read;
        } else node.queue_len = 0;
        node.queue_read = 0;
    }
    if (frames > 0 and !waEnsure(f32, &node.queue, node.queue_len + frames * 2, &node.queue_cap)) return abi.ERR_OOM;
    for (0..frames) |frame| {
        const left = src[frame * @as(usize, @intCast(channels))];
        const right = if (channels > 1) src[frame * @as(usize, @intCast(channels)) + 1] else left;
        if (!waQueuePush(&node.queue, &node.queue_len, &node.queue_cap, .{ left, right })) return abi.ERR_OOM;
    }
    waBytesInvalidate(cctx);
    return abi.OK;
}
export fn if_wa_node_read_capture(ctx: ?*WaContext, node_id: u32, out: ?[*]f32, frames: usize, channels: c_int) callconv(.c) usize {
    const cctx = ctx orelse return 0;
    if (!cctx.alive) return 0;
    const node = waNodeById(cctx, node_id) orelse return 0;
    const dst = out orelse return 0;
    if ((node.kind != 17 and node.kind != 18) or channels <= 0 or channels > 2) return 0;
    const available = node.capture_len / 2;
    const count = @min(frames, available);
    const capture = node.capture orelse return 0;
    for (0..count) |frame| {
        for (0..@as(usize, @intCast(channels))) |ch| {
            dst[frame * @as(usize, @intCast(channels)) + ch] = capture[frame * 2 + @min(ch, 1)];
        }
    }
    const consumed = count * 2;
    if (node.capture_len > consumed) {
        _ = c.memmove(@ptrCast(capture), @ptrCast(capture + consumed), (node.capture_len - consumed) * @sizeOf(f32));
    }
    node.capture_len -= consumed;
    return count;
}
export fn if_wa_node_capture_frames(ctx: ?*WaContext, node_id: u32) callconv(.c) usize {
    const cctx = ctx orelse return 0;
    if (!cctx.alive) return 0;
    const node = waNodeById(cctx, node_id) orelse return 0;
    return node.capture_len / 2;
}
fn waFft(re: [*]f64, im: [*]f64, n: usize) void {
    var j: usize = 0;
    for (1..n) |i| {
        var bit = n >> 1;
        while ((j & bit) != 0) {
            j ^= bit;
            bit >>= 1;
        }
        j ^= bit;
        if (i < j) {
            const tr = re[i];
            re[i] = re[j];
            re[j] = tr;
            const ti = im[i];
            im[i] = im[j];
            im[j] = ti;
        }
    }
    var len: usize = 2;
    while (len <= n) : (len *= 2) {
        const angle = -2.0 * 3.141592653589793 / @as(f64, @floatFromInt(len));
        const wr = cos(angle);
        const wi = sin(angle);
        var i: usize = 0;
        while (i < n) : (i += len) {
            var cwr: f64 = 1;
            var cwi: f64 = 0;
            for (0..len / 2) |k| {
                const ur = re[i + k];
                const ui = im[i + k];
                const vr = re[i + k + len / 2] * cwr - im[i + k + len / 2] * cwi;
                const vi = re[i + k + len / 2] * cwi + im[i + k + len / 2] * cwr;
                re[i + k] = ur + vr;
                im[i + k] = ui + vi;
                re[i + k + len / 2] = ur - vr;
                im[i + k + len / 2] = ui - vi;
                const next_wr = cwr * wr - cwi * wi;
                cwi = cwr * wi + cwi * wr;
                cwr = next_wr;
            }
        }
    }
}
export fn if_wa_analyser_frequency_data(ctx: ?*WaContext, node_id: u32, out: ?[*]f32, len: usize, byte_data: bool) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    const dst = out orelse return abi.ERR_INVALID;
    if (node.kind != 4) return abi.ERR_INVALID;
    if (len > 1048576) return abi.ERR_INVALID;
    const n = node.fft_size;
    if (node.smoothed_mag == null) return abi.ERR_OOM;
    const raw_re = c.calloc(n, @sizeOf(f64)) orelse return abi.ERR_OOM;
    const raw_im = c.calloc(n, @sizeOf(f64)) orelse {
        c.free(raw_re);
        return abi.ERR_OOM;
    };
    const re: [*]f64 = @ptrCast(@alignCast(raw_re));
    const im: [*]f64 = @ptrCast(@alignCast(raw_im));
    for (0..n) |i| {
        const age = n - 1 - i;
        const sample = waHistoryAt(node, age);
        const window = 0.42 - 0.5 * cos(2.0 * 3.141592653589793 * @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(n - 1))) + 0.08 * cos(4.0 * 3.141592653589793 * @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(n - 1)));
        re[i] = (@as(f64, sample[0]) + @as(f64, sample[1])) * 0.5 * window;
    }
    waFft(re, im, n);
    const bins = n / 2;
    const smoothed = node.smoothed_mag orelse return abi.ERR_OOM;
    for (0..@min(len, bins)) |i| {
        var magnitude = sqrt(re[i] * re[i] + im[i] * im[i]) / @as(f64, @floatFromInt(n));
        if (!(magnitude == magnitude) or magnitude > 1.0e30) magnitude = 0;
        if (!(smoothed[i] == smoothed[i]) or smoothed[i] > 1.0e30 or smoothed[i] < 0) smoothed[i] = 0;
        smoothed[i] = node.smoothing * smoothed[i] + (1.0 - node.smoothing) * magnitude;
        const db = 20.0 * waLog(@max(smoothed[i], 1.0e-12)) / waLog(10.0);
        if (byte_data) {
            dst[i] = @floatCast(waClamp((db - node.min_decibels) / (node.max_decibels - node.min_decibels), 0, 1) * 255.0);
        } else {
            dst[i] = @floatCast(db);
        }
    }
    for (@min(len, bins)..len) |i| dst[i] = if (byte_data) 0 else @floatCast(node.min_decibels);
    c.free(raw_re);
    c.free(raw_im);
    return abi.OK;
}
export fn if_wa_analyser_time_data(ctx: ?*WaContext, node_id: u32, out: ?[*]f32, len: usize, byte_data: bool) callconv(.c) c_int {
    const cctx = ctx orelse return abi.ERR_INVALID;
    if (!cctx.alive) return abi.ERR_INVALID;
    const node = waNodeById(cctx, node_id) orelse return abi.ERR_NOT_FOUND;
    const dst = out orelse return abi.ERR_INVALID;
    if (node.kind != 4) return abi.ERR_INVALID;
    if (len > 1048576) return abi.ERR_INVALID;
    for (0..len) |i| {
        const age = if (len > i + 1) len - 1 - i else 0;
        const sample = waHistoryAt(node, age);
        const value = (@as(f64, sample[0]) + @as(f64, sample[1])) * 0.5;
        dst[i] = if (byte_data) @floatCast(waClamp((value + 1.0) * 127.5, 0, 255)) else @floatCast(value);
    }
    return abi.OK;
}

const WaEbml = struct { id: u32, header_len: usize, size: u64, unknown: bool };
fn waEbmlRead(d: [*]const u8, len: usize, pos: usize, out: *WaEbml) bool {
    if (pos >= len) return false;
    const first = d[pos];
    if (first == 0) return false;
    var id_len: usize = 1;
    var mask: u8 = 0x80;
    while (mask != 0 and (first & mask) == 0) : (mask >>= 1) id_len += 1;
    if (id_len > 4 or pos + id_len > len) return false;
    var id: u32 = 0;
    for (0..id_len) |i| id = (id << 8) | d[pos + i];
    const spos = pos + id_len;
    if (spos >= len) return false;
    const sfirst = d[spos];
    if (sfirst == 0) return false;
    var size_len: usize = 1;
    mask = 0x80;
    while (mask != 0 and (sfirst & mask) == 0) : (mask >>= 1) size_len += 1;
    if (size_len > 8 or spos + size_len > len) return false;
    var size: u64 = sfirst & @as(u8, @intCast(@as(u16, 0xff) >> @intCast(size_len)));
    for (1..size_len) |i| size = (size << 8) | d[spos + i];
    const all_ones = (@as(u64, 1) << @intCast(7 * size_len)) - 1;
    out.* = .{ .id = id, .header_len = id_len + size_len, .size = size, .unknown = size == all_ones };
    return true;
}
fn waEbmlUint(d: [*]const u8, pos: usize, size: usize) u64 {
    var v: u64 = 0;
    for (0..size) |i| v = (v << 8) | d[pos + i];
    return v;
}
const WaWebmAudio = struct {
    track: u64 = 0,
    channels: c_int = 0,
    pre_skip: c_int = 0,
    gain_q8: c_int = 0,
    mapping_family: c_int = 0,
    is_opus: bool = false,
    found: bool = false,
};
fn waWebmScanTracks(d: [*]const u8, start: usize, end: usize, depth: u32, wa: *WaWebmAudio) void {
    if (depth > 6) return;
    var pos = start;
    while (pos < end) {
        var el: WaEbml = undefined;
        if (!waEbmlRead(d, end, pos, &el)) return;
        const body = pos + el.header_len;
        const el_end = if (el.unknown) end else @min(end, body + @as(usize, @intCast(@min(el.size, @as(u64, @intCast(end))))));
        if (el.id == 0x18538067 or el.id == 0x1654AE6B or el.id == 0xAE) {
            if (el.id == 0xAE) {
                var entry = WaWebmAudio{};
                waWebmScanTrackEntry(d, body, el_end, &entry);
                if (entry.found and entry.is_opus and !wa.found) wa.* = entry;
            } else {
                waWebmScanTracks(d, body, el_end, depth + 1, wa);
            }
        }
        if (el.unknown) return;
        pos = el_end;
    }
}
fn waWebmScanTrackEntry(d: [*]const u8, start: usize, end: usize, wa: *WaWebmAudio) void {
    var pos = start;
    var track_type: u64 = 0;
    while (pos < end) {
        var el: WaEbml = undefined;
        if (!waEbmlRead(d, end, pos, &el)) return;
        const body = pos + el.header_len;
        const size: usize = @intCast(@min(el.size, @as(u64, @intCast(end - body))));
        const el_end = body + size;
        switch (el.id) {
            0xD7 => wa.track = waEbmlUint(d, body, size),
            0x83 => track_type = waEbmlUint(d, body, size),
            0x86 => {
                if (size == 6 and c.memcmp(d + body, "A_OPUS", 6) == 0) wa.is_opus = true;
            },
            0x63A2 => {
                if (size >= 19 and c.memcmp(d + body, "OpusHead", 8) == 0) {
                    wa.channels = d[body + 9];
                    wa.mapping_family = d[body + 18];
                    wa.pre_skip = @as(c_int, d[body + 10]) | (@as(c_int, d[body + 11]) << 8);
                    wa.gain_q8 = @as(c_int, @as(i16, @bitCast(@as(u16, d[body + 16]) | (@as(u16, d[body + 17]) << 8))));
                }
            },
            0xE1 => {
                var p2 = body;
                while (p2 < el_end) {
                    var sub: WaEbml = undefined;
                    if (!waEbmlRead(d, el_end, p2, &sub)) break;
                    const sb = p2 + sub.header_len;
                    const ss: usize = @intCast(@min(sub.size, @as(u64, @intCast(el_end - sb))));
                    if (sub.id == 0x9F and wa.channels == 0) wa.channels = @intCast(waEbmlUint(d, sb, ss));
                    p2 = sb + ss;
                }
            },
            else => {},
        }
        pos = el_end;
    }
    wa.found = track_type == 2 and wa.track != 0;
    if (wa.channels < 1) wa.channels = 2;
}
const WaOpusSink = struct {
    st: CeltState,
    buf: [*]f32,
    cap_frames: usize,
    frames: usize,
    decoded: usize = 0,
    keep_from: usize = 0,
    keep_to: usize = ~@as(usize, 0),
    decode_from: usize = 0,
    out_channels: usize,
    gain: f32,
    failed: c_int = 0,
};
fn waOpusPacket(sink: *WaOpusSink, packet: [*]const u8, packet_len: usize) void {
    if (sink.failed != 0 or packet_len == 0) return;
    var pkt: OpusPacket = undefined;
    if (if_opus_parse_packet(packet, packet_len, &pkt) != abi.OK) {
        sink.failed = abi.ERR_PARSE;
        return;
    }
    if (pkt.config < 16) {
        sink.failed = abi.ERR_UNSUPPORTED;
        return;
    }
    const lm: usize = @intCast(pkt.config & 3);
    const end_band: usize = if (pkt.config < 20) 13 else if (pkt.config < 24) 17 else if (pkt.config < 28) 19 else 21;
    const frame_size: usize = @as(usize, 120) << @intCast(lm);
    const packet_frames = frame_size * @as(usize, @intCast(pkt.frame_count));
    if (sink.decoded + packet_frames <= sink.decode_from) {
        sink.decoded += packet_frames;
        return;
    }
    if (sink.keep_to != ~@as(usize, 0) and sink.decoded >= sink.keep_to) return;
    var off = pkt.header_length;
    var fi: usize = 0;
    while (fi < @as(usize, @intCast(pkt.frame_count))) : (fi += 1) {
        const flen = pkt.frame_sizes[fi];
        var frame_out: [2][960]f32 = undefined;
        celtDecodeFrame(&sink.st, packet + off, flen, @intCast(pkt.channels), lm, end_band, &frame_out);
        const lo = if (sink.decoded < sink.keep_from) sink.keep_from - sink.decoded else 0;
        const hi = if (sink.decoded + frame_size > sink.keep_to) (if (sink.keep_to > sink.decoded) sink.keep_to - sink.decoded else 0) else frame_size;
        if (hi > lo) {
            const keep = hi - lo;
            if (sink.frames + keep > sink.cap_frames) {
                var new_cap = sink.cap_frames * 2 + keep;
                if (new_cap < sink.frames + keep) new_cap = sink.frames + keep;
                const nb = allocF32(new_cap * sink.out_channels) orelse {
                    sink.failed = abi.ERR_OOM;
                    return;
                };
                @memcpy(nb[0 .. sink.frames * sink.out_channels], sink.buf[0 .. sink.frames * sink.out_channels]);
                c.free(@ptrCast(sink.buf));
                sink.buf = nb;
                sink.cap_frames = new_cap;
            }
            var i = lo;
            while (i < hi) : (i += 1) {
                const dst = sink.frames + (i - lo);
                if (sink.out_channels == 1) {
                    sink.buf[dst] = if (pkt.channels == 2) (frame_out[0][i] + frame_out[1][i]) * 0.5 * sink.gain else frame_out[0][i] * sink.gain;
                } else {
                    sink.buf[dst * 2] = frame_out[0][i] * sink.gain;
                    sink.buf[dst * 2 + 1] = if (pkt.channels == 2) frame_out[1][i] * sink.gain else frame_out[0][i] * sink.gain;
                }
            }
            sink.frames += keep;
        }
        sink.decoded += frame_size;
        off += flen;
    }
}
fn waWebmBlock(d: [*]const u8, start: usize, end: usize, wa: *const WaWebmAudio, sink: *WaOpusSink) void {
    if (start >= end) return;
    const first = d[start];
    if (first == 0) return;
    var track_len: usize = 1;
    var mask: u8 = 0x80;
    while (mask != 0 and (first & mask) == 0) : (mask >>= 1) track_len += 1;
    if (start + track_len + 3 > end) return;
    var track: u64 = first & @as(u8, @intCast(@as(u16, 0xff) >> @intCast(track_len)));
    for (1..track_len) |i| track = (track << 8) | d[start + i];
    if (track != wa.track) return;
    const flags = d[start + track_len + 2];
    var pos = start + track_len + 3;
    const lacing = (flags >> 1) & 3;
    if (lacing == 0) {
        waOpusPacket(sink, d + pos, end - pos);
        return;
    }
    if (pos >= end) return;
    const frame_count: usize = @as(usize, d[pos]) + 1;
    pos += 1;
    var sizes: [256]usize = undefined;
    if (frame_count > 256) return;
    if (lacing == 1) {
        var total: usize = 0;
        for (0..frame_count - 1) |i| {
            var sz: usize = 0;
            while (pos < end) {
                const b = d[pos];
                pos += 1;
                sz += b;
                if (b < 255) break;
            }
            sizes[i] = sz;
            total += sz;
        }
        if (end - pos < total) return;
        sizes[frame_count - 1] = end - pos - total;
    } else if (lacing == 2) {
        const each = (end - pos) / frame_count;
        for (0..frame_count) |i| sizes[i] = each;
    } else {
        var total: usize = 0;
        var prev: i64 = 0;
        for (0..frame_count - 1) |i| {
            if (pos >= end) return;
            const fb = d[pos];
            if (fb == 0) return;
            var vlen: usize = 1;
            mask = 0x80;
            while (mask != 0 and (fb & mask) == 0) : (mask >>= 1) vlen += 1;
            if (pos + vlen > end) return;
            var v: u64 = fb & @as(u8, @intCast(@as(u16, 0xff) >> @intCast(vlen)));
            for (1..vlen) |j| v = (v << 8) | d[pos + j];
            pos += vlen;
            var sz: i64 = undefined;
            if (i == 0) {
                sz = @intCast(v);
            } else {
                const bias = (@as(i64, 1) << @intCast(7 * vlen - 1)) - 1;
                sz = prev + @as(i64, @intCast(v)) - bias;
            }
            if (sz < 0) return;
            sizes[i] = @intCast(sz);
            prev = sz;
            total += sizes[i];
        }
        if (end - pos < total) return;
        sizes[frame_count - 1] = end - pos - total;
    }
    for (0..frame_count) |i| {
        if (pos + sizes[i] > end) return;
        waOpusPacket(sink, d + pos, sizes[i]);
        pos += sizes[i];
    }
}
fn waWebmScanClusters(d: [*]const u8, start: usize, end: usize, depth: u32, wa: *const WaWebmAudio, sink: *WaOpusSink) void {
    if (depth > 6 or sink.failed != 0) return;
    var pos = start;
    while (pos < end) {
        var el: WaEbml = undefined;
        if (!waEbmlRead(d, end, pos, &el)) return;
        const body = pos + el.header_len;
        const el_end = if (el.unknown) end else @min(end, body + @as(usize, @intCast(@min(el.size, @as(u64, @intCast(end))))));
        if (el.id == 0x18538067 or el.id == 0x1F43B675 or el.id == 0xA0) {
            waWebmScanClusters(d, body, el_end, depth + 1, wa, sink);
        } else if (el.id == 0xA3 or el.id == 0xA1) {
            waWebmBlock(d, body, el_end, wa, sink);
        }
        if (el.unknown) return;
        pos = el_end;
    }
}
fn webmAudioDecodeRange(d: [*]const u8, len: usize, o: *Pcm, err: ?[*]u8, errcap: usize, from: usize, to: usize) c_int {
    var wa = WaWebmAudio{};
    waWebmScanTracks(d, 0, len, 0, &wa);
    if (!wa.found or !wa.is_opus) {
        abi.setErr(err, errcap, "no opus audio track in webm");
        return abi.ERR_UNSUPPORTED;
    }
    if (wa.channels > 2 or wa.mapping_family != 0) {
        abi.setErr(err, errcap, "opus multistream unsupported");
        return abi.ERR_UNSUPPORTED;
    }
    var sink: WaOpusSink = undefined;
    _ = c.memset(@ptrCast(&sink.st), 0, @sizeOf(CeltState));
    sink.st.pf_period = 15;
    for (&sink.st.prev1) |*row| for (row) |*e| {
        e.* = -28.0;
    };
    for (&sink.st.prev2) |*row| for (row) |*e| {
        e.* = -28.0;
    };
    sink.out_channels = @intCast(wa.channels);
    const pre: usize = if (wa.pre_skip > 0) @intCast(wa.pre_skip) else 0;
    sink.decoded = 0;
    sink.keep_from = pre + from;
    sink.keep_to = if (to == ~@as(usize, 0)) to else pre + to;
    sink.decode_from = if (sink.keep_from > 12000) sink.keep_from - 12000 else 0;
    sink.cap_frames = if (to == ~@as(usize, 0)) 48000 else @max(960, @min(48000, to - from + 960));
    sink.frames = 0;
    sink.failed = 0;
    sink.gain = @exp2(@as(f32, @floatFromInt(wa.gain_q8)) / 256.0 / 6.020599913279624);
    sink.buf = allocF32(sink.cap_frames * sink.out_channels) orelse return abi.ERR_OOM;
    waWebmScanClusters(d, 0, len, 0, &wa, &sink);
    if (sink.failed != 0) {
        c.free(@ptrCast(sink.buf));
        if (sink.failed == abi.ERR_UNSUPPORTED) abi.setErr(err, errcap, "opus silk/hybrid pcm decode unsupported");
        return sink.failed;
    }
    if (sink.decoded == 0) {
        c.free(@ptrCast(sink.buf));
        abi.setErr(err, errcap, "webm opus no audio packets");
        return abi.ERR_PARSE;
    }
    const count = sink.frames;
    if (!pcmInit(o, count, wa.channels, 48000)) {
        c.free(@ptrCast(sink.buf));
        return abi.ERR_OOM;
    }
    if (count > 0) @memcpy(o.samples.?[0 .. count * sink.out_channels], sink.buf[0 .. count * sink.out_channels]);
    c.free(@ptrCast(sink.buf));
    return abi.OK;
}
export fn if_webm_audio_decode(data: ?[*]const u8, len: usize, out: ?*Pcm, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    return webmAudioDecodeRange(d, len, o, err, errcap, 0, ~@as(usize, 0));
}
export fn if_webm_audio_decode_slice(data: ?[*]const u8, len: usize, start_s: f64, duration_s: f64, out: ?*Pcm, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!(start_s >= 0) or !(duration_s > 0) or start_s > 10000000 or duration_s > 10000000) return abi.ERR_INVALID;
    const from: usize = @intFromFloat(@round(start_s * 48000.0));
    const count: usize = @intFromFloat(@round(duration_s * 48000.0));
    return webmAudioDecodeRange(d, len, o, err, errcap, from, from + count);
}
export fn if_webm_audio_decode_slice_at(data: ?[*]const u8, len: usize, base_time_s: f64, start_s: f64, duration_s: f64, out: ?*Pcm, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!(base_time_s >= 0) or !(start_s >= base_time_s) or !(duration_s > 0) or start_s > 10000000 or duration_s > 10000000) return abi.ERR_INVALID;
    const from: usize = @intFromFloat(@round((start_s - base_time_s) * 48000.0));
    const count: usize = @intFromFloat(@round(duration_s * 48000.0));
    return webmAudioDecodeRange(d, len, o, err, errcap, from, from + count);
}
export fn if_ogg_seek_position(data: ?[*]const u8, len: usize, time_s: f64, offset_out: ?*u64, time_out: ?*f64, init_end_out: ?*u64) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (len < 27 or !(time_s >= 0) or time_s > 10000000) return abi.ERR_INVALID;
    var table: [256]u32 = undefined;
    oggCrcTable(&table);
    var rate: f64 = 48000;
    var preskip: i64 = 0;
    var header_packets_needed: usize = 2;
    var packets_done: usize = 0;
    var init_end: usize = 0;
    var prev_granule: i64 = 0;
    var best_offset: u64 = 0;
    var best_time: f64 = 0;
    var found = false;
    var pos: usize = 0;
    var first_packet_checked = false;
    while (pos < len) {
        var page: OggPage = undefined;
        if (!oggParsePage(d, len, pos, &table, &page)) break;
        if (!first_packet_checked and page.body_len >= 16) {
            first_packet_checked = true;
            if (c.memcmp(d + page.body_off, "OpusHead", 8) == 0) {
                rate = 48000;
                preskip = d[page.body_off + 10] | (@as(i64, d[page.body_off + 11]) << 8);
                header_packets_needed = 2;
            } else if (d[page.body_off] == 1 and c.memcmp(d + page.body_off + 1, "vorbis", 6) == 0) {
                rate = @floatFromInt(rd32le(d, page.body_off + 12));
                header_packets_needed = 3;
                if (rate <= 0) rate = 44100;
            }
        }
        const page_start_time = @as(f64, @floatFromInt(@max(prev_granule - preskip, 0))) / rate;
        if (init_end != 0 and page_start_time <= @max(time_s - 0.25, 0) + 0.0005) {
            best_offset = pos;
            best_time = page_start_time;
            found = true;
        }
        var seg: usize = 0;
        while (seg < page.seg_count) : (seg += 1) {
            if (d[page.seg_off + seg] < 255) packets_done += 1;
        }
        if (init_end == 0 and packets_done >= header_packets_needed) {
            init_end = pos + page.total_len;
            best_offset = init_end;
            best_time = if (page.granule > preskip) @as(f64, @floatFromInt(page.granule - preskip)) / rate else 0;
            found = true;
        }
        if (page.granule >= 0) prev_granule = page.granule;
        pos += page.total_len;
    }
    if (!found) return abi.ERR_NOT_FOUND;
    if (offset_out) |o| o.* = best_offset;
    if (time_out) |o| o.* = best_time;
    if (init_end_out) |o| o.* = init_end;
    return abi.OK;
}

export fn if_ogg_audio_decode_slice_at(data: ?[*]const u8, len: usize, base_time_s: f64, start_s: f64, duration_s: f64, out: ?*Pcm, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!(base_time_s >= 0) or !(start_s >= base_time_s) or !(duration_s > 0) or start_s > 10000000 or duration_s > 10000000) return abi.ERR_INVALID;
    var info: OpusInfo = undefined;
    _ = c.memset(@ptrCast(&info), 0, @sizeOf(OpusInfo));
    if (!opusOggScan(d, len, &info)) {
        abi.setErr(err, errcap, "no opus stream in ogg");
        return abi.ERR_UNSUPPORTED;
    }
    const from: usize = @intFromFloat(@round((start_s - base_time_s) * 48000.0));
    const count: usize = @intFromFloat(@round(duration_s * 48000.0));
    return opusDecodeOggRangeEx(d, len, o, &info, err, errcap, from, from + count, false);
}
