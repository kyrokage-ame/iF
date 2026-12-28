const builtin = @import("builtin");
const abi = @import("abi.zig");
const woff2 = @import("woff2.zig");
comptime {
    _ = woff2;
}
const c = abi.c;
pub const FontInfo = extern struct {
    units_per_em: c_int,
    num_glyphs: c_int,
    ascender: c_int,
    descender: c_int,
    line_gap: c_int,
    weight_class: c_int,
    width_class: c_int,
    cap_height: c_int,
    x_height: c_int,
    x_min: c_int,
    y_min: c_int,
    x_max: c_int,
    y_max: c_int,
    cff_charstrings: c_int,
    is_cff: bool,
    is_bold: bool,
    is_italic: bool,
};
pub const GlyphMetrics = extern struct {
    advance_x: f32,
    advance_y: f32,
    left_bearing: f32,
    x_min: f32,
    y_min: f32,
    x_max: f32,
    y_max: f32,
    point_count: c_int,
    contour_count: c_int,
};
pub const GlyphBitmap = extern struct {
    width: c_int,
    height: c_int,
    left: c_int,
    top: c_int,
    stride: c_int,
    advance_x: f32,
    advance_y: f32,
    pixels: ?[*]u8,
};
const Table = struct { off: usize = 0, len: usize = 0, present: bool = false };
const Point = struct { x: f32, y: f32, on: bool };
fn Vec(comptime T: type) type {
    return struct {
        items: ?[*]T = null,
        len: usize = 0,
        cap: usize = 0,
        stack: bool = false,
        fn fromStack(buf: []T) @This() {
            return .{ .items = buf.ptr, .len = 0, .cap = buf.len, .stack = true };
        }
        fn growTo(self: *@This(), n: usize) bool {
            if (@sizeOf(T) > 0 and n > abi.max_alloc / @sizeOf(T)) return false;
            if (n <= self.cap) return true;
            if (self.stack) {
                const raw = c.malloc(n * @sizeOf(T)) orelse return false;
                if (self.len > 0) _ = c.memcpy(raw, @ptrCast(self.items.?), self.len * @sizeOf(T));
                self.items = @ptrCast(@alignCast(raw));
                self.cap = n;
                self.stack = false;
                return true;
            }
            const raw = c.realloc(@ptrCast(self.items), n * @sizeOf(T)) orelse return false;
            self.items = @ptrCast(@alignCast(raw));
            self.cap = n;
            return true;
        }
        fn reserve(self: *@This(), n: usize) bool {
            if (n <= self.cap) return true;
            const grown = if (self.cap > 0) self.cap + self.cap / 2 else n;
            return self.growTo(@max(n, grown));
        }
        fn push(self: *@This(), v: T) bool {
            if (self.len == self.cap) {
                if (self.cap > abi.max_alloc / 2) return false;
                const ncap = if (self.cap == 0) 16 else self.cap + @max(1, self.cap / 2);
                if (!self.growTo(ncap)) return false;
            }
            self.items.?[self.len] = v;
            self.len += 1;
            return true;
        }
        fn deinit(self: *@This()) void {
            if (!self.stack) c.free(@ptrCast(self.items));
            self.items = null;
            self.len = 0;
            self.cap = 0;
            self.stack = false;
        }
        inline fn at(self: *const @This(), i: usize) T {
            return self.items.?[i];
        }
    };
}
const Outline = struct {
    pts: Vec(Point) = .{},
    ends: Vec(u32) = .{},
    fn deinit(self: *Outline) void {
        self.pts.deinit();
        self.ends.deinit();
    }
};
const Mat = struct { a: f32 = 1, b: f32 = 0, cc: f32 = 0, d: f32 = 1, dx: f32 = 0, dy: f32 = 0 };
fn applyMat(m: Mat, x: f32, y: f32) Point {
    return .{ .x = m.a * x + m.b * y + m.dx, .y = m.cc * x + m.d * y + m.dy, .on = true };
}
const HintPoint = struct { ox: i32 = 0, oy: i32 = 0, x: i32 = 0, y: i32 = 0, touched_x: bool = false, touched_y: bool = false };
const HintFn = struct { start: usize = 0, len: usize = 0, present: bool = false };
const HintState = struct {
    font: *Font,
    ppem: i32,
    stack: ?[*]i32 = null,
    stack_cap: usize = 0,
    sp: usize = 0,
    glyph: ?[*]HintPoint = null,
    glyph_count: usize = 0,
    contour_ends: ?[*]const u32 = null,
    contour_count: usize = 0,
    twilight: ?[*]HintPoint = null,
    twilight_count: usize = 0,
    zp0: c_int = 1,
    zp1: c_int = 1,
    zp2: c_int = 1,
    rp0: i32 = 0,
    rp1: i32 = 0,
    rp2: i32 = 0,
    loop_count: i32 = 1,
    proj_x: f64 = 1,
    proj_y: f64 = 0,
    dual_x: f64 = 1,
    dual_y: f64 = 0,
    free_x: f64 = 1,
    free_y: f64 = 0,
    round_mode: c_int = 1,
    min_distance: i32 = 64,
    cvt_cut_in: i32 = 68,
    single_width: i32 = 0,
    single_width_cut_in: i32 = 0,
    delta_base: i32 = 9,
    delta_shift: i32 = 3,
    auto_flip: bool = true,
    super_period: f64 = 64,
    super_phase: f64 = 0,
    super_threshold: f64 = 32,
    functions: ?[*]HintFn = null,
    function_count: usize = 0,
    instructions: [256]HintFn = @splat(.{}),
    skip_glyph_instructions: bool = false,
    failed: bool = false,
};
const OtFeatureEntry = struct { lookups: ?[*]u32 = null, script: u32 = 0, lang: u32 = 0, feature: u32 = 0, count: u32 = 0 };
const PairCacheEntry = struct { key: u64 = 0, vals: [8]i16 = @splat(0) };
const SharedData = struct { data: [*]u8, len: usize, map_len: usize = 0, refs: usize = 1 };
const Font = struct {
    data: [*]u8,
    len: usize,
    map_len: usize = 0,
    shared: ?*SharedData = null,
    base: usize,
    cmap: Table = .{},
    glyf: Table = .{},
    loca: Table = .{},
    head: Table = .{},
    hhea: Table = .{},
    hmtx: Table = .{},
    maxp: Table = .{},
    name: Table = .{},
    os2: Table = .{},
    post: Table = .{},
    cff: Table = .{},
    kern: Table = .{},
    gsub: Table = .{},
    gpos: Table = .{},
    colr: Table = .{},
    cpal: Table = .{},
    cbdt: Table = .{},
    cblc: Table = .{},
    sbix: Table = .{},
    svg: Table = .{},
    fpgm: Table = .{},
    prep: Table = .{},
    cvt: Table = .{},
    gasp: Table = .{},
    gdef: Table = .{},
    fvar: Table = .{},
    gvar: Table = .{},
    avar: Table = .{},
    hvar: Table = .{},
    vvar: Table = .{},
    mvar: Table = .{},
    stat: Table = .{},
    vhea: Table = .{},
    vmtx: Table = .{},
    vorg: Table = .{},
    morx: Table = .{},
    kerx: Table = .{},
    feat: Table = .{},
    ankr: Table = .{},
    trak: Table = .{},
    cff2: Table = .{},
    var_coords: [256]f32 = @splat(0),
    var_coord_count: u32 = 0,
    var_coords_heap: ?[*]f32 = null,
    var_coords_cap: usize = 0,
    synth_bold: f32 = 0,
    synth_oblique_deg: f32 = 0,
    face_index: c_int = 0,
    face_family: ?[*:0]u8 = null,
    face_weight_min: c_int = 0,
    face_weight_max: c_int = 0,
    face_style: c_int = -1,
    face_stretch_min: f32 = 0,
    face_stretch_max: f32 = 0,
    face_unicode: [8][2]u32 = @splat(.{ 0, 0 }),
    face_unicode_count: u32 = 0,
    face_display: c_int = 0,
    face_size_adjust: f32 = 100,
    face_ascent_override: f32 = -1,
    face_descent_override: f32 = -1,
    face_line_gap_override: f32 = -1,
    face_count: u32 = 1,
    cff2_charstrings_off: usize = 0,
    cff2_charstrings_count: u32 = 0,
    cff2_fdarray_off: usize = 0,
    cff2_fdselect_off: usize = 0,
    cff2_vstore_off: usize = 0,
    cff2_global_subrs_off: usize = 0,
    cff2_global_subrs_count: u32 = 0,
    cff_dict_vsindex: u32 = 0,
    hint_ppem: u32 = 0,
    hint_cvt: ?[*]i32 = null,
    hint_cvt_count: usize = 0,
    hint_storage: ?[*]i32 = null,
    hint_storage_count: usize = 0,
    hint_state: ?*anyopaque = null,
    hint_fpgm_done: bool = false,
    units_per_em: u32 = 1000,
    num_glyphs: u32 = 0,
    ascender: i32 = 0,
    descender: i32 = 0,
    line_gap: i32 = 0,
    num_h_metrics: u32 = 0,
    index_to_loc: i32 = 0,
    x_min: i32 = 0,
    y_min: i32 = 0,
    x_max: i32 = 0,
    y_max: i32 = 0,
    mac_style: u32 = 0,
    weight_class: u32 = 400,
    width_class: u32 = 5,
    cap_height: i32 = 0,
    x_height: i32 = 0,
    fs_selection: u32 = 0,
    cmap_off: usize = 0,
    cmap_format: u32 = 0,
    cmap14_off: usize = 0,
    family: ?[*:0]u8 = null,
    style: ?[*:0]u8 = null,
    full: ?[*:0]u8 = null,
    postscript: ?[*:0]u8 = null,
    cff_charstrings_off: usize = 0,
    cff_charstrings_count: u32 = 0,
    cff_global_subrs_off: usize = 0,
    cff_private_off: usize = 0,
    cff_private_size: usize = 0,
    cff_fdarray_off: usize = 0,
    cff_fdselect_off: usize = 0,
    cff_is_cid: bool = false,
    cff_charset_value: i32 = 0,
    ot_cache: ?[*]OtFeatureEntry = null,
    ot_cache_len: usize = 0,
    ot_cache_cap: usize = 0,
    pair_cache: ?[*]PairCacheEntry = null,
    cov_cache: ?[*]u64 = null,
    names_loaded: bool = false,
    capx_loaded: bool = false,
};
fn rd8(f: *const Font, off: usize) u32 {
    if (off >= f.len) return 0;
    return f.data[off];
}
fn rd16(f: *const Font, off: usize) u32 {
    if (off + 2 > f.len or off + 2 < off) return 0;
    return (@as(u32, f.data[off]) << 8) | f.data[off + 1];
}
fn rdi16(f: *const Font, off: usize) i32 {
    const v: i32 = @intCast(rd16(f, off));
    return if (v >= 32768) v - 65536 else v;
}
fn rd32(f: *const Font, off: usize) u32 {
    if (off + 4 > f.len or off + 4 < off) return 0;
    return (@as(u32, f.data[off]) << 24) | (@as(u32, f.data[off + 1]) << 16) | (@as(u32, f.data[off + 2]) << 8) | f.data[off + 3];
}
inline fn rd16o(f: *const Font, off: usize) u32 {
    if (off + 2 > f.len or off + 2 < off) return 0;
    return (@as(u32, f.data[off]) << 8) | f.data[off + 1];
}
inline fn rdi16o(f: *const Font, off: usize) i32 {
    const v: i32 = @intCast(rd16o(f, off));
    return if (v >= 32768) v - 65536 else v;
}
fn tagEq(f: *const Font, off: usize, tag: *const [4]u8) bool {
    if (off + 4 > f.len) return false;
    return f.data[off] == tag[0] and f.data[off + 1] == tag[1] and f.data[off + 2] == tag[2] and f.data[off + 3] == tag[3];
}
fn tableFor(f: *Font, tag: *const [4]u8) *Table {
    if (tagEq2(tag, "cmap")) return &f.cmap;
    if (tagEq2(tag, "glyf")) return &f.glyf;
    if (tagEq2(tag, "loca")) return &f.loca;
    if (tagEq2(tag, "head")) return &f.head;
    if (tagEq2(tag, "hhea")) return &f.hhea;
    if (tagEq2(tag, "hmtx")) return &f.hmtx;
    if (tagEq2(tag, "maxp")) return &f.maxp;
    if (tagEq2(tag, "name")) return &f.name;
    if (tagEq2(tag, "OS/2")) return &f.os2;
    if (tagEq2(tag, "post")) return &f.post;
    if (tagEq2(tag, "CFF ")) return &f.cff;
    if (tagEq2(tag, "kern")) return &f.kern;
    if (tagEq2(tag, "GSUB")) return &f.gsub;
    if (tagEq2(tag, "GPOS")) return &f.gpos;
    if (tagEq2(tag, "COLR")) return &f.colr;
    if (tagEq2(tag, "CPAL")) return &f.cpal;
    if (tagEq2(tag, "CBDT") or tagEq2(tag, "EBDT")) return &f.cbdt;
    if (tagEq2(tag, "CBLC") or tagEq2(tag, "EBLC")) return &f.cblc;
    if (tagEq2(tag, "sbix")) return &f.sbix;
    if (tagEq2(tag, "SVG ")) return &f.svg;
    if (tagEq2(tag, "fpgm")) return &f.fpgm;
    if (tagEq2(tag, "prep")) return &f.prep;
    if (tagEq2(tag, "cvt ")) return &f.cvt;
    if (tagEq2(tag, "gasp")) return &f.gasp;
    if (tagEq2(tag, "GDEF")) return &f.gdef;
    if (tagEq2(tag, "fvar")) return &f.fvar;
    if (tagEq2(tag, "gvar")) return &f.gvar;
    if (tagEq2(tag, "avar")) return &f.avar;
    if (tagEq2(tag, "HVAR")) return &f.hvar;
    if (tagEq2(tag, "VVAR")) return &f.vvar;
    if (tagEq2(tag, "MVAR")) return &f.mvar;
    if (tagEq2(tag, "STAT")) return &f.stat;
    if (tagEq2(tag, "vhea")) return &f.vhea;
    if (tagEq2(tag, "vmtx")) return &f.vmtx;
    if (tagEq2(tag, "VORG")) return &f.vorg;
    if (tagEq2(tag, "morx")) return &f.morx;
    if (tagEq2(tag, "kerx")) return &f.kerx;
    if (tagEq2(tag, "feat")) return &f.feat;
    if (tagEq2(tag, "ankr")) return &f.ankr;
    if (tagEq2(tag, "trak")) return &f.trak;
    if (tagEq2(tag, "CFF2")) return &f.cff2;
    return &f.post;
}
fn tagEq2(a: *const [4]u8, b: *const [4]u8) bool {
    return a[0] == b[0] and a[1] == b[1] and a[2] == b[2] and a[3] == b[3];
}
fn isKnownTag(tag: *const [4]u8) bool {
    const tags = [_]*const [4]u8{ "cmap", "glyf", "loca", "head", "hhea", "hmtx", "maxp", "name", "OS/2", "post", "CFF ", "kern", "GSUB", "GPOS", "COLR", "CPAL", "CBDT", "CBLC", "EBDT", "EBLC", "sbix", "SVG ", "fpgm", "prep", "cvt ", "gasp", "GDEF", "fvar", "gvar", "avar", "HVAR", "VVAR", "MVAR", "STAT", "vhea", "vmtx", "VORG", "morx", "kerx", "feat", "ankr", "trak", "CFF2" };
    for (tags) |t| if (tagEq2(tag, t)) return true;
    return false;
}
fn appendUtf8(buf: *Vec(u8), cp_in: u32) bool {
    var cp = cp_in;
    if (cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) cp = 0xFFFD;
    if (cp < 0x80) return buf.push(@intCast(cp));
    if (cp < 0x800) {
        return buf.push(@intCast(0xC0 | (cp >> 6))) and buf.push(@intCast(0x80 | (cp & 0x3F)));
    }
    if (cp < 0x10000) {
        return buf.push(@intCast(0xE0 | (cp >> 12))) and buf.push(@intCast(0x80 | ((cp >> 6) & 0x3F))) and buf.push(@intCast(0x80 | (cp & 0x3F)));
    }
    return buf.push(@intCast(0xF0 | (cp >> 18))) and buf.push(@intCast(0x80 | ((cp >> 12) & 0x3F))) and buf.push(@intCast(0x80 | ((cp >> 6) & 0x3F))) and buf.push(@intCast(0x80 | (cp & 0x3F)));
}
fn extractName(f: *Font, want_id: u32, alt_id: u32) ?[*:0]u8 {
    if (!f.name.present or f.name.len < 6) return null;
    const count = rd16(f, f.name.off + 2);
    const storage = f.name.off + rd16(f, f.name.off + 4);
    var best_off: usize = 0;
    var best_len: usize = 0;
    var best_platform: u32 = 99;
    var best_score: i32 = -1;
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const rec = f.name.off + 6 + @as(usize, i) * 12;
        if (rec + 12 > f.name.off + f.name.len) break;
        const platform = rd16(f, rec);
        const encoding = rd16(f, rec + 2);
        const lang = rd16(f, rec + 4);
        const nid = rd16(f, rec + 6);
        const slen = rd16(f, rec + 8);
        const soff = storage + rd16(f, rec + 10);
        if (nid != want_id and nid != alt_id) continue;
        if (soff + slen > f.len or soff + slen < soff) continue;
        var score: i32 = 0;
        if (nid == want_id) score += 100;
        if (platform == 3 and (encoding == 1 or encoding == 10)) score += 50;
        if (platform == 0) score += 40;
        if (platform == 1 and encoding == 0) score += 10;
        if (lang == 0x409 or lang == 0) score += 5;
        if (score > best_score) {
            best_score = score;
            best_off = soff;
            best_len = slen;
            best_platform = platform;
        }
    }
    if (best_score < 0 or best_len == 0) return null;
    var buf = Vec(u8){};
    defer buf.deinit();
    if (best_platform == 1) {
        var j: usize = 0;
        while (j < best_len) : (j += 1) {
            const ch = f.data[best_off + j];
            if (ch == 0) continue;
            if (!appendUtf8(&buf, ch)) return null;
        }
    } else {
        var j: usize = 0;
        while (j + 1 < best_len) : (j += 2) {
            var cp = rd16(f, best_off + j);
            if (cp >= 0xD800 and cp <= 0xDBFF and j + 3 < best_len) {
                const lo = rd16(f, best_off + j + 2);
                if (lo >= 0xDC00 and lo <= 0xDFFF) {
                    cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                    j += 2;
                }
            }
            if (cp == 0) continue;
            if (!appendUtf8(&buf, cp)) return null;
        }
    }
    if (buf.len == 0) return null;
    const out = abi.allocBytes(buf.len + 1) orelse return null;
    _ = c.memcpy(out, buf.items, buf.len);
    out[buf.len] = 0;
    return @ptrCast(out);
}
fn chooseCmap(f: *Font) bool {
    if (!f.cmap.present or f.cmap.len < 4) return false;
    const count = rd16(f, f.cmap.off + 2);
    var best_score: i32 = -1;
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const rec = f.cmap.off + 4 + @as(usize, i) * 8;
        if (rec + 8 > f.cmap.off + f.cmap.len) break;
        const platform = rd16(f, rec);
        const encoding = rd16(f, rec + 2);
        const sub = f.cmap.off + rd32(f, rec + 4);
        if (sub + 2 > f.cmap.off + f.cmap.len) continue;
        const format = rd16(f, sub);
        if (format == 14) {
            f.cmap14_off = sub;
            continue;
        }
        if (format != 4 and format != 12 and format != 13 and format != 10 and format != 8 and format != 6 and format != 2 and format != 0) continue;
        var score: i32 = 0;
        if (format == 12) score += 40;
        if (format == 13) score += 35;
        if (format == 8 or format == 10) score += 32;
        if (format == 4) score += 30;
        if (format == 6) score += 10;
        if (format == 2) score += 5;
        if (platform == 3 and encoding == 10) score += 30;
        if (platform == 3 and encoding == 1) score += 25;
        if (platform == 0) score += 20;
        if (platform == 1 and encoding == 0) score += 1;
        if (score > best_score) {
            best_score = score;
            f.cmap_off = sub;
            f.cmap_format = format;
        }
    }
    return best_score >= 0;
}
fn parseCffDict(f: *Font, off: usize, len: usize, is_top: bool, private_off_out: *usize, private_size_out: *usize, subrs_out: *usize) void {
    var stack: [513]f32 = undefined;
    var sp: usize = 0;
    var pc = off;
    const end = @min(off + len, f.len);
    while (pc < end) {
        const b0 = f.data[pc];
        pc += 1;
        if (b0 == 12) {
            if (pc >= end) break;
            const b1 = f.data[pc];
            pc += 1;
            if (is_top and b1 == 36 and sp >= 1) { const bo = if (f.cff2.present and !f.cff.present) f.cff2.off else f.cff.off; f.cff_fdarray_off = bo + @as(usize, @intFromFloat(@max(stack[sp - 1], 0))); f.cff2_fdarray_off = f.cff_fdarray_off; }
            if (is_top and b1 == 37 and sp >= 1) { const bo = if (f.cff2.present and !f.cff.present) f.cff2.off else f.cff.off; f.cff_fdselect_off = bo + @as(usize, @intFromFloat(@max(stack[sp - 1], 0))); f.cff2_fdselect_off = f.cff_fdselect_off; }
            if (is_top and b1 == 30) f.cff_is_cid = true;
            sp = 0;
        } else if (b0 <= 24) {
            if (b0 == 22 and sp >= 1) f.cff_dict_vsindex = @intFromFloat(@max(stack[sp - 1], 0));
            if (b0 == 23 and sp >= 1) {
                const bn: usize = @intFromFloat(@max(stack[sp - 1], 0));
                const blended = blendDictValues(f, stack[0 .. sp - 1], bn);
                sp = blended;
                continue;
            }
            if (is_top and b0 == 15 and sp >= 1) f.cff_charset_value = @intFromFloat(stack[sp - 1]);
            if (is_top and b0 == 24 and sp >= 1) f.cff2_vstore_off = (if (f.cff2.present) f.cff2.off else f.cff.off) + @as(usize, @intFromFloat(@max(stack[sp - 1], 0))) + 2;
            if (is_top and b0 == 17 and sp >= 1) {
                if (f.cff2.present and !f.cff.present) {
                    f.cff2_charstrings_off = f.cff2.off + @as(usize, @intFromFloat(@max(stack[sp - 1], 0)));
                } else {
                    f.cff_charstrings_off = f.cff.off + @as(usize, @intFromFloat(@max(stack[sp - 1], 0)));
                }
            }
            if (b0 == 18 and sp >= 2) {
                private_size_out.* = @intFromFloat(@max(stack[sp - 2], 0));
                private_off_out.* = (if (f.cff2.present and !f.cff.present) f.cff2.off else f.cff.off) + @as(usize, @intFromFloat(@max(stack[sp - 1], 0)));
            }
            if (!is_top and b0 == 19 and sp >= 1) subrs_out.* = @intFromFloat(@max(stack[sp - 1], 0));
            sp = 0;
        } else if (b0 == 28) {
            if (pc + 2 > end) break;
            if (sp < 513) {
                stack[sp] = @floatFromInt(rdi16(f, pc));
                sp += 1;
            }
            pc += 2;
        } else if (b0 == 29) {
            if (pc + 4 > end) break;
            const v: i32 = @bitCast(rd32(f, pc));
            if (sp < 513) {
                stack[sp] = @floatFromInt(v);
                sp += 1;
            }
            pc += 4;
        } else if (b0 == 30) {
            var val: f32 = 0;
            var frac: f32 = 0.1;
            var neg = false;
            var seen_dot = false;
            var exp_neg = false;
            var exp_val: i32 = 0;
            var in_exp = false;
            var done = false;
            while (pc < end and !done) {
                const byte = f.data[pc];
                pc += 1;
                var nibbles = [2]u8{ byte >> 4, byte & 15 };
                for (&nibbles) |nib| {
                    if (nib <= 9) {
                        if (in_exp) {
                            exp_val = exp_val * 10 + nib;
                        } else if (seen_dot) {
                            val += @as(f32, @floatFromInt(nib)) * frac;
                            frac *= 0.1;
                        } else {
                            val = val * 10 + @as(f32, @floatFromInt(nib));
                        }
                    } else if (nib == 10) {
                        seen_dot = true;
                    } else if (nib == 11) {
                        in_exp = true;
                    } else if (nib == 12) {
                        in_exp = true;
                        exp_neg = true;
                    } else if (nib == 14) {
                        neg = true;
                    } else if (nib == 15) {
                        done = true;
                    }
                }
            }
            var e = if (exp_neg) -exp_val else exp_val;
            while (e > 0) : (e -= 1) val *= 10;
            while (e < 0) : (e += 1) val /= 10;
            if (sp < 513) {
                stack[sp] = if (neg) -val else val;
                sp += 1;
            }
        } else if (b0 >= 32 and b0 <= 246) {
            if (sp < 513) {
                stack[sp] = @floatFromInt(@as(i32, b0) - 139);
                sp += 1;
            }
        } else if (b0 >= 247 and b0 <= 250) {
            if (pc >= end) break;
            if (sp < 513) {
                stack[sp] = @floatFromInt((@as(i32, b0) - 247) * 256 + f.data[pc] + 108);
                sp += 1;
            }
            pc += 1;
        } else if (b0 >= 251 and b0 <= 254) {
            if (pc >= end) break;
            if (sp < 513) {
                stack[sp] = @floatFromInt(-(@as(i32, b0) - 251) * 256 - @as(i32, f.data[pc]) - 108);
                sp += 1;
            }
            pc += 1;
        } else if (b0 == 255) {
            if (pc + 4 > end) break;
            const v: i32 = @bitCast(rd32(f, pc));
            if (sp < 513) {
                stack[sp] = @as(f32, @floatFromInt(v)) / 65536.0;
                sp += 1;
            }
            pc += 4;
        } else {
            sp = 0;
        }
    }
}
fn cffIndexCount(f: *const Font, off: usize) u32 {
    if (off + 2 > f.len) return 0;
    return rd16(f, off);
}
fn cffIndexItem(f: *const Font, off: usize, idx: u32, out_start: *usize, out_len: *usize) bool {
    const count = cffIndexCount(f, off);
    if (idx >= count or count > 1000000) return false;
    const off_size = rd8(f, off + 2);
    if (off_size < 1 or off_size > 4) return false;
    const offsets = off + 3;
    const data_start = offsets + (@as(usize, count) + 1) * off_size;
    var starts: [2]usize = .{ 0, 0 };
    var k: usize = 0;
    while (k < 2) : (k += 1) {
        var v: usize = 0;
        var j: usize = 0;
        while (j < off_size) : (j += 1) {
            v = (v << 8) | rd8(f, offsets + (@as(usize, idx) + k) * off_size + j);
        }
        starts[k] = v;
    }
    if (starts[0] == 0 or starts[1] < starts[0]) return false;
    const start = data_start + starts[0] - 1;
    const length = starts[1] - starts[0];
    if (start + length > f.len) return false;
    out_start.* = start;
    out_len.* = length;
    return true;
}
fn cffIndexEnd(f: *const Font, off: usize) usize {
    const count = cffIndexCount(f, off);
    if (count == 0) return off + 2;
    var start: usize = 0;
    var length: usize = 0;
    if (!cffIndexItem(f, off, count - 1, &start, &length)) return off + 2;
    return start + length;
}
fn parseCff(f: *Font) void {
    if (!f.cff.present or f.cff.len < 4) return;
    const hdr_size = rd8(f, f.cff.off + 2);
    if (hdr_size < 3 or hdr_size > 64) return;
    var pc = f.cff.off + hdr_size;
    pc = cffIndexEnd(f, pc);
    var top_start: usize = 0;
    var top_len: usize = 0;
    if (!cffIndexItem(f, pc, 0, &top_start, &top_len)) return;
    var dummy_subrs: usize = 0;
    parseCffDict(f, top_start, top_len, true, &f.cff_private_off, &f.cff_private_size, &dummy_subrs);
    pc = cffIndexEnd(f, pc);
    pc = cffIndexEnd(f, pc);
    f.cff_global_subrs_off = pc;
    if (f.cff_charstrings_off > f.cff.off and f.cff_charstrings_off < f.cff.off + f.cff.len) {
        f.cff_charstrings_count = cffIndexCount(f, f.cff_charstrings_off);
    }
}
fn destroyFont(f: *Font) void {
    glyphCachePurgeFont(f);
    if (f.hint_state) |raw| {
        const st: *HintState = @ptrCast(@alignCast(raw));
        c.free(@ptrCast(st.stack));
        c.free(@ptrCast(st.twilight));
        c.free(@ptrCast(st.functions));
        c.free(raw);
    }
    c.free(@ptrCast(f.hint_cvt));
    c.free(@ptrCast(f.hint_storage));
    if (f.ot_cache) |cache| {
        for (0..f.ot_cache_len) |i| c.free(@ptrCast(cache[i].lookups));
        c.free(@ptrCast(cache));
    }
    c.free(@ptrCast(f.pair_cache));
    c.free(@ptrCast(f.cov_cache));
    c.free(@ptrCast(f.var_coords_heap));
    c.free(@ptrCast(f.face_family));
    c.free(@ptrCast(f.family));
    c.free(@ptrCast(f.style));
    c.free(@ptrCast(f.full));
    c.free(@ptrCast(f.postscript));
    if (f.shared) |shared| {
        releaseSharedData(shared);
    } else if (f.map_len > 0) {
        fontMunmap(@ptrCast(f.data), f.map_len);
    } else {
        c.free(@ptrCast(f.data));
    }
    c.free(@ptrCast(f));
}
extern "c" fn mmap(addr: ?*anyopaque, length: usize, prot: c_int, flags: c_int, fd: c_int, offset: i64) ?*anyopaque;
extern "c" fn munmap(addr: ?*anyopaque, length: usize) c_int;
extern "c" fn madvise(addr: ?*anyopaque, length: usize, advice: c_int) c_int;
extern fn if_text_measure_cache_clear() void;
extern "c" fn fileno(stream: ?*anyopaque) c_int;
extern "c" fn __errno_location() *c_int;
extern "c" fn __errno() *c_int;
extern "c" fn __error() *c_int;
extern "c" fn _errno() *c_int;
fn fileErrno() c_int {
    if (comptime builtin.os.tag == .windows) return _errno().*;
    if (comptime builtin.abi == .android or builtin.abi == .androideabi) return __errno().*;
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) return __error().*;
    return __errno_location().*;
}
var last_file_errno: c_int = 0;
var last_file_stage: c_int = 0;
var last_mmap_errno: c_int = 0;
const font_wfopen = @extern(*const fn ([*:0]const u16, [*:0]const u16) callconv(.c) ?*anyopaque, .{ .name = "_wfopen" });
const font_wrename = @extern(*const fn ([*:0]const u16, [*:0]const u16) callconv(.c) c_int, .{ .name = "_wrename" });
const font_wremove = @extern(*const fn ([*:0]const u16) callconv(.c) c_int, .{ .name = "_wremove" });
const font_GetFullPathNameW = @extern(*const fn ([*:0]const u16, u32, [*]u16, ?*[*]u16) callconv(.c) u32, .{ .name = "GetFullPathNameW" });
fn fontWinSlashify(buf: [*]u16, n: usize) void {
    for (0..n) |i| {
        if (buf[i] == '/') buf[i] = '\\';
    }
}
// Writes NUL-terminated UTF-16 path into dst[0..cap], returns length sans NUL.
fn fontWinPathToW(path: [*]const u8, plen: usize, dst: [*]u16, cap: usize) ?usize {
    if (cap < 2) return null;
    const sep = struct {
        fn f(ch: u8) bool {
            return ch == '\\' or ch == '/';
        }
    }.f;
    const is_drive = plen >= 3 and ((path[0] >= 'A' and path[0] <= 'Z') or (path[0] >= 'a' and path[0] <= 'z')) and path[1] == ':' and sep(path[2]);
    const is_unc = plen >= 4 and sep(path[0]) and sep(path[1]) and !sep(path[2]);
    const is_prefixed = plen >= 4 and sep(path[0]) and sep(path[1]) and (path[2] == '?' or path[2] == '.') and sep(path[3]);
    if (plen >= 240 and !is_prefixed) {
        var rel: [4096]u16 = undefined;
        const rn = fontUtf8ToUtf16(path, plen, &rel, rel.len - 1) orelse return null;
        rel[rn] = 0;
        var full: [4096]u16 = undefined;
        const fn_len = font_GetFullPathNameW(@ptrCast(&rel), @intCast(full.len), &full, null);
        if (fn_len == 0 or fn_len >= full.len) return null;
        if (fn_len >= 4 and full[0] == '\\' and full[1] == '\\' and (full[2] == '?' or full[2] == '.') and full[3] == '\\') {
            if (fn_len + 1 > cap) return null;
            for (0..fn_len) |i| dst[i] = full[i];
            dst[fn_len] = 0;
            return fn_len;
        }
        // full is drive-absolute or UNC; add the long-path prefix.
        var off: usize = 0;
        var skip: usize = 0;
        if (fn_len >= 2 and full[0] == '\\' and full[1] == '\\') {
            const pre = [_]u16{ '\\', '\\', '?', '\\', 'U', 'N', 'C', '\\' };
            if (pre.len + (fn_len - 2) + 1 > cap) return null;
            for (pre, 0..) |ch, i| dst[i] = ch;
            off = pre.len;
            skip = 2;
        } else {
            const pre = [_]u16{ '\\', '\\', '?', '\\' };
            if (pre.len + fn_len + 1 > cap) return null;
            for (pre, 0..) |ch, i| dst[i] = ch;
            off = pre.len;
        }
        for (skip..fn_len) |i| dst[off + i - skip] = full[i];
        const total = off + fn_len - skip;
        fontWinSlashify(dst, total);
        dst[total] = 0;
        return total;
    }
    var off: usize = 0;
    var skip: usize = 0;
    if (plen >= 240 and is_drive) {
        const pre = [_]u16{ '\\', '\\', '?', '\\' };
        if (pre.len + 1 > cap) return null;
        for (pre, 0..) |ch, i| dst[i] = ch;
        off = pre.len;
    } else if (plen >= 240 and is_unc) {
        const pre = [_]u16{ '\\', '\\', '?', '\\', 'U', 'N', 'C', '\\' };
        if (pre.len + 1 > cap) return null;
        for (pre, 0..) |ch, i| dst[i] = ch;
        off = pre.len;
        skip = 2;
    }
    const wn = fontUtf8ToUtf16(path + skip, plen - skip, dst + off, cap - off - 1) orelse return null;
    if (off > 0 or is_prefixed) fontWinSlashify(dst, off + wn);
    dst[off + wn] = 0;
    return off + wn;
}
fn fontFopen(path: [*:0]const u8, mode: [*:0]const u8) ?*anyopaque {
    if (comptime builtin.os.tag != .windows) return c.fopen(path, mode);
    // ANSI fopen cannot open non-ANSI-codepage or >260-char paths, so a font
    // found by the W directory scan could be indexed but never loaded.
    var wpath: [4096]u16 = undefined;
    var wmode: [8]u16 = undefined;
    _ = fontWinPathToW(path, c.strlen(path), &wpath, wpath.len) orelse return null;
    const mlen = c.strlen(mode);
    if (mlen >= wmode.len) return null;
    for (0..mlen) |i| wmode[i] = mode[i];
    wmode[mlen] = 0;
    return font_wfopen(@ptrCast(&wpath), @ptrCast(&wmode));
}
fn fontRename(old_path: [*:0]const u8, new_path: [*:0]const u8) c_int {
    if (comptime builtin.os.tag != .windows) return c.rename(old_path, new_path);
    var wold: [4096]u16 = undefined;
    var wnew: [4096]u16 = undefined;
    _ = fontWinPathToW(old_path, c.strlen(old_path), &wold, wold.len) orelse return -1;
    _ = fontWinPathToW(new_path, c.strlen(new_path), &wnew, wnew.len) orelse return -1;
    return font_wrename(@ptrCast(&wold), @ptrCast(&wnew));
}
fn fontRemove(path: [*:0]const u8) c_int {
    if (comptime builtin.os.tag != .windows) return c.remove(path);
    var wpath: [4096]u16 = undefined;
    _ = fontWinPathToW(path, c.strlen(path), &wpath, wpath.len) orelse return -1;
    return font_wremove(@ptrCast(&wpath));
}
fn noteFileError(stage: c_int) void {
    last_file_stage = stage;
    last_file_errno = fileErrno();
}
export fn if_font_last_file_errno() callconv(.c) c_int {
    return last_file_errno;
}
export fn if_font_last_file_stage() callconv(.c) c_int {
    return last_file_stage;
}
export fn if_font_last_mmap_errno() callconv(.c) c_int {
    return last_mmap_errno;
}
fn fontMmapFile(stream: ?*anyopaque, length: usize) ?[*]u8 {
    if (comptime builtin.os.tag == .windows) return null;
    const fd = fileno(stream);
    if (fd < 0 or length == 0) {
        last_mmap_errno = fileErrno();
        return null;
    }
    const raw = mmap(null, length, 1, 2, fd, 0) orelse {
        last_mmap_errno = fileErrno();
        return null;
    };
    if (@intFromPtr(raw) == ~@as(usize, 0)) {
        last_mmap_errno = fileErrno();
        return null;
    }
    last_mmap_errno = 0;
    _ = madvise(raw, length, 1);
    return @ptrCast(raw);
}
fn fontMunmap(addr: ?*anyopaque, length: usize) void {
    if (comptime builtin.os.tag == .windows) return;
    _ = munmap(addr, length);
}
extern fn if_font_woff2_decode(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) c_int;
extern fn if_zlib_decompress(data: ?[*]const u8, len: usize, out_data: ?*?*u8, out_len: ?*usize) c_int;
extern fn if_deflate_decompress(data: ?[*]const u8, len: usize, out_data: ?*?*u8, out_len: ?*usize) c_int;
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
fn woffDecode(src: [*]const u8, len: usize, out_data: *?[*]u8, out_len: *usize) c_int {
    out_data.* = null;
    out_len.* = 0;
    if (len < 44) return abi.ERR_PARSE;
    const flavor = be32(src, 4);
    if (flavor != 0x00010000 and flavor != 0x4F54544F and flavor != 0x74727565 and flavor != 0x74797031) return abi.ERR_UNSUPPORTED;
    if (be32(src, 8) != len) return abi.ERR_PARSE;
    const num_tables = be16(src, 12);
    if (num_tables == 0 or num_tables > 512) return abi.ERR_PARSE;
    if (be16(src, 14) != 0) return abi.ERR_PARSE;
    if (44 + num_tables * 20 > len) return abi.ERR_PARSE;
    const meta_offset = be32(src, 24);
    const meta_length = be32(src, 28);
    const priv_offset = be32(src, 36);
    const priv_length = be32(src, 40);
    if (meta_length > 0 and (meta_offset < 44 or meta_offset > len or meta_length > len - meta_offset)) return abi.ERR_PARSE;
    if (priv_length > 0 and (priv_offset < 44 or priv_offset > len or priv_length > len - priv_offset)) return abi.ERR_PARSE;
    if (meta_length == 0 and meta_offset != 0) return abi.ERR_PARSE;
    if (priv_length == 0 and priv_offset != 0) return abi.ERR_PARSE;
    var total: usize = 12 + num_tables * 16;
    var i: usize = 0;
    while (i < num_tables) : (i += 1) {
        const rec = 44 + i * 20;
        const offset = be32(src, rec + 4);
        const comp_len = be32(src, rec + 8);
        const orig_len = be32(src, rec + 12);
        if (orig_len > 256 * 1024 * 1024) return abi.ERR_PARSE;
        if (comp_len > orig_len) return abi.ERR_PARSE;
        if (comp_len > 0 and offset < 44 + num_tables * 20) return abi.ERR_PARSE;
        if (offset > len or comp_len > len - offset) return abi.ERR_PARSE;
        for (0..i) |j| {
            const prev = 44 + j * 20;
            if (src[rec] == src[prev] and src[rec + 1] == src[prev + 1] and src[rec + 2] == src[prev + 2] and src[rec + 3] == src[prev + 3]) return abi.ERR_PARSE;
        }
        total += (orig_len + 3) & ~@as(usize, 3);
        if (total > 512 * 1024 * 1024) return abi.ERR_PARSE;
    }
    const declared_sfnt = be32(src, 16);
    if (declared_sfnt != 0 and declared_sfnt != total) return abi.ERR_PARSE;
    const buf = abi.allocBytes(total) orelse return abi.ERR_OOM;
    put32(buf, 0, flavor);
    put16(buf, 4, num_tables);
    var search_range: u32 = 1;
    var entry_selector: u32 = 0;
    while (search_range * 2 <= num_tables) {
        search_range *= 2;
        entry_selector += 1;
    }
    put16(buf, 6, search_range * 16);
    put16(buf, 8, entry_selector);
    put16(buf, 10, num_tables * 16 - search_range * 16);
    var cursor: usize = 12 + num_tables * 16;
    i = 0;
    while (i < num_tables) : (i += 1) {
        const rec = 44 + i * 20;
        const offset = be32(src, rec + 4);
        const comp_len = be32(src, rec + 8);
        const orig_len = be32(src, rec + 12);
        const checksum = be32(src, rec + 16);
        if (offset > len or comp_len > len - offset) {
            c.free(@ptrCast(buf));
            return abi.ERR_PARSE;
        }
        const dir = 12 + i * 16;
        _ = c.memcpy(buf + dir, src + rec, 4);
        put32(buf, dir + 4, checksum);
        put32(buf, dir + 8, @intCast(cursor));
        put32(buf, dir + 12, orig_len);
        if (comp_len == orig_len) {
            _ = c.memcpy(buf + cursor, src + offset, orig_len);
        } else {
            var inflated: ?*u8 = null;
            var inflated_len: usize = 0;
            const rc = if_zlib_decompress(src + offset, comp_len, &inflated, &inflated_len);
            if (rc != abi.OK or inflated == null or inflated_len != orig_len) {
                c.free(@ptrCast(inflated));
                c.free(@ptrCast(buf));
                return abi.ERR_PARSE;
            }
            _ = c.memcpy(buf + cursor, inflated.?, orig_len);
            c.free(@ptrCast(inflated));
        }
        var pad = cursor + orig_len;
        cursor += (orig_len + 3) & ~@as(usize, 3);
        while (pad < cursor) : (pad += 1) buf[pad] = 0;
    }
    out_data.* = buf;
    out_len.* = total;
    return abi.OK;
}
export fn if_font_woff_decode(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const src = data orelse return abi.ERR_INVALID;
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    if (len < 4 or src[0] != 'w' or src[1] != 'O' or src[2] != 'F' or src[3] != 'F') return abi.ERR_UNSUPPORTED;
    return woffDecode(src, len, od, ol);
}
fn releaseSharedData(shared: *SharedData) void {
    if (shared.refs > 1) {
        shared.refs -= 1;
        return;
    }
    if (shared.map_len > 0) {
        fontMunmap(@ptrCast(shared.data), shared.map_len);
    } else {
        c.free(@ptrCast(shared.data));
    }
    c.free(@ptrCast(shared));
}
fn makeSharedData(data: [*]u8, len: usize, map_len: usize) ?*SharedData {
    const shared = abi.create(SharedData) orelse return null;
    shared.data = data;
    shared.len = len;
    shared.map_len = map_len;
    shared.refs = 1;
    return shared;
}
fn decodeFontBytes(src: [*]const u8, len: usize, out_src: *[*]const u8, out_len: *usize, out_decoded: *?[*]u8) c_int {
    out_src.* = src;
    out_len.* = len;
    out_decoded.* = null;
    if (len >= 4 and src[0] == 'w' and src[1] == 'O' and src[2] == 'F' and src[3] == '2') {
        var decoded: ?[*]u8 = null;
        var decoded_len: usize = 0;
        const wrc = if_font_woff2_decode(src, len, &decoded, &decoded_len);
        if (wrc != abi.OK) return wrc;
        out_decoded.* = decoded;
        out_src.* = decoded.?;
        out_len.* = decoded_len;
    } else if (len >= 4 and src[0] == 'w' and src[1] == 'O' and src[2] == 'F' and src[3] == 'F') {
        var decoded: ?[*]u8 = null;
        var decoded_len: usize = 0;
        const wrc = woffDecode(src, len, &decoded, &decoded_len);
        if (wrc != abi.OK) return wrc;
        out_decoded.* = decoded;
        out_src.* = decoded.?;
        out_len.* = decoded_len;
    }
    return abi.OK;
}
export fn if_font_data_create(data: ?[*]const u8, len: usize, out: ?*?*SharedData) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = null;
    const src = data orelse return abi.ERR_INVALID;
    if (len < 12 or len > 512 * 1024 * 1024) return abi.ERR_INVALID;
    var effective_src: [*]const u8 = src;
    var effective_len: usize = len;
    var decoded: ?[*]u8 = null;
    const drc = decodeFontBytes(src, len, &effective_src, &effective_len, &decoded);
    if (drc != abi.OK) return drc;
    const copy = if (decoded) |owned| owned else blk: {
        const fresh = abi.allocBytes(effective_len) orelse return abi.ERR_OOM;
        _ = c.memcpy(fresh, effective_src, effective_len);
        break :blk fresh;
    };
    const shared = makeSharedData(copy, effective_len, 0) orelse {
        c.free(@ptrCast(copy));
        return abi.ERR_OOM;
    };
    o.* = shared;
    return abi.OK;
}
export fn if_font_data_destroy(blob: ?*SharedData) callconv(.c) void {
    const shared = blob orelse return;
    releaseSharedData(shared);
}
export fn if_font_load_shared(blob: ?*SharedData, face_index: c_int, out: ?*?*Font) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = null;
    const shared = blob orelse return abi.ERR_INVALID;
    if (face_index < 0) return abi.ERR_INVALID;
    shared.refs += 1;
    return parseFontData(shared.data, shared.len, shared.map_len, face_index, o, shared);
}
export fn if_font_data_ref_count(font: ?*const Font) callconv(.c) usize {
    const f = font orelse return 0;
    if (f.shared) |shared| return shared.refs;
    return 1;
}
export fn if_font_load_memory(data: ?[*]const u8, len: usize, face_index: c_int, out: ?*?*Font) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = null;
    const src = data orelse return abi.ERR_INVALID;
    if (len < 12 or len > 512 * 1024 * 1024 or face_index < 0) return abi.ERR_INVALID;
    var effective_src: [*]const u8 = src;
    var effective_len: usize = len;
    var decoded: ?[*]u8 = null;
    const drc = decodeFontBytes(src, len, &effective_src, &effective_len, &decoded);
    if (drc != abi.OK) return drc;
    const copy = if (decoded) |owned| owned else blk: {
        const fresh = abi.allocBytes(effective_len) orelse return abi.ERR_OOM;
        _ = c.memcpy(fresh, effective_src, effective_len);
        break :blk fresh;
    };
    return parseFontData(copy, effective_len, 0, face_index, o, null);
}
fn parseFontData(data: [*]u8, len: usize, map_len: usize, face_index: c_int, o: *?*Font, shared_in: ?*SharedData) c_int {
    const shared = shared_in orelse makeSharedData(data, len, map_len) orelse {
        if (map_len > 0) {
            fontMunmap(@ptrCast(data), map_len);
        } else {
            c.free(@ptrCast(data));
        }
        return abi.ERR_OOM;
    };
    const f = abi.create(Font) orelse {
        releaseSharedData(shared);
        return abi.ERR_OOM;
    };
    f.data = data;
    f.len = len;
    f.map_len = map_len;
    f.shared = shared;
    f.base = 0;
    f.face_index = face_index;
    f.face_style = -1;
    f.face_size_adjust = 100;
    f.face_ascent_override = -1;
    f.face_descent_override = -1;
    f.face_line_gap_override = -1;
    f.units_per_em = 1000;
    f.weight_class = 400;
    f.width_class = 5;
    f.face_count = 1;
    if (tagEq(f, 0, "ttcf")) {
        const version_major = rd32(f, 4) >> 16;
        const nfonts = rd32(f, 8);
        if ((version_major != 1 and version_major != 2) or nfonts == 0 or nfonts > 1024 or 12 + @as(usize, nfonts) * 4 > f.len) {
            destroyFont(f);
            return abi.ERR_PARSE;
        }
        if (face_index < 0 or face_index >= @as(c_int, @intCast(nfonts))) {
            destroyFont(f);
            return abi.ERR_NOT_FOUND;
        }
        f.face_count = nfonts;
        f.base = rd32(f, 12 + @as(usize, @intCast(face_index)) * 4);
    } else if (face_index != 0) {
        destroyFont(f);
        return abi.ERR_NOT_FOUND;
    }
    if (f.base + 12 > f.len) {
        destroyFont(f);
        return abi.ERR_PARSE;
    }
    const sfnt = rd32(f, f.base);
    const is_otf = tagEq(f, f.base, "OTTO");
    if (sfnt != 0x00010000 and !is_otf and !tagEq(f, f.base, "true") and !tagEq(f, f.base, "typ1")) {
        destroyFont(f);
        return abi.ERR_UNSUPPORTED;
    }
    const num_tables = rd16(f, f.base + 4);
    if (num_tables == 0 or num_tables > 512 or f.base + 12 + @as(usize, num_tables) * 16 > f.len) {
        destroyFont(f);
        return abi.ERR_PARSE;
    }
    var i: u32 = 0;
    while (i < num_tables) : (i += 1) {
        const rec = f.base + 12 + @as(usize, i) * 16;
        if (rec + 16 > f.len) break;
        var tag: [4]u8 = .{ f.data[rec], f.data[rec + 1], f.data[rec + 2], f.data[rec + 3] };
        if (!isKnownTag(&tag)) continue;
        const off = rd32(f, rec + 8);
        const tlen = rd32(f, rec + 12);
        if (off > f.len or tlen > f.len - off) continue;
        const t = tableFor(f, &tag);
        t.off = off;
        t.len = tlen;
        t.present = true;
    }
    if (!f.head.present or !f.maxp.present or !f.cmap.present) {
        destroyFont(f);
        return abi.ERR_PARSE;
    }
    if (!f.cff.present and !f.cff2.present and (!f.glyf.present or !f.loca.present) and !f.cbdt.present and !f.sbix.present and !f.colr.present and !f.svg.present) {
        destroyFont(f);
        return abi.ERR_UNSUPPORTED;
    }
    if (f.head.len < 20 or f.maxp.len < 6) {
        destroyFont(f);
        return abi.ERR_PARSE;
    }
    f.units_per_em = rd16(f, f.head.off + 18);
    if (f.units_per_em == 0 or f.units_per_em > 65535) f.units_per_em = 1000;
    f.x_min = rdi16(f, f.head.off + 36);
    f.y_min = rdi16(f, f.head.off + 38);
    f.x_max = rdi16(f, f.head.off + 40);
    f.y_max = rdi16(f, f.head.off + 42);
    f.mac_style = rd16(f, f.head.off + 44);
    f.index_to_loc = rdi16(f, f.head.off + 50);
    if (f.hhea.present and f.hhea.len >= 36) {
        f.ascender = rdi16(f, f.hhea.off + 4);
        f.descender = rdi16(f, f.hhea.off + 6);
        f.line_gap = rdi16(f, f.hhea.off + 8);
        f.num_h_metrics = rd16(f, f.hhea.off + 34);
    } else {
        f.ascender = @intCast(f.units_per_em * 4 / 5);
        f.descender = -@as(i32, @intCast(f.units_per_em / 5));
        f.num_h_metrics = 0;
    }
    f.num_glyphs = rd16(f, f.maxp.off + 4);
    if (f.num_glyphs == 0) {
        destroyFont(f);
        return abi.ERR_PARSE;
    }
    if (f.os2.present and f.os2.len >= 10) {
        f.weight_class = rd16(f, f.os2.off + 4);
        f.width_class = rd16(f, f.os2.off + 6);
        if (f.os2.len >= 64) f.fs_selection = rd16(f, f.os2.off + 62);
        if (f.os2.len >= 72) {
            const typo_asc = rdi16(f, f.os2.off + 68);
            const typo_desc = rdi16(f, f.os2.off + 70);
            if (typo_asc != 0) f.ascender = typo_asc;
            if (typo_desc != 0) f.descender = typo_desc;
            if (f.os2.len >= 74) f.line_gap = rdi16(f, f.os2.off + 72);
        }
        if (f.os2.len >= 90) {
            f.x_height = rdi16(f, f.os2.off + 86);
            f.cap_height = rdi16(f, f.os2.off + 88);
        }
    }
    if (!chooseCmap(f)) {
        destroyFont(f);
        return abi.ERR_UNSUPPORTED;
    }
    parseCff(f);
    parseCff2(f);
    o.* = f;
    return abi.OK;
}

const FontFileCacheEntry = struct {
    used: bool = false,
    path: ?[*:0]u8 = null,
    size: usize = 0,
    head_hash: u64 = 0,
    tick: u64 = 0,
    shared: ?*SharedData = null,
};
var font_file_cache: [24]FontFileCacheEntry = @splat(.{});
var font_file_cache_tick: u64 = 0;
fn fontHeadHash(file: ?*anyopaque, size: usize) u64 {
    var buf: [4096]u8 = undefined;
    const want = @min(size, buf.len);
    if (c.fseek(file, 0, 0) != 0) return 0;
    const got = c.fread(&buf, 1, want, file);
    var h: u64 = 1469598103934665603 ^ @as(u64, @intCast(size));
    for (0..got) |i| h = (h ^ buf[i]) *% 1099511628211;
    return h | 1;
}
fn fontFileCacheEvictOne() bool {
    var victim: ?usize = null;
    var oldest: u64 = ~@as(u64, 0);
    for (0..font_file_cache.len) |i| {
        if (font_file_cache[i].used and font_file_cache[i].tick < oldest) {
            oldest = font_file_cache[i].tick;
            victim = i;
        }
    }
    const v = victim orelse return false;
    c.free(@ptrCast(font_file_cache[v].path));
    if (font_file_cache[v].shared) |shared| releaseSharedData(shared);
    font_file_cache[v] = .{};
    return true;
}
fn fontFileCacheHeapBytes() usize {
    var total: usize = 0;
    for (0..font_file_cache.len) |i| {
        if (font_file_cache[i].used) {
            if (font_file_cache[i].shared) |shared| {
                if (shared.map_len == 0) total += shared.len;
            }
        }
    }
    return total;
}
fn fontFileCacheLookup(path: [*:0]const u8, size: usize, head_hash: u64) ?*SharedData {
    for (0..font_file_cache.len) |i| {
        const e = &font_file_cache[i];
        if (e.used and e.size == size and e.head_hash == head_hash and e.path != null and c.strcmp(e.path.?, path) == 0) {
            font_file_cache_tick += 1;
            e.tick = font_file_cache_tick;
            return e.shared;
        }
    }
    return null;
}
fn fontFileCacheStore(path: [*:0]const u8, size: usize, head_hash: u64, shared: *SharedData) void {
    if (shared.map_len == 0 and shared.len > 64 * 1024 * 1024) return;
    for (0..font_file_cache.len) |i| {
        const e = &font_file_cache[i];
        if (e.used and e.path != null and c.strcmp(e.path.?, path) == 0) {
            c.free(@ptrCast(e.path));
            if (e.shared) |old| releaseSharedData(old);
            e.* = .{};
        }
    }
    while (shared.map_len == 0 and fontFileCacheHeapBytes() + shared.len > 64 * 1024 * 1024) {
        if (!fontFileCacheEvictOne()) return;
    }
    var slot: ?usize = null;
    for (0..font_file_cache.len) |i| {
        if (!font_file_cache[i].used) {
            slot = i;
            break;
        }
    }
    if (slot == null) {
        if (!fontFileCacheEvictOne()) return;
        for (0..font_file_cache.len) |i| {
            if (!font_file_cache[i].used) {
                slot = i;
                break;
            }
        }
    }
    const idx = slot orelse return;
    const path_copy = abi.dupeZ(path) orelse return;
    shared.refs += 1;
    font_file_cache_tick += 1;
    font_file_cache[idx] = .{ .used = true, .path = path_copy, .size = size, .head_hash = head_hash, .tick = font_file_cache_tick, .shared = shared };
}
export fn if_font_load_file(path: ?[*:0]const u8, face_index: c_int, out: ?*?*Font) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = null;
    const p = path orelse return abi.ERR_INVALID;
    if (face_index < 0) return abi.ERR_INVALID;
    last_file_errno = 0;
    last_file_stage = 0;
    last_mmap_errno = 0;
    const file = fontFopen(p, "rb") orelse {
        noteFileError(1);
        return abi.ERR_IO;
    };
    defer _ = c.fclose(file);
    if (c.fseek(file, 0, 2) != 0) {
        noteFileError(2);
        return abi.ERR_IO;
    }
    const size = c.ftell(file);
    if (size < 12 or size > 512 * 1024 * 1024) {
        if (size < 0) {
            noteFileError(3);
        } else {
            last_file_stage = 3;
            last_file_errno = 0;
        }
        return abi.ERR_IO;
    }
    const total: usize = @intCast(size);
    const head_hash = fontHeadHash(file, total);
    if (fontFileCacheLookup(p, total, head_hash)) |shared| {
        shared.refs += 1;
        return parseFontData(shared.data, shared.len, shared.map_len, face_index, o, shared);
    }
    if (fontMmapFile(file, total)) |mapped| {
        if (mapped[0] == 'w' and mapped[1] == 'O' and mapped[2] == 'F' and (mapped[3] == 'F' or mapped[3] == '2')) {
            const rc = if_font_load_memory(mapped, total, face_index, o);
            fontMunmap(@ptrCast(mapped), total);
            if (rc == abi.OK and o.* != null and o.*.?.shared != null) fontFileCacheStore(p, total, head_hash, o.*.?.shared.?);
            return rc;
        }
        const rc = parseFontData(mapped, total, total, face_index, o, null);
        if (rc == abi.OK and o.* != null and o.*.?.shared != null) fontFileCacheStore(p, total, head_hash, o.*.?.shared.?);
        return rc;
    }
    if (c.fseek(file, 0, 0) != 0) {
        noteFileError(2);
        return abi.ERR_IO;
    }
    const buf = abi.allocBytes(total) orelse return abi.ERR_OOM;
    if (c.fread(buf, 1, total, file) != total) {
        noteFileError(4);
        c.free(@ptrCast(buf));
        return abi.ERR_IO;
    }
    if (buf[0] == 'w' and buf[1] == 'O' and buf[2] == 'F' and (buf[3] == 'F' or buf[3] == '2')) {
        const rc = if_font_load_memory(buf, total, face_index, o);
        c.free(@ptrCast(buf));
        if (rc == abi.OK and o.* != null and o.*.?.shared != null) fontFileCacheStore(p, total, head_hash, o.*.?.shared.?);
        return rc;
    }
    const rc = parseFontData(buf, total, 0, face_index, o, null);
    if (rc == abi.OK and o.* != null and o.*.?.shared != null) fontFileCacheStore(p, total, head_hash, o.*.?.shared.?);
    return rc;
}
export fn if_font_file_face_count(path: ?[*:0]const u8) callconv(.c) c_int {
    const p = path orelse return abi.ERR_INVALID;
    last_file_errno = 0;
    last_file_stage = 0;
    const file = fontFopen(p, "rb") orelse {
        noteFileError(1);
        return abi.ERR_IO;
    };
    defer _ = c.fclose(file);
    var header: [12]u8 = @splat(0);
    if (c.fread(&header, 1, header.len, file) != header.len) {
        noteFileError(4);
        return abi.ERR_IO;
    }
    if (header[0] == 't' and header[1] == 't' and header[2] == 'c' and header[3] == 'f') {
        const version_major = be32(&header, 4) >> 16;
        const nfonts = be32(&header, 8);
        if ((version_major != 1 and version_major != 2) or nfonts == 0 or nfonts > 1024) return abi.ERR_PARSE;
        return @intCast(nfonts);
    }
    if (header[0] == 'w' and header[1] == 'O' and header[2] == 'F' and header[3] == '2') {
        if (c.fseek(file, 0, 2) != 0) return abi.ERR_IO;
        const size = c.ftell(file);
        if (size < 48) return abi.ERR_PARSE;
        const read_len: usize = @min(@as(usize, @intCast(size)), 1024 * 1024);
        const buf = abi.allocBytes(read_len) orelse return abi.ERR_OOM;
        defer c.free(@ptrCast(buf));
        if (c.fseek(file, 0, 0) != 0) return abi.ERR_IO;
        if (c.fread(buf, 1, read_len, file) != read_len) return abi.ERR_IO;
        return woff2.if_font_woff2_face_count(buf, read_len);
    }
    if (header[0] == 'w' and header[1] == 'O' and header[2] == 'F') return 1;
    return 1;
}

pub const FontIndexInfo = extern struct {
    face_index: c_int,
    weight: c_int,
    width_class: c_int,
    style: c_int,
    units_per_em: c_int,
    num_glyphs: c_int,
    ascender: c_int,
    descender: c_int,
    has_color: bool,
    is_variable: bool,
    file_size: usize,
    head_hash: u64,
};
const FONT_COVERAGE_BYTES: usize = 272;
const FontIndexEntry = struct {
    path: ?[*:0]u8 = null,
    family: ?[*:0]u8 = null,
    style_name: ?[*:0]u8 = null,
    face_index: c_int = 0,
    weight: c_int = 400,
    width_class: c_int = 5,
    style: c_int = 0,
    units_per_em: c_int = 1000,
    num_glyphs: c_int = 0,
    ascender: c_int = 0,
    descender: c_int = 0,
    has_color: bool = false,
    is_variable: bool = false,
    file_size: usize = 0,
    head_hash: u64 = 0,
    coverage: [FONT_COVERAGE_BYTES]u8 = @splat(0),
};
var font_index_entries: ?[*]FontIndexEntry = null;
var font_index_entries_len: usize = 0;
var font_index_entries_cap: usize = 0;
var font_index_hash: [16384]i32 = @splat(-1);
fn fontIndexHashKey(path: [*:0]const u8, face_index: c_int) usize {
    var h: u64 = 1469598103934665603 ^ @as(u64, @bitCast(@as(i64, face_index))) *% 1099511628211;
    var i: usize = 0;
    while (path[i] != 0) : (i += 1) h = (h ^ path[i]) *% 1099511628211;
    h ^= h >> 29;
    return @intCast(h & 16383);
}
fn fontIndexHashInsert(path: [*:0]const u8, face_index: c_int, index: usize) void {
    var slot = fontIndexHashKey(path, face_index);
    for (0..font_index_hash.len) |_| {
        if (font_index_hash[slot] < 0) {
            font_index_hash[slot] = @intCast(index);
            return;
        }
        slot = (slot + 1) & 16383;
    }
}
fn fontIndexHashRebuild() void {
    font_index_hash = @splat(-1);
    if (font_index_entries) |entries| {
        for (0..font_index_entries_len) |i| {
            if (entries[i].path) |path| fontIndexHashInsert(path, entries[i].face_index, i);
        }
    }
}
fn fontIndexFreeEntry(e: *FontIndexEntry) void {
    c.free(@ptrCast(e.path));
    c.free(@ptrCast(e.family));
    c.free(@ptrCast(e.style_name));
    e.* = .{};
}
export fn if_font_index_clear() callconv(.c) void {
    if (font_index_entries) |entries| {
        for (0..font_index_entries_len) |i| fontIndexFreeEntry(&entries[i]);
        c.free(@ptrCast(entries));
    }
    font_index_entries = null;
    font_index_entries_len = 0;
    font_index_entries_cap = 0;
    font_index_hash = @splat(-1);
}
export fn if_font_index_count() callconv(.c) usize {
    return font_index_entries_len;
}
fn coverageMarkRange(blocks: *[FONT_COVERAGE_BYTES]u8, start_in: u32, end_in: u32) void {
    const start = @min(start_in, 0x10FFFF);
    const end = @min(end_in, 0x10FFFF);
    if (end < start) return;
    var block = start / 512;
    const last = end / 512;
    while (block <= last) : (block += 1) {
        blocks[block / 8] |= @as(u8, 1) << @intCast(block % 8);
    }
}
fn fontCoverageBlocks(f: *const Font, blocks: *[FONT_COVERAGE_BYTES]u8) void {
    blocks.* = @splat(0);
    switch (f.cmap_format) {
        12, 13 => {
            if (f.cmap_off + 16 > f.len) return;
            const groups = @min(rd32(f, f.cmap_off + 12), 1000000);
            for (0..groups) |i| {
                const rec = f.cmap_off + 16 + i * 12;
                if (rec + 12 > f.cmap.off + f.cmap.len) break;
                coverageMarkRange(blocks, rd32(f, rec), rd32(f, rec + 4));
            }
        },
        8 => {
            if (f.cmap_off + 8204 > f.len) return;
            const groups = @min(rd32(f, f.cmap_off + 8200), 1000000);
            for (0..groups) |i| {
                const rec = f.cmap_off + 8204 + i * 12;
                if (rec + 12 > f.cmap.off + f.cmap.len) break;
                coverageMarkRange(blocks, rd32(f, rec), rd32(f, rec + 4));
            }
        },
        4 => {
            if (f.cmap_off + 14 > f.len) return;
            const seg_count = rd16o(f, f.cmap_off + 6) / 2;
            if (seg_count == 0 or seg_count > 32768) return;
            const end_codes = f.cmap_off + 14;
            const start_codes = end_codes + @as(usize, seg_count) * 2 + 2;
            for (0..seg_count) |i| {
                const end = rd16o(f, end_codes + i * 2);
                const start = rd16o(f, start_codes + i * 2);
                if (start == 0xFFFF and end == 0xFFFF) continue;
                coverageMarkRange(blocks, start, end);
            }
        },
        6 => {
            if (f.cmap_off + 10 > f.len) return;
            const first = rd16o(f, f.cmap_off + 6);
            const count = rd16o(f, f.cmap_off + 8);
            if (count > 0) coverageMarkRange(blocks, first, first + count - 1);
        },
        10 => {
            if (f.cmap_off + 20 > f.len) return;
            const start = rd32(f, f.cmap_off + 12);
            const count = rd32(f, f.cmap_off + 16);
            if (count > 0) coverageMarkRange(blocks, start, start + count - 1);
        },
        0 => coverageMarkRange(blocks, 0, 255),
        2 => {
            if (f.cmap_off + 518 > f.len) return;
            for (0..256) |high| {
                const sub_idx = rd16o(f, f.cmap_off + 6 + high * 2);
                if (sub_idx == 0 and high != 0) continue;
                const sub = f.cmap_off + 518 + sub_idx;
                if (sub + 8 > f.cmap.off + f.cmap.len) continue;
                const first = rd16o(f, sub);
                const count = rd16o(f, sub + 2);
                if (count == 0 or first > 255) continue;
                const last = @min(first + count - 1, 255);
                coverageMarkRange(blocks, @intCast(high * 256 + first), @intCast(high * 256 + last));
            }
        },
        else => {},
    }
}
fn containsIgnoreCase(haystack: [*:0]const u8, needle: []const u8) bool {
    const n = c.strlen(haystack);
    if (needle.len == 0 or n < needle.len) return false;
    var i: usize = 0;
    while (i + needle.len <= n) : (i += 1) {
        var ok = true;
        for (0..needle.len) |j| {
            var a = haystack[i + j];
            var b = needle[j];
            if (a >= 'A' and a <= 'Z') a += 32;
            if (b >= 'A' and b <= 'Z') b += 32;
            if (a != b) {
                ok = false;
                break;
            }
        }
        if (ok) return true;
    }
    return false;
}
const FontCoverageCache = struct {
    cmap_off: usize = 0,
    cmap_len: usize = 0,
    cmap_format: u32 = 0,
    cmap_hash: u64 = 0,
    valid: bool = false,
    blocks: [FONT_COVERAGE_BYTES]u8 = @splat(0),
};
fn fontCmapSampleHash(f: *const Font) u64 {
    var h: u64 = 1469598103934665603 ^ @as(u64, @intCast(f.cmap.len));
    if (f.cmap.len == 0 or f.cmap.off >= f.len) return h;
    const avail = @min(f.cmap.len, f.len - f.cmap.off);
    const starts = [3]usize{ 0, if (avail > 256) avail / 2 - 128 else 0, if (avail > 256) avail - 256 else 0 };
    for (starts) |start| {
        const n = @min(avail - start, 256);
        for (0..n) |i| h = (h ^ f.data[f.cmap.off + start + i]) *% 1099511628211;
    }
    return h;
}
fn fontIndexFillFromFont(e: *FontIndexEntry, path: [*:0]const u8, face_index: c_int, f: *const Font, file_size: usize, head_hash: u64) bool {
    return fontIndexFillFromFontCov(e, path, face_index, f, file_size, head_hash, null);
}
fn fontIndexFillFromFontCov(e: *FontIndexEntry, path: [*:0]const u8, face_index: c_int, f: *const Font, file_size: usize, head_hash: u64, cov_cache: ?*[4]FontCoverageCache) bool {
    ensureNames(f);
    const path_copy = abi.dupeZ(path) orelse return false;
    const family_copy: ?[*:0]u8 = if (f.family) |fam| abi.dupeZ(fam) else null;
    if (f.family != null and family_copy == null) {
        c.free(@ptrCast(path_copy));
        return false;
    }
    const style_copy: ?[*:0]u8 = if (f.style) |sty| abi.dupeZ(sty) else null;
    if (f.style != null and style_copy == null) {
        c.free(@ptrCast(path_copy));
        c.free(@ptrCast(family_copy));
        return false;
    }
    fontIndexFreeEntry(e);
    e.path = path_copy;
    e.family = family_copy;
    e.style_name = style_copy;
    e.face_index = face_index;
    e.weight = @intCast(f.weight_class);
    e.width_class = @intCast(f.width_class);
    e.style = 0;
    if ((f.mac_style & 2) != 0 or (f.fs_selection & 1) != 0) e.style = 1;
    if (f.style) |sty| {
        if (containsIgnoreCase(sty, "oblique")) e.style = 2;
    }
    e.units_per_em = @intCast(f.units_per_em);
    e.num_glyphs = @intCast(f.num_glyphs);
    e.ascender = f.ascender;
    e.descender = f.descender;
    e.has_color = if_font_has_color(f);
    e.is_variable = f.fvar.present;
    e.file_size = file_size;
    e.head_hash = head_hash;
    if (cov_cache) |cc| {
        const cmap_hash = fontCmapSampleHash(f);
        for (0..cc.len) |ci| {
            if (cc[ci].valid and cc[ci].cmap_off == f.cmap_off and cc[ci].cmap_len == f.cmap.len and cc[ci].cmap_format == f.cmap_format and cc[ci].cmap_hash == cmap_hash) {
                e.coverage = cc[ci].blocks;
                return true;
            }
        }
        fontCoverageBlocks(f, &e.coverage);
        var slot: usize = 0;
        for (0..cc.len) |ci| {
            if (!cc[ci].valid) {
                slot = ci;
                break;
            }
            slot = ((f.cmap_off >> 4) ^ (f.cmap.len >> 6) ^ f.cmap_format) & 3;
        }
        cc[slot].cmap_off = f.cmap_off;
        cc[slot].cmap_len = f.cmap.len;
        cc[slot].cmap_format = f.cmap_format;
        cc[slot].cmap_hash = cmap_hash;
        cc[slot].blocks = e.coverage;
        cc[slot].valid = true;
        return true;
    }
    fontCoverageBlocks(f, &e.coverage);
    return true;
}
fn fontIndexSlot(path: [*:0]const u8, face_index: c_int) ?*FontIndexEntry {
    if (font_index_entries) |entries| {
        var slot = fontIndexHashKey(path, face_index);
        for (0..font_index_hash.len) |_| {
            const idx = font_index_hash[slot];
            if (idx < 0) break;
            const e = &entries[@intCast(idx)];
            if (e.path == null) {
                fontIndexHashInsert(path, face_index, @intCast(idx));
                return e;
            }
            if (e.face_index == face_index and c.strcmp(e.path.?, path) == 0) return e;
            slot = (slot + 1) & 16383;
        }
    }
    if (font_index_entries_len >= 8192) return null;
    if (font_index_entries_len >= font_index_entries_cap) {
        const ncap = if (font_index_entries_cap == 0) 64 else font_index_entries_cap * 2;
        const raw = c.realloc(@ptrCast(font_index_entries), ncap * @sizeOf(FontIndexEntry)) orelse return null;
        font_index_entries = @ptrCast(@alignCast(raw));
        for (font_index_entries_cap..ncap) |i| font_index_entries.?[i] = .{};
        font_index_entries_cap = ncap;
    }
    const index = font_index_entries_len;
    const e = &font_index_entries.?[index];
    font_index_entries_len += 1;
    e.* = .{};
    fontIndexHashInsert(path, face_index, index);
    return e;
}
fn fontFileSizeHash(path: [*:0]const u8, out_size: *usize, out_hash: *u64) bool {
    out_size.* = 0;
    out_hash.* = 0;
    const file = fontFopen(path, "rb") orelse return false;
    defer _ = c.fclose(file);
    if (c.fseek(file, 0, 2) != 0) return false;
    const size = c.ftell(file);
    if (size < 0) return false;
    out_size.* = @intCast(size);
    out_hash.* = fontHeadHash(file, out_size.*);
    return true;
}
export fn if_font_index_add_file(path: ?[*:0]const u8, out_added: ?*usize) callconv(.c) c_int {
    const p = path orelse return abi.ERR_INVALID;
    if (out_added) |o| o.* = 0;
    var file_size: usize = 0;
    var head_hash: u64 = 0;
    if (!fontFileSizeHash(p, &file_size, &head_hash)) return abi.ERR_IO;
    var faces = if_font_file_face_count(p);
    if (faces == abi.ERR_UNSUPPORTED) faces = 1;
    if (faces <= 0) return faces;
    var added: usize = 0;
    var face: c_int = 0;
    var shared: ?*SharedData = null;
    var cov_cache: [4]FontCoverageCache = @splat(.{});
    while (face < faces) : (face += 1) {
        var font: ?*Font = null;
        const rc = if (shared) |sh| if_font_load_shared(sh, face, &font) else if_font_load_file(p, face, &font);
        if (rc != abi.OK or font == null) continue;
        if (shared == null) {
            if (font.?.shared) |sh| {
                sh.refs += 1;
                shared = sh;
            }
        }
        const e = fontIndexSlot(p, face);
        if (e) |entry| {
            if (fontIndexFillFromFontCov(entry, p, face, font.?, file_size, head_hash, &cov_cache)) added += 1;
        }
        destroyFont(font.?);
    }
    if (shared) |sh| releaseSharedData(sh);
    if (out_added) |o| o.* = added;
    return if (added > 0) abi.OK else abi.ERR_PARSE;
}
fn copyToBuf(src: ?[*:0]const u8, buf: ?[*]u8, cap: usize) void {
    const b = buf orelse return;
    if (cap == 0) return;
    b[0] = 0;
    const s = src orelse return;
    const n = @min(c.strlen(s), cap - 1);
    if (n > 0) _ = c.memcpy(b, s, n);
    b[n] = 0;
}
export fn if_font_index_covers(index: usize, codepoint: u32) callconv(.c) bool {
    if (index >= font_index_entries_len or font_index_entries == null or codepoint > 0x10FFFF) return false;
    const block = codepoint / 512;
    return (font_index_entries.?[index].coverage[block / 8] >> @intCast(block % 8)) & 1 != 0;
}

fn fontNameEqCi(a: [*]const u8, alen: usize, b: [*]const u8, blen: usize) bool {
    if (alen != blen) return false;
    for (0..blen) |i| {
        var ca = a[i];
        var cb = b[i];
        if (ca >= 'A' and ca <= 'Z') ca += 32;
        if (cb >= 'A' and cb <= 'Z') cb += 32;
        if (ca != cb) return false;
    }
    return true;
}
fn fontNameContainsCi(hay: [*:0]const u8, needle: []const u8) bool {
    return containsIgnoreCase(hay, needle);
}
fn fontGenericMatch(entry_family: [*:0]const u8, cand: [*]const u8, cand_len: usize) bool {
    const groups = [_]struct { name: []const u8, members: []const []const u8 }{
        .{ .name = "serif", .members = &.{ "Times", "Georgia", "Noto Serif", "DejaVu Serif", "Liberation Serif", "SimSun", "Songti", "Mincho", "YuMincho", "Hiragino Mincho", "Palatino", "Garamond" } },
        .{ .name = "sans-serif", .members = &.{ "Arial", "Helvetica", "Noto Sans", "DejaVu Sans", "Liberation Sans", "Roboto", "Segoe UI", "Yu Gothic", "Hiragino Sans", "Meiryo", "PingFang", "Microsoft YaHei", "Verdana", "Tahoma" } },
        .{ .name = "system-ui", .members = &.{ "Arial", "Helvetica", "Noto Sans", "DejaVu Sans", "Roboto", "Segoe UI", "Hiragino Sans", "Yu Gothic", "PingFang", "Microsoft YaHei" } },
        .{ .name = "ui-sans-serif", .members = &.{ "Arial", "Helvetica", "Noto Sans", "Roboto", "Segoe UI", "Hiragino Sans" } },
        .{ .name = "monospace", .members = &.{ "Courier", "Menlo", "Consolas", "DejaVu Sans Mono", "Noto Sans Mono", "Liberation Mono", "Monaco", "Source Code" } },
        .{ .name = "ui-monospace", .members = &.{ "Menlo", "Consolas", "DejaVu Sans Mono", "Noto Sans Mono", "Monaco" } },
        .{ .name = "cursive", .members = &.{ "Comic Sans", "Apple Chancery", "Brush Script", "Segoe Script" } },
        .{ .name = "fantasy", .members = &.{ "Impact", "Papyrus", "Copperplate" } },
        .{ .name = "emoji", .members = &.{ "Noto Color Emoji", "Apple Color Emoji", "Segoe UI Emoji", "Twemoji" } },
        .{ .name = "math", .members = &.{ "STIX", "Cambria Math", "Latin Modern Math" } },
        .{ .name = "ui-serif", .members = &.{ "Times", "Georgia", "Noto Serif", "Hiragino Mincho", "YuMincho" } },
        .{ .name = "ui-rounded", .members = &.{ "Arial Rounded", "Hiragino Maru", "Varela Round" } },
    };
    for (groups) |g| {
        if (!fontNameEqCi(g.name.ptr, g.name.len, cand, cand_len)) continue;
        for (g.members) |m| {
            if (fontNameContainsCi(entry_family, m)) return true;
        }
        return false;
    }
    return false;
}
fn fontFamilyScore(entry_family: ?[*:0]const u8, query: ?[*:0]const u8) ?i64 {
    const q = query orelse return 0;
    if (q[0] == 0) return 0;
    const ef = entry_family orelse return null;
    const qlen = c.strlen(q);
    var start: usize = 0;
    var cand_idx: i64 = 0;
    while (start <= qlen) {
        var end = start;
        while (end < qlen and q[end] != ',') end += 1;
        var cs = start;
        var ce = end;
        while (cs < ce and (q[cs] == ' ' or q[cs] == '\t' or q[cs] == '"' or q[cs] == '\'')) cs += 1;
        while (ce > cs and (q[ce - 1] == ' ' or q[ce - 1] == '\t' or q[ce - 1] == '"' or q[ce - 1] == '\'')) ce -= 1;
        if (ce > cs) {
            if (fontNameEqCi(ef, c.strlen(ef), q + cs, ce - cs)) return cand_idx * 10;
            if (fontGenericMatch(ef, q + cs, ce - cs)) return 500 + cand_idx * 10;
        }
        if (end >= qlen) break;
        start = end + 1;
        cand_idx += 1;
    }
    return null;
}
fn fontWeightScore(entry_weight: c_int, want_weight: c_int) i64 {
    const diff: i64 = @intCast(@abs(entry_weight - want_weight));
    if (want_weight < 400) {
        return if (entry_weight > want_weight) diff * 2 else diff;
    }
    if (want_weight > 500) {
        return if (entry_weight < want_weight) diff * 2 else diff;
    }
    if (entry_weight >= want_weight and entry_weight <= 500) return diff;
    if (entry_weight < want_weight) return diff * 2 + 50;
    return diff * 2 + 100;
}
fn fontStyleScore(entry_style: c_int, want_style: c_int) i64 {
    if (want_style < 0 or entry_style == want_style) return 0;
    if ((want_style == 1 and entry_style == 2) or (want_style == 2 and entry_style == 1)) return 100;
    if (entry_style == 0) return 600;
    return 1000;
}
fn fontScriptRepCp(script_tag: u32) u32 {
    return switch (script_tag) {
        0x6C61746E => 'A',
        0x6772656B => 0x03B1,
        0x6379726C => 0x0430,
        0x61726162 => 0x0627,
        0x68656272 => 0x05D0,
        0x64657661 => 0x0905,
        0x62656E67 => 0x0985,
        0x74616D6C => 0x0B85,
        0x74656C75 => 0x0C05,
        0x6B6E6461 => 0x0C85,
        0x6D6C796D => 0x0D05,
        0x74686169 => 0x0E01,
        0x6C616F20 => 0x0E81,
        0x67656F72 => 0x10D0,
        0x61726D6E => 0x0561,
        0x68616E73, 0x68616E74, 0x68616E69 => 0x4E2D,
        0x6A70616E, 0x68697261 => 0x3042,
        0x6B616E61 => 0x30A2,
        0x6B6F7265, 0x68616E67 => 0xAC00,
        0x65746869 => 0x1200,
        0x6D6F6E67 => 0x1820,
        0x74696274 => 0x0F40,
        0x6B686D72 => 0x1780,
        0x6D796D72 => 0x1000,
        0x73696E68 => 0x0D85,
        else => 0,
    };
}
fn fontIndexScore(e: *const FontIndexEntry, index: usize, family: ?[*:0]const u8, weight: c_int, style: c_int, width_class: c_int, script_tag: u32, codepoint: c_int) ?i64 {
    if (e.path == null) return null;
    var score = fontFamilyScore(e.family, family) orelse return null;
    if (codepoint >= 0 and !if_font_index_covers(index, @intCast(codepoint))) return null;
    const want_weight = if (weight <= 0) @as(c_int, 400) else weight;
    score += fontWeightScore(e.weight, want_weight);
    score += fontStyleScore(e.style, style);
    if (width_class > 0) score += @as(i64, @intCast(@abs(e.width_class - width_class))) * 50;
    if (script_tag != 0) {
        const rep_cp = fontScriptRepCp(script_tag);
        if (rep_cp != 0 and !if_font_index_covers(index, rep_cp)) score += 5000;
    }
    return score;
}
fn fontIndexSortPairs(indices: [*]usize, scores: [*]i64, tmp_i: [*]usize, tmp_s: [*]i64, n: usize) void {
    var width: usize = 1;
    while (width < n) : (width *= 2) {
        var start: usize = 0;
        while (start < n) : (start += 2 * width) {
            const mid = @min(start + width, n);
            const end = @min(start + 2 * width, n);
            var li = start;
            var ri = mid;
            var wi = start;
            while (li < mid and ri < end) {
                const take_left = scores[li] < scores[ri] or (scores[li] == scores[ri] and indices[li] <= indices[ri]);
                if (take_left) {
                    tmp_i[wi] = indices[li];
                    tmp_s[wi] = scores[li];
                    li += 1;
                } else {
                    tmp_i[wi] = indices[ri];
                    tmp_s[wi] = scores[ri];
                    ri += 1;
                }
                wi += 1;
            }
            while (li < mid) : (li += 1) {
                tmp_i[wi] = indices[li];
                tmp_s[wi] = scores[li];
                wi += 1;
            }
            while (ri < end) : (ri += 1) {
                tmp_i[wi] = indices[ri];
                tmp_s[wi] = scores[ri];
                wi += 1;
            }
        }
        for (0..n) |i| {
            indices[i] = tmp_i[i];
            scores[i] = tmp_s[i];
        }
    }
}

const font_opendir = @extern(*const fn ([*:0]const u8) callconv(.c) ?*anyopaque, .{ .name = "opendir" });
const font_readdir = @extern(*const fn (?*anyopaque) callconv(.c) ?*anyopaque, .{ .name = "readdir" });
const font_closedir = @extern(*const fn (?*anyopaque) callconv(.c) c_int, .{ .name = "closedir" });
const font_realpath = @extern(*const fn ([*:0]const u8, ?[*]u8) callconv(.c) ?[*:0]u8, .{ .name = "realpath" });
fn fontHasFontExtension(name: [*:0]const u8) bool {
    const n = c.strlen(name);
    if (n < 4) return false;
    const exts = [_][]const u8{ ".ttf", ".otf", ".ttc", ".woff", ".woff2", ".otc", ".pfa", ".pfb" };
    for (exts) |ext| {
        if (n < ext.len) continue;
        var ok = true;
        for (0..ext.len) |i| {
            var ch = name[n - ext.len + i];
            if (ch >= 'A' and ch <= 'Z') ch += 32;
            if (ch != ext[i]) {
                ok = false;
                break;
            }
        }
        if (ok) return true;
    }
    return false;
}
var font_scan_visited: [1024]?[*:0]u8 = @splat(null);
var font_scan_visited_hash: [1024]u64 = @splat(0);
var font_scan_visited_len: usize = 0;
var font_scan_budget: usize = 0;
var font_scan_active: bool = false;
var font_scan_truncated: bool = false;
fn fontScanBegin() void {
    if (font_scan_active) return;
    font_scan_active = true;
    font_scan_visited_len = 0;
    font_scan_budget = 262144;
    font_scan_truncated = false;
}
fn fontScanEnd() void {
    if (!font_scan_active) return;
    for (0..font_scan_visited_len) |i| c.free(@ptrCast(font_scan_visited[i]));
    font_scan_visited_len = 0;
    font_scan_budget = 0;
    font_scan_active = false;
}
fn fontScanVisit(key: [*:0]const u8) bool {
    if (!font_scan_active) return true;
    const norm = struct {
        fn f(ch: u8) u8 {
            if (comptime builtin.os.tag != .windows) return ch;
            if (ch == '/') return '\\';
            if (ch >= 'A' and ch <= 'Z') return ch + 32;
            return ch;
        }
    }.f;
    var h: u64 = 1469598103934665603;
    var ki: usize = 0;
    while (key[ki] != 0) : (ki += 1) h = (h ^ norm(key[ki])) *% 1099511628211;
    for (0..font_scan_visited_len) |i| {
        if (font_scan_visited_hash[i] != h) continue;
        const stored = font_scan_visited[i].?;
        var j: usize = 0;
        var same = true;
        while (true) : (j += 1) {
            if (stored[j] != norm(key[j])) {
                same = false;
                break;
            }
            if (key[j] == 0) break;
        }
        if (same) return false;
    }
    if (font_scan_visited_len < font_scan_visited.len) {
        const n = c.strlen(key);
        if (c.malloc(n + 1)) |raw| {
            const copy: [*]u8 = @ptrCast(raw);
            for (0..n) |j| copy[j] = norm(key[j]);
            copy[n] = 0;
            font_scan_visited[font_scan_visited_len] = @ptrCast(copy);
            font_scan_visited_hash[font_scan_visited_len] = h;
            font_scan_visited_len += 1;
        } else {
            font_scan_truncated = true;
        }
    } else {
        font_scan_truncated = true;
    }
    return true;
}
fn fontIndexAddDirInner(dir_path: [*:0]const u8, recursive: bool, depth: usize, added: *usize) void {
    fontIndexAddDirInnerAnc(dir_path, recursive, depth, added, null, 0);
}
fn fontIndexAddDirInnerAnc(dir_path: [*:0]const u8, recursive: bool, depth: usize, added: *usize, ancestors: ?[*]const [*:0]const u8, n_ancestors: usize) void {
    if (depth > 6 or font_index_entries_len >= 8192) {
        font_scan_truncated = true;
        return;
    }
    if (comptime builtin.os.tag == .windows or builtin.os.tag == .uefi or builtin.os.tag == .wasi) return;
    const dir = font_opendir(dir_path) orelse return;
    defer _ = font_closedir(dir);
    const name_off: usize = comptime switch (builtin.os.tag) {
        .macos, .ios, .tvos, .watchos, .visionos => 21,
        .linux => 19,
        .freebsd, .dragonfly, .openbsd => 24,
        .netbsd => 13,
        .illumos => 18,
        else => 0,
    };
    if (name_off == 0) {
        font_scan_truncated = true;
        return;
    }
    var canon: ?[*:0]u8 = null;
    defer if (canon) |cp| c.free(@ptrCast(cp));
    if (recursive) {
        canon = font_realpath(dir_path, null);
        if (canon) |cp| {
            if (ancestors) |anc| {
                for (0..n_ancestors) |ai| {
                    if (c.strcmp(anc[ai], cp) == 0) return;
                }
            }
        }
        if (!fontScanVisit(if (canon) |cp| cp else dir_path)) return;
    }
    var guard: usize = 0;
    while (guard < 65536) : (guard += 1) {
        if (font_scan_active) {
            if (font_scan_budget == 0) {
                font_scan_truncated = true;
                break;
            }
            font_scan_budget -= 1;
        }
        const ent = font_readdir(dir) orelse break;
        const name_bytes: [*]const u8 = @as([*]const u8, @ptrCast(ent)) + name_off;
        var name_ok = name_bytes[0] != 0;
        var scan_i: usize = 0;
        while (scan_i < 1024) : (scan_i += 1) {
            if (name_bytes[scan_i] == 0) break;
            if (name_bytes[scan_i] == '/') name_ok = false;
        }
        if (scan_i >= 1024) name_ok = false;
        if (!name_ok) continue;
        const name: [*:0]const u8 = @ptrCast(name_bytes);
        if (name[0] == '.' and (name[1] == 0 or (name[1] == '.' and name[2] == 0))) continue;
        var path_buf: [4096]u8 = undefined;
        const dir_len = c.strlen(dir_path);
        const name_len = c.strlen(name);
        if (dir_len + 1 + name_len + 1 > path_buf.len) {
            font_scan_truncated = true;
            continue;
        }
        _ = c.memcpy(&path_buf, dir_path, dir_len);
        var pos = dir_len;
        if (pos == 0 or path_buf[pos - 1] != '/') {
            path_buf[pos] = '/';
            pos += 1;
        }
        _ = c.memcpy(@as([*]u8, &path_buf) + pos, name, name_len);
        pos += name_len;
        path_buf[pos] = 0;
        const full: [*:0]const u8 = @ptrCast(&path_buf);
        var handled_as_file = false;
        if (fontHasFontExtension(name)) {
            var n_added: usize = 0;
            if (if_font_index_add_file(full, &n_added) == abi.OK) {
                added.* += n_added;
                handled_as_file = true;
            }
        }
        if (!handled_as_file and recursive) {
            var next_anc: [8][*:0]const u8 = undefined;
            var n_next: usize = 0;
            if (ancestors) |anc| {
                for (0..@min(n_ancestors, 7)) |ai| {
                    next_anc[n_next] = anc[ai];
                    n_next += 1;
                }
            }
            if (canon) |cp| {
                if (n_next < next_anc.len) {
                    next_anc[n_next] = cp;
                    n_next += 1;
                }
            }
            fontIndexAddDirInnerAnc(full, recursive, depth + 1, added, &next_anc, n_next);
        }
        if (font_index_entries_len >= 8192) {
            font_scan_truncated = true;
            break;
        }
    }
    if (guard >= 65536) font_scan_truncated = true;
}
const font_FindFirstFileW = @extern(*const fn ([*:0]const u16, [*]u8) callconv(.c) ?*anyopaque, .{ .name = "FindFirstFileW" });
const font_FindNextFileW = @extern(*const fn (?*anyopaque, [*]u8) callconv(.c) c_int, .{ .name = "FindNextFileW" });
const font_FindClose = @extern(*const fn (?*anyopaque) callconv(.c) c_int, .{ .name = "FindClose" });
fn fontUtf8ToUtf16(src: [*]const u8, src_len: usize, dst: [*]u16, dst_cap: usize) ?usize {
    var si: usize = 0;
    var di: usize = 0;
    while (si < src_len) {
        const b0 = src[si];
        var cp: u32 = 0;
        var adv: usize = 0;
        if (b0 < 0x80) {
            cp = b0;
            adv = 1;
        } else if (b0 & 0xE0 == 0xC0 and si + 1 < src_len and src[si + 1] & 0xC0 == 0x80) {
            cp = (@as(u32, b0 & 0x1F) << 6) | (src[si + 1] & 0x3F);
            adv = 2;
            if (cp < 0x80) return null;
        } else if (b0 & 0xF0 == 0xE0 and si + 2 < src_len and src[si + 1] & 0xC0 == 0x80 and src[si + 2] & 0xC0 == 0x80) {
            cp = (@as(u32, b0 & 0x0F) << 12) | (@as(u32, src[si + 1] & 0x3F) << 6) | (src[si + 2] & 0x3F);
            adv = 3;
            if (cp < 0x800 or (cp >= 0xD800 and cp < 0xE000)) return null;
        } else if (b0 & 0xF8 == 0xF0 and si + 3 < src_len and src[si + 1] & 0xC0 == 0x80 and src[si + 2] & 0xC0 == 0x80 and src[si + 3] & 0xC0 == 0x80) {
            cp = (@as(u32, b0 & 0x07) << 18) | (@as(u32, src[si + 1] & 0x3F) << 12) | (@as(u32, src[si + 2] & 0x3F) << 6) | (src[si + 3] & 0x3F);
            adv = 4;
            if (cp < 0x10000 or cp > 0x10FFFF) return null;
        } else return null;
        si += adv;
        if (cp < 0x10000) {
            if (di + 1 > dst_cap) return null;
            dst[di] = @intCast(cp);
            di += 1;
        } else {
            if (di + 2 > dst_cap) return null;
            const v = cp - 0x10000;
            dst[di] = @intCast(0xD800 + (v >> 10));
            dst[di + 1] = @intCast(0xDC00 + (v & 0x3FF));
            di += 2;
        }
    }
    return di;
}
fn fontUtf16ToUtf8(src: [*]const u16, src_len: usize, dst: [*]u8, dst_cap: usize) ?usize {
    var si: usize = 0;
    var di: usize = 0;
    while (si < src_len) {
        var cp: u32 = src[si];
        si += 1;
        if (cp >= 0xD800 and cp < 0xDC00) {
            if (si >= src_len or src[si] < 0xDC00 or src[si] >= 0xE000) return null;
            cp = 0x10000 + ((cp - 0xD800) << 10) + (src[si] - 0xDC00);
            si += 1;
        } else if (cp >= 0xDC00 and cp < 0xE000) return null;
        if (cp < 0x80) {
            if (di + 1 > dst_cap) return null;
            dst[di] = @intCast(cp);
            di += 1;
        } else if (cp < 0x800) {
            if (di + 2 > dst_cap) return null;
            dst[di] = @intCast(0xC0 | (cp >> 6));
            dst[di + 1] = @intCast(0x80 | (cp & 0x3F));
            di += 2;
        } else if (cp < 0x10000) {
            if (di + 3 > dst_cap) return null;
            dst[di] = @intCast(0xE0 | (cp >> 12));
            dst[di + 1] = @intCast(0x80 | ((cp >> 6) & 0x3F));
            dst[di + 2] = @intCast(0x80 | (cp & 0x3F));
            di += 3;
        } else {
            if (di + 4 > dst_cap) return null;
            dst[di] = @intCast(0xF0 | (cp >> 18));
            dst[di + 1] = @intCast(0x80 | ((cp >> 12) & 0x3F));
            dst[di + 2] = @intCast(0x80 | ((cp >> 6) & 0x3F));
            dst[di + 3] = @intCast(0x80 | (cp & 0x3F));
            di += 4;
        }
    }
    return di;
}
fn fontIndexAddDirInnerWindows(dir_path: [*:0]const u8, recursive: bool, depth: usize, added: *usize) void {
    if (depth > 6 or font_index_entries_len >= 8192) {
        font_scan_truncated = true;
        return;
    }
    if (recursive and !fontScanVisit(dir_path)) return;
    const dir_len = c.strlen(dir_path);
    var pattern_buf: [4096]u16 = undefined;
    var plen = fontWinPathToW(dir_path, dir_len, &pattern_buf, pattern_buf.len - 2) orelse {
        font_scan_truncated = true;
        return;
    };
    if (plen == 0 or (pattern_buf[plen - 1] != '\\' and pattern_buf[plen - 1] != '/')) {
        pattern_buf[plen] = '\\';
        plen += 1;
    }
    pattern_buf[plen] = '*';
    pattern_buf[plen + 1] = 0;
    var find_data: [512]u16 = @splat(0);
    const handle = font_FindFirstFileW(@ptrCast(&pattern_buf), @ptrCast(&find_data)) orelse return;
    if (@intFromPtr(handle) == @as(usize, @bitCast(@as(isize, -1)))) return;
    defer _ = font_FindClose(handle);
    var guard: usize = 0;
    while (guard < 65536) : (guard += 1) {
        if (font_scan_active) {
            if (font_scan_budget == 0) {
                font_scan_truncated = true;
                break;
            }
            font_scan_budget -= 1;
        }
        const attrs = idxGet32(@ptrCast(&find_data), 0);
        const name16: [*]const u16 = find_data[22..].ptr;
        var name16_len: usize = 0;
        var name_ok = true;
        while (name16_len < 260) : (name16_len += 1) {
            if (name16[name16_len] == 0) break;
            if (name16[name16_len] == '/' or name16[name16_len] == '\\') name_ok = false;
        }
        if (name16_len >= 260) name_ok = false;
        var name_buf: [1024]u8 = undefined;
        const name_len_opt: ?usize = if (name_ok) fontUtf16ToUtf8(name16, name16_len, &name_buf, name_buf.len - 1) else null;
        if (name_len_opt == null) font_scan_truncated = true;
        if (name_len_opt) |name_len| {
            name_buf[name_len] = 0;
            const is_dot = (name_len == 1 and name_buf[0] == '.') or (name_len == 2 and name_buf[0] == '.' and name_buf[1] == '.');
            if (!is_dot and name_len > 0) {
                var path_buf: [4096]u8 = undefined;
                if (dir_len + 1 + name_len + 1 > path_buf.len) {
                    font_scan_truncated = true;
                } else {
                    _ = c.memcpy(&path_buf, dir_path, dir_len);
                    var pos = dir_len;
                    if (pos == 0 or (path_buf[pos - 1] != '\\' and path_buf[pos - 1] != '/')) {
                        path_buf[pos] = '\\';
                        pos += 1;
                    }
                    _ = c.memcpy(@as([*]u8, &path_buf) + pos, &name_buf, name_len);
                    pos += name_len;
                    path_buf[pos] = 0;
                    const full: [*:0]const u8 = @ptrCast(&path_buf);
                    const name: [*:0]const u8 = @ptrCast(&name_buf);
                    if (attrs & 0x10 != 0) {
                        if (recursive and attrs & 0x400 == 0) fontIndexAddDirInnerWindows(full, recursive, depth + 1, added);
                    } else if (fontHasFontExtension(name)) {
                        var n_added: usize = 0;
                        if (if_font_index_add_file(full, &n_added) == abi.OK) added.* += n_added;
                    }
                }
            }
        }
        if (font_index_entries_len >= 8192) {
            font_scan_truncated = true;
            break;
        }
        if (font_FindNextFileW(handle, @ptrCast(&find_data)) == 0) break;
    }
    if (guard >= 65536) font_scan_truncated = true;
}

const font_GetEnvironmentVariableW = @extern(*const fn ([*:0]const u16, [*]u16, u32) callconv(.c) u32, .{ .name = "GetEnvironmentVariableW" });
fn fontAddEnvDirWindows(name_w: [*:0]const u16, name_a: [*:0]const u8, suffix: []const u8, added: *usize) bool {
    var path_buf: [4096]u8 = undefined;
    var base_len: usize = 0;
    var wbuf: [2048]u16 = undefined;
    const wn = font_GetEnvironmentVariableW(name_w, &wbuf, @intCast(wbuf.len));
    if (wn >= wbuf.len) {
        font_scan_truncated = true;
        return false;
    }
    if (wn > 0 and wn < wbuf.len) {
        base_len = fontUtf16ToUtf8(&wbuf, wn, &path_buf, path_buf.len - suffix.len - 1) orelse {
            font_scan_truncated = true;
            return false;
        };
    } else if (c.getenv(name_a)) |base| {
        base_len = c.strlen(base);
        if (base_len + suffix.len + 1 > path_buf.len) return false;
        _ = c.memcpy(&path_buf, base, base_len);
    } else return false;
    if (base_len + suffix.len + 1 > path_buf.len) return false;
    _ = c.memcpy(@as([*]u8, &path_buf) + base_len, suffix.ptr, suffix.len);
    path_buf[base_len + suffix.len] = 0;
    fontIndexAddDirInnerWindows(@ptrCast(&path_buf), true, 0, added);
    return true;
}
fn idxPut16(buf: [*]u8, off: usize, v: u32) void {
    buf[off] = @intCast(v & 0xff);
    buf[off + 1] = @intCast((v >> 8) & 0xff);
}
fn idxPut32(buf: [*]u8, off: usize, v: u32) void {
    for (0..4) |i| buf[off + i] = @intCast((v >> @intCast(i * 8)) & 0xff);
}
fn idxPut64(buf: [*]u8, off: usize, v: u64) void {
    for (0..8) |i| buf[off + i] = @intCast((v >> @intCast(i * 8)) & 0xff);
}
fn idxGet16(buf: [*]const u8, off: usize) u32 {
    return @as(u32, buf[off]) | (@as(u32, buf[off + 1]) << 8);
}
fn idxGet32(buf: [*]const u8, off: usize) u32 {
    var v: u32 = 0;
    for (0..4) |i| v |= @as(u32, buf[off + i]) << @intCast(i * 8);
    return v;
}
fn idxGet64(buf: [*]const u8, off: usize) u64 {
    var v: u64 = 0;
    for (0..8) |i| v |= @as(u64, buf[off + i]) << @intCast(i * 8);
    return v;
}
const FONT_INDEX_FIXED: usize = 330;
export fn if_font_index_export(out_data: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    od.* = null;
    ol.* = 0;
    var total: usize = 12;
    for (0..font_index_entries_len) |i| {
        const e = &font_index_entries.?[i];
        const path_len: usize = if (e.path) |v| c.strlen(v) else 0;
        const family_len: usize = if (e.family) |v| c.strlen(v) else 0;
        const style_len: usize = if (e.style_name) |v| c.strlen(v) else 0;
        if (path_len > 4096 or family_len > 1024 or style_len > 1024) return abi.ERR_INVALID;
        total += FONT_INDEX_FIXED + path_len + family_len + style_len;
    }
    const buf = abi.allocBytes(total) orelse return abi.ERR_OOM;
    _ = c.memcpy(buf, "IFIX", 4);
    idxPut32(buf, 4, 1);
    idxPut32(buf, 8, @intCast(font_index_entries_len));
    var pos: usize = 12;
    for (0..font_index_entries_len) |i| {
        const e = &font_index_entries.?[i];
        const path_len: usize = if (e.path) |v| c.strlen(v) else 0;
        const family_len: usize = if (e.family) |v| c.strlen(v) else 0;
        const style_len: usize = if (e.style_name) |v| c.strlen(v) else 0;
        idxPut16(buf, pos, @intCast(@min(path_len, 65535)));
        idxPut16(buf, pos + 2, @intCast(@min(family_len, 65535)));
        idxPut16(buf, pos + 4, @intCast(@min(style_len, 65535)));
        idxPut32(buf, pos + 6, @bitCast(e.face_index));
        idxPut32(buf, pos + 10, @bitCast(e.weight));
        idxPut32(buf, pos + 14, @bitCast(e.width_class));
        idxPut32(buf, pos + 18, @bitCast(e.style));
        idxPut32(buf, pos + 22, @bitCast(e.units_per_em));
        idxPut32(buf, pos + 26, @bitCast(e.num_glyphs));
        idxPut32(buf, pos + 30, @bitCast(e.ascender));
        idxPut32(buf, pos + 34, @bitCast(e.descender));
        buf[pos + 38] = if (e.has_color) 1 else 0;
        buf[pos + 39] = if (e.is_variable) 1 else 0;
        idxPut16(buf, pos + 40, 0);
        idxPut64(buf, pos + 42, @intCast(e.file_size));
        idxPut64(buf, pos + 50, e.head_hash);
        _ = c.memcpy(buf + pos + 58, &e.coverage, FONT_COVERAGE_BYTES);
        pos += FONT_INDEX_FIXED;
        if (path_len > 0) {
            _ = c.memcpy(buf + pos, e.path.?, path_len);
            pos += path_len;
        }
        if (family_len > 0) {
            _ = c.memcpy(buf + pos, e.family.?, family_len);
            pos += family_len;
        }
        if (style_len > 0) {
            _ = c.memcpy(buf + pos, e.style_name.?, style_len);
            pos += style_len;
        }
    }
    od.* = buf;
    ol.* = pos;
    return abi.OK;
}
export fn if_font_index_blob_free(data: ?[*]u8) callconv(.c) void {
    c.free(@ptrCast(data));
}
export fn if_font_index_import(data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (len < 12 or !memEqBytes(d, "IFIX")) return abi.ERR_PARSE;
    if (idxGet32(d, 4) != 1) return abi.ERR_UNSUPPORTED;
    const count: usize = idxGet32(d, 8);
    if (count > 8192) return abi.ERR_PARSE;
    var entries: ?[*]FontIndexEntry = null;
    if (count > 0) {
        const raw = abi.allocZero(count * @sizeOf(FontIndexEntry)) orelse return abi.ERR_OOM;
        entries = @ptrCast(@alignCast(raw));
        for (0..count) |i| entries.?[i] = .{};
    }
    var pos: usize = 12;
    var ok = true;
    for (0..count) |i| {
        if (pos + FONT_INDEX_FIXED > len) {
            ok = false;
            break;
        }
        const path_len: usize = idxGet16(d, pos);
        const family_len: usize = idxGet16(d, pos + 2);
        const style_len: usize = idxGet16(d, pos + 4);
        if (path_len > 4096 or family_len > 1024 or style_len > 1024) {
            ok = false;
            break;
        }
        if (pos + FONT_INDEX_FIXED + path_len + family_len + style_len > len) {
            ok = false;
            break;
        }
        const e = &entries.?[i];
        e.face_index = @bitCast(idxGet32(d, pos + 6));
        e.weight = @bitCast(idxGet32(d, pos + 10));
        e.width_class = @bitCast(idxGet32(d, pos + 14));
        e.style = @bitCast(idxGet32(d, pos + 18));
        e.units_per_em = @bitCast(idxGet32(d, pos + 22));
        e.num_glyphs = @bitCast(idxGet32(d, pos + 26));
        e.ascender = @bitCast(idxGet32(d, pos + 30));
        e.descender = @bitCast(idxGet32(d, pos + 34));
        e.has_color = d[pos + 38] != 0;
        e.is_variable = d[pos + 39] != 0;
        const file_size64 = idxGet64(d, pos + 42);
        if (file_size64 > @as(u64, @intCast(~@as(usize, 0)))) {
            ok = false;
            break;
        }
        e.file_size = @intCast(file_size64);
        e.head_hash = idxGet64(d, pos + 50);
        _ = c.memcpy(&e.coverage, d + pos + 58, FONT_COVERAGE_BYTES);
        pos += FONT_INDEX_FIXED;
        if (path_len > 0) e.path = abi.dupeZN(d + pos, path_len);
        pos += path_len;
        if (family_len > 0) e.family = abi.dupeZN(d + pos, family_len);
        pos += family_len;
        if (style_len > 0) e.style_name = abi.dupeZN(d + pos, style_len);
        pos += style_len;
        if ((path_len > 0 and e.path == null) or (family_len > 0 and e.family == null) or (style_len > 0 and e.style_name == null)) {
            ok = false;
            break;
        }
        for (0..path_len) |k| {
            if (d[pos - path_len - family_len - style_len + k] == 0) ok = false;
        }
        for (0..family_len) |k| {
            if (d[pos - family_len - style_len + k] == 0) ok = false;
        }
        for (0..style_len) |k| {
            if (d[pos - style_len + k] == 0) ok = false;
        }
        if (!ok) break;
    }
    if (!ok) {
        if (entries) |ents| {
            for (0..count) |i| fontIndexFreeEntry(&ents[i]);
            c.free(@ptrCast(ents));
        }
        return abi.ERR_PARSE;
    }
    if_font_index_clear();
    font_index_entries = entries;
    font_index_entries_len = count;
    font_index_entries_cap = count;
    fontIndexHashRebuild();
    return abi.OK;
}
fn memEqBytes(a: [*]const u8, b: []const u8) bool {
    for (b, 0..) |ch, i| {
        if (a[i] != ch) return false;
    }
    return true;
}
export fn if_font_index_save_file(path: ?[*:0]const u8) callconv(.c) c_int {
    const p = path orelse return abi.ERR_INVALID;
    var data: ?[*]u8 = null;
    var len: usize = 0;
    const rc = if_font_index_export(&data, &len);
    if (rc != abi.OK) return rc;
    defer if_font_index_blob_free(data);
    const path_len = c.strlen(p);
    const tmp = abi.allocBytes(path_len + 5) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(tmp));
    _ = c.memcpy(tmp, p, path_len);
    _ = c.memcpy(tmp + path_len, ".tmp", 5);
    const tmp_z: [*:0]u8 = @ptrCast(tmp);
    const file = fontFopen(tmp_z, "wb") orelse return abi.ERR_IO;
    const written = c.fwrite(data.?, 1, len, file);
    const close_rc = c.fclose(file);
    if (written != len or close_rc != 0) {
        _ = fontRemove(tmp_z);
        return abi.ERR_IO;
    }
    if (fontRename(tmp_z, p) != 0) {
        _ = fontRemove(tmp_z);
        return abi.ERR_IO;
    }
    return abi.OK;
}
export fn if_font_index_load_file(path: ?[*:0]const u8) callconv(.c) c_int {
    const p = path orelse return abi.ERR_INVALID;
    const file = fontFopen(p, "rb") orelse return abi.ERR_IO;
    defer _ = c.fclose(file);
    if (c.fseek(file, 0, 2) != 0) return abi.ERR_IO;
    const size = c.ftell(file);
    if (size < 12 or size > 64 * 1024 * 1024) return abi.ERR_PARSE;
    if (c.fseek(file, 0, 0) != 0) return abi.ERR_IO;
    const total: usize = @intCast(size);
    const buf = abi.allocBytes(total) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(buf));
    if (c.fread(buf, 1, total, file) != total) return abi.ERR_IO;
    return if_font_index_import(buf, total);
}

export fn if_font_data_bytes(font: ?*const Font) callconv(.c) usize {
    const f = font orelse return 0;
    return f.len;
}
export fn if_font_is_mapped(font: ?*const Font) callconv(.c) bool {
    const f = font orelse return false;
    return f.map_len > 0;
}
export fn if_font_destroy(font: ?*Font) callconv(.c) void {
    const f = font orelse return;
    destroyFont(f);
    font_mutation_generation += 1;
    chain_lookup_generation += 1;
    resolve_cache = @splat(.{});
    if_text_measure_cache_clear();
}
export fn if_font_info(font: ?*const Font, out: ?*FontInfo) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.units_per_em = @intCast(f.units_per_em);
    o.num_glyphs = @intCast(f.num_glyphs);
    o.ascender = f.ascender;
    o.descender = f.descender;
    o.line_gap = f.line_gap;
    o.weight_class = @intCast(f.weight_class);
    o.width_class = @intCast(f.width_class);
    ensureCapX(f);
    o.cap_height = f.cap_height;
    o.x_height = f.x_height;
    o.x_min = f.x_min;
    o.y_min = f.y_min;
    o.x_max = f.x_max;
    o.y_max = f.y_max;
    o.cff_charstrings = @intCast(if (f.cff_charstrings_count != 0) f.cff_charstrings_count else f.cff2_charstrings_count);
    o.is_cff = f.cff.present or f.cff2.present;
    o.is_bold = (f.mac_style & 1) != 0 or (f.fs_selection & 0x20) != 0 or f.weight_class >= 600;
    o.is_italic = (f.mac_style & 2) != 0 or (f.fs_selection & 1) != 0;
    if (f.mvar.present) {
        var delta: f32 = 0;
        if (if_font_mvar_delta(f, 0x68617363, &delta) == abi.OK) o.ascender += @intFromFloat(@round(delta));
        if (if_font_mvar_delta(f, 0x68647363, &delta) == abi.OK) o.descender += @intFromFloat(@round(delta));
        if (if_font_mvar_delta(f, 0x686C6770, &delta) == abi.OK) o.line_gap += @intFromFloat(@round(delta));
        if (if_font_mvar_delta(f, 0x63706874, &delta) == abi.OK) o.cap_height += @intFromFloat(@round(delta));
        if (if_font_mvar_delta(f, 0x78686774, &delta) == abi.OK) o.x_height += @intFromFloat(@round(delta));
    }
    return abi.OK;
}
fn ensureNames(font: *const Font) void {
    const f = @constCast(font);
    if (f.names_loaded) return;
    f.names_loaded = true;
    f.family = extractName(f, 16, 1);
    f.style = extractName(f, 17, 2);
    f.full = extractName(f, 4, 4);
    f.postscript = extractName(f, 6, 6);
}
fn ensureCapX(font: *const Font) void {
    const f = @constCast(font);
    if (f.capx_loaded) return;
    f.capx_loaded = true;
    if (f.cap_height != 0 and f.x_height != 0) return;
    var probe = Outline{};
    defer probe.deinit();
    if (f.cap_height == 0 and glyphOutline(f, cmapLookup(f, 'H'), &probe) and probe.pts.len > 0) {
        var max_y = probe.pts.at(0).y;
        var pi: usize = 1;
        while (pi < probe.pts.len) : (pi += 1) max_y = @max(max_y, probe.pts.at(pi).y);
        f.cap_height = @intFromFloat(@round(max_y));
    }
    probe.pts.len = 0;
    probe.ends.len = 0;
    if (f.x_height == 0 and glyphOutline(f, cmapLookup(f, 'x'), &probe) and probe.pts.len > 0) {
        var max_y = probe.pts.at(0).y;
        var pi: usize = 1;
        while (pi < probe.pts.len) : (pi += 1) max_y = @max(max_y, probe.pts.at(pi).y);
        f.x_height = @intFromFloat(@round(max_y));
    }
}
export fn if_font_family_name(font: ?*const Font) callconv(.c) ?[*:0]const u8 {
    const f = font orelse return null;
    ensureNames(f);
    return f.family;
}
export fn if_font_style_name(font: ?*const Font) callconv(.c) ?[*:0]const u8 {
    const f = font orelse return null;
    ensureNames(f);
    return f.style;
}
export fn if_font_full_name(font: ?*const Font) callconv(.c) ?[*:0]const u8 {
    const f = font orelse return null;
    ensureNames(f);
    return f.full;
}
export fn if_font_postscript_name(font: ?*const Font) callconv(.c) ?[*:0]const u8 {
    const f = font orelse return null;
    ensureNames(f);
    return f.postscript;
}
fn cmapLookup(f: *const Font, cp: u32) u32 {
    if (f.cmap_format == 12) {
        if (f.cmap_off + 16 > f.len) return 0;
        const groups = rd32(f, f.cmap_off + 12);
        if (groups > 1000000) return 0;
        var lo: u32 = 0;
        var hi: u32 = groups;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const rec = f.cmap_off + 16 + @as(usize, mid) * 12;
            if (rec + 12 > f.cmap.off + f.cmap.len) return 0;
            const start = rd32(f, rec);
            const end = rd32(f, rec + 4);
            if (cp < start) {
                hi = mid;
            } else if (cp > end) {
                lo = mid + 1;
            } else {
                const gid = rd32(f, rec + 8) + (cp - start);
                return if (gid < f.num_glyphs) gid else 0;
            }
        }
        return 0;
    }
    if (f.cmap_format == 4) {
        if (cp > 0xFFFF or f.cmap_off + 14 > f.len) return 0;
        const seg_count = rd16o(f, f.cmap_off + 6) / 2;
        if (seg_count == 0 or seg_count > 32768) return 0;
        const end_codes = f.cmap_off + 14;
        const start_codes = end_codes + @as(usize, seg_count) * 2 + 2;
        const id_deltas = start_codes + @as(usize, seg_count) * 2;
        const id_range_offsets = id_deltas + @as(usize, seg_count) * 2;
        var lo: u32 = 0;
        var hi: u32 = seg_count;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const end = rd16o(f, end_codes + @as(usize, mid) * 2);
            if (cp > end) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        if (lo >= seg_count) return 0;
        const start = rd16o(f, start_codes + @as(usize, lo) * 2);
        if (cp < start) return 0;
        const delta = rdi16o(f, id_deltas + @as(usize, lo) * 2);
        const range_off = rd16o(f, id_range_offsets + @as(usize, lo) * 2);
        if (range_off == 0) {
            const gid: u32 = @intCast(@mod(@as(i32, @intCast(cp)) + delta, 65536));
            return if (gid < f.num_glyphs) gid else 0;
        }
        const glyph_addr = id_range_offsets + @as(usize, lo) * 2 + range_off + @as(usize, cp - start) * 2;
        if (glyph_addr + 2 > f.cmap.off + f.cmap.len) return 0;
        var gid = rd16o(f, glyph_addr);
        if (gid != 0) gid = @intCast(@mod(@as(i32, @intCast(gid)) + delta, 65536));
        return if (gid < f.num_glyphs) gid else 0;
    }
    if (f.cmap_format == 6) {
        if (f.cmap_off + 10 > f.len) return 0;
        const first = rd16o(f, f.cmap_off + 6);
        const count = rd16o(f, f.cmap_off + 8);
        if (cp < first or cp >= first + count) return 0;
        const gid = rd16o(f, f.cmap_off + 10 + @as(usize, cp - first) * 2);
        return if (gid < f.num_glyphs) gid else 0;
    }
    if (f.cmap_format == 0) {
        if (cp > 255 or f.cmap_off + 6 + cp >= f.len) return 0;
        const gid = rd8(f, f.cmap_off + 6 + cp);
        return if (gid < f.num_glyphs) gid else 0;
    }
    if (f.cmap_format == 13) {
        if (f.cmap_off + 16 > f.len) return 0;
        const groups = rd32(f, f.cmap_off + 12);
        if (groups > 1000000) return 0;
        var lo: u32 = 0;
        var hi: u32 = groups;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const rec = f.cmap_off + 16 + @as(usize, mid) * 12;
            if (rec + 12 > f.cmap.off + f.cmap.len) return 0;
            const start = rd32(f, rec);
            const end = rd32(f, rec + 4);
            if (cp < start) {
                hi = mid;
            } else if (cp > end) {
                lo = mid + 1;
            } else {
                const gid = rd32(f, rec + 8);
                return if (gid < f.num_glyphs) gid else 0;
            }
        }
        return 0;
    }
    if (f.cmap_format == 10) {
        if (f.cmap_off + 20 > f.len) return 0;
        const start = rd32(f, f.cmap_off + 12);
        const count = rd32(f, f.cmap_off + 16);
        if (cp < start or cp >= start + count) return 0;
        const gid = rd16o(f, f.cmap_off + 20 + @as(usize, cp - start) * 2);
        return if (gid < f.num_glyphs) gid else 0;
    }
    if (f.cmap_format == 8) {
        if (f.cmap_off + 8204 > f.len) return 0;
        const groups = rd32(f, f.cmap_off + 8200);
        if (groups > 1000000) return 0;
        var lo: u32 = 0;
        var hi: u32 = groups;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const rec = f.cmap_off + 8204 + @as(usize, mid) * 12;
            if (rec + 12 > f.cmap.off + f.cmap.len) return 0;
            const start = rd32(f, rec);
            const end = rd32(f, rec + 4);
            if (cp < start) {
                hi = mid;
            } else if (cp > end) {
                lo = mid + 1;
            } else {
                const gid = rd32(f, rec + 8) + (cp - start);
                return if (gid < f.num_glyphs) gid else 0;
            }
        }
        return 0;
    }
    if (f.cmap_format == 2) {
        if (cp > 0xFFFF or f.cmap_off + 518 > f.len) return 0;
        const high: u32 = cp >> 8;
        const low: u32 = cp & 0xFF;
        const sub_header_index = rd16o(f, f.cmap_off + 6 + @as(usize, high) * 2);
        if (sub_header_index == 0 and high != 0) return 0;
        const sub_header = f.cmap_off + 518 + @as(usize, sub_header_index);
        if (sub_header + 8 > f.cmap.off + f.cmap.len) return 0;
        const first_code = rd16o(f, sub_header);
        const entry_count = rd16o(f, sub_header + 2);
        const id_delta = rdi16o(f, sub_header + 4);
        const id_range_offset = rd16o(f, sub_header + 6);
        if (low < first_code or low >= first_code + entry_count) return 0;
        const glyph_addr = sub_header + 6 + id_range_offset + @as(usize, low - first_code) * 2;
        if (glyph_addr + 2 > f.cmap.off + f.cmap.len) return 0;
        var gid = rd16o(f, glyph_addr);
        if (gid != 0) gid = @intCast(@mod(@as(i32, @intCast(gid)) + id_delta, 65536));
        return if (gid < f.num_glyphs) gid else 0;
    }
    return 0;
}
fn cmap14Lookup(f: *const Font, cp: u32, vs: u32) u32 {
    if (f.cmap14_off == 0 or f.cmap14_off + 10 > f.len) return 0;
    const count = rd32(f, f.cmap14_off + 6);
    if (count > 100000) return 0;
    var lo: u32 = 0;
    var hi: u32 = count;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        const rec = f.cmap14_off + 10 + @as(usize, mid) * 11;
        if (rec + 11 > f.cmap.off + f.cmap.len) return 0;
        const var_selector = rd24(f, rec);
        if (vs < var_selector) {
            hi = mid;
        } else if (vs > var_selector) {
            lo = mid + 1;
        } else {
            const default_off = rd32(f, rec + 3);
            const non_default_off = rd32(f, rec + 7);
            if (non_default_off != 0) {
                const table = f.cmap14_off + non_default_off;
                if (table + 4 > f.len) return 0;
                const mappings = rd32(f, table);
                var mlo: u32 = 0;
                var mhi: u32 = mappings;
                while (mlo < mhi) {
                    const mmid = mlo + (mhi - mlo) / 2;
                    const mrec = table + 4 + @as(usize, mmid) * 5;
                    if (mrec + 5 > f.len) return 0;
                    const unicode_value = rd24(f, mrec);
                    if (cp < unicode_value) {
                        mhi = mmid;
                    } else if (cp > unicode_value) {
                        mlo = mmid + 1;
                    } else {
                        const gid = rd16o(f, mrec + 3);
                        return if (gid < f.num_glyphs) gid else 0;
                    }
                }
            }
            if (default_off != 0) {
                const table = f.cmap14_off + default_off;
                if (table + 4 > f.len) return 0;
                const ranges = rd32(f, table);
                var rlo: u32 = 0;
                var rhi: u32 = ranges;
                while (rlo < rhi) {
                    const rmid = rlo + (rhi - rlo) / 2;
                    const rrec = table + 4 + @as(usize, rmid) * 4;
                    if (rrec + 4 > f.len) return 0;
                    const start = rd24(f, rrec);
                    const additional = rd8(f, rrec + 3);
                    if (cp < start) {
                        rhi = rmid;
                    } else if (cp > start + additional) {
                        rlo = rmid + 1;
                    } else {
                        return cmapLookup(f, cp);
                    }
                }
            }
            return 0;
        }
    }
    return 0;
}
export fn if_font_glyph_id_variation(font: ?*const Font, codepoint: u32, variation_selector: u32) callconv(.c) u32 {
    const f = font orelse return 0;
    return cmap14Lookup(f, codepoint, variation_selector);
}
export fn if_font_glyph_id(font: ?*const Font, codepoint: u32) callconv(.c) u32 {
    const f = font orelse return 0;
    return cmapLookup(f, codepoint);
}
export fn if_font_has_glyph(font: ?*const Font, codepoint: u32) callconv(.c) bool {
    const f = font orelse return false;
    if (codepoint == 0) return false;
    return cmapLookup(f, codepoint) != 0;
}
const AdvUnits = struct { adv: i32, lsb: i32 };
fn advanceUnitsRaw(f: *const Font, gid: u32) AdvUnits {
    if (gid >= f.num_glyphs) return .{ .adv = 0, .lsb = 0 };
    if (f.num_h_metrics == 0 or !f.hmtx.present) return .{ .adv = @intCast(f.units_per_em), .lsb = 0 };
    if (gid < f.num_h_metrics) {
        const rec = f.hmtx.off + @as(usize, gid) * 4;
        if (rec + 4 > f.hmtx.off + f.hmtx.len) return .{ .adv = 0, .lsb = 0 };
        return .{ .adv = @intCast(rd16o(f, rec)), .lsb = rdi16o(f, rec + 2) };
    }
    const last = f.hmtx.off + @as(usize, f.num_h_metrics - 1) * 4;
    const lsb_off = f.hmtx.off + @as(usize, f.num_h_metrics) * 4 + @as(usize, gid - f.num_h_metrics) * 2;
    return .{ .adv = @intCast(rd16o(f, last)), .lsb = if (lsb_off + 2 <= f.hmtx.off + f.hmtx.len) rdi16o(f, lsb_off) else 0 };
}
fn advanceUnitsVar(f: *const Font, gid: u32) AdvUnits {
    var r = advanceUnitsRaw(f, gid);
    if (!varActive(f)) return r;
    if (f.hvar.present) {
        r.adv += @intFromFloat(@round(hvarDelta(f, gid, 0)));
        r.lsb += @intFromFloat(@round(hvarDelta(f, gid, 1)));
        return r;
    }
    var dx: [4]f32 = @splat(0);
    var dy: [4]f32 = @splat(0);
    if (gvarPhantom(f, gid, &dx, &dy)) {
        r.adv += @intFromFloat(@round(dx[1] - dx[0]));
        r.lsb += @intFromFloat(@round(dx[0]));
    }
    return r;
}
fn advanceUnits(f: *const Font, gid: u32) AdvUnits { return advanceUnitsVar(f, gid); }
fn glyphOffset(f: *const Font, gid: u32) ?struct { start: usize, end: usize } {
    if (gid >= f.num_glyphs or !f.loca.present or !f.glyf.present) return null;
    var start: usize = 0;
    var end: usize = 0;
    if (f.index_to_loc == 0) {
        const rec = f.loca.off + @as(usize, gid) * 2;
        if (rec + 4 > f.loca.off + f.loca.len) return null;
        start = rd16(f, rec) * 2;
        end = rd16(f, rec + 2) * 2;
    } else {
        const rec = f.loca.off + @as(usize, gid) * 4;
        if (rec + 8 > f.loca.off + f.loca.len) return null;
        start = rd32(f, rec);
        end = rd32(f, rec + 4);
    }
    if (end < start or end > f.glyf.len) return null;
    return .{ .start = f.glyf.off + start, .end = f.glyf.off + end };
}
fn appendSimpleGlyph(f: *const Font, start: usize, end: usize, n_contours: usize, m: Mat, out: *Outline) bool {
    if (start + 10 + n_contours * 2 > end) return false;
    const base_pts = out.pts.len;
    var total_pts: usize = 0;
    var ci: usize = 0;
    while (ci < n_contours) : (ci += 1) {
        const e = rd16(f, start + 10 + ci * 2);
        if (!out.ends.push(@intCast(base_pts + e))) return false;
        total_pts = e + 1;
    }
    if (total_pts == 0 or total_pts > 100000) return total_pts == 0;
    var pc = start + 10 + n_contours * 2;
    if (pc + 2 > end) return false;
    const instr_len = rd16(f, pc);
    pc += 2 + instr_len;
    if (pc > end) return false;
    var flags = Vec(u8){};
    defer flags.deinit();
    while (flags.len < total_pts) {
        if (pc >= end) return false;
        const flag: u8 = @intCast(rd8(f, pc));
        pc += 1;
        if (!flags.push(flag)) return false;
        if ((flag & 8) != 0) {
            if (pc >= end) return false;
            const repeat = rd8(f, pc);
            pc += 1;
            var r: u32 = 0;
            while (r < repeat and flags.len < total_pts) : (r += 1) {
                if (!flags.push(flag)) return false;
            }
        }
    }
    var xs = Vec(i32){};
    defer xs.deinit();
    var x: i32 = 0;
    var i: usize = 0;
    while (i < total_pts) : (i += 1) {
        const flag = flags.at(i);
        if ((flag & 2) != 0) {
            if (pc >= end) return false;
            const d: i32 = @intCast(rd8(f, pc));
            pc += 1;
            x += if ((flag & 16) != 0) d else -d;
        } else if ((flag & 16) == 0) {
            if (pc + 2 > end) return false;
            x += rdi16(f, pc);
            pc += 2;
        }
        if (!xs.push(x)) return false;
    }
    var y: i32 = 0;
    i = 0;
    while (i < total_pts) : (i += 1) {
        const flag = flags.at(i);
        if ((flag & 4) != 0) {
            if (pc >= end) return false;
            const d: i32 = @intCast(rd8(f, pc));
            pc += 1;
            y += if ((flag & 32) != 0) d else -d;
        } else if ((flag & 32) == 0) {
            if (pc + 2 > end) return false;
            y += rdi16(f, pc);
            pc += 2;
        }
        var p = applyMat(m, @floatFromInt(xs.at(i)), @floatFromInt(y));
        p.on = (flag & 1) != 0;
        if (!out.pts.push(p)) return false;
    }
    return true;
}
fn appendCompositeGlyph(f: *const Font, start: usize, end: usize, m: Mat, depth: u32, out: *Outline, ranges: ?*Vec(u32)) bool {
    const comp_base_pts = out.pts.len;
    var pc = start + 10;
    var more = true;
    var guard: u32 = 0;
    while (more) {
        guard += 1;
        if (guard > 256 or pc + 4 > end) return false;
        const flags = rd16(f, pc);
        const comp_gid = rd16(f, pc + 2);
        pc += 4;
        var arg1: i32 = 0;
        var arg2: i32 = 0;
        if ((flags & 1) != 0) {
            if (pc + 4 > end) return false;
            if ((flags & 2) != 0) {
                arg1 = rdi16(f, pc);
                arg2 = rdi16(f, pc + 2);
            } else {
                arg1 = @intCast(rd16(f, pc));
                arg2 = @intCast(rd16(f, pc + 2));
            }
            pc += 4;
        } else {
            if (pc + 2 > end) return false;
            if ((flags & 2) != 0) {
                const a: i32 = @intCast(rd8(f, pc));
                const b: i32 = @intCast(rd8(f, pc + 1));
                arg1 = if (a >= 128) a - 256 else a;
                arg2 = if (b >= 128) b - 256 else b;
            } else {
                arg1 = @intCast(rd8(f, pc));
                arg2 = @intCast(rd8(f, pc + 1));
            }
            pc += 2;
        }
        var cm = Mat{};
        if ((flags & 8) != 0) {
            if (pc + 2 > end) return false;
            const s = @as(f32, @floatFromInt(rdi16(f, pc))) / 16384.0;
            pc += 2;
            cm.a = s;
            cm.d = s;
        } else if ((flags & 0x40) != 0) {
            if (pc + 4 > end) return false;
            cm.a = @as(f32, @floatFromInt(rdi16(f, pc))) / 16384.0;
            cm.d = @as(f32, @floatFromInt(rdi16(f, pc + 2))) / 16384.0;
            pc += 4;
        } else if ((flags & 0x80) != 0) {
            if (pc + 8 > end) return false;
            cm.a = @as(f32, @floatFromInt(rdi16(f, pc))) / 16384.0;
            cm.cc = @as(f32, @floatFromInt(rdi16(f, pc + 2))) / 16384.0;
            cm.b = @as(f32, @floatFromInt(rdi16(f, pc + 4))) / 16384.0;
            cm.d = @as(f32, @floatFromInt(rdi16(f, pc + 6))) / 16384.0;
            pc += 8;
        }
        var combined = Mat{
            .a = m.a * cm.a + m.b * cm.cc,
            .b = m.a * cm.b + m.b * cm.d,
            .cc = m.cc * cm.a + m.d * cm.cc,
            .d = m.cc * cm.b + m.d * cm.d,
            .dx = m.dx,
            .dy = m.dy,
        };
        const comp_start = out.pts.len;
        if ((flags & 2) != 0) {
            var arg_x: f32 = @floatFromInt(arg1);
            var arg_y: f32 = @floatFromInt(arg2);
            if ((flags & 0x800) != 0) {
                const scaled_x = cm.a * arg_x + cm.b * arg_y;
                const scaled_y = cm.cc * arg_x + cm.d * arg_y;
                arg_x = scaled_x;
                arg_y = scaled_y;
            }
            const off = applyMat(m, arg_x, arg_y);
            combined.dx = off.x;
            combined.dy = off.y;
            if (!appendGlyph(f, comp_gid, combined, depth + 1, out)) return false;
        } else {
            var tmp = Outline{};
            defer tmp.deinit();
            if (!appendGlyph(f, comp_gid, combined, depth + 1, &tmp)) return false;
            const anchor_out: usize = comp_base_pts + @as(usize, @intCast(@max(arg1, 0)));
            const anchor_in: usize = @intCast(@max(arg2, 0));
            var shift_x: f32 = 0;
            var shift_y: f32 = 0;
            if (anchor_out < out.pts.len and anchor_in < tmp.pts.len) {
                shift_x = out.pts.at(anchor_out).x - tmp.pts.at(anchor_in).x;
                shift_y = out.pts.at(anchor_out).y - tmp.pts.at(anchor_in).y;
            }
            const base_pts = out.pts.len;
            var i: usize = 0;
            while (i < tmp.pts.len) : (i += 1) {
                var p = tmp.pts.at(i);
                p.x += shift_x;
                p.y += shift_y;
                if (!out.pts.push(p)) return false;
            }
            i = 0;
            while (i < tmp.ends.len) : (i += 1) {
                if (!out.ends.push(@intCast(base_pts + tmp.ends.at(i)))) return false;
            }
        }
        if (ranges) |r| {
            if (!r.push(@intCast(comp_start))) return false;
            if (!r.push(@intCast(out.pts.len))) return false;
        }
        more = (flags & 0x20) != 0;
    }
    return true;
}
fn appendGlyph(f: *const Font, gid: u32, m: Mat, depth: u32, out: *Outline) bool {
    if (depth > 8 or gid >= f.num_glyphs) return false;
    if (out.pts.len > 200000) return false;
    const loc = glyphOffset(f, gid) orelse return false;
    if (loc.start == loc.end) return true;
    if (loc.end - loc.start < 10) return false;
    const n_contours = rdi16(f, loc.start);
    const base_pts = out.pts.len;
    if (n_contours >= 0) {
        if (n_contours == 0) return true;
        if (!appendSimpleGlyph(f, loc.start, loc.end, @intCast(n_contours), m, out)) return false;
        applyGvarSimple(f, gid, m, out, base_pts);
        return true;
    }
    var ranges = Vec(u32){};
    defer ranges.deinit();
    if (!appendCompositeGlyph(f, loc.start, loc.end, m, depth, out, &ranges)) return false;
    applyGvarComposite(f, gid, m, out, &ranges);
    return true;
}
const CffState = struct {
    f: *const Font,
    out: *Outline,
    x: f32 = 0,
    y: f32 = 0,
    start_x: f32 = 0,
    start_y: f32 = 0,
    has_current: bool = false,
    contour_open: bool = false,
    stack: [513]f32 = undefined,
    vsindex: u32 = 0,
    is_cff2: bool = false,
    sp: usize = 0,
    stem_count: usize = 0,
    width_seen: bool = false,
    local_subrs_off: usize = 0,
    local_subrs_count: u32 = 0,
    failed: bool = false,
    ox: f32 = 0,
    oy: f32 = 0,
    fn push(self: *CffState, v: f32) void {
        if (self.sp < 513) {
            self.stack[self.sp] = v;
            self.sp += 1;
        }
    }
    fn closeContour(self: *CffState) bool {
        if (!self.contour_open) return true;
        if (self.out.pts.len == 0) {
            self.contour_open = false;
            return true;
        }
        const last = self.out.pts.at(self.out.pts.len - 1);
        if (@abs(last.x - self.start_x) > 0.001 or @abs(last.y - self.start_y) > 0.001) {
            if (!self.out.pts.push(.{ .x = self.start_x, .y = self.start_y, .on = true })) return false;
        }
        if (!self.out.ends.push(@intCast(self.out.pts.len - 1))) return false;
        self.contour_open = false;
        return true;
    }
    fn moveTo(self: *CffState, nx: f32, ny: f32) bool {
        if (!self.closeContour()) return false;
        self.x = nx;
        self.y = ny;
        self.start_x = nx + self.ox;
        self.start_y = ny + self.oy;
        self.has_current = true;
        self.contour_open = true;
        return self.out.pts.push(.{ .x = nx + self.ox, .y = ny + self.oy, .on = true });
    }
    fn lineTo(self: *CffState, nx: f32, ny: f32) bool {
        if (!self.has_current) {
            if (!self.moveTo(0, 0)) return false;
        }
        self.x = nx;
        self.y = ny;
        return self.out.pts.push(.{ .x = nx + self.ox, .y = ny + self.oy, .on = true });
    }
    fn curveTo(self: *CffState, x1: f32, y1: f32, x2: f32, y2: f32, x3: f32, y3: f32) bool {
        if (!self.has_current) {
            if (!self.moveTo(0, 0)) return false;
        }
        const x0 = self.x;
        const y0 = self.y;
        const chord_x = x3 - x0;
        const chord_y = y3 - y0;
        const chord_len = @sqrt(chord_x * chord_x + chord_y * chord_y);
        var flat: f32 = 0;
        if (chord_len > 0.001) {
            flat = @max(@abs(chord_x * (y0 - y1) - (x0 - x1) * chord_y), @abs(chord_x * (y0 - y2) - (x0 - x2) * chord_y)) / chord_len;
        } else {
            flat = @max(@sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)), @sqrt((x2 - x0) * (x2 - x0) + (y2 - y0) * (y2 - y0)));
        }
        var steps: usize = @intFromFloat(@ceil(@sqrt(flat / 0.15)));
        if (steps < 4) steps = 4;
        if (steps > 48) steps = 48;
        var i: usize = 1;
        while (i <= steps) : (i += 1) {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
            const u = 1 - t;
            const px = u * u * u * x0 + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t * x3;
            const py = u * u * u * y0 + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t * y3;
            if (!self.out.pts.push(.{ .x = px + self.ox, .y = py + self.oy, .on = true })) return false;
        }
        self.x = x3;
        self.y = y3;
        return true;
    }
};
fn cffSubrBias(count: u32) i32 {
    if (count < 1240) return 107;
    if (count < 33900) return 1131;
    return 32768;
}
fn execCharstring(st: *CffState, start: usize, len: usize, depth: u32) bool {
    if (depth > 10) return false;
    const f = st.f;
    var pc = start;
    const end = @min(start + len, f.len);
    var steps: usize = 0;
    while (pc < end) {
        steps += 1;
        if (steps > 200000) return false;
        const b0 = f.data[pc];
        pc += 1;
        if (b0 >= 32 and b0 <= 246) {
            st.push(@floatFromInt(@as(i32, b0) - 139));
            continue;
        }
        if (b0 >= 247 and b0 <= 250) {
            if (pc >= end) return false;
            st.push(@floatFromInt((@as(i32, b0) - 247) * 256 + f.data[pc] + 108));
            pc += 1;
            continue;
        }
        if (b0 >= 251 and b0 <= 254) {
            if (pc >= end) return false;
            st.push(@floatFromInt(-(@as(i32, b0) - 251) * 256 - @as(i32, f.data[pc]) - 108));
            pc += 1;
            continue;
        }
        if (b0 == 28) {
            if (pc + 2 > end) return false;
            st.push(@floatFromInt(rdi16(f, pc)));
            pc += 2;
            continue;
        }
        if (b0 == 255) {
            if (pc + 4 > end) return false;
            const v: i32 = @bitCast(rd32(f, pc));
            st.push(@as(f32, @floatFromInt(v)) / 65536.0);
            pc += 4;
            continue;
        }
        if (b0 == 12) {
            if (pc >= end) return false;
            const b1 = f.data[pc];
            pc += 1;
            var s = st.stack[0..st.sp];
            const flex_expected: usize = switch (b1) {
                34 => 7,
                35 => 13,
                36 => 9,
                37 => 11,
                else => 0,
            };
            if (flex_expected != 0 and !st.width_seen and s.len == flex_expected + 1) s = s[1..];
            if (flex_expected != 0) st.width_seen = true;
            switch (b1) {
                34 => {
                    if (s.len >= 7) {
                        const x0 = st.x;
                        const y0 = st.y;
                        if (!st.curveTo(x0 + s[0], y0, x0 + s[0] + s[1], y0 + s[2], x0 + s[0] + s[1] + s[3], y0 + s[2])) return false;
                        if (!st.curveTo(st.x + s[4], st.y, st.x + s[4] + s[5], y0, st.x + s[4] + s[5] + s[6], y0)) return false;
                    }
                },
                35 => {
                    if (s.len >= 12) {
                        var x0 = st.x;
                        var y0 = st.y;
                        if (!st.curveTo(x0 + s[0], y0 + s[1], x0 + s[0] + s[2], y0 + s[1] + s[3], x0 + s[0] + s[2] + s[4], y0 + s[1] + s[3] + s[5])) return false;
                        x0 = st.x;
                        y0 = st.y;
                        if (!st.curveTo(x0 + s[6], y0 + s[7], x0 + s[6] + s[8], y0 + s[7] + s[9], x0 + s[6] + s[8] + s[10], y0 + s[7] + s[9] + s[11])) return false;
                    }
                },
                36 => {
                    if (s.len >= 9) {
                        const x0 = st.x;
                        const y0 = st.y;
                        if (!st.curveTo(x0 + s[0], y0 + s[1], x0 + s[0] + s[2], y0 + s[1] + s[3], x0 + s[0] + s[2] + s[4], y0 + s[1] + s[3])) return false;
                        if (!st.curveTo(st.x + s[5], st.y, st.x + s[5] + s[6], st.y + s[7], st.x + s[5] + s[6] + s[8], y0)) return false;
                    }
                },
                37 => {
                    if (s.len >= 11) {
                        const x0 = st.x;
                        const y0 = st.y;
                        if (!st.curveTo(x0 + s[0], y0 + s[1], x0 + s[0] + s[2], y0 + s[1] + s[3], x0 + s[0] + s[2] + s[4], y0 + s[1] + s[3] + s[5])) return false;
                        const total_dx = s[0] + s[2] + s[4] + s[6] + s[8];
                        const total_dy = s[1] + s[3] + s[5] + s[7] + s[9];
                        if (@abs(total_dx) > @abs(total_dy)) {
                            if (!st.curveTo(st.x + s[6], st.y + s[7], st.x + s[6] + s[8], st.y + s[7] + s[9], st.x + s[6] + s[8] + s[10], y0)) return false;
                        } else {
                            if (!st.curveTo(st.x + s[6], st.y + s[7], st.x + s[6] + s[8], st.y + s[7] + s[9], x0, st.y + s[7] + s[9] + s[10])) return false;
                        }
                    }
                },
                else => {},
            }
            st.sp = 0;
            continue;
        }
        var s = st.stack[0..st.sp];
        if (!st.width_seen and s.len > 0) {
            const width_first = switch (b0) {
                5, 25 => (s.len % 2) == 1,
                8 => (s.len % 6) == 1,
                24 => (s.len % 6) == 3,
                else => false,
            };
            if (width_first) s = s[1..];
        }
        switch (b0) {
            5, 6, 7, 8, 14, 24, 25, 26, 27, 30, 31 => st.width_seen = true,
            else => {},
        }
        var keep_stack = false;
        switch (b0) {
            15 => {
                if (st.is_cff2 and s.len >= 1) st.vsindex = @intFromFloat(@max(s[s.len - 1], 0));
                keep_stack = st.is_cff2;
                if (keep_stack) st.sp -= 1;
            },
            16 => {
                if (st.is_cff2 and s.len >= 1) {
                    const bn: usize = @intFromFloat(@max(s[s.len - 1], 0));
                    st.sp = blendCharstringValues(st, bn);
                    keep_stack = true;
                }
            },
            1, 3, 18, 23 => {
                var n = s.len;
                if (!st.width_seen and (n % 2) == 1) {
                    n -= 1;
                    st.width_seen = true;
                }
                st.stem_count += n / 2;
            },
            19, 20 => {
                var n = s.len;
                if (!st.width_seen and (n % 2) == 1) {
                    n -= 1;
                    st.width_seen = true;
                }
                st.stem_count += n / 2;
                const mask_bytes = (st.stem_count + 7) / 8;
                pc += @min(mask_bytes, end - pc);
            },
            21 => {
                if (s.len >= 2) {
                    const dx = s[s.len - 2];
                    const dy = s[s.len - 1];
                    if (!st.moveTo(st.x + dx, st.y + dy)) return false;
                }
                st.width_seen = true;
            },
            22 => {
                if (s.len >= 1) {
                    if (!st.moveTo(st.x + s[s.len - 1], st.y)) return false;
                }
                st.width_seen = true;
            },
            4 => {
                if (s.len >= 1) {
                    if (!st.moveTo(st.x, st.y + s[s.len - 1])) return false;
                }
                st.width_seen = true;
            },
            5 => {
                var i: usize = 0;
                while (i + 1 < s.len) : (i += 2) {
                    if (!st.lineTo(st.x + s[i], st.y + s[i + 1])) return false;
                }
            },
            6, 7 => {
                var horiz = b0 == 6;
                for (s) |v| {
                    if (horiz) {
                        if (!st.lineTo(st.x + v, st.y)) return false;
                    } else {
                        if (!st.lineTo(st.x, st.y + v)) return false;
                    }
                    horiz = !horiz;
                }
            },
            8 => {
                var i: usize = 0;
                while (i + 5 < s.len) : (i += 6) {
                    const x0 = st.x;
                    const y0 = st.y;
                    if (!st.curveTo(x0 + s[i], y0 + s[i + 1], x0 + s[i] + s[i + 2], y0 + s[i + 1] + s[i + 3], x0 + s[i] + s[i + 2] + s[i + 4], y0 + s[i + 1] + s[i + 3] + s[i + 5])) return false;
                }
            },
            24 => {
                var i: usize = 0;
                while (i + 5 < s.len and i + 6 < s.len) : (i += 6) {
                    const x0 = st.x;
                    const y0 = st.y;
                    if (!st.curveTo(x0 + s[i], y0 + s[i + 1], x0 + s[i] + s[i + 2], y0 + s[i + 1] + s[i + 3], x0 + s[i] + s[i + 2] + s[i + 4], y0 + s[i + 1] + s[i + 3] + s[i + 5])) return false;
                }
                if (s.len >= 2) {
                    if (!st.lineTo(st.x + s[s.len - 2], st.y + s[s.len - 1])) return false;
                }
            },
            25 => {
                var i: usize = 0;
                while (i + 1 < s.len and i + 6 < s.len) : (i += 2) {
                    if (!st.lineTo(st.x + s[i], st.y + s[i + 1])) return false;
                }
                if (s.len >= 6) {
                    const j = s.len - 6;
                    const x0 = st.x;
                    const y0 = st.y;
                    if (!st.curveTo(x0 + s[j], y0 + s[j + 1], x0 + s[j] + s[j + 2], y0 + s[j + 1] + s[j + 3], x0 + s[j] + s[j + 2] + s[j + 4], y0 + s[j + 1] + s[j + 3] + s[j + 5])) return false;
                }
            },
            26 => {
                var i: usize = 0;
                if ((s.len % 4) == 1) {
                    if (s.len >= 1) st.x += 0;
                    i = 1;
                }
                while (i + 3 < s.len) : (i += 4) {
                    const x0 = st.x;
                    const y0 = st.y;
                    const dx1: f32 = if (i == 1 and (s.len % 4) == 1) s[0] else 0;
                    if (!st.curveTo(x0 + dx1, y0 + s[i], x0 + dx1 + s[i + 1], y0 + s[i] + s[i + 2], x0 + dx1 + s[i + 1], y0 + s[i] + s[i + 2] + s[i + 3])) return false;
                }
            },
            27 => {
                var i: usize = 0;
                if ((s.len % 4) == 1) i = 1;
                while (i + 3 < s.len) : (i += 4) {
                    const x0 = st.x;
                    const y0 = st.y;
                    const dy1: f32 = if (i == 1 and (s.len % 4) == 1) s[0] else 0;
                    if (!st.curveTo(x0 + s[i], y0 + dy1, x0 + s[i] + s[i + 1], y0 + dy1 + s[i + 2], x0 + s[i] + s[i + 1] + s[i + 3], y0 + dy1 + s[i + 2])) return false;
                }
            },
            30, 31 => {
                var i: usize = 0;
                var horiz_first = b0 == 31;
                while (i + 3 < s.len) : (i += 4) {
                    const x0 = st.x;
                    const y0 = st.y;
                    const last_extra: f32 = if (i + 5 >= s.len and (s.len % 4) == 1) s[s.len - 1] else 0;
                    if (horiz_first) {
                        if (!st.curveTo(x0 + s[i], y0, x0 + s[i] + s[i + 1], y0 + s[i + 2], x0 + s[i] + s[i + 1] + last_extra, y0 + s[i + 2] + s[i + 3])) return false;
                    } else {
                        if (!st.curveTo(x0, y0 + s[i], x0 + s[i + 1], y0 + s[i] + s[i + 2], x0 + s[i + 1] + s[i + 3], y0 + s[i] + s[i + 2] + last_extra)) return false;
                    }
                    horiz_first = !horiz_first;
                }
            },
            10, 29 => {
                if (s.len >= 1) {
                    const idx_f = s[s.len - 1];
                    st.sp -= 1;
                    const is_global = b0 == 29;
                    const index_off = if (is_global) (if (st.is_cff2) f.cff2_global_subrs_off else f.cff_global_subrs_off) else st.local_subrs_off;
                    const count = if (is_global) (if (st.is_cff2) f.cff2_global_subrs_count else cffIndexCount(f, index_off)) else st.local_subrs_count;
                    const idx_i: i32 = @as(i32, @intFromFloat(idx_f)) + cffSubrBias(count);
                    if (idx_i < 0 or idx_i >= @as(i32, @intCast(count))) return false;
                    var sub_start: usize = 0;
                    var sub_len: usize = 0;
                    const got = if (st.is_cff2) cff2IndexItem(f, index_off, @intCast(idx_i), &sub_start, &sub_len) else cffIndexItem(f, index_off, @intCast(idx_i), &sub_start, &sub_len);
                    if (!got) return false;
                    if (!execCharstring(st, sub_start, sub_len, depth + 1)) return false;
                    continue;
                }
            },
            11 => return true,
            14 => {
                if (!st.is_cff2 and s.len >= 4) {
                    const adx = s[s.len - 4];
                    const ady = s[s.len - 3];
                    const bchar: u32 = @intFromFloat(@max(s[s.len - 2], 0));
                    const achar: u32 = @intFromFloat(@max(s[s.len - 1], 0));
                    if (!st.closeContour()) return false;
                    st.sp = 0;
                    if (bchar < 256 and achar < 256) {
                        if (cffGidForSid(f, cff_seac_sid[bchar])) |bgid| {
                            if (!execCffGlyphAt(st, bgid, st.ox, st.oy, depth + 1)) return false;
                        }
                        if (cffGidForSid(f, cff_seac_sid[achar])) |agid| {
                            if (!execCffGlyphAt(st, agid, st.ox + adx, st.oy + ady, depth + 1)) return false;
                        }
                    }
                    return true;
                }
                if (!st.closeContour()) return false;
                st.sp = 0;
                return true;
            },
            else => {},
        }
        if (!keep_stack) st.sp = 0;
    }
    return st.closeContour();
}
fn cffLocalSubrs(f: *const Font, gid: u32, out_off: *usize, out_count: *u32, out_vsindex: *u32) void {
    out_vsindex.* = 0;
    out_off.* = 0;
    out_count.* = 0;
    var private_off = f.cff_private_off;
    var private_size = f.cff_private_size;
    if ((f.cff_is_cid or f.cff2.present) and f.cff_fdarray_off != 0) {
        var fd_index: u32 = 0;
        if (f.cff_fdselect_off != 0 and f.cff_fdselect_off < f.len) {
            const format = rd8(f, f.cff_fdselect_off);
            if (format == 0) {
                fd_index = rd8(f, f.cff_fdselect_off + 1 + gid);
            } else if (format == 4) {
                const n_ranges = rd32(f, f.cff_fdselect_off + 1);
                var i: u32 = 0;
                while (i < @min(n_ranges, 1000000)) : (i += 1) {
                    const rec = f.cff_fdselect_off + 5 + @as(usize, i) * 6;
                    const first = rd32(f, rec);
                    const fd = rd16(f, rec + 4);
                    const next_first = if (i + 1 < n_ranges) rd32(f, rec + 6) else rd32(f, f.cff_fdselect_off + 5 + @as(usize, n_ranges) * 6);
                    if (gid >= first and gid < next_first) fd_index = fd;
                }
            } else if (format == 3) {
                const n_ranges = rd16(f, f.cff_fdselect_off + 1);
                var i: u32 = 0;
                while (i < n_ranges) : (i += 1) {
                    const rec = f.cff_fdselect_off + 3 + @as(usize, i) * 3;
                    const first = rd16(f, rec);
                    const fd = rd8(f, rec + 2);
                    const next_first = if (i + 1 < n_ranges) rd16(f, rec + 3) else rd16(f, f.cff_fdselect_off + 3 + @as(usize, n_ranges) * 3);
                    if (gid >= first and gid < next_first) fd_index = fd;
                }
            }
        }
        var dict_start: usize = 0;
        var dict_len: usize = 0;
        const fd_got = if (f.cff2.present and !f.cff.present) cff2IndexItem(f, f.cff_fdarray_off, fd_index, &dict_start, &dict_len) else cffIndexItem(f, f.cff_fdarray_off, fd_index, &dict_start, &dict_len);
        if (fd_got) {
            var dummy: usize = 0;
            var p_off: usize = 0;
            var p_size: usize = 0;
            parseCffDict(@constCast(f), dict_start, dict_len, false, &p_off, &p_size, &dummy);
            if (p_off != 0) {
                private_off = p_off;
                private_size = p_size;
            }
        }
    }
    if (private_off == 0 or private_size == 0) return;
    var dummy_off: usize = 0;
    var dummy_size: usize = 0;
    var subrs_rel: usize = 0;
    @constCast(f).cff_dict_vsindex = 0;
    parseCffDict(@constCast(f), private_off, private_size, false, &dummy_off, &dummy_size, &subrs_rel);
    out_vsindex.* = f.cff_dict_vsindex;
    if (subrs_rel == 0) return;
    out_off.* = private_off + subrs_rel;
    if (out_off.* < f.len) out_count.* = if (f.cff2.present and !f.cff.present) cff2IndexCount(f, out_off.*) else cffIndexCount(f, out_off.*);
}
const cff_seac_sid = [_]u16{
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
    17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32,
    33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48,
    49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64,
    65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80,
    81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 96, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110,
    0, 111, 112, 113, 114, 0, 115, 116, 117, 118, 119, 120, 121, 122, 0, 123,
    0, 124, 125, 126, 127, 128, 129, 130, 131, 0, 132, 133, 0, 134, 135, 136,
    137, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 138, 0, 139, 0, 0, 0, 0, 140, 141, 142, 143, 0, 0, 0, 0,
    0, 144, 0, 0, 0, 145, 0, 0, 146, 147, 148, 149, 0, 0, 0, 0,
};
const cff_expert_charset = [_]u16{
    0, 1, 229, 230, 231, 232, 233, 234, 235, 236, 237, 238, 13, 14, 15, 99,
    239, 240, 241, 242, 243, 244, 245, 246, 247, 248, 27, 28, 249, 250, 251, 252,
    253, 254, 255, 256, 257, 258, 259, 260, 261, 262, 263, 264, 265, 266, 109, 110,
    267, 268, 269, 270, 271, 272, 273, 274, 275, 276, 277, 278, 279, 280, 281, 282,
    283, 284, 285, 286, 287, 288, 289, 290, 291, 292, 293, 294, 295, 296, 297, 298,
    299, 300, 301, 302, 303, 304, 305, 306, 307, 308, 309, 310, 311, 312, 313, 314,
    315, 316, 317, 318, 158, 155, 163, 319, 320, 321, 322, 323, 324, 325, 326, 150,
    164, 169, 327, 328, 329, 330, 331, 332, 333, 334, 335, 336, 337, 338, 339, 340,
    341, 342, 343, 344, 345, 346, 347, 348, 349, 350, 351, 352, 353, 354, 355, 356,
    357, 358, 359, 360, 361, 362, 363, 364, 365, 366, 367, 368, 369, 370, 371, 372,
    373, 374, 375, 376, 377, 378,
};
const cff_expert_subset_charset = [_]u16{
    0, 1, 231, 232, 235, 236, 237, 238, 13, 14, 15, 99, 239, 240, 241, 242,
    243, 244, 245, 246, 247, 248, 27, 28, 249, 250, 251, 253, 254, 255, 256, 257,
    258, 259, 260, 261, 262, 263, 264, 265, 266, 109, 110, 267, 268, 269, 270, 272,
    300, 301, 302, 305, 314, 315, 158, 155, 163, 320, 321, 322, 323, 324, 325, 326,
    150, 164, 169, 327, 328, 329, 330, 331, 332, 333, 334, 335, 336, 337, 338, 339,
    340, 341, 342, 343, 344, 345, 346,
};

fn cffGidForSid(f: *const Font, sid: u32) ?u32 {
    if (sid == 0xFFFF) return null;
    if (f.cff_charset_value == 0) {
        if (sid < 229 and sid < f.cff_charstrings_count) return sid;
        return null;
    }
    if (f.cff_charset_value == 1 or f.cff_charset_value == 2) {
        const table: []const u16 = if (f.cff_charset_value == 1) &cff_expert_charset else &cff_expert_subset_charset;
        for (table, 0..) |v, i| {
            if (v == sid and i < f.cff_charstrings_count) return @intCast(i);
        }
        return null;
    }
    if (f.cff_charset_value < 0) return null;
    const off = f.cff.off + @as(usize, @intCast(f.cff_charset_value));
    if (off >= f.cff.off + f.cff.len or off >= f.len) return null;
    const format = rd8(f, off);
    if (format == 0) {
        var gid: u32 = 1;
        while (gid < f.cff_charstrings_count) : (gid += 1) {
            const rec = off + 1 + @as(usize, gid - 1) * 2;
            if (rec + 2 > f.len) return null;
            if (rd16(f, rec) == sid) return gid;
        }
        return null;
    }
    if (format == 1 or format == 2) {
        var gid: u32 = 1;
        var pc = off + 1;
        while (gid < f.cff_charstrings_count) {
            if (pc + 2 > f.len) return null;
            const first = rd16(f, pc);
            pc += 2;
            var n_left: u32 = 0;
            if (format == 1) {
                if (pc + 1 > f.len) return null;
                n_left = rd8(f, pc);
                pc += 1;
            } else {
                if (pc + 2 > f.len) return null;
                n_left = rd16(f, pc);
                pc += 2;
            }
            if (sid >= first and sid <= first + n_left) {
                const found = gid + (sid - first);
                if (found < f.cff_charstrings_count) return found;
                return null;
            }
            gid += n_left + 1;
        }
        return null;
    }
    return null;
}
fn execCffGlyphAt(st: *CffState, gid: u32, ox: f32, oy: f32, depth: u32) bool {
    const f = st.f;
    if (gid >= f.cff_charstrings_count) return true;
    var start: usize = 0;
    var length: usize = 0;
    if (!cffIndexItem(f, f.cff_charstrings_off, gid, &start, &length)) return true;
    if (length == 0) return true;
    var sub = CffState{ .f = f, .out = st.out, .ox = ox, .oy = oy };
    var dummy_vs: u32 = 0;
    cffLocalSubrs(f, gid, &sub.local_subrs_off, &sub.local_subrs_count, &dummy_vs);
    return execCharstring(&sub, start, length, depth);
}
fn glyphOutline(f: *const Font, gid: u32, out: *Outline) bool {
    if (gid >= f.num_glyphs) return false;
    if (f.cff2.present and f.cff2_charstrings_off != 0) {
        if (gid >= f.cff2_charstrings_count) return false;
        var start: usize = 0;
        var length: usize = 0;
        if (!cff2IndexItem(f, f.cff2_charstrings_off, gid, &start, &length)) return false;
        if (length == 0) return true;
        var st = CffState{ .f = f, .out = out, .is_cff2 = true };
        cffLocalSubrs(f, gid, &st.local_subrs_off, &st.local_subrs_count, &st.vsindex);
        return execCharstring(&st, start, length, 0);
    }
    if (f.cff.present and f.cff_charstrings_off != 0) {
        if (gid >= f.cff_charstrings_count) return false;
        var start: usize = 0;
        var length: usize = 0;
        if (!cffIndexItem(f, f.cff_charstrings_off, gid, &start, &length)) return false;
        if (length == 0) return true;
        var st = CffState{ .f = f, .out = out };
        var dummy_vs: u32 = 0;
        cffLocalSubrs(f, gid, &st.local_subrs_off, &st.local_subrs_count, &dummy_vs);
        return execCharstring(&st, start, length, 0);
    }
    if (!f.glyf.present or !f.loca.present) return true;
    return appendGlyph(f, gid, .{}, 0, out);
}
fn flattenOutline(outline: *const Outline, scale: f32, italic: bool, polys: *Vec(Point), poly_ends: *Vec(u32)) bool {
    var contour_start: usize = 0;
    var ci: usize = 0;
    while (ci < outline.ends.len) : (ci += 1) {
        const contour_end: usize = outline.ends.at(ci);
        if (contour_end < contour_start or contour_end >= outline.pts.len) return false;
        const n = contour_end - contour_start + 1;
        if (n < 2) {
            contour_start = contour_end + 1;
            continue;
        }
        var expanded = Vec(Point){};
        defer expanded.deinit();
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const p = outline.pts.at(contour_start + i);
            const q = outline.pts.at(contour_start + (i + 1) % n);
            if (!expanded.push(p)) return false;
            if (!p.on and !q.on) {
                if (!expanded.push(.{ .x = (p.x + q.x) * 0.5, .y = (p.y + q.y) * 0.5, .on = true })) return false;
            }
        }
        const m = expanded.len;
        var first_on: ?usize = null;
        i = 0;
        while (i < m) : (i += 1) {
            if (expanded.at(i).on) {
                first_on = i;
                break;
            }
        }
        const poly_start = polys.len;
        const shear: f32 = if (italic) 0.2493 else 0;
        const toPx = struct {
            fn conv(p: Point, sc: f32, sh: f32) Point {
                const px = p.x * sc;
                const py = -p.y * sc;
                return .{ .x = px - py * sh, .y = py, .on = true };
            }
        }.conv;
        if (first_on == null) {
            contour_start = contour_end + 1;
            continue;
        }
        const start_idx = first_on.?;
        var cur = expanded.at(start_idx);
        if (!polys.push(toPx(cur, scale, shear))) return false;
        var step: usize = 1;
        while (step <= m) : (step += 1) {
            const p = expanded.at((start_idx + step) % m);
            if (p.on) {
                if (!polys.push(toPx(p, scale, shear))) return false;
                cur = p;
            } else {
                const q = expanded.at((start_idx + step + 1) % m);
                const p0 = toPx(cur, scale, shear);
                const p1 = toPx(p, scale, shear);
                const p2 = toPx(q, scale, shear);
                const approx = @abs(p1.x - p0.x) + @abs(p1.y - p0.y) + @abs(p2.x - p1.x) + @abs(p2.y - p1.y);
                var segs: usize = @intFromFloat(@ceil(approx));
                if (segs < 2) segs = 2;
                if (segs > 64) segs = 64;
                var s: usize = 1;
                while (s <= segs) : (s += 1) {
                    const t = @as(f32, @floatFromInt(s)) / @as(f32, @floatFromInt(segs));
                    const u = 1 - t;
                    const px = u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x;
                    const py = u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y;
                    if (!polys.push(.{ .x = px, .y = py, .on = true })) return false;
                }
                cur = q;
                step += 1;
            }
        }
        if (polys.len > poly_start) {
            if (!poly_ends.push(@intCast(polys.len - 1))) return false;
        }
        contour_start = contour_end + 1;
    }
    return true;
}
const Crossing = struct { x: f32, dir: i32 };
export fn if_font_glyph_outline(font: ?*const Font, glyph_id: u32, points_xy: ?[*]f32, on_curve: ?[*]u8, contour_ends: ?[*]u32, point_cap: usize, contour_cap: usize, out_points: ?*usize, out_contours: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    var outline = Outline{};
    defer outline.deinit();
    if (!glyphOutline(f, glyph_id, &outline)) return abi.ERR_PARSE;
    if (out_points) |o| o.* = outline.pts.len;
    if (out_contours) |o| o.* = outline.ends.len;
    if (points_xy) |buf| {
        const n = @min(outline.pts.len, point_cap);
        var i: usize = 0;
        while (i < n) : (i += 1) {
            buf[i * 2] = outline.pts.at(i).x;
            buf[i * 2 + 1] = outline.pts.at(i).y;
        }
    }
    if (on_curve) |buf| {
        const n = @min(outline.pts.len, point_cap);
        var i: usize = 0;
        while (i < n) : (i += 1) buf[i] = if (outline.pts.at(i).on) 1 else 0;
    }
    if (contour_ends) |buf| {
        const n = @min(outline.ends.len, contour_cap);
        var i: usize = 0;
        while (i < n) : (i += 1) buf[i] = outline.ends.at(i);
    }
    return abi.OK;
}
fn sizeAdjustFactor(f: *const Font) f32 {
    if (!(f.face_size_adjust > 0)) return 1;
    return @min(@max(f.face_size_adjust, 10), 1000) / 100;
}
export fn if_font_size_adjust(font: ?*const Font) callconv(.c) f32 {
    const f = font orelse return 1;
    return sizeAdjustFactor(f);
}
export fn if_font_glyph_metrics(font: ?*const Font, glyph_id: u32, size: f32, out: ?*GlyphMetrics) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!(size > 0) or size > 10000) return abi.ERR_INVALID;
    if (glyph_id >= f.num_glyphs) return abi.ERR_INVALID;
    const scale = size * sizeAdjustFactor(f) / @as(f32, @floatFromInt(f.units_per_em));
    const adv = advanceUnits(f, glyph_id);
    o.advance_x = @as(f32, @floatFromInt(adv.adv)) * scale;
    o.advance_y = 0;
    o.left_bearing = @as(f32, @floatFromInt(adv.lsb)) * scale;
    o.x_min = 0;
    o.y_min = 0;
    o.x_max = 0;
    o.y_max = 0;
    o.point_count = 0;
    o.contour_count = 0;
    var outline = Outline{};
    defer outline.deinit();
    const have_outline = glyphOutline(f, glyph_id, &outline) and outline.pts.len > 0;
    if (have_outline) {
        o.point_count = @intCast(outline.pts.len);
        o.contour_count = @intCast(outline.ends.len);
    }
    if (f.colr.present and (f.cbdt.present or f.sbix.present) and colorBitmapBox(f, glyph_id, size, o)) {
        return abi.OK;
    }
    if (f.colr.present and colrGlyphBox(f, glyph_id, size, o)) {
        return abi.OK;
    }
    if (have_outline) {
        var min_x = outline.pts.at(0).x;
        var max_x = min_x;
        var min_y = outline.pts.at(0).y;
        var max_y = min_y;
        var i: usize = 1;
        while (i < outline.pts.len) : (i += 1) {
            const p = outline.pts.at(i);
            min_x = @min(min_x, p.x);
            max_x = @max(max_x, p.x);
            min_y = @min(min_y, p.y);
            max_y = @max(max_y, p.y);
        }
        o.x_min = min_x * scale;
        o.y_min = min_y * scale;
        o.x_max = max_x * scale;
        o.y_max = max_y * scale;
    } else {
        _ = colorBitmapBox(f, glyph_id, size, o);
    }
    return abi.OK;
}
export fn if_font_codepoint_advance(font: ?*const Font, codepoint: u32, size: f32) callconv(.c) f32 {
    const f = font orelse return 0;
    if (!(size > 0) or size > 10000) return 0;
    const gid = cmapLookup(f, codepoint);
    const adv = advanceUnits(f, gid);
    return @as(f32, @floatFromInt(adv.adv)) * size * sizeAdjustFactor(f) / @as(f32, @floatFromInt(f.units_per_em));
}
export fn if_font_codepoint_metrics(font: ?*const Font, codepoint: u32, size: f32, out: ?*GlyphMetrics) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    return if_font_glyph_metrics(f, cmapLookup(f, codepoint), size, out);
}
var glyph_borrow_table: [8192]?[*]u8 = @splat(null);
var glyph_borrow_state: [8192]u8 = @splat(0);
var color_borrow_table: [1024]?[*]u8 = @splat(null);
var color_borrow_state: [1024]u8 = @splat(0);
fn borrowSlot(table_len: usize, p: [*]u8) usize {
    return @intCast((@intFromPtr(p) >> 4) *% 0x9E3779B97F4A7C15 >> @intCast(64 - @ctz(table_len)));
}
fn borrowContains(table: []const ?[*]u8, state: []const u8, p: [*]u8) bool {
    var slot = borrowSlot(table.len, p);
    for (0..table.len) |_| {
        if (state[slot] == 0) return false;
        if (state[slot] == 1 and table[slot] == p) return true;
        slot = (slot + 1) & (table.len - 1);
    }
    return false;
}
fn borrowInsert(table: []?[*]u8, state: []u8, pixels: ?[*]u8) void {
    const p = pixels orelse return;
    var slot = borrowSlot(table.len, p);
    var tomb: ?usize = null;
    for (0..table.len) |_| {
        if (state[slot] == 1 and table[slot] == p) return;
        if (state[slot] == 2 and tomb == null) tomb = slot;
        if (state[slot] == 0) {
            const at = tomb orelse slot;
            table[at] = p;
            state[at] = 1;
            return;
        }
        slot = (slot + 1) & (table.len - 1);
    }
    if (tomb) |at| {
        table[at] = p;
        state[at] = 1;
    }
}
fn borrowRemove(table: []?[*]u8, state: []u8, pixels: ?[*]u8) void {
    const p = pixels orelse return;
    var slot = borrowSlot(table.len, p);
    for (0..table.len) |_| {
        if (state[slot] == 0) return;
        if (state[slot] == 1 and table[slot] == p) {
            table[slot] = null;
            state[slot] = 2;
            return;
        }
        slot = (slot + 1) & (table.len - 1);
    }
}
fn glyphBitmapIsCacheBorrow(pixels: ?[*]u8) bool {
    const p = pixels orelse return false;
    return borrowContains(&glyph_borrow_table, &glyph_borrow_state, p);
}
fn colorBitmapIsCacheBorrow(pixels: ?[*]u8) bool {
    const p = pixels orelse return false;
    return borrowContains(&color_borrow_table, &color_borrow_state, p);
}
export fn if_font_bitmap_free(bitmap: ?*GlyphBitmap) callconv(.c) void {
    const b = bitmap orelse return;
    if (!glyphBitmapIsCacheBorrow(b.pixels)) c.free(@ptrCast(b.pixels));
    b.pixels = null;
    b.width = 0;
    b.height = 0;
    b.stride = 0;
}
export fn if_font_rasterize_glyph(font: ?*const Font, glyph_id: u32, size: f32, flags: c_int, out: ?*GlyphBitmap) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    return rasterizeGlyphStrength(f, glyph_id, size, flags, if ((flags & 1) != 0) 1 else 0, out);
}

const GlyphCacheEntry = struct {
    used: bool = false,
    font: ?*const Font = null,
    glyph_id: u32 = 0,
    size_bits: u32 = 0,
    flags: c_int = 0,
    bold_bits: u32 = 0,
    state: u64 = 0,
    tick: u64 = 0,
    bytes: usize = 0,
    bmp: GlyphBitmap = .{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null },
};
const ColorCacheEntry = struct {
    used: bool = false,
    font: ?*const Font = null,
    glyph_id: u32 = 0,
    size_bits: u32 = 0,
    state: u64 = 0,
    tick: u64 = 0,
    bytes: usize = 0,
    bmp: ColorBitmap = .{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null },
};
var glyph_cache: [4096]GlyphCacheEntry = @splat(.{});
var color_cache: [512]ColorCacheEntry = @splat(.{});
var glyph_cache_budget: usize = 8 * 1024 * 1024;
var glyph_cache_bytes: usize = 0;
var glyph_cache_tick: u64 = 0;
fn fontStateHash(f: *const Font) u64 {
    var h: u64 = 1469598103934665603;
    const mix = struct {
        fn m(hh: *u64, v: u64) void {
            hh.* = (hh.* ^ v) *% 1099511628211;
            hh.* ^= hh.* >> 29;
        }
    }.m;
    mix(&h, f.var_coord_count);
    for (0..f.var_coord_count) |i| {
        mix(&h, @as(u32, @bitCast(varCoordAt(f, i))));
    }
    mix(&h, @as(u32, @bitCast(f.synth_bold)));
    mix(&h, @as(u32, @bitCast(f.synth_oblique_deg)));
    mix(&h, @as(u32, @bitCast(f.face_size_adjust)));
    mix(&h, @intCast(f.face_index));
    return h;
}
fn glyphCacheHash(font: *const Font, glyph_id: u32, size_bits: u32, flags: c_int, bold_bits: u32, state: u64, kind: u64) u64 {
    var h = state ^ kind *% 0x9e3779b97f4a7c15;
    h ^= @intFromPtr(font);
    h = (h ^ glyph_id) *% 1099511628211;
    h = (h ^ size_bits) *% 1099511628211;
    h = (h ^ @as(u64, @bitCast(@as(i64, flags)))) *% 1099511628211;
    h = (h ^ bold_bits) *% 1099511628211;
    h ^= h >> 29;
    h *%= 0xbf58476d1ce4e5b9;
    h ^= h >> 32;
    return h;
}
fn glyphCacheEvictGlyphAt(i: usize) void {
    if (!glyph_cache[i].used) return;
    glyph_cache_bytes -= @min(glyph_cache_bytes, glyph_cache[i].bytes);
    borrowRemove(&glyph_borrow_table, &glyph_borrow_state, glyph_cache[i].bmp.pixels);
    c.free(@ptrCast(glyph_cache[i].bmp.pixels));
    glyph_cache[i] = .{};
}
fn glyphCacheEvictColorAt(i: usize) void {
    if (!color_cache[i].used) return;
    glyph_cache_bytes -= @min(glyph_cache_bytes, color_cache[i].bytes);
    borrowRemove(&color_borrow_table, &color_borrow_state, color_cache[i].bmp.pixels);
    c.free(@ptrCast(color_cache[i].bmp.pixels));
    color_cache[i] = .{};
}
var glyph_cache_evict_cursor: usize = 0;
fn glyphCacheEvictOldest() bool {
    var best_tick: u64 = ~@as(u64, 0);
    var best_glyph: ?usize = null;
    var best_color: ?usize = null;
    const window: usize = 128;
    for (0..window) |k| {
        const i = (glyph_cache_evict_cursor + k) & (glyph_cache.len - 1);
        if (glyph_cache[i].used and glyph_cache[i].tick < best_tick) {
            best_tick = glyph_cache[i].tick;
            best_glyph = i;
            best_color = null;
        }
    }
    glyph_cache_evict_cursor = (glyph_cache_evict_cursor + window) & (glyph_cache.len - 1);
    for (0..32) |k| {
        const i = (glyph_cache_evict_cursor + k) & (color_cache.len - 1);
        if (color_cache[i].used and color_cache[i].tick < best_tick) {
            best_tick = color_cache[i].tick;
            best_color = i;
            best_glyph = null;
        }
    }
    if (best_glyph == null and best_color == null) {
        for (0..glyph_cache.len) |i| {
            if (glyph_cache[i].used and glyph_cache[i].tick < best_tick) {
                best_tick = glyph_cache[i].tick;
                best_glyph = i;
                best_color = null;
            }
        }
        for (0..color_cache.len) |i| {
            if (color_cache[i].used and color_cache[i].tick < best_tick) {
                best_tick = color_cache[i].tick;
                best_color = i;
                best_glyph = null;
            }
        }
    }
    if (best_glyph) |i| {
        glyphCacheEvictGlyphAt(i);
        return true;
    }
    if (best_color) |i| {
        glyphCacheEvictColorAt(i);
        return true;
    }
    return false;
}
fn glyphCacheMakeRoom(need: usize, allow_over: bool) bool {
    if (need > glyph_cache_budget and !allow_over) return false;
    while (glyph_cache_bytes + need > glyph_cache_budget) {
        if (!glyphCacheEvictOldest()) break;
    }
    return glyph_cache_bytes + need <= glyph_cache_budget or allow_over;
}
fn glyphCachePurgeFont(font: *const Font) void {
    for (0..glyph_cache.len) |i| {
        if (glyph_cache[i].used and glyph_cache[i].font == font) glyphCacheEvictGlyphAt(i);
    }
    for (0..color_cache.len) |i| {
        if (color_cache[i].used and color_cache[i].font == font) glyphCacheEvictColorAt(i);
    }
}
fn glyphCacheLookup(f: *const Font, glyph_id: u32, size: f32, flags: c_int, bold_strength: f32) ?*GlyphCacheEntry {
    const size_bits: u32 = @bitCast(size);
    const bold_bits: u32 = @bitCast(bold_strength);
    const state = fontStateHash(f);
    const slot = glyphCacheHash(f, glyph_id, size_bits, flags, bold_bits, state, 1) & (glyph_cache.len - 1);
    const e = &glyph_cache[slot];
    if (e.used and e.font == f and e.glyph_id == glyph_id and e.size_bits == size_bits and e.flags == flags and e.bold_bits == bold_bits and e.state == state) {
        glyph_cache_tick += 1;
        e.tick = glyph_cache_tick;
        return e;
    }
    return null;
}
fn glyphCacheInsert(f: *const Font, glyph_id: u32, size: f32, flags: c_int, bold_strength: f32, bmp: *const GlyphBitmap, allow_over: bool) ?*GlyphCacheEntry {
    const bytes: usize = if (bmp.pixels != null and bmp.stride > 0 and bmp.height > 0)
        @as(usize, @intCast(bmp.stride)) * @as(usize, @intCast(bmp.height))
    else
        0;
    if (bytes > 16 * 1024 * 1024) return null;
    const size_bits: u32 = @bitCast(size);
    const bold_bits: u32 = @bitCast(bold_strength);
    const state = fontStateHash(f);
    const slot = glyphCacheHash(f, glyph_id, size_bits, flags, bold_bits, state, 1) & (glyph_cache.len - 1);
    if (glyph_cache[slot].used) glyphCacheEvictGlyphAt(slot);
    if (!glyphCacheMakeRoom(bytes, allow_over)) return null;
    var copy = bmp.*;
    copy.pixels = null;
    if (bytes > 0) {
        const pixels = abi.allocBytes(bytes) orelse return null;
        _ = c.memcpy(pixels, bmp.pixels.?, bytes);
        copy.pixels = pixels;
    }
    glyph_cache_tick += 1;
    glyph_cache[slot] = .{
        .used = true,
        .font = f,
        .glyph_id = glyph_id,
        .size_bits = size_bits,
        .flags = flags,
        .bold_bits = bold_bits,
        .state = state,
        .tick = glyph_cache_tick,
        .bytes = bytes,
        .bmp = copy,
    };
    glyph_cache_bytes += bytes;
    borrowInsert(&glyph_borrow_table, &glyph_borrow_state, copy.pixels);
    return &glyph_cache[slot];
}
fn colorCacheLookup(f: *const Font, glyph_id: u32, size: f32) ?*ColorCacheEntry {
    const size_bits: u32 = @bitCast(size);
    const state = fontStateHash(f);
    const slot = glyphCacheHash(f, glyph_id, size_bits, 0, 0, state, 2) & (color_cache.len - 1);
    const e = &color_cache[slot];
    if (e.used and e.font == f and e.glyph_id == glyph_id and e.size_bits == size_bits and e.state == state) {
        glyph_cache_tick += 1;
        e.tick = glyph_cache_tick;
        return e;
    }
    return null;
}
fn colorCacheInsert(f: *const Font, glyph_id: u32, size: f32, bmp: *const ColorBitmap, allow_over: bool) ?*ColorCacheEntry {
    const bytes: usize = if (bmp.pixels != null and bmp.stride > 0 and bmp.height > 0)
        @as(usize, @intCast(bmp.stride)) * @as(usize, @intCast(bmp.height))
    else
        0;
    if (bytes > 16 * 1024 * 1024) return null;
    const size_bits: u32 = @bitCast(size);
    const state = fontStateHash(f);
    const slot = glyphCacheHash(f, glyph_id, size_bits, 0, 0, state, 2) & (color_cache.len - 1);
    if (color_cache[slot].used) glyphCacheEvictColorAt(slot);
    if (!glyphCacheMakeRoom(bytes, allow_over)) return null;
    var copy = bmp.*;
    copy.pixels = null;
    if (bytes > 0) {
        const pixels = abi.allocBytes(bytes) orelse return null;
        _ = c.memcpy(pixels, bmp.pixels.?, bytes);
        copy.pixels = pixels;
    }
    glyph_cache_tick += 1;
    color_cache[slot] = .{
        .used = true,
        .font = f,
        .glyph_id = glyph_id,
        .size_bits = size_bits,
        .state = state,
        .tick = glyph_cache_tick,
        .bytes = bytes,
        .bmp = copy,
    };
    glyph_cache_bytes += bytes;
    borrowInsert(&color_borrow_table, &color_borrow_state, copy.pixels);
    return &color_cache[slot];
}
fn copyGlyphBitmap(src: *const GlyphBitmap, out: *GlyphBitmap) c_int {
    out.* = src.*;
    out.pixels = null;
    if (src.pixels != null and src.stride > 0 and src.height > 0) {
        const bytes = @as(usize, @intCast(src.stride)) * @as(usize, @intCast(src.height));
        const pixels = abi.allocBytes(bytes) orelse return abi.ERR_OOM;
        _ = c.memcpy(pixels, src.pixels.?, bytes);
        out.pixels = pixels;
    }
    return abi.OK;
}
fn copyColorBitmap(src: *const ColorBitmap, out: *ColorBitmap) c_int {
    out.* = src.*;
    out.pixels = null;
    if (src.pixels != null and src.stride > 0 and src.height > 0) {
        const bytes = @as(usize, @intCast(src.stride)) * @as(usize, @intCast(src.height));
        const pixels = abi.allocBytes(bytes) orelse return abi.ERR_OOM;
        _ = c.memcpy(pixels, src.pixels.?, bytes);
        out.pixels = pixels;
    }
    return abi.OK;
}

fn rasterizeGlyphStrength(f: *const Font, glyph_id: u32, size: f32, flags: c_int, bold_strength: f32, out: ?*GlyphBitmap) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (glyphCacheLookup(f, glyph_id, size, flags, bold_strength)) |e| {
        return copyGlyphBitmap(&e.bmp, o);
    }
    const rc = rasterizeGlyphStrengthRaw(f, glyph_id, size, flags, bold_strength, o);
    if (rc == abi.OK) {
        _ = glyphCacheInsert(f, glyph_id, size, flags, bold_strength, o, false);
    }
    return rc;
}
export fn if_font_rasterize_glyph_cached(font: ?*const Font, glyph_id: u32, size: f32, flags: c_int, out: ?*GlyphBitmap) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const bold_strength: f32 = if ((flags & 1) != 0) 1 else 0;
    if (glyphCacheLookup(f, glyph_id, size, flags, bold_strength)) |e| {
        o.* = e.bmp;
        return abi.OK;
    }
    var tmp = GlyphBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
    const rc = rasterizeGlyphStrengthRaw(f, glyph_id, size, flags, bold_strength, &tmp);
    if (rc != abi.OK) {
        o.* = tmp;
        return rc;
    }
    const e = glyphCacheInsert(f, glyph_id, size, flags, bold_strength, &tmp, true) orelse {
        if_font_bitmap_free(&tmp);
        o.width = 0;
        o.height = 0;
        o.stride = 0;
        o.pixels = null;
        return abi.ERR_OOM;
    };
    if_font_bitmap_free(&tmp);
    o.* = e.bmp;
    return abi.OK;
}
fn rasterizeGlyphStrengthRaw(f: *const Font, glyph_id: u32, size: f32, flags: c_int, bold_strength: f32, out: ?*GlyphBitmap) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.width = 0;
    o.height = 0;
    o.left = 0;
    o.top = 0;
    o.stride = 0;
    o.pixels = null;
    if (!(size > 0) or size > 4096) return abi.ERR_INVALID;
    if (glyph_id >= f.num_glyphs) return abi.ERR_INVALID;
    const eff_size = size * sizeAdjustFactor(f);
    const scale = eff_size / @as(f32, @floatFromInt(f.units_per_em));
    const adv = advanceUnits(f, glyph_id);
    o.advance_x = @as(f32, @floatFromInt(adv.adv)) * scale;
    o.advance_y = 0;
    var outline = Outline{};
    defer outline.deinit();
    if (!glyphOutline(f, glyph_id, &outline)) return abi.ERR_PARSE;
    if (outline.pts.len == 0 or outline.ends.len == 0) {
        var color = ColorBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
        if (if_font_color_bitmap_scaled(f, glyph_id, size, &color) == abi.OK and color.pixels != null and color.width > 0 and color.height > 0) {
            const cw: usize = @intCast(color.width);
            const ch: usize = @intCast(color.height);
            const alpha = abi.allocBytes(cw * ch) orelse {
                if_font_color_bitmap_free(&color);
                return abi.ERR_OOM;
            };
            for (0..cw * ch) |px| alpha[px] = color.pixels.?[px * 4 + 3];
            o.width = color.width;
            o.height = color.height;
            o.left = color.left;
            o.top = color.top;
            o.stride = color.width;
            o.advance_x = color.advance_x;
            o.advance_y = color.advance_y;
            o.pixels = alpha;
            if_font_color_bitmap_free(&color);
            return abi.OK;
        }
        if_font_color_bitmap_free(&color);
        return abi.OK;
    }
    if ((flags & 4) != 0) {
        const raw = c.calloc(outline.pts.len * 2, @sizeOf(f32)) orelse return abi.ERR_OOM;
        defer c.free(raw);
        const hinted_xy: [*]f32 = @ptrCast(@alignCast(raw));
        var hinted_advance: f32 = 0;
        if (hintedPoints(@constCast(f), glyph_id, eff_size, &outline, hinted_xy, &hinted_advance)) {
            const ppem: f32 = @max(1, @round(eff_size));
            const back = @as(f32, @floatFromInt(f.units_per_em)) / ppem;
            for (0..outline.pts.len) |pi| {
                outline.pts.items.?[pi].x = hinted_xy[pi * 2] * back;
                outline.pts.items.?[pi].y = hinted_xy[pi * 2 + 1] * back;
            }
            o.advance_x = hinted_advance * eff_size / ppem;
        }
    }
    var polys = Vec(Point){};
    defer polys.deinit();
    var poly_ends = Vec(u32){};
    defer poly_ends.deinit();
    if (!flattenOutline(&outline, scale, (flags & 2) != 0, &polys, &poly_ends)) return abi.ERR_OOM;
    if (polys.len == 0) return abi.OK;
    const phase_x = @as(f32, @floatFromInt((flags >> 8) & 3)) * 0.25;
    const phase_y = @as(f32, @floatFromInt((flags >> 10) & 3)) * 0.25;
    if (phase_x != 0 or phase_y != 0) {
        for (0..polys.len) |pi| {
            polys.items.?[pi].x += phase_x;
            polys.items.?[pi].y += phase_y;
        }
    }
    var min_x = polys.at(0).x;
    var max_x = min_x;
    var min_y = polys.at(0).y;
    var max_y = min_y;
    var i: usize = 1;
    while (i < polys.len) : (i += 1) {
        const p = polys.at(i);
        min_x = @min(min_x, p.x);
        max_x = @max(max_x, p.x);
        min_y = @min(min_y, p.y);
        max_y = @max(max_y, p.y);
    }
    const bold_radius: f32 = if ((flags & 1) != 0) @max(eff_size * 0.022, 0.6) * (0.35 + 0.65 * @min(@max(bold_strength, 0), 1)) else 0;
    if (!(min_x > -1e7 and max_x < 1e7 and min_y > -1e7 and max_y < 1e7)) return abi.ERR_PARSE;
    const x0: i32 = @intFromFloat(@floor(min_x - bold_radius));
    const y0: i32 = @intFromFloat(@floor(min_y - bold_radius));
    const x1: i32 = @intFromFloat(@ceil(max_x + bold_radius));
    const y1: i32 = @intFromFloat(@ceil(max_y + bold_radius));
    const w: usize = @intCast(@max(x1 - x0, 0));
    const h: usize = @intCast(@max(y1 - y0, 0));
    if (w == 0 or h == 0) return abi.OK;
    if (w > 8192 or h > 8192 or w * h > 16777216) return abi.ERR_UNSUPPORTED;
    const cover_raw = c.calloc(w * h, @sizeOf(f32)) orelse return abi.ERR_OOM;
    const cover: [*]f32 = @ptrCast(@alignCast(cover_raw));
    defer c.free(cover_raw);
    var edges = Vec(struct { x0: f32, y0: f32, x1: f32, y1: f32 }){};
    defer edges.deinit();
    var contour_start: usize = 0;
    var ci: usize = 0;
    while (ci < poly_ends.len) : (ci += 1) {
        const contour_end: usize = poly_ends.at(ci);
        var j = contour_start;
        while (j <= contour_end) : (j += 1) {
            const p = polys.at(j);
            const q = polys.at(if (j == contour_end) contour_start else j + 1);
            if (@abs(q.y - p.y) > 0.000001) {
                if (!edges.push(.{ .x0 = p.x, .y0 = p.y, .x1 = q.x, .y1 = q.y })) return abi.ERR_OOM;
            }
        }
        contour_start = contour_end + 1;
    }
    var crossings = Vec(Crossing){};
    defer crossings.deinit();
    var crossings_tmp = Vec(Crossing){};
    defer crossings_tmp.deinit();
    if (!crossings_tmp.reserve(edges.len)) return abi.ERR_OOM;
    const subrows: usize = 16;
    var row: usize = 0;
    while (row < h) : (row += 1) {
        var sub: usize = 0;
        while (sub < subrows) : (sub += 1) {
            const scan_y = @as(f32, @floatFromInt(y0 + @as(i32, @intCast(row)))) + (@as(f32, @floatFromInt(sub)) + 0.5) / @as(f32, @floatFromInt(subrows));
            crossings.len = 0;
            var ei: usize = 0;
            while (ei < edges.len) : (ei += 1) {
                const e = edges.at(ei);
                const lo = @min(e.y0, e.y1);
                const hi = @max(e.y0, e.y1);
                if (scan_y < lo or scan_y >= hi) continue;
                const t = (scan_y - e.y0) / (e.y1 - e.y0);
                const cx = e.x0 + t * (e.x1 - e.x0);
                const dir: i32 = if (e.y1 > e.y0) 1 else -1;
                if (!crossings.push(.{ .x = cx, .dir = dir })) return abi.ERR_OOM;
            }
            if (crossings.len < 2) continue;
            {
                var width_s: usize = 1;
                while (width_s < crossings.len) : (width_s *= 2) {
                    var start_s: usize = 0;
                    while (start_s < crossings.len) : (start_s += 2 * width_s) {
                        const mid_s = @min(start_s + width_s, crossings.len);
                        const end_s = @min(start_s + 2 * width_s, crossings.len);
                        var li = start_s;
                        var ri = mid_s;
                        var wi = start_s;
                        while (li < mid_s and ri < end_s) {
                            if (crossings.items.?[li].x <= crossings.items.?[ri].x) {
                                crossings_tmp.items.?[wi] = crossings.items.?[li];
                                li += 1;
                            } else {
                                crossings_tmp.items.?[wi] = crossings.items.?[ri];
                                ri += 1;
                            }
                            wi += 1;
                        }
                        while (li < mid_s) : (li += 1) {
                            crossings_tmp.items.?[wi] = crossings.items.?[li];
                            wi += 1;
                        }
                        while (ri < end_s) : (ri += 1) {
                            crossings_tmp.items.?[wi] = crossings.items.?[ri];
                            wi += 1;
                        }
                    }
                    for (0..crossings.len) |ci2| crossings.items.?[ci2] = crossings_tmp.items.?[ci2];
                }
            }
            var winding: i32 = 0;
            var k: usize = 0;
            while (k < crossings.len) : (k += 1) {
                const before = winding;
                winding += crossings.at(k).dir;
                if (k + 1 >= crossings.len) break;
                const span_l = crossings.at(k).x;
                const span_r = crossings.at(k + 1).x;
                if (before == 0 and winding == 0) continue;
                if (winding == 0 and before == 0) continue;
                const active = if (span_r > span_l) winding != 0 else before != 0;
                if (!active) continue;
                const lo_x = @min(span_l, span_r);
                const hi_x = @max(span_l, span_r);
                var px: i32 = @intFromFloat(@floor(lo_x));
                const px_end: i32 = @intFromFloat(@ceil(hi_x));
                while (px < px_end) : (px += 1) {
                    const col = px - x0;
                    if (col < 0 or col >= @as(i32, @intCast(w))) continue;
                    const overlap = @min(hi_x, @as(f32, @floatFromInt(px + 1))) - @max(lo_x, @as(f32, @floatFromInt(px)));
                    if (overlap > 0) {
                        cover[row * w + @as(usize, @intCast(col))] += overlap / @as(f32, @floatFromInt(subrows));
                    }
                }
            }
        }
    }
    if (bold_radius > 0) {
        const src_raw = c.malloc(w * h * @sizeOf(f32)) orelse return abi.ERR_OOM;
        const src: [*]f32 = @ptrCast(@alignCast(src_raw));
        defer c.free(src_raw);
        _ = c.memcpy(src, cover, w * h * @sizeOf(f32));
        const r: i32 = @intFromFloat(@ceil(bold_radius));
        var yy: i32 = 0;
        while (yy < @as(i32, @intCast(h))) : (yy += 1) {
            var xx: i32 = 0;
            while (xx < @as(i32, @intCast(w))) : (xx += 1) {
                var best: f32 = 0;
                var dy: i32 = -r;
                while (dy <= r) : (dy += 1) {
                    var dx: i32 = -r;
                    while (dx <= r) : (dx += 1) {
                        const dist = @sqrt(@as(f32, @floatFromInt(dx * dx + dy * dy)));
                        if (dist > bold_radius + 1.0) continue;
                        const sx = xx + dx;
                        const sy = yy + dy;
                        if (sx < 0 or sy < 0 or sx >= @as(i32, @intCast(w)) or sy >= @as(i32, @intCast(h))) continue;
                        const v = src[@as(usize, @intCast(sy)) * w + @as(usize, @intCast(sx))];
                        const falloff = if (dist <= bold_radius) @as(f32, 1.0) else @max(0, 1.0 - (dist - bold_radius));
                        best = @max(best, v * falloff);
                    }
                }
                cover[@as(usize, @intCast(yy)) * w + @as(usize, @intCast(xx))] = best;
            }
        }
    }
    const pixels = abi.allocBytes(w * h) orelse return abi.ERR_OOM;
    i = 0;
    while (i < w * h) : (i += 1) {
        const v = @min(@max(cover[i], 0), 1);
        pixels[i] = @intFromFloat(@round(v * 255.0));
    }
    o.width = @intCast(w);
    o.height = @intCast(h);
    o.left = x0;
    o.top = -y0;
    o.stride = @intCast(w);
    o.pixels = pixels;
    return abi.OK;
}
export fn if_font_rasterize_codepoint(font: ?*const Font, codepoint: u32, size: f32, flags: c_int, out: ?*GlyphBitmap) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    return if_font_rasterize_glyph(f, cmapLookup(f, codepoint), size, flags, out);
}
export fn if_font_render_glyph(font: ?*const Font, glyph_id: u32, size: f32, flags: c_int, pixels: ?[*]u8, width: c_int, height: c_int, stride: c_int, origin_x: f32, baseline_y: f32) callconv(.c) c_int {
    const dst = pixels orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or stride < width) return abi.ERR_INVALID;
    if (!(origin_x > -1e7 and origin_x < 1e7 and baseline_y > -1e7 and baseline_y < 1e7)) return abi.ERR_INVALID;
    var bmp = GlyphBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
    var eff_flags = flags;
    var floor_x: i32 = @intFromFloat(@floor(origin_x));
    var floor_y: i32 = @intFromFloat(@floor(baseline_y));
    if ((flags & 0xF00) == 0) {
        var qx: i32 = @intFromFloat(@round((origin_x - @floor(origin_x)) * 4.0));
        var qy: i32 = @intFromFloat(@round((baseline_y - @floor(baseline_y)) * 4.0));
        if (qx >= 4) {
            qx = 0;
            floor_x += 1;
        }
        if (qy >= 4) {
            qy = 0;
            floor_y += 1;
        }
        eff_flags |= (qx << 8) | (qy << 10);
    }
    var borrowed = true;
    var rc = if_font_rasterize_glyph_cached(font, glyph_id, size, eff_flags, &bmp);
    if (rc != abi.OK) {
        borrowed = false;
        rc = if_font_rasterize_glyph(font, glyph_id, size, eff_flags, &bmp);
        if (rc != abi.OK) return rc;
    }
    defer if (!borrowed) if_font_bitmap_free(&bmp);
    const src = bmp.pixels orelse return abi.OK;
    if (bmp.width < 0 or bmp.height < 0 or bmp.stride < bmp.width) return abi.ERR_PARSE;
    const ox: i64 = @as(i64, floor_x) + bmp.left;
    const oy: i64 = @as(i64, floor_y) - bmp.top;
    var yy: i32 = 0;
    while (yy < bmp.height) : (yy += 1) {
        const dy64 = oy + yy;
        if (dy64 < 0 or dy64 >= height) continue;
        const dy: i32 = @intCast(dy64);
        var xx: i32 = 0;
        while (xx < bmp.width) : (xx += 1) {
            const dx64 = ox + xx;
            if (dx64 < 0 or dx64 >= width) continue;
            const dx: i32 = @intCast(dx64);
            const s: u32 = src[@as(usize, @intCast(yy)) * @as(usize, @intCast(bmp.stride)) + @as(usize, @intCast(xx))];
            if (s == 0) continue;
            const idx = @as(usize, @intCast(dy)) * @as(usize, @intCast(stride)) + @as(usize, @intCast(dx));
            const d: u32 = dst[idx];
            dst[idx] = @intCast(255 - (255 - d) * (255 - s) / 255);
        }
    }
    return abi.OK;
}
fn coverageIndexRaw(f: *const Font, off: usize, gid: u32) i32 {
    if (off == 0 or off + 4 > f.len) return -1;
    const format = rd16o(f, off);
    if (format == 1) {
        const count = rd16o(f, off + 2);
        var lo: u32 = 0;
        var hi: u32 = count;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const g = rd16o(f, off + 4 + @as(usize, mid) * 2);
            if (gid < g) {
                hi = mid;
            } else if (gid > g) {
                lo = mid + 1;
            } else {
                return @intCast(mid);
            }
        }
        return -1;
    }
    if (format == 2) {
        const count = rd16o(f, off + 2);
        var lo: u32 = 0;
        var hi: u32 = count;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const rec = off + 4 + @as(usize, mid) * 6;
            if (rec + 6 > f.len) return -1;
            const start = rd16o(f, rec);
            const end = rd16o(f, rec + 2);
            if (gid < start) {
                hi = mid;
            } else if (gid > end) {
                lo = mid + 1;
            } else {
                return @intCast(rd16o(f, rec + 4) + gid - start);
            }
        }
        return -1;
    }
    return -1;
}
fn classValueRaw(f: *const Font, off: usize, gid: u32) u32 {
    if (off == 0 or off + 2 > f.len) return 0;
    const format = rd16o(f, off);
    if (format == 1) {
        const start = rd16o(f, off + 2);
        const count = rd16o(f, off + 4);
        if (gid < start or gid >= start + count) return 0;
        return rd16o(f, off + 6 + @as(usize, gid - start) * 2);
    }
    if (format == 2) {
        const count = rd16o(f, off + 2);
        var lo: u32 = 0;
        var hi: u32 = count;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const rec = off + 4 + @as(usize, mid) * 6;
            if (rec + 6 > f.len) return 0;
            const start = rd16o(f, rec);
            const end = rd16o(f, rec + 2);
            if (gid < start) {
                hi = mid;
            } else if (gid > end) {
                lo = mid + 1;
            } else {
                return rd16o(f, rec + 4);
            }
        }
    }
    return 0;
}
fn covCacheSlot(f: *const Font, key: u64) ?*u64 {
    const mf = @constCast(f);
    if (mf.cov_cache == null) {
        const raw = c.calloc(512, @sizeOf(u64)) orelse return null;
        mf.cov_cache = @ptrCast(@alignCast(raw));
    }
    const slot: usize = @intCast((key *% 0x9E3779B97F4A7C15) >> 55);
    return &mf.cov_cache.?[slot];
}
fn covCacheKey(off: usize, kind: u64, gid: u32) u64 {
    return (@as(u64, 1) << 63) | (@as(u64, @intCast(off)) << 34) | (kind << 33) | (@as(u64, gid) << 17);
}
fn coverageIndex(f: *const Font, off: usize, gid: u32) i32 {
    if (off == 0 or gid >= 65536 or off > 0x1FFFFFFF) return coverageIndexRaw(f, off, gid);
    const key = covCacheKey(off, 0, gid);
    const slot = covCacheSlot(f, key) orelse return coverageIndexRaw(f, off, gid);
    if (slot.* & ~@as(u64, 0x1FFFF) == key) return @as(i32, @intCast(slot.* & 0x1FFFF)) - 1;
    const val = coverageIndexRaw(f, off, gid);
    if (val >= -1 and val <= 65535) slot.* = key | @as(u64, @intCast(val + 1));
    return val;
}
fn classValue(f: *const Font, off: usize, gid: u32) u32 {
    if (off == 0 or gid >= 65536 or off > 0x1FFFFFFF) return classValueRaw(f, off, gid);
    if (off + 2 <= f.len and rd16o(f, off) == 1) return classValueRaw(f, off, gid);
    const key = covCacheKey(off, 1, gid);
    const slot = covCacheSlot(f, key) orelse return classValueRaw(f, off, gid);
    if (slot.* & ~@as(u64, 0x1FFFF) == key) return @intCast((slot.* & 0x1FFFF) -| 1);
    const val = classValueRaw(f, off, gid);
    if (val <= 65535) slot.* = key | @as(u64, val + 1);
    return val;
}
fn gdefItemVarStore(f: *const Font) usize {
    if (!f.gdef.present or f.gdef.len < 18) return 0;
    if (rd16o(f, f.gdef.off) != 1 or rd16o(f, f.gdef.off + 2) < 3) return 0;
    const off = rd32(f, f.gdef.off + 14);
    if (off == 0 or f.gdef.off + off + 8 > f.gdef.off + f.gdef.len) return 0;
    return f.gdef.off + off;
}
fn deviceDeltaUnits(f: *const Font, dev: usize, ppem: f32) f32 {
    if (dev == 0 or dev + 6 > f.len) return 0;
    const delta_format = rd16o(f, dev + 4);
    if (delta_format == 0x8000) {
        const store = gdefItemVarStore(f);
        if (store == 0) return 0;
        return varStoreDelta(f, store, rd16o(f, dev), rd16o(f, dev + 2));
    }
    if (!(ppem > 0) or delta_format == 0 or delta_format > 3) return 0;
    const start_size = rd16o(f, dev);
    const end_size = rd16o(f, dev + 2);
    const ppem_i: u32 = @intFromFloat(@round(ppem));
    if (ppem_i < start_size or ppem_i > end_size) return 0;
    const index = ppem_i - start_size;
    const bits: u32 = switch (delta_format) {
        1 => 2,
        2 => 4,
        else => 8,
    };
    const per_word = 16 / bits;
    const word = rd16o(f, dev + 6 + @as(usize, index / per_word) * 2);
    const shift: u5 = @intCast(16 - bits * (index % per_word + 1));
    const mask: u32 = (@as(u32, 1) << @intCast(bits)) - 1;
    var delta: i32 = @intCast((word >> shift) & mask);
    if (delta >= @as(i32, @intCast(@as(u32, 1) << @intCast(bits - 1)))) delta -= @intCast(@as(u32, 1) << @intCast(bits));
    return @as(f32, @floatFromInt(delta)) * @as(f32, @floatFromInt(f.units_per_em)) / ppem;
}
fn valueDeviceDelta(f: *const Font, sub: usize, rec: usize, format: u32, field_bit: u32, ppem: f32) f32 {
    const device_bit = field_bit << 4;
    if ((format & device_bit) == 0) return 0;
    var pos = rec;
    var bit: u32 = 1;
    while (bit < device_bit) : (bit <<= 1) {
        if ((format & bit) != 0) pos += 2;
    }
    const rel = rd16o(f, pos);
    if (rel == 0) return 0;
    return deviceDeltaUnits(f, sub + rel, ppem);
}
fn valueFieldUnits(f: *const Font, sub: usize, rec: usize, format: u32, field_bit: u32, ppem: f32) f32 {
    return @as(f32, @floatFromInt(valueField(f, rec, format, field_bit))) + valueDeviceDelta(f, sub, rec, format, field_bit, ppem);
}
fn lookupList(f: *const Font, table: Table) usize {
    if (!table.present or table.len < 10) return 0;
    const off = rd16o(f, table.off + 8);
    if (off == 0 or table.off + off + 2 > table.off + table.len) return 0;
    return table.off + off;
}
fn valueRecordSize(format: u32) usize {
    var n: usize = 0;
    var bit: u32 = 0;
    while (bit < 8) : (bit += 1) {
        if ((format & (@as(u32, 1) << @intCast(bit))) != 0) n += 2;
    }
    return n;
}
fn valueField(f: *const Font, off: usize, format: u32, field_bit: u32) i32 {
    if ((format & field_bit) == 0) return 0;
    var pos = off;
    var bit: u32 = 1;
    while (bit < field_bit) : (bit <<= 1) {
        if ((format & bit) != 0) pos += 2;
    }
    return rdi16o(f, pos);
}
export fn if_font_gsub_ligature(font: ?*const Font, glyphs: ?[*]const u32, count: usize, out_glyph: ?*u32, out_consumed: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const gs = glyphs orelse return abi.ERR_INVALID;
    const og = out_glyph orelse return abi.ERR_INVALID;
    if (count < 2) return abi.ERR_INVALID;
    og.* = 0;
    if (out_consumed) |o| o.* = 0;
    const list = lookupList(f, f.gsub);
    if (list == 0) return abi.ERR_NOT_FOUND;
    const n_lookups = rd16o(f, list);
    var best_len: usize = 0;
    var best_glyph: u32 = 0;
    var li: u32 = 0;
    while (li < n_lookups) : (li += 1) {
        const lookup = list + rd16o(f, list + 2 + @as(usize, li) * 2);
        if (lookup + 6 > f.len) continue;
        if (rd16o(f, lookup) != 4) continue;
        const n_sub = rd16o(f, lookup + 4);
        var si: u32 = 0;
        while (si < n_sub) : (si += 1) {
            const sub = lookup + rd16o(f, lookup + 6 + @as(usize, si) * 2);
            if (sub + 6 > f.len or rd16o(f, sub) != 1) continue;
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), gs[0]);
            if (cov < 0) continue;
            const n_sets = rd16o(f, sub + 4);
            if (cov >= @as(i32, @intCast(n_sets))) continue;
            const set_off = rd16o(f, sub + 6 + @as(usize, @intCast(cov)) * 2);
            if (set_off == 0) continue;
            const set = sub + set_off;
            if (set + 2 > f.len) continue;
            const n_ligs = rd16o(f, set);
            var gi: u32 = 0;
            while (gi < n_ligs) : (gi += 1) {
                const lig = set + rd16o(f, set + 2 + @as(usize, gi) * 2);
                if (lig + 4 > f.len) continue;
                const lig_glyph = rd16o(f, lig);
                const comp_count = rd16o(f, lig + 2);
                if (comp_count < 2 or comp_count > count or comp_count <= best_len) continue;
                var ok = true;
                var ci: u32 = 1;
                while (ci < comp_count) : (ci += 1) {
                    if (rd16o(f, lig + 4 + @as(usize, ci - 1) * 2) != gs[ci]) {
                        ok = false;
                        break;
                    }
                }
                if (ok and lig_glyph < f.num_glyphs) {
                    best_len = comp_count;
                    best_glyph = lig_glyph;
                }
            }
        }
    }
    if (best_len == 0) return abi.ERR_NOT_FOUND;
    og.* = best_glyph;
    if (out_consumed) |o| o.* = best_len;
    return abi.OK;
}
export fn if_font_gsub_single(font: ?*const Font, glyph: u32, out_glyph: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const og = out_glyph orelse return abi.ERR_INVALID;
    og.* = glyph;
    const list = lookupList(f, f.gsub);
    if (list == 0) return abi.ERR_NOT_FOUND;
    const n_lookups = rd16o(f, list);
    var li: u32 = 0;
    while (li < n_lookups) : (li += 1) {
        const lookup = list + rd16o(f, list + 2 + @as(usize, li) * 2);
        if (lookup + 6 > f.len or rd16o(f, lookup) != 1) continue;
        const n_sub = rd16o(f, lookup + 4);
        var si: u32 = 0;
        while (si < n_sub) : (si += 1) {
            const sub = lookup + rd16o(f, lookup + 6 + @as(usize, si) * 2);
            if (sub + 6 > f.len) continue;
            const format = rd16o(f, sub);
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), glyph);
            if (cov < 0) continue;
            if (format == 1) {
                const delta = rdi16o(f, sub + 4);
                const gid: u32 = @intCast(@mod(@as(i32, @intCast(glyph)) + delta, 65536));
                if (gid < f.num_glyphs) {
                    og.* = gid;
                    return abi.OK;
                }
            } else if (format == 2) {
                const n = rd16o(f, sub + 4);
                if (cov < @as(i32, @intCast(n))) {
                    const gid = rd16o(f, sub + 6 + @as(usize, @intCast(cov)) * 2);
                    if (gid < f.num_glyphs) {
                        og.* = gid;
                        return abi.OK;
                    }
                }
            }
        }
    }
    return abi.ERR_NOT_FOUND;
}
fn gposPairUnits(f: *const Font, left: u32, right: u32, ppem: f32) ?f32 {
    const list = lookupList(f, f.gpos);
    if (list == 0) return null;
    const n_lookups = rd16o(f, list);
    var li: u32 = 0;
    while (li < n_lookups) : (li += 1) {
        const lookup = list + rd16o(f, list + 2 + @as(usize, li) * 2);
        if (lookup + 6 > f.len or rd16o(f, lookup) != 2) continue;
        const n_sub = rd16o(f, lookup + 4);
        var si: u32 = 0;
        while (si < n_sub) : (si += 1) {
            const sub = lookup + rd16o(f, lookup + 6 + @as(usize, si) * 2);
            if (sub + 10 > f.len) continue;
            const format = rd16o(f, sub);
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), left);
            if (cov < 0) continue;
            const vf1 = rd16o(f, sub + 4);
            const vf2 = rd16o(f, sub + 6);
            if (format == 1) {
                const n_sets = rd16o(f, sub + 8);
                if (cov >= @as(i32, @intCast(n_sets))) continue;
                const set = sub + rd16o(f, sub + 10 + @as(usize, @intCast(cov)) * 2);
                if (set + 2 > f.len) continue;
                const n_pairs = rd16o(f, set);
                const rec_size = 2 + valueRecordSize(vf1) + valueRecordSize(vf2);
                var lo: u32 = 0;
                var hi: u32 = n_pairs;
                while (lo < hi) {
                    const mid = lo + (hi - lo) / 2;
                    const rec = set + 2 + @as(usize, mid) * rec_size;
                    if (rec + rec_size > f.len) break;
                    const second = rd16o(f, rec);
                    if (right < second) {
                        hi = mid;
                    } else if (right > second) {
                        lo = mid + 1;
                    } else {
                        return valueFieldUnits(f, sub, rec + 2, vf1, 4, ppem);
                    }
                }
            } else if (format == 2) {
                if (sub + 16 > f.len) continue;
                const class1_off = rd16o(f, sub + 8);
                const class2_off = rd16o(f, sub + 10);
                const n_class1 = rd16o(f, sub + 12);
                const n_class2 = rd16o(f, sub + 14);
                const c1 = classValue(f, sub + class1_off, left);
                const c2 = classValue(f, sub + class2_off, right);
                if (c1 >= n_class1 or c2 >= n_class2) continue;
                const rec_size = valueRecordSize(vf1) + valueRecordSize(vf2);
                const rec = sub + 16 + (@as(usize, c1) * n_class2 + c2) * rec_size;
                if (rec + rec_size > f.len) continue;
                const v = valueFieldUnits(f, sub, rec, vf1, 4, ppem);
                if (v != 0) return v;
            }
        }
    }
    return null;
}
fn kernTableUnits(f: *const Font, left: u32, right: u32) ?i32 {
    if (!f.kern.present or f.kern.len < 4) return null;
    if (rd16o(f, f.kern.off) != 0) return null;
    const n_tables = rd16o(f, f.kern.off + 2);
    var pc = f.kern.off + 4;
    var ti: u32 = 0;
    while (ti < n_tables) : (ti += 1) {
        if (pc + 6 > f.kern.off + f.kern.len) break;
        const sub_len = rd16o(f, pc + 2);
        const coverage = rd16o(f, pc + 4);
        if (sub_len < 6) break;
        if ((coverage >> 8) == 0 and pc + 14 <= f.kern.off + f.kern.len) {
            const n_pairs = rd16o(f, pc + 6);
            const key = (left << 16) | right;
            var lo: u32 = 0;
            var hi: u32 = n_pairs;
            while (lo < hi) {
                const mid = lo + (hi - lo) / 2;
                const rec = pc + 14 + @as(usize, mid) * 6;
                if (rec + 6 > f.kern.off + f.kern.len) break;
                const pair_key = rd32(f, rec);
                if (key < pair_key) {
                    hi = mid;
                } else if (key > pair_key) {
                    lo = mid + 1;
                } else {
                    return rdi16o(f, rec + 4);
                }
            }
        }
        pc += sub_len;
    }
    return null;
}
export fn if_font_kerning(font: ?*const Font, left_glyph: u32, right_glyph: u32, size: f32, out_adjust: ?*f32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out_adjust orelse return abi.ERR_INVALID;
    o.* = 0;
    if (!(size > 0) or size > 10000) return abi.ERR_INVALID;
    const units = gposPairUnits(f, left_glyph, right_glyph, size) orelse if (kernTableUnits(f, left_glyph, right_glyph)) |k| @as(f32, @floatFromInt(k)) else return abi.ERR_NOT_FOUND;
    o.* = units * size / @as(f32, @floatFromInt(f.units_per_em));
    return abi.OK;
}
export fn if_font_gpos_single(font: ?*const Font, glyph: u32, size: f32, out_x_advance: ?*f32, out_x_offset: ?*f32, out_y_offset: ?*f32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_x_advance) |o| o.* = 0;
    if (out_x_offset) |o| o.* = 0;
    if (out_y_offset) |o| o.* = 0;
    if (!(size > 0) or size > 10000) return abi.ERR_INVALID;
    const scale = size / @as(f32, @floatFromInt(f.units_per_em));
    const list = lookupList(f, f.gpos);
    if (list == 0) return abi.ERR_NOT_FOUND;
    const n_lookups = rd16o(f, list);
    var li: u32 = 0;
    while (li < n_lookups) : (li += 1) {
        const lookup = list + rd16o(f, list + 2 + @as(usize, li) * 2);
        if (lookup + 6 > f.len or rd16o(f, lookup) != 1) continue;
        const n_sub = rd16o(f, lookup + 4);
        var si: u32 = 0;
        while (si < n_sub) : (si += 1) {
            const sub = lookup + rd16o(f, lookup + 6 + @as(usize, si) * 2);
            if (sub + 6 > f.len) continue;
            const format = rd16o(f, sub);
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), glyph);
            if (cov < 0) continue;
            const vf = rd16o(f, sub + 4);
            var rec: usize = 0;
            if (format == 1) {
                rec = sub + 6;
            } else if (format == 2) {
                const n = rd16o(f, sub + 6);
                if (cov >= @as(i32, @intCast(n))) continue;
                rec = sub + 8 + @as(usize, @intCast(cov)) * valueRecordSize(vf);
            } else continue;
            if (out_x_advance) |o| o.* = valueFieldUnits(f, sub, rec, vf, 4, size) * scale;
            if (out_x_offset) |o| o.* = valueFieldUnits(f, sub, rec, vf, 1, size) * scale;
            if (out_y_offset) |o| o.* = valueFieldUnits(f, sub, rec, vf, 2, size) * scale;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
fn anchorPoint(f: *const Font, off: usize, ppem: f32, out_x: *f32, out_y: *f32) bool {
    if (off == 0 or off + 6 > f.len) return false;
    out_x.* = @floatFromInt(rdi16o(f, off + 2));
    out_y.* = @floatFromInt(rdi16o(f, off + 4));
    if (rd16o(f, off) == 3 and off + 10 <= f.len) {
        const x_rel = rd16o(f, off + 6);
        const y_rel = rd16o(f, off + 8);
        if (x_rel != 0) out_x.* += deviceDeltaUnits(f, off + x_rel, ppem);
        if (y_rel != 0) out_y.* += deviceDeltaUnits(f, off + y_rel, ppem);
    }
    return true;
}
export fn if_font_gpos_mark(font: ?*const Font, base_glyph: u32, mark_glyph: u32, size: f32, out_dx: ?*f32, out_dy: ?*f32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const odx = out_dx orelse return abi.ERR_INVALID;
    const ody = out_dy orelse return abi.ERR_INVALID;
    odx.* = 0;
    ody.* = 0;
    if (!(size > 0) or size > 10000) return abi.ERR_INVALID;
    const scale = size / @as(f32, @floatFromInt(f.units_per_em));
    const list = lookupList(f, f.gpos);
    if (list == 0) return abi.ERR_NOT_FOUND;
    const n_lookups = rd16o(f, list);
    var li: u32 = 0;
    while (li < n_lookups) : (li += 1) {
        const lookup = list + rd16o(f, list + 2 + @as(usize, li) * 2);
        if (lookup + 6 > f.len or rd16o(f, lookup) != 4) continue;
        const n_sub = rd16o(f, lookup + 4);
        var si: u32 = 0;
        while (si < n_sub) : (si += 1) {
            const sub = lookup + rd16o(f, lookup + 6 + @as(usize, si) * 2);
            if (sub + 12 > f.len or rd16o(f, sub) != 1) continue;
            const mark_cov = coverageIndex(f, sub + rd16o(f, sub + 2), mark_glyph);
            if (mark_cov < 0) continue;
            const base_cov = coverageIndex(f, sub + rd16o(f, sub + 4), base_glyph);
            if (base_cov < 0) continue;
            const class_count = rd16o(f, sub + 6);
            const mark_array = sub + rd16o(f, sub + 8);
            const base_array = sub + rd16o(f, sub + 10);
            if (mark_array + 2 > f.len or base_array + 2 > f.len) continue;
            const mark_rec = mark_array + 2 + @as(usize, @intCast(mark_cov)) * 4;
            if (mark_rec + 4 > f.len) continue;
            const mark_class = rd16o(f, mark_rec);
            if (mark_class >= class_count) continue;
            const mark_anchor = mark_array + rd16o(f, mark_rec + 2);
            const base_rec = base_array + 2 + (@as(usize, @intCast(base_cov)) * class_count + mark_class) * 2;
            if (base_rec + 2 > f.len) continue;
            const base_anchor_off = rd16o(f, base_rec);
            if (base_anchor_off == 0) continue;
            var mx: f32 = 0;
            var my: f32 = 0;
            var bx: f32 = 0;
            var by: f32 = 0;
            if (!anchorPoint(f, mark_anchor, size, &mx, &my)) continue;
            if (!anchorPoint(f, base_array + base_anchor_off, size, &bx, &by)) continue;
            odx.* = (bx - mx) * scale;
            ody.* = (by - my) * scale;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
pub const OtGlyph = extern struct {
    glyph_id: u32,
    cluster: u32,
    mask: u32,
    x_advance: f32,
    y_advance: f32,
    x_offset: f32,
    y_offset: f32,
    attach_dx: f32,
    attach: i32,
    lig_comp: u16,
    lig_id: u16,
};
fn otTag(s: *const [4]u8) u32 {
    return (@as(u32, s[0]) << 24) | (@as(u32, s[1]) << 16) | (@as(u32, s[2]) << 8) | s[3];
}
fn gdefClass(f: *const Font, gid: u32) u32 {
    if (!f.gdef.present or f.gdef.len < 12) return 0;
    const off = rd16o(f, f.gdef.off + 4);
    if (off == 0) return 0;
    return classValue(f, f.gdef.off + off, gid);
}
fn gdefMarkAttachClass(f: *const Font, gid: u32) u32 {
    if (!f.gdef.present or f.gdef.len < 12) return 0;
    const off = rd16o(f, f.gdef.off + 10);
    if (off == 0) return 0;
    return classValue(f, f.gdef.off + off, gid);
}
fn inMarkFilteringSet(f: *const Font, set_index: u32, gid: u32) bool {
    if (!f.gdef.present or f.gdef.len < 14) return true;
    if (rd16o(f, f.gdef.off) != 1 or rd16o(f, f.gdef.off + 2) < 2) return true;
    const off = rd16o(f, f.gdef.off + 12);
    if (off == 0) return true;
    const sets = f.gdef.off + off;
    if (sets + 4 > f.len or rd16o(f, sets) != 1) return true;
    const count = rd16o(f, sets + 2);
    if (set_index >= count) return true;
    const cov_off = rd32(f, sets + 4 + @as(usize, set_index) * 4);
    if (cov_off == 0) return true;
    return coverageIndex(f, sets + cov_off, gid) >= 0;
}
const OtCtx = struct {
    f: *const Font,
    table: Table,
    is_gpos: bool,
    buf: *Vec(OtGlyph),
    feature_bit: u32,
    depth: u32 = 0,
    lig_counter: u16 = 1,
    applied: u32 = 0,
};
fn otLookup(f: *const Font, table: Table, index: u32) ?usize {
    const list = lookupList(f, table);
    if (list == 0) return null;
    const n = rd16o(f, list);
    if (index >= n) return null;
    const off = rd16o(f, list + 2 + @as(usize, index) * 2);
    if (off == 0) return null;
    const lookup = list + off;
    if (lookup + 6 > f.len) return null;
    return lookup;
}
fn otIgnore(ctx: *const OtCtx, lookup: usize, glyph: OtGlyph) bool {
    if ((glyph.mask & 0x80000000) != 0 and glyph.mask != 0xFFFFFFFF) return true;
    const gid = glyph.glyph_id;
    const flag = rd16o(ctx.f, lookup + 2);
    if ((flag & 0x001E) == 0 and (flag >> 8) == 0) return false;
    const class = gdefClass(ctx.f, gid);
    if (class == 1 and (flag & 0x0002) != 0) return true;
    if (class == 2 and (flag & 0x0004) != 0) return true;
    if (class == 3) {
        if ((flag & 0x0008) != 0) return true;
        const attach_class = flag >> 8;
        if (attach_class != 0 and gdefMarkAttachClass(ctx.f, gid) != attach_class) return true;
        if ((flag & 0x0010) != 0) {
            const n_sub = rd16o(ctx.f, lookup + 4);
            const set_pos = lookup + 6 + @as(usize, n_sub) * 2;
            if (set_pos + 2 <= ctx.f.len) {
                const set_index = rd16o(ctx.f, set_pos);
                if (!inMarkFilteringSet(ctx.f, set_index, gid)) return true;
            }
        }
    }
    return false;
}
fn otNext(ctx: *const OtCtx, lookup: usize, from: usize) ?usize {
    var i = from;
    while (i < ctx.buf.len) : (i += 1) {
        if (!otIgnore(ctx, lookup, ctx.buf.at(i))) return i;
    }
    return null;
}
fn otPrev(ctx: *const OtCtx, lookup: usize, from: usize) ?usize {
    var i = from;
    while (i > 0) {
        i -= 1;
        if (!otIgnore(ctx, lookup, ctx.buf.at(i))) return i;
    }
    return null;
}
const Matcher = struct { kind: u8, value: u32, aux: u32 = 0 };
fn matcherHits(ctx: *const OtCtx, m: Matcher, gid: u32) bool {
    return switch (m.kind) {
        0 => gid == m.value,
        1 => classValue(ctx.f, m.value, gid) == m.aux,
        else => coverageIndex(ctx.f, m.value, gid) >= 0,
    };
}
fn classMatcher(class_def_off: usize, class: u32) Matcher {
    return .{ .kind = 1, .value = @intCast(class_def_off), .aux = class };
}
fn matchInput(ctx: *const OtCtx, lookup: usize, start: usize, matchers: []const Matcher, out_idx: *[64]usize) bool {
    if (matchers.len == 0 or matchers.len > 64) return false;
    var pos: ?usize = start;
    for (matchers, 0..) |m, mi| {
        const p = pos orelse return false;
        if (p >= ctx.buf.len) return false;
        if (mi > 0 and otIgnore(ctx, lookup, ctx.buf.at(p))) return false;
        if (mi > 0 and (ctx.buf.at(p).mask & 0x40000000) != 0 and ctx.buf.at(p).mask != 0xFFFFFFFF) return false;
        if (!matcherHits(ctx, m, ctx.buf.at(p).glyph_id)) return false;
        out_idx[mi] = p;
        pos = otNext(ctx, lookup, p + 1);
    }
    return true;
}
fn matchBacktrack(ctx: *const OtCtx, lookup: usize, start: usize, matchers: []const Matcher) bool {
    var pos: ?usize = otPrev(ctx, lookup, start);
    for (matchers) |m| {
        const p = pos orelse return false;
        if (!matcherHits(ctx, m, ctx.buf.at(p).glyph_id)) return false;
        pos = otPrev(ctx, lookup, p);
    }
    return true;
}
fn matchLookahead(ctx: *const OtCtx, lookup: usize, after: usize, matchers: []const Matcher) bool {
    var pos: ?usize = otNext(ctx, lookup, after);
    for (matchers) |m| {
        const p = pos orelse return false;
        if (!matcherHits(ctx, m, ctx.buf.at(p).glyph_id)) return false;
        pos = otNext(ctx, lookup, p + 1);
    }
    return true;
}
fn bufDelete(ctx: *OtCtx, index: usize) void {
    var i = index;
    while (i + 1 < ctx.buf.len) : (i += 1) ctx.buf.items.?[i] = ctx.buf.items.?[i + 1];
    if (ctx.buf.len > 0) ctx.buf.len -= 1;
    for (0..ctx.buf.len) |j| {
        if (ctx.buf.items.?[j].attach > @as(i32, @intCast(index))) ctx.buf.items.?[j].attach -= 1;
    }
}
fn bufInsert(ctx: *OtCtx, index: usize, glyph: OtGlyph) bool {
    if (!ctx.buf.push(glyph)) return false;
    var i = ctx.buf.len - 1;
    while (i > index) : (i -= 1) ctx.buf.items.?[i] = ctx.buf.items.?[i - 1];
    ctx.buf.items.?[index] = glyph;
    for (0..ctx.buf.len) |j| {
        if (j != index and ctx.buf.items.?[j].attach >= @as(i32, @intCast(index))) ctx.buf.items.?[j].attach += 1;
    }
    return true;
}
fn applyRecords(ctx: *OtCtx, records_off: usize, record_count: usize, matched: *const [64]usize, matched_count: usize) void {
    if (ctx.depth >= 8) return;
    var r: usize = 0;
    while (r < record_count) : (r += 1) {
        const rec = records_off + r * 4;
        if (rec + 4 > ctx.f.len) return;
        const seq_index = rd16o(ctx.f, rec);
        const lookup_index = rd16o(ctx.f, rec + 2);
        if (seq_index >= matched_count) continue;
        const at = matched[seq_index];
        if (at >= ctx.buf.len) continue;
        ctx.depth += 1;
        _ = applyLookupAt(ctx, lookup_index, at);
        ctx.depth -= 1;
    }
}
fn contextualApply(ctx: *OtCtx, lookup: usize, sub: usize, start: usize, chaining: bool) ?usize {
    const f = ctx.f;
    const format = rd16o(f, sub);
    if (sub + 6 > f.len) return null;
    var backtrack: [64]Matcher = undefined;
    var input: [64]Matcher = undefined;
    var lookahead: [64]Matcher = undefined;
    var n_back: usize = 0;
    var n_input: usize = 0;
    var n_look: usize = 0;
    var record_count: usize = 0;
    var records_off: usize = 0;
    if (format == 1) {
        const cov = coverageIndex(f, sub + rd16o(f, sub + 2), ctx.buf.at(start).glyph_id);
        if (cov < 0) return null;
        const n_sets = rd16o(f, sub + 4);
        if (cov >= @as(i32, @intCast(n_sets))) return null;
        const set_off = rd16o(f, sub + 6 + @as(usize, @intCast(cov)) * 2);
        if (set_off == 0) return null;
        const set = sub + set_off;
        if (set + 2 > f.len) return null;
        const n_rules = rd16o(f, set);
        var ri: u32 = 0;
        while (ri < n_rules) : (ri += 1) {
            const rule_off = rd16o(f, set + 2 + @as(usize, ri) * 2);
            if (rule_off == 0) continue;
            const rule = set + rule_off;
            if (rule + 4 > f.len) continue;
            var pos = rule;
            n_back = 0;
            n_look = 0;
            if (chaining) {
                const bc = rd16o(f, pos);
                pos += 2;
                if (bc > 64 or pos + @as(usize, bc) * 2 + 2 > f.len) continue;
                for (0..bc) |i| backtrack[i] = .{ .kind = 0, .value = rd16o(f, pos + i * 2) };
                n_back = bc;
                pos += @as(usize, bc) * 2;
            }
            const glyph_count = rd16o(f, pos);
            pos += 2;
            if (glyph_count == 0 or glyph_count > 64) continue;
            var subst_count: u32 = 0;
            if (!chaining) {
                if (pos + 2 > f.len) continue;
                subst_count = rd16o(f, pos);
                pos += 2;
            }
            if (pos + @as(usize, glyph_count - 1) * 2 + 2 > f.len) continue;
            input[0] = .{ .kind = 2, .value = @intCast(sub + rd16o(f, sub + 2)) };
            for (1..glyph_count) |i| input[i] = .{ .kind = 0, .value = rd16o(f, pos + (i - 1) * 2) };
            n_input = glyph_count;
            pos += @as(usize, glyph_count - 1) * 2;
            if (chaining) {
                const lc = rd16o(f, pos);
                pos += 2;
                if (lc > 64 or pos + @as(usize, lc) * 2 + 2 > f.len) continue;
                for (0..lc) |i| lookahead[i] = .{ .kind = 0, .value = rd16o(f, pos + i * 2) };
                n_look = lc;
                pos += @as(usize, lc) * 2;
                if (pos + 2 > f.len) continue;
                record_count = rd16o(f, pos);
                records_off = pos + 2;
            } else {
                record_count = subst_count;
                records_off = pos;
            }
            var matched: [64]usize = undefined;
            if (!matchBacktrack(ctx, lookup, start, backtrack[0..n_back])) continue;
            if (!matchInput(ctx, lookup, start, input[0..n_input], &matched)) continue;
            if (!matchLookahead(ctx, lookup, matched[n_input - 1] + 1, lookahead[0..n_look])) continue;
            const before_len = ctx.buf.len;
            applyRecords(ctx, records_off, record_count, &matched, n_input);
            ctx.applied += 1;
            const grown: i64 = @as(i64, @intCast(ctx.buf.len)) - @as(i64, @intCast(before_len));
            const next_pos: i64 = @as(i64, @intCast(matched[n_input - 1] + 1)) + grown;
            return if (next_pos > @as(i64, @intCast(matched[0]))) @intCast(next_pos) else matched[0] + 1;
        }
        return null;
    }
    if (format == 2) {
        if (sub + 12 > f.len) return null;
        const cov_off = sub + rd16o(f, sub + 2);
        if (coverageIndex(f, cov_off, ctx.buf.at(start).glyph_id) < 0) return null;
        var pos = sub + 4;
        var back_class_off: usize = 0;
        var look_class_off: usize = 0;
        if (chaining) {
            back_class_off = sub + rd16o(f, pos);
            pos += 2;
        }
        const input_class_off = sub + rd16o(f, pos);
        pos += 2;
        if (chaining) {
            look_class_off = sub + rd16o(f, pos);
            pos += 2;
        }
        const n_sets = rd16o(f, pos);
        pos += 2;
        const start_class = classValue(f, input_class_off, ctx.buf.at(start).glyph_id);
        if (start_class >= n_sets) return null;
        const set_off = rd16o(f, pos + @as(usize, start_class) * 2);
        if (set_off == 0) return null;
        const set = sub + set_off;
        if (set + 2 > f.len) return null;
        const n_rules = rd16o(f, set);
        var ri: u32 = 0;
        while (ri < n_rules) : (ri += 1) {
            const rule_off = rd16o(f, set + 2 + @as(usize, ri) * 2);
            if (rule_off == 0) continue;
            const rule = set + rule_off;
            if (rule + 4 > f.len) continue;
            var rpos = rule;
            n_back = 0;
            n_look = 0;
            if (chaining) {
                const bc = rd16o(f, rpos);
                rpos += 2;
                if (bc > 64 or rpos + @as(usize, bc) * 2 + 2 > f.len) continue;
                for (0..bc) |i| backtrack[i] = classMatcher(back_class_off, rd16o(f, rpos + i * 2));
                n_back = bc;
                rpos += @as(usize, bc) * 2;
            }
            const glyph_count = rd16o(f, rpos);
            rpos += 2;
            if (glyph_count == 0 or glyph_count > 64) continue;
            var subst_count: u32 = 0;
            if (!chaining) {
                if (rpos + 2 > f.len) continue;
                subst_count = rd16o(f, rpos);
                rpos += 2;
            }
            if (rpos + @as(usize, glyph_count - 1) * 2 + 2 > f.len) continue;
            input[0] = .{ .kind = 2, .value = @intCast(cov_off) };
            for (1..glyph_count) |i| input[i] = classMatcher(input_class_off, rd16o(f, rpos + (i - 1) * 2));
            n_input = glyph_count;
            rpos += @as(usize, glyph_count - 1) * 2;
            if (chaining) {
                const lc = rd16o(f, rpos);
                rpos += 2;
                if (lc > 64 or rpos + @as(usize, lc) * 2 + 2 > f.len) continue;
                for (0..lc) |i| lookahead[i] = classMatcher(look_class_off, rd16o(f, rpos + i * 2));
                n_look = lc;
                rpos += @as(usize, lc) * 2;
                if (rpos + 2 > f.len) continue;
                record_count = rd16o(f, rpos);
                records_off = rpos + 2;
            } else {
                record_count = subst_count;
                records_off = rpos;
            }
            var matched: [64]usize = undefined;
            if (!matchBacktrack(ctx, lookup, start, backtrack[0..n_back])) continue;
            if (!matchInput(ctx, lookup, start, input[0..n_input], &matched)) continue;
            if (!matchLookahead(ctx, lookup, matched[n_input - 1] + 1, lookahead[0..n_look])) continue;
            const before_len = ctx.buf.len;
            applyRecords(ctx, records_off, record_count, &matched, n_input);
            ctx.applied += 1;
            const grown: i64 = @as(i64, @intCast(ctx.buf.len)) - @as(i64, @intCast(before_len));
            const next_pos: i64 = @as(i64, @intCast(matched[n_input - 1] + 1)) + grown;
            return if (next_pos > @as(i64, @intCast(matched[0]))) @intCast(next_pos) else matched[0] + 1;
        }
        return null;
    }
    if (format == 3) {
        var pos = sub + 2;
        n_back = 0;
        n_look = 0;
        if (chaining) {
            const bc = rd16o(f, pos);
            pos += 2;
            if (bc > 64 or pos + @as(usize, bc) * 2 + 2 > f.len) return null;
            for (0..bc) |i| backtrack[i] = .{ .kind = 2, .value = @intCast(sub + rd16o(f, pos + i * 2)) };
            n_back = bc;
            pos += @as(usize, bc) * 2;
        }
        const glyph_count = rd16o(f, pos);
        pos += 2;
        if (glyph_count == 0 or glyph_count > 64) return null;
        if (pos + @as(usize, glyph_count) * 2 + 2 > f.len) return null;
        for (0..glyph_count) |i| input[i] = .{ .kind = 2, .value = @intCast(sub + rd16o(f, pos + i * 2)) };
        n_input = glyph_count;
        pos += @as(usize, glyph_count) * 2;
        if (chaining) {
            const lc = rd16o(f, pos);
            pos += 2;
            if (lc > 64 or pos + @as(usize, lc) * 2 + 2 > f.len) return null;
            for (0..lc) |i| lookahead[i] = .{ .kind = 2, .value = @intCast(sub + rd16o(f, pos + i * 2)) };
            n_look = lc;
            pos += @as(usize, lc) * 2;
        }
        if (pos + 2 > f.len) return null;
        record_count = rd16o(f, pos);
        records_off = pos + 2;
        var matched: [64]usize = undefined;
        if (!matchBacktrack(ctx, lookup, start, backtrack[0..n_back])) return null;
        if (!matchInput(ctx, lookup, start, input[0..n_input], &matched)) return null;
        if (!matchLookahead(ctx, lookup, matched[n_input - 1] + 1, lookahead[0..n_look])) return null;
        const before_len = ctx.buf.len;
        applyRecords(ctx, records_off, record_count, &matched, n_input);
        ctx.applied += 1;
        const grown: i64 = @as(i64, @intCast(ctx.buf.len)) - @as(i64, @intCast(before_len));
        const next_pos: i64 = @as(i64, @intCast(matched[n_input - 1] + 1)) + grown;
        return if (next_pos > @as(i64, @intCast(matched[0]))) @intCast(next_pos) else matched[0] + 1;
    }
    return null;
}
fn gsubApplySub(ctx: *OtCtx, lookup: usize, lookup_type: u32, sub: usize, start: usize) ?usize {
    const f = ctx.f;
    const gid = ctx.buf.at(start).glyph_id;
    switch (lookup_type) {
        1 => {
            if (sub + 6 > f.len) return null;
            const format = rd16o(f, sub);
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), gid);
            if (cov < 0) return null;
            var new_gid: u32 = 0;
            if (format == 1) {
                new_gid = @intCast(@mod(@as(i32, @intCast(gid)) + rdi16o(f, sub + 4), 65536));
            } else if (format == 2) {
                const n = rd16o(f, sub + 4);
                if (cov >= @as(i32, @intCast(n))) return null;
                new_gid = rd16o(f, sub + 6 + @as(usize, @intCast(cov)) * 2);
            } else return null;
            if (new_gid >= f.num_glyphs) return null;
            ctx.buf.items.?[start].glyph_id = new_gid;
            ctx.applied += 1;
            return start + 1;
        },
        2 => {
            if (sub + 6 > f.len or rd16o(f, sub) != 1) return null;
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), gid);
            if (cov < 0) return null;
            const n_sets = rd16o(f, sub + 4);
            if (cov >= @as(i32, @intCast(n_sets))) return null;
            const set_off = rd16o(f, sub + 6 + @as(usize, @intCast(cov)) * 2);
            if (set_off == 0) return null;
            const set = sub + set_off;
            if (set + 2 > f.len) return null;
            const n = rd16o(f, set);
            if (n > 64 or set + 2 + @as(usize, n) * 2 > f.len) return null;
            if (n == 0) {
                bufDelete(ctx, start);
                ctx.applied += 1;
                return start;
            }
            const orig = ctx.buf.at(start);
            ctx.buf.items.?[start].glyph_id = rd16o(f, set + 2);
            var i: usize = 1;
            while (i < n) : (i += 1) {
                var extra = orig;
                extra.glyph_id = rd16o(f, set + 2 + i * 2);
                extra.attach = -1;
                if (!bufInsert(ctx, start + i, extra)) return start + n;
            }
            ctx.applied += 1;
            return start + n;
        },
        3 => {
            if (sub + 6 > f.len or rd16o(f, sub) != 1) return null;
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), gid);
            if (cov < 0) return null;
            const n_sets = rd16o(f, sub + 4);
            if (cov >= @as(i32, @intCast(n_sets))) return null;
            const set_off = rd16o(f, sub + 6 + @as(usize, @intCast(cov)) * 2);
            if (set_off == 0) return null;
            const set = sub + set_off;
            if (set + 4 > f.len or rd16o(f, set) == 0) return null;
            const new_gid = rd16o(f, set + 2);
            if (new_gid >= f.num_glyphs) return null;
            ctx.buf.items.?[start].glyph_id = new_gid;
            ctx.applied += 1;
            return start + 1;
        },
        4 => {
            if (sub + 6 > f.len or rd16o(f, sub) != 1) return null;
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), gid);
            if (cov < 0) return null;
            const n_sets = rd16o(f, sub + 4);
            if (cov >= @as(i32, @intCast(n_sets))) return null;
            const set_off = rd16o(f, sub + 6 + @as(usize, @intCast(cov)) * 2);
            if (set_off == 0) return null;
            const set = sub + set_off;
            if (set + 2 > f.len) return null;
            const n_ligs = rd16o(f, set);
            var best_len: usize = 0;
            var best_glyph: u32 = 0;
            var best_idx: [64]usize = undefined;
            var gi: u32 = 0;
            while (gi < n_ligs) : (gi += 1) {
                const lig_off = rd16o(f, set + 2 + @as(usize, gi) * 2);
                if (lig_off == 0) continue;
                const lig = set + lig_off;
                if (lig + 4 > f.len) continue;
                const lig_glyph = rd16o(f, lig);
                const comp_count = rd16o(f, lig + 2);
                if (comp_count < 2 or comp_count > 64 or comp_count <= best_len) continue;
                if (lig + 4 + @as(usize, comp_count - 1) * 2 > f.len) continue;
                var matchers: [64]Matcher = undefined;
                matchers[0] = .{ .kind = 0, .value = gid };
                for (1..comp_count) |i| matchers[i] = .{ .kind = 0, .value = rd16o(f, lig + 4 + (i - 1) * 2) };
                var idx: [64]usize = undefined;
                if (matchInput(ctx, lookup, start, matchers[0..comp_count], &idx) and lig_glyph < f.num_glyphs) {
                    best_len = comp_count;
                    best_glyph = lig_glyph;
                    best_idx = idx;
                }
            }
            if (best_len == 0) return null;
            ctx.buf.items.?[start].glyph_id = best_glyph;
            ctx.buf.items.?[start].lig_comp = @intCast(best_len);
            ctx.buf.items.?[start].lig_id = ctx.lig_counter;
            ctx.lig_counter +%= 1;
            if (ctx.lig_counter == 0) ctx.lig_counter = 1;
            var i = best_len;
            while (i > 1) {
                i -= 1;
                bufDelete(ctx, best_idx[i]);
            }
            ctx.applied += 1;
            return start + 1;
        },
        5 => return contextualApply(ctx, lookup, sub, start, false),
        6 => return contextualApply(ctx, lookup, sub, start, true),
        7 => {
            if (sub + 8 > f.len or rd16o(f, sub) != 1) return null;
            const ext_type = rd16o(f, sub + 2);
            const ext_off = rd32(f, sub + 4);
            if (ext_off == 0 or ext_type == 7) return null;
            return gsubApplySub(ctx, lookup, ext_type, sub + ext_off, start);
        },
        8 => {
            if (sub + 10 > f.len or rd16o(f, sub) != 1) return null;
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), gid);
            if (cov < 0) return null;
            var pos = sub + 4;
            const bc = rd16o(f, pos);
            pos += 2;
            if (bc > 64 or pos + @as(usize, bc) * 2 + 2 > f.len) return null;
            var backtrack: [64]Matcher = undefined;
            for (0..bc) |i| backtrack[i] = .{ .kind = 2, .value = @intCast(sub + rd16o(f, pos + i * 2)) };
            pos += @as(usize, bc) * 2;
            const lc = rd16o(f, pos);
            pos += 2;
            if (lc > 64 or pos + @as(usize, lc) * 2 + 2 > f.len) return null;
            var lookahead: [64]Matcher = undefined;
            for (0..lc) |i| lookahead[i] = .{ .kind = 2, .value = @intCast(sub + rd16o(f, pos + i * 2)) };
            pos += @as(usize, lc) * 2;
            const n_subst = rd16o(f, pos);
            pos += 2;
            if (cov >= @as(i32, @intCast(n_subst))) return null;
            if (!matchBacktrack(ctx, lookup, start, backtrack[0..bc])) return null;
            if (!matchLookahead(ctx, lookup, start + 1, lookahead[0..lc])) return null;
            const new_gid = rd16o(f, pos + @as(usize, @intCast(cov)) * 2);
            if (new_gid >= f.num_glyphs) return null;
            ctx.buf.items.?[start].glyph_id = new_gid;
            ctx.applied += 1;
            return start + 1;
        },
        else => return null,
    }
}
fn otPen(ctx: *const OtCtx, index: usize) f32 {
    var pen: f32 = 0;
    for (0..@min(index, ctx.buf.len)) |i| pen += ctx.buf.at(i).x_advance;
    return pen;
}
fn applyValueRecord(ctx: *OtCtx, index: usize, sub: usize, rec: usize, format: u32) void {
    if (format == 0) return;
    const g = &ctx.buf.items.?[index];
    g.x_offset += valueFieldUnits(ctx.f, sub, rec, format, 1, 0);
    g.y_offset += valueFieldUnits(ctx.f, sub, rec, format, 2, 0);
    g.x_advance += valueFieldUnits(ctx.f, sub, rec, format, 4, 0);
    g.y_advance += valueFieldUnits(ctx.f, sub, rec, format, 8, 0);
    ctx.applied += 1;
}
fn markAnchorAttach(ctx: *OtCtx, mark_index: usize, base_index: usize, base_anchor_off: usize, mark_anchor_off: usize) bool {
    var mx: f32 = 0;
    var my: f32 = 0;
    var bx: f32 = 0;
    var by: f32 = 0;
    if (!anchorPoint(ctx.f, mark_anchor_off, 0, &mx, &my)) return false;
    if (!anchorPoint(ctx.f, base_anchor_off, 0, &bx, &by)) return false;
    const base = ctx.buf.at(base_index);
    const mark = &ctx.buf.items.?[mark_index];
    mark.attach = @intCast(base_index);
    mark.attach_dx = bx - mx;
    mark.x_offset = otPen(ctx, base_index) + base.x_offset + mark.attach_dx - otPen(ctx, mark_index);
    mark.y_offset = base.y_offset + (by - my);
    ctx.applied += 1;
    return true;
}
fn gposMarkApply(ctx: *OtCtx, lookup: usize, sub: usize, start: usize, kind: u32) ?usize {
    const f = ctx.f;
    if (sub + 12 > f.len or rd16o(f, sub) != 1) return null;
    const mark_cov = coverageIndex(f, sub + rd16o(f, sub + 2), ctx.buf.at(start).glyph_id);
    if (mark_cov < 0) return null;
    const class_count = rd16o(f, sub + 6);
    if (class_count == 0) return null;
    const mark_array = sub + rd16o(f, sub + 8);
    const base_array = sub + rd16o(f, sub + 10);
    if (mark_array + 2 > f.len or base_array + 2 > f.len) return null;
    const mark_rec = mark_array + 2 + @as(usize, @intCast(mark_cov)) * 4;
    if (mark_rec + 4 > f.len) return null;
    const mark_class = rd16o(f, mark_rec);
    if (mark_class >= class_count) return null;
    const mark_anchor_off = rd16o(f, mark_rec + 2);
    if (mark_anchor_off == 0) return null;
    var base_index: ?usize = null;
    var i = start;
    while (i > 0) {
        i -= 1;
        const g = ctx.buf.at(i);
        const class = gdefClass(f, g.glyph_id);
        if (kind == 6) {
            if (class == 3 or g.attach >= 0) {
                base_index = i;
                break;
            }
            if (class == 1 or class == 2) break;
        } else {
            if (class == 3) {
                if (otIgnore(ctx, lookup, g)) continue;
                continue;
            }
            base_index = i;
            break;
        }
    }
    const bi = base_index orelse return null;
    const base_cov = coverageIndex(f, sub + rd16o(f, sub + 4), ctx.buf.at(bi).glyph_id);
    if (base_cov < 0) return null;
    var base_anchor: usize = 0;
    if (kind == 5) {
        const lig_rec_pos = base_array + 2 + @as(usize, @intCast(base_cov)) * 2;
        if (lig_rec_pos + 2 > f.len) return null;
        const lig_attach_off = rd16o(f, lig_rec_pos);
        if (lig_attach_off == 0) return null;
        const lig_attach = base_array + lig_attach_off;
        if (lig_attach + 2 > f.len) return null;
        const comp_count = rd16o(f, lig_attach);
        if (comp_count == 0) return null;
        var comp: usize = comp_count - 1;
        const want_comp = ctx.buf.at(bi).lig_comp;
        if (want_comp > 0 and want_comp <= comp_count) comp = want_comp - 1;
        const rec = lig_attach + 2 + (comp * class_count + mark_class) * 2;
        if (rec + 2 > f.len) return null;
        const off = rd16o(f, rec);
        if (off == 0) return null;
        base_anchor = lig_attach + off;
    } else {
        const rec = base_array + 2 + (@as(usize, @intCast(base_cov)) * class_count + mark_class) * 2;
        if (rec + 2 > f.len) return null;
        const off = rd16o(f, rec);
        if (off == 0) return null;
        base_anchor = base_array + off;
    }
    if (!markAnchorAttach(ctx, start, bi, base_anchor, mark_array + mark_anchor_off)) return null;
    return start + 1;
}
fn pairRecordVals(f: *const Font, sub: usize, rec: usize, format: u32, out: *[4]f32) void {
    out[0] = valueFieldUnits(f, sub, rec, format, 1, 0);
    out[1] = valueFieldUnits(f, sub, rec, format, 2, 0);
    out[2] = valueFieldUnits(f, sub, rec, format, 4, 0);
    out[3] = valueFieldUnits(f, sub, rec, format, 8, 0);
}
fn applyPairVals(ctx: *OtCtx, start: usize, next: usize, vf1: u32, vf2: u32, vals: *const [8]f32) void {
    if (vf1 != 0) {
        const g = &ctx.buf.items.?[start];
        g.x_offset += vals[0];
        g.y_offset += vals[1];
        g.x_advance += vals[2];
        g.y_advance += vals[3];
        ctx.applied += 1;
    }
    if (vf2 != 0) {
        const g = &ctx.buf.items.?[next];
        g.x_offset += vals[4];
        g.y_offset += vals[5];
        g.x_advance += vals[6];
        g.y_advance += vals[7];
        ctx.applied += 1;
    }
}
fn gposPairVals(f: *const Font, sub: usize, gid: u32, right: u32, vf1: u32, vf2: u32) ?[8]f32 {
    const format = rd16o(f, sub);
    const cov = coverageIndex(f, sub + rd16o(f, sub + 2), gid);
    if (cov < 0) return null;
    if (format == 1) {
        const n_sets = rd16o(f, sub + 8);
        if (cov >= @as(i32, @intCast(n_sets))) return null;
        const set_off = rd16o(f, sub + 10 + @as(usize, @intCast(cov)) * 2);
        if (set_off == 0) return null;
        const set = sub + set_off;
        if (set + 2 > f.len) return null;
        const n_pairs = rd16o(f, set);
        const rec_size = 2 + valueRecordSize(vf1) + valueRecordSize(vf2);
        var lo: u32 = 0;
        var hi: u32 = n_pairs;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const rec = set + 2 + @as(usize, mid) * rec_size;
            if (rec + rec_size > f.len) break;
            const second = rd16o(f, rec);
            if (right < second) {
                hi = mid;
            } else if (right > second) {
                lo = mid + 1;
            } else {
                var vals: [8]f32 = @splat(0);
                pairRecordVals(f, sub, rec + 2, vf1, vals[0..4]);
                pairRecordVals(f, sub, rec + 2 + valueRecordSize(vf1), vf2, vals[4..8]);
                return vals;
            }
        }
        return null;
    }
    if (format == 2) {
        if (sub + 16 > f.len) return null;
        const c1 = classValue(f, sub + rd16o(f, sub + 8), gid);
        const c2 = classValue(f, sub + rd16o(f, sub + 10), right);
        const n_class1 = rd16o(f, sub + 12);
        const n_class2 = rd16o(f, sub + 14);
        if (c1 >= n_class1 or c2 >= n_class2) return null;
        const rec_size = valueRecordSize(vf1) + valueRecordSize(vf2);
        if (rec_size == 0) return null;
        const rec = sub + 16 + (@as(usize, c1) * n_class2 + c2) * rec_size;
        if (rec + rec_size > f.len) return null;
        var vals2: [8]f32 = @splat(0);
        pairRecordVals(f, sub, rec, vf1, vals2[0..4]);
        pairRecordVals(f, sub, rec + valueRecordSize(vf1), vf2, vals2[4..8]);
        var any = false;
        for (vals2) |v| {
            if (v != 0) any = true;
        }
        if (!any) return null;
        return vals2;
    }
    return null;
}
fn pairCacheSlot(f: *const Font, key: u64) ?*PairCacheEntry {
    const mf = @constCast(f);
    if (mf.pair_cache == null) {
        const raw = c.calloc(512, @sizeOf(PairCacheEntry)) orelse return null;
        mf.pair_cache = @ptrCast(@alignCast(raw));
    }
    const slot: usize = @intCast((key *% 0x9E3779B97F4A7C15) >> 55);
    return &mf.pair_cache.?[slot];
}
fn gposApplySub(ctx: *OtCtx, lookup: usize, lookup_type: u32, sub: usize, start: usize) ?usize {
    const f = ctx.f;
    const gid = ctx.buf.at(start).glyph_id;
    switch (lookup_type) {
        1 => {
            if (sub + 6 > f.len) return null;
            const format = rd16o(f, sub);
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), gid);
            if (cov < 0) return null;
            const vf = rd16o(f, sub + 4);
            var rec: usize = 0;
            if (format == 1) {
                rec = sub + 6;
            } else if (format == 2) {
                const n = rd16o(f, sub + 6);
                if (cov >= @as(i32, @intCast(n))) return null;
                rec = sub + 8 + @as(usize, @intCast(cov)) * valueRecordSize(vf);
            } else return null;
            applyValueRecord(ctx, start, sub, rec, vf);
            return start + 1;
        },
        2 => {
            if (sub + 10 > f.len) return null;
            const next = otNext(ctx, lookup, start + 1) orelse return null;
            const right = ctx.buf.at(next).glyph_id;
            const vf1 = rd16o(f, sub + 4);
            const vf2 = rd16o(f, sub + 6);
            const cacheable = sub > 0 and sub % 2 == 0 and sub <= 0xFFFFFFFF and gid < 65536 and right < 65536 and (vf1 & 0xF0) == 0 and (vf2 & 0xF0) == 0;
            const key: u64 = (@as(u64, @intCast(sub)) << 32) | (@as(u64, gid) << 16) | right;
            const slot: ?*PairCacheEntry = if (cacheable) pairCacheSlot(f, key) else null;
            if (slot) |entry| {
                if (entry.key == key) return null;
                if (entry.key == key | (@as(u64, 1) << 32)) {
                    var cached: [8]f32 = undefined;
                    for (0..8) |vi| cached[vi] = @floatFromInt(entry.vals[vi]);
                    applyPairVals(ctx, start, next, vf1, vf2, &cached);
                    return next;
                }
            }
            const vals = gposPairVals(f, sub, gid, right, vf1, vf2);
            if (slot) |entry| {
                entry.key = if (vals != null) key | (@as(u64, 1) << 32) else key;
                if (vals) |v| {
                    for (0..8) |vi| entry.vals[vi] = @intFromFloat(v[vi]);
                } else {
                    entry.vals = @splat(0);
                }
            }
            if (vals) |v| {
                applyPairVals(ctx, start, next, vf1, vf2, &v);
                return next;
            }
            return null;
        },
        3 => {
            if (sub + 6 > f.len or rd16o(f, sub) != 1) return null;
            const cov = coverageIndex(f, sub + rd16o(f, sub + 2), gid);
            if (cov < 0) return null;
            const n = rd16o(f, sub + 4);
            if (cov >= @as(i32, @intCast(n))) return null;
            const next = otNext(ctx, lookup, start + 1) orelse return null;
            const next_cov = coverageIndex(f, sub + rd16o(f, sub + 2), ctx.buf.at(next).glyph_id);
            if (next_cov < 0 or next_cov >= @as(i32, @intCast(n))) return null;
            const rec_cur = sub + 6 + @as(usize, @intCast(cov)) * 4;
            const rec_next = sub + 6 + @as(usize, @intCast(next_cov)) * 4;
            if (rec_cur + 4 > f.len or rec_next + 4 > f.len) return null;
            const exit_off = rd16o(f, rec_cur + 2);
            const entry_off = rd16o(f, rec_next);
            if (exit_off == 0 or entry_off == 0) return null;
            var ex: f32 = 0;
            var ey: f32 = 0;
            var nx: f32 = 0;
            var ny: f32 = 0;
            if (!anchorPoint(f, sub + exit_off, 0, &ex, &ey)) return null;
            if (!anchorPoint(f, sub + entry_off, 0, &nx, &ny)) return null;
            const cur = ctx.buf.at(start);
            const nxt = &ctx.buf.items.?[next];
            nxt.y_offset = cur.y_offset + (ey - ny);
            if ((rd16o(f, lookup + 2) & 1) != 0) {
                nxt.x_offset += (ex - nx) - cur.x_advance;
            }
            ctx.applied += 1;
            return next;
        },
        4, 5, 6 => return gposMarkApply(ctx, lookup, sub, start, lookup_type),
        7 => return contextualApply(ctx, lookup, sub, start, false),
        8 => return contextualApply(ctx, lookup, sub, start, true),
        9 => {
            if (sub + 8 > f.len or rd16o(f, sub) != 1) return null;
            const ext_type = rd16o(f, sub + 2);
            const ext_off = rd32(f, sub + 4);
            if (ext_off == 0 or ext_type == 9) return null;
            return gposApplySub(ctx, lookup, ext_type, sub + ext_off, start);
        },
        else => return null,
    }
}
fn applyLookupAtOff(ctx: *OtCtx, lookup: usize, lookup_type: u32, start: usize) ?usize {
    const n_sub = rd16o(ctx.f, lookup + 4);
    var si: u32 = 0;
    while (si < n_sub) : (si += 1) {
        const sub_off = rd16o(ctx.f, lookup + 6 + @as(usize, si) * 2);
        if (sub_off == 0) continue;
        const sub = lookup + sub_off;
        if (sub >= ctx.f.len) continue;
        const result = if (ctx.is_gpos) gposApplySub(ctx, lookup, lookup_type, sub, start) else gsubApplySub(ctx, lookup, lookup_type, sub, start);
        if (result) |next| return next;
    }
    return null;
}
fn applyLookupAt(ctx: *OtCtx, lookup_index: u32, start: usize) ?usize {
    if (start >= ctx.buf.len) return null;
    const lookup = otLookup(ctx.f, ctx.table, lookup_index) orelse return null;
    if (otIgnore(ctx, lookup, ctx.buf.at(start))) return null;
    return applyLookupAtOff(ctx, lookup, rd16o(ctx.f, lookup), start);
}
fn applyLookup(ctx: *OtCtx, lookup_index: u32) void {
    const lookup = otLookup(ctx.f, ctx.table, lookup_index) orelse return;
    const lookup_type = rd16o(ctx.f, lookup);
    const reverse = !ctx.is_gpos and lookup_type == 8;
    if (reverse) {
        var i = ctx.buf.len;
        while (i > 0) {
            i -= 1;
            if ((ctx.buf.at(i).mask & ctx.feature_bit) == 0) continue;
            if (otIgnore(ctx, lookup, ctx.buf.at(i))) continue;
            _ = applyLookupAtOff(ctx, lookup, lookup_type, i);
        }
        return;
    }
    var i: usize = 0;
    var guard: usize = 0;
    const guard_limit = (ctx.buf.len + 16) * 8 + 1024;
    while (i < ctx.buf.len) {
        guard += 1;
        if (guard > guard_limit) break;
        if ((ctx.buf.at(i).mask & ctx.feature_bit) == 0 or otIgnore(ctx, lookup, ctx.buf.at(i))) {
            i += 1;
            continue;
        }
        if (applyLookupAtOff(ctx, lookup, lookup_type, i)) |next| {
            i = if (next > i) next else i + 1;
        } else {
            i += 1;
        }
    }
}
fn otLangSysFeatures(f: *const Font, table: Table, script_tag: u32, lang_tag: u32, feature_tag: u32, out: *Vec(u32)) bool {
    if (!table.present or table.len < 10) return true;
    const script_list_off = rd16o(f, table.off + 4);
    const feature_list_off = rd16o(f, table.off + 6);
    if (feature_list_off == 0) return true;
    const feature_list = table.off + feature_list_off;
    if (feature_list + 2 > f.len) return true;
    const n_features = rd16o(f, feature_list);
    var feature_indices = Vec(u32){};
    defer feature_indices.deinit();
    var have_langsys = false;
    if (script_list_off != 0) {
        const script_list = table.off + script_list_off;
        if (script_list + 2 <= f.len) {
            const n_scripts = rd16o(f, script_list);
            const variant: u32 = if (script_tag == otTag("deva")) otTag("dev2") else if (script_tag == otTag("beng")) otTag("bng2") else if (script_tag == otTag("guru")) otTag("gur2") else if (script_tag == otTag("gujr")) otTag("gjr2") else if (script_tag == otTag("orya")) otTag("ory2") else if (script_tag == otTag("taml")) otTag("tml2") else if (script_tag == otTag("telu")) otTag("tel2") else if (script_tag == otTag("knda")) otTag("knd2") else if (script_tag == otTag("mlym")) otTag("mlm2") else if (script_tag == otTag("mymr")) otTag("mym2") else 0;
            const wanted = [_]u32{ variant, script_tag, otTag("DFLT"), otTag("latn") };
            var script_offs: [2]usize = .{ 0, 0 };
            var n_script_offs: usize = 0;
            for (wanted, 0..) |tag, wi| {
                if (tag == 0) continue;
                if (wi < 2 and n_script_offs > 0) continue;
                if (wi == 3 and n_script_offs > 0) continue;
                var si: u32 = 0;
                while (si < n_scripts) : (si += 1) {
                    const rec = script_list + 2 + @as(usize, si) * 6;
                    if (rec + 6 > f.len) break;
                    if (rd32(f, rec) == tag) {
                        const off = rd16o(f, rec + 4);
                        if (off != 0 and n_script_offs < script_offs.len) {
                            const found_off = script_list + off;
                            var dup = false;
                            for (script_offs[0..n_script_offs]) |prev_off| {
                                if (prev_off == found_off) dup = true;
                            }
                            if (!dup) {
                                script_offs[n_script_offs] = found_off;
                                n_script_offs += 1;
                            }
                        }
                        break;
                    }
                }
            }
            for (script_offs[0..n_script_offs], 0..) |script_off, script_i| {
            if (script_off != 0 and script_off + 4 <= f.len) {
                var langsys_off: usize = 0;
                if (lang_tag != 0 and script_i == 0) {
                    const n_lang = rd16o(f, script_off + 2);
                    var li: u32 = 0;
                    while (li < n_lang) : (li += 1) {
                        const rec = script_off + 4 + @as(usize, li) * 6;
                        if (rec + 6 > f.len) break;
                        if (rd32(f, rec) == lang_tag) {
                            const off = rd16o(f, rec + 4);
                            if (off != 0) langsys_off = script_off + off;
                            break;
                        }
                    }
                }
                if (langsys_off == 0) {
                    const off = rd16o(f, script_off);
                    if (off != 0) langsys_off = script_off + off;
                }
                if (langsys_off != 0 and langsys_off + 6 <= f.len) {
                    have_langsys = true;
                    const required = rd16o(f, langsys_off + 2);
                    if (required != 0xFFFF) {
                        if (!feature_indices.push(required)) return false;
                    }
                    const count = rd16o(f, langsys_off + 4);
                    var i: u32 = 0;
                    while (i < count) : (i += 1) {
                        const pos = langsys_off + 6 + @as(usize, i) * 2;
                        if (pos + 2 > f.len) break;
                        if (!feature_indices.push(rd16o(f, pos))) return false;
                    }
                }
            }
            }
        }
    }
    if (!have_langsys) {
        var i: u32 = 0;
        while (i < n_features) : (i += 1) {
            if (!feature_indices.push(i)) return false;
        }
    }
    for (0..feature_indices.len) |fii| {
        const fi = feature_indices.at(fii);
        if (fi >= n_features) continue;
        const rec = feature_list + 2 + @as(usize, fi) * 6;
        if (rec + 6 > f.len) continue;
        if (rd32(f, rec) != feature_tag) continue;
        const off = rd16o(f, rec + 4);
        if (off == 0) continue;
        const feature = feature_list + off;
        if (feature + 4 > f.len) continue;
        const n_lookups = rd16o(f, feature + 2);
        var i: u32 = 0;
        while (i < n_lookups) : (i += 1) {
            const pos = feature + 4 + @as(usize, i) * 2;
            if (pos + 2 > f.len) break;
            if (!out.push(rd16o(f, pos))) return false;
        }
    }
    return true;
}
fn otFeatureLookups(f: *const Font, is_gpos: bool, script_tag: u32, lang_tag: u32, feature_tag: u32, scratch: *Vec(u32)) []const u32 {
    const mf = @constCast(f);
    if (mf.ot_cache) |cache| {
        for (0..mf.ot_cache_len) |i| {
            const entry = cache[i];
            if (((entry.count & 0x80000000) != 0) == is_gpos and entry.script == script_tag and entry.lang == lang_tag and entry.feature == feature_tag) {
                if (entry.lookups) |lookups| return lookups[0..(entry.count & 0x7FFFFFFF)];
                return &.{};
            }
        }
    }
    var found = Vec(u32){};
    if (!otLangSysFeatures(f, if (is_gpos) f.gpos else f.gsub, script_tag, lang_tag, feature_tag, &found)) {
        found.deinit();
        scratch.deinit();
        scratch.* = .{};
        return &.{};
    }
    if (mf.ot_cache_len < 256) {
        if (mf.ot_cache_len == mf.ot_cache_cap) {
            const ncap = if (mf.ot_cache_cap == 0) 16 else mf.ot_cache_cap * 2;
            const raw = c.realloc(@ptrCast(mf.ot_cache), ncap * @sizeOf(OtFeatureEntry));
            if (raw != null) {
                mf.ot_cache = @ptrCast(@alignCast(raw));
                mf.ot_cache_cap = ncap;
            }
        }
        if (mf.ot_cache_len < mf.ot_cache_cap) {
            var stored: ?[*]u32 = null;
            var stored_ok = true;
            if (found.len > 0) {
                const raw = c.malloc(found.len * @sizeOf(u32));
                if (raw) |ptr| {
                    stored = @ptrCast(@alignCast(ptr));
                    _ = c.memcpy(ptr, @ptrCast(found.items.?), found.len * @sizeOf(u32));
                } else {
                    stored_ok = false;
                }
            }
            if (stored_ok) {
                mf.ot_cache.?[mf.ot_cache_len] = .{ .script = script_tag, .lang = lang_tag, .feature = feature_tag, .lookups = stored, .count = @as(u32, @intCast(found.len)) | (if (is_gpos) @as(u32, 0x80000000) else 0) };
                mf.ot_cache_len += 1;
                found.deinit();
                if (stored) |lookups| return lookups[0..(mf.ot_cache.?[mf.ot_cache_len - 1].count & 0x7FFFFFFF)];
                return &.{};
            }
        }
    }
    scratch.deinit();
    scratch.* = found;
    if (scratch.items) |items| return items[0..scratch.len];
    return &.{};
}
export fn if_font_has_feature(font: ?*const Font, is_gpos: bool, script_tag: u32, feature_tag: u32) callconv(.c) bool {
    const f = font orelse return false;
    var scratch = Vec(u32){};
    defer scratch.deinit();
    return otFeatureLookups(f, is_gpos, script_tag, 0, feature_tag, &scratch).len > 0;
}
export fn if_font_has_morx(font: ?*const Font) callconv(.c) bool {
    const f = font orelse return false;
    return f.morx.present and f.morx.len >= 8;
}
export fn if_font_ot_apply(font: ?*const Font, is_gpos: bool, script_tag: u32, lang_tag: u32, features: ?[*]const u32, feature_count: usize, glyphs: ?[*]OtGlyph, count: usize, cap: usize, out_count: ?*usize, out_applied: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const gs = glyphs orelse return abi.ERR_INVALID;
    if (feature_count > 30) return abi.ERR_INVALID;
    if (feature_count > 0 and features == null) return abi.ERR_INVALID;
    var buf_stack: [192]OtGlyph = undefined;
    var buf = Vec(OtGlyph).fromStack(&buf_stack);
    defer buf.deinit();
    if (!buf.reserve(count + 16)) return abi.ERR_OOM;
    for (0..count) |i| {
        if (!buf.push(gs[i])) return abi.ERR_OOM;
    }
    if (is_gpos) {
        for (0..buf.len) |i| {
            const adv = advanceUnits(f, buf.at(i).glyph_id);
            buf.items.?[i].x_advance = @floatFromInt(adv.adv);
            buf.items.?[i].y_advance = 0;
            buf.items.?[i].x_offset = 0;
            buf.items.?[i].y_offset = 0;
            buf.items.?[i].attach = -1;
            buf.items.?[i].attach_dx = 0;
        }
    }
    var ctx = OtCtx{ .f = f, .table = if (is_gpos) f.gpos else f.gsub, .is_gpos = is_gpos, .buf = &buf, .feature_bit = 0 };
    var scratch = Vec(u32){};
    defer scratch.deinit();
    const LookupUse = struct { lookup: u32, mask: u32, stage: u8 };
    var uses_stack: [128]LookupUse = undefined;
    var uses = Vec(LookupUse).fromStack(&uses_stack);
    defer uses.deinit();
    var fi: usize = 0;
    while (fi < feature_count) : (fi += 1) {
        const bit = @as(u32, 1) << @intCast(fi);
        const tag = features.?[fi];
        const basic = [_]u32{ otTag("nukt"), otTag("akhn"), otTag("rphf"), otTag("rkrf"), otTag("pref"), otTag("blwf"), otTag("abvf"), otTag("half"), otTag("pstf"), otTag("vatu"), otTag("cjct"), otTag("isol"), otTag("fina"), otTag("medi"), otTag("ljmo"), otTag("vjmo"), otTag("tjmo") };
        const joining_tags = [_]u32{ otTag("arab"), otTag("syrc"), otTag("mand"), otTag("nko "), otTag("adlm"), otTag("rohg"), otTag("sogd"), otTag("sogo"), otTag("yezi"), otTag("elym"), otTag("mani"), otTag("phlp"), otTag("ougr"), otTag("chrs"), otTag("mong"), otTag("phag") };
        var joining_script = false;
        for (joining_tags) |jt| {
            if (script_tag == jt) joining_script = true;
        }
        var stage: u8 = if (joining_script) 2 else 1;
        if (tag == otTag("locl") or tag == otTag("ccmp")) stage = 0;
        for (basic) |bt| {
            if (tag == bt) stage = if (joining_script) 1 else 0;
        }
        const lookups = otFeatureLookups(f, is_gpos, script_tag, lang_tag, tag, &scratch);
        for (lookups) |lookup_index| {
            if (!uses.push(.{ .lookup = lookup_index, .mask = bit, .stage = stage })) return abi.ERR_OOM;
        }
    }
    if (uses.len > 1) {
        var uses_tmp = Vec(LookupUse){};
        defer uses_tmp.deinit();
        if (!uses_tmp.reserve(uses.len)) return abi.ERR_OOM;
        uses_tmp.len = uses.len;
        const sortUses = struct {
            fn run(items: [*]LookupUse, tmp: [*]LookupUse, n: usize, by_stage: bool) void {
                var src = items;
                var dst = tmp;
                var width: usize = 1;
                while (width < n) : (width *= 2) {
                    var start: usize = 0;
                    while (start < n) : (start += 2 * width) {
                        const mid = @min(start + width, n);
                        const end = @min(start + 2 * width, n);
                        var li = start;
                        var ri = mid;
                        var wi = start;
                        while (li < mid and ri < end) {
                            const a = src[li];
                            const b = src[ri];
                            const take_left = if (by_stage)
                                a.stage < b.stage or (a.stage == b.stage and a.lookup <= b.lookup)
                            else
                                a.lookup <= b.lookup;
                            if (take_left) {
                                dst[wi] = a;
                                li += 1;
                            } else {
                                dst[wi] = b;
                                ri += 1;
                            }
                            wi += 1;
                        }
                        while (li < mid) : (li += 1) {
                            dst[wi] = src[li];
                            wi += 1;
                        }
                        while (ri < end) : (ri += 1) {
                            dst[wi] = src[ri];
                            wi += 1;
                        }
                    }
                    const swap = src;
                    src = dst;
                    dst = swap;
                }
                if (src != items) {
                    for (0..n) |i| items[i] = src[i];
                }
            }
        }.run;
        sortUses(uses.items.?, uses_tmp.items.?, uses.len, false);
        var merged_len: usize = 0;
        for (0..uses.len) |ui| {
            const cur = uses.at(ui);
            if (merged_len > 0 and uses.items.?[merged_len - 1].lookup == cur.lookup) {
                uses.items.?[merged_len - 1].mask |= cur.mask;
                if (cur.stage < uses.items.?[merged_len - 1].stage) uses.items.?[merged_len - 1].stage = cur.stage;
            } else {
                uses.items.?[merged_len] = cur;
                merged_len += 1;
            }
        }
        uses.len = merged_len;
        sortUses(uses.items.?, uses_tmp.items.?, uses.len, true);
    }
    for (0..uses.len) |ui| {
        ctx.feature_bit = uses.at(ui).mask;
        applyLookup(&ctx, uses.at(ui).lookup);
    }
    if (is_gpos) {
        for (0..buf.len) |i| {
            const g = buf.at(i);
            if (g.attach >= 0 and g.attach < @as(i32, @intCast(buf.len))) {
                const ai: usize = @intCast(g.attach);
                buf.items.?[i].x_offset = otPen(&ctx, ai) + buf.at(ai).x_offset + g.attach_dx - otPen(&ctx, i);
            }
        }
    }
    if (out_count) |o| o.* = buf.len;
    if (out_applied) |o| o.* = ctx.applied;
    if (buf.len > cap) return abi.ERR_INVALID;
    for (0..buf.len) |i| gs[i] = buf.at(i);
    return abi.OK;
}
const ChainEntry = struct { font: *Font, owned: bool };
const ChainLookupEntry = struct { cp: u32 = 0, index: u32 = 0, gid: u32 = 0, valid: bool = false };
var chain_lookup_generation: u64 = 1;
var font_mutation_generation: u64 = 1;
const Chain = struct {
    entries: Vec(ChainEntry) = .{},
    lookup_cache: ?[*]ChainLookupEntry = null,
    lookup_generation: u64 = 0,
    lookup_victim: bool = false,
    mutation_generation: u64 = 1,
};
export fn if_font_chain_generation(chain: ?*const Chain) callconv(.c) u64 {
    const ch = chain orelse return 0;
    var h: u64 = 0x243F6A8885A308D3;
    const vals = [4]u64{ ch.mutation_generation, font_mutation_generation, chain_lookup_generation, @intCast(ch.entries.len) };
    for (vals) |v| {
        h ^= v +% 0x9E3779B97F4A7C15;
        h = (h ^ (h >> 30)) *% 0xBF58476D1CE4E5B9;
        h = (h ^ (h >> 27)) *% 0x94D049BB133111EB;
        h ^= h >> 31;
    }
    return h | 1;
}
fn chainLookupClear(ch: *Chain) void {
    if (ch.lookup_cache) |cache| _ = c.memset(@ptrCast(cache), 0, 1024 * @sizeOf(ChainLookupEntry));
    ch.lookup_generation = chain_lookup_generation;
}
export fn if_font_chain_new() callconv(.c) ?*Chain {
    return abi.create(Chain);
}
export fn if_font_chain_destroy(chain: ?*Chain) callconv(.c) void {
    const ch = chain orelse return;
    var i: usize = 0;
    while (i < ch.entries.len) : (i += 1) {
        if (ch.entries.at(i).owned) destroyFont(ch.entries.at(i).font);
    }
    ch.entries.deinit();
    c.free(@ptrCast(ch.lookup_cache));
    c.free(@ptrCast(ch));
    font_mutation_generation += 1;
    resolve_cache = @splat(.{});
    if_text_measure_cache_clear();
}
export fn if_font_chain_add(chain: ?*Chain, font: ?*Font, take_ownership: bool) callconv(.c) c_int {
    const ch = chain orelse return abi.ERR_INVALID;
    const f = font orelse return abi.ERR_INVALID;
    if (!ch.entries.push(.{ .font = f, .owned = take_ownership })) return abi.ERR_OOM;
    ch.mutation_generation += 1;
    resolve_cache = @splat(.{});
    chainLookupClear(ch);
    if_text_measure_cache_clear();
    return abi.OK;
}
export fn if_font_chain_remove(chain: ?*Chain, index: usize) callconv(.c) c_int {
    const ch = chain orelse return abi.ERR_INVALID;
    if (index >= ch.entries.len) return abi.ERR_NOT_FOUND;
    const entry = ch.entries.at(index);
    var i = index;
    while (i + 1 < ch.entries.len) : (i += 1) {
        ch.entries.items.?[i] = ch.entries.items.?[i + 1];
    }
    ch.entries.len -= 1;
    ch.mutation_generation += 1;
    resolve_cache = @splat(.{});
    chainLookupClear(ch);
    if_text_measure_cache_clear();
    if (entry.owned) destroyFont(entry.font);
    return abi.OK;
}
export fn if_font_chain_move(chain: ?*Chain, from: usize, to: usize) callconv(.c) c_int {
    const ch = chain orelse return abi.ERR_INVALID;
    if (from >= ch.entries.len or to >= ch.entries.len) return abi.ERR_NOT_FOUND;
    if (from == to) return abi.OK;
    const entry = ch.entries.at(from);
    if (from < to) {
        var i = from;
        while (i < to) : (i += 1) ch.entries.items.?[i] = ch.entries.items.?[i + 1];
    } else {
        var i = from;
        while (i > to) : (i -= 1) ch.entries.items.?[i] = ch.entries.items.?[i - 1];
    }
    ch.entries.items.?[to] = entry;
    ch.mutation_generation += 1;
    resolve_cache = @splat(.{});
    chainLookupClear(ch);
    if_text_measure_cache_clear();
    return abi.OK;
}
export fn if_font_chain_count(chain: ?*const Chain) callconv(.c) usize {
    const ch = chain orelse return 0;
    return ch.entries.len;
}
export fn if_font_chain_font(chain: ?*const Chain, index: usize) callconv(.c) ?*const Font {
    const ch = chain orelse return null;
    if (index >= ch.entries.len) return null;
    return ch.entries.at(index).font;
}
fn faceAllowsCodepoint(f: *const Font, codepoint: u32) bool {
    if (f.face_unicode_count == 0 or codepoint == 0) return true;
    for (0..@min(f.face_unicode_count, 8)) |i| {
        if (codepoint >= f.face_unicode[i][0] and codepoint <= f.face_unicode[i][1]) return true;
    }
    return false;
}
export fn if_font_chain_lookup(chain: ?*const Chain, codepoint: u32, out_font_index: ?*usize, out_glyph: ?*u32) callconv(.c) c_int {
    const ch = chain orelse return abi.ERR_INVALID;
    if (ch.entries.len == 0) return abi.ERR_NOT_FOUND;
    const mch = @constCast(ch);
    if (mch.lookup_generation != chain_lookup_generation) chainLookupClear(mch);
    if (mch.lookup_cache == null) {
        if (c.calloc(1024, @sizeOf(ChainLookupEntry))) |raw| mch.lookup_cache = @ptrCast(@alignCast(raw));
    }
    const slot: usize = @as(usize, @intCast((@as(u64, codepoint) *% 0x9E3779B97F4A7C15) >> 55)) * 2;
    if (mch.lookup_cache) |cache| {
        for (0..2) |way| {
            const e = &cache[slot + way];
            if (e.valid and e.cp == codepoint and e.index < ch.entries.len) {
                if (out_font_index) |o| o.* = e.index;
                if (out_glyph) |o| o.* = e.gid;
                return if (e.gid != 0) abi.OK else abi.ERR_NOT_FOUND;
            }
        }
    }
    const victim: usize = blk: {
        if (mch.lookup_cache) |cache| {
            if (!cache[slot].valid) break :blk slot;
            if (!cache[slot + 1].valid) break :blk slot + 1;
        }
        mch.lookup_victim = !mch.lookup_victim;
        break :blk slot + @as(usize, if (mch.lookup_victim) 1 else 0);
    };
    var i: usize = 0;
    while (i < ch.entries.len) : (i += 1) {
        if (!faceAllowsCodepoint(ch.entries.at(i).font, codepoint)) continue;
        const gid = cmapLookup(ch.entries.at(i).font, codepoint);
        if (gid != 0) {
            if (mch.lookup_cache) |cache| cache[victim] = .{ .cp = codepoint, .index = @intCast(i), .gid = gid, .valid = true };
            if (out_font_index) |o| o.* = i;
            if (out_glyph) |o| o.* = gid;
            return abi.OK;
        }
    }
    if (mch.lookup_cache) |cache| cache[victim] = .{ .cp = codepoint, .index = 0, .gid = 0, .valid = true };
    if (out_font_index) |o| o.* = 0;
    if (out_glyph) |o| o.* = 0;
    return abi.ERR_NOT_FOUND;
}
fn decodeUtf8(s: [*]const u8, len: usize, pos: usize, out_cp: *u32) usize {
    if (pos >= len) {
        out_cp.* = 0;
        return 0;
    }
    const b0 = s[pos];
    if (b0 < 0x80) {
        out_cp.* = b0;
        return 1;
    }
    var need: usize = 0;
    var cp: u32 = 0;
    var min_cp: u32 = 0;
    if ((b0 & 0xE0) == 0xC0) {
        need = 2;
        cp = b0 & 0x1F;
        min_cp = 0x80;
    } else if ((b0 & 0xF0) == 0xE0) {
        need = 3;
        cp = b0 & 0x0F;
        min_cp = 0x800;
    } else if ((b0 & 0xF8) == 0xF0) {
        need = 4;
        cp = b0 & 0x07;
        min_cp = 0x10000;
    } else {
        out_cp.* = 0xFFFD;
        return 1;
    }
    if (pos + need > len) {
        out_cp.* = 0xFFFD;
        return 1;
    }
    var i: usize = 1;
    while (i < need) : (i += 1) {
        const b = s[pos + i];
        if ((b & 0xC0) != 0x80) {
            out_cp.* = 0xFFFD;
            return 1;
        }
        cp = (cp << 6) | (b & 0x3F);
    }
    if (cp < min_cp or cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) {
        out_cp.* = 0xFFFD;
        return 1;
    }
    out_cp.* = cp;
    return need;
}
export fn if_font_chain_measure_utf8(chain: ?*const Chain, text: ?[*]const u8, len: usize, size: f32, out_width: ?*f32) callconv(.c) c_int {
    const ch = chain orelse return abi.ERR_INVALID;
    const o = out_width orelse return abi.ERR_INVALID;
    o.* = 0;
    if (!(size > 0) or size > 10000) return abi.ERR_INVALID;
    const t = text orelse return if (len == 0) abi.OK else abi.ERR_INVALID;
    var pos: usize = 0;
    var total: f32 = 0;
    while (pos < len) {
        var cp: u32 = 0;
        const adv = decodeUtf8(t, len, pos, &cp);
        if (adv == 0) break;
        pos += adv;
        if (cp == 0x200D or cp == 0x200C or (cp >= 0xFE00 and cp <= 0xFE0F)) continue;
        var fi: usize = 0;
        var gid: u32 = 0;
        _ = if_font_chain_lookup(ch, cp, &fi, &gid);
        if (ch.entries.len == 0) continue;
        const font = ch.entries.at(fi).font;
        const a = advanceUnits(font, gid);
        total += @as(f32, @floatFromInt(a.adv)) * size / @as(f32, @floatFromInt(font.units_per_em));
    }
    o.* = total;
    return abi.OK;
}
export fn if_font_chain_rasterize_codepoint(chain: ?*const Chain, codepoint: u32, size: f32, flags: c_int, out: ?*GlyphBitmap) callconv(.c) c_int {
    const ch = chain orelse return abi.ERR_INVALID;
    var fi: usize = 0;
    var gid: u32 = 0;
    _ = if_font_chain_lookup(ch, codepoint, &fi, &gid);
    if (ch.entries.len == 0) return abi.ERR_NOT_FOUND;
    return if_font_rasterize_glyph(ch.entries.at(fi).font, gid, size, flags, out);
}
const ColorLayer = extern struct { glyph_id: u32, color_index: u16, color: u32 };
const ColorBitmap = extern struct {
    width: c_int,
    height: c_int,
    left: c_int,
    top: c_int,
    stride: c_int,
    advance_x: f32,
    advance_y: f32,
    pixels: ?[*]u8,
};
export fn if_font_has_color(font: ?*const Font) callconv(.c) bool {
    const f = font orelse return false;
    return (f.colr.present and f.cpal.present) or f.cbdt.present or f.sbix.present or f.svg.present;
}
export fn if_font_color_format(font: ?*const Font) callconv(.c) u32 {
    const f = font orelse return 0;
    var format: u32 = 0;
    if (f.cbdt.present) format |= 1;
    if (f.sbix.present) format |= 2;
    if (f.colr.present and f.cpal.present) format |= 4;
    if (f.svg.present) format |= 8;
    return format;
}
export fn if_font_palette_count(font: ?*const Font) callconv(.c) usize {
    const f = font orelse return 0;
    if (!f.cpal.present or f.cpal.len < 12) return 0;
    return rd16(f, f.cpal.off + 4);
}
export fn if_font_palette_color(font: ?*const Font, palette: usize, color_index: usize, out_rgba: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out_rgba orelse return abi.ERR_INVALID;
    if (!f.cpal.present or f.cpal.len < 12) return abi.ERR_NOT_FOUND;
    const num_entries = rd16(f, f.cpal.off + 2);
    const num_palettes = rd16(f, f.cpal.off + 4);
    if (palette >= num_palettes or color_index >= num_entries) return abi.ERR_INVALID;
    const first_record = rd32(f, f.cpal.off + 8);
    const palette_offset = rd16(f, f.cpal.off + 12 + palette * 2);
    const record = f.cpal.off + first_record + (palette_offset + color_index) * 4;
    if (record + 4 > f.cpal.off + f.cpal.len) return abi.ERR_PARSE;
    const b = rd8(f, record);
    const g = rd8(f, record + 1);
    const r = rd8(f, record + 2);
    const a = rd8(f, record + 3);
    o.* = (r << 24) | (g << 16) | (b << 8) | a;
    return abi.OK;
}
export fn if_font_color_layers(font: ?*const Font, glyph_id: u32, palette: usize, out: ?[*]ColorLayer, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    if (!f.colr.present or f.colr.len < 14) return abi.ERR_NOT_FOUND;
    const version = rd16(f, f.colr.off);
    if (version == 1) {
        var ctx = ColrCtx{ .f = f, .palette = palette, .foreground = 0x000000FF, .coords = varCoordsPtr(f), .coord_count = f.var_coord_count };
        defer ctx.ops.deinit();
        const rc = colrV1Ops(f, glyph_id, palette, 0x000000FF, ctx.coords, ctx.coord_count, &ctx);
        if (rc != abi.OK) return rc;
        var count: usize = 0;
        for (0..ctx.ops.len) |i| {
            const op = ctx.ops.at(i);
            if (op.kind != OP_FILL and op.kind != OP_GRADIENT) continue;
            if (out) |o| {
                if (count >= cap) return abi.ERR_INVALID;
                var color = op.color;
                if (op.kind == OP_GRADIENT and i + 1 < ctx.ops.len and ctx.ops.at(i + 1).kind == OP_STOP) color = ctx.ops.at(i + 1).color;
                o[count] = .{ .glyph_id = op.glyph_id, .color_index = 0xFFFF, .color = color };
            }
            count += 1;
        }
        len_ptr.* = count;
        return abi.OK;
    }
    if (version != 0) return abi.ERR_UNSUPPORTED;
    const base_count = rd16(f, f.colr.off + 2);
    const base_offset = rd32(f, f.colr.off + 4);
    const layer_offset = rd32(f, f.colr.off + 8);
    const layer_count = rd16(f, f.colr.off + 12);
    var lo: usize = 0;
    var hi: usize = base_count;
    var found: ?usize = null;
    while (lo < hi) {
        const mid = (lo + hi) / 2;
        const rec = f.colr.off + base_offset + mid * 6;
        if (rec + 6 > f.colr.off + f.colr.len) return abi.ERR_PARSE;
        const gid = rd16(f, rec);
        if (gid == glyph_id) {
            found = rec;
            break;
        }
        if (gid < glyph_id) lo = mid + 1 else hi = mid;
    }
    const rec = found orelse return abi.ERR_NOT_FOUND;
    const first_layer = rd16(f, rec + 2);
    const num_layers = rd16(f, rec + 4);
    if (first_layer + num_layers > layer_count) return abi.ERR_PARSE;
    if (num_layers > cap and out != null) return abi.ERR_INVALID;
    for (0..num_layers) |i| {
        const lrec = f.colr.off + layer_offset + (first_layer + i) * 4;
        if (lrec + 4 > f.colr.off + f.colr.len) return abi.ERR_PARSE;
        const layer_glyph = rd16(f, lrec);
        const color_index = rd16(f, lrec + 2);
        var color: u32 = 0x000000FF;
        if (color_index != 0xFFFF) {
            _ = if_font_palette_color(f, palette, color_index, &color);
        }
        if (out) |o| o[i] = .{ .glyph_id = layer_glyph, .color_index = @intCast(color_index), .color = color };
    }
    len_ptr.* = num_layers;
    return abi.OK;
}
export fn if_font_svg_glyph(font: ?*const Font, glyph_id: u32, out_data: ?*?[*]const u8, out_len: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    od.* = null;
    ol.* = 0;
    if (!f.svg.present or f.svg.len < 10) return abi.ERR_NOT_FOUND;
    const index_offset = rd32(f, f.svg.off + 2);
    const index = f.svg.off + index_offset;
    if (index + 2 > f.svg.off + f.svg.len) return abi.ERR_PARSE;
    const count = rd16(f, index);
    for (0..count) |i| {
        const rec = index + 2 + i * 12;
        if (rec + 12 > f.svg.off + f.svg.len) return abi.ERR_PARSE;
        const start_gid = rd16(f, rec);
        const end_gid = rd16(f, rec + 2);
        if (glyph_id >= start_gid and glyph_id <= end_gid) {
            const doc_offset = rd32(f, rec + 4);
            const doc_len = rd32(f, rec + 8);
            const start = index + doc_offset;
            if (start > f.svg.off + f.svg.len or doc_len > f.svg.off + f.svg.len - start) return abi.ERR_PARSE;
            od.* = f.data + start;
            ol.* = doc_len;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
const ImageFrame = extern struct {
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
const DecodedImage = extern struct {
    format: c_int,
    width: c_int,
    height: c_int,
    frame_count: c_int,
    loop_count: c_int,
    frames: ?[*]ImageFrame,
};
extern fn if_image_decode(data: ?[*]const u8, len: usize, out: ?*DecodedImage) c_int;
extern fn if_image_free(img: ?*DecodedImage) void;
fn fillColorBitmapFromPng(data: [*]const u8, len: usize, left: c_int, top: c_int, advance_x: f32, advance_y: f32, out: *ColorBitmap) c_int {
    var image: DecodedImage = undefined;
    _ = c.memset(&image, 0, @sizeOf(DecodedImage));
    const rc = if_image_decode(data, len, &image);
    if (rc != abi.OK) return rc;
    defer if_image_free(&image);
    if (image.frame_count < 1 or image.frames == null) return abi.ERR_PARSE;
    const frame = image.frames.?[0];
    if (frame.width <= 0 or frame.height <= 0 or frame.pixels == null) return abi.ERR_PARSE;
    const w: usize = @intCast(frame.width);
    const h: usize = @intCast(frame.height);
    if (w > 8192 or h > 8192) return abi.ERR_INVALID;
    const pixels = abi.allocBytes(w * h * 4) orelse return abi.ERR_OOM;
    _ = c.memcpy(pixels, frame.pixels.?, w * h * 4);
    out.* = .{
        .width = frame.width,
        .height = frame.height,
        .left = left,
        .top = top,
        .stride = @intCast(w * 4),
        .advance_x = advance_x,
        .advance_y = advance_y,
        .pixels = pixels,
    };
    return abi.OK;
}
export fn if_font_color_bitmap_free(bitmap: ?*ColorBitmap) callconv(.c) void {
    const b = bitmap orelse return;
    if (!colorBitmapIsCacheBorrow(b.pixels)) c.free(@ptrCast(b.pixels));
    b.pixels = null;
    b.width = 0;
    b.height = 0;
    b.stride = 0;
}
const BitmapMetrics = struct { width: u32 = 0, height: u32 = 0, bearing_x: i32 = 0, bearing_y: i32 = 0, present: bool = false };
fn pngDimensions(f: *const Font, start: usize, len: usize, out_w: *u32, out_h: *u32) bool {
    if (len < 24 or start + 24 > f.len) return false;
    const sig = [_]u8{ 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A };
    for (sig, 0..) |b, i| if (rd8(f, start + i) != b) return false;
    if (rd32(f, start + 12) != 0x49484452) return false;
    out_w.* = rd32(f, start + 16);
    out_h.* = rd32(f, start + 20);
    return out_w.* > 0 and out_h.* > 0 and out_w.* <= 8192 and out_h.* <= 8192;
}
fn jpegDimensions(f: *const Font, start: usize, len: usize, out_w: *u32, out_h: *u32) bool {
    if (len < 4 or start + len > f.len) return false;
    if (rd8(f, start) != 0xFF or rd8(f, start + 1) != 0xD8) return false;
    var pos: usize = 2;
    while (pos + 4 <= len) {
        if (rd8(f, start + pos) != 0xFF) return false;
        var marker = rd8(f, start + pos + 1);
        while (marker == 0xFF and pos + 3 <= len) {
            pos += 1;
            marker = rd8(f, start + pos + 1);
        }
        if (marker == 0xD9 or marker == 0xDA) return false;
        if (marker >= 0xD0 and marker <= 0xD7) {
            pos += 2;
            continue;
        }
        if (pos + 4 > len) return false;
        const seg_len = (rd8(f, start + pos + 2) << 8) | rd8(f, start + pos + 3);
        if (seg_len < 2 or pos + 2 + seg_len > len) return false;
        if (marker >= 0xC0 and marker <= 0xCF and marker != 0xC4 and marker != 0xC8 and marker != 0xCC) {
            if (seg_len < 7) return false;
            out_h.* = (rd8(f, start + pos + 5) << 8) | rd8(f, start + pos + 6);
            out_w.* = (rd8(f, start + pos + 7) << 8) | rd8(f, start + pos + 8);
            return out_w.* > 0 and out_h.* > 0 and out_w.* <= 8192 and out_h.* <= 8192;
        }
        pos += 2 + seg_len;
    }
    return false;
}
fn tiffDimensions(f: *const Font, start: usize, len: usize, out_w: *u32, out_h: *u32) bool {
    if (len < 8 or start + len > f.len) return false;
    const little = rd8(f, start) == 'I' and rd8(f, start + 1) == 'I';
    const big = rd8(f, start) == 'M' and rd8(f, start + 1) == 'M';
    if (!little and !big) return false;
    const rd16e = struct {
        fn get(ff: *const Font, off: usize, le: bool) u32 {
            const a = rd8(ff, off);
            const b = rd8(ff, off + 1);
            return if (le) a | (b << 8) else (a << 8) | b;
        }
    }.get;
    const rd32e = struct {
        fn get(ff: *const Font, off: usize, le: bool) u32 {
            const a = rd8(ff, off);
            const b = rd8(ff, off + 1);
            const cc = rd8(ff, off + 2);
            const d = rd8(ff, off + 3);
            return if (le) a | (b << 8) | (cc << 16) | (d << 24) else (a << 24) | (b << 16) | (cc << 8) | d;
        }
    }.get;
    if (rd16e(f, start + 2, little) != 42) return false;
    const ifd = rd32e(f, start + 4, little);
    if (ifd + 2 > len) return false;
    const count = rd16e(f, start + ifd, little);
    if (count > 512 or ifd + 2 + count * 12 > len) return false;
    var w: u32 = 0;
    var h: u32 = 0;
    for (0..count) |i| {
        const rec = start + ifd + 2 + i * 12;
        const tag = rd16e(f, rec, little);
        if (tag != 256 and tag != 257) continue;
        const typ = rd16e(f, rec + 2, little);
        const n = rd32e(f, rec + 4, little);
        if (n != 1) continue;
        const val: u32 = if (typ == 3) rd16e(f, rec + 8, little) else if (typ == 4) rd32e(f, rec + 8, little) else 0;
        if (tag == 256) w = val else h = val;
    }
    out_w.* = w;
    out_h.* = h;
    return w > 0 and h > 0 and w <= 8192 and h <= 8192;
}
fn gifDimensions(f: *const Font, start: usize, len: usize, out_w: *u32, out_h: *u32) bool {
    if (len < 10 or start + 10 > f.len) return false;
    if (rd8(f, start) != 'G' or rd8(f, start + 1) != 'I' or rd8(f, start + 2) != 'F') return false;
    out_w.* = rd8(f, start + 6) | (rd8(f, start + 7) << 8);
    out_h.* = rd8(f, start + 8) | (rd8(f, start + 9) << 8);
    return out_w.* > 0 and out_h.* > 0 and out_w.* <= 8192 and out_h.* <= 8192;
}
fn bmpDimensions(f: *const Font, start: usize, len: usize, out_w: *u32, out_h: *u32) bool {
    if (len < 26 or start + 26 > f.len) return false;
    if (rd8(f, start) != 'B' or rd8(f, start + 1) != 'M') return false;
    const w = rd8(f, start + 18) | (rd8(f, start + 19) << 8) | (rd8(f, start + 20) << 16) | (rd8(f, start + 21) << 24);
    const h = rd8(f, start + 22) | (rd8(f, start + 23) << 8) | (rd8(f, start + 24) << 16) | (rd8(f, start + 25) << 24);
    out_w.* = w;
    out_h.* = if (h >= 0x80000000) ~h +% 1 else h;
    return out_w.* > 0 and out_h.* > 0 and out_w.* <= 8192 and out_h.* <= 8192;
}
fn imageDimensions(f: *const Font, start: usize, len: usize, out_w: *u32, out_h: *u32) bool {
    return pngDimensions(f, start, len, out_w, out_h) or jpegDimensions(f, start, len, out_w, out_h) or tiffDimensions(f, start, len, out_w, out_h) or gifDimensions(f, start, len, out_w, out_h) or bmpDimensions(f, start, len, out_w, out_h);
}
fn sbixPayloadDecodable(f: *const Font, start: usize, len: usize) bool {
    if (len < 4 or start + 4 > f.len) return false;
    if (rd8(f, start) == 0x89 and rd8(f, start + 1) == 'P' and rd8(f, start + 2) == 'N' and rd8(f, start + 3) == 'G') return true;
    if (rd8(f, start) == 0xFF and rd8(f, start + 1) == 0xD8) return true;
    if ((rd8(f, start) == 'I' and rd8(f, start + 1) == 'I' and rd8(f, start + 2) == 42 and rd8(f, start + 3) == 0) or (rd8(f, start) == 'M' and rd8(f, start + 1) == 'M' and rd8(f, start + 2) == 0 and rd8(f, start + 3) == 42)) return true;
    if (rd8(f, start) == 'G' and rd8(f, start + 1) == 'I' and rd8(f, start + 2) == 'F' and rd8(f, start + 3) == '8') return true;
    if (rd8(f, start) == 'B' and rd8(f, start + 1) == 'M') return true;
    if (isEmj1(f, start, len)) return emj1Decodable(f, start, len);
    if (len >= 12 and start + 12 <= f.len and rd8(f, start) == 'R' and rd8(f, start + 1) == 'I' and rd8(f, start + 2) == 'F' and rd8(f, start + 3) == 'F' and rd8(f, start + 8) == 'W' and rd8(f, start + 9) == 'E' and rd8(f, start + 10) == 'B' and rd8(f, start + 11) == 'P') return true;
    return false;
}
fn colorBitmapBox(f: *const Font, glyph_id: u32, size: f32, o: *GlyphMetrics) bool {
    const eff_size = size * sizeAdjustFactor(f);
    if (!(eff_size > 0)) return false;
    const ppem: u32 = @intFromFloat(@round(eff_size));
    var start: usize = 0;
    var length: usize = 0;
    var format: u32 = 0;
    var strike_ppem: u32 = 0;
    var bit_depth: u32 = 32;
    var index_metrics = BitmapMetrics{};
    var w: u32 = 0;
    var h: u32 = 0;
    var bearing_x: i32 = 0;
    var bearing_y: i32 = 0;
    var found = false;
    if (cbdtGlyphData(f, glyph_id, ppem, &start, &length, &format, &strike_ppem, &bit_depth, &index_metrics)) {
        if (format == 17 or format == 18 or format == 19) {
            const header: usize = if (format == 17) 5 else if (format == 18) 8 else 0;
            if (format == 19) {
                if (!index_metrics.present) return false;
                bearing_x = index_metrics.bearing_x;
                bearing_y = index_metrics.bearing_y;
            } else {
                if (length <= header + 4) return false;
                bearing_x = @as(i32, @bitCast(rd8(f, start + 2) << 24)) >> 24;
                bearing_y = @as(i32, @bitCast(rd8(f, start + 3) << 24)) >> 24;
            }
            if (length <= header + 4) return false;
            const png_len = rd32(f, start + header);
            if (header + 4 + png_len > length) return false;
            found = pngDimensions(f, start + header + 4, png_len, &w, &h);
        } else if (format == 1 or format == 2 or format == 5 or format == 6 or format == 7 or format == 8 or format == 9) {
            var metrics = index_metrics;
            if (format != 5) {
                if (length < 5) return false;
                metrics = .{ .height = rd8(f, start), .width = rd8(f, start + 1), .bearing_x = @as(i32, @bitCast(rd8(f, start + 2) << 24)) >> 24, .bearing_y = @as(i32, @bitCast(rd8(f, start + 3) << 24)) >> 24, .present = true };
            }
            if (!metrics.present or metrics.width == 0 or metrics.height == 0) return false;
            w = metrics.width;
            h = metrics.height;
            bearing_x = metrics.bearing_x;
            bearing_y = metrics.bearing_y;
            found = true;
        }
    }
    if (!found) {
        var left: c_int = 0;
        var top: c_int = 0;
        if (!sbixGlyphData(f, glyph_id, ppem, &start, &length, &left, &top, &strike_ppem)) return false;
        if (!imageDimensions(f, start, length, &w, &h)) return false;
        bearing_x = left;
        bearing_y = top;
    }
    const ratio: f32 = if (strike_ppem > 0) eff_size / @as(f32, @floatFromInt(strike_ppem)) else 1;
    const scaled_w: f32 = if (@abs(ratio - 1) < 0.02) @floatFromInt(w) else @round(@as(f32, @floatFromInt(w)) * ratio);
    const scaled_h: f32 = if (@abs(ratio - 1) < 0.02) @floatFromInt(h) else @round(@as(f32, @floatFromInt(h)) * ratio);
    o.x_min = @round(@as(f32, @floatFromInt(bearing_x)) * ratio);
    o.x_max = o.x_min + scaled_w;
    o.y_max = @round(@as(f32, @floatFromInt(bearing_y)) * ratio);
    o.y_min = o.y_max - scaled_h;
    return scaled_w > 0 and scaled_h > 0;
}
fn colrLayerBox(f: *const Font, glyph_id: u32, size: f32, o: *GlyphMetrics) bool {
    if (!f.colr.present or f.colr.len < 14 or rd16(f, f.colr.off) != 0) return false;
    var layers: [128]ColorLayer = undefined;
    var count: usize = 0;
    if (if_font_color_layers(f, glyph_id, 0, &layers, layers.len, &count) != abi.OK or count == 0) return false;
    const scale = size * sizeAdjustFactor(f) / @as(f32, @floatFromInt(f.units_per_em));
    var found = false;
    var min_x: f32 = 0;
    var min_y: f32 = 0;
    var max_x: f32 = 0;
    var max_y: f32 = 0;
    for (layers[0..count]) |layer| {
        var outline = Outline{};
        defer outline.deinit();
        if (!glyphOutline(f, layer.glyph_id, &outline) or outline.pts.len == 0) continue;
        for (0..outline.pts.len) |i| {
            const p = outline.pts.at(i);
            if (!found) {
                min_x = p.x;
                max_x = p.x;
                min_y = p.y;
                max_y = p.y;
                found = true;
            } else {
                min_x = @min(min_x, p.x);
                max_x = @max(max_x, p.x);
                min_y = @min(min_y, p.y);
                max_y = @max(max_y, p.y);
            }
        }
    }
    if (!found) return false;
    o.x_min = min_x * scale;
    o.y_min = min_y * scale;
    o.x_max = max_x * scale;
    o.y_max = max_y * scale;
    return true;
}
fn cbdtGlyphInStrike(f: *const Font, glyph_id: u32, size_rec: usize, out_start: *usize, out_len: *usize, out_format: *u32, out_bit_depth: *u32, out_metrics: *BitmapMetrics) bool {
    out_bit_depth.* = rd8(f, size_rec + 46);
    out_metrics.* = .{};
    const index_offset = rd32(f, size_rec);
    const index_count = rd32(f, size_rec + 4);
    const start_gid = rd16(f, size_rec + 40);
    const end_gid = rd16(f, size_rec + 42);
    if (glyph_id < start_gid or glyph_id > end_gid) return false;
    for (0..@min(index_count, 65536)) |i| {
        const rec = f.cblc.off + index_offset + i * 8;
        if (rec + 8 > f.cblc.off + f.cblc.len) return false;
        const first = rd16(f, rec);
        const last = rd16(f, rec + 2);
        if (glyph_id < first or glyph_id > last) continue;
        const sub_offset = rd32(f, rec + 4);
        const sub = f.cblc.off + index_offset + sub_offset;
        if (sub + 8 > f.cblc.off + f.cblc.len) return false;
        const format = rd16(f, sub);
        const image_format = rd16(f, sub + 2);
        const image_offset = rd32(f, sub + 4);
        out_format.* = image_format;
        if (format == 1) {
            const idx = glyph_id - first;
            const offsets = sub + 8;
            if (offsets + (idx + 2) * 4 > f.cblc.off + f.cblc.len) return false;
            const start_rel = rd32(f, offsets + idx * 4);
            const end_rel = rd32(f, offsets + (idx + 1) * 4);
            if (end_rel <= start_rel) return false;
            out_start.* = f.cbdt.off + image_offset + start_rel;
            out_len.* = end_rel - start_rel;
            return out_start.* + out_len.* <= f.cbdt.off + f.cbdt.len;
        }
        if (format == 2) {
            if (sub + 20 > f.cblc.off + f.cblc.len) return false;
            const image_size = rd32(f, sub + 8);
            out_metrics.* = .{ .height = rd8(f, sub + 12), .width = rd8(f, sub + 13), .bearing_x = @as(i32, @bitCast(rd8(f, sub + 14) << 24)) >> 24, .bearing_y = @as(i32, @bitCast(rd8(f, sub + 15) << 24)) >> 24, .present = true };
            const idx = glyph_id - first;
            out_start.* = f.cbdt.off + image_offset + idx * image_size;
            out_len.* = image_size;
            return image_size > 0 and out_start.* + out_len.* <= f.cbdt.off + f.cbdt.len;
        }
        if (format == 3) {
            const idx = glyph_id - first;
            const offsets = sub + 8;
            if (offsets + (idx + 2) * 2 > f.cblc.off + f.cblc.len) return false;
            const start_rel = rd16(f, offsets + idx * 2);
            const end_rel = rd16(f, offsets + (idx + 1) * 2);
            if (end_rel <= start_rel) return false;
            out_start.* = f.cbdt.off + image_offset + start_rel;
            out_len.* = end_rel - start_rel;
            return out_start.* + out_len.* <= f.cbdt.off + f.cbdt.len;
        }
        if (format == 5) {
            if (sub + 24 > f.cblc.off + f.cblc.len) return false;
            const image_size = rd32(f, sub + 8);
            out_metrics.* = .{ .height = rd8(f, sub + 12), .width = rd8(f, sub + 13), .bearing_x = @as(i32, @bitCast(rd8(f, sub + 14) << 24)) >> 24, .bearing_y = @as(i32, @bitCast(rd8(f, sub + 15) << 24)) >> 24, .present = true };
            const num_glyphs = rd32(f, sub + 20);
            const glyphs = sub + 24;
            if (glyphs + @min(num_glyphs, 65536) * 2 > f.cblc.off + f.cblc.len) return false;
            for (0..@min(num_glyphs, 65536)) |j| {
                if (rd16(f, glyphs + j * 2) == glyph_id) {
                    out_start.* = f.cbdt.off + image_offset + j * image_size;
                    out_len.* = image_size;
                    return image_size > 0 and out_start.* + out_len.* <= f.cbdt.off + f.cbdt.len;
                }
            }
            return false;
        }
        if (format == 4) {
            if (sub + 12 > f.cblc.off + f.cblc.len) return false;
            const num_glyphs = rd32(f, sub + 8);
            const pairs = sub + 12;
            var prev_gid: u32 = 0xFFFFFFFF;
            var prev_offset: u32 = 0;
            for (0..@min(num_glyphs + 1, 65537)) |j| {
                const pair = pairs + j * 4;
                if (pair + 4 > f.cblc.off + f.cblc.len) return false;
                const gid = rd16(f, pair);
                const rel = rd16(f, pair + 2);
                if (prev_gid == glyph_id) {
                    if (rel <= prev_offset) return false;
                    out_start.* = f.cbdt.off + image_offset + prev_offset;
                    out_len.* = rel - prev_offset;
                    return out_start.* + out_len.* <= f.cbdt.off + f.cbdt.len;
                }
                prev_gid = gid;
                prev_offset = rel;
            }
            return false;
        }
        return false;
    }
    return false;
}
fn cbdtGlyphData(f: *const Font, glyph_id: u32, ppem: u32, out_start: *usize, out_len: *usize, out_format: *u32, out_ppem: *u32, out_bit_depth: *u32, out_metrics: *BitmapMetrics) bool {
    return cbdtGlyphDataNth(f, glyph_id, ppem, 0, out_start, out_len, out_format, out_ppem, out_bit_depth, out_metrics);
}
fn cbdtGlyphDataNth(f: *const Font, glyph_id: u32, ppem: u32, skip: usize, out_start: *usize, out_len: *usize, out_format: *u32, out_ppem: *u32, out_bit_depth: *u32, out_metrics: *BitmapMetrics) bool {
    out_ppem.* = 0;
    if (!f.cblc.present or !f.cbdt.present or f.cblc.len < 8) return false;
    const num_sizes = @min(rd32(f, f.cblc.off + 4), 1024);
    var tried: [1024]bool = @splat(false);
    var attempts: usize = 0;
    var found: usize = 0;
    while (attempts < num_sizes) : (attempts += 1) {
        var best: ?usize = null;
        var best_index: usize = 0;
        var best_ppem: u32 = 0;
        for (0..num_sizes) |i| {
            if (tried[i]) continue;
            const rec = f.cblc.off + 8 + i * 48;
            if (rec + 48 > f.cblc.off + f.cblc.len) continue;
            const size_ppem = rd8(f, rec + 44);
            if (strikeBetter(size_ppem, best_ppem, ppem)) {
                best_ppem = size_ppem;
                best = rec;
                best_index = i;
            }
        }
        const size_rec = best orelse return false;
        tried[best_index] = true;
        if (cbdtGlyphInStrike(f, glyph_id, size_rec, out_start, out_len, out_format, out_bit_depth, out_metrics)) {
            if (found == skip) {
                out_ppem.* = best_ppem;
                return true;
            }
            found += 1;
        }
    }
    return false;
}
fn sbixGlyphInStrikeEx(f: *const Font, strike: usize, glyph_id: u32, accept_any: bool, out_start: *usize, out_len: *usize, out_left: *c_int, out_top: *c_int, out_tag: ?*u32) bool {
    const offsets = strike + 4;
    var current = glyph_id;
    var seen: [9]u32 = @splat(0xFFFFFFFF);
    var seen_count: usize = 0;
    var left: c_int = 0;
    var top: c_int = 0;
    var have_left = false;
    var have_top = false;
    while (seen_count < seen.len) {
        for (seen[0..seen_count]) |prev| if (prev == current) return false;
        seen[seen_count] = current;
        seen_count += 1;
        if (offsets + (@as(usize, current) + 2) * 4 > f.sbix.off + f.sbix.len) return false;
        const start_rel = rd32(f, offsets + @as(usize, current) * 4);
        const end_rel = rd32(f, offsets + (@as(usize, current) + 1) * 4);
        if (end_rel <= start_rel + 8) return false;
        const glyph_start = strike + start_rel;
        if (glyph_start + 8 > f.sbix.off + f.sbix.len) return false;
        if (strike + end_rel > f.sbix.off + f.sbix.len) return false;
        const entry_left: c_int = @intCast(rdi16(f, glyph_start));
        const entry_top: c_int = @intCast(rdi16(f, glyph_start + 2));
        if (!have_left and entry_left != 0) {
            left = entry_left;
            have_left = true;
        }
        if (!have_top and entry_top != 0) {
            top = entry_top;
            have_top = true;
        }
        const graphic_type = rd32(f, glyph_start + 4);
        if (graphic_type == 0x64757065) {
            if (end_rel < start_rel + 10) return false;
            current = rd16(f, glyph_start + 8);
            continue;
        }
        const payload_start = glyph_start + 8;
        const payload_len = end_rel - start_rel - 8;
        if (payload_start + payload_len > f.sbix.off + f.sbix.len) return false;
        const known = graphic_type == 0x706E6720 or graphic_type == 0x6A706720 or graphic_type == 0x74696666;
        if (!accept_any and !known and !sbixPayloadDecodable(f, payload_start, payload_len)) return false;
        if (out_tag) |t| t.* = graphic_type;
        out_left.* = left;
        out_top.* = top;
        out_start.* = payload_start;
        out_len.* = payload_len;
        return true;
    }
    return false;
}
fn sbixGlyphDataEx(f: *const Font, glyph_id: u32, ppem: u32, accept_any: bool, out_start: *usize, out_len: *usize, out_left: *c_int, out_top: *c_int, out_ppem: *u32, out_tag: ?*u32) bool {
    out_ppem.* = 0;
    if (out_tag) |t| t.* = 0;
    if (!f.sbix.present or f.sbix.len < 8) return false;
    const num_strikes = rd32(f, f.sbix.off + 4);
    if (num_strikes == 0 or num_strikes > 1024) return false;
    if (f.sbix.off + 8 + @as(usize, num_strikes) * 4 > f.sbix.off + f.sbix.len) return false;
    var tried: [1024]bool = @splat(false);
    var attempts: usize = 0;
    while (attempts < num_strikes) : (attempts += 1) {
        var best: ?usize = null;
        var best_index: usize = 0;
        var best_ppem: u32 = 0;
        for (0..num_strikes) |i| {
            if (tried[i]) continue;
            const strike_offset = rd32(f, f.sbix.off + 8 + i * 4);
            const strike = f.sbix.off + strike_offset;
            if (strike + 4 > f.sbix.off + f.sbix.len) continue;
            const strike_ppem = rd16(f, strike);
            if (strikeBetter(strike_ppem, best_ppem, ppem)) {
                best_ppem = strike_ppem;
                best = strike;
                best_index = i;
            }
        }
        const strike = best orelse return false;
        tried[best_index] = true;
        if (sbixGlyphInStrikeEx(f, strike, glyph_id, accept_any, out_start, out_len, out_left, out_top, out_tag)) {
            out_ppem.* = best_ppem;
            return true;
        }
    }
    return false;
}
fn sbixGlyphData(f: *const Font, glyph_id: u32, ppem: u32, out_start: *usize, out_len: *usize, out_left: *c_int, out_top: *c_int, out_ppem: *u32) bool {
    return sbixGlyphDataEx(f, glyph_id, ppem, false, out_start, out_len, out_left, out_top, out_ppem, null);
}

fn isEmj1(f: *const Font, start: usize, len: usize) bool {
    return len >= 4 and start + 4 <= f.len and rd8(f, start) == 'e' and rd8(f, start + 1) == 'm' and rd8(f, start + 2) == 'j' and rd8(f, start + 3) == '1';
}
fn emj1BlockMagicAt(f: *const Font, pos: usize) u32 {
    if (pos + 4 > f.len) return 0;
    const b0 = rd8(f, pos);
    const b1 = rd8(f, pos + 1);
    const b2 = rd8(f, pos + 2);
    const b3 = rd8(f, pos + 3);
    if (b0 != 'b' or b1 != 'v' or b2 != 'x') return 0;
    if (b3 != 'n' and b3 != '1' and b3 != '2' and b3 != 'b' and b3 != '$') return 0;
    return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3;
}
fn emj1Scan(f: *const Font, start: usize, len: usize, out_first_magic: *u32, out_first_offset: *u32, out_block_count: *u32) void {
    out_first_magic.* = 0;
    out_first_offset.* = 0;
    out_block_count.* = 0;
    if (len < 4) return;
    var i: usize = 0;
    while (i + 4 <= len) : (i += 1) {
        const magic = emj1BlockMagicAt(f, start + i);
        if (magic == 0) continue;
        if (out_block_count.* == 0) {
            out_first_magic.* = magic;
            out_first_offset.* = @intCast(i);
        }
        out_block_count.* += 1;
        i += 3;
    }
}
fn emj1Decodable(f: *const Font, start: usize, len: usize) bool {
    if (!isEmj1(f, start, len)) return false;
    var magic: u32 = 0;
    var offset: u32 = 0;
    var count: u32 = 0;
    emj1Scan(f, start, @min(len, 256), &magic, &offset, &count);
    return magic == 0x62767862 or magic == 0x6276786E;
}
fn lzvnDecode(src: [*]const u8, src_len: usize, dst: [*]u8, dst_len: usize) bool {
    var si: usize = 0;
    var di: usize = 0;
    var prev_d: usize = 0;
    while (si < src_len) {
        const op = src[si];
        si += 1;
        if (op == 0x05) return di == dst_len;
        if (op == 0x06) continue;
        if (op == 0x0E or op == 0x0F) return false;
        var lit_len: usize = 0;
        var match_len: usize = 0;
        var dist: usize = 0;
        if (op >= 0xE0 and op <= 0xE7) {
            if (si + 2 > src_len) return false;
            match_len = (op & 7) + 3;
            dist = @as(usize, src[si]) | (@as(usize, src[si + 1]) << 8);
            si += 2;
            prev_d = dist;
        } else if (op >= 0xE8 and op <= 0xEF) {
            match_len = (op & 7) + 3;
            dist = prev_d;
        } else if (op == 0xF0) {
            if (si + 1 > src_len) return false;
            lit_len = @as(usize, src[si]) + 1;
            si += 1;
        } else if (op > 0xF0) {
            lit_len = op - 0xF0;
        } else {
            if (si + 1 > src_len) return false;
            match_len = (op >> 5) + 3;
            lit_len = (op >> 2) & 7;
            dist = (@as(usize, op & 3) << 8) | src[si];
            si += 1;
            prev_d = dist;
        }
        if (lit_len > 0) {
            if (si + lit_len > src_len or di + lit_len > dst_len) return false;
            _ = c.memcpy(dst + di, src + si, lit_len);
            si += lit_len;
            di += lit_len;
        }
        if (match_len > 0) {
            if (dist == 0 or dist > di or di + match_len > dst_len) return false;
            var k: usize = 0;
            while (k < match_len) : (k += 1) {
                dst[di] = dst[di - dist];
                di += 1;
            }
        }
    }
    return di == dst_len;
}
pub const FseEntry = packed struct(u32) { symbol: u16, delta: u12, nb_bits: u4 };
pub fn fseBuildTable(bits: u32, freq: []const u16, table: []FseEntry) bool {
    if (bits == 0 or bits > 12) return false;
    const n: usize = @as(usize, 1) << @intCast(bits);
    if (table.len < n or freq.len == 0 or freq.len > 65536) return false;
    var sum: usize = 0;
    for (freq) |fr| sum += fr;
    if (sum != n) return false;
    var slot: usize = 0;
    for (freq, 0..) |fr, s| {
        var occ: usize = 0;
        while (occ < fr) : (occ += 1) {
            const nsv = @as(usize, fr) + occ;
            const bitlen: u32 = 32 - @clz(@as(u32, @intCast(nsv)));
            const nb = bits + 1 - bitlen;
            const delta = (nsv << @intCast(nb)) - n;
            table[slot] = .{ .symbol = @intCast(s), .nb_bits = @intCast(nb), .delta = @intCast(delta) };
            slot += 1;
        }
    }
    return slot == n;
}
pub fn fseDecodeSymbols(table: []const FseEntry, init_state: u32, stream: []const u8, out: []u16, out_final_state: ?*u32) bool {
    if (table.len == 0 or init_state >= table.len) return false;
    var state: usize = init_state;
    var bitpos: usize = 0;
    for (out) |*o| {
        const entry = table[state];
        o.* = entry.symbol;
        var val: usize = 0;
        var k: u8 = 0;
        while (k < entry.nb_bits) : (k += 1) {
            const byte_idx = bitpos >> 3;
            if (byte_idx >= stream.len) return false;
            val |= @as(usize, (stream[byte_idx] >> @intCast(bitpos & 7)) & 1) << @intCast(k);
            bitpos += 1;
        }
        state = @as(usize, entry.delta) + val;
        if (state >= table.len) return false;
    }
    if (out_final_state) |p| p.* = @intCast(state);
    return true;
}
pub const LzfseCandidateHeader = struct {
    n_raw: u32 = 0,
    n_payload: u32 = 0,
    n_literals: u32 = 0,
    n_matches: u32 = 0,
    n_lmd_payload: u32 = 0,
    literal_bits: i32 = 0,
    literal_state: [4]i32 = @splat(0),
    lmd_bits: i32 = 0,
    lmd_state: i32 = 0,
    literal_freq: [256]u16 = @splat(0),
    l_freq: [20]u16 = @splat(0),
    m_freq: [20]u16 = @splat(0),
    d_freq: [64]u16 = @splat(0),
};
fn lzCandRd32(block: []const u8, pos: usize) u32 {
    return @as(u32, block[pos]) | (@as(u32, block[pos + 1]) << 8) | (@as(u32, block[pos + 2]) << 16) | (@as(u32, block[pos + 3]) << 24);
}
fn lzCandFreq(block: []const u8, pos: usize, out: []u16) bool {
    var ok = true;
    for (out, 0..) |*o, i| {
        const v = @as(i16, @bitCast(@as(u16, block[pos + i * 2]) | (@as(u16, block[pos + i * 2 + 1]) << 8)));
        if (v < 0) {
            ok = false;
            o.* = 0;
        } else o.* = @intCast(v);
    }
    return ok;
}
fn lzCandFreqSum(freq: []const u16, bits: i32) bool {
    if (bits < 1 or bits > 12) return false;
    var sum: u32 = 0;
    for (freq) |fr| sum += fr;
    return sum == (@as(u32, 1) << @intCast(bits));
}
pub fn lzfseCandidateParse(block: []const u8, hdr: *LzfseCandidateHeader) u32 {
    hdr.* = .{};
    if (block.len < 52) return 0;
    var mask: u32 = 0;
    if (block[0] == 'b' and block[1] == 'v' and block[2] == 'x' and block[3] == '2') mask |= 1;
    hdr.n_raw = lzCandRd32(block, 4);
    hdr.n_payload = lzCandRd32(block, 8);
    hdr.n_literals = lzCandRd32(block, 12);
    hdr.n_matches = lzCandRd32(block, 16);
    hdr.n_lmd_payload = lzCandRd32(block, 20);
    hdr.literal_bits = @bitCast(lzCandRd32(block, 24));
    for (0..4) |i| hdr.literal_state[i] = @bitCast(lzCandRd32(block, 28 + i * 4));
    hdr.lmd_bits = @bitCast(lzCandRd32(block, 44));
    hdr.lmd_state = @bitCast(lzCandRd32(block, 48));
    const have_freq = block.len >= 772;
    const lit_ok = have_freq and lzCandFreq(block, 52, &hdr.literal_freq);
    const l_ok = have_freq and lzCandFreq(block, 564, &hdr.l_freq);
    const m_ok = have_freq and lzCandFreq(block, 604, &hdr.m_freq);
    const d_ok = have_freq and lzCandFreq(block, 644, &hdr.d_freq);
    if (hdr.n_raw > 0 and hdr.n_raw <= 64 * 1024 * 1024) mask |= 2;
    if (block.len >= 772 and hdr.n_payload == block.len - 772) mask |= 4;
    if (block.len >= 776 and hdr.n_payload == block.len - 776) mask |= 8;
    if (lit_ok and lzCandFreqSum(&hdr.literal_freq, hdr.literal_bits)) mask |= 16;
    if (l_ok and lzCandFreqSum(&hdr.l_freq, hdr.lmd_bits)) mask |= 32;
    if (m_ok and lzCandFreqSum(&hdr.m_freq, hdr.lmd_bits)) mask |= 64;
    if (d_ok and lzCandFreqSum(&hdr.d_freq, hdr.lmd_bits)) mask |= 128;
    if (hdr.literal_bits >= 1 and hdr.literal_bits <= 12 and hdr.lmd_bits >= 1 and hdr.lmd_bits <= 12) {
        const lit_n: i32 = @as(i32, 1) << @intCast(hdr.literal_bits);
        const lmd_n: i32 = @as(i32, 1) << @intCast(hdr.lmd_bits);
        var states_ok = hdr.lmd_state >= 0 and hdr.lmd_state < lmd_n;
        for (hdr.literal_state) |st| {
            if (st < 0 or st >= lit_n) states_ok = false;
        }
        if (states_ok) mask |= 256;
    }
    if (hdr.n_literals <= hdr.n_raw and hdr.n_lmd_payload <= hdr.n_payload and hdr.n_matches <= hdr.n_raw + 1) mask |= 512;
    return mask;
}
fn lzCandLmValue(sym: u16, extra: u32) u32 {
    if (sym < 4) return sym;
    const level: u5 = @intCast((sym - 4) / 2 + 1);
    const base = (@as(u32, 1) << (level + 1)) + @as(u32, (sym - 4) % 2) * (@as(u32, 1) << level);
    return base + extra;
}
fn lzCandLmExtraBits(sym: u16) u8 {
    if (sym < 4) return 0;
    return @intCast((sym - 4) / 2 + 1);
}
fn lzCandDValue(sym: u16, extra: u32) u32 {
    const level: u5 = @intCast(sym / 4);
    const base = 4 * ((@as(u32, 1) << level) - 1) + @as(u32, sym % 4) * (@as(u32, 1) << level);
    return base + extra;
}
const LzCandReader = struct {
    stream: []const u8,
    bitpos: usize = 0,
    fn readBits(self: *LzCandReader, n: u8) ?u32 {
        var val: u32 = 0;
        var k: u8 = 0;
        while (k < n) : (k += 1) {
            const byte_idx = self.bitpos >> 3;
            if (byte_idx >= self.stream.len) return null;
            val |= @as(u32, (self.stream[byte_idx] >> @intCast(self.bitpos & 7)) & 1) << @intCast(k);
            self.bitpos += 1;
        }
        return val;
    }
    fn nextSymbol(self: *LzCandReader, table: []const FseEntry, state: *usize) ?u16 {
        if (state.* >= table.len) return null;
        const entry = table[state.*];
        const val = self.readBits(entry.nb_bits) orelse return null;
        const next = @as(usize, entry.delta) + val;
        if (next >= table.len) return null;
        state.* = next;
        return entry.symbol;
    }
};
pub fn lzfseCandidateDecode(block: []const u8, dst: []u8) bool {
    var hdr: LzfseCandidateHeader = .{};
    const mask = lzfseCandidateParse(block, &hdr);
    if ((mask & (1 | 2 | 4 | 16 | 32 | 64 | 128 | 256 | 512)) != (1 | 2 | 4 | 16 | 32 | 64 | 128 | 256 | 512)) return false;
    const lit_payload_len = hdr.n_payload - hdr.n_lmd_payload;
    return lzfseDecodePayload(&hdr, block[772 .. 772 + lit_payload_len], block[772 + lit_payload_len .. 772 + hdr.n_payload], dst);
}
fn lzfseDecodePayload(hdr: *const LzfseCandidateHeader, lit_payload: []const u8, lmd_payload: []const u8, dst: []u8) bool {
    if (dst.len != hdr.n_raw) return false;
    const lit_n: usize = @as(usize, 1) << @intCast(hdr.literal_bits);
    const lmd_n: usize = @as(usize, 1) << @intCast(hdr.lmd_bits);
    const table_count = lit_n + 3 * lmd_n;
    const alloc_len = table_count * @sizeOf(FseEntry) + hdr.n_literals;
    const alloc = c.malloc(alloc_len) orelse return false;
    defer c.free(alloc);
    const tables: [*]FseEntry = @ptrCast(@alignCast(alloc));
    const lit_table = tables[0..lit_n];
    const l_table = tables[lit_n .. lit_n + lmd_n];
    const m_table = tables[lit_n + lmd_n .. lit_n + 2 * lmd_n];
    const d_table = tables[lit_n + 2 * lmd_n .. lit_n + 3 * lmd_n];
    if (!fseBuildTable(@intCast(hdr.literal_bits), &hdr.literal_freq, lit_table)) return false;
    if (!fseBuildTable(@intCast(hdr.lmd_bits), &hdr.l_freq, l_table)) return false;
    if (!fseBuildTable(@intCast(hdr.lmd_bits), &hdr.m_freq, m_table)) return false;
    if (!fseBuildTable(@intCast(hdr.lmd_bits), &hdr.d_freq, d_table)) return false;
    const literals: [*]u8 = @ptrCast(@as([*]u8, @ptrCast(alloc)) + table_count * @sizeOf(FseEntry));
    var lit_reader = LzCandReader{ .stream = lit_payload };
    var lit_states: [4]usize = undefined;
    for (0..4) |i| lit_states[i] = @intCast(hdr.literal_state[i]);
    var li: usize = 0;
    while (li < hdr.n_literals) : (li += 1) {
        const lane = li % 4;
        const sym = lit_reader.nextSymbol(lit_table, &lit_states[lane]) orelse return false;
        if (sym > 255) return false;
        literals[li] = @intCast(sym);
    }
    var lmd_reader = LzCandReader{ .stream = lmd_payload };
    var lmd_state: usize = @intCast(hdr.lmd_state);
    var di: usize = 0;
    var lit_pos: usize = 0;
    var prev_dist: usize = 0;
    var match_i: u32 = 0;
    while (match_i < hdr.n_matches) : (match_i += 1) {
        const l_sym = lmd_reader.nextSymbol(l_table, &lmd_state) orelse return false;
        if (l_sym >= 20) return false;
        const l_extra = lmd_reader.readBits(lzCandLmExtraBits(l_sym)) orelse return false;
        const l_val = lzCandLmValue(l_sym, l_extra);
        const m_sym = lmd_reader.nextSymbol(m_table, &lmd_state) orelse return false;
        if (m_sym >= 20) return false;
        const m_extra = lmd_reader.readBits(lzCandLmExtraBits(m_sym)) orelse return false;
        const m_val = lzCandLmValue(m_sym, m_extra);
        const d_sym = lmd_reader.nextSymbol(d_table, &lmd_state) orelse return false;
        if (d_sym >= 64) return false;
        const d_extra = lmd_reader.readBits(@intCast(d_sym / 4)) orelse return false;
        const d_val = lzCandDValue(d_sym, d_extra);
        if (lit_pos + l_val > hdr.n_literals or di + l_val > dst.len) return false;
        if (l_val > 0) _ = c.memcpy(dst.ptr + di, literals + lit_pos, l_val);
        lit_pos += l_val;
        di += l_val;
        if (m_val > 0) {
            const dist: usize = if (d_val == 0) prev_dist else d_val;
            if (dist == 0 or dist > di or di + m_val > dst.len) return false;
            prev_dist = dist;
            var k: usize = 0;
            while (k < m_val) : (k += 1) {
                dst[di] = dst[di - dist];
                di += 1;
            }
        }
    }
    return di == dst.len and lit_pos == hdr.n_literals;
}
fn emj1PackedBits(block: []const u8, bitpos: *usize, n: u32) u32 {
    var v: u32 = 0;
    var k: u32 = 0;
    while (k < n) : (k += 1) {
        const p = bitpos.* + k;
        if (p / 8 < block.len) v |= @as(u32, (block[p / 8] >> @intCast(p % 8)) & 1) << @intCast(k);
    }
    bitpos.* += n;
    return v;
}
pub fn lzfsePackedCandidateParse(block: []const u8, hdr: *LzfseCandidateHeader) u32 {
    hdr.* = .{};
    if (block.len < 24) return 0;
    var mask: u32 = 0;
    if (block[0] == 'b' and block[1] == 'v' and block[2] == 'x' and block[3] == '2') mask |= 1;
    hdr.n_raw = lzCandRd32(block, 4);
    var bitpos: usize = 64;
    hdr.n_literals = emj1PackedBits(block, &bitpos, 20);
    hdr.n_matches = emj1PackedBits(block, &bitpos, 20);
    hdr.n_lmd_payload = emj1PackedBits(block, &bitpos, 20);
    const literal_bits_field = emj1PackedBits(block, &bitpos, 3);
    for (0..4) |i| hdr.literal_state[i] = @intCast(emj1PackedBits(block, &bitpos, 10));
    const lmd_bits_field = emj1PackedBits(block, &bitpos, 3);
    hdr.lmd_state = @intCast(emj1PackedBits(block, &bitpos, 10));
    hdr.literal_bits = @intCast(literal_bits_field + 8);
    hdr.lmd_bits = @intCast(lmd_bits_field + 8);
    if (hdr.n_raw > 0 and hdr.n_raw <= 64 * 1024 * 1024) mask |= 2;
    if (hdr.n_literals <= hdr.n_raw) mask |= 4;
    if (hdr.n_matches <= hdr.n_raw + 1) mask |= 8;
    if (hdr.n_lmd_payload < block.len) mask |= 16;
    mask |= 32 | 128;
    var states_ok = true;
    for (hdr.literal_state) |st| if (st < 0 or st >= 1024) {
        states_ok = false;
    };
    if (states_ok) mask |= 64;
    if (hdr.lmd_state >= 0 and hdr.lmd_state < 1024) mask |= 256;
    if (block.len >= 744) {
        mask |= 512;
        hdr.n_payload = @intCast(block.len - 744);
        const lit_ok = lzCandFreq(block, 24, &hdr.literal_freq);
        const l_ok = lzCandFreq(block, 536, &hdr.l_freq);
        const m_ok = lzCandFreq(block, 576, &hdr.m_freq);
        const d_ok = lzCandFreq(block, 616, &hdr.d_freq);
        if (lit_ok and lzCandFreqSum(&hdr.literal_freq, hdr.literal_bits)) mask |= 1024;
        if (l_ok and lzCandFreqSum(&hdr.l_freq, hdr.lmd_bits)) mask |= 2048;
        if (m_ok and lzCandFreqSum(&hdr.m_freq, hdr.lmd_bits)) mask |= 4096;
        if (d_ok and lzCandFreqSum(&hdr.d_freq, hdr.lmd_bits)) mask |= 8192;
        const lit_n: i32 = @as(i32, 1) << @intCast(hdr.literal_bits);
        const lmd_n: i32 = @as(i32, 1) << @intCast(hdr.lmd_bits);
        var table_states_ok = hdr.lmd_state >= 0 and hdr.lmd_state < lmd_n;
        for (hdr.literal_state) |st| if (st < 0 or st >= lit_n) {
            table_states_ok = false;
        };
        if (table_states_ok) mask |= 16384;
        if (hdr.n_lmd_payload <= hdr.n_payload) {
            mask |= 32768;
            if (hdr.n_literals > 0 and hdr.n_payload - hdr.n_lmd_payload <= hdr.n_literals) mask |= 65536;
        }
    }
    if (block.len >= 4 and block[block.len - 4] == 'b' and block[block.len - 3] == 'v' and block[block.len - 2] == 'x' and block[block.len - 1] == '$') mask |= 131072;
    return mask;
}
pub fn lzfsePackedCandidateDecode(block: []const u8, dst: []u8) bool {
    var hdr: LzfseCandidateHeader = .{};
    const mask = lzfsePackedCandidateParse(block, &hdr);
    const need: u32 = 1 | 2 | 4 | 8 | 512 | 1024 | 2048 | 4096 | 8192 | 16384 | 32768;
    if ((mask & need) != need) return false;
    const lit_payload_len = hdr.n_payload - hdr.n_lmd_payload;
    return lzfseDecodePayload(&hdr, block[744 .. 744 + lit_payload_len], block[744 + lit_payload_len .. 744 + hdr.n_payload], dst);
}
fn emj1Decode(f: *const Font, start: usize, len: usize, strike_ppem: u32, left: c_int, top: c_int, advance_x: f32, out: *ColorBitmap) c_int {
    if (!isEmj1(f, start, len)) return abi.ERR_UNSUPPORTED;
    var magic: u32 = 0;
    var offset: u32 = 0;
    var count: u32 = 0;
    emj1Scan(f, start, @min(len, 256), &magic, &offset, &count);
    if (magic != 0x62767862 and magic != 0x6276786E) return abi.ERR_UNSUPPORTED;
    var pos = start + offset;
    const end = start + len;
    var raw_buf: ?[*]u8 = null;
    var raw_len: usize = 0;
    var raw_cap: usize = 0;
    defer c.free(@ptrCast(raw_buf));
    while (pos + 4 <= end) {
        const block_magic = emj1BlockMagicAt(f, pos);
        if (block_magic == 0x62767824) break;
        if (block_magic != 0x62767862 and block_magic != 0x6276786E) return abi.ERR_UNSUPPORTED;
        if (pos + 8 > end) return abi.ERR_PARSE;
        const n_raw = rd8(f, pos + 4) | (rd8(f, pos + 5) << 8) | (rd8(f, pos + 6) << 16) | (rd8(f, pos + 7) << 24);
        if (n_raw > 64 * 1024 * 1024 or raw_len + n_raw > 64 * 1024 * 1024) return abi.ERR_PARSE;
        var payload_off = pos + 8;
        var payload_len: usize = n_raw;
        if (block_magic == 0x6276786E) {
            if (pos + 12 > end) return abi.ERR_PARSE;
            payload_len = rd8(f, pos + 8) | (rd8(f, pos + 9) << 8) | (rd8(f, pos + 10) << 16) | (rd8(f, pos + 11) << 24);
            payload_off = pos + 12;
        }
        if (payload_off + payload_len > end) return abi.ERR_PARSE;
        if (raw_len + n_raw > raw_cap) {
            const next_cap = @max(raw_len + n_raw, raw_cap * 2 + 4096);
            const next = c.realloc(@ptrCast(raw_buf), next_cap) orelse return abi.ERR_OOM;
            raw_buf = @ptrCast(next);
            raw_cap = next_cap;
        }
        if (block_magic == 0x62767862) {
            if (n_raw > 0) _ = c.memcpy(raw_buf.? + raw_len, f.data + payload_off, n_raw);
        } else {
            if (!lzvnDecode(f.data + payload_off, payload_len, raw_buf.? + raw_len, n_raw)) return abi.ERR_PARSE;
        }
        raw_len += n_raw;
        pos = payload_off + payload_len;
    }
    if (raw_buf == null or raw_len < 4 or raw_len % 4 != 0) return abi.ERR_PARSE;
    const raw = raw_buf.?;
    var pixel_off: usize = 0;
    var w: usize = 0;
    var h: usize = 0;
    const header_candidates = [_]usize{ 0, 4, 8, 16 };
    for (header_candidates) |hoff| {
        if (raw_len <= hoff + 4) continue;
        const le_w = @as(usize, raw[hoff]) | (@as(usize, raw[hoff + 1]) << 8);
        const le_h = @as(usize, raw[hoff + 2]) | (@as(usize, raw[hoff + 3]) << 8);
        const be_w = (@as(usize, raw[hoff]) << 8) | raw[hoff + 1];
        const be_h = (@as(usize, raw[hoff + 2]) << 8) | raw[hoff + 3];
        if (le_w > 0 and le_h > 0 and le_w <= 8192 and le_h <= 8192 and hoff + le_w * le_h * 4 == raw_len) {
            pixel_off = hoff;
            w = le_w;
            h = le_h;
            break;
        }
        if (be_w > 0 and be_h > 0 and be_w <= 8192 and be_h <= 8192 and hoff + be_w * be_h * 4 == raw_len) {
            pixel_off = hoff;
            w = be_w;
            h = be_h;
            break;
        }
    }
    if (w == 0) {
        const pixels_count = raw_len / 4;
        var side: usize = 1;
        while (side * side < pixels_count) side += 1;
        if (side * side != pixels_count) return abi.ERR_UNSUPPORTED;
        if (strike_ppem > 0 and side > strike_ppem * 2) return abi.ERR_UNSUPPORTED;
        w = side;
        h = side;
    }
    const pixels = abi.allocBytes(w * h * 4) orelse return abi.ERR_OOM;
    var i: usize = 0;
    while (i < w * h) : (i += 1) {
        const src = pixel_off + i * 4;
        pixels[i * 4] = raw[src + 2];
        pixels[i * 4 + 1] = raw[src + 1];
        pixels[i * 4 + 2] = raw[src];
        pixels[i * 4 + 3] = raw[src + 3];
    }
    out.* = .{
        .width = @intCast(w),
        .height = @intCast(h),
        .left = left,
        .top = top,
        .stride = @intCast(w * 4),
        .advance_x = advance_x,
        .advance_y = 0,
        .pixels = pixels,
    };
    return abi.OK;
}
export fn if_font_sbix_glyph_info(font: ?*const Font, glyph_id: u32, ppem: u32, out_tag: ?*u32, out_len: ?*u32, out_left: ?*c_int, out_top: ?*c_int, out_strike_ppem: ?*u32, out_head: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_tag) |o| o.* = 0;
    if (out_len) |o| o.* = 0;
    if (out_left) |o| o.* = 0;
    if (out_top) |o| o.* = 0;
    if (out_strike_ppem) |o| o.* = 0;
    if (out_head) |o| o.* = 0;
    var start: usize = 0;
    var length: usize = 0;
    var left: c_int = 0;
    var top: c_int = 0;
    var strike_ppem: u32 = 0;
    var tag: u32 = 0;
    if (!sbixGlyphDataEx(f, glyph_id, if (ppem == 0) 160 else ppem, true, &start, &length, &left, &top, &strike_ppem, &tag)) return abi.ERR_NOT_FOUND;
    if (out_tag) |o| o.* = tag;
    if (out_len) |o| o.* = @intCast(@min(length, 0xFFFFFFFF));
    if (out_left) |o| o.* = left;
    if (out_top) |o| o.* = top;
    if (out_strike_ppem) |o| o.* = strike_ppem;
    if (out_head) |o| o.* = if (length >= 4) rd32(f, start) else 0;
    return abi.OK;
}

export fn if_font_sbix_glyph_head(font: ?*const Font, glyph_id: u32, ppem: u32, buf: ?[*]u8, cap: usize, out_len: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_len) |o| o.* = 0;
    var start: usize = 0;
    var length: usize = 0;
    var left: c_int = 0;
    var top: c_int = 0;
    var strike_ppem: u32 = 0;
    if (!sbixGlyphDataEx(f, glyph_id, if (ppem == 0) 160 else ppem, true, &start, &length, &left, &top, &strike_ppem, null)) return abi.ERR_NOT_FOUND;
    const n = @min(length, cap);
    if (buf) |b| {
        if (n > 0) _ = c.memcpy(b, f.data + start, n);
    }
    if (out_len) |o| o.* = @intCast(n);
    return abi.OK;
}
export fn if_font_sbix_glyph_slice(font: ?*const Font, glyph_id: u32, ppem: u32, offset: u32, buf: ?[*]u8, cap: usize, out_len: ?*u32, out_total: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_len) |o| o.* = 0;
    if (out_total) |o| o.* = 0;
    var start: usize = 0;
    var length: usize = 0;
    var left: c_int = 0;
    var top: c_int = 0;
    var strike_ppem: u32 = 0;
    if (!sbixGlyphDataEx(f, glyph_id, if (ppem == 0) 160 else ppem, true, &start, &length, &left, &top, &strike_ppem, null)) return abi.ERR_NOT_FOUND;
    if (out_total) |o| o.* = @intCast(@min(length, 0xFFFFFFFF));
    if (offset >= length) return abi.OK;
    const n = @min(length - offset, cap);
    if (buf) |b| {
        if (n > 0) _ = c.memcpy(b, f.data + start + offset, n);
    }
    if (out_len) |o| o.* = @intCast(n);
    return abi.OK;
}
export fn if_font_sbix_emj1_scan(font: ?*const Font, glyph_id: u32, ppem: u32, out_first_magic: ?*u32, out_first_offset: ?*u32, out_block_count: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_first_magic) |o| o.* = 0;
    if (out_first_offset) |o| o.* = 0;
    if (out_block_count) |o| o.* = 0;
    var start: usize = 0;
    var length: usize = 0;
    var left: c_int = 0;
    var top: c_int = 0;
    var strike_ppem: u32 = 0;
    if (!sbixGlyphDataEx(f, glyph_id, if (ppem == 0) 160 else ppem, true, &start, &length, &left, &top, &strike_ppem, null)) return abi.ERR_NOT_FOUND;
    if (!isEmj1(f, start, length)) return abi.ERR_UNSUPPORTED;
    var magic: u32 = 0;
    var offset: u32 = 0;
    var count: u32 = 0;
    emj1Scan(f, start, length, &magic, &offset, &count);
    if (out_first_magic) |o| o.* = magic;
    if (out_first_offset) |o| o.* = offset;
    if (out_block_count) |o| o.* = count;
    return abi.OK;
}
export fn if_font_sbix_emj1_block_fields(font: ?*const Font, glyph_id: u32, ppem: u32, out_fields: ?[*]u32, cap: usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_fields) |o| {
        for (0..cap) |i| o[i] = 0;
    }
    var start: usize = 0;
    var length: usize = 0;
    var left: c_int = 0;
    var top: c_int = 0;
    var strike_ppem: u32 = 0;
    if (!sbixGlyphDataEx(f, glyph_id, if (ppem == 0) 160 else ppem, true, &start, &length, &left, &top, &strike_ppem, null)) return abi.ERR_NOT_FOUND;
    if (!isEmj1(f, start, length)) return abi.ERR_UNSUPPORTED;
    var magic: u32 = 0;
    var offset: u32 = 0;
    var count: u32 = 0;
    emj1Scan(f, start, @min(length, 256), &magic, &offset, &count);
    if (magic == 0) return abi.ERR_UNSUPPORTED;
    const block = start + offset;
    if (out_fields) |o| {
        for (0..cap) |i| {
            const p = block + 4 + i * 4;
            if (p + 4 <= start + length) o[i] = rd8(f, p) | (rd8(f, p + 1) << 8) | (rd8(f, p + 2) << 16) | (rd8(f, p + 3) << 24);
        }
    }
    return abi.OK;
}
export fn if_font_sbix_emj1_bvx2_probe(font: ?*const Font, glyph_id: u32, ppem: u32, out_mask: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_mask) |o| o.* = 0;
    var start: usize = 0;
    var length: usize = 0;
    var left: c_int = 0;
    var top: c_int = 0;
    var strike_ppem: u32 = 0;
    if (!sbixGlyphDataEx(f, glyph_id, if (ppem == 0) 160 else ppem, true, &start, &length, &left, &top, &strike_ppem, null)) return abi.ERR_NOT_FOUND;
    if (!isEmj1(f, start, length)) return abi.ERR_UNSUPPORTED;
    var magic: u32 = 0;
    var offset: u32 = 0;
    var count: u32 = 0;
    emj1Scan(f, start, @min(length, 256), &magic, &offset, &count);
    if (magic != 0x62767832) return abi.ERR_UNSUPPORTED;
    var hdr: LzfseCandidateHeader = .{};
    const block = (f.data + start + offset)[0 .. length - offset];
    const mask = lzfseCandidateParse(block, &hdr);
    if (out_mask) |o| o.* = mask;
    return abi.OK;
}
export fn if_font_sbix_emj1_offsets(font: ?*const Font, glyph_id: u32, ppem: u32, out_offsets: ?[*]u32, out_magics: ?[*]u32, cap: usize, out_count: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_count) |o| o.* = 0;
    if (out_offsets) |o| for (0..cap) |i| {
        o[i] = 0;
    };
    if (out_magics) |o| for (0..cap) |i| {
        o[i] = 0;
    };
    var start: usize = 0;
    var length: usize = 0;
    var left: c_int = 0;
    var top: c_int = 0;
    var strike_ppem: u32 = 0;
    if (!sbixGlyphDataEx(f, glyph_id, if (ppem == 0) 160 else ppem, true, &start, &length, &left, &top, &strike_ppem, null)) return abi.ERR_NOT_FOUND;
    if (!isEmj1(f, start, length)) return abi.ERR_UNSUPPORTED;
    var count: u32 = 0;
    var i: usize = 0;
    while (i + 4 <= length) : (i += 1) {
        const m = emj1BlockMagicAt(f, start + i);
        if (m == 0) continue;
        if (count < cap) {
            if (out_offsets) |o| o[count] = @intCast(i);
            if (out_magics) |o| o[count] = m;
        }
        count += 1;
    }
    if (out_count) |o| o.* = count;
    return abi.OK;
}
export fn if_font_sbix_emj1_bvx2_packed_probe(font: ?*const Font, glyph_id: u32, ppem: u32, out_fields: ?[*]u32, cap: usize, out_mask: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_mask) |o| o.* = 0;
    if (out_fields) |o| for (0..cap) |i| {
        o[i] = 0;
    };
    var start: usize = 0;
    var length: usize = 0;
    var left: c_int = 0;
    var top: c_int = 0;
    var strike_ppem: u32 = 0;
    if (!sbixGlyphDataEx(f, glyph_id, if (ppem == 0) 160 else ppem, true, &start, &length, &left, &top, &strike_ppem, null)) return abi.ERR_NOT_FOUND;
    if (!isEmj1(f, start, length)) return abi.ERR_UNSUPPORTED;
    var magic: u32 = 0;
    var offset: u32 = 0;
    var count: u32 = 0;
    emj1Scan(f, start, @min(length, 256), &magic, &offset, &count);
    if (magic != 0x62767832) return abi.ERR_UNSUPPORTED;
    const block = (f.data + start + offset)[0 .. length - offset];
    if (block.len < 24) return abi.ERR_PARSE;
    var hdr: LzfseCandidateHeader = .{};
    const mask = lzfsePackedCandidateParse(block, &hdr);
    const fields = [_]u32{ hdr.n_raw, hdr.n_literals, hdr.n_matches, hdr.n_lmd_payload, @intCast(hdr.literal_bits - 8), @intCast(hdr.literal_state[0]), @intCast(hdr.literal_state[1]), @intCast(hdr.literal_state[2]), @intCast(hdr.literal_state[3]), @intCast(hdr.lmd_bits - 8), @intCast(hdr.lmd_state) };
    if (out_fields) |o| for (0..@min(cap, fields.len)) |i| {
        o[i] = fields[i];
    };
    if (out_mask) |o| o.* = mask;
    return abi.OK;
}
export fn if_font_sbix_other_tag(font: ?*const Font, out_tag: ?*u32, out_count: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_tag) |o| o.* = 0;
    if (out_count) |o| o.* = 0;
    if (!f.sbix.present or f.sbix.len < 8) return abi.ERR_NOT_FOUND;
    const num_strikes = rd32(f, f.sbix.off + 4);
    if (num_strikes == 0 or num_strikes > 1024) return abi.ERR_PARSE;
    if (f.sbix.off + 8 + @as(usize, num_strikes) * 4 > f.sbix.off + f.sbix.len) return abi.ERR_PARSE;
    var best: ?usize = null;
    var best_ppem: u32 = 0;
    for (0..num_strikes) |i| {
        const strike = f.sbix.off + rd32(f, f.sbix.off + 8 + i * 4);
        if (strike + 4 > f.sbix.off + f.sbix.len) continue;
        const ppem = rd16(f, strike);
        if (ppem > best_ppem) {
            best_ppem = ppem;
            best = strike;
        }
    }
    const strike = best orelse return abi.ERR_PARSE;
    const offsets = strike + 4;
    const table_end = f.sbix.off + f.sbix.len;
    if (offsets + 4 > table_end) return abi.ERR_PARSE;
    const avail_glyphs = @min(@as(usize, f.num_glyphs), (table_end - offsets) / 4 - 1);
    var tags: [16]u32 = @splat(0);
    var counts: [16]u32 = @splat(0);
    var tag_count: usize = 0;
    for (0..avail_glyphs) |gid| {
        const start_rel = rd32(f, offsets + gid * 4);
        const end_rel = rd32(f, offsets + (gid + 1) * 4);
        if (end_rel <= start_rel + 8) continue;
        const glyph_start = strike + start_rel;
        if (glyph_start + 8 > table_end or strike + end_rel > table_end) continue;
        const tag = rd32(f, glyph_start + 4);
        if (tag == 0x706E6720 or tag == 0x6A706720 or tag == 0x74696666 or tag == 0x64757065) continue;
        var slot: ?usize = null;
        for (0..tag_count) |i| {
            if (tags[i] == tag) {
                slot = i;
                break;
            }
        }
        if (slot == null and tag_count < tags.len) {
            slot = tag_count;
            tags[tag_count] = tag;
            tag_count += 1;
        }
        if (slot) |i| counts[i] += 1;
    }
    var best_tag: u32 = 0;
    var best_count: u32 = 0;
    for (0..tag_count) |i| {
        if (counts[i] > best_count) {
            best_count = counts[i];
            best_tag = tags[i];
        }
    }
    if (out_tag) |o| o.* = best_tag;
    if (out_count) |o| o.* = best_count;
    return abi.OK;
}
export fn if_font_sbix_graphic_counts(font: ?*const Font, out_png: ?*u32, out_jpg: ?*u32, out_tiff: ?*u32, out_dupe: ?*u32, out_other: ?*u32, out_empty: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_png) |o| o.* = 0;
    if (out_jpg) |o| o.* = 0;
    if (out_tiff) |o| o.* = 0;
    if (out_dupe) |o| o.* = 0;
    if (out_other) |o| o.* = 0;
    if (out_empty) |o| o.* = 0;
    if (!f.sbix.present or f.sbix.len < 8) return abi.ERR_NOT_FOUND;
    const num_strikes = rd32(f, f.sbix.off + 4);
    if (num_strikes == 0 or num_strikes > 1024) return abi.ERR_PARSE;
    if (f.sbix.off + 8 + @as(usize, num_strikes) * 4 > f.sbix.off + f.sbix.len) return abi.ERR_PARSE;
    var best: ?usize = null;
    var best_ppem: u32 = 0;
    for (0..num_strikes) |i| {
        const strike = f.sbix.off + rd32(f, f.sbix.off + 8 + i * 4);
        if (strike + 4 > f.sbix.off + f.sbix.len) continue;
        const ppem = rd16(f, strike);
        if (ppem > best_ppem) {
            best_ppem = ppem;
            best = strike;
        }
    }
    const strike = best orelse return abi.ERR_PARSE;
    const offsets = strike + 4;
    const table_end = f.sbix.off + f.sbix.len;
    if (offsets + 4 > table_end) return abi.ERR_PARSE;
    const avail_glyphs = @min(@as(usize, f.num_glyphs), (table_end - offsets) / 4 - 1);
    var png: u32 = 0;
    var jpg: u32 = 0;
    var tiff: u32 = 0;
    var dupe: u32 = 0;
    var other: u32 = 0;
    var empty: u32 = 0;
    for (0..avail_glyphs) |gid| {
        const start_rel = rd32(f, offsets + gid * 4);
        const end_rel = rd32(f, offsets + (gid + 1) * 4);
        if (end_rel <= start_rel + 8) {
            empty += 1;
            continue;
        }
        const glyph_start = strike + start_rel;
        if (glyph_start + 8 > f.sbix.off + f.sbix.len or strike + end_rel > f.sbix.off + f.sbix.len) {
            other += 1;
            continue;
        }
        switch (rd32(f, glyph_start + 4)) {
            0x706E6720 => png += 1,
            0x6A706720 => jpg += 1,
            0x74696666 => tiff += 1,
            0x64757065 => dupe += 1,
            else => other += 1,
        }
    }
    if (out_png) |o| o.* = png;
    if (out_jpg) |o| o.* = jpg;
    if (out_tiff) |o| o.* = tiff;
    if (out_dupe) |o| o.* = dupe;
    if (out_other) |o| o.* = other;
    if (out_empty) |o| o.* = empty;
    return abi.OK;
}
export fn if_font_sbix_info(font: ?*const Font, out_strikes: ?*u32, out_min_ppem: ?*u32, out_max_ppem: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (out_strikes) |o| o.* = 0;
    if (out_min_ppem) |o| o.* = 0;
    if (out_max_ppem) |o| o.* = 0;
    if (!f.sbix.present or f.sbix.len < 8) return abi.ERR_NOT_FOUND;
    const num_strikes = rd32(f, f.sbix.off + 4);
    if (num_strikes == 0 or num_strikes > 1024) return abi.ERR_PARSE;
    if (f.sbix.off + 8 + @as(usize, num_strikes) * 4 > f.sbix.off + f.sbix.len) return abi.ERR_PARSE;
    var min_ppem: u32 = 0;
    var max_ppem: u32 = 0;
    for (0..num_strikes) |i| {
        const strike = f.sbix.off + rd32(f, f.sbix.off + 8 + i * 4);
        if (strike + 4 > f.sbix.off + f.sbix.len) continue;
        const ppem = rd16(f, strike);
        if (ppem == 0) continue;
        if (min_ppem == 0 or ppem < min_ppem) min_ppem = ppem;
        if (ppem > max_ppem) max_ppem = ppem;
    }
    if (out_strikes) |o| o.* = num_strikes;
    if (out_min_ppem) |o| o.* = min_ppem;
    if (out_max_ppem) |o| o.* = max_ppem;
    return abi.OK;
}
export fn if_font_color_bitmap(font: ?*const Font, glyph_id: u32, size: f32, out: ?*ColorBitmap) callconv(.c) c_int {
    return colorBitmapInternal(font, glyph_id, size, out, null);
}
fn rescaleColorBitmap(b: *ColorBitmap, ratio: f32) c_int {
    if (b.pixels == null or b.width <= 0 or b.height <= 0 or !(ratio > 0)) return abi.ERR_PARSE;
    const nw: i32 = @max(1, @as(i32, @intFromFloat(@round(@as(f32, @floatFromInt(b.width)) * ratio))));
    const nh: i32 = @max(1, @as(i32, @intFromFloat(@round(@as(f32, @floatFromInt(b.height)) * ratio))));
    if (nw == b.width and nh == b.height) return abi.OK;
    if (nw > 8192 or nh > 8192) return abi.ERR_PARSE;
    const pixels = abi.allocBytes(@as(usize, @intCast(nw)) * @as(usize, @intCast(nh)) * 4) orelse return abi.ERR_OOM;
    const src = b.pixels.?;
    if (ratio > 1) {
        const cubic = struct {
            fn weights(t: f32) [4]f32 {
                const t2 = t * t;
                const t3 = t2 * t;
                return .{ -0.5 * t + t2 - 0.5 * t3, 1.0 - 2.5 * t2 + 1.5 * t3, 0.5 * t + 2.0 * t2 - 1.5 * t3, -0.5 * t2 + 0.5 * t3 };
            }
            fn clampIdx(v: i32, limit: i32) usize {
                return @intCast(@min(@max(v, 0), limit - 1));
            }
        };
        for (0..@as(usize, @intCast(nh))) |y| {
            var fy = (@as(f32, @floatFromInt(y)) + 0.5) / ratio - 0.5;
            if (fy < 0) fy = 0;
            if (fy > @as(f32, @floatFromInt(b.height - 1))) fy = @floatFromInt(b.height - 1);
            const by: i32 = @intFromFloat(@floor(fy));
            const wy = cubic.weights(fy - @as(f32, @floatFromInt(by)));
            for (0..@as(usize, @intCast(nw))) |x| {
                var fx = (@as(f32, @floatFromInt(x)) + 0.5) / ratio - 0.5;
                if (fx < 0) fx = 0;
                if (fx > @as(f32, @floatFromInt(b.width - 1))) fx = @floatFromInt(b.width - 1);
                const bx: i32 = @intFromFloat(@floor(fx));
                const wx = cubic.weights(fx - @as(f32, @floatFromInt(bx)));
                var acc = [4]f32{ 0, 0, 0, 0 };
                var lo = [4]f32{ 1e30, 1e30, 1e30, 1e30 };
                var hi = [4]f32{ -1e30, -1e30, -1e30, -1e30 };
                for (0..4) |j| {
                    const sy = cubic.clampIdx(by + @as(i32, @intCast(j)) - 1, b.height);
                    for (0..4) |i| {
                        const sx = cubic.clampIdx(bx + @as(i32, @intCast(i)) - 1, b.width);
                        const wgt = wx[i] * wy[j];
                        const sp = src + sy * @as(usize, @intCast(b.stride)) + sx * 4;
                        const sa: f32 = @floatFromInt(sp[3]);
                        for (0..3) |ch| acc[ch] += @as(f32, @floatFromInt(sp[ch])) * sa * wgt;
                        acc[3] += sa * wgt;
                        if (i >= 1 and i <= 2 and j >= 1 and j <= 2) {
                            for (0..3) |ch| {
                                const v = @as(f32, @floatFromInt(sp[ch])) * sa;
                                if (v < lo[ch]) lo[ch] = v;
                                if (v > hi[ch]) hi[ch] = v;
                            }
                            if (sa < lo[3]) lo[3] = sa;
                            if (sa > hi[3]) hi[3] = sa;
                        }
                    }
                }
                for (0..4) |ch| acc[ch] = @min(hi[ch], @max(lo[ch], acc[ch]));
                const dst = pixels + (y * @as(usize, @intCast(nw)) + x) * 4;
                if (acc[3] <= 0.5) {
                    dst[0] = 0;
                    dst[1] = 0;
                    dst[2] = 0;
                    dst[3] = 0;
                } else {
                    for (0..3) |ch| dst[ch] = @intFromFloat(@min(255.0, @max(0.0, @round(acc[ch] / acc[3]))));
                    dst[3] = @intFromFloat(@min(255.0, @max(0.0, @round(acc[3]))));
                }
            }
        }
        c.free(@ptrCast(b.pixels));
        b.pixels = pixels;
        b.width = nw;
        b.height = nh;
        b.stride = nw * 4;
        return abi.OK;
    }
    for (0..@as(usize, @intCast(nh))) |y| {
        const sy0 = @as(f32, @floatFromInt(y)) / ratio;
        const sy1 = @as(f32, @floatFromInt(y + 1)) / ratio;
        for (0..@as(usize, @intCast(nw))) |x| {
            const sx0 = @as(f32, @floatFromInt(x)) / ratio;
            const sx1 = @as(f32, @floatFromInt(x + 1)) / ratio;
            var acc = [4]f32{ 0, 0, 0, 0 };
            var area: f32 = 0;
            var iy: i32 = @intFromFloat(@floor(sy0));
            while (@as(f32, @floatFromInt(iy)) < sy1) : (iy += 1) {
                if (iy < 0 or iy >= b.height) continue;
                const wy = @min(sy1, @as(f32, @floatFromInt(iy + 1))) - @max(sy0, @as(f32, @floatFromInt(iy)));
                if (wy <= 0) continue;
                var ix: i32 = @intFromFloat(@floor(sx0));
                while (@as(f32, @floatFromInt(ix)) < sx1) : (ix += 1) {
                    if (ix < 0 or ix >= b.width) continue;
                    const wx = @min(sx1, @as(f32, @floatFromInt(ix + 1))) - @max(sx0, @as(f32, @floatFromInt(ix)));
                    if (wx <= 0) continue;
                    const wgt = wx * wy;
                    const sp = src + @as(usize, @intCast(iy)) * @as(usize, @intCast(b.stride)) + @as(usize, @intCast(ix)) * 4;
                    const sa = @as(f32, @floatFromInt(sp[3])) / 255.0;
                    for (0..3) |ch| acc[ch] += @as(f32, @floatFromInt(sp[ch])) * sa * wgt;
                    acc[3] += @as(f32, @floatFromInt(sp[3])) * wgt;
                    area += wgt;
                }
            }
            const dst = pixels + (y * @as(usize, @intCast(nw)) + x) * 4;
            if (area <= 0 or acc[3] <= 0) {
                dst[0] = 0;
                dst[1] = 0;
                dst[2] = 0;
                dst[3] = 0;
            } else {
                const alpha = acc[3] / area;
                for (0..3) |ch| dst[ch] = @intFromFloat(@min(255.0, @max(0.0, @round(acc[ch] / area * 255.0 / alpha))));
                dst[3] = @intFromFloat(@min(255.0, @round(alpha)));
            }
        }
    }
    c.free(@ptrCast(b.pixels));
    b.pixels = pixels;
    b.width = nw;
    b.height = nh;
    b.stride = nw * 4;
    return abi.OK;
}
fn fillBitmapFromEbdt(f: *const Font, start: usize, length: usize, format: u32, bit_depth: u32, index_metrics: BitmapMetrics, size: f32, strike_ppem: u32, advance_x: f32, o: *ColorBitmap) c_int {
    return fillBitmapFromEbdtDepth(f, start, length, format, bit_depth, index_metrics, size, strike_ppem, advance_x, o, 0);
}
fn fillBitmapFromEbdtDepth(f: *const Font, start: usize, length: usize, format: u32, bit_depth: u32, index_metrics: BitmapMetrics, size: f32, strike_ppem: u32, advance_x: f32, o: *ColorBitmap, depth: u32) c_int {
    if (depth > 8) return abi.ERR_PARSE;
    if (format == 8 or format == 9) {
        const header: usize = if (format == 8) 8 else 10;
        if (length < header) return abi.ERR_PARSE;
        const metrics = BitmapMetrics{ .height = rd8(f, start), .width = rd8(f, start + 1), .bearing_x = @as(i32, @bitCast(rd8(f, start + 2) << 24)) >> 24, .bearing_y = @as(i32, @bitCast(rd8(f, start + 3) << 24)) >> 24, .present = true };
        const num_components = rd16(f, start + header - 2);
        if (metrics.width == 0 or metrics.height == 0 or num_components == 0 or num_components > 256) return abi.ERR_PARSE;
        if (length < header + @as(usize, num_components) * 4) return abi.ERR_PARSE;
        const w = metrics.width;
        const h = metrics.height;
        const pixels = abi.allocBytes(@as(usize, w) * h * 4) orelse return abi.ERR_OOM;
        _ = c.memset(pixels, 0, @as(usize, w) * h * 4);
        const comp_size: f32 = if (strike_ppem > 0) @floatFromInt(strike_ppem) else size;
        for (0..num_components) |i| {
            const rec = start + header + i * 4;
            const comp_gid = rd16(f, rec);
            const x_off: i32 = @as(i32, @bitCast(rd8(f, rec + 2) << 24)) >> 24;
            const y_off: i32 = @as(i32, @bitCast(rd8(f, rec + 3) << 24)) >> 24;
            var comp = ColorBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
            var comp_start: usize = 0;
            var comp_len: usize = 0;
            var comp_format: u32 = 0;
            var comp_ppem: u32 = 0;
            var comp_depth_bits: u32 = 32;
            var comp_index = BitmapMetrics{};
            var rc: c_int = abi.ERR_NOT_FOUND;
            var comp_attempt: usize = 0;
            while (comp_attempt < 64) : (comp_attempt += 1) {
                if (!cbdtGlyphDataNth(f, comp_gid, if (strike_ppem > 0) strike_ppem else @intFromFloat(@round(size)), comp_attempt, &comp_start, &comp_len, &comp_format, &comp_ppem, &comp_depth_bits, &comp_index)) break;
                if (comp_format == 1 or comp_format == 2 or comp_format == 5 or comp_format == 6 or comp_format == 7 or comp_format == 8 or comp_format == 9) {
                    rc = fillBitmapFromEbdtDepth(f, comp_start, comp_len, comp_format, comp_depth_bits, comp_index, comp_size, comp_ppem, 0, &comp, depth + 1);
                } else if (comp_format == 17 or comp_format == 18 or comp_format == 19) {
                    rc = colorBitmapInternalDepth(f, comp_gid, comp_size, &comp, &comp_ppem, depth + 1);
                } else {
                    rc = abi.ERR_UNSUPPORTED;
                }
                if (rc == abi.OK) break;
                c.free(@ptrCast(comp.pixels));
                comp.pixels = null;
                comp.width = 0;
                comp.height = 0;
                if (rc == abi.ERR_OOM) break;
            }
            if (rc == abi.OK and strike_ppem > 0 and comp_ppem > 0 and comp_ppem != strike_ppem) {
                rc = rescaleColorBitmap(&comp, @as(f32, @floatFromInt(strike_ppem)) / @as(f32, @floatFromInt(comp_ppem)));
            }
            if (rc != abi.OK or comp.pixels == null or comp.width <= 0 or comp.height <= 0) {
                c.free(@ptrCast(comp.pixels));
                c.free(@ptrCast(pixels));
                return if (rc == abi.OK) abi.ERR_PARSE else rc;
            }
            const dx = x_off + comp.left - metrics.bearing_x;
            const dy = metrics.bearing_y - y_off - comp.top;
            const comp_pixels = comp.pixels.?;
            for (0..@as(usize, @intCast(comp.height))) |cy| {
                const ty = @as(i32, @intCast(cy)) + dy;
                if (ty < 0 or ty >= @as(i32, @intCast(h))) continue;
                for (0..@as(usize, @intCast(comp.width))) |cx| {
                    const tx = @as(i32, @intCast(cx)) + dx;
                    if (tx < 0 or tx >= @as(i32, @intCast(w))) continue;
                    const src = comp_pixels + cy * @as(usize, @intCast(comp.stride)) + cx * 4;
                    const dst = pixels + (@as(usize, @intCast(ty)) * w + @as(usize, @intCast(tx))) * 4;
                    const sa: u32 = src[3];
                    if (sa == 0) continue;
                    const da: u32 = dst[3];
                    const out_a = sa + da * (255 - sa) / 255;
                    if (out_a == 0) continue;
                    for (0..3) |ch| {
                        dst[ch] = @intCast((@as(u32, src[ch]) * sa + @as(u32, dst[ch]) * da * (255 - sa) / 255) / out_a);
                    }
                    dst[3] = @intCast(out_a);
                }
            }
            c.free(@ptrCast(comp.pixels));
        }
        const ratio: f32 = if (strike_ppem > 0) size / @as(f32, @floatFromInt(strike_ppem)) else 1;
        o.* = .{
            .width = @intCast(w),
            .height = @intCast(h),
            .left = @intFromFloat(@round(@as(f32, @floatFromInt(metrics.bearing_x)) * ratio)),
            .top = @intFromFloat(@round(@as(f32, @floatFromInt(metrics.bearing_y)) * ratio)),
            .stride = @intCast(w * 4),
            .advance_x = advance_x,
            .advance_y = 0,
            .pixels = pixels,
        };
        return abi.OK;
    }
    if (bit_depth != 1 and bit_depth != 2 and bit_depth != 4 and bit_depth != 8) return abi.ERR_UNSUPPORTED;
    var header: usize = 0;
    var metrics = index_metrics;
    if (format == 1 or format == 2) {
        header = 5;
        if (length < header) return abi.ERR_PARSE;
        metrics = .{ .height = rd8(f, start), .width = rd8(f, start + 1), .bearing_x = @as(i32, @bitCast(rd8(f, start + 2) << 24)) >> 24, .bearing_y = @as(i32, @bitCast(rd8(f, start + 3) << 24)) >> 24, .present = true };
    } else if (format == 6 or format == 7) {
        header = 8;
        if (length < header) return abi.ERR_PARSE;
        metrics = .{ .height = rd8(f, start), .width = rd8(f, start + 1), .bearing_x = @as(i32, @bitCast(rd8(f, start + 2) << 24)) >> 24, .bearing_y = @as(i32, @bitCast(rd8(f, start + 3) << 24)) >> 24, .present = true };
    } else if (!metrics.present) {
        return abi.ERR_PARSE;
    }
    const w = metrics.width;
    const h = metrics.height;
    if (w == 0 or h == 0 or w > 4096 or h > 4096) return abi.ERR_PARSE;
    const data = f.data + start + header;
    const data_len = length - header;
    const byte_aligned = format == 1 or format == 6;
    const row_bits = @as(usize, w) * bit_depth;
    const needed = if (byte_aligned) ((row_bits + 7) / 8) * h else (row_bits * h + 7) / 8;
    if (data_len < needed) return abi.ERR_PARSE;
    const pixels = abi.allocBytes(@as(usize, w) * h * 4) orelse return abi.ERR_OOM;
    const max_val: u32 = (@as(u32, 1) << @intCast(bit_depth)) - 1;
    for (0..h) |y| {
        for (0..w) |x| {
            const bit_pos = if (byte_aligned) y * ((row_bits + 7) / 8) * 8 + x * bit_depth else (y * w + x) * bit_depth;
            const byte = data[bit_pos / 8];
            const shift: u3 = @intCast(8 - bit_depth - (bit_pos % 8));
            const v = (@as(u32, byte) >> shift) & max_val;
            const alpha: u8 = @intCast(v * 255 / max_val);
            const dst = pixels + (y * w + x) * 4;
            dst[0] = 0;
            dst[1] = 0;
            dst[2] = 0;
            dst[3] = alpha;
        }
    }
    const ratio: f32 = if (strike_ppem > 0) size / @as(f32, @floatFromInt(strike_ppem)) else 1;
    o.* = .{
        .width = @intCast(w),
        .height = @intCast(h),
        .left = @intFromFloat(@round(@as(f32, @floatFromInt(metrics.bearing_x)) * ratio)),
        .top = @intFromFloat(@round(@as(f32, @floatFromInt(metrics.bearing_y)) * ratio)),
        .stride = @intCast(w * 4),
        .advance_x = advance_x,
        .advance_y = 0,
        .pixels = pixels,
    };
    return abi.OK;
}
fn colorBitmapInternal(font: ?*const Font, glyph_id: u32, size: f32, out: ?*ColorBitmap, out_strike_ppem: ?*u32) c_int {
    return colorBitmapInternalDepth(font, glyph_id, size, out, out_strike_ppem, 0);
}
fn colorBitmapInternalDepth(font: ?*const Font, glyph_id: u32, size: f32, out: ?*ColorBitmap, out_strike_ppem: ?*u32, depth: u32) c_int {
    if (depth > 8) return abi.ERR_PARSE;
    if (out_strike_ppem) |o| o.* = 0;
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
    if (!(size > 0) or size > 4096 or glyph_id >= f.num_glyphs) return abi.ERR_INVALID;
    const ppem: u32 = @intFromFloat(@round(size));
    const scale = size / @as(f32, @floatFromInt(f.units_per_em));
    const adv = advanceUnits(f, glyph_id);
    const advance_x = @as(f32, @floatFromInt(adv.adv)) * scale;
    var start: usize = 0;
    var length: usize = 0;
    var format: u32 = 0;
    var strike_ppem: u32 = 0;
    var bit_depth: u32 = 32;
    var index_metrics = BitmapMetrics{};
    var cbdt_rc: c_int = abi.ERR_NOT_FOUND;
    var cbdt_attempt: usize = 0;
    while (cbdt_attempt < 64) : (cbdt_attempt += 1) {
        if (!cbdtGlyphDataNth(f, glyph_id, ppem, cbdt_attempt, &start, &length, &format, &strike_ppem, &bit_depth, &index_metrics)) break;
        if (format == 17 or format == 18 or format == 19) {
            var header: usize = 0;
            var left: c_int = 0;
            var top: c_int = 0;
            if (format == 17) {
                header = 5;
                if (length > 5) {
                    const bearing_x: i32 = @as(i32, @bitCast(rd8(f, start + 2) << 24)) >> 24;
                    const bearing_y: i32 = @as(i32, @bitCast(rd8(f, start + 3) << 24)) >> 24;
                    const ratio: f32 = if (strike_ppem > 0) size / @as(f32, @floatFromInt(strike_ppem)) else 1;
                    left = @intFromFloat(@round(@as(f32, @floatFromInt(bearing_x)) * ratio));
                    top = @intFromFloat(@round(@as(f32, @floatFromInt(bearing_y)) * ratio));
                }
            } else if (format == 18) {
                header = 8;
                if (length > 8) {
                    const bearing_x: i32 = @as(i32, @bitCast(rd8(f, start + 2) << 24)) >> 24;
                    const bearing_y: i32 = @as(i32, @bitCast(rd8(f, start + 3) << 24)) >> 24;
                    const ratio: f32 = if (strike_ppem > 0) size / @as(f32, @floatFromInt(strike_ppem)) else 1;
                    left = @intFromFloat(@round(@as(f32, @floatFromInt(bearing_x)) * ratio));
                    top = @intFromFloat(@round(@as(f32, @floatFromInt(bearing_y)) * ratio));
                }
            } else {
                header = 0;
                if (index_metrics.present) {
                    const ratio: f32 = if (strike_ppem > 0) size / @as(f32, @floatFromInt(strike_ppem)) else 1;
                    left = @intFromFloat(@round(@as(f32, @floatFromInt(index_metrics.bearing_x)) * ratio));
                    top = @intFromFloat(@round(@as(f32, @floatFromInt(index_metrics.bearing_y)) * ratio));
                }
            }
            if (length <= header + 4 or header + 4 + rd32(f, start + header) > length) {
                cbdt_rc = abi.ERR_PARSE;
            } else {
                const png_len = rd32(f, start + header);
                cbdt_rc = fillColorBitmapFromPng(f.data + start + header + 4, png_len, left, top, advance_x, 0, o);
                if (cbdt_rc == abi.OK) {
                    if (out_strike_ppem) |sp| sp.* = strike_ppem;
                    return abi.OK;
                }
            }
        } else if (format == 1 or format == 2 or format == 5 or format == 6 or format == 7 or format == 8 or format == 9) {
            cbdt_rc = fillBitmapFromEbdtDepth(f, start, length, format, bit_depth, index_metrics, size, strike_ppem, advance_x, o, depth);
            if (cbdt_rc == abi.OK) {
                if (out_strike_ppem) |sp| sp.* = strike_ppem;
                return abi.OK;
            }
        } else {
            cbdt_rc = abi.ERR_UNSUPPORTED;
        }
        c.free(@ptrCast(o.pixels));
        o.* = .{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
        if (cbdt_rc == abi.ERR_OOM) return cbdt_rc;
    }
    var left: c_int = 0;
    var top: c_int = 0;
    if (sbixGlyphData(f, glyph_id, ppem, &start, &length, &left, &top, &strike_ppem)) {
        const ratio: f32 = if (strike_ppem > 0) size / @as(f32, @floatFromInt(strike_ppem)) else 1;
        left = @intFromFloat(@round(@as(f32, @floatFromInt(left)) * ratio));
        top = @intFromFloat(@round(@as(f32, @floatFromInt(top)) * ratio));
        const sbix_rc = if (isEmj1(f, start, length)) emj1Decode(f, start, length, strike_ppem, left, top, advance_x, o) else fillColorBitmapFromPng(f.data + start, length, left, top, advance_x, 0, o);
        if (sbix_rc == abi.OK) {
            if (out_strike_ppem) |sp| sp.* = strike_ppem;
            return abi.OK;
        }
        c.free(@ptrCast(o.pixels));
        o.* = .{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
        if (cbdt_rc == abi.ERR_NOT_FOUND) cbdt_rc = sbix_rc;
    } else if (cbdt_rc == abi.ERR_NOT_FOUND) {
        var raw_start: usize = 0;
        var raw_len: usize = 0;
        var raw_left: c_int = 0;
        var raw_top: c_int = 0;
        var raw_ppem: u32 = 0;
        if (sbixGlyphDataEx(f, glyph_id, ppem, true, &raw_start, &raw_len, &raw_left, &raw_top, &raw_ppem, null)) cbdt_rc = abi.ERR_UNSUPPORTED;
    }
    if (colrBase(f) != null) {
        const colr_rc = colrV1Bitmap(f, glyph_id, size, 0, 0x000000FF, varCoordsPtr(f), f.var_coord_count, o);
        if (colr_rc == abi.OK) {
            if (out_strike_ppem) |sp| sp.* = 0;
            return abi.OK;
        }
        c.free(@ptrCast(o.pixels));
        o.* = .{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
        if (cbdt_rc == abi.ERR_NOT_FOUND) return colr_rc;
    }
    return cbdt_rc;
}
fn genericFamilyMatch(family: []const u8, font_family: []const u8) bool {
    const generics = [_]struct { name: []const u8, needles: []const []const u8 }{
        .{ .name = "serif", .needles = &.{ "serif", "times", "georgia", "mincho", "song", "ming", "noto serif", "hiragino mincho", "yu mincho" } },
        .{ .name = "sans-serif", .needles = &.{ "sans", "arial", "helvetica", "roboto", "gothic", "noto sans", "inter", "hiragino", "sf pro", "sf ui", ".sf", "pingfang", "yu gothic", "meiryo", "segoe" } },
        .{ .name = "monospace", .needles = &.{ "mono", "courier", "consolas", "menlo", "sf mono" } },
        .{ .name = "cursive", .needles = &.{ "cursive", "script", "comic", "hand" } },
        .{ .name = "fantasy", .needles = &.{ "fantasy", "display", "decorative" } },
        .{ .name = "system-ui", .needles = &.{ "system", "roboto", "noto sans", "arial", "helvetica", "segoe", "sf pro", "sf ui", ".sf", "hiragino", "pingfang" } },
        .{ .name = "-apple-system", .needles = &.{ "sf pro", "sf ui", ".sf", "system", "helvetica", "hiragino" } },
        .{ .name = "blinkmacsystemfont", .needles = &.{ "sf pro", "sf ui", ".sf", "system", "helvetica", "hiragino" } },
        .{ .name = "ui-serif", .needles = &.{ "serif", "times", "georgia", "mincho", "hiragino mincho", "yu mincho" } },
        .{ .name = "ui-sans-serif", .needles = &.{ "sans", "arial", "helvetica", "roboto", "sf pro", "sf ui", ".sf", "hiragino", "pingfang" } },
        .{ .name = "ui-monospace", .needles = &.{ "mono", "courier", "consolas", "sf mono", "menlo" } },
        .{ .name = "emoji", .needles = &.{ "emoji", "color" } },
        .{ .name = "ui-rounded", .needles = &.{ "rounded", "sf pro", ".sf" } },
        .{ .name = "math", .needles = &.{ "math", "stix", "cambria" } },
    };
    for (generics) |generic| {
        if (!eqCiText(family, generic.name)) continue;
        for (generic.needles) |needle| {
            if (containsCi(font_family, needle)) return true;
        }
        return false;
    }
    return false;
}
fn eqCiText(a: []const u8, b: []const u8) bool {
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
fn containsCi(haystack: []const u8, needle: []const u8) bool {
    if (needle.len == 0 or needle.len > haystack.len) return false;
    for (0..haystack.len - needle.len + 1) |i| {
        if (eqCiText(haystack[i .. i + needle.len], needle)) return true;
    }
    return false;
}
fn trimText(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and (s[a] == ' ' or s[a] == '\t' or s[a] == '\n' or s[a] == '\r' or s[a] == '"' or s[a] == '\'')) a += 1;
    while (b > a and (s[b - 1] == ' ' or s[b - 1] == '\t' or s[b - 1] == '\n' or s[b - 1] == '\r' or s[b - 1] == '"' or s[b - 1] == '\'')) b -= 1;
    return s[a..b];
}
fn fvarAxisRange(f: *const Font, tag: *const [4]u8, out_min: *f32, out_max: *f32) bool {
    if (!f.fvar.present or f.fvar.len < 16) return false;
    const axes_off = rd16(f, f.fvar.off + 4);
    const axis_count = rd16(f, f.fvar.off + 8);
    const axis_size = rd16(f, f.fvar.off + 10);
    if (axes_off == 0 or axis_size < 20) return false;
    var i: u32 = 0;
    while (i < axis_count) : (i += 1) {
        const rec = f.fvar.off + axes_off + @as(usize, i) * axis_size;
        if (rec + 20 > f.fvar.off + f.fvar.len) return false;
        if (!tagEq(f, rec, tag)) continue;
        out_min.* = @as(f32, @floatFromInt(@as(i32, @bitCast(rd32(f, rec + 4))))) / 65536.0;
        out_max.* = @as(f32, @floatFromInt(@as(i32, @bitCast(rd32(f, rec + 12))))) / 65536.0;
        return out_max.* >= out_min.*;
    }
    return false;
}
fn currentAxisValue(f: *const Font, tag: *const [4]u8, out_value: *f32) bool {
    if (!f.fvar.present or f.fvar.len < 16) return false;
    const axes_off = rd16(f, f.fvar.off + 4);
    const axis_count = rd16(f, f.fvar.off + 8);
    const axis_size = rd16(f, f.fvar.off + 10);
    if (axes_off == 0 or axis_size < 20) return false;
    var i: u32 = 0;
    while (i < axis_count) : (i += 1) {
        const rec = f.fvar.off + axes_off + @as(usize, i) * axis_size;
        if (rec + 20 > f.fvar.off + f.fvar.len) return false;
        if (!tagEq(f, rec, tag)) continue;
        const min_v = @as(f32, @floatFromInt(@as(i32, @bitCast(rd32(f, rec + 4))))) / 65536.0;
        const def_v = @as(f32, @floatFromInt(@as(i32, @bitCast(rd32(f, rec + 8))))) / 65536.0;
        const max_v = @as(f32, @floatFromInt(@as(i32, @bitCast(rd32(f, rec + 12))))) / 65536.0;
        const norm: f32 = varCoordAt(f, i);
        out_value.* = if (norm < 0) def_v + norm * (def_v - min_v) else def_v + norm * (max_v - def_v);
        return true;
    }
    return false;
}
fn weightRank(desired: i32, candidate: i32) i64 {
    if (candidate == desired) return 0;
    if (desired == 400 and candidate == 500) return 1;
    if (desired == 500 and candidate == 400) return 1;
    if (desired < 400) {
        if (candidate < desired) return 2 + (desired - candidate);
        return 1002 + (candidate - desired);
    }
    if (desired > 500) {
        if (candidate > desired) return 2 + (candidate - desired);
        return 1002 + (desired - candidate);
    }
    if (candidate > desired and candidate <= 500) return 2 + (candidate - desired);
    if (candidate < desired) return 502 + (desired - candidate);
    return 1002 + (candidate - desired);
}
fn styleRank(desired: c_int, is_italic: bool, is_oblique: bool) i64 {
    if (desired == 1) {
        if (is_italic) return 0;
        if (is_oblique) return 1;
        return 2;
    }
    if (desired == 2) {
        if (is_oblique) return 0;
        if (is_italic) return 1;
        return 2;
    }
    if (!is_italic and !is_oblique) return 0;
    if (is_oblique) return 1;
    return 2;
}
fn fontWidthPercent(f: *const Font) f32 {
    return switch (f.width_class) {
        1 => 50,
        2 => 62.5,
        3 => 75,
        4 => 87.5,
        5 => 100,
        6 => 112.5,
        7 => 125,
        8 => 150,
        9 => 200,
        else => 100,
    };
}
const ResolveEntry = struct { hash: u32 = 0, cp: u32 = 0, index: u16 = 0, weight: i16 = 0, stretch_q: i16 = 0, style: i8 = 0 };
var resolve_cache: [8192]ResolveEntry = @splat(.{});
var resolve_cache_victim: bool = false;
export fn if_font_resolve(chain: ?*const Chain, families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, codepoint: u32, out_index: ?*usize) callconv(.c) c_int {
    const ch = chain orelse return abi.ERR_INVALID;
    const families = families_css orelse return abi.ERR_INVALID;
    const o = out_index orelse return abi.ERR_INVALID;
    var h: u64 = 1469598103934665603;
    var q: [*]const u8 = families;
    while (q[0] != 0) : (q += 1) h = (h ^ q[0]) *% 1099511628211;
    const stretch_q: i32 = @intFromFloat(stretch_percent * 4.0 + 0.5);
    h = (h ^ @as(u64, @intCast(@intFromPtr(ch))) *% 1099511628211) | 1;
    const base: usize = @intCast(((h ^ @as(u64, codepoint) *% 1099511628211 ^ @as(u64, @bitCast(@as(i64, weight))) ^ @as(u64, @bitCast(@as(i64, style))) *% 31 ^ @as(u64, @bitCast(@as(i64, stretch_q))) *% 131) & 4095) * 2);
    const h32: u32 = @truncate(h ^ (h >> 32));
    for (0..2) |way| {
        const entry = &resolve_cache[base + way];
        if (entry.hash == h32 and h32 != 0 and entry.cp == codepoint and entry.weight == weight and entry.style == style and entry.stretch_q == stretch_q and entry.index < if_font_chain_count(ch)) {
            o.* = entry.index;
            return abi.OK;
        }
    }
    const rc = resolveUncached(chain, families_css, weight, style, stretch_percent, codepoint, out_index);
    if (rc == abi.OK and weight >= -32768 and weight <= 32767 and style >= -128 and style <= 127 and stretch_q >= -32768 and stretch_q <= 32767 and o.* <= 0xFFFF and h32 != 0) {
        var slot = base;
        if (resolve_cache[base].hash == h32 and resolve_cache[base].cp == codepoint and resolve_cache[base].weight == weight and resolve_cache[base].style == style and resolve_cache[base].stretch_q == stretch_q) {
            slot = base;
        } else if (resolve_cache[base + 1].hash == h32 and resolve_cache[base + 1].cp == codepoint and resolve_cache[base + 1].weight == weight and resolve_cache[base + 1].style == style and resolve_cache[base + 1].stretch_q == stretch_q) {
            slot = base + 1;
        } else if (resolve_cache[base].hash == 0) {
            slot = base;
        } else if (resolve_cache[base + 1].hash == 0) {
            slot = base + 1;
        } else {
            resolve_cache_victim = !resolve_cache_victim;
            slot = base + @as(usize, if (resolve_cache_victim) 1 else 0);
        }
        resolve_cache[slot] = .{ .hash = h32, .cp = codepoint, .weight = @intCast(weight), .style = @intCast(style), .stretch_q = @intCast(stretch_q), .index = @intCast(o.*) };
    }
    return rc;
}
fn isGenericFamilyName(family: []const u8) bool {
    const names = [_][]const u8{ "serif", "sans-serif", "monospace", "cursive", "fantasy", "system-ui", "-apple-system", "blinkmacsystemfont", "ui-serif", "ui-sans-serif", "ui-monospace", "ui-rounded", "emoji", "math" };
    for (names) |name| if (eqCiText(family, name)) return true;
    return false;
}
fn resolveUncached(chain: ?*const Chain, families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, codepoint: u32, out_index: ?*usize) c_int {
    const ch = chain orelse return abi.ERR_INVALID;
    const families = families_css orelse return abi.ERR_INVALID;
    const o = out_index orelse return abi.ERR_INVALID;
    const count = if_font_chain_count(ch);
    if (count == 0) return abi.ERR_NOT_FOUND;
    const wanted_weight: i32 = if (weight <= 0) 400 else @min(weight, 1000);
    const whole = families[0..c.strlen(families)];
    var family_pos: usize = 0;
    while (family_pos <= whole.len) {
        var end = family_pos;
        var quote: u8 = 0;
        while (end < whole.len) {
            const ch2 = whole[end];
            if (quote != 0) {
                if (ch2 == quote) quote = 0;
            } else if (ch2 == '"' or ch2 == '\'') {
                quote = ch2;
            } else if (ch2 == ',') break;
            end += 1;
        }
        const family = trimText(whole[family_pos..end]);
        if (family.len > 0) {
            const family_is_generic = isGenericFamilyName(family);
            {
                var best_index: [3]?usize = .{ null, null, null };
                var best_stretch: [3]f32 = .{ 1e30, 1e30, 1e30 };
                var best_style: [3]i64 = .{ 1 << 40, 1 << 40, 1 << 40 };
                var best_weight: [3]i64 = .{ 1 << 40, 1 << 40, 1 << 40 };
                var best_current: [3]f32 = .{ 1e30, 1e30, 1e30 };
                for (0..count) |i| {
                    const font = if_font_chain_font(ch, i) orelse continue;
                    if (!faceAllowsCodepoint(font, codepoint)) continue;
                    const font_family_ptr = if (font.face_family) |alias| alias else if_font_family_name(font);
                    const font_family = if (font_family_ptr) |p| p[0..c.strlen(p)] else "";
                    var font_tier: u32 = if (eqCiText(family, font_family)) 0 else if (genericFamilyMatch(family, font_family)) 1 else if (font_family.len > 0 and (containsCi(font_family, family) or containsCi(family, font_family))) 2 else 3;
                    if (font_tier > 0 and family_is_generic and (codepoint >= 0x1F000 or codepoint == 0xFE0F or codepoint == 0x20E3) and if_font_has_color(font)) font_tier = 0;
                    if (font_tier >= 3) continue;
                    if (codepoint != 0 and !if_font_has_glyph(font, codepoint)) continue;
                    var stretch_dist: f32 = 0;
                    if (stretch_percent > 0 and font.face_stretch_min > 0) {
                        if (stretch_percent < font.face_stretch_min) stretch_dist = font.face_stretch_min - stretch_percent;
                        if (stretch_percent > font.face_stretch_max) stretch_dist = stretch_percent - font.face_stretch_max;
                    } else if (stretch_percent > 0) {
                        var lo: f32 = 0;
                        var hi: f32 = 0;
                        if (fvarAxisRange(font, "wdth", &lo, &hi)) {
                            if (stretch_percent < lo) stretch_dist = lo - stretch_percent;
                            if (stretch_percent > hi) stretch_dist = stretch_percent - hi;
                        } else {
                            stretch_dist = @abs(fontWidthPercent(font) - stretch_percent);
                        }
                    }
                    const is_italic = if (font.face_style >= 0) font.face_style == 1 else (font.fs_selection & 1) != 0 or (font.mac_style & 2) != 0;
                    const is_oblique = if (font.face_style >= 0) font.face_style == 2 else (font.fs_selection & 0x200) != 0;
                    const s_rank = styleRank(style, is_italic, is_oblique);
                    var effective_weight: i32 = @intCast(font.weight_class);
                    if (font.face_weight_min > 0) {
                        effective_weight = @min(@max(wanted_weight, font.face_weight_min), font.face_weight_max);
                    }
                    var w_lo: f32 = 0;
                    var w_hi: f32 = 0;
                    if (fvarAxisRange(font, "wght", &w_lo, &w_hi)) {
                        const clamped = @min(@max(@as(f32, @floatFromInt(wanted_weight)), w_lo), w_hi);
                        effective_weight = @intFromFloat(@round(clamped));
                    }
                    var current_wght: f32 = @floatFromInt(effective_weight);
                    _ = currentAxisValue(font, "wght", &current_wght);
                    const current_dist = @abs(current_wght - @as(f32, @floatFromInt(wanted_weight)));
                    const w_rank = weightRank(wanted_weight, effective_weight);
                    const better = best_index[font_tier] == null or stretch_dist < best_stretch[font_tier] - 0.001 or (@abs(stretch_dist - best_stretch[font_tier]) <= 0.001 and (s_rank < best_style[font_tier] or (s_rank == best_style[font_tier] and (w_rank < best_weight[font_tier] or (w_rank == best_weight[font_tier] and current_dist < best_current[font_tier] - 0.5)))));
                    if (better) {
                        best_index[font_tier] = i;
                        best_stretch[font_tier] = stretch_dist;
                        best_style[font_tier] = s_rank;
                        best_weight[font_tier] = w_rank;
                        best_current[font_tier] = current_dist;
                    }
                }
                for (0..3) |tier| {
                    if (best_index[tier]) |idx| {
                        o.* = idx;
                        return abi.OK;
                    }
                }
            }
        }
        if (end >= whole.len) break;
        family_pos = end + 1;
    }
    if (codepoint != 0) {
        var font_index: usize = 0;
        var glyph: u32 = 0;
        if (if_font_chain_lookup(ch, codepoint, &font_index, &glyph) == abi.OK) {
            o.* = font_index;
            return abi.OK;
        }
    }
    o.* = 0;
    return abi.OK;
}
fn hintPush(st: *HintState, v: i32) void {
    if (st.stack == null or st.sp >= st.stack_cap) {
        st.failed = true;
        return;
    }
    st.stack.?[st.sp] = v;
    st.sp += 1;
}
fn hintPop(st: *HintState) i32 {
    if (st.sp == 0) {
        st.failed = true;
        return 0;
    }
    st.sp -= 1;
    return st.stack.?[st.sp];
}
fn hintPoint(st: *HintState, zone: c_int, index: i32) ?*HintPoint {
    if (index < 0) return null;
    const idx: usize = @intCast(index);
    if (zone == 0) {
        if (st.twilight == null or idx >= st.twilight_count) return null;
        return &st.twilight.?[idx];
    }
    if (st.glyph == null or idx >= st.glyph_count) return null;
    return &st.glyph.?[idx];
}
fn hintRound(st: *HintState, v: i32) i32 {
    const x: f64 = @floatFromInt(v);
    const result: f64 = switch (st.round_mode) {
        0 => x,
        1 => @floor(x / 64.0 + 0.5) * 64.0,
        2 => @floor(x / 64.0) * 64.0 + 32.0,
        3 => @floor(x / 32.0 + 0.5) * 32.0,
        4 => @floor(x / 64.0) * 64.0,
        5 => @ceil(x / 64.0) * 64.0,
        6, 7 => blk: {
            const period = if (st.super_period == 0) 64.0 else st.super_period;
            const shifted = x - st.super_phase;
            const base = @floor(shifted / period) * period;
            const frac = shifted - base;
            break :blk base + st.super_phase + if (frac >= st.super_threshold) period else 0;
        },
        else => x,
    };
    return @intFromFloat(result);
}
fn hintProject(st: *HintState, x: i32, y: i32, dual: bool) i32 {
    const px = if (dual) st.dual_x else st.proj_x;
    const py = if (dual) st.dual_y else st.proj_y;
    return @intFromFloat(@round(@as(f64, @floatFromInt(x)) * px + @as(f64, @floatFromInt(y)) * py));
}
fn hintMovePoint(st: *HintState, zone: c_int, index: i32, distance: i32, touch: bool) void {
    const point = hintPoint(st, zone, index) orelse {
        st.failed = true;
        return;
    };
    const denom = st.free_x * st.proj_x + st.free_y * st.proj_y;
    if (@abs(denom) < 0.000001) return;
    const scale = @as(f64, @floatFromInt(distance)) / denom;
    point.x += @intFromFloat(@round(st.free_x * scale));
    point.y += @intFromFloat(@round(st.free_y * scale));
    if (touch) {
        if (@abs(st.free_x) > 0.000001) point.touched_x = true;
        if (@abs(st.free_y) > 0.000001) point.touched_y = true;
    }
}
fn hintSetVectorToLine(st: *HintState, zone_a: c_int, point_a: i32, zone_b: c_int, point_b: i32, freedom: bool, perpendicular: bool, original: bool) void {
    const a = hintPoint(st, zone_a, point_a) orelse {
        st.failed = true;
        return;
    };
    const b = hintPoint(st, zone_b, point_b) orelse {
        st.failed = true;
        return;
    };
    var dx: f64 = @floatFromInt((if (original) b.ox else b.x) - (if (original) a.ox else a.x));
    var dy: f64 = @floatFromInt((if (original) b.oy else b.y) - (if (original) a.oy else a.y));
    if (perpendicular) {
        const tmp = dx;
        dx = -dy;
        dy = tmp;
    }
    const len = @sqrt(dx * dx + dy * dy);
    if (len < 0.000001) return;
    dx /= len;
    dy /= len;
    if (freedom) {
        st.free_x = dx;
        st.free_y = dy;
    } else {
        st.proj_x = dx;
        st.proj_y = dy;
        st.dual_x = dx;
        st.dual_y = dy;
    }
}
fn hintInstrEnd(font: *const Font, pc_in: usize, end: usize) usize {
    var pc = pc_in;
    if (pc >= end) return end;
    const op = rd8(font, pc);
    pc += 1;
    switch (op) {
        0x40 => {
            const n: usize = if (pc < end) rd8(font, pc) else 0;
            pc += 1 + n;
        },
        0x41 => {
            const n: usize = if (pc < end) rd8(font, pc) else 0;
            pc += 1 + n * 2;
        },
        0xB0...0xB7 => pc += op - 0xB0 + 1,
        0xB8...0xBF => pc += (op - 0xB8 + 1) * 2,
        else => {},
    }
    return @min(pc, end);
}
fn hintSkipBlock(font: *const Font, start: usize, end: usize, stop_at_else: bool) usize {
    var pc = start;
    var depth: i32 = 0;
    while (pc < end) {
        const op = rd8(font, pc);
        const next = hintInstrEnd(font, pc, end);
        switch (op) {
            0x58, 0x2C, 0x89 => depth += 1,
            0x1B => {
                if (depth == 0 and stop_at_else) return next;
            },
            0x59, 0x2D => {
                if (depth == 0) return next;
                depth -= 1;
            },
            else => {},
        }
        pc = next;
    }
    return end;
}
fn hintExec(st: *HintState, start: usize, length: usize, depth: usize) void {
    if (depth > 64 or st.failed) return;
    const font = st.font;
    const end = start + length;
    var pc = start;
    var steps: usize = 0;
    while (pc < end and !st.failed) {
        steps += 1;
        if (steps > 1000000) {
            st.failed = true;
            return;
        }
        const op = rd8(font, pc);
        pc += 1;
        switch (op) {
            0x00 => {
                st.proj_x = 0;
                st.proj_y = 1;
                st.dual_x = 0;
                st.dual_y = 1;
                st.free_x = 0;
                st.free_y = 1;
            },
            0x01 => {
                st.proj_x = 1;
                st.proj_y = 0;
                st.dual_x = 1;
                st.dual_y = 0;
                st.free_x = 1;
                st.free_y = 0;
            },
            0x02 => {
                st.proj_x = 0;
                st.proj_y = 1;
                st.dual_x = 0;
                st.dual_y = 1;
            },
            0x03 => {
                st.proj_x = 1;
                st.proj_y = 0;
                st.dual_x = 1;
                st.dual_y = 0;
            },
            0x04 => {
                st.free_x = 0;
                st.free_y = 1;
            },
            0x05 => {
                st.free_x = 1;
                st.free_y = 0;
            },
            0x06, 0x07 => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintSetVectorToLine(st, st.zp1, a, st.zp2, b, false, op == 0x07, false);
            },
            0x08, 0x09 => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintSetVectorToLine(st, st.zp1, a, st.zp2, b, true, op == 0x09, false);
            },
            0x0A, 0x0B => {
                const y = hintPop(st);
                const x = hintPop(st);
                const len = @sqrt(@as(f64, @floatFromInt(x * x + y * y)));
                if (len > 0) {
                    if (op == 0x0A) {
                        st.proj_x = @as(f64, @floatFromInt(x)) / len;
                        st.proj_y = @as(f64, @floatFromInt(y)) / len;
                        st.dual_x = st.proj_x;
                        st.dual_y = st.proj_y;
                    } else {
                        st.free_x = @as(f64, @floatFromInt(x)) / len;
                        st.free_y = @as(f64, @floatFromInt(y)) / len;
                    }
                }
            },
            0x0C => {
                hintPush(st, @intFromFloat(st.proj_x * 16384));
                hintPush(st, @intFromFloat(st.proj_y * 16384));
            },
            0x0D => {
                hintPush(st, @intFromFloat(st.free_x * 16384));
                hintPush(st, @intFromFloat(st.free_y * 16384));
            },
            0x0E => {
                st.free_x = st.proj_x;
                st.free_y = st.proj_y;
            },
            0x0F => {
                const b1 = hintPop(st);
                const b0 = hintPop(st);
                const a1 = hintPop(st);
                const a0 = hintPop(st);
                const p = hintPop(st);
                const pa0 = hintPoint(st, st.zp0, a0) orelse continue;
                const pa1 = hintPoint(st, st.zp0, a1) orelse continue;
                const pb0 = hintPoint(st, st.zp1, b0) orelse continue;
                const pb1 = hintPoint(st, st.zp1, b1) orelse continue;
                const target = hintPoint(st, st.zp2, p) orelse continue;
                const d1x: f64 = @floatFromInt(pa1.x - pa0.x);
                const d1y: f64 = @floatFromInt(pa1.y - pa0.y);
                const d2x: f64 = @floatFromInt(pb1.x - pb0.x);
                const d2y: f64 = @floatFromInt(pb1.y - pb0.y);
                const denom = d1x * d2y - d1y * d2x;
                if (@abs(denom) > 0.000001) {
                    const t = ((@as(f64, @floatFromInt(pb0.x - pa0.x)) * d2y - @as(f64, @floatFromInt(pb0.y - pa0.y)) * d2x) / denom);
                    target.x = pa0.x + @as(i32, @intFromFloat(@round(d1x * t)));
                    target.y = pa0.y + @as(i32, @intFromFloat(@round(d1y * t)));
                } else {
                    target.x = @divTrunc(pa0.x + pb0.x, 2);
                    target.y = @divTrunc(pa0.y + pb0.y, 2);
                }
                target.touched_x = true;
                target.touched_y = true;
            },
            0x10 => st.rp0 = hintPop(st),
            0x11 => st.rp1 = hintPop(st),
            0x12 => st.rp2 = hintPop(st),
            0x13 => st.zp0 = hintPop(st),
            0x14 => st.zp1 = hintPop(st),
            0x15 => st.zp2 = hintPop(st),
            0x16 => {
                const z = hintPop(st);
                st.zp0 = z;
                st.zp1 = z;
                st.zp2 = z;
            },
            0x17 => st.loop_count = @max(1, hintPop(st)),
            0x18 => st.round_mode = 1,
            0x19 => st.round_mode = 2,
            0x1A => st.min_distance = hintPop(st),
            0x1B => {
                pc = hintSkipBlock(font, pc, end, false);
            },
            0x1C => {
                const offset = hintPop(st);
                const target: i64 = @as(i64, @intCast(pc)) + offset - 1;
                if (target < @as(i64, @intCast(start)) or target > @as(i64, @intCast(end))) {
                    st.failed = true;
                    return;
                }
                pc = @intCast(target);
            },
            0x1D => st.cvt_cut_in = hintPop(st),
            0x1E => st.single_width_cut_in = hintPop(st),
            0x1F => st.single_width = hintPop(st),
            0x20 => {
                const v = hintPop(st);
                hintPush(st, v);
                hintPush(st, v);
            },
            0x21 => _ = hintPop(st),
            0x22 => st.sp = 0,
            0x23 => {
                const a = hintPop(st);
                const b = hintPop(st);
                hintPush(st, a);
                hintPush(st, b);
            },
            0x24 => hintPush(st, @intCast(st.sp)),
            0x25 => {
                const index = hintPop(st);
                if (index < 1 or index > @as(i32, @intCast(st.sp))) {
                    st.failed = true;
                } else hintPush(st, st.stack.?[st.sp - @as(usize, @intCast(index))]);
            },
            0x26 => {
                const index = hintPop(st);
                if (index < 1 or index > @as(i32, @intCast(st.sp))) {
                    st.failed = true;
                } else {
                    const pos = st.sp - @as(usize, @intCast(index));
                    const v = st.stack.?[pos];
                    var i = pos;
                    while (i + 1 < st.sp) : (i += 1) st.stack.?[i] = st.stack.?[i + 1];
                    st.stack.?[st.sp - 1] = v;
                }
            },
            0x27 => {
                const b = hintPop(st);
                const a = hintPop(st);
                const pa = hintPoint(st, st.zp1, a) orelse continue;
                const pb = hintPoint(st, st.zp2, b) orelse continue;
                const dist = hintProject(st, pb.x, pb.y, false) - hintProject(st, pa.x, pa.y, false);
                hintMovePoint(st, st.zp1, a, @divTrunc(dist, 2), true);
                hintMovePoint(st, st.zp2, b, -@divTrunc(dist, 2), true);
            },
            0x29 => {
                const p = hintPop(st);
                if (hintPoint(st, st.zp0, p)) |point| {
                    if (@abs(st.free_x) > 0.000001) point.touched_x = false;
                    if (@abs(st.free_y) > 0.000001) point.touched_y = false;
                }
            },
            0x2A => {
                const fn_id = hintPop(st);
                const count = hintPop(st);
                if (fn_id >= 0 and st.functions != null and fn_id < @as(i32, @intCast(st.function_count)) and st.functions.?[@intCast(fn_id)].present) {
                    const f = st.functions.?[@intCast(fn_id)];
                    var i: i32 = 0;
                    while (i < @min(count, 10000) and !st.failed) : (i += 1) hintExec(st, f.start, f.len, depth + 1);
                }
            },
            0x2B => {
                const fn_id = hintPop(st);
                if (fn_id >= 0 and st.functions != null and fn_id < @as(i32, @intCast(st.function_count)) and st.functions.?[@intCast(fn_id)].present) {
                    const f = st.functions.?[@intCast(fn_id)];
                    hintExec(st, f.start, f.len, depth + 1);
                }
            },
            0x2C, 0x89 => {
                const fn_id = hintPop(st);
                const body_start = pc;
                var scan = pc;
                var nest: i32 = 1;
                while (scan < end) {
                    const inner = rd8(font, scan);
                    scan = hintInstrEnd(font, scan, end);
                    if (inner == 0x2C or inner == 0x89) {
                        nest += 1;
                    } else if (inner == 0x2D) {
                        nest -= 1;
                        if (nest == 0) break;
                    }
                }
                const body_len = if (scan > body_start) scan - 1 - body_start else 0;
                if (op == 0x2C) {
                    if (fn_id >= 0 and st.functions != null and fn_id < @as(i32, @intCast(st.function_count))) {
                        st.functions.?[@intCast(fn_id)] = .{ .start = body_start, .len = body_len, .present = true };
                    }
                } else if (fn_id >= 0 and fn_id < 256) {
                    st.instructions[@intCast(fn_id)] = .{ .start = body_start, .len = body_len, .present = true };
                }
                pc = scan;
            },
            0x2D => return,
            0x2E, 0x2F => {
                const p = hintPop(st);
                const point = hintPoint(st, st.zp0, p) orelse continue;
                const current = hintProject(st, point.x, point.y, false);
                const target = if (op == 0x2F) hintRound(st, current) else current;
                hintMovePoint(st, st.zp0, p, target - current, true);
                st.rp0 = p;
                st.rp1 = p;
            },
            0x30, 0x31 => hintInterpolateUntouched(st, op == 0x31),
            0x32, 0x33 => {
                const ref = if (op == 0x32) st.rp1 else st.rp2;
                const ref_point = hintPoint(st, st.zp0, ref) orelse continue;
                const delta = hintProject(st, ref_point.x, ref_point.y, false) - hintProject(st, ref_point.ox, ref_point.oy, true);
                var i: i32 = 0;
                while (i < st.loop_count) : (i += 1) {
                    const p = hintPop(st);
                    hintMovePoint(st, st.zp2, p, delta, true);
                }
                st.loop_count = 1;
            },
            0x34, 0x35 => {
                const contour = hintPop(st);
                const ref = if (op == 0x34) st.rp1 else st.rp2;
                const ref_point = hintPoint(st, st.zp0, ref) orelse continue;
                const delta = hintProject(st, ref_point.x, ref_point.y, false) - hintProject(st, ref_point.ox, ref_point.oy, true);
                if (st.contour_ends != null and contour >= 0 and contour < @as(i32, @intCast(st.contour_count))) {
                    const cidx: usize = @intCast(contour);
                    const start_idx: usize = if (cidx == 0) 0 else st.contour_ends.?[cidx - 1] + 1;
                    const end_idx: usize = st.contour_ends.?[cidx];
                    var p = start_idx;
                    while (p <= end_idx) : (p += 1) hintMovePoint(st, 1, @intCast(p), delta, true);
                }
            },
            0x36, 0x37 => {
                const zone = hintPop(st);
                const ref = if (op == 0x36) st.rp1 else st.rp2;
                const ref_point = hintPoint(st, st.zp0, ref) orelse continue;
                const delta = hintProject(st, ref_point.x, ref_point.y, false) - hintProject(st, ref_point.ox, ref_point.oy, true);
                const count = if (zone == 0) st.twilight_count else st.glyph_count;
                for (0..count) |p| hintMovePoint(st, zone, @intCast(p), delta, true);
            },
            0x38 => {
                const amount = hintPop(st);
                var i: i32 = 0;
                while (i < st.loop_count) : (i += 1) {
                    const p = hintPop(st);
                    hintMovePoint(st, st.zp2, p, amount, true);
                }
                st.loop_count = 1;
            },
            0x39 => {
                const rp1_point = hintPoint(st, st.zp0, st.rp1) orelse continue;
                const rp2_point = hintPoint(st, st.zp0, st.rp2) orelse continue;
                const orig1 = hintProject(st, rp1_point.ox, rp1_point.oy, true);
                const orig2 = hintProject(st, rp2_point.ox, rp2_point.oy, true);
                const cur1 = hintProject(st, rp1_point.x, rp1_point.y, false);
                const cur2 = hintProject(st, rp2_point.x, rp2_point.y, false);
                var i: i32 = 0;
                while (i < st.loop_count) : (i += 1) {
                    const p = hintPop(st);
                    const point = hintPoint(st, st.zp2, p) orelse continue;
                    const orig = hintProject(st, point.ox, point.oy, true);
                    const current = hintProject(st, point.x, point.y, false);
                    var target: i32 = current;
                    if (orig2 != orig1) {
                        const ratio = @as(f64, @floatFromInt(orig - orig1)) / @as(f64, @floatFromInt(orig2 - orig1));
                        target = cur1 + @as(i32, @intFromFloat(@round(@as(f64, @floatFromInt(cur2 - cur1)) * ratio)));
                    }
                    hintMovePoint(st, st.zp2, p, target - current, true);
                }
                st.loop_count = 1;
            },
            0x3A, 0x3B => {
                const distance = hintPop(st);
                const p = hintPop(st);
                const ref = hintPoint(st, st.zp0, st.rp0) orelse continue;
                const point = hintPoint(st, st.zp1, p) orelse continue;
                const current = hintProject(st, point.x, point.y, false) - hintProject(st, ref.x, ref.y, false);
                hintMovePoint(st, st.zp1, p, distance - current, true);
                st.rp1 = st.rp0;
                st.rp2 = p;
                if (op == 0x3B) st.rp0 = p;
            },
            0x3C => {
                var i: i32 = 0;
                while (i < st.loop_count) : (i += 1) {
                    const p = hintPop(st);
                    const ref = hintPoint(st, st.zp0, st.rp0) orelse continue;
                    const point = hintPoint(st, st.zp1, p) orelse continue;
                    const dist = hintProject(st, point.x, point.y, false) - hintProject(st, ref.x, ref.y, false);
                    hintMovePoint(st, st.zp1, p, -dist, true);
                }
                st.loop_count = 1;
            },
            0x3D => st.round_mode = 3,
            0x3E, 0x3F => {
                const cvt_index = hintPop(st);
                const p = hintPop(st);
                var distance = hintCvtValue(st, cvt_index);
                const point = hintPoint(st, st.zp0, p) orelse continue;
                const current = hintProject(st, point.x, point.y, false);
                if (op == 0x3F) {
                    if (@abs(distance - current) > st.cvt_cut_in) distance = current;
                    distance = hintRound(st, distance);
                }
                hintMovePoint(st, st.zp0, p, distance - current, true);
                st.rp0 = p;
                st.rp1 = p;
            },
            0x40 => {
                if (pc >= end) {
                    st.failed = true;
                    return;
                }
                const n = rd8(font, pc);
                pc += 1;
                for (0..n) |_| {
                    if (pc >= end) break;
                    hintPush(st, @intCast(rd8(font, pc)));
                    pc += 1;
                }
            },
            0x41 => {
                if (pc >= end) {
                    st.failed = true;
                    return;
                }
                const n = rd8(font, pc);
                pc += 1;
                for (0..n) |_| {
                    if (pc + 2 > end) break;
                    hintPush(st, rdi16(font, pc));
                    pc += 2;
                }
            },
            0x42 => {
                const value = hintPop(st);
                const index = hintPop(st);
                if (font.hint_storage) |storage| {
                    if (index >= 0 and index < @as(i32, @intCast(font.hint_storage_count))) storage[@intCast(index)] = value;
                }
            },
            0x43 => {
                const index = hintPop(st);
                var value: i32 = 0;
                if (font.hint_storage) |storage| {
                    if (index >= 0 and index < @as(i32, @intCast(font.hint_storage_count))) value = storage[@intCast(index)];
                }
                hintPush(st, value);
            },
            0x44 => {
                const value = hintPop(st);
                const index = hintPop(st);
                hintSetCvt(st, index, value);
            },
            0x45 => hintPush(st, hintCvtValue(st, hintPop(st))),
            0x46, 0x47 => {
                const p = hintPop(st);
                const point = hintPoint(st, st.zp2, p) orelse {
                    hintPush(st, 0);
                    continue;
                };
                if (op == 0x46) {
                    hintPush(st, hintProject(st, point.x, point.y, false));
                } else {
                    hintPush(st, hintProject(st, point.ox, point.oy, true));
                }
            },
            0x48 => {
                const value = hintPop(st);
                const p = hintPop(st);
                const point = hintPoint(st, st.zp2, p) orelse continue;
                const current = hintProject(st, point.x, point.y, false);
                hintMovePoint(st, st.zp2, p, value - current, true);
            },
            0x49, 0x4A => {
                const b = hintPop(st);
                const a = hintPop(st);
                const pa = hintPoint(st, st.zp0, a) orelse {
                    hintPush(st, 0);
                    continue;
                };
                const pb = hintPoint(st, st.zp1, b) orelse {
                    hintPush(st, 0);
                    continue;
                };
                if (op == 0x49) {
                    hintPush(st, hintProject(st, pb.x, pb.y, false) - hintProject(st, pa.x, pa.y, false));
                } else {
                    hintPush(st, hintProject(st, pb.ox, pb.oy, true) - hintProject(st, pa.ox, pa.oy, true));
                }
            },
            0x4B => hintPush(st, st.ppem),
            0x4C => hintPush(st, st.ppem),
            0x4D => st.auto_flip = true,
            0x4E => st.auto_flip = false,
            0x4F => _ = hintPop(st),
            0x50, 0x51, 0x52, 0x53, 0x54, 0x55 => {
                const b = hintPop(st);
                const a = hintPop(st);
                const result = switch (op) {
                    0x50 => a < b,
                    0x51 => a <= b,
                    0x52 => a > b,
                    0x53 => a >= b,
                    0x54 => a == b,
                    else => a != b,
                };
                hintPush(st, if (result) 1 else 0);
            },
            0x56 => hintPush(st, if (@mod(@divFloor(hintRound(st, hintPop(st)), 64), 2) != 0) 1 else 0),
            0x57 => hintPush(st, if (@mod(@divFloor(hintRound(st, hintPop(st)), 64), 2) == 0) 1 else 0),
            0x58 => {
                if (hintPop(st) == 0) pc = hintSkipBlock(font, pc, end, true);
            },
            0x59 => {},
            0x5A => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintPush(st, if (a != 0 and b != 0) 1 else 0);
            },
            0x5B => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintPush(st, if (a != 0 or b != 0) 1 else 0);
            },
            0x5C => hintPush(st, if (hintPop(st) == 0) 1 else 0),
            0x5D, 0x71, 0x72 => hintDelta(st, op, true),
            0x73, 0x74, 0x75 => hintDelta(st, op, false),
            0x5E => st.delta_base = hintPop(st),
            0x5F => st.delta_shift = hintPop(st),
            0x60 => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintPush(st, a + b);
            },
            0x61 => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintPush(st, a - b);
            },
            0x62 => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintPush(st, if (b == 0) 0 else @intCast(@divTrunc(@as(i64, a) * 64, b)));
            },
            0x63 => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintPush(st, @intCast(@divTrunc(@as(i64, a) * b, 64)));
            },
            0x64 => hintPush(st, @intCast(@abs(hintPop(st)))),
            0x65 => hintPush(st, -hintPop(st)),
            0x66 => hintPush(st, @divFloor(hintPop(st), 64) * 64),
            0x67 => {
                const v = hintPop(st);
                hintPush(st, -@divFloor(-v, 64) * 64);
            },
            0x68...0x6F => {
                const v = hintPop(st);
                const distance_type = op & 3;
                var value = v;
                if (distance_type == 1 and @abs(value - st.single_width) <= st.single_width_cut_in) {
                    value = if (value >= 0) st.single_width else -st.single_width;
                }
                if (op < 0x6C) value = hintRound(st, value);
                hintPush(st, value);
            },
            0x70 => {
                const value = hintPop(st);
                const index = hintPop(st);
                const scaled: i32 = @intFromFloat(@round(@as(f64, @floatFromInt(value)) * @as(f64, @floatFromInt(st.ppem)) / @as(f64, @floatFromInt(font.units_per_em)) * 64.0));
                hintSetCvt(st, index, scaled);
            },
            0x76, 0x77 => {
                const selector = hintPop(st);
                const period_code = (selector >> 6) & 3;
                const phase_code = (selector >> 4) & 3;
                const threshold_code = selector & 0xF;
                st.super_period = switch (period_code) {
                    0 => 32,
                    1 => 64,
                    2 => 128,
                    else => 64,
                };
                if (op == 0x77) st.super_period *= 0.70710678;
                st.super_phase = switch (phase_code) {
                    0 => 0,
                    1 => st.super_period / 4,
                    2 => st.super_period / 2,
                    else => st.super_period * 3 / 4,
                };
                st.super_threshold = if (threshold_code == 0) st.super_period / 2 else st.super_period * @as(f64, @floatFromInt(threshold_code)) / 16.0;
                st.round_mode = if (op == 0x76) 6 else 7;
            },
            0x78 => {
                const offset = hintPop(st);
                if (hintPop(st) != 0) {
                    const target: i64 = @as(i64, @intCast(pc)) + offset - 1;
                    if (target < @as(i64, @intCast(start)) or target > @as(i64, @intCast(end))) st.failed = true else pc = @intCast(target);
                }
            },
            0x79 => {
                const offset = hintPop(st);
                if (hintPop(st) == 0) {
                    const target: i64 = @as(i64, @intCast(pc)) + offset - 1;
                    if (target < @as(i64, @intCast(start)) or target > @as(i64, @intCast(end))) st.failed = true else pc = @intCast(target);
                }
            },
            0x7A => st.round_mode = 0,
            0x7C => st.round_mode = 5,
            0x7D => st.round_mode = 4,
            0x7E, 0x7F => _ = hintPop(st),
            0x80 => {
                var i: i32 = 0;
                while (i < st.loop_count) : (i += 1) {
                    const p = hintPop(st);
                    if (hintPoint(st, 1, p)) |point| {
                        point.y = -point.y;
                        point.oy = -point.oy;
                    }
                }
                st.loop_count = 1;
            },
            0x81, 0x82 => {
                const hi = hintPop(st);
                const lo = hintPop(st);
                var p = lo;
                while (p <= hi and p - lo < 100000) : (p += 1) {
                    if (hintPoint(st, 1, p)) |point| {
                        point.y = -point.y;
                        point.oy = -point.oy;
                    }
                }
            },
            0x85 => _ = hintPop(st),
            0x86, 0x87 => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintSetVectorToLine(st, st.zp1, a, st.zp2, b, false, op == 0x87, true);
                const dual_x = st.proj_x;
                const dual_y = st.proj_y;
                hintSetVectorToLine(st, st.zp1, a, st.zp2, b, false, op == 0x87, false);
                st.dual_x = dual_x;
                st.dual_y = dual_y;
            },
            0x88 => {
                const selector = hintPop(st);
                var value: i32 = 0;
                if (selector & 1 != 0) value |= 35;
                if (selector & 0x20 != 0) value |= 0x1000;
                hintPush(st, value);
            },
            0x8A => {
                const a = hintPop(st);
                const b = hintPop(st);
                const cc = hintPop(st);
                hintPush(st, b);
                hintPush(st, a);
                hintPush(st, cc);
            },
            0x8B => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintPush(st, @max(a, b));
            },
            0x8C => {
                const b = hintPop(st);
                const a = hintPop(st);
                hintPush(st, @min(a, b));
            },
            0x8D => _ = hintPop(st),
            0x8E => {
                const value = hintPop(st);
                const selector = hintPop(st);
                if (selector == 1) st.skip_glyph_instructions = (value & 1) != 0;
            },
            0x91 => {
                var axis_count: u32 = 0;
                if (font.fvar.present and font.fvar.len >= 16) axis_count = rd16(font, font.fvar.off + 8);
                var i: u32 = 0;
                while (i < axis_count) : (i += 1) {
                    const coord: f32 = varCoordAt(font, i);
                    const scaled = @round(@min(@max(coord, -2.0), 1.99994) * 16384.0);
                    hintPush(st, @intFromFloat(scaled));
                }
                hintPush(st, @intCast(axis_count));
            },
            0xB0...0xB7 => {
                const n = op - 0xB0 + 1;
                for (0..n) |_| {
                    if (pc >= end) break;
                    hintPush(st, @intCast(rd8(font, pc)));
                    pc += 1;
                }
            },
            0xB8...0xBF => {
                const n = op - 0xB8 + 1;
                for (0..n) |_| {
                    if (pc + 2 > end) break;
                    hintPush(st, rdi16(font, pc));
                    pc += 2;
                }
            },
            0xC0...0xDF => {
                const flags = op - 0xC0;
                var i: i32 = 0;
                while (i < st.loop_count) : (i += 1) {
                    const p = hintPop(st);
                    const ref = hintPoint(st, st.zp0, st.rp0) orelse continue;
                    const point = hintPoint(st, st.zp1, p) orelse continue;
                    var distance = hintProject(st, point.ox, point.oy, true) - hintProject(st, ref.ox, ref.oy, true);
                    const distance_type = flags & 3;
                    if (distance_type == 1 and @abs(distance - st.single_width) <= st.single_width_cut_in) {
                        distance = if (distance >= 0) st.single_width else -st.single_width;
                    }
                    if (flags & 4 != 0) distance = hintRound(st, distance);
                    if (flags & 8 != 0) {
                        if (distance >= 0 and distance < st.min_distance) distance = st.min_distance;
                        if (distance < 0 and distance > -st.min_distance) distance = -st.min_distance;
                    }
                    const current = hintProject(st, point.x, point.y, false) - hintProject(st, ref.x, ref.y, false);
                    hintMovePoint(st, st.zp1, p, distance - current, true);
                    st.rp1 = st.rp0;
                    st.rp2 = p;
                    if (flags & 16 != 0) st.rp0 = p;
                }
                st.loop_count = 1;
            },
            0xE0...0xFF => {
                const flags = op - 0xE0;
                const cvt_index = hintPop(st);
                var i: i32 = 0;
                while (i < st.loop_count) : (i += 1) {
                    const p = hintPop(st);
                    const ref = hintPoint(st, st.zp0, st.rp0) orelse continue;
                    const point = hintPoint(st, st.zp1, p) orelse continue;
                    var distance = hintCvtValue(st, cvt_index);
                    const original = hintProject(st, point.ox, point.oy, true) - hintProject(st, ref.ox, ref.oy, true);
                    if (@abs(distance - original) > st.cvt_cut_in) distance = original;
                    const distance_type = flags & 3;
                    if (distance_type == 1 and @abs(distance - st.single_width) <= st.single_width_cut_in) {
                        distance = if (distance >= 0) st.single_width else -st.single_width;
                    }
                    if (flags & 4 != 0) distance = hintRound(st, distance);
                    if (flags & 8 != 0) {
                        if (distance >= 0 and distance < st.min_distance) distance = st.min_distance;
                        if (distance < 0 and distance > -st.min_distance) distance = -st.min_distance;
                    }
                    if (st.auto_flip and ((original >= 0 and distance < 0) or (original < 0 and distance >= 0))) distance = -distance;
                    const current = hintProject(st, point.x, point.y, false) - hintProject(st, ref.x, ref.y, false);
                    hintMovePoint(st, st.zp1, p, distance - current, true);
                    st.rp1 = st.rp0;
                    st.rp2 = p;
                    if (flags & 16 != 0) st.rp0 = p;
                }
                st.loop_count = 1;
            },
            else => {
                if (st.instructions[op].present) {
                    const f = st.instructions[op];
                    hintExec(st, f.start, f.len, depth + 1);
                } else {
                    st.failed = true;
                    return;
                }
            },
        }
    }
}
fn hintCvtValue(st: *HintState, index: i32) i32 {
    const font = st.font;
    if (font.hint_cvt) |cvt| {
        if (index >= 0 and index < @as(i32, @intCast(font.hint_cvt_count))) return cvt[@intCast(index)];
    }
    return 0;
}
fn hintSetCvt(st: *HintState, index: i32, value: i32) void {
    const font = st.font;
    if (font.hint_cvt) |cvt| {
        if (index >= 0 and index < @as(i32, @intCast(font.hint_cvt_count))) cvt[@intCast(index)] = value;
    }
}
fn hintDelta(st: *HintState, op: u32, is_point: bool) void {
    const n = hintPop(st);
    const base_offset: i32 = switch (op) {
        0x5D, 0x73 => 0,
        0x71, 0x74 => 16,
        else => 32,
    };
    var i: i32 = 0;
    while (i < @min(n, 10000)) : (i += 1) {
        const arg = hintPop(st);
        const target = hintPop(st);
        const ppem = st.delta_base + base_offset + (arg >> 4);
        if (ppem != st.ppem) continue;
        const magnitude_code = arg & 0xF;
        const shift: u5 = @intCast(@min(@max(st.delta_shift, 0), 10));
        var magnitude: i32 = @as(i32, 1) << shift;
        if (magnitude_code < 8) {
            magnitude = -(@as(i32, 8 - magnitude_code) << shift) >> 3;
        } else {
            magnitude = (@as(i32, magnitude_code - 7) << shift) >> 3;
        }
        if (is_point) {
            hintMovePoint(st, st.zp0, target, magnitude, true);
        } else {
            hintSetCvt(st, target, hintCvtValue(st, target) + magnitude);
        }
    }
}
fn hintInterpolateUntouched(st: *HintState, x_axis: bool) void {
    if (st.glyph == null or st.contour_ends == null) return;
    const glyph = st.glyph.?;
    var contour_start: usize = 0;
    for (0..st.contour_count) |ci| {
        const contour_end: usize = st.contour_ends.?[ci];
        if (contour_end < contour_start or contour_end >= st.glyph_count) continue;
        const n = contour_end - contour_start + 1;
        var touched_count: usize = 0;
        for (0..n) |i| {
            const point = glyph[contour_start + i];
            if (if (x_axis) point.touched_x else point.touched_y) touched_count += 1;
        }
        if (touched_count == 0) {
            contour_start = contour_end + 1;
            continue;
        }
        if (touched_count == 1) {
            var delta: i32 = 0;
            for (0..n) |i| {
                const point = glyph[contour_start + i];
                if (if (x_axis) point.touched_x else point.touched_y) {
                    delta = if (x_axis) point.x - point.ox else point.y - point.oy;
                }
            }
            for (0..n) |i| {
                const point = &glyph[contour_start + i];
                if (!(if (x_axis) point.touched_x else point.touched_y)) {
                    if (x_axis) point.x += delta else point.y += delta;
                }
            }
            contour_start = contour_end + 1;
            continue;
        }
        for (0..n) |i| {
            const idx = contour_start + i;
            const point = &glyph[idx];
            if (if (x_axis) point.touched_x else point.touched_y) continue;
            var prev_idx = idx;
            var next_idx = idx;
            var steps: usize = 0;
            while (steps < n) : (steps += 1) {
                prev_idx = if (prev_idx == contour_start) contour_end else prev_idx - 1;
                const prev = glyph[prev_idx];
                if (if (x_axis) prev.touched_x else prev.touched_y) break;
            }
            steps = 0;
            while (steps < n) : (steps += 1) {
                next_idx = if (next_idx == contour_end) contour_start else next_idx + 1;
                const next = glyph[next_idx];
                if (if (x_axis) next.touched_x else next.touched_y) break;
            }
            const prev = glyph[prev_idx];
            const next = glyph[next_idx];
            const orig = if (x_axis) point.ox else point.oy;
            const orig_prev = if (x_axis) prev.ox else prev.oy;
            const orig_next = if (x_axis) next.ox else next.oy;
            const cur_prev = if (x_axis) prev.x else prev.y;
            const cur_next = if (x_axis) next.x else next.y;
            var value: i32 = orig;
            if (orig_next != orig_prev) {
                const ratio = @as(f64, @floatFromInt(orig - orig_prev)) / @as(f64, @floatFromInt(orig_next - orig_prev));
                value = cur_prev + @as(i32, @intFromFloat(@round(@as(f64, @floatFromInt(cur_next - cur_prev)) * ratio)));
            } else {
                value = orig + (cur_prev - orig_prev);
            }
            if (x_axis) point.x = value else point.y = value;
        }
        contour_start = contour_end + 1;
    }
}
fn maxpField(f: *const Font, index: usize, fallback: u32) u32 {
    if (!f.maxp.present or f.maxp.len < 6 + index * 2 + 2) return fallback;
    return rd16(f, f.maxp.off + 6 + index * 2);
}
fn hintTemplate(font: *Font, ppem: u32) ?*HintState {
    if (font.hint_state == null) {
        const raw = c.calloc(1, @sizeOf(HintState)) orelse return null;
        const st: *HintState = @ptrCast(@alignCast(raw));
        st.* = .{ .font = font, .ppem = @intCast(ppem) };
        const stack_cap = @min(@max(maxpField(font, 9, 1024), 256), 8192);
        const stack_raw = c.calloc(stack_cap, @sizeOf(i32)) orelse {
            c.free(raw);
            return null;
        };
        st.stack = @ptrCast(@alignCast(stack_raw));
        st.stack_cap = stack_cap;
        const twilight_count = @min(@max(maxpField(font, 5, 64), 16), 4096);
        const twilight_raw = c.calloc(twilight_count, @sizeOf(HintPoint)) orelse {
            c.free(stack_raw);
            c.free(raw);
            return null;
        };
        st.twilight = @ptrCast(@alignCast(twilight_raw));
        st.twilight_count = twilight_count;
        const function_count = @min(@max(maxpField(font, 7, 256), 256), 4096);
        const functions_raw = c.calloc(function_count, @sizeOf(HintFn)) orelse {
            c.free(twilight_raw);
            c.free(stack_raw);
            c.free(raw);
            return null;
        };
        st.functions = @ptrCast(@alignCast(functions_raw));
        st.function_count = function_count;
        font.hint_state = raw;
        const storage_count = @min(@max(maxpField(font, 6, 256), 64), 4096);
        const storage_raw = c.calloc(storage_count, @sizeOf(i32)) orelse return null;
        font.hint_storage = @ptrCast(@alignCast(storage_raw));
        font.hint_storage_count = storage_count;
    }
    const st: *HintState = @ptrCast(@alignCast(font.hint_state.?));
    if (font.hint_ppem == ppem and font.hint_fpgm_done) return st;
    const cvt_count: usize = if (font.cvt.present) font.cvt.len / 2 else 0;
    if (font.hint_cvt == null or font.hint_cvt_count != cvt_count) {
        c.free(@ptrCast(font.hint_cvt));
        font.hint_cvt = null;
        font.hint_cvt_count = cvt_count;
        if (cvt_count > 0) {
            const raw = c.calloc(cvt_count, @sizeOf(i32)) orelse return null;
            font.hint_cvt = @ptrCast(@alignCast(raw));
        }
    }
    const scale: f64 = @as(f64, @floatFromInt(ppem)) / @as(f64, @floatFromInt(font.units_per_em));
    for (0..cvt_count) |i| {
        const value = rdi16(font, font.cvt.off + i * 2);
        font.hint_cvt.?[i] = @intFromFloat(@round(@as(f64, @floatFromInt(value)) * scale * 64.0));
    }
    st.font = font;
    st.ppem = @intCast(ppem);
    st.sp = 0;
    st.failed = false;
    st.glyph = null;
    st.glyph_count = 0;
    if (!font.hint_fpgm_done) {
        if (font.fpgm.present) {
            hintExec(st, font.fpgm.off, font.fpgm.len, 0);
            if (st.failed) return null;
        }
        font.hint_fpgm_done = true;
    }
    const saved_functions = st.functions;
    const saved_function_count = st.function_count;
    const saved_instructions = st.instructions;
    const saved_stack = st.stack;
    const saved_stack_cap = st.stack_cap;
    const saved_twilight = st.twilight;
    const saved_twilight_count = st.twilight_count;
    st.* = .{ .font = font, .ppem = @intCast(ppem) };
    st.functions = saved_functions;
    st.function_count = saved_function_count;
    st.instructions = saved_instructions;
    st.stack = saved_stack;
    st.stack_cap = saved_stack_cap;
    st.twilight = saved_twilight;
    st.twilight_count = saved_twilight_count;
    if (font.prep.present) {
        hintExec(st, font.prep.off, font.prep.len, 0);
        if (st.failed) return null;
    }
    font.hint_ppem = ppem;
    return st;
}
fn gaspGridfit(f: *const Font, ppem: u32) bool {
    if (!f.gasp.present or f.gasp.len < 4) return true;
    const n_ranges = rd16(f, f.gasp.off + 2);
    var i: u32 = 0;
    while (i < n_ranges) : (i += 1) {
        const rec = f.gasp.off + 4 + @as(usize, i) * 4;
        if (rec + 4 > f.gasp.off + f.gasp.len) break;
        if (ppem <= rd16(f, rec)) return (rd16(f, rec + 2) & 1) != 0;
    }
    return true;
}
fn glyphInstructions(f: *const Font, glyph_id: u32, out_start: *usize, out_len: *usize, out_xmin: *i32) bool {
    const range = glyphOffset(f, glyph_id) orelse return false;
    const goff = range.start;
    if (goff + 10 > range.end or goff + 10 > f.len) return false;
    out_xmin.* = rdi16(f, goff + 2);
    const contours_signed = rdi16(f, goff);
    if (contours_signed > 0) {
        const contour_count: usize = @intCast(contours_signed);
        const pos = goff + 10 + contour_count * 2;
        if (pos + 2 > range.end) return false;
        const len = rd16(f, pos);
        if (pos + 2 + len > range.end) return false;
        out_start.* = pos + 2;
        out_len.* = len;
        return len > 0;
    }
    if (contours_signed < 0) {
        var pos = goff + 10;
        var more = true;
        var have_instructions = false;
        while (more) {
            if (pos + 4 > range.end) return false;
            const flags = rd16(f, pos);
            pos += 4;
            if ((flags & 0x0001) != 0) pos += 4 else pos += 2;
            if ((flags & 0x0008) != 0) {
                pos += 2;
            } else if ((flags & 0x0040) != 0) {
                pos += 4;
            } else if ((flags & 0x0080) != 0) {
                pos += 8;
            }
            if ((flags & 0x0100) != 0) have_instructions = true;
            more = (flags & 0x0020) != 0;
            if (pos > range.end) return false;
        }
        if (!have_instructions or pos + 2 > range.end) return false;
        const len = rd16(f, pos);
        if (pos + 2 + len > range.end) return false;
        out_start.* = pos + 2;
        out_len.* = len;
        return len > 0;
    }
    return false;
}
fn hintedPoints(f: *Font, glyph_id: u32, size: f32, outline: *const Outline, out_xy: [*]f32, out_advance: *f32) bool {
    if (!f.glyf.present or !f.loca.present or outline.pts.len == 0) return false;
    const ppem: u32 = @max(1, @as(u32, @intFromFloat(@round(size))));
    if (!gaspGridfit(f, ppem)) return false;
    var instr_start: usize = 0;
    var instr_len: usize = 0;
    var xmin: i32 = 0;
    const have_instructions = glyphInstructions(f, glyph_id, &instr_start, &instr_len, &xmin);
    const template = hintTemplate(f, ppem) orelse return false;
    if (template.skip_glyph_instructions) return false;
    const total_points = outline.pts.len + 4;
    const raw = c.calloc(total_points, @sizeOf(HintPoint)) orelse return false;
    defer c.free(raw);
    const points: [*]HintPoint = @ptrCast(@alignCast(raw));
    const scale64: f64 = @as(f64, @floatFromInt(ppem)) / @as(f64, @floatFromInt(f.units_per_em));
    for (0..outline.pts.len) |i| {
        const p = outline.pts.at(i);
        const x: i32 = @intFromFloat(@round(@as(f64, p.x) * scale64 * 64.0));
        const y: i32 = @intFromFloat(@round(@as(f64, p.y) * scale64 * 64.0));
        points[i] = .{ .ox = x, .oy = y, .x = x, .y = y };
    }
    const adv = advanceUnits(f, glyph_id);
    const left_x: i32 = @intFromFloat(@round(@as(f64, @floatFromInt(xmin - adv.lsb)) * scale64 * 64.0));
    const right_x = left_x + @as(i32, @intFromFloat(@round(@as(f64, @floatFromInt(adv.adv)) * scale64 * 64.0)));
    points[outline.pts.len] = .{ .ox = left_x, .oy = 0, .x = left_x, .y = 0 };
    points[outline.pts.len + 1] = .{ .ox = right_x, .oy = 0, .x = right_x, .y = 0 };
    points[outline.pts.len + 2] = .{};
    points[outline.pts.len + 3] = .{};
    var ends_buf: [4096]u32 = undefined;
    if (outline.ends.len > ends_buf.len) return false;
    for (0..outline.ends.len) |i| ends_buf[i] = outline.ends.at(i);
    var st = template.*;
    st.sp = 0;
    st.failed = false;
    st.glyph = points;
    st.glyph_count = total_points;
    st.contour_ends = &ends_buf;
    st.contour_count = outline.ends.len;
    st.zp0 = 1;
    st.zp1 = 1;
    st.zp2 = 1;
    st.rp0 = 0;
    st.rp1 = 0;
    st.rp2 = 0;
    st.loop_count = 1;
    if (st.twilight) |twilight| {
        for (0..st.twilight_count) |i| twilight[i] = .{};
    }
    if (have_instructions) {
        hintExec(&st, instr_start, instr_len, 0);
        if (st.failed) return false;
    }
    for (0..outline.pts.len) |i| {
        out_xy[i * 2] = @as(f32, @floatFromInt(points[i].x)) / 64.0;
        out_xy[i * 2 + 1] = @as(f32, @floatFromInt(points[i].y)) / 64.0;
    }
    out_advance.* = @as(f32, @floatFromInt(points[outline.pts.len + 1].x - points[outline.pts.len].x)) / 64.0;
    return true;
}
export fn if_font_has_hinting(font: ?*const Font) callconv(.c) bool {
    const f = font orelse return false;
    return f.fpgm.present or f.prep.present or f.cvt.present;
}
export fn if_font_hint_glyph(font: ?*Font, glyph_id: u32, size: f32, points_xy: ?[*]f32, on_curve: ?[*]u8, contour_ends: ?[*]u32, point_cap: usize, contour_cap: usize, out_points: ?*usize, out_contours: ?*usize, out_hinted: ?*bool) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const points_ptr = out_points orelse return abi.ERR_INVALID;
    const contours_ptr = out_contours orelse return abi.ERR_INVALID;
    points_ptr.* = 0;
    contours_ptr.* = 0;
    if (out_hinted) |o| o.* = false;
    if (!(size > 0) or size > 4096 or glyph_id >= f.num_glyphs) return abi.ERR_INVALID;
    var outline = Outline{};
    defer outline.deinit();
    if (!glyphOutline(f, glyph_id, &outline)) return abi.ERR_PARSE;
    if (outline.pts.len > point_cap and points_xy != null) return abi.ERR_INVALID;
    if (outline.ends.len > contour_cap and contour_ends != null) return abi.ERR_INVALID;
    const scale = size / @as(f32, @floatFromInt(f.units_per_em));
    var hinted = false;
    var hinted_advance: f32 = 0;
    var hinted_xy: ?[*]f32 = null;
    defer c.free(@ptrCast(hinted_xy));
    if (outline.pts.len > 0) {
        const raw = c.calloc(outline.pts.len * 2, @sizeOf(f32)) orelse return abi.ERR_OOM;
        hinted_xy = @ptrCast(@alignCast(raw));
        hinted = hintedPoints(f, glyph_id, size, &outline, hinted_xy.?, &hinted_advance);
    }
    for (0..outline.pts.len) |i| {
        const p = outline.pts.at(i);
        var x = p.x * scale;
        var y = p.y * scale;
        if (hinted and hinted_xy != null) {
            x = hinted_xy.?[i * 2];
            y = hinted_xy.?[i * 2 + 1];
        }
        if (points_xy) |arr| {
            arr[i * 2] = x;
            arr[i * 2 + 1] = y;
        }
        if (on_curve) |arr| arr[i] = if (p.on) 1 else 0;
    }
    if (contour_ends) |arr| for (0..outline.ends.len) |i| {
        arr[i] = outline.ends.at(i);
    };
    points_ptr.* = outline.pts.len;
    contours_ptr.* = outline.ends.len;
    if (out_hinted) |o| o.* = hinted;
    return abi.OK;
}

extern "c" fn sin(x: f64) f64;
extern "c" fn cos(x: f64) f64;
extern "c" fn tan(x: f64) f64;
extern "c" fn atan2(y: f64, x: f64) f64;
extern "c" fn sqrt(x: f64) f64;
extern "c" fn floor(x: f64) f64;
extern "c" fn ceil(x: f64) f64;
extern "c" fn fabs(x: f64) f64;

const PaintOp = extern struct {
    kind: c_int,
    glyph_id: u32,
    color: u32,
    alpha: f32,
    mode: c_int,
    extend: c_int,
    matrix: [6]f32,
    values: [8]f32,
};
const OP_FILL: c_int = 1;
const OP_GRADIENT: c_int = 2;
const OP_STOP: c_int = 3;
const OP_COMPOSITE_BEGIN: c_int = 4;
const OP_COMPOSITE_MID: c_int = 5;
const OP_COMPOSITE_END: c_int = 6;
const OP_CLIP: c_int = 7;

const ColrCtx = struct {
    f: *const Font,
    palette: usize,
    foreground: u32,
    coords: ?[*]const f32,
    coord_count: usize,
    ops: Vec(PaintOp) = .{},
    ops_buf: [16]PaintOp = undefined,
    visited: [128]usize = undefined,
    visited_len: usize = 0,
    failed: bool = false,
};
fn colrBase(f: *const Font) ?usize {
    if (!f.colr.present or f.colr.len < 34) return null;
    if (rd16(f, f.colr.off) != 1) return null;
    return f.colr.off;
}
fn colrCheck(f: *const Font, off: usize, n: usize) bool {
    const base = f.colr.off;
    return off >= base and off + n >= off and off + n <= base + f.colr.len;
}
fn rd24(f: *const Font, off: usize) u32 {
    if (off + 3 > f.len) return 0;
    return (@as(u32, f.data[off]) << 16) | (@as(u32, f.data[off + 1]) << 8) | f.data[off + 2];
}
fn f2dot14(f: *const Font, off: usize) f32 {
    return @as(f32, @floatFromInt(rdi16(f, off))) / 16384.0;
}
fn fixed1616(f: *const Font, off: usize) f32 {
    const v: i32 = @bitCast(rd32(f, off));
    return @as(f32, @floatFromInt(v)) / 65536.0;
}
fn varIndex(base: u32, offset: u32) u32 {
    if (base == 0xFFFFFFFF) return 0xFFFFFFFF;
    return base +% offset;
}
fn varDelta(ctx: *const ColrCtx, var_index: u32) f32 {
    const f = ctx.f;
    const base = colrBase(f) orelse return 0;
    if (var_index == 0xFFFFFFFF) return 0;
    const coords = ctx.coords orelse return 0;
    if (ctx.coord_count == 0) return 0;
    var outer: u32 = var_index >> 16;
    var inner: u32 = var_index & 0xFFFF;
    const map_off_rel = rd32(f, base + 26);
    if (map_off_rel != 0) {
        const map_off = base + map_off_rel;
        if (!colrCheck(f, map_off, 6)) return 0;
        const format = rd8(f, map_off);
        const entry_format = rd8(f, map_off + 1);
        const inner_bits: u5 = @intCast((entry_format & 0x0F) + 1);
        const entry_size: usize = ((entry_format >> 4) & 0x03) + 1;
        var rec: usize = 0;
        if (format == 0) {
            if (var_index >= rd16(f, map_off + 2)) return 0;
            rec = map_off + 4 + @as(usize, var_index) * entry_size;
        } else if (format == 1) {
            if (!colrCheck(f, map_off, 6)) return 0;
            if (var_index >= rd32(f, map_off + 2)) return 0;
            rec = map_off + 6 + @as(usize, var_index) * entry_size;
        } else {
            return 0;
        }
        if (!colrCheck(f, rec, entry_size)) return 0;
        var packed_val: u32 = 0;
        for (0..entry_size) |i| packed_val = (packed_val << 8) | rd8(f, rec + i);
        inner = packed_val & ((@as(u32, 1) << inner_bits) - 1);
        outer = packed_val >> inner_bits;
    }
    const store_rel = rd32(f, base + 30);
    if (store_rel == 0) return 0;
    const store = base + store_rel;
    if (!colrCheck(f, store, 8)) return 0;
    if (rd16(f, store) != 1) return 0;
    const region_list = store + rd32(f, store + 2);
    const data_count = rd16(f, store + 6);
    if (outer >= data_count) return 0;
    if (!colrCheck(f, region_list, 4)) return 0;
    const axis_count = rd16(f, region_list);
    const region_count = rd16(f, region_list + 2);
    const data_off = store + rd32(f, store + 8 + @as(usize, outer) * 4);
    if (!colrCheck(f, data_off, 6)) return 0;
    const item_count = rd16(f, data_off);
    const short_count = rd16(f, data_off + 2);
    const region_index_count = rd16(f, data_off + 4);
    if (short_count > region_index_count) return 0;
    if (inner >= item_count) return 0;
    const row_size = short_count * 2 + (region_index_count - short_count);
    const deltas = data_off + 6 + region_index_count * 2 + @as(usize, inner) * row_size;
    if (!colrCheck(f, deltas, row_size)) return 0;
    var total: f32 = 0;
    for (0..region_index_count) |ri| {
        const region_index = rd16(f, data_off + 6 + ri * 2);
        if (region_index >= region_count) continue;
        const region = region_list + 4 + @as(usize, region_index) * axis_count * 6;
        if (!colrCheck(f, region, axis_count * 6)) continue;
        var scalar: f32 = 1;
        for (0..axis_count) |axis| {
            const start = f2dot14(f, region + axis * 6);
            const peak = f2dot14(f, region + axis * 6 + 2);
            const end = f2dot14(f, region + axis * 6 + 4);
            const coord: f32 = if (axis < ctx.coord_count) coords[axis] else 0;
            if (peak == 0) continue;
            if (coord == peak) continue;
            if (coord < @min(start, end) or coord > @max(start, end)) {
                scalar = 0;
                break;
            }
            if (coord < peak) {
                scalar *= (coord - start) / (peak - start);
            } else {
                scalar *= (end - coord) / (end - peak);
            }
        }
        var delta: i32 = 0;
        if (ri < short_count) {
            delta = rdi16(f, deltas + ri * 2);
        } else {
            const b: i32 = @intCast(rd8(f, deltas + short_count * 2 + (ri - short_count)));
            delta = if (b >= 128) b - 256 else b;
        }
        total += scalar * @as(f32, @floatFromInt(delta));
    }
    return total;
}
fn varFword(ctx: *const ColrCtx, off: usize, var_index: u32) f32 {
    return @as(f32, @floatFromInt(rdi16(ctx.f, off))) + varDelta(ctx, var_index);
}
fn varUfword(ctx: *const ColrCtx, off: usize, var_index: u32) f32 {
    return @as(f32, @floatFromInt(rd16(ctx.f, off))) + varDelta(ctx, var_index);
}
fn varF2dot14(ctx: *const ColrCtx, off: usize, var_index: u32) f32 {
    return f2dot14(ctx.f, off) + varDelta(ctx, var_index) / 16384.0;
}
fn varFixed(ctx: *const ColrCtx, off: usize, var_index: u32) f32 {
    return fixed1616(ctx.f, off) + varDelta(ctx, var_index) / 65536.0;
}
fn paletteColor(ctx: *const ColrCtx, palette_index: u32) u32 {
    if (palette_index == 0xFFFF) return ctx.foreground;
    var color: u32 = 0x000000FF;
    _ = if_font_palette_color(ctx.f, ctx.palette, palette_index, &color);
    return color;
}
fn matMul(m: Mat, n: Mat) Mat {
    return .{
        .a = m.a * n.a + m.b * n.cc,
        .b = m.a * n.b + m.b * n.d,
        .cc = m.cc * n.a + m.d * n.cc,
        .d = m.cc * n.b + m.d * n.d,
        .dx = m.a * n.dx + m.b * n.dy + m.dx,
        .dy = m.cc * n.dx + m.d * n.dy + m.dy,
    };
}
fn matAbout(m: Mat, cx: f32, cy: f32) Mat {
    const to_center = Mat{ .dx = cx, .dy = cy };
    const from_center = Mat{ .dx = -cx, .dy = -cy };
    return matMul(to_center, matMul(m, from_center));
}
fn pushOp(ctx: *ColrCtx, op: PaintOp) void {
    if (ctx.ops.len >= 100000) {
        ctx.failed = true;
        return;
    }
    if (!ctx.ops.push(op)) ctx.failed = true;
}
fn blankOp(kind: c_int, mat: Mat) PaintOp {
    return .{
        .kind = kind,
        .glyph_id = 0,
        .color = 0,
        .alpha = 1,
        .mode = 0,
        .extend = 0,
        .matrix = .{ mat.a, mat.b, mat.cc, mat.d, mat.dx, mat.dy },
        .values = @splat(0),
    };
}
fn emitColorLine(ctx: *ColrCtx, line_off: usize, is_var: bool) bool {
    const f = ctx.f;
    if (!colrCheck(f, line_off, 3)) return false;
    const extend = rd8(f, line_off);
    const count = rd16(f, line_off + 1);
    if (count > 4096) return false;
    const stop_size: usize = if (is_var) 10 else 6;
    if (!colrCheck(f, line_off + 3, count * stop_size)) return false;
    for (0..count) |i| {
        const rec = line_off + 3 + i * stop_size;
        const var_base: u32 = if (is_var) rd32(f, rec + 6) else 0xFFFFFFFF;
        var op = blankOp(OP_STOP, .{});
        op.extend = @intCast(extend);
        op.values[0] = if (is_var) varF2dot14(ctx, rec, var_base) else f2dot14(f, rec);
        op.color = paletteColor(ctx, rd16(f, rec + 2));
        op.alpha = if (is_var) varF2dot14(ctx, rec + 4, varIndex(var_base, 1)) else f2dot14(f, rec + 4);
        pushOp(ctx, op);
    }
    return !ctx.failed;
}
fn emitFill(ctx: *ColrCtx, paint_off: usize, glyph_id: u32, mat: Mat, depth: usize) void {
    const f = ctx.f;
    if (depth > 64 or !colrCheck(f, paint_off, 1)) {
        ctx.failed = true;
        return;
    }
    const format = rd8(f, paint_off);
    switch (format) {
        2, 3 => {
            const is_var = format == 3;
            if (!colrCheck(f, paint_off, if (is_var) 9 else 5)) {
                ctx.failed = true;
                return;
            }
            var op = blankOp(OP_FILL, mat);
            op.glyph_id = glyph_id;
            op.color = paletteColor(ctx, rd16(f, paint_off + 1));
            op.alpha = if (is_var) varF2dot14(ctx, paint_off + 3, rd32(f, paint_off + 5)) else f2dot14(f, paint_off + 3);
            pushOp(ctx, op);
        },
        4, 5, 6, 7, 8, 9 => {
            const is_var = format % 2 == 1;
            if (!colrCheck(f, paint_off, 4)) {
                ctx.failed = true;
                return;
            }
            const line_off = paint_off + rd24(f, paint_off + 1);
            var op = blankOp(OP_GRADIENT, mat);
            op.glyph_id = glyph_id;
            op.mode = @intCast((format - 4) / 2);
            if (colrCheck(f, line_off, 1)) op.extend = @intCast(rd8(f, line_off));
            if (format == 4 or format == 5) {
                if (!colrCheck(f, paint_off, if (is_var) 20 else 16)) {
                    ctx.failed = true;
                    return;
                }
                const vb: u32 = if (is_var) rd32(f, paint_off + 16) else 0xFFFFFFFF;
                for (0..6) |i| {
                    op.values[i] = if (is_var) varFword(ctx, paint_off + 4 + i * 2, varIndex(vb, @intCast(i))) else @floatFromInt(rdi16(f, paint_off + 4 + i * 2));
                }
            } else if (format == 6 or format == 7) {
                if (!colrCheck(f, paint_off, if (is_var) 20 else 16)) {
                    ctx.failed = true;
                    return;
                }
                const vb: u32 = if (is_var) rd32(f, paint_off + 16) else 0xFFFFFFFF;
                op.values[0] = if (is_var) varFword(ctx, paint_off + 4, vb) else @floatFromInt(rdi16(f, paint_off + 4));
                op.values[1] = if (is_var) varFword(ctx, paint_off + 6, varIndex(vb, 1)) else @floatFromInt(rdi16(f, paint_off + 6));
                op.values[2] = if (is_var) varUfword(ctx, paint_off + 8, varIndex(vb, 2)) else @floatFromInt(rd16(f, paint_off + 8));
                op.values[3] = if (is_var) varFword(ctx, paint_off + 10, varIndex(vb, 3)) else @floatFromInt(rdi16(f, paint_off + 10));
                op.values[4] = if (is_var) varFword(ctx, paint_off + 12, varIndex(vb, 4)) else @floatFromInt(rdi16(f, paint_off + 12));
                op.values[5] = if (is_var) varUfword(ctx, paint_off + 14, varIndex(vb, 5)) else @floatFromInt(rd16(f, paint_off + 14));
            } else {
                if (!colrCheck(f, paint_off, if (is_var) 16 else 12)) {
                    ctx.failed = true;
                    return;
                }
                const vb: u32 = if (is_var) rd32(f, paint_off + 12) else 0xFFFFFFFF;
                op.values[0] = if (is_var) varFword(ctx, paint_off + 4, vb) else @floatFromInt(rdi16(f, paint_off + 4));
                op.values[1] = if (is_var) varFword(ctx, paint_off + 6, varIndex(vb, 1)) else @floatFromInt(rdi16(f, paint_off + 6));
                const start_angle = if (is_var) varF2dot14(ctx, paint_off + 8, varIndex(vb, 2)) else f2dot14(f, paint_off + 8);
                const end_angle = if (is_var) varF2dot14(ctx, paint_off + 10, varIndex(vb, 3)) else f2dot14(f, paint_off + 10);
                op.values[2] = (start_angle + 1) * 180;
                op.values[3] = (end_angle + 1) * 180;
            }
            pushOp(ctx, op);
            if (!emitColorLine(ctx, line_off, is_var)) ctx.failed = true;
        },
        else => ctx.failed = true,
    }
}
fn emitPaint(ctx: *ColrCtx, paint_off: usize, mat: Mat, depth: usize) void {
    const f = ctx.f;
    if (ctx.failed) return;
    if (depth > 64 or !colrCheck(f, paint_off, 1)) {
        ctx.failed = true;
        return;
    }
    for (ctx.visited[0..ctx.visited_len]) |v| {
        if (v == paint_off) {
            ctx.failed = true;
            return;
        }
    }
    if (ctx.visited_len >= ctx.visited.len) {
        ctx.failed = true;
        return;
    }
    ctx.visited[ctx.visited_len] = paint_off;
    ctx.visited_len += 1;
    defer ctx.visited_len -= 1;
    const base = colrBase(f).?;
    const format = rd8(f, paint_off);
    switch (format) {
        1 => {
            if (!colrCheck(f, paint_off, 6)) {
                ctx.failed = true;
                return;
            }
            const num_layers = rd8(f, paint_off + 1);
            const first = rd32(f, paint_off + 2);
            const layer_list_rel = rd32(f, base + 18);
            if (layer_list_rel == 0) {
                ctx.failed = true;
                return;
            }
            const layer_list = base + layer_list_rel;
            if (!colrCheck(f, layer_list, 4)) {
                ctx.failed = true;
                return;
            }
            const total = rd32(f, layer_list);
            if (first + num_layers > total) {
                ctx.failed = true;
                return;
            }
            for (0..num_layers) |i| {
                const rec = layer_list + 4 + (first + i) * 4;
                if (!colrCheck(f, rec, 4)) {
                    ctx.failed = true;
                    return;
                }
                emitPaint(ctx, layer_list + rd32(f, rec), mat, depth + 1);
            }
        },
        10 => {
            if (!colrCheck(f, paint_off, 6)) {
                ctx.failed = true;
                return;
            }
            const child = paint_off + rd24(f, paint_off + 1);
            const glyph_id = rd16(f, paint_off + 4);
            emitFill(ctx, child, glyph_id, mat, depth + 1);
        },
        11 => {
            if (!colrCheck(f, paint_off, 3)) {
                ctx.failed = true;
                return;
            }
            const glyph_id = rd16(f, paint_off + 1);
            const child = colrBaseGlyphPaint(f, glyph_id) orelse {
                ctx.failed = true;
                return;
            };
            emitPaint(ctx, child, mat, depth + 1);
        },
        12, 13 => {
            if (!colrCheck(f, paint_off, 7)) {
                ctx.failed = true;
                return;
            }
            const child = paint_off + rd24(f, paint_off + 1);
            const affine = paint_off + rd24(f, paint_off + 4);
            const is_var = format == 13;
            if (!colrCheck(f, affine, if (is_var) 28 else 24)) {
                ctx.failed = true;
                return;
            }
            const vb: u32 = if (is_var) rd32(f, affine + 24) else 0xFFFFFFFF;
            var m = Mat{};
            m.a = if (is_var) varFixed(ctx, affine, vb) else fixed1616(f, affine);
            m.b = if (is_var) varFixed(ctx, affine + 4, varIndex(vb, 1)) else fixed1616(f, affine + 4);
            m.cc = if (is_var) varFixed(ctx, affine + 8, varIndex(vb, 2)) else fixed1616(f, affine + 8);
            m.d = if (is_var) varFixed(ctx, affine + 12, varIndex(vb, 3)) else fixed1616(f, affine + 12);
            m.dx = if (is_var) varFixed(ctx, affine + 16, varIndex(vb, 4)) else fixed1616(f, affine + 16);
            m.dy = if (is_var) varFixed(ctx, affine + 20, varIndex(vb, 5)) else fixed1616(f, affine + 20);
            emitPaint(ctx, child, matMul(mat, m), depth + 1);
        },
        14, 15 => {
            const is_var = format == 15;
            if (!colrCheck(f, paint_off, if (is_var) 12 else 8)) {
                ctx.failed = true;
                return;
            }
            const vb: u32 = if (is_var) rd32(f, paint_off + 8) else 0xFFFFFFFF;
            const dx = if (is_var) varFword(ctx, paint_off + 4, vb) else @as(f32, @floatFromInt(rdi16(f, paint_off + 4)));
            const dy = if (is_var) varFword(ctx, paint_off + 6, varIndex(vb, 1)) else @as(f32, @floatFromInt(rdi16(f, paint_off + 6)));
            emitPaint(ctx, paint_off + rd24(f, paint_off + 1), matMul(mat, .{ .dx = dx, .dy = dy }), depth + 1);
        },
        16, 17, 18, 19, 20, 21, 22, 23 => {
            const is_var = format % 2 == 1;
            const uniform = format >= 20;
            const around = format == 18 or format == 19 or format == 22 or format == 23;
            var need: usize = 4 + (if (uniform) @as(usize, 2) else 4) + (if (around) @as(usize, 4) else 0) + (if (is_var) @as(usize, 4) else 0);
            if (!colrCheck(f, paint_off, need)) {
                ctx.failed = true;
                return;
            }
            const vb: u32 = if (is_var) rd32(f, paint_off + need - 4) else 0xFFFFFFFF;
            const sx = if (is_var) varF2dot14(ctx, paint_off + 4, vb) else f2dot14(f, paint_off + 4);
            const sy = if (uniform) sx else if (is_var) varF2dot14(ctx, paint_off + 6, varIndex(vb, 1)) else f2dot14(f, paint_off + 6);
            var m = Mat{ .a = sx, .d = sy };
            if (around) {
                const center_off = paint_off + 4 + (if (uniform) @as(usize, 2) else 4);
                const vb_center = varIndex(vb, if (uniform) @as(u32, 1) else 2);
                const cx = if (is_var) varFword(ctx, center_off, vb_center) else @as(f32, @floatFromInt(rdi16(f, center_off)));
                const cy = if (is_var) varFword(ctx, center_off + 2, varIndex(vb_center, 1)) else @as(f32, @floatFromInt(rdi16(f, center_off + 2)));
                m = matAbout(m, cx, cy);
            }
            _ = &need;
            emitPaint(ctx, paint_off + rd24(f, paint_off + 1), matMul(mat, m), depth + 1);
        },
        24, 25, 26, 27 => {
            const is_var = format % 2 == 1;
            const around = format >= 26;
            const need: usize = 6 + (if (around) @as(usize, 4) else 0) + (if (is_var) @as(usize, 4) else 0);
            if (!colrCheck(f, paint_off, need)) {
                ctx.failed = true;
                return;
            }
            const vb: u32 = if (is_var) rd32(f, paint_off + need - 4) else 0xFFFFFFFF;
            const angle = (if (is_var) varF2dot14(ctx, paint_off + 4, vb) else f2dot14(f, paint_off + 4)) * 180.0;
            const rad = angle * 3.141592653589793 / 180.0;
            const cs: f32 = @floatCast(cos(rad));
            const sn: f32 = @floatCast(sin(rad));
            var m = Mat{ .a = cs, .b = -sn, .cc = sn, .d = cs };
            if (around) {
                const cx = if (is_var) varFword(ctx, paint_off + 6, varIndex(vb, 1)) else @as(f32, @floatFromInt(rdi16(f, paint_off + 6)));
                const cy = if (is_var) varFword(ctx, paint_off + 8, varIndex(vb, 2)) else @as(f32, @floatFromInt(rdi16(f, paint_off + 8)));
                m = matAbout(m, cx, cy);
            }
            emitPaint(ctx, paint_off + rd24(f, paint_off + 1), matMul(mat, m), depth + 1);
        },
        28, 29, 30, 31 => {
            const is_var = format % 2 == 1;
            const around = format >= 30;
            const need: usize = 8 + (if (around) @as(usize, 4) else 0) + (if (is_var) @as(usize, 4) else 0);
            if (!colrCheck(f, paint_off, need)) {
                ctx.failed = true;
                return;
            }
            const vb: u32 = if (is_var) rd32(f, paint_off + need - 4) else 0xFFFFFFFF;
            const x_angle = (if (is_var) varF2dot14(ctx, paint_off + 4, vb) else f2dot14(f, paint_off + 4)) * 180.0;
            const y_angle = (if (is_var) varF2dot14(ctx, paint_off + 6, varIndex(vb, 1)) else f2dot14(f, paint_off + 6)) * 180.0;
            const tx: f32 = @floatCast(tan(x_angle * 3.141592653589793 / 180.0));
            const ty: f32 = @floatCast(tan(y_angle * 3.141592653589793 / 180.0));
            var m = Mat{ .b = -tx, .cc = ty };
            if (around) {
                const cx = if (is_var) varFword(ctx, paint_off + 8, varIndex(vb, 2)) else @as(f32, @floatFromInt(rdi16(f, paint_off + 8)));
                const cy = if (is_var) varFword(ctx, paint_off + 10, varIndex(vb, 3)) else @as(f32, @floatFromInt(rdi16(f, paint_off + 10)));
                m = matAbout(m, cx, cy);
            }
            emitPaint(ctx, paint_off + rd24(f, paint_off + 1), matMul(mat, m), depth + 1);
        },
        32 => {
            if (!colrCheck(f, paint_off, 8)) {
                ctx.failed = true;
                return;
            }
            const source = paint_off + rd24(f, paint_off + 1);
            const mode = rd8(f, paint_off + 4);
            const backdrop = paint_off + rd24(f, paint_off + 5);
            var begin = blankOp(OP_COMPOSITE_BEGIN, mat);
            begin.mode = @intCast(mode);
            pushOp(ctx, begin);
            emitPaint(ctx, backdrop, mat, depth + 1);
            pushOp(ctx, blankOp(OP_COMPOSITE_MID, mat));
            emitPaint(ctx, source, mat, depth + 1);
            pushOp(ctx, blankOp(OP_COMPOSITE_END, mat));
        },
        else => ctx.failed = true,
    }
}
fn colrBaseGlyphPaint(f: *const Font, glyph_id: u32) ?usize {
    const base = colrBase(f) orelse return null;
    const list_rel = rd32(f, base + 14);
    if (list_rel == 0) return null;
    const list = base + list_rel;
    if (!colrCheck(f, list, 4)) return null;
    const count = rd32(f, list);
    var lo: usize = 0;
    var hi: usize = count;
    while (lo < hi) {
        const mid = (lo + hi) / 2;
        const rec = list + 4 + mid * 6;
        if (!colrCheck(f, rec, 6)) return null;
        const gid = rd16(f, rec);
        if (gid == glyph_id) return list + rd32(f, rec + 2);
        if (gid < glyph_id) lo = mid + 1 else hi = mid;
    }
    return null;
}
fn colrClip(ctx: *ColrCtx, glyph_id: u32) ?[4]f32 {
    const f = ctx.f;
    const base = colrBase(f) orelse return null;
    const clip_rel = rd32(f, base + 22);
    if (clip_rel == 0) return null;
    const clip_list = base + clip_rel;
    if (!colrCheck(f, clip_list, 5)) return null;
    if (rd8(f, clip_list) != 1) return null;
    const count = rd32(f, clip_list + 1);
    var lo: usize = 0;
    var hi: usize = count;
    while (lo < hi) {
        const mid = (lo + hi) / 2;
        const rec = clip_list + 5 + mid * 7;
        if (!colrCheck(f, rec, 7)) return null;
        const start_gid = rd16(f, rec);
        const end_gid = rd16(f, rec + 2);
        if (glyph_id >= start_gid and glyph_id <= end_gid) {
            const box = clip_list + rd24(f, rec + 4);
            if (!colrCheck(f, box, 9)) return null;
            const format = rd8(f, box);
            if (format == 1) {
                return .{
                    @floatFromInt(rdi16(f, box + 1)),
                    @floatFromInt(rdi16(f, box + 3)),
                    @floatFromInt(rdi16(f, box + 5)),
                    @floatFromInt(rdi16(f, box + 7)),
                };
            }
            if (format == 2) {
                if (!colrCheck(f, box, 13)) return null;
                const vb = rd32(f, box + 9);
                return .{
                    varFword(ctx, box + 1, vb),
                    varFword(ctx, box + 3, varIndex(vb, 1)),
                    varFword(ctx, box + 5, varIndex(vb, 2)),
                    varFword(ctx, box + 7, varIndex(vb, 3)),
                };
            }
            return null;
        }
        if (glyph_id < start_gid) hi = mid else lo = mid + 1;
    }
    return null;
}
fn colrV1Ops(f: *const Font, glyph_id: u32, palette: usize, foreground: u32, coords: ?[*]const f32, coord_count: usize, ctx: *ColrCtx) c_int {
    ctx.* = .{ .f = f, .palette = palette, .foreground = foreground, .coords = coords, .coord_count = coord_count };
    ctx.ops = Vec(PaintOp).fromStack(&ctx.ops_buf);
    const paint = colrBaseGlyphPaint(f, glyph_id) orelse return abi.ERR_NOT_FOUND;
    if (colrClip(ctx, glyph_id)) |clip| {
        var op = blankOp(OP_CLIP, .{});
        op.values[0] = clip[0];
        op.values[1] = clip[1];
        op.values[2] = clip[2];
        op.values[3] = clip[3];
        pushOp(ctx, op);
    }
    emitPaint(ctx, paint, .{}, 0);
    if (ctx.failed) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_font_colr_v1_ops(font: ?*const Font, glyph_id: u32, palette: usize, foreground_rgba: u32, coords: ?[*]const f32, coord_count: usize, out: ?[*]PaintOp, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    var ctx = ColrCtx{ .f = f, .palette = palette, .foreground = foreground_rgba, .coords = coords, .coord_count = coord_count };
    defer ctx.ops.deinit();
    const rc = colrV1Ops(f, glyph_id, palette, foreground_rgba, coords, coord_count, &ctx);
    if (rc != abi.OK) return rc;
    len_ptr.* = ctx.ops.len;
    if (out) |o| {
        if (ctx.ops.len > cap) return abi.ERR_INVALID;
        for (0..ctx.ops.len) |i| o[i] = ctx.ops.at(i);
    }
    return abi.OK;
}
export fn if_font_colr_version(font: ?*const Font) callconv(.c) c_int {
    const f = font orelse return -1;
    if (!f.colr.present or f.colr.len < 2) return -1;
    return @intCast(rd16(f, f.colr.off));
}

const Rgba = struct { r: f32 = 0, g: f32 = 0, b: f32 = 0, a: f32 = 0 };
fn rgbaFromPacked(color: u32, alpha: f32) Rgba {
    const a = @as(f32, @floatFromInt(color & 0xFF)) / 255.0 * @max(0, @min(1, alpha));
    return .{
        .r = @as(f32, @floatFromInt((color >> 24) & 0xFF)) / 255.0 * a,
        .g = @as(f32, @floatFromInt((color >> 16) & 0xFF)) / 255.0 * a,
        .b = @as(f32, @floatFromInt((color >> 8) & 0xFF)) / 255.0 * a,
        .a = a,
    };
}
fn srcOver(dst: Rgba, src: Rgba) Rgba {
    const inv = 1 - src.a;
    return .{ .r = src.r + dst.r * inv, .g = src.g + dst.g * inv, .b = src.b + dst.b * inv, .a = src.a + dst.a * inv };
}
fn blendChannel(mode: c_int, cb: f32, cs: f32) f32 {
    return switch (mode) {
        14 => if (cb <= 0.5) 2 * cb * cs else 1 - 2 * (1 - cb) * (1 - cs),
        15 => @min(cb, cs),
        16 => @max(cb, cs),
        17 => if (cs >= 1) 1 else @min(1, cb / (1 - cs)),
        18 => if (cs <= 0) 0 else 1 - @min(1, (1 - cb) / cs),
        19 => if (cs <= 0.5) cb - (1 - 2 * cs) * cb * (1 - cb) else cb + (2 * cs - 1) * ((if (cb <= 0.25) ((16 * cb - 12) * cb + 4) * cb else @as(f32, @floatCast(sqrt(@as(f64, cb))))) - cb),
        20 => if (cb <= cs) cb - cs else cs - cb,
        21 => cb + cs - 2 * cb * cs,
        22 => cb * cs,
        23 => 1 - (1 - cb) * (1 - cs),
        24 => if (cs <= 0.5) 2 * cb * cs else 1 - 2 * (1 - cb) * (1 - cs),
        else => cs,
    };
}
fn lum(col: Rgba) f32 {
    return 0.3 * col.r + 0.59 * col.g + 0.11 * col.b;
}
fn sat(col: Rgba) f32 {
    return @max(col.r, @max(col.g, col.b)) - @min(col.r, @min(col.g, col.b));
}
fn clipColor(c_in: Rgba) Rgba {
    var col = c_in;
    const l = lum(col);
    const n = @min(col.r, @min(col.g, col.b));
    const x = @max(col.r, @max(col.g, col.b));
    if (n < 0) {
        col.r = l + (col.r - l) * l / (l - n);
        col.g = l + (col.g - l) * l / (l - n);
        col.b = l + (col.b - l) * l / (l - n);
    }
    if (x > 1) {
        col.r = l + (col.r - l) * (1 - l) / (x - l);
        col.g = l + (col.g - l) * (1 - l) / (x - l);
        col.b = l + (col.b - l) * (1 - l) / (x - l);
    }
    return col;
}
fn setLum(c_in: Rgba, l: f32) Rgba {
    const d = l - lum(c_in);
    return clipColor(.{ .r = c_in.r + d, .g = c_in.g + d, .b = c_in.b + d, .a = c_in.a });
}
fn setSat(c_in: Rgba, s: f32) Rgba {
    const vals = [3]f32{ c_in.r, c_in.g, c_in.b };
    var idx = [3]usize{ 0, 1, 2 };
    for (0..3) |i| {
        for (i + 1..3) |j| {
            if (vals[idx[j]] < vals[idx[i]]) {
                const tmp = idx[i];
                idx[i] = idx[j];
                idx[j] = tmp;
            }
        }
    }
    var out_vals = [3]f32{ 0, 0, 0 };
    if (vals[idx[2]] > vals[idx[0]]) {
        out_vals[idx[1]] = (vals[idx[1]] - vals[idx[0]]) * s / (vals[idx[2]] - vals[idx[0]]);
        out_vals[idx[2]] = s;
    }
    return .{ .r = out_vals[0], .g = out_vals[1], .b = out_vals[2], .a = c_in.a };
}
fn compositePixel(mode: c_int, dst: Rgba, src: Rgba) Rgba {
    const fa: f32 = switch (mode) {
        0 => 0,
        1 => 1,
        2 => 0,
        3 => 1,
        4 => 1 - dst.a,
        5 => dst.a,
        6 => 0,
        7 => 1 - dst.a,
        8 => 0,
        9 => dst.a,
        10 => 1 - dst.a,
        11 => 1 - dst.a,
        12 => 1,
        else => 1,
    };
    const fb: f32 = switch (mode) {
        0 => 0,
        1 => 0,
        2 => 1,
        3 => 1 - src.a,
        4 => 1,
        5 => 0,
        6 => src.a,
        7 => 0,
        8 => 1 - src.a,
        9 => 1 - src.a,
        10 => src.a,
        11 => 1 - src.a,
        12 => 1,
        else => 1 - src.a,
    };
    if (mode <= 12) {
        return .{
            .r = src.r * fa + dst.r * fb,
            .g = src.g * fa + dst.g * fb,
            .b = src.b * fa + dst.b * fb,
            .a = src.a * fa + dst.a * fb,
        };
    }
    var blended: Rgba = undefined;
    if (mode >= 24) {
        const cb = if (dst.a > 0) Rgba{ .r = dst.r / dst.a, .g = dst.g / dst.a, .b = dst.b / dst.a, .a = 1 } else Rgba{ .a = 1 };
        const cs = if (src.a > 0) Rgba{ .r = src.r / src.a, .g = src.g / src.a, .b = src.b / src.a, .a = 1 } else Rgba{ .a = 1 };
        blended = switch (mode) {
            24 => setLum(setSat(cs, sat(cb)), lum(cb)),
            25 => setLum(setSat(cb, sat(cs)), lum(cb)),
            26 => setLum(cs, lum(cb)),
            else => setLum(cb, lum(cs)),
        };
    } else {
        const cb = if (dst.a > 0) Rgba{ .r = dst.r / dst.a, .g = dst.g / dst.a, .b = dst.b / dst.a } else Rgba{};
        const cs = if (src.a > 0) Rgba{ .r = src.r / src.a, .g = src.g / src.a, .b = src.b / src.a } else Rgba{};
        const m: c_int = switch (mode) {
            13 => 23,
            14 => 14,
            15 => 15,
            16 => 16,
            17 => 17,
            18 => 18,
            19 => 24,
            20 => 19,
            21 => 20,
            22 => 21,
            23 => 22,
            else => 23,
        };
        blended = .{ .r = blendChannel(m, cb.r, cs.r), .g = blendChannel(m, cb.g, cs.g), .b = blendChannel(m, cb.b, cs.b) };
    }
    const ao = src.a + dst.a * (1 - src.a);
    return .{
        .r = src.a * (1 - dst.a) * (if (src.a > 0) src.r / src.a else 0) + src.a * dst.a * blended.r + (1 - src.a) * dst.r,
        .g = src.a * (1 - dst.a) * (if (src.a > 0) src.g / src.a else 0) + src.a * dst.a * blended.g + (1 - src.a) * dst.g,
        .b = src.a * (1 - dst.a) * (if (src.a > 0) src.b / src.a else 0) + src.a * dst.a * blended.b + (1 - src.a) * dst.b,
        .a = ao,
    };
}
fn applyExtend(t_in: f32, extend: c_int, first: f32, last: f32) f32 {
    if (last <= first) return first;
    if (extend == 1) {
        const span = last - first;
        var t = @mod(t_in - first, span);
        if (t < 0) t += span;
        return first + t;
    }
    if (extend == 2) {
        const span = last - first;
        var t = @mod(t_in - first, 2 * span);
        if (t < 0) t += 2 * span;
        if (t > span) t = 2 * span - t;
        return first + t;
    }
    return @max(first, @min(last, t_in));
}
fn gradientColor(ops: []const PaintOp, start: usize, x: f32, y: f32) Rgba {
    const op = ops[start];
    var stop_count: usize = 0;
    while (start + 1 + stop_count < ops.len and ops[start + 1 + stop_count].kind == OP_STOP) stop_count += 1;
    if (stop_count == 0) return .{};
    var t: f32 = 0;
    if (op.mode == 0) {
        const p0x = op.values[0];
        const p0y = op.values[1];
        const d1x = op.values[2] - p0x;
        const d1y = op.values[3] - p0y;
        const d2x = op.values[4] - p0x;
        const d2y = op.values[5] - p0y;
        const denom = d1x * d2y - d1y * d2x;
        if (@abs(denom) < 0.000001) return .{};
        t = ((x - p0x) * d2y - (y - p0y) * d2x) / denom;
    } else if (op.mode == 1) {
        const x0 = op.values[0];
        const y0 = op.values[1];
        const r0 = op.values[2];
        const dx = op.values[3] - x0;
        const dy = op.values[4] - y0;
        const dr = op.values[5] - r0;
        const px = x - x0;
        const py = y - y0;
        const a = dx * dx + dy * dy - dr * dr;
        const b = -2 * (px * dx + py * dy + r0 * dr);
        const cc = px * px + py * py - r0 * r0;
        if (@abs(a) < 0.000001) {
            if (@abs(b) < 0.000001) return .{};
            t = -cc / b;
        } else {
            const disc = b * b - 4 * a * cc;
            if (disc < 0) return .{};
            const root: f32 = @floatCast(sqrt(@as(f64, disc)));
            const t1 = (-b + root) / (2 * a);
            const t2 = (-b - root) / (2 * a);
            const valid1 = r0 + dr * t1 >= 0;
            const valid2 = r0 + dr * t2 >= 0;
            if (valid1 and valid2) {
                t = @max(t1, t2);
            } else if (valid1) {
                t = t1;
            } else if (valid2) {
                t = t2;
            } else return .{};
        }
    } else {
        const dx = x - op.values[0];
        const dy = y - op.values[1];
        var angle: f32 = @floatCast(atan2(@as(f64, dy), @as(f64, dx)) * 180.0 / 3.141592653589793);
        if (angle < 0) angle += 360;
        const start_angle = op.values[2];
        const end_angle = op.values[3];
        if (end_angle == start_angle) {
            if (op.extend != 0) return .{};
            t = if (angle < start_angle) 0 else 1;
        } else {
            t = (angle - start_angle) / (end_angle - start_angle);
        }
    }
    const first = ops[start + 1].values[0];
    const last = ops[start + stop_count].values[0];
    t = applyExtend(t, op.extend, first, last);
    if (t <= first) return rgbaFromPacked(ops[start + 1].color, ops[start + 1].alpha);
    if (t >= last) return rgbaFromPacked(ops[start + stop_count].color, ops[start + stop_count].alpha);
    for (0..stop_count - 1) |i| {
        const s0 = ops[start + 1 + i];
        const s1 = ops[start + 2 + i];
        if (t >= s0.values[0] and t <= s1.values[0]) {
            const span = s1.values[0] - s0.values[0];
            const k = if (span > 0) (t - s0.values[0]) / span else 0;
            const c0 = rgbaFromPacked(s0.color, s0.alpha);
            const c1 = rgbaFromPacked(s1.color, s1.alpha);
            return .{
                .r = c0.r + (c1.r - c0.r) * k,
                .g = c0.g + (c1.g - c0.g) * k,
                .b = c0.b + (c1.b - c0.b) * k,
                .a = c0.a + (c1.a - c0.a) * k,
            };
        }
    }
    return rgbaFromPacked(ops[start + stop_count].color, ops[start + stop_count].alpha);
}
fn flattenTransformed(outline: *const Outline, mat: Mat, polys: *Vec(Point), poly_ends: *Vec(u32)) bool {
    var contour_start: usize = 0;
    for (0..outline.ends.len) |ci| {
        const contour_end: usize = outline.ends.at(ci);
        if (contour_end < contour_start or contour_end >= outline.pts.len) return false;
        const n = contour_end - contour_start + 1;
        if (n < 2) {
            contour_start = contour_end + 1;
            continue;
        }
        var expanded = Vec(Point){};
        defer expanded.deinit();
        for (0..n) |i| {
            const p = outline.pts.at(contour_start + i);
            const q = outline.pts.at(contour_start + (i + 1) % n);
            if (!expanded.push(p)) return false;
            if (!p.on and !q.on) {
                if (!expanded.push(.{ .x = (p.x + q.x) * 0.5, .y = (p.y + q.y) * 0.5, .on = true })) return false;
            }
        }
        const m = expanded.len;
        var first_on: ?usize = null;
        for (0..m) |i| {
            if (expanded.at(i).on) {
                first_on = i;
                break;
            }
        }
        const start_idx = first_on orelse {
            contour_start = contour_end + 1;
            continue;
        };
        const poly_start = polys.len;
        var cur = expanded.at(start_idx);
        if (!polys.push(applyMat(mat, cur.x, cur.y))) return false;
        var step: usize = 1;
        while (step <= m) : (step += 1) {
            const p = expanded.at((start_idx + step) % m);
            if (p.on) {
                if (!polys.push(applyMat(mat, p.x, p.y))) return false;
                cur = p;
            } else {
                const q = expanded.at((start_idx + step + 1) % m);
                const p0 = applyMat(mat, cur.x, cur.y);
                const p1 = applyMat(mat, p.x, p.y);
                const p2 = applyMat(mat, q.x, q.y);
                const approx = @abs(p1.x - p0.x) + @abs(p1.y - p0.y) + @abs(p2.x - p1.x) + @abs(p2.y - p1.y);
                var segs: usize = @intFromFloat(@ceil(approx / 2.0));
                if (segs < 4) segs = 4;
                if (segs > 64) segs = 64;
                for (1..segs + 1) |s| {
                    const t = @as(f32, @floatFromInt(s)) / @as(f32, @floatFromInt(segs));
                    const u = 1 - t;
                    if (!polys.push(.{
                        .x = u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x,
                        .y = u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y,
                        .on = true,
                    })) return false;
                }
                cur = q;
                step += 1;
            }
        }
        if (polys.len > poly_start) {
            if (!poly_ends.push(@intCast(polys.len - 1))) return false;
        }
        contour_start = contour_end + 1;
    }
    return true;
}
fn pointInPolys(polys: *const Vec(Point), ends: *const Vec(u32), x: f32, y: f32) bool {
    var winding: i32 = 0;
    var start: usize = 0;
    for (0..ends.len) |ci| {
        const end: usize = ends.at(ci);
        if (end < start) continue;
        var i = start;
        while (i <= end) : (i += 1) {
            const p = polys.at(i);
            const q = polys.at(if (i == end) start else i + 1);
            if (p.y <= y) {
                if (q.y > y and (q.x - p.x) * (y - p.y) - (x - p.x) * (q.y - p.y) > 0) winding += 1;
            } else {
                if (q.y <= y and (q.x - p.x) * (y - p.y) - (x - p.x) * (q.y - p.y) < 0) winding -= 1;
            }
        }
        start = end + 1;
    }
    return winding != 0;
}
const Canvas = struct {
    pixels: [*]Rgba,
    w: usize,
    h: usize,
    origin_x: f32,
    origin_y: f32,
    scale: f32,
};
fn renderOpsRange(f: *const Font, ops: []const PaintOp, start: usize, end: usize, canvas: *Canvas, clip: ?[4]f32) bool {
    var i = start;
    while (i < end) {
        const op = ops[i];
        if (op.kind == OP_CLIP) {
            i += 1;
            continue;
        }
        if (op.kind == OP_COMPOSITE_BEGIN) {
            var depth: i32 = 1;
            var mid: ?usize = null;
            var j = i + 1;
            while (j < end) : (j += 1) {
                if (ops[j].kind == OP_COMPOSITE_BEGIN) depth += 1;
                if (ops[j].kind == OP_COMPOSITE_MID and depth == 1) mid = j;
                if (ops[j].kind == OP_COMPOSITE_END) {
                    depth -= 1;
                    if (depth == 0) break;
                }
            }
            if (depth != 0 or mid == null) return false;
            const npix = canvas.w * canvas.h;
            const backdrop_mem = c.calloc(npix, @sizeOf(Rgba)) orelse return false;
            defer c.free(backdrop_mem);
            const source_mem = c.calloc(npix, @sizeOf(Rgba)) orelse return false;
            defer c.free(source_mem);
            var backdrop = Canvas{ .pixels = @ptrCast(@alignCast(backdrop_mem)), .w = canvas.w, .h = canvas.h, .origin_x = canvas.origin_x, .origin_y = canvas.origin_y, .scale = canvas.scale };
            var source = Canvas{ .pixels = @ptrCast(@alignCast(source_mem)), .w = canvas.w, .h = canvas.h, .origin_x = canvas.origin_x, .origin_y = canvas.origin_y, .scale = canvas.scale };
            if (!renderOpsRange(f, ops, i + 1, mid.?, &backdrop, clip)) return false;
            if (!renderOpsRange(f, ops, mid.? + 1, j, &source, clip)) return false;
            for (0..npix) |px| {
                canvas.pixels[px] = srcOver(canvas.pixels[px], compositePixel(op.mode, backdrop.pixels[px], source.pixels[px]));
            }
            i = j + 1;
            continue;
        }
        if (op.kind == OP_FILL or op.kind == OP_GRADIENT) {
            var outline = Outline{};
            defer outline.deinit();
            if (!glyphOutline(f, op.glyph_id, &outline)) return false;
            const mat = Mat{
                .a = op.matrix[0] * canvas.scale,
                .b = op.matrix[1] * canvas.scale,
                .cc = -op.matrix[2] * canvas.scale,
                .d = -op.matrix[3] * canvas.scale,
                .dx = op.matrix[4] * canvas.scale - canvas.origin_x,
                .dy = canvas.origin_y - op.matrix[5] * canvas.scale,
            };
            var polys = Vec(Point){};
            defer polys.deinit();
            var poly_ends = Vec(u32){};
            defer poly_ends.deinit();
            if (!flattenTransformed(&outline, mat, &polys, &poly_ends)) return false;
            if (polys.len > 0) {
                var min_x = polys.at(0).x;
                var max_x = min_x;
                var min_y = polys.at(0).y;
                var max_y = min_y;
                for (1..polys.len) |pi| {
                    min_x = @min(min_x, polys.at(pi).x);
                    max_x = @max(max_x, polys.at(pi).x);
                    min_y = @min(min_y, polys.at(pi).y);
                    max_y = @max(max_y, polys.at(pi).y);
                }
                const x0: usize = @min(canvas.w, @as(usize, @intFromFloat(@max(0, @min(floor(@as(f64, min_x)), @as(f64, @floatFromInt(canvas.w)))))));
                const y0: usize = @min(canvas.h, @as(usize, @intFromFloat(@max(0, @min(floor(@as(f64, min_y)), @as(f64, @floatFromInt(canvas.h)))))));
                const x1: usize = @min(canvas.w, @as(usize, @intFromFloat(@max(0, ceil(@as(f64, max_x))))));
                const y1: usize = @min(canvas.h, @as(usize, @intFromFloat(@max(0, ceil(@as(f64, max_y))))));
                const det = op.matrix[0] * op.matrix[3] - op.matrix[1] * op.matrix[2];
                for (y0..y1) |py| {
                    for (x0..x1) |px| {
                        var covered: f32 = 0;
                        for (0..4) |sy| {
                            for (0..4) |sx| {
                                const sample_x = @as(f32, @floatFromInt(px)) + (@as(f32, @floatFromInt(sx)) + 0.5) / 4;
                                const sample_y = @as(f32, @floatFromInt(py)) + (@as(f32, @floatFromInt(sy)) + 0.5) / 4;
                                if (pointInPolys(&polys, &poly_ends, sample_x, sample_y)) covered += 1;
                            }
                        }
                        if (covered == 0) continue;
                        const coverage = covered / 16;
                        const device_x = (@as(f32, @floatFromInt(px)) + 0.5 + canvas.origin_x) / canvas.scale;
                        const device_y = (canvas.origin_y - (@as(f32, @floatFromInt(py)) + 0.5)) / canvas.scale;
                        if (clip) |cl| {
                            if (device_x < cl[0] or device_x > cl[2] or device_y < cl[1] or device_y > cl[3]) continue;
                        }
                        var color: Rgba = undefined;
                        if (op.kind == OP_FILL) {
                            color = rgbaFromPacked(op.color, op.alpha);
                        } else {
                            if (@abs(det) < 0.0000001) continue;
                            const rel_x = device_x - op.matrix[4];
                            const rel_y = device_y - op.matrix[5];
                            const glyph_x = (op.matrix[3] * rel_x - op.matrix[1] * rel_y) / det;
                            const glyph_y = (-op.matrix[2] * rel_x + op.matrix[0] * rel_y) / det;
                            color = gradientColor(ops, i, glyph_x, glyph_y);
                        }
                        color.r *= coverage;
                        color.g *= coverage;
                        color.b *= coverage;
                        color.a *= coverage;
                        canvas.pixels[py * canvas.w + px] = srcOver(canvas.pixels[py * canvas.w + px], color);
                    }
                }
            }
            i += 1;
            while (i < end and ops[i].kind == OP_STOP) i += 1;
            continue;
        }
        i += 1;
    }
    return true;
}
fn colrV1Bounds(f: *const Font, glyph_id: u32, coords: ?[*]const f32, coord_count: usize) ?[4]f32 {
    var ctx = ColrCtx{ .f = f, .palette = 0, .foreground = 0x000000FF, .coords = coords, .coord_count = coord_count };
    defer ctx.ops.deinit();
    if (colrV1Ops(f, glyph_id, 0, 0x000000FF, coords, coord_count, &ctx) != abi.OK) return null;
    var clip: ?[4]f32 = null;
    var bounds: ?[4]f32 = null;
    for (0..ctx.ops.len) |i| {
        const op = ctx.ops.at(i);
        if (op.kind == OP_CLIP) clip = .{ op.values[0], op.values[1], op.values[2], op.values[3] };
        if (op.kind == OP_FILL or op.kind == OP_GRADIENT) {
            var outline = Outline{};
            defer outline.deinit();
            if (!glyphOutline(f, op.glyph_id, &outline)) continue;
            const mat = Mat{ .a = op.matrix[0], .b = op.matrix[1], .cc = op.matrix[2], .d = op.matrix[3], .dx = op.matrix[4], .dy = op.matrix[5] };
            for (0..outline.pts.len) |pi| {
                const pt = applyMat(mat, outline.pts.at(pi).x, outline.pts.at(pi).y);
                if (bounds == null) {
                    bounds = .{ pt.x, pt.y, pt.x, pt.y };
                } else {
                    bounds.?[0] = @min(bounds.?[0], pt.x);
                    bounds.?[1] = @min(bounds.?[1], pt.y);
                    bounds.?[2] = @max(bounds.?[2], pt.x);
                    bounds.?[3] = @max(bounds.?[3], pt.y);
                }
            }
        }
    }
    var b = bounds orelse return null;
    if (clip) |cl| {
        b[0] = @max(b[0], cl[0]);
        b[1] = @max(b[1], cl[1]);
        b[2] = @min(b[2], cl[2]);
        b[3] = @min(b[3], cl[3]);
        if (b[2] <= b[0] or b[3] <= b[1]) return null;
    }
    return b;
}
fn colrV1Box(f: *const Font, glyph_id: u32, size: f32, o: *GlyphMetrics) bool {
    if (colrBase(f) == null) return false;
    const b = colrV1Bounds(f, glyph_id, varCoordsPtr(f), f.var_coord_count) orelse return false;
    const scale = size * sizeAdjustFactor(f) / @as(f32, @floatFromInt(f.units_per_em));
    o.x_min = b[0] * scale;
    o.y_min = b[1] * scale;
    o.x_max = b[2] * scale;
    o.y_max = b[3] * scale;
    return true;
}
fn colrGlyphBox(f: *const Font, glyph_id: u32, size: f32, o: *GlyphMetrics) bool {
    return colrV1Box(f, glyph_id, size, o) or colrLayerBox(f, glyph_id, size, o);
}
fn colrV1Bitmap(f: *const Font, glyph_id: u32, size: f32, palette: usize, foreground: u32, coords: ?[*]const f32, coord_count: usize, out: *ColorBitmap) c_int {
    var ctx = ColrCtx{ .f = f, .palette = palette, .foreground = foreground, .coords = coords, .coord_count = coord_count };
    defer ctx.ops.deinit();
    const rc = colrV1Ops(f, glyph_id, palette, foreground, coords, coord_count, &ctx);
    if (rc != abi.OK) return rc;
    const scale = size / @as(f32, @floatFromInt(f.units_per_em));
    var clip: ?[4]f32 = null;
    var bounds: ?[4]f32 = null;
    for (0..ctx.ops.len) |i| {
        const op = ctx.ops.at(i);
        if (op.kind == OP_CLIP) {
            clip = .{ op.values[0], op.values[1], op.values[2], op.values[3] };
        }
        if (op.kind == OP_FILL or op.kind == OP_GRADIENT) {
            var outline = Outline{};
            defer outline.deinit();
            if (!glyphOutline(f, op.glyph_id, &outline)) return abi.ERR_PARSE;
            const mat = Mat{ .a = op.matrix[0], .b = op.matrix[1], .cc = op.matrix[2], .d = op.matrix[3], .dx = op.matrix[4], .dy = op.matrix[5] };
            for (0..outline.pts.len) |pi| {
                const p = applyMat(mat, outline.pts.at(pi).x, outline.pts.at(pi).y);
                if (bounds == null) {
                    bounds = .{ p.x, p.y, p.x, p.y };
                } else {
                    bounds.?[0] = @min(bounds.?[0], p.x);
                    bounds.?[1] = @min(bounds.?[1], p.y);
                    bounds.?[2] = @max(bounds.?[2], p.x);
                    bounds.?[3] = @max(bounds.?[3], p.y);
                }
            }
        }
    }
    var b = bounds orelse return abi.ERR_NOT_FOUND;
    if (clip) |cl| {
        b[0] = @max(b[0], cl[0]);
        b[1] = @max(b[1], cl[1]);
        b[2] = @min(b[2], cl[2]);
        b[3] = @min(b[3], cl[3]);
        if (b[2] <= b[0] or b[3] <= b[1]) return abi.ERR_NOT_FOUND;
    }
    const left_px: i32 = @intFromFloat(floor(@as(f64, b[0] * scale) + 0.001));
    const bottom_px: i32 = @intFromFloat(floor(@as(f64, b[1] * scale) + 0.001));
    const right_px: i32 = @intFromFloat(ceil(@as(f64, b[2] * scale) - 0.001));
    const top_px: i32 = @intFromFloat(ceil(@as(f64, b[3] * scale) - 0.001));
    const w_i = right_px - left_px;
    const h_i = top_px - bottom_px;
    if (w_i <= 0 or h_i <= 0 or w_i > 8192 or h_i > 8192) return abi.ERR_INVALID;
    const w: usize = @intCast(w_i);
    const h: usize = @intCast(h_i);
    const canvas_mem = c.calloc(w * h, @sizeOf(Rgba)) orelse return abi.ERR_OOM;
    defer c.free(canvas_mem);
    var canvas = Canvas{
        .pixels = @ptrCast(@alignCast(canvas_mem)),
        .w = w,
        .h = h,
        .origin_x = @floatFromInt(left_px),
        .origin_y = @floatFromInt(top_px),
        .scale = scale,
    };
    const ops_slice = if (ctx.ops.len > 0) ctx.ops.items.?[0..ctx.ops.len] else &[_]PaintOp{};
    if (!renderOpsRange(f, ops_slice, 0, ops_slice.len, &canvas, clip)) return abi.ERR_PARSE;
    const pixels = abi.allocBytes(w * h * 4) orelse return abi.ERR_OOM;
    for (0..w * h) |px| {
        const p = canvas.pixels[px];
        const a = @max(0, @min(1, p.a));
        const unpremul = struct {
            fn conv(v: f32, alpha: f32) u8 {
                if (alpha <= 0) return 0;
                const x = @max(0, @min(1, v / alpha));
                return @intFromFloat(@round(x * 255));
            }
        }.conv;
        pixels[px * 4] = unpremul(p.r, a);
        pixels[px * 4 + 1] = unpremul(p.g, a);
        pixels[px * 4 + 2] = unpremul(p.b, a);
        pixels[px * 4 + 3] = @intFromFloat(@round(a * 255));
    }
    const adv = advanceUnits(f, glyph_id);
    out.* = .{
        .width = w_i,
        .height = h_i,
        .left = left_px,
        .top = top_px,
        .stride = @intCast(w * 4),
        .advance_x = @as(f32, @floatFromInt(adv.adv)) * scale,
        .advance_y = 0,
        .pixels = pixels,
    };
    return abi.OK;
}
export fn if_font_colr_v1_bitmap(font: ?*const Font, glyph_id: u32, size: f32, palette: usize, foreground_rgba: u32, coords: ?[*]const f32, coord_count: usize, out: ?*ColorBitmap) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
    if (!(size > 0) or size > 4096 or glyph_id >= f.num_glyphs) return abi.ERR_INVALID;
    return colrV1Bitmap(f, glyph_id, size, palette, foreground_rgba, coords, coord_count, o);
}
pub const FontFaceRule = extern struct {
    family: [128]u8,
    src_url: [1024]u8,
    src_format: [32]u8,
    src_local: [128]u8,
    weight_min: c_int,
    weight_max: c_int,
    style: c_int,
    stretch_min: f32,
    stretch_max: f32,
    unicode_ranges: [8][2]u32,
    unicode_count: c_int,
    font_display: c_int,
    ascent_override: f32,
    descent_override: f32,
    line_gap_override: f32,
    size_adjust: f32,
};
fn fontIsSpace(ch: u8) bool { return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == 11 or ch == 12; }
fn fontTrim(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and fontIsSpace(s[a])) a += 1;
    while (b > a and fontIsSpace(s[b - 1])) b -= 1;
    if (b - a >= 2 and ((s[a] == '"' and s[b - 1] == '"') or (s[a] == '\'' and s[b - 1] == '\''))) {
        a += 1;
        b -= 1;
    }
    return s[a..b];
}
fn fontCopyTo(dst: [*]u8, cap: usize, s: []const u8) void {
    const n = @min(s.len, cap - 1);
    @memcpy(dst[0..n], s[0..n]);
    dst[n] = 0;
}
fn fontSliceZ(s: [*]const u8) []const u8 {
    var n: usize = 0;
    while (s[n] != 0) n += 1;
    return s[0..n];
}
fn fontSplitTop(s: []const u8, sep: u8, parts: *[32][]const u8) usize {
    var n: usize = 0;
    var depth: i32 = 0;
    var quote: u8 = 0;
    var start: usize = 0;
    var i: usize = 0;
    while (i <= s.len) : (i += 1) {
        if (i < s.len) {
            const ch = s[i];
            if (quote != 0) {
                if (ch == '\\') i += 1 else if (ch == quote) quote = 0;
            } else if (ch == '"' or ch == '\'') {
                quote = ch;
            } else if (ch == '(') {
                depth += 1;
            } else if (ch == ')') {
                depth -= 1;
            }
        }
        if (i == s.len or (s[i] == sep and depth == 0 and quote == 0)) {
            const part = fontTrim(s[start..i]);
            start = i + 1;
            if (part.len == 0) continue;
            if (n >= 32) return 33;
            parts[n] = part;
            n += 1;
        }
    }
    return n;
}
export fn if_font_parse_family_list(css: ?[*:0]const u8, out: ?[*][128]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = css orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    var parts: [32][]const u8 = undefined;
    const n = fontSplitTop(text[0..c.strlen(text)], ',', &parts);
    if (n > 32) return abi.ERR_INVALID;
    for (0..n) |i| {
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            @memset(&arr[i], 0);
            fontCopyTo(&arr[i], 128, fontTrim(parts[i]));
        }
    }
    len_ptr.* = n;
    return abi.OK;
}
export fn if_font_weight_from_css(text: ?[*:0]const u8, inherited: c_int) callconv(.c) c_int {
    const t = text orelse return if (inherited > 0) inherited else 400;
    const s = fontTrim(t[0..c.strlen(t)]);
    if (eqCiText(s, "normal")) return 400;
    if (eqCiText(s, "bold")) return 700;
    if (eqCiText(s, "bolder")) {
        const base = if (inherited > 0) inherited else 400;
        if (base < 350) return 400;
        if (base < 550) return 700;
        return 900;
    }
    if (eqCiText(s, "lighter")) {
        const base = if (inherited > 0) inherited else 400;
        if (base < 550) return 100;
        if (base < 750) return 400;
        return 700;
    }
    var buf: [64]u8 = undefined;
    if (s.len >= buf.len) return 400;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var end: [*]u8 = &buf;
    const v = c.strtod(@ptrCast(&buf), &end);
    if (@intFromPtr(end) == @intFromPtr(&buf) or v < 1 or v > 1000) return 400;
    return @intFromFloat(v);
}
export fn if_font_style_from_css(text: ?[*:0]const u8, out_oblique_deg: ?*f32) callconv(.c) c_int {
    if (out_oblique_deg) |o| o.* = 0;
    const t = text orelse return 0;
    const s = fontTrim(t[0..c.strlen(t)]);
    if (eqCiText(s, "italic")) return 1;
    if (s.len >= 7 and eqCiText(s[0..7], "oblique")) {
        if (out_oblique_deg) |o| {
            const rest = fontTrim(s[7..]);
            if (rest.len > 0) {
                var buf: [64]u8 = undefined;
                if (rest.len < buf.len) {
                    @memcpy(buf[0..rest.len], rest);
                    buf[rest.len] = 0;
                    var end: [*]u8 = &buf;
                    const v = c.strtod(@ptrCast(&buf), &end);
                    if (@intFromPtr(end) != @intFromPtr(&buf)) o.* = @floatCast(v);
                }
            }
            if (o.* == 0) o.* = 20;
        }
        return 2;
    }
    return 0;
}
export fn if_font_stretch_from_css(text: ?[*:0]const u8) callconv(.c) f32 {
    const t = text orelse return 100;
    const s = fontTrim(t[0..c.strlen(t)]);
    const table = [_]struct { name: []const u8, v: f32 }{
        .{ .name = "ultra-condensed", .v = 50 }, .{ .name = "extra-condensed", .v = 62.5 },
        .{ .name = "condensed", .v = 75 }, .{ .name = "semi-condensed", .v = 87.5 },
        .{ .name = "normal", .v = 100 }, .{ .name = "semi-expanded", .v = 112.5 },
        .{ .name = "expanded", .v = 125 }, .{ .name = "extra-expanded", .v = 150 },
        .{ .name = "ultra-expanded", .v = 200 },
    };
    for (table) |e| if (eqCiText(s, e.name)) return e.v;
    var buf: [64]u8 = undefined;
    if (s.len >= buf.len) return 100;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var end: [*]u8 = &buf;
    const v = c.strtod(@ptrCast(&buf), &end);
    if (@intFromPtr(end) == @intFromPtr(&buf)) return 100;
    const rest = fontTrim(fontSliceZ(end));
    if (eqCiText(rest, "%") and v > 0) return @floatCast(v);
    return 100;
}
fn fontParsePercentOrNumber(s: []const u8) f32 {
    var buf: [64]u8 = undefined;
    if (s.len >= buf.len) return -1;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var end: [*]u8 = &buf;
    const v = c.strtod(@ptrCast(&buf), &end);
    if (@intFromPtr(end) == @intFromPtr(&buf)) return -1;
    return @floatCast(v);
}
fn fontExtractFnArg(s: []const u8, name: []const u8) ?[]const u8 {
    var i: usize = 0;
    while (i + name.len < s.len) : (i += 1) {
        if (!eqCiText(s[i .. i + name.len], name)) continue;
        var j = i + name.len;
        while (j < s.len and fontIsSpace(s[j])) j += 1;
        if (j >= s.len or s[j] != '(') continue;
        j += 1;
        const start = j;
        var depth: i32 = 1;
        var quote: u8 = 0;
        while (j < s.len) : (j += 1) {
            const ch = s[j];
            if (quote != 0) {
                if (ch == '\\') j += 1 else if (ch == quote) quote = 0;
            } else if (ch == '"' or ch == '\'') {
                quote = ch;
            } else if (ch == '(') {
                depth += 1;
            } else if (ch == ')') {
                depth -= 1;
                if (depth == 0) return fontTrim(s[start..j]);
            }
        }
        return null;
    }
    return null;
}
fn fontFaceParseBlock(block: []const u8, rule: *FontFaceRule) bool {
    _ = c.memset(rule, 0, @sizeOf(FontFaceRule));
    rule.weight_min = 400;
    rule.weight_max = 400;
    rule.stretch_min = 100;
    rule.stretch_max = 100;
    rule.ascent_override = -1;
    rule.descent_override = -1;
    rule.line_gap_override = -1;
    rule.size_adjust = 100;
    var decls: [32][]const u8 = undefined;
    const n = fontSplitTop(block, ';', &decls);
    if (n > 32) return false;
    var have_family = false;
    var have_src = false;
    for (decls[0..n]) |decl| {
        var colon: ?usize = null;
        var depth: i32 = 0;
        var quote: u8 = 0;
        for (decl, 0..) |ch, i| {
            if (quote != 0) {
                if (ch == quote) quote = 0;
            } else if (ch == '"' or ch == '\'') {
                quote = ch;
            } else if (ch == '(') {
                depth += 1;
            } else if (ch == ')') {
                depth -= 1;
            } else if (ch == ':' and depth == 0) {
                colon = i;
                break;
            }
        }
        const ci = colon orelse continue;
        const prop = fontTrim(decl[0..ci]);
        const value = fontTrim(decl[ci + 1 ..]);
        if (eqCiText(prop, "font-family")) {
            fontCopyTo(&rule.family, 128, fontTrim(value));
            have_family = rule.family[0] != 0;
        } else if (eqCiText(prop, "src")) {
            var sources: [32][]const u8 = undefined;
            const ns = fontSplitTop(value, ',', &sources);
            if (ns > 32) continue;
            var best_score: i32 = -1;
            for (sources[0..ns]) |source| {
                if (fontExtractFnArg(source, "local")) |local_name| {
                    if (rule.src_local[0] == 0) fontCopyTo(&rule.src_local, 128, fontTrim(local_name));
                    have_src = true;
                    continue;
                }
                const url = fontExtractFnArg(source, "url") orelse continue;
                var format: []const u8 = "";
                if (fontExtractFnArg(source, "format")) |f| format = fontTrim(f);
                var score: i32 = 1;
                if (eqCiText(format, "woff2")) score = 5 else if (eqCiText(format, "woff")) score = 4 else if (eqCiText(format, "truetype") or eqCiText(format, "opentype") or eqCiText(format, "collection")) score = 3 else if (format.len == 0) score = 2;
                if (score > best_score) {
                    best_score = score;
                    fontCopyTo(&rule.src_url, 1024, fontTrim(url));
                    fontCopyTo(&rule.src_format, 32, format);
                    have_src = true;
                }
            }
        } else if (eqCiText(prop, "font-weight")) {
            var parts: [32][]const u8 = undefined;
            var np: usize = 0;
            var pos: usize = 0;
            while (pos < value.len and np < 32) {
                while (pos < value.len and fontIsSpace(value[pos])) pos += 1;
                const start = pos;
                while (pos < value.len and !fontIsSpace(value[pos])) pos += 1;
                if (pos > start) {
                    parts[np] = value[start..pos];
                    np += 1;
                }
            }
            if (np >= 1) {
                var buf: [64]u8 = undefined;
                fontCopyTo(&buf, 64, parts[0]);
                rule.weight_min = if_font_weight_from_css(@ptrCast(&buf), 400);
                rule.weight_max = rule.weight_min;
            }
            if (np >= 2) {
                var buf: [64]u8 = undefined;
                fontCopyTo(&buf, 64, parts[1]);
                rule.weight_max = if_font_weight_from_css(@ptrCast(&buf), 400);
            }
            if (rule.weight_max < rule.weight_min) {
                const tmp = rule.weight_min;
                rule.weight_min = rule.weight_max;
                rule.weight_max = tmp;
            }
        } else if (eqCiText(prop, "font-style")) {
            var buf: [128]u8 = undefined;
            fontCopyTo(&buf, 128, value);
            rule.style = if_font_style_from_css(@ptrCast(&buf), null);
        } else if (eqCiText(prop, "font-stretch") or eqCiText(prop, "font-width")) {
            var parts: [2][]const u8 = .{ value, "" };
            var np: usize = 1;
            for (value, 0..) |ch, i| {
                if (fontIsSpace(ch)) {
                    parts[0] = fontTrim(value[0..i]);
                    parts[1] = fontTrim(value[i + 1 ..]);
                    np = 2;
                    break;
                }
            }
            var buf: [64]u8 = undefined;
            fontCopyTo(&buf, 64, parts[0]);
            rule.stretch_min = if_font_stretch_from_css(@ptrCast(&buf));
            rule.stretch_max = rule.stretch_min;
            if (np == 2 and parts[1].len > 0) {
                fontCopyTo(&buf, 64, parts[1]);
                rule.stretch_max = if_font_stretch_from_css(@ptrCast(&buf));
            }
            if (rule.stretch_max < rule.stretch_min) {
                const tmp = rule.stretch_min;
                rule.stretch_min = rule.stretch_max;
                rule.stretch_max = tmp;
            }
        } else if (eqCiText(prop, "unicode-range")) {
            var parts: [32][]const u8 = undefined;
            const np = fontSplitTop(value, ',', &parts);
            var count: c_int = 0;
            for (parts[0..@min(np, 32)]) |part_in| {
                if (count >= 8) break;
                var part = fontTrim(part_in);
                if (part.len < 2 or (part[0] != 'U' and part[0] != 'u') or part[1] != '+') continue;
                part = part[2..];
                var dash: ?usize = null;
                for (part, 0..) |ch, i| if (ch == '-') {
                    dash = i;
                };
                const parse_hex = struct {
                    fn f(s: []const u8, wild_lo: bool) ?u32 {
                        if (s.len == 0 or s.len > 6) return null;
                        var v: u32 = 0;
                        for (s) |ch| {
                            v *= 16;
                            if (ch == '?') {
                                v += if (wild_lo) 0 else 15;
                            } else if (ch >= '0' and ch <= '9') {
                                v += ch - '0';
                            } else if (ch >= 'a' and ch <= 'f') {
                                v += ch - 'a' + 10;
                            } else if (ch >= 'A' and ch <= 'F') {
                                v += ch - 'A' + 10;
                            } else return null;
                        }
                        return v;
                    }
                }.f;
                if (dash) |di| {
                    const lo = parse_hex(fontTrim(part[0..di]), true) orelse continue;
                    const hi = parse_hex(fontTrim(part[di + 1 ..]), false) orelse continue;
                    rule.unicode_ranges[@intCast(count)] = .{ lo, hi };
                } else {
                    const lo = parse_hex(part, true) orelse continue;
                    const hi = parse_hex(part, false) orelse continue;
                    rule.unicode_ranges[@intCast(count)] = .{ lo, hi };
                }
                count += 1;
            }
            rule.unicode_count = count;
        } else if (eqCiText(prop, "font-display")) {
            rule.font_display = if (eqCiText(value, "block")) 1 else if (eqCiText(value, "swap")) 2 else if (eqCiText(value, "fallback")) 3 else if (eqCiText(value, "optional")) 4 else 0;
        } else if (eqCiText(prop, "ascent-override")) {
            rule.ascent_override = fontParsePercentOrNumber(value);
        } else if (eqCiText(prop, "descent-override")) {
            rule.descent_override = fontParsePercentOrNumber(value);
        } else if (eqCiText(prop, "line-gap-override")) {
            rule.line_gap_override = fontParsePercentOrNumber(value);
        } else if (eqCiText(prop, "size-adjust")) {
            const v = fontParsePercentOrNumber(value);
            if (v > 0) rule.size_adjust = v;
        }
    }
    return have_family and have_src;
}
export fn if_font_parse_font_face(css: ?[*:0]const u8, out: ?[*]FontFaceRule, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = css orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    const whole = text[0..c.strlen(text)];
    var pos: usize = 0;
    var count: usize = 0;
    while (pos + 10 <= whole.len) {
        if (whole[pos] != '@' or !eqCiText(whole[pos + 1 .. pos + 10], "font-face")) {
            pos += 1;
            continue;
        }
        var j = pos + 10;
        if (j < whole.len and ((whole[j] >= 'a' and whole[j] <= 'z') or (whole[j] >= 'A' and whole[j] <= 'Z') or whole[j] == '-')) {
            pos += 1;
            continue;
        }
        while (j < whole.len and fontIsSpace(whole[j])) j += 1;
        if (j >= whole.len or whole[j] != '{') {
            pos += 1;
            continue;
        }
        const block_start = j + 1;
        var depth: i32 = 1;
        j += 1;
        var quote: u8 = 0;
        while (j < whole.len and depth > 0) : (j += 1) {
            const ch = whole[j];
            if (quote != 0) {
                if (ch == '\\') j += 1 else if (ch == quote) quote = 0;
            } else if (ch == '"' or ch == '\'') {
                quote = ch;
            } else if (ch == '{') {
                depth += 1;
            } else if (ch == '}') {
                depth -= 1;
            }
        }
        if (depth != 0) return abi.ERR_PARSE;
        var rule: FontFaceRule = undefined;
        if (fontFaceParseBlock(whole[block_start .. j - 1], &rule)) {
            if (out) |arr| {
                if (count >= cap) return abi.ERR_INVALID;
                arr[count] = rule;
            }
            count += 1;
        }
        pos = j;
    }
    len_ptr.* = count;
    return abi.OK;
}
export fn if_font_face_matches(rule: ?*const FontFaceRule, family: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, codepoint: u32) callconv(.c) bool {
    const r = rule orelse return false;
    const fam = family orelse return false;
    if (!eqCiText(fontTrim(fam[0..c.strlen(fam)]), fontSliceZ(&r.family))) return false;
    const wanted_weight = if (weight <= 0) 400 else weight;
    if (wanted_weight < r.weight_min or wanted_weight > r.weight_max) {
        if (!(r.weight_min == r.weight_max)) return false;
    }
    if (style == 1 and r.style == 0) return false;
    if (style == 0 and r.style != 0) return false;
    if (stretch_percent > 0 and (stretch_percent < r.stretch_min or stretch_percent > r.stretch_max)) {
        if (!(r.stretch_min == r.stretch_max)) return false;
    }
    if (codepoint != 0 and r.unicode_count > 0) {
        var inside = false;
        for (0..@as(usize, @intCast(@min(r.unicode_count, 8)))) |i| {
            if (codepoint >= r.unicode_ranges[i][0] and codepoint <= r.unicode_ranges[i][1]) inside = true;
        }
        if (!inside) return false;
    }
    return true;
}
export fn if_font_face_select(rules: ?[*]const FontFaceRule, count: usize, families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, codepoint: u32, out_index: ?*usize) callconv(.c) c_int {
    const list = rules orelse return abi.ERR_INVALID;
    const families = families_css orelse return abi.ERR_INVALID;
    const o = out_index orelse return abi.ERR_INVALID;
    var names: [32][128]u8 = undefined;
    var n_names: usize = 0;
    if (if_font_parse_family_list(families, &names, 32, &n_names) != abi.OK) return abi.ERR_PARSE;
    const wanted_weight: i32 = if (weight <= 0) 400 else @min(weight, 1000);
    for (0..n_names) |fi| {
        const family = fontSliceZ(&names[fi]);
        var best: ?usize = null;
        var best_stretch: f32 = 1e30;
        var best_style: i64 = 1 << 40;
        var best_weight: i64 = 1 << 40;
        for (0..count) |i| {
            const r = &list[i];
            if (!eqCiText(family, fontSliceZ(&r.family))) continue;
            if (codepoint != 0 and r.unicode_count > 0) {
                var inside = false;
                for (0..@as(usize, @intCast(@min(r.unicode_count, 8)))) |ri| {
                    if (codepoint >= r.unicode_ranges[ri][0] and codepoint <= r.unicode_ranges[ri][1]) inside = true;
                }
                if (!inside) continue;
            }
            var stretch_dist: f32 = 0;
            if (stretch_percent > 0) {
                if (stretch_percent < r.stretch_min) stretch_dist = r.stretch_min - stretch_percent;
                if (stretch_percent > r.stretch_max) stretch_dist = stretch_percent - r.stretch_max;
            }
            const s_rank = styleRank(style, r.style == 1, r.style == 2);
            const effective_weight = @min(@max(wanted_weight, r.weight_min), r.weight_max);
            const w_rank = weightRank(wanted_weight, effective_weight);
            const better = best == null or stretch_dist < best_stretch - 0.001 or (@abs(stretch_dist - best_stretch) <= 0.001 and (s_rank < best_style or (s_rank == best_style and w_rank < best_weight)));
            if (better) {
                best = i;
                best_stretch = stretch_dist;
                best_style = s_rank;
                best_weight = w_rank;
            }
        }
        if (best) |idx| {
            o.* = idx;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}

pub const FaceDescriptor = extern struct {
    family: [128]u8,
    weight_min: c_int,
    weight_max: c_int,
    style: c_int,
    stretch_min: f32,
    stretch_max: f32,
    unicode_ranges: [8][2]u32,
    unicode_count: c_int,
    font_display: c_int,
    size_adjust: f32,
    ascent_override: f32,
    descent_override: f32,
    line_gap_override: f32,
};
export fn if_font_set_face_descriptor(font: ?*Font, desc: ?*const FaceDescriptor) callconv(.c) c_int {
    resolve_cache = @splat(.{});
    chain_lookup_generation += 1;
    font_mutation_generation += 1;
    if_text_measure_cache_clear();
    const f = font orelse return abi.ERR_INVALID;
    const d = desc orelse return abi.ERR_INVALID;
    if (d.weight_min < 0 or d.weight_max < d.weight_min or d.weight_max > 1000) return abi.ERR_INVALID;
    if (d.style < -1 or d.style > 2) return abi.ERR_INVALID;
    if (d.unicode_count < 0 or d.unicode_count > 8) return abi.ERR_INVALID;
    for (0..@as(usize, @intCast(d.unicode_count))) |i| {
        if (d.unicode_ranges[i][0] > d.unicode_ranges[i][1] or d.unicode_ranges[i][1] > 0x10FFFF) return abi.ERR_INVALID;
    }
    c.free(@ptrCast(f.face_family));
    f.face_family = null;
    const fam = fontSliceZ(&d.family);
    if (fam.len > 0) {
        const raw = c.malloc(fam.len + 1) orelse return abi.ERR_OOM;
        _ = c.memcpy(raw, fam.ptr, fam.len + 1);
        f.face_family = @ptrCast(raw);
    }
    f.face_weight_min = d.weight_min;
    f.face_weight_max = d.weight_max;
    f.face_style = d.style;
    f.face_stretch_min = d.stretch_min;
    f.face_stretch_max = if (d.stretch_max >= d.stretch_min) d.stretch_max else d.stretch_min;
    f.face_unicode = d.unicode_ranges;
    f.face_unicode_count = @intCast(d.unicode_count);
    f.face_display = d.font_display;
    f.face_size_adjust = if (d.size_adjust > 0) d.size_adjust else 100;
    f.face_ascent_override = d.ascent_override;
    f.face_descent_override = d.descent_override;
    f.face_line_gap_override = d.line_gap_override;
    return abi.OK;
}
export fn if_font_get_face_descriptor(font: ?*const Font, out: ?*FaceDescriptor) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(o, 0, @sizeOf(FaceDescriptor));
    if (f.face_family) |fam| fontCopyTo(&o.family, 128, fam[0..c.strlen(fam)]);
    o.weight_min = f.face_weight_min;
    o.weight_max = f.face_weight_max;
    o.style = f.face_style;
    o.stretch_min = f.face_stretch_min;
    o.stretch_max = f.face_stretch_max;
    o.unicode_ranges = f.face_unicode;
    o.unicode_count = @intCast(f.face_unicode_count);
    o.font_display = f.face_display;
    o.size_adjust = f.face_size_adjust;
    o.ascent_override = f.face_ascent_override;
    o.descent_override = f.face_descent_override;
    o.line_gap_override = f.face_line_gap_override;
    return abi.OK;
}
export fn if_font_clone(font: ?*const Font, out: ?*?*Font) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = null;
    const rc = if (f.shared) |shared| blk: {
        shared.refs += 1;
        break :blk parseFontData(shared.data, shared.len, shared.map_len, f.face_index, o, shared);
    } else if_font_load_memory(f.data, f.len, f.face_index, o);
    if (rc != abi.OK or o.* == null) return rc;
    const nf = o.*.?;
    nf.synth_bold = f.synth_bold;
    nf.synth_oblique_deg = f.synth_oblique_deg;
    if (!varCoordsExtend(nf, f.var_coord_count)) {
        destroyFont(nf);
        o.* = null;
        return abi.ERR_OOM;
    }
    for (0..f.var_coord_count) |i| varCoordSet(nf, i, varCoordAt(f, i));
    var desc: FaceDescriptor = undefined;
    if (if_font_get_face_descriptor(f, &desc) == abi.OK) {
        _ = if_font_set_face_descriptor(nf, &desc);
    }
    return abi.OK;
}
export fn if_font_face_allows_codepoint(font: ?*const Font, codepoint: u32) callconv(.c) bool {
    const f = font orelse return false;
    return faceAllowsCodepoint(f, codepoint);
}
export fn if_font_parse_shorthand(css: ?[*:0]const u8, parent_size: f32, out_style: ?*c_int, out_weight: ?*c_int, out_size: ?*f32, out_line_height: ?*f32, out_family: ?[*]u8, family_cap: usize) callconv(.c) c_int {
    const text = css orelse return abi.ERR_INVALID;
    const whole = fontTrim(text[0..c.strlen(text)]);
    const base_size: f32 = if (parent_size > 0) parent_size else 16;
    if (out_style) |o| o.* = 0;
    if (out_weight) |o| o.* = 400;
    if (out_size) |o| o.* = base_size;
    if (out_line_height) |o| o.* = -1;
    if (eqCiText(whole, "inherit") or eqCiText(whole, "initial") or eqCiText(whole, "unset")) return abi.ERR_UNSUPPORTED;
    const system_fonts = [_][]const u8{ "caption", "icon", "menu", "message-box", "small-caption", "status-bar" };
    for (system_fonts) |name| {
        if (eqCiText(whole, name)) {
            if (out_family) |fam| {
                if (family_cap > 0) fontCopyTo(fam, family_cap, "system-ui");
            }
            return abi.OK;
        }
    }
    var pos: usize = 0;
    var saw_size = false;
    while (pos < whole.len) {
        while (pos < whole.len and fontIsSpace(whole[pos])) pos += 1;
        const start = pos;
        while (pos < whole.len and !fontIsSpace(whole[pos])) pos += 1;
        const token = whole[start..pos];
        if (token.len == 0) break;
        if (eqCiText(token, "italic")) {
            if (out_style) |o| o.* = 1;
            continue;
        }
        if (eqCiText(token, "oblique")) {
            if (out_style) |o| o.* = 2;
            continue;
        }
        if (eqCiText(token, "normal") or eqCiText(token, "small-caps")) continue;
        if (eqCiText(token, "bold")) {
            if (out_weight) |o| o.* = 700;
            continue;
        }
        if (eqCiText(token, "bolder") or eqCiText(token, "lighter")) {
            var buf: [32]u8 = undefined;
            fontCopyTo(&buf, 32, token);
            if (out_weight) |o| o.* = if_font_weight_from_css(@ptrCast(&buf), 400);
            continue;
        }
        var slash: ?usize = null;
        for (token, 0..) |ch, i| if (ch == '/') {
            slash = i;
        };
        const size_part = if (slash) |si| token[0..si] else token;
        var size: f32 = -1;
        const size_keywords = [_]struct { name: []const u8, v: f32 }{
            .{ .name = "xx-small", .v = 9 }, .{ .name = "x-small", .v = 10 }, .{ .name = "small", .v = 13 },
            .{ .name = "medium", .v = 16 }, .{ .name = "large", .v = 18 }, .{ .name = "x-large", .v = 24 },
            .{ .name = "xx-large", .v = 32 }, .{ .name = "xxx-large", .v = 48 },
        };
        for (size_keywords) |e| if (eqCiText(size_part, e.name)) {
            size = e.v;
        };
        if (eqCiText(size_part, "smaller")) size = base_size / 1.2;
        if (eqCiText(size_part, "larger")) size = base_size * 1.2;
        if (size < 0) {
            const num = fontParsePercentOrNumber(size_part);
            if (num > 0) {
                if (size_part.len >= 2 and eqCiText(size_part[size_part.len - 2 ..], "px")) size = num else if (size_part.len >= 3 and eqCiText(size_part[size_part.len - 3 ..], "rem")) size = num * 16 else if (size_part.len >= 2 and eqCiText(size_part[size_part.len - 2 ..], "em")) size = num * base_size else if (size_part.len >= 1 and size_part[size_part.len - 1] == '%') size = num * base_size / 100 else if (size_part.len >= 2 and eqCiText(size_part[size_part.len - 2 ..], "pt")) size = num * 96.0 / 72.0;
            }
        }
        if (size > 0) {
            saw_size = true;
            if (out_size) |o| o.* = size;
            if (slash) |si| {
                const lh = token[si + 1 ..];
                if (!eqCiText(lh, "normal")) {
                    const num = fontParsePercentOrNumber(lh);
                    if (num > 0) {
                        if (out_line_height) |o| {
                            if (lh.len >= 2 and eqCiText(lh[lh.len - 2 ..], "px")) o.* = num / size else if (lh[lh.len - 1] == '%') o.* = num / 100 else o.* = num;
                        }
                    }
                }
            }
            break;
        }
        const weight_num = fontParsePercentOrNumber(token);
        if (weight_num >= 1 and weight_num <= 1000 and token[0] >= '0' and token[0] <= '9') {
            if (out_weight) |o| o.* = @intFromFloat(weight_num);
            continue;
        }
        return abi.ERR_PARSE;
    }
    if (!saw_size) return abi.ERR_PARSE;
    while (pos < whole.len and fontIsSpace(whole[pos])) pos += 1;
    if (pos >= whole.len) return abi.ERR_PARSE;
    if (out_family) |fam| {
        if (family_cap == 0) return abi.ERR_INVALID;
        fontCopyTo(fam, family_cap, whole[pos..]);
    }
    return abi.OK;
}
fn fixed1616At(f: *const Font, off: usize) f32 {
    return @as(f32, @floatFromInt(@as(i32, @bitCast(rd32(f, off))))) / 65536.0;
}
fn f2dot14At(f: *const Font, off: usize) f32 {
    return @as(f32, @floatFromInt(rdi16(f, off))) / 16384.0;
}
fn varCoordAt(f: *const Font, i: usize) f32 {
    if (i >= f.var_coord_count) return 0;
    if (f.var_coords_heap) |heap| return heap[i];
    return if (i < 256) f.var_coords[i] else 0;
}
fn varCoordsPtr(f: *const Font) ?[*]const f32 {
    if (f.var_coord_count == 0) return null;
    if (f.var_coords_heap) |heap| return heap;
    return &f.var_coords;
}
fn varCoordSet(f: *Font, i: usize, v: f32) void {
    if (i >= f.var_coord_count) return;
    if (f.var_coords_heap) |heap| {
        heap[i] = v;
    } else if (i < 256) {
        f.var_coords[i] = v;
    }
}
fn varCoordsExtend(f: *Font, count: u32) bool {
    if (f.var_coord_count >= count) return true;
    if (count <= 256 and f.var_coords_heap == null) {
        for (f.var_coord_count..count) |i| f.var_coords[i] = 0;
        f.var_coord_count = count;
        return true;
    }
    if (f.var_coords_heap != null and f.var_coords_cap >= count) {
        for (f.var_coord_count..count) |i| f.var_coords_heap.?[i] = 0;
        f.var_coord_count = count;
        return true;
    }
    const raw = c.calloc(count, @sizeOf(f32)) orelse return false;
    const heap: [*]f32 = @ptrCast(@alignCast(raw));
    for (0..f.var_coord_count) |i| heap[i] = varCoordAt(f, i);
    c.free(@ptrCast(f.var_coords_heap));
    f.var_coords_heap = heap;
    f.var_coords_cap = count;
    f.var_coord_count = count;
    return true;
}
fn varActive(f: *const Font) bool {
    for (0..f.var_coord_count) |i| {
        if (varCoordAt(f, i) != 0) return true;
    }
    return false;
}
fn fvarAxisCount(f: *const Font) u32 {
    if (!f.fvar.present or f.fvar.len < 16) return 0;
    return rd16(f, f.fvar.off + 8);
}
fn fvarAxisRec(f: *const Font, axis: u32) ?usize {
    if (axis >= fvarAxisCount(f)) return null;
    const axes_off = rd16(f, f.fvar.off + 4);
    const axis_size = rd16(f, f.fvar.off + 10);
    if (axes_off == 0 or axis_size < 20) return null;
    const rec = f.fvar.off + axes_off + @as(usize, axis) * axis_size;
    if (rec + 20 > f.fvar.off + f.fvar.len) return null;
    return rec;
}
fn normalizeAxisValue(f: *const Font, axis: u32, value: f32) f32 {
    const rec = fvarAxisRec(f, axis) orelse return 0;
    const mn = fixed1616At(f, rec + 4);
    const def = fixed1616At(f, rec + 8);
    const mx = fixed1616At(f, rec + 12);
    const v = @min(@max(value, mn), mx);
    var norm: f32 = 0;
    if (v < def) {
        norm = if (def > mn) (v - def) / (def - mn) else 0;
    } else if (v > def) {
        norm = if (mx > def) (v - def) / (mx - def) else 0;
    }
    return avarMap(f, axis, @min(@max(norm, -1), 1));
}
fn avarMap(f: *const Font, axis: u32, norm_in: f32) f32 {
    if (!f.avar.present or f.avar.len < 8) return norm_in;
    const axis_count = rd16(f, f.avar.off + 6);
    if (axis >= axis_count) return norm_in;
    var pos = f.avar.off + 8;
    var a: u32 = 0;
    while (a < axis_count) : (a += 1) {
        if (pos + 2 > f.avar.off + f.avar.len) return norm_in;
        const count = rd16(f, pos);
        pos += 2;
        if (a == axis) {
            if (count == 0) return norm_in;
            var prev_from: f32 = -1;
            var prev_to: f32 = -1;
            var i: u32 = 0;
            while (i < count) : (i += 1) {
                const rec = pos + @as(usize, i) * 4;
                if (rec + 4 > f.avar.off + f.avar.len) return norm_in;
                const from = f2dot14At(f, rec);
                const to = f2dot14At(f, rec + 2);
                if (norm_in <= from) {
                    if (from == prev_from) return to;
                    const t = (norm_in - prev_from) / (from - prev_from);
                    return prev_to + t * (to - prev_to);
                }
                prev_from = from;
                prev_to = to;
            }
            return prev_to;
        }
        pos += @as(usize, count) * 4;
    }
    return norm_in;
}
fn regionScalar(f: *const Font, region_list: usize, region_index: u32) f32 {
    if (region_list == 0 or region_list + 4 > f.len) return 0;
    const axis_count = rd16(f, region_list);
    const region_count = rd16(f, region_list + 2);
    if (region_index >= region_count or axis_count == 0) return 0;
    const rec = region_list + 4 + @as(usize, region_index) * @as(usize, axis_count) * 6;
    if (rec + @as(usize, axis_count) * 6 > f.len) return 0;
    var scalar: f32 = 1;
    var axis: u32 = 0;
    while (axis < axis_count) : (axis += 1) {
        const start = f2dot14At(f, rec + @as(usize, axis) * 6);
        const peak = f2dot14At(f, rec + @as(usize, axis) * 6 + 2);
        const end = f2dot14At(f, rec + @as(usize, axis) * 6 + 4);
        const coord: f32 = varCoordAt(f, axis);
        if (peak == 0) continue;
        if (coord == peak) continue;
        if (coord < start or coord > end or (coord < 0 and peak > 0) or (coord > 0 and peak < 0)) return 0;
        if (coord < peak) {
            scalar *= if (peak > start) (coord - start) / (peak - start) else 0;
        } else {
            scalar *= if (end > peak) (end - coord) / (end - peak) else 0;
        }
    }
    return scalar;
}
fn varStoreRegionList(f: *const Font, store: usize) usize {
    if (store == 0 or store + 8 > f.len) return 0;
    const off = rd32(f, store + 2);
    if (off == 0 or store + off + 4 > f.len) return 0;
    return store + off;
}
fn varStoreDelta(f: *const Font, store: usize, outer: u32, inner: u32) f32 {
    if (store == 0 or store + 8 > f.len or !varActive(f)) return 0;
    const data_count = rd16(f, store + 6);
    if (outer >= data_count) return 0;
    const data_off_rel = rd32(f, store + 8 + @as(usize, outer) * 4);
    if (data_off_rel == 0) return 0;
    const data = store + data_off_rel;
    if (data + 6 > f.len) return 0;
    const item_count = rd16(f, data);
    if (inner >= item_count) return 0;
    const word_delta = rd16(f, data + 2);
    const long_words = (word_delta & 0x8000) != 0;
    const word_count = word_delta & 0x7FFF;
    const region_count = rd16(f, data + 4);
    if (region_count == 0 or region_count > 4096 or word_count > region_count) return 0;
    const region_list = varStoreRegionList(f, store);
    if (region_list == 0) return 0;
    const word_size: usize = if (long_words) 4 else 2;
    const row_size = @as(usize, word_count) * word_size + @as(usize, region_count - word_count);
    const row = data + 6 + @as(usize, region_count) * 2 + @as(usize, inner) * row_size;
    if (row + row_size > f.len) return 0;
    var total: f32 = 0;
    var ri: u32 = 0;
    while (ri < region_count) : (ri += 1) {
        const region_index = rd16(f, data + 6 + @as(usize, ri) * 2);
        const scalar = regionScalar(f, region_list, region_index);
        if (scalar == 0) continue;
        var delta: i32 = 0;
        if (ri < word_count) {
            if (long_words) {
                delta = @bitCast(rd32(f, row + @as(usize, ri) * 4));
            } else {
                delta = rdi16(f, row + @as(usize, ri) * 2);
            }
        } else {
            const b: i32 = @intCast(rd8(f, row + @as(usize, word_count) * word_size + (ri - word_count)));
            delta = if (b >= 128) b - 256 else b;
        }
        total += scalar * @as(f32, @floatFromInt(delta));
    }
    return total;
}
fn varStoreRegionCount(f: *const Font, store: usize, outer: u32) u32 {
    if (store == 0 or store + 8 > f.len) return 0;
    const data_count = rd16(f, store + 6);
    if (outer >= data_count) return 0;
    const rel = rd32(f, store + 8 + @as(usize, outer) * 4);
    if (rel == 0) return 0;
    const data = store + rel;
    if (data + 6 > f.len) return 0;
    return rd16(f, data + 4);
}
fn deltaSetIndex(f: *const Font, map_off: usize, index: u32, out_outer: *u32, out_inner: *u32) bool {
    out_outer.* = 0;
    out_inner.* = index;
    if (map_off == 0 or map_off + 4 > f.len) return true;
    const format = rd8(f, map_off);
    const entry_format = rd8(f, map_off + 1);
    const inner_bits: u32 = (entry_format & 0x0F) + 1;
    const entry_size: usize = ((entry_format >> 4) & 0x03) + 1;
    var count: u32 = 0;
    var data: usize = 0;
    if (format == 0) {
        count = rd16(f, map_off + 2);
        data = map_off + 4;
    } else if (format == 1) {
        if (map_off + 6 > f.len) return false;
        count = rd32(f, map_off + 2);
        data = map_off + 6;
    } else {
        return false;
    }
    if (count == 0) return true;
    const use_index = @min(index, count - 1);
    const rec = data + @as(usize, use_index) * entry_size;
    if (rec + entry_size > f.len) return false;
    var value: u32 = 0;
    var i: usize = 0;
    while (i < entry_size) : (i += 1) value = (value << 8) | rd8(f, rec + i);
    out_outer.* = value >> @intCast(inner_bits);
    out_inner.* = value & ((@as(u32, 1) << @intCast(inner_bits)) - 1);
    return true;
}
fn metricVarDelta(f: *const Font, table: Table, gid: u32, which: u32) f32 {
    if (!table.present or table.len < 20 or !varActive(f)) return 0;
    const store_rel = rd32(f, table.off + 4);
    if (store_rel == 0) return 0;
    const map_rel = rd32(f, table.off + 8 + @as(usize, which) * 4);
    var outer: u32 = 0;
    var inner: u32 = gid;
    if (map_rel != 0) {
        if (!deltaSetIndex(f, table.off + map_rel, gid, &outer, &inner)) return 0;
    }
    return varStoreDelta(f, table.off + store_rel, outer, inner);
}
fn hvarDelta(f: *const Font, gid: u32, which: u32) f32 {
    return metricVarDelta(f, f.hvar, gid, which);
}
fn vvarDelta(f: *const Font, gid: u32, which: u32) f32 {
    return metricVarDelta(f, f.vvar, gid, which);
}
fn tupleScalar(f: *const Font, peak: []const f32, start: ?[]const f32, end: ?[]const f32) f32 {
    var scalar: f32 = 1;
    for (peak, 0..) |pk, axis| {
        if (pk == 0) continue;
        const coord: f32 = varCoordAt(f, axis);
        if (coord == pk) continue;
        const lo = if (start) |s| s[axis] else if (pk < 0) pk else 0;
        const hi = if (end) |e| e[axis] else if (pk > 0) pk else 0;
        if (coord < lo or coord > hi or (coord < 0 and pk > 0) or (coord > 0 and pk < 0)) return 0;
        if (coord < pk) {
            scalar *= if (pk > lo) (coord - lo) / (pk - lo) else 0;
        } else {
            scalar *= if (hi > pk) (hi - coord) / (hi - pk) else 0;
        }
    }
    return scalar;
}
fn gvarGlyphData(f: *const Font, gid: u32, out_start: *usize, out_len: *usize) bool {
    out_start.* = 0;
    out_len.* = 0;
    if (!f.gvar.present or f.gvar.len < 20 or gid >= f.num_glyphs) return false;
    const glyph_count = rd16(f, f.gvar.off + 12);
    if (gid >= glyph_count) return false;
    const flags = rd16(f, f.gvar.off + 14);
    const array_off = rd32(f, f.gvar.off + 16);
    if (array_off == 0) return false;
    const offsets = f.gvar.off + 20;
    var start_rel: usize = 0;
    var end_rel: usize = 0;
    if ((flags & 1) != 0) {
        if (offsets + (@as(usize, gid) + 2) * 4 > f.gvar.off + f.gvar.len) return false;
        start_rel = rd32(f, offsets + @as(usize, gid) * 4);
        end_rel = rd32(f, offsets + (@as(usize, gid) + 1) * 4);
    } else {
        if (offsets + (@as(usize, gid) + 2) * 2 > f.gvar.off + f.gvar.len) return false;
        start_rel = rd16(f, offsets + @as(usize, gid) * 2) * 2;
        end_rel = rd16(f, offsets + (@as(usize, gid) + 1) * 2) * 2;
    }
    if (end_rel <= start_rel) return false;
    const start = f.gvar.off + array_off + start_rel;
    if (start + (end_rel - start_rel) > f.gvar.off + f.gvar.len) return false;
    out_start.* = start;
    out_len.* = end_rel - start_rel;
    return true;
}
fn readPackedPoints(f: *const Font, pos_in: usize, limit: usize, total_points: usize, points: *Vec(u32)) ?usize {
    var pos = pos_in;
    if (pos >= limit) return null;
    const first = rd8(f, pos);
    pos += 1;
    var count: usize = 0;
    if (first == 0) {
        count = total_points;
        var i: usize = 0;
        while (i < count) : (i += 1) {
            if (!points.push(@intCast(i))) return null;
        }
        return pos;
    }
    if ((first & 0x80) != 0) {
        if (pos >= limit) return null;
        count = ((first & 0x7F) << 8) | rd8(f, pos);
        pos += 1;
    } else {
        count = first;
    }
    if (count > total_points + 4 or count > 100000) return null;
    var value: u32 = 0;
    var got: usize = 0;
    while (got < count) {
        if (pos >= limit) return null;
        const control = rd8(f, pos);
        pos += 1;
        const run = (control & 0x7F) + 1;
        const words = (control & 0x80) != 0;
        var i: u32 = 0;
        while (i < run and got < count) : (i += 1) {
            if (words) {
                if (pos + 2 > limit) return null;
                value += rd16(f, pos);
                pos += 2;
            } else {
                if (pos >= limit) return null;
                value += rd8(f, pos);
                pos += 1;
            }
            if (!points.push(value)) return null;
            got += 1;
        }
    }
    return pos;
}
fn readPackedDeltas(f: *const Font, pos_in: usize, limit: usize, count: usize, scalar: f32, out: []f32) ?usize {
    var pos = pos_in;
    var got: usize = 0;
    while (got < count) {
        if (pos >= limit) return null;
        const control = rd8(f, pos);
        pos += 1;
        const run = @min((control & 0x3F) + 1, count - got);
        if ((control & 0x80) != 0) {
            var i: usize = 0;
            while (i < run) : (i += 1) out[got + i] = 0;
            got += run;
        } else if ((control & 0x40) != 0) {
            var i: usize = 0;
            while (i < run) : (i += 1) {
                if (pos + 2 > limit) return null;
                out[got + i] = @as(f32, @floatFromInt(rdi16(f, pos))) * scalar;
                pos += 2;
            }
            got += run;
        } else {
            var i: usize = 0;
            while (i < run) : (i += 1) {
                if (pos >= limit) return null;
                const b: i32 = @intCast(rd8(f, pos));
                pos += 1;
                out[got + i] = @as(f32, @floatFromInt(if (b >= 128) b - 256 else b)) * scalar;
            }
            got += run;
        }
    }
    return pos;
}
fn gvarDeltas(f: *const Font, gid: u32, total_points: usize, dx: []f32, dy: []f32, touched: []bool) bool {
    if (!varActive(f) or total_points == 0 or total_points > 100000) return false;
    var start: usize = 0;
    var length: usize = 0;
    if (!gvarGlyphData(f, gid, &start, &length)) return false;
    const axis_count = rd16(f, f.gvar.off + 4);
    const shared_count = rd16(f, f.gvar.off + 6);
    const shared_off = rd32(f, f.gvar.off + 8);
    if (axis_count == 0 or start + 4 > start + length) return false;
    const tuple_count_raw = rd16(f, start);
    const tuple_count = tuple_count_raw & 0x0FFF;
    const shared_points_flag = (tuple_count_raw & 0x8000) != 0;
    const data_off = rd16(f, start + 2);
    if (data_off == 0 or start + data_off > start + length) return false;
    var header_pos = start + 4;
    var data_pos = start + data_off;
    const limit = start + length;
    var shared_points = Vec(u32){};
    defer shared_points.deinit();
    if (shared_points_flag) {
        data_pos = readPackedPoints(f, data_pos, limit, total_points, &shared_points) orelse return false;
    }
    const tuple_raw = c.calloc(@as(usize, axis_count) * 3, @sizeOf(f32)) orelse return false;
    defer c.free(tuple_raw);
    const tuple_buf: [*]f32 = @ptrCast(@alignCast(tuple_raw));
    var any = false;
    var t: u32 = 0;
    while (t < tuple_count) : (t += 1) {
        if (header_pos + 4 > limit) return any;
        const var_data_size = rd16(f, header_pos);
        const tuple_index = rd16(f, header_pos + 2);
        header_pos += 4;
        const peak = tuple_buf[0..axis_count];
        const start_coords = tuple_buf[axis_count .. axis_count * 2];
        const end_coords = tuple_buf[axis_count * 2 .. axis_count * 3];
        for (peak) |*v| v.* = 0;
        for (start_coords) |*v| v.* = 0;
        for (end_coords) |*v| v.* = 0;
        var has_intermediate = false;
        if ((tuple_index & 0x8000) != 0) {
            var axis: u32 = 0;
            while (axis < axis_count) : (axis += 1) {
                if (header_pos + 2 > limit) return any;
                peak[axis] = f2dot14At(f, header_pos);
                header_pos += 2;
            }
        } else {
            const shared_index = tuple_index & 0x0FFF;
            if (shared_index >= shared_count or shared_off == 0) {
                data_pos += var_data_size;
                continue;
            }
            const rec = f.gvar.off + shared_off + @as(usize, shared_index) * @as(usize, axis_count) * 2;
            var axis: u32 = 0;
            while (axis < axis_count) : (axis += 1) {
                peak[axis] = f2dot14At(f, rec + @as(usize, axis) * 2);
            }
        }
        if ((tuple_index & 0x4000) != 0) {
            has_intermediate = true;
            var axis: u32 = 0;
            while (axis < axis_count) : (axis += 1) {
                if (header_pos + 2 > limit) return any;
                start_coords[axis] = f2dot14At(f, header_pos);
                header_pos += 2;
            }
            axis = 0;
            while (axis < axis_count) : (axis += 1) {
                if (header_pos + 2 > limit) return any;
                end_coords[axis] = f2dot14At(f, header_pos);
                header_pos += 2;
            }
        }
        const scalar = tupleScalar(f, peak[0..axis_count], if (has_intermediate) start_coords[0..axis_count] else null, if (has_intermediate) end_coords[0..axis_count] else null);
        const tuple_limit = @min(data_pos + var_data_size, limit);
        if (scalar != 0) {
            var points = Vec(u32){};
            defer points.deinit();
            var pos = data_pos;
            var use_points: []const u32 = undefined;
            if ((tuple_index & 0x2000) != 0) {
                pos = readPackedPoints(f, pos, tuple_limit, total_points, &points) orelse return any;
                use_points = if (points.len > 0) points.items.?[0..points.len] else &.{};
            } else if (shared_points_flag) {
                use_points = if (shared_points.len > 0) shared_points.items.?[0..shared_points.len] else &.{};
            } else {
                var i: usize = 0;
                while (i < total_points) : (i += 1) {
                    if (!points.push(@intCast(i))) return any;
                }
                use_points = points.items.?[0..points.len];
            }
            const n = use_points.len;
            if (n > 0 and n <= 100000) {
                const raw = c.calloc(n * 2, @sizeOf(f32)) orelse return any;
                defer c.free(raw);
                const tmp: [*]f32 = @ptrCast(@alignCast(raw));
                const after_x = readPackedDeltas(f, pos, tuple_limit, n, scalar, tmp[0..n]);
                if (after_x) |ax| {
                    if (readPackedDeltas(f, ax, tuple_limit, n, scalar, tmp[n .. n * 2])) |_| {
                        for (use_points, 0..) |pt, i| {
                            if (pt < total_points) {
                                dx[pt] += tmp[i];
                                dy[pt] += tmp[n + i];
                                touched[pt] = true;
                                any = true;
                            }
                        }
                    }
                }
            }
        }
        data_pos += var_data_size;
        if (data_pos > limit) break;
    }
    return any;
}
fn glyphPointCount(f: *const Font, gid: u32) usize {
    const loc = glyphOffset(f, gid) orelse return 0;
    if (loc.start == loc.end or loc.end - loc.start < 10) return 0;
    const n_contours = rdi16(f, loc.start);
    if (n_contours >= 0) {
        if (n_contours == 0) return 0;
        const last_end = rd16(f, loc.start + 10 + @as(usize, @intCast(n_contours - 1)) * 2);
        return last_end + 1;
    }
    var pc = loc.start + 10;
    var count: usize = 0;
    var more = true;
    while (more and count < 256) {
        if (pc + 4 > loc.end) break;
        const flags = rd16(f, pc);
        pc += 4;
        pc += if ((flags & 1) != 0) 4 else 2;
        if ((flags & 8) != 0) pc += 2 else if ((flags & 0x40) != 0) pc += 4 else if ((flags & 0x80) != 0) pc += 8;
        count += 1;
        more = (flags & 0x20) != 0;
    }
    return count;
}
fn gvarPhantom(f: *const Font, gid: u32, out_dx: *[4]f32, out_dy: *[4]f32) bool {
    out_dx.* = @splat(0);
    out_dy.* = @splat(0);
    if (!f.gvar.present or !varActive(f)) return false;
    const npts = glyphPointCount(f, gid);
    const total = npts + 4;
    const raw = c.calloc(total * 2, @sizeOf(f32)) orelse return false;
    defer c.free(raw);
    const dx: [*]f32 = @ptrCast(@alignCast(raw));
    const dy = dx + total;
    const traw = c.calloc(total, 1) orelse return false;
    defer c.free(traw);
    const touched: [*]bool = @ptrCast(traw);
    if (!gvarDeltas(f, gid, total, dx[0..total], dy[0..total], touched[0..total])) return false;
    for (0..4) |i| {
        out_dx[i] = dx[npts + i];
        out_dy[i] = dy[npts + i];
    }
    return true;
}
fn iupContour(orig: []const f32, delta: []f32, touched: []const bool) void {
    const n = orig.len;
    if (n == 0) return;
    var any_touched = false;
    for (touched) |t| {
        if (t) any_touched = true;
    }
    if (!any_touched) return;
    var first: usize = 0;
    while (!touched[first]) first += 1;
    var p = first;
    while (true) {
        var q = p;
        while (true) {
            q = (q + 1) % n;
            if (touched[q]) break;
        }
        var i = p;
        while (true) {
            i = (i + 1) % n;
            if (i == q) break;
            if (p == q) {
                delta[i] = delta[p];
                continue;
            }
            const op = orig[p];
            const oq = orig[q];
            const oi = orig[i];
            if (op == oq) {
                delta[i] = if (oi == op) (delta[p] + delta[q]) * 0.5 else if ((oi < op) == (delta[p] < delta[q])) delta[p] else delta[q];
            } else if ((oi >= @min(op, oq)) and (oi <= @max(op, oq))) {
                const t = (oi - op) / (oq - op);
                delta[i] = delta[p] + t * (delta[q] - delta[p]);
            } else {
                delta[i] = if (@abs(oi - op) < @abs(oi - oq)) delta[p] else delta[q];
            }
        }
        if (q == first) break;
        p = q;
    }
}
fn applyGvarSimple(f: *const Font, gid: u32, m: Mat, out: *Outline, base: usize) void {
    if (!f.gvar.present or !varActive(f)) return;
    const npts = out.pts.len - base;
    if (npts == 0 or npts > 100000) return;
    const total = npts + 4;
    const raw = c.calloc(total * 2, @sizeOf(f32)) orelse return;
    defer c.free(raw);
    const dx: [*]f32 = @ptrCast(@alignCast(raw));
    const dy = dx + total;
    const traw = c.calloc(total, 1) orelse return;
    defer c.free(traw);
    const touched: [*]bool = @ptrCast(traw);
    if (!gvarDeltas(f, gid, total, dx[0..total], dy[0..total], touched[0..total])) return;
    const oraw = c.malloc(npts * 2 * @sizeOf(f32)) orelse return;
    defer c.free(oraw);
    const orig: [*]f32 = @ptrCast(@alignCast(oraw));
    for (0..npts) |i| {
        orig[i] = out.pts.at(base + i).x;
        orig[npts + i] = out.pts.at(base + i).y;
    }
    var contour_start: usize = 0;
    for (0..out.ends.len) |ci| {
        const end_abs: usize = out.ends.at(ci);
        if (end_abs < base) continue;
        const end_rel = end_abs - base;
        if (end_rel >= npts or end_rel < contour_start) continue;
        const cnt = end_rel - contour_start + 1;
        iupContour(orig[contour_start .. contour_start + cnt], dx[contour_start .. contour_start + cnt], touched[contour_start .. contour_start + cnt]);
        iupContour(orig[npts + contour_start .. npts + contour_start + cnt], dy[contour_start .. contour_start + cnt], touched[contour_start .. contour_start + cnt]);
        contour_start = end_rel + 1;
    }
    for (0..npts) |i| {
        const p = &out.pts.items.?[base + i];
        p.x += m.a * dx[i] + m.b * dy[i];
        p.y += m.cc * dx[i] + m.d * dy[i];
    }
}
fn applyGvarComposite(f: *const Font, gid: u32, m: Mat, out: *Outline, ranges: *Vec(u32)) void {
    if (!f.gvar.present or !varActive(f)) return;
    const ncomp = ranges.len / 2;
    if (ncomp == 0) return;
    const total = ncomp + 4;
    const raw = c.calloc(total * 2, @sizeOf(f32)) orelse return;
    defer c.free(raw);
    const dx: [*]f32 = @ptrCast(@alignCast(raw));
    const dy = dx + total;
    const traw = c.calloc(total, 1) orelse return;
    defer c.free(traw);
    const touched: [*]bool = @ptrCast(traw);
    if (!gvarDeltas(f, gid, total, dx[0..total], dy[0..total], touched[0..total])) return;
    for (0..ncomp) |ci| {
        if (!touched[ci]) continue;
        const sx = m.a * dx[ci] + m.b * dy[ci];
        const sy = m.cc * dx[ci] + m.d * dy[ci];
        var i: usize = ranges.at(ci * 2);
        const end: usize = ranges.at(ci * 2 + 1);
        while (i < end and i < out.pts.len) : (i += 1) {
            out.pts.items.?[i].x += sx;
            out.pts.items.?[i].y += sy;
        }
    }
}
fn cff2IndexCount(f: *const Font, off: usize) u32 {
    if (off == 0 or off + 4 > f.len) return 0;
    return @min(rd32(f, off), 10000000);
}
fn cff2IndexItem(f: *const Font, off: usize, idx: u32, out_start: *usize, out_len: *usize) bool {
    const count = cff2IndexCount(f, off);
    if (idx >= count or count == 0) return false;
    const off_size = rd8(f, off + 4);
    if (off_size < 1 or off_size > 4) return false;
    const offsets = off + 5;
    const data_start = offsets + (@as(usize, count) + 1) * off_size;
    var starts: [2]usize = .{ 0, 0 };
    for (0..2) |k| {
        var v: usize = 0;
        var j: usize = 0;
        while (j < off_size) : (j += 1) {
            v = (v << 8) | rd8(f, offsets + (@as(usize, idx) + k) * off_size + j);
        }
        starts[k] = v;
    }
    if (starts[0] == 0 or starts[1] < starts[0]) return false;
    const start = data_start + starts[0] - 1;
    const length = starts[1] - starts[0];
    if (start + length > f.len) return false;
    out_start.* = start;
    out_len.* = length;
    return true;
}
fn cff2IndexEnd(f: *const Font, off: usize) usize {
    const count = cff2IndexCount(f, off);
    if (count == 0) return off + 4;
    var start: usize = 0;
    var length: usize = 0;
    if (!cff2IndexItem(f, off, count - 1, &start, &length)) return off + 4;
    return start + length;
}
fn parseCff2(f: *Font) void {
    if (!f.cff2.present or f.cff2.len < 5) return;
    if (rd8(f, f.cff2.off) != 2) return;
    const hdr_size = rd8(f, f.cff2.off + 2);
    const top_len = rd16(f, f.cff2.off + 3);
    if (hdr_size < 5 or f.cff2.off + hdr_size + top_len > f.cff2.off + f.cff2.len) return;
    var dummy_subrs: usize = 0;
    parseCffDict(f, f.cff2.off + hdr_size, top_len, true, &f.cff_private_off, &f.cff_private_size, &dummy_subrs);
    const global_off = f.cff2.off + hdr_size + top_len;
    f.cff2_global_subrs_off = global_off;
    f.cff2_global_subrs_count = cff2IndexCount(f, global_off);
    if (f.cff2_charstrings_off > f.cff2.off and f.cff2_charstrings_off < f.cff2.off + f.cff2.len) {
        f.cff2_charstrings_count = cff2IndexCount(f, f.cff2_charstrings_off);
    }
}
fn blendScalars(f: *const Font, vsindex: u32, out: []f32) usize {
    const store = f.cff2_vstore_off;
    if (store == 0) return 0;
    const region_count = varStoreRegionCount(f, store, vsindex);
    if (region_count == 0 or region_count > out.len) return 0;
    const data_count = rd16(f, store + 6);
    if (vsindex >= data_count) return 0;
    const rel = rd32(f, store + 8 + @as(usize, vsindex) * 4);
    if (rel == 0) return 0;
    const data = store + rel;
    const region_list = varStoreRegionList(f, store);
    if (region_list == 0 or data + 6 + @as(usize, region_count) * 2 > f.len) return 0;
    for (0..region_count) |i| {
        out[i] = regionScalar(f, region_list, rd16(f, data + 6 + i * 2));
    }
    return region_count;
}
fn blendValues(f: *const Font, vsindex: u32, stack: []f32, n: usize) usize {
    var scalars: [256]f32 = @splat(0);
    const k = blendScalars(f, vsindex, &scalars);
    if (n == 0 or k == 0 or stack.len < n * (k + 1)) return stack.len;
    const base = stack.len - n * (k + 1);
    var result: [513]f32 = @splat(0);
    if (n > 513) return stack.len;
    for (0..n) |i| {
        var v = stack[base + i];
        for (0..k) |j| {
            v += scalars[j] * stack[base + n + i * k + j];
        }
        result[i] = v;
    }
    for (0..n) |i| stack[base + i] = result[i];
    return base + n;
}
fn blendCharstringValues(st: *CffState, n: usize) usize {
    if (st.sp == 0) return 0;
    return blendValues(st.f, st.vsindex, st.stack[0 .. st.sp - 1], n);
}
fn blendDictValues(f: *Font, stack: []f32, n: usize) usize {
    return blendValues(f, f.cff_dict_vsindex, stack, n);
}
fn strikeBetter(ppem: u32, best_ppem: u32, want: u32) bool {
    if (ppem == 0) return false;
    if (best_ppem == 0) return true;
    const ppem_ge = ppem >= want;
    const best_ge = best_ppem >= want;
    if (ppem_ge and !best_ge) return true;
    if (!ppem_ge and best_ge) return false;
    if (ppem_ge) return ppem < best_ppem;
    return ppem > best_ppem;
}
fn verticalAdvanceUnits(f: *const Font, gid: u32) struct { adv: i32, tsb: i32 } {
    var adv: i32 = @intCast(f.units_per_em);
    var tsb: i32 = 0;
    if (f.vhea.present and f.vhea.len >= 36 and f.vmtx.present and gid < f.num_glyphs) {
        const num_long = rd16(f, f.vhea.off + 34);
        if (num_long > 0) {
            if (gid < num_long) {
                const rec = f.vmtx.off + @as(usize, gid) * 4;
                if (rec + 4 <= f.vmtx.off + f.vmtx.len) {
                    adv = @intCast(rd16(f, rec));
                    tsb = rdi16(f, rec + 2);
                }
            } else {
                const last = f.vmtx.off + @as(usize, num_long - 1) * 4;
                const tsb_off = f.vmtx.off + @as(usize, num_long) * 4 + @as(usize, gid - num_long) * 2;
                if (last + 2 <= f.vmtx.off + f.vmtx.len) adv = @intCast(rd16(f, last));
                if (tsb_off + 2 <= f.vmtx.off + f.vmtx.len) tsb = rdi16(f, tsb_off);
            }
        }
    }
    if (varActive(f)) {
        if (f.vvar.present) {
            adv += @intFromFloat(@round(vvarDelta(f, gid, 0)));
            tsb += @intFromFloat(@round(vvarDelta(f, gid, 1)));
        } else {
            var dx: [4]f32 = @splat(0);
            var dy: [4]f32 = @splat(0);
            if (gvarPhantom(f, gid, &dx, &dy)) {
                adv += @intFromFloat(@round(dy[2] - dy[3]));
                tsb -= @intFromFloat(@round(dy[2]));
            }
        }
    }
    return .{ .adv = adv, .tsb = tsb };
}
fn verticalOriginUnits(f: *const Font, gid: u32) i32 {
    if (f.vorg.present and f.vorg.len >= 8) {
        var origin = rdi16(f, f.vorg.off + 4);
        const count = rd16(f, f.vorg.off + 6);
        var lo: u32 = 0;
        var hi: u32 = count;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const rec = f.vorg.off + 8 + @as(usize, mid) * 4;
            if (rec + 4 > f.vorg.off + f.vorg.len) break;
            const g = rd16(f, rec);
            if (gid < g) {
                hi = mid;
            } else if (gid > g) {
                lo = mid + 1;
            } else {
                origin = rdi16(f, rec + 2);
                break;
            }
        }
        if (varActive(f) and f.vvar.present) {
            origin += @intFromFloat(@round(vvarDelta(f, gid, 3)));
        }
        return origin;
    }
    const va = verticalAdvanceUnits(f, gid);
    return va.adv - va.tsb;
}
pub const VarAxis = extern struct {
    tag: u32,
    min_value: f32,
    default_value: f32,
    max_value: f32,
    flags: u32,
    name_id: u32,
    current_value: f32,
    normalized: f32,
};
export fn if_font_is_variable(font: ?*const Font) callconv(.c) bool {
    const f = font orelse return false;
    return fvarAxisCount(f) > 0;
}
export fn if_font_variation_axis_count(font: ?*const Font) callconv(.c) usize {
    const f = font orelse return 0;
    return fvarAxisCount(f);
}
export fn if_font_variation_axes(font: ?*const Font, out: ?[*]VarAxis, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const lp = out_len orelse return abi.ERR_INVALID;
    const count = fvarAxisCount(f);
    lp.* = count;
    if (out) |o| {
        if (cap < count) return abi.ERR_INVALID;
        for (0..count) |i| {
            const rec = fvarAxisRec(f, @intCast(i)) orelse return abi.ERR_PARSE;
            const def = fixed1616At(f, rec + 8);
            const norm: f32 = varCoordAt(f, i);
            o[i] = .{
                .tag = rd32(f, rec),
                .min_value = fixed1616At(f, rec + 4),
                .default_value = def,
                .max_value = fixed1616At(f, rec + 12),
                .flags = rd16(f, rec + 16),
                .name_id = rd16(f, rec + 18),
                .current_value = def,
                .normalized = norm,
            };
            if (norm < 0) {
                o[i].current_value = def + norm * (def - o[i].min_value);
            } else if (norm > 0) {
                o[i].current_value = def + norm * (o[i].max_value - def);
            }
        }
    }
    return abi.OK;
}
export fn if_font_named_instance_count(font: ?*const Font) callconv(.c) usize {
    const f = font orelse return 0;
    if (!f.fvar.present or f.fvar.len < 16) return 0;
    return rd16(f, f.fvar.off + 12);
}
export fn if_font_named_instance(font: ?*const Font, index: usize, out_name_id: ?*u32, out_coords: ?[*]f32, coord_cap: usize, out_ps_name_id: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (!f.fvar.present or f.fvar.len < 16) return abi.ERR_NOT_FOUND;
    const axes_off = rd16(f, f.fvar.off + 4);
    const axis_count = rd16(f, f.fvar.off + 8);
    const axis_size = rd16(f, f.fvar.off + 10);
    const instance_count = rd16(f, f.fvar.off + 12);
    const instance_size = rd16(f, f.fvar.off + 14);
    if (index >= instance_count or instance_size < 4 + axis_count * 4) return abi.ERR_INVALID;
    const rec = f.fvar.off + axes_off + @as(usize, axis_count) * axis_size + index * instance_size;
    if (rec + instance_size > f.fvar.off + f.fvar.len) return abi.ERR_PARSE;
    if (out_name_id) |o| o.* = rd16(f, rec);
    if (out_ps_name_id) |o| o.* = if (instance_size >= 6 + axis_count * 4) rd16(f, rec + 4 + @as(usize, axis_count) * 4) else 0xFFFF;
    if (out_coords) |o| {
        const n = @min(coord_cap, axis_count);
        for (0..n) |i| o[i] = fixed1616At(f, rec + 4 + i * 4);
    }
    return abi.OK;
}
export fn if_font_has_variation(font: ?*const Font) callconv(.c) bool {
    const f = font orelse return false;
    return fvarAxisCount(f) > 0;
}
export fn if_font_set_variation(font: ?*Font, tag: u32, value: f32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const count = fvarAxisCount(f);
    if (count == 0) return abi.ERR_NOT_FOUND;
    if (!varCoordsExtend(f, count)) return abi.ERR_OOM;
    for (0..count) |i| {
        const rec = fvarAxisRec(f, @intCast(i)) orelse continue;
        if (rd32(f, rec) == tag) {
            varCoordSet(f, i, normalizeAxisValue(f, @intCast(i), value));
            font_mutation_generation += 1;
            if_text_measure_cache_clear();
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_font_set_variations(font: ?*Font, tags: ?[*]const u32, values: ?[*]const f32, count: usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const t = tags orelse return abi.ERR_INVALID;
    const v = values orelse return abi.ERR_INVALID;
    var applied: usize = 0;
    for (0..count) |i| {
        if (if_font_set_variation(f, t[i], v[i]) == abi.OK) applied += 1;
    }
    return if (applied == count) abi.OK else abi.ERR_NOT_FOUND;
}
export fn if_font_reset_variations(font: ?*Font) callconv(.c) void {
    const f = font orelse return;
    const count = fvarAxisCount(f);
    if (varCoordsExtend(f, count)) {
        for (0..count) |i| varCoordSet(f, i, 0);
        f.var_coord_count = count;
    } else {
        for (0..f.var_coord_count) |i| varCoordSet(f, i, 0);
    }
    font_mutation_generation += 1;
    if_text_measure_cache_clear();
}
export fn if_font_variation_coords(font: ?*const Font, out: ?[*]f32, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const lp = out_len orelse return abi.ERR_INVALID;
    lp.* = f.var_coord_count;
    if (out) |o| {
        const n = @min(cap, f.var_coord_count);
        for (0..n) |i| o[i] = varCoordAt(f, i);
    }
    return abi.OK;
}
fn parseVariationSettings(f: *Font, css: [*:0]const u8) c_int {
    var s: []const u8 = css[0..c.strlen(css)];
    while (s.len > 0 and (s[0] == ' ' or s[0] == '\t')) s = s[1..];
    while (s.len > 0 and (s[s.len - 1] == ' ' or s[s.len - 1] == '\t')) s = s[0 .. s.len - 1];
    if (eqCiText(s, "normal")) {
        if_font_reset_variations(f);
        return abi.OK;
    }
    var applied: usize = 0;
    var rest = s;
    while (rest.len > 0) {
        var comma: usize = rest.len;
        for (rest, 0..) |ch, i| {
            if (ch == ',') {
                comma = i;
                break;
            }
        }
        var part = rest[0..comma];
        while (part.len > 0 and (part[0] == ' ' or part[0] == '\t')) part = part[1..];
        while (part.len > 0 and (part[part.len - 1] == ' ' or part[part.len - 1] == '\t')) part = part[0 .. part.len - 1];
        rest = if (comma < rest.len) rest[comma + 1 ..] else rest[rest.len..];
        if (part.len == 0) continue;
        var idx: usize = 0;
        var tag_bytes: [4]u8 = .{ ' ', ' ', ' ', ' ' };
        if (part[0] == '"' or part[0] == '\'') {
            const quote = part[0];
            idx = 1;
            var ti: usize = 0;
            while (idx < part.len and part[idx] != quote and ti < 4) : (idx += 1) {
                tag_bytes[ti] = part[idx];
                ti += 1;
            }
            if (idx >= part.len or part[idx] != quote) return abi.ERR_PARSE;
            idx += 1;
        } else {
            while (idx < part.len and idx < 4 and part[idx] != ' ' and part[idx] != '\t') : (idx += 1) {
                tag_bytes[idx] = part[idx];
            }
        }
        while (idx < part.len and (part[idx] == ' ' or part[idx] == '\t')) idx += 1;
        if (idx >= part.len) return abi.ERR_PARSE;
        var num_buf: [64]u8 = @splat(0);
        const num_len = @min(part.len - idx, 63);
        _ = c.memcpy(&num_buf, part.ptr + idx, num_len);
        var end_ptr: [*]u8 = @ptrCast(&num_buf);
        const value = c.strtod(@ptrCast(&num_buf), &end_ptr);
        if (end_ptr == @as([*]u8, @ptrCast(&num_buf))) return abi.ERR_PARSE;
        const tag = (@as(u32, tag_bytes[0]) << 24) | (@as(u32, tag_bytes[1]) << 16) | (@as(u32, tag_bytes[2]) << 8) | tag_bytes[3];
        if (if_font_set_variation(f, tag, @floatCast(value)) == abi.OK) applied += 1;
    }
    return if (applied > 0) abi.OK else abi.ERR_NOT_FOUND;
}
export fn if_font_apply_variation_settings(font: ?*Font, css: ?[*:0]const u8) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const s = css orelse return abi.ERR_INVALID;
    return parseVariationSettings(f, s);
}
export fn if_font_mvar_delta(font: ?*const Font, tag: u32, out_delta: ?*f32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out_delta orelse return abi.ERR_INVALID;
    o.* = 0;
    if (!f.mvar.present or f.mvar.len < 12) return abi.ERR_NOT_FOUND;
    const store_rel = rd32(f, f.mvar.off + 4);
    const record_size = rd16(f, f.mvar.off + 8);
    const record_count = rd16(f, f.mvar.off + 10);
    if (store_rel == 0 or record_size < 8) return abi.ERR_PARSE;
    var lo: u32 = 0;
    var hi: u32 = record_count;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        const rec = f.mvar.off + 12 + @as(usize, mid) * record_size;
        if (rec + 8 > f.mvar.off + f.mvar.len) return abi.ERR_PARSE;
        const t = rd32(f, rec);
        if (tag < t) {
            hi = mid;
        } else if (tag > t) {
            lo = mid + 1;
        } else {
            o.* = varStoreDelta(f, f.mvar.off + store_rel, rd16(f, rec + 4), rd16(f, rec + 6));
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_font_mvar_tags(font: ?*const Font, out: ?[*]u32, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const lp = out_len orelse return abi.ERR_INVALID;
    lp.* = 0;
    if (!f.mvar.present or f.mvar.len < 12) return abi.ERR_NOT_FOUND;
    const record_size = rd16(f, f.mvar.off + 8);
    const record_count = rd16(f, f.mvar.off + 10);
    lp.* = record_count;
    if (out) |o| {
        const n = @min(cap, record_count);
        for (0..n) |i| o[i] = rd32(f, f.mvar.off + 12 + i * record_size);
    }
    return abi.OK;
}
pub const StatAxis = extern struct { tag: u32, name_id: u32, ordering: u32 };
pub const StatValue = extern struct {
    axis_index: u32,
    flags: u32,
    name_id: u32,
    format: u32,
    value: f32,
    range_min: f32,
    range_max: f32,
    linked_value: f32,
};
export fn if_font_stat_axes(font: ?*const Font, out: ?[*]StatAxis, cap: usize, out_len: ?*usize, out_elided_name_id: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const lp = out_len orelse return abi.ERR_INVALID;
    lp.* = 0;
    if (out_elided_name_id) |o| o.* = 0xFFFF;
    if (!f.stat.present or f.stat.len < 20) return abi.ERR_NOT_FOUND;
    const axis_size = rd16(f, f.stat.off + 4);
    const axis_count = rd16(f, f.stat.off + 6);
    const axes_off = rd32(f, f.stat.off + 8);
    lp.* = axis_count;
    if (f.stat.len >= 20 and out_elided_name_id != null) out_elided_name_id.?.* = rd16(f, f.stat.off + 18);
    if (out) |o| {
        const n = @min(cap, axis_count);
        for (0..n) |i| {
            const rec = f.stat.off + axes_off + i * axis_size;
            if (rec + 8 > f.stat.off + f.stat.len) return abi.ERR_PARSE;
            o[i] = .{ .tag = rd32(f, rec), .name_id = rd16(f, rec + 4), .ordering = rd16(f, rec + 6) };
        }
    }
    return abi.OK;
}
export fn if_font_stat_values(font: ?*const Font, out: ?[*]StatValue, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const lp = out_len orelse return abi.ERR_INVALID;
    lp.* = 0;
    if (!f.stat.present or f.stat.len < 20) return abi.ERR_NOT_FOUND;
    const value_count = rd16(f, f.stat.off + 12);
    const values_off = rd32(f, f.stat.off + 14);
    const offsets = f.stat.off + values_off;
    lp.* = value_count;
    if (out) |o| {
        const n = @min(cap, value_count);
        for (0..n) |i| {
            const rel = rd16(f, offsets + i * 2);
            const rec = offsets + rel;
            if (rec + 8 > f.stat.off + f.stat.len) return abi.ERR_PARSE;
            const format = rd16(f, rec);
            var v = StatValue{ .axis_index = 0, .flags = 0, .name_id = 0, .format = format, .value = 0, .range_min = 0, .range_max = 0, .linked_value = 0 };
            if (format == 1) {
                v.axis_index = rd16(f, rec + 2);
                v.flags = rd16(f, rec + 4);
                v.name_id = rd16(f, rec + 6);
                v.value = fixed1616At(f, rec + 8);
                v.range_min = v.value;
                v.range_max = v.value;
            } else if (format == 2) {
                v.axis_index = rd16(f, rec + 2);
                v.flags = rd16(f, rec + 4);
                v.name_id = rd16(f, rec + 6);
                v.value = fixed1616At(f, rec + 8);
                v.range_min = fixed1616At(f, rec + 12);
                v.range_max = fixed1616At(f, rec + 16);
            } else if (format == 3) {
                v.axis_index = rd16(f, rec + 2);
                v.flags = rd16(f, rec + 4);
                v.name_id = rd16(f, rec + 6);
                v.value = fixed1616At(f, rec + 8);
                v.range_min = v.value;
                v.range_max = v.value;
                v.linked_value = fixed1616At(f, rec + 12);
            } else if (format == 4) {
                const axis_count = rd16(f, rec + 2);
                v.flags = rd16(f, rec + 4);
                v.name_id = rd16(f, rec + 6);
                v.axis_index = axis_count;
                if (axis_count > 0 and rec + 12 <= f.stat.off + f.stat.len) {
                    v.axis_index = rd16(f, rec + 8);
                    v.value = fixed1616At(f, rec + 10);
                    v.range_min = v.value;
                    v.range_max = v.value;
                }
            } else {
                return abi.ERR_UNSUPPORTED;
            }
            o[i] = v;
        }
    }
    return abi.OK;
}
pub const VerticalMetrics = extern struct {
    advance_y: f32,
    top_side_bearing: f32,
    origin_y: f32,
    ascender: f32,
    descender: f32,
    line_gap: f32,
};
export fn if_font_has_vertical(font: ?*const Font) callconv(.c) bool {
    const f = font orelse return false;
    return f.vmtx.present and f.vhea.present;
}
export fn if_font_vertical_metrics(font: ?*const Font, glyph_id: u32, size: f32, out: ?*VerticalMetrics) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!(size > 0) or size > 10000 or glyph_id >= f.num_glyphs) return abi.ERR_INVALID;
    const scale = size / @as(f32, @floatFromInt(f.units_per_em));
    const va = verticalAdvanceUnits(f, glyph_id);
    o.advance_y = -@as(f32, @floatFromInt(va.adv)) * scale;
    o.top_side_bearing = @as(f32, @floatFromInt(va.tsb)) * scale;
    o.origin_y = @as(f32, @floatFromInt(verticalOriginUnits(f, glyph_id))) * scale;
    if (f.vhea.present and f.vhea.len >= 12) {
        o.ascender = @as(f32, @floatFromInt(rdi16(f, f.vhea.off + 4))) * scale;
        o.descender = @as(f32, @floatFromInt(rdi16(f, f.vhea.off + 6))) * scale;
        o.line_gap = @as(f32, @floatFromInt(rdi16(f, f.vhea.off + 8))) * scale;
    } else {
        o.ascender = size * 0.5;
        o.descender = -size * 0.5;
        o.line_gap = 0;
    }
    return abi.OK;
}
export fn if_font_vertical_advance(font: ?*const Font, glyph_id: u32, size: f32) callconv(.c) f32 {
    const f = font orelse return 0;
    if (!(size > 0) or size > 10000 or glyph_id >= f.num_glyphs) return 0;
    return @as(f32, @floatFromInt(verticalAdvanceUnits(f, glyph_id).adv)) * size * sizeAdjustFactor(f) / @as(f32, @floatFromInt(f.units_per_em));
}
export fn if_font_vertical_glyph(font: ?*const Font, glyph_id: u32, out_glyph: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out_glyph orelse return abi.ERR_INVALID;
    o.* = glyph_id;
    const tags = [_]u32{ otTag("vert"), otTag("vrt2") };
    const scripts = [_]u32{ otTag("DFLT"), otTag("hani"), otTag("kana"), otTag("hang"), otTag("latn") };
    for (tags) |tag| {
        for (scripts) |script| {
        var glyphs = [1]OtGlyph{.{ .glyph_id = glyph_id, .cluster = 0, .mask = 1, .x_advance = 0, .y_advance = 0, .x_offset = 0, .y_offset = 0, .attach_dx = 0, .attach = -1, .lig_comp = 0, .lig_id = 0 }};
        var out_count: usize = 0;
        var applied: u32 = 0;
        const feature = [1]u32{tag};
        const rc = if_font_ot_apply(f, false, script, 0, &feature, 1, &glyphs, 1, 1, &out_count, &applied);
        if (rc == abi.OK and out_count == 1 and glyphs[0].glyph_id != glyph_id) {
            o.* = glyphs[0].glyph_id;
            return abi.OK;
        }
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_font_set_synthesis(font: ?*Font, bold_strength: f32, oblique_deg: f32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    if (!(bold_strength >= 0) or bold_strength > 1 or !(oblique_deg >= -45) or oblique_deg > 45) return abi.ERR_INVALID;
    f.synth_bold = bold_strength;
    f.synth_oblique_deg = oblique_deg;
    font_mutation_generation += 1;
    if_text_measure_cache_clear();
    return abi.OK;
}
pub const SynthesisPlan = extern struct {
    bold_strength: f32,
    oblique_deg: f32,
    small_caps_scale: f32,
    needs_bold: bool,
    needs_oblique: bool,
    needs_small_caps: bool,
};
export fn if_font_synthesis_plan(font: ?*const Font, desired_weight: c_int, desired_style: c_int, desired_oblique_deg: f32, want_small_caps: bool, allow_weight: bool, allow_style: bool, allow_small_caps: bool, out: ?*SynthesisPlan) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .bold_strength = 0, .oblique_deg = 0, .small_caps_scale = 1, .needs_bold = false, .needs_oblique = false, .needs_small_caps = false };
    const desired_w: f32 = @floatFromInt(@min(@max(desired_weight, 1), 1000));
    const actual_weight: i32 = @intCast(f.weight_class);
    var w_lo: f32 = 0;
    var w_hi: f32 = 0;
    const has_wght = fvarAxisRange(f, "wght", &w_lo, &w_hi);
    const reachable_weight = if (has_wght) @min(@max(desired_w, w_lo), w_hi) else @as(f32, @floatFromInt(actual_weight));
    if (allow_weight and desired_w > reachable_weight + 50) {
        o.needs_bold = true;
        o.bold_strength = @min((desired_w - reachable_weight) / 300.0, 1);
    }
    const is_italic = (f.mac_style & 2) != 0 or (f.fs_selection & 1) != 0;
    var ital_lo: f32 = 0;
    var ital_hi: f32 = 0;
    var slnt_lo: f32 = 0;
    var slnt_hi: f32 = 0;
    const has_ital = fvarAxisRange(f, "ital", &ital_lo, &ital_hi) and ital_hi >= 1;
    const has_slnt = fvarAxisRange(f, "slnt", &slnt_lo, &slnt_hi) and slnt_lo < 0;
    if (allow_style and desired_style != 0 and !is_italic and !has_ital and !has_slnt) {
        o.needs_oblique = true;
        o.oblique_deg = if (desired_oblique_deg != 0 and desired_oblique_deg == desired_oblique_deg) @min(@max(desired_oblique_deg, -45), 45) else 14;
    }
    if (allow_small_caps and want_small_caps and !if_font_has_feature(f, false, 0x6C61746E, 0x736D6370) and !if_font_has_feature(f, false, 0x44464C54, 0x736D6370)) {
        o.needs_small_caps = true;
        o.small_caps_scale = 0.8;
    }
    return abi.OK;
}
export fn if_font_rasterize_glyph_ex(font: ?*const Font, glyph_id: u32, size: f32, flags: c_int, bold_strength: f32, oblique_deg: f32, out: ?*GlyphBitmap) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const bold = @max(bold_strength, f.synth_bold);
    const oblique = if (oblique_deg != 0) oblique_deg else f.synth_oblique_deg;
    if (bold <= 0 and oblique == 0) return if_font_rasterize_glyph(f, glyph_id, size, flags, o);
    var eff_flags = flags;
    if (bold > 0) eff_flags |= 1;
    if (oblique != 0) eff_flags |= 2;
    const rc = rasterizeGlyphStrength(f, glyph_id, size, eff_flags, bold, o);
    if (rc != abi.OK or o.pixels == null) return rc;
    if (oblique != 0 and @abs(oblique - 14) > 0.5) {
        const w: usize = @intCast(o.width);
        const h: usize = @intCast(o.height);
        const extra_shear = (@tan(oblique * 3.14159265 / 180.0) - 0.2493);
        const shift_top = extra_shear * @as(f32, @floatFromInt(o.top));
        const shift_bottom = extra_shear * (@as(f32, @floatFromInt(o.top)) - @as(f32, @floatFromInt(h)));
        const pad_left: i32 = @intFromFloat(@ceil(@max(@max(-shift_top, -shift_bottom), 0)));
        const pad_right: i32 = @intFromFloat(@ceil(@max(@max(shift_top, shift_bottom), 0)));
        const new_w = w + @as(usize, @intCast(pad_left + pad_right));
        if (new_w > 8192) {
            c.free(@ptrCast(o.pixels));
            o.pixels = null;
            o.width = 0;
            o.height = 0;
            o.stride = 0;
            return abi.ERR_OOM;
        }
        const pixels = abi.allocBytes(new_w * h) orelse {
            c.free(@ptrCast(o.pixels));
            o.pixels = null;
            o.width = 0;
            o.height = 0;
            o.stride = 0;
            return abi.ERR_OOM;
        };
        _ = c.memset(pixels, 0, new_w * h);
        const pad: f32 = @floatFromInt(pad_left);
        for (0..h) |row| {
            const y_from_baseline = @as(f32, @floatFromInt(o.top)) - @as(f32, @floatFromInt(row));
            const shift = extra_shear * y_from_baseline;
            for (0..new_w) |col| {
                const src_x = @as(f32, @floatFromInt(col)) - pad - shift;
                const x0f = @floor(src_x);
                const tx = src_x - x0f;
                const x0: i32 = @intFromFloat(x0f);
                var acc: f32 = 0;
                for (0..2) |k| {
                    const sx = x0 + @as(i32, @intCast(k));
                    if (sx < 0 or sx >= @as(i32, @intCast(w))) continue;
                    const wgt = if (k == 0) 1 - tx else tx;
                    acc += @as(f32, @floatFromInt(o.pixels.?[row * w + @as(usize, @intCast(sx))])) * wgt;
                }
                pixels[row * new_w + col] = @intFromFloat(@min(@round(acc), 255));
            }
        }
        c.free(@ptrCast(o.pixels));
        o.pixels = pixels;
        o.width = @intCast(new_w);
        o.stride = @intCast(new_w);
        o.left -= pad_left;
    }
    return abi.OK;
}
export fn if_font_bitmap_strikes(font: ?*const Font, out_ppem: ?[*]u32, cap: usize, out_len: ?*usize, out_kind: ?*c_int) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const lp = out_len orelse return abi.ERR_INVALID;
    lp.* = 0;
    if (out_kind) |o| o.* = 0;
    var count: usize = 0;
    if (f.cblc.present and f.cblc.len >= 8) {
        if (out_kind) |o| o.* = 1;
        const num_sizes = @min(rd32(f, f.cblc.off + 4), 1024);
        for (0..num_sizes) |i| {
            const rec = f.cblc.off + 8 + i * 48;
            if (rec + 48 > f.cblc.off + f.cblc.len) break;
            if (out_ppem) |o| {
                if (count < cap) o[count] = rd8(f, rec + 44);
            }
            count += 1;
        }
    } else if (f.sbix.present and f.sbix.len >= 8) {
        if (out_kind) |o| o.* = 2;
        const num_strikes = @min(rd32(f, f.sbix.off + 4), 1024);
        for (0..num_strikes) |i| {
            const strike = f.sbix.off + rd32(f, f.sbix.off + 8 + i * 4);
            if (strike + 4 > f.sbix.off + f.sbix.len) continue;
            if (out_ppem) |o| {
                if (count < cap) o[count] = rd16(f, strike);
            }
            count += 1;
        }
    } else {
        return abi.ERR_NOT_FOUND;
    }
    lp.* = count;
    return abi.OK;
}
export fn if_font_choose_strike(font: ?*const Font, size: f32, out_ppem: ?*u32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out_ppem orelse return abi.ERR_INVALID;
    var ppems: [1024]u32 = undefined;
    var count: usize = 0;
    var kind: c_int = 0;
    const rc = if_font_bitmap_strikes(f, &ppems, ppems.len, &count, &kind);
    if (rc != abi.OK or count == 0) return abi.ERR_NOT_FOUND;
    const want: u32 = @intFromFloat(@round(@max(size, 1)));
    var best: u32 = 0;
    for (0..@min(count, ppems.len)) |i| {
        if (strikeBetter(ppems[i], best, want)) best = ppems[i];
    }
    o.* = best;
    return abi.OK;
}
export fn if_font_color_bitmap_scaled(font: ?*const Font, glyph_id: u32, size_in: f32, out: ?*ColorBitmap) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (colorCacheLookup(f, glyph_id, size_in)) |e| {
        return copyColorBitmap(&e.bmp, o);
    }
    const rc = if_font_color_bitmap_scaled_raw(f, glyph_id, size_in, o);
    if (rc == abi.OK) {
        _ = colorCacheInsert(f, glyph_id, size_in, o, false);
    }
    return rc;
}
export fn if_font_color_bitmap_cached(font: ?*const Font, glyph_id: u32, size: f32, out: ?*ColorBitmap) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (colorCacheLookup(f, glyph_id, size)) |e| {
        o.* = e.bmp;
        return abi.OK;
    }
    var tmp = ColorBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
    const rc = if_font_color_bitmap_scaled_raw(f, glyph_id, size, &tmp);
    if (rc != abi.OK) {
        o.* = tmp;
        return rc;
    }
    const e = colorCacheInsert(f, glyph_id, size, &tmp, true) orelse {
        if_font_color_bitmap_free(&tmp);
        o.width = 0;
        o.height = 0;
        o.stride = 0;
        o.pixels = null;
        return abi.ERR_OOM;
    };
    if_font_color_bitmap_free(&tmp);
    o.* = e.bmp;
    return abi.OK;
}
fn if_font_color_bitmap_scaled_raw(font: ?*const Font, glyph_id: u32, size_in: f32, out: ?*ColorBitmap) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const size = size_in * sizeAdjustFactor(f);
    var strike_ppem: u32 = 0;
    const rc = colorBitmapInternal(f, glyph_id, size, o, &strike_ppem);
    if (rc != abi.OK or o.pixels == null or o.width <= 0) return rc;
    if (strike_ppem == 0) return abi.OK;
    const ratio = size / @as(f32, @floatFromInt(strike_ppem));
    if (@abs(ratio - 1) < 0.02) return abi.OK;
    if (@as(f32, @floatFromInt(o.width)) * ratio > 8192 or @as(f32, @floatFromInt(o.height)) * ratio > 8192) {
        c.free(@ptrCast(o.pixels));
        o.pixels = null;
        o.width = 0;
        o.height = 0;
        o.stride = 0;
        return abi.ERR_OOM;
    }
    const rrc = rescaleColorBitmap(o, ratio);
    if (rrc != abi.OK) {
        c.free(@ptrCast(o.pixels));
        o.pixels = null;
        o.width = 0;
        o.height = 0;
        o.stride = 0;
        return rrc;
    }
    return abi.OK;
}
export fn if_font_color_bitmap_scaled_phase(font: ?*const Font, glyph_id: u32, size: f32, phase_x_q: c_int, phase_y_q: c_int, out: ?*ColorBitmap) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const rc = if_font_color_bitmap_scaled(f, glyph_id, size, o);
    if (rc != abi.OK or o.pixels == null or o.width <= 0 or o.height <= 0) return rc;
    const qx = @min(@max(phase_x_q, 0), 3);
    const qy = @min(@max(phase_y_q, 0), 3);
    if (qx == 0 and qy == 0) return abi.OK;
    const src_w: usize = @intCast(o.width);
    const src_h: usize = @intCast(o.height);
    const dst_w = src_w + 1;
    const dst_h = src_h + 1;
    const pixels = abi.allocBytes(dst_w * dst_h * 4) orelse {
        c.free(@ptrCast(o.pixels));
        o.pixels = null;
        o.width = 0;
        o.height = 0;
        o.stride = 0;
        return abi.ERR_OOM;
    };
    _ = c.memset(pixels, 0, dst_w * dst_h * 4);
    const src_stride: usize = if (o.stride > 0) @intCast(o.stride) else src_w * 4;
    const shift_x = @as(f32, @floatFromInt(qx)) * 0.25;
    const shift_y = @as(f32, @floatFromInt(qy)) * 0.25;
    for (0..dst_h) |y| {
        const fy = @as(f32, @floatFromInt(y)) - shift_y;
        const y0f = @floor(fy);
        const ty = fy - y0f;
        const sy0: i32 = @intFromFloat(y0f);
        for (0..dst_w) |x| {
            const fx = @as(f32, @floatFromInt(x)) - shift_x;
            const x0f = @floor(fx);
            const tx = fx - x0f;
            const sx0: i32 = @intFromFloat(x0f);
            var acc: [4]f32 = .{ 0, 0, 0, 0 };
            for (0..2) |ky| {
                const sy = sy0 + @as(i32, @intCast(ky));
                if (sy < 0 or sy >= @as(i32, @intCast(src_h))) continue;
                for (0..2) |kx| {
                    const sx = sx0 + @as(i32, @intCast(kx));
                    if (sx < 0 or sx >= @as(i32, @intCast(src_w))) continue;
                    const wgt = (if (kx == 0) 1 - tx else tx) * (if (ky == 0) 1 - ty else ty);
                    const off = @as(usize, @intCast(sy)) * src_stride + @as(usize, @intCast(sx)) * 4;
                    const a: f32 = @floatFromInt(o.pixels.?[off + 3]);
                    acc[0] += @as(f32, @floatFromInt(o.pixels.?[off])) * a * wgt;
                    acc[1] += @as(f32, @floatFromInt(o.pixels.?[off + 1])) * a * wgt;
                    acc[2] += @as(f32, @floatFromInt(o.pixels.?[off + 2])) * a * wgt;
                    acc[3] += a * wgt;
                }
            }
            const dst = pixels + (y * dst_w + x) * 4;
            if (acc[3] > 0) {
                dst[0] = @intFromFloat(@min(255, acc[0] / acc[3] + 0.5));
                dst[1] = @intFromFloat(@min(255, acc[1] / acc[3] + 0.5));
                dst[2] = @intFromFloat(@min(255, acc[2] / acc[3] + 0.5));
                dst[3] = @intFromFloat(@min(255, acc[3] + 0.5));
            }
        }
    }
    c.free(@ptrCast(o.pixels));
    o.pixels = pixels;
    o.width = @intCast(dst_w);
    o.height = @intCast(dst_h);
    o.stride = @intCast(dst_w * 4);
    return abi.OK;
}
export fn if_font_face_count(font: ?*const Font) callconv(.c) usize {
    const f = font orelse return 0;
    return f.face_count;
}
export fn if_font_collection_face_count(data: ?[*]const u8, len: usize) callconv(.c) usize {
    const src = data orelse return 0;
    if (len < 12) return 0;
    if (src[0] == 't' and src[1] == 't' and src[2] == 'c' and src[3] == 'f') {
        return be32(src, 8);
    }
    return 1;
}
export fn if_font_table_present(font: ?*const Font, tag: u32) callconv(.c) bool {
    const f = font orelse return false;
    const bytes = [4]u8{ @intCast((tag >> 24) & 0xFF), @intCast((tag >> 16) & 0xFF), @intCast((tag >> 8) & 0xFF), @intCast(tag & 0xFF) };
    const tables = [_]struct { name: *const [4]u8, present: bool }{
        .{ .name = "fvar", .present = f.fvar.present }, .{ .name = "gvar", .present = f.gvar.present },
        .{ .name = "avar", .present = f.avar.present }, .{ .name = "HVAR", .present = f.hvar.present },
        .{ .name = "VVAR", .present = f.vvar.present }, .{ .name = "MVAR", .present = f.mvar.present },
        .{ .name = "STAT", .present = f.stat.present }, .{ .name = "vhea", .present = f.vhea.present },
        .{ .name = "vmtx", .present = f.vmtx.present }, .{ .name = "VORG", .present = f.vorg.present },
        .{ .name = "morx", .present = f.morx.present }, .{ .name = "kerx", .present = f.kerx.present },
        .{ .name = "feat", .present = f.feat.present }, .{ .name = "ankr", .present = f.ankr.present },
        .{ .name = "trak", .present = f.trak.present }, .{ .name = "CFF2", .present = f.cff2.present },
        .{ .name = "CFF ", .present = f.cff.present }, .{ .name = "COLR", .present = f.colr.present },
        .{ .name = "SVG ", .present = f.svg.present }, .{ .name = "sbix", .present = f.sbix.present },
        .{ .name = "CBDT", .present = f.cbdt.present }, .{ .name = "GSUB", .present = f.gsub.present },
        .{ .name = "GPOS", .present = f.gpos.present },
    };
    for (tables) |t| {
        if (tagEq2(&bytes, t.name)) return t.present;
    }
    return false;
}
export fn if_font_svg_glyph_ex(font: ?*const Font, glyph_id: u32, out_data: ?*?[*]u8, out_len: ?*usize, out_is_gzip: ?*bool) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const od = out_data orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    od.* = null;
    ol.* = 0;
    if (out_is_gzip) |o| o.* = false;
    var raw: ?[*]const u8 = null;
    var raw_len: usize = 0;
    const rc = if_font_svg_glyph(f, glyph_id, &raw, &raw_len);
    if (rc != abi.OK) return rc;
    const data = raw orelse return abi.ERR_PARSE;
    const is_gzip = raw_len >= 2 and data[0] == 0x1F and data[1] == 0x8B;
    if (out_is_gzip) |o| o.* = is_gzip;
    if (is_gzip and raw_len > 18) {
        const flg = data[3];
        var pos: usize = 10;
        if ((flg & 0x04) != 0 and pos + 2 <= raw_len) {
            pos += 2 + (@as(usize, data[pos]) | (@as(usize, data[pos + 1]) << 8));
        }
        if ((flg & 0x08) != 0) {
            while (pos < raw_len and data[pos] != 0) pos += 1;
            pos += 1;
        }
        if ((flg & 0x10) != 0) {
            while (pos < raw_len and data[pos] != 0) pos += 1;
            pos += 1;
        }
        if ((flg & 0x02) != 0) pos += 2;
        if (pos + 8 < raw_len) {
            var inflated: ?*u8 = null;
            var inflated_len: usize = 0;
            const zrc = if_deflate_decompress(data + pos, raw_len - pos - 8, &inflated, &inflated_len);
            if (zrc == abi.OK and inflated != null) {
                od.* = @ptrCast(inflated);
                ol.* = inflated_len;
                return abi.OK;
            }
            c.free(@ptrCast(inflated));
        }
    }
    const copy = abi.allocBytes(raw_len + 1) orelse return abi.ERR_OOM;
    _ = c.memcpy(copy, data, raw_len);
    copy[raw_len] = 0;
    od.* = copy;
    ol.* = raw_len;
    return abi.OK;
}
pub const AatFeature = extern struct { feature_type: u32, setting_count: u32, flags: u32, name_id: u32 };
export fn if_font_aat_features(font: ?*const Font, out: ?[*]AatFeature, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const lp = out_len orelse return abi.ERR_INVALID;
    lp.* = 0;
    if (!f.feat.present or f.feat.len < 12) return abi.ERR_NOT_FOUND;
    const count = rd16(f, f.feat.off + 4);
    lp.* = count;
    if (out) |o| {
        const n = @min(cap, count);
        for (0..n) |i| {
            const rec = f.feat.off + 12 + i * 12;
            if (rec + 12 > f.feat.off + f.feat.len) return abi.ERR_PARSE;
            o[i] = .{ .feature_type = rd16(f, rec), .setting_count = rd16(f, rec + 2), .flags = rd32(f, rec + 8 - 4), .name_id = rd16(f, rec + 10) };
            o[i].flags = rd16(f, rec + 8);
        }
    }
    return abi.OK;
}
export fn if_font_aat_feature_settings(font: ?*const Font, feature_type: u32, out_settings: ?[*]u32, out_name_ids: ?[*]u32, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const lp = out_len orelse return abi.ERR_INVALID;
    lp.* = 0;
    if (!f.feat.present or f.feat.len < 12) return abi.ERR_NOT_FOUND;
    const count = rd16(f, f.feat.off + 4);
    for (0..count) |i| {
        const rec = f.feat.off + 12 + i * 12;
        if (rec + 12 > f.feat.off + f.feat.len) return abi.ERR_PARSE;
        if (rd16(f, rec) != feature_type) continue;
        const n_settings = rd16(f, rec + 2);
        const settings_off = f.feat.off + rd32(f, rec + 4);
        lp.* = n_settings;
        const n = @min(cap, n_settings);
        for (0..n) |j| {
            const srec = settings_off + j * 4;
            if (srec + 4 > f.feat.off + f.feat.len) return abi.ERR_PARSE;
            if (out_settings) |o| o[j] = rd16(f, srec);
            if (out_name_ids) |o| o[j] = rd16(f, srec + 2);
        }
        return abi.OK;
    }
    return abi.ERR_NOT_FOUND;
}
fn aatLookup(f: *const Font, table: usize, gid: u32) ?u32 {
    if (table == 0 or table + 2 > f.len) return null;
    const format = rd16(f, table);
    if (format == 0) {
        if (gid >= f.num_glyphs and f.num_glyphs != 0) return null;
        const rec = table + 2 + @as(usize, gid) * 2;
        if (rec + 2 > f.len) return null;
        return rd16(f, rec);
    }
    if (format == 2 or format == 4 or format == 6) {
        if (table + 10 > f.len) return null;
        const unit_size = rd16(f, table + 2);
        const n_units = rd16(f, table + 4);
        if (unit_size == 0) return null;
        var i: u32 = 0;
        while (i < n_units) : (i += 1) {
            const rec = table + 10 + @as(usize, i) * unit_size;
            if (rec + unit_size > f.len) return null;
            if (format == 6) {
                if (unit_size < 4) return null;
                const g = rd16(f, rec);
                if (g == 0xFFFF) break;
                if (g == gid) return rd16(f, rec + 2);
                continue;
            }
            if (unit_size < 6) return null;
            const last = rd16(f, rec);
            const first = rd16(f, rec + 2);
            if (last == 0xFFFF and first == 0xFFFF) break;
            if (gid < first or gid > last) continue;
            if (format == 2) return rd16(f, rec + 4);
            const values = table + rd16(f, rec + 4);
            const vrec = values + @as(usize, gid - first) * 2;
            if (vrec + 2 > f.len) return null;
            return rd16(f, vrec);
        }
        return null;
    }
    if (format == 8) {
        if (table + 6 > f.len) return null;
        const first = rd16(f, table + 2);
        const count = rd16(f, table + 4);
        if (gid < first or gid >= first + count) return null;
        const rec = table + 6 + @as(usize, gid - first) * 2;
        if (rec + 2 > f.len) return null;
        return rd16(f, rec);
    }
    if (format == 10) {
        if (table + 8 > f.len) return null;
        const unit_size = rd16(f, table + 2);
        const first = rd16(f, table + 4);
        const count = rd16(f, table + 6);
        if (gid < first or gid >= first + count) return null;
        const rec = table + 8 + @as(usize, gid - first) * unit_size;
        if (rec + unit_size > f.len) return null;
        return switch (unit_size) {
            1 => rd8(f, rec),
            2 => rd16(f, rec),
            4 => rd32(f, rec),
            8 => rd32(f, rec + 4),
            else => null,
        };
    }
    return null;
}
fn aatLookup32(f: *const Font, table: usize, gid: u32) ?u32 {
    if (table == 0 or table + 2 > f.len) return null;
    const format = rd16(f, table);
    if (format == 10) return aatLookup(f, table, gid);
    if (format == 0) {
        const rec = table + 2 + @as(usize, gid) * 4;
        if (rec + 4 > f.len) return null;
        return rd32(f, rec);
    }
    if (format == 2 or format == 4 or format == 6) {
        if (table + 10 > f.len) return null;
        const unit_size = rd16(f, table + 2);
        const n_units = rd16(f, table + 4);
        if (unit_size == 0) return null;
        var i: u32 = 0;
        while (i < n_units) : (i += 1) {
            const rec = table + 10 + @as(usize, i) * unit_size;
            if (rec + unit_size > f.len) return null;
            if (format == 6) {
                if (unit_size < 6) return null;
                const g = rd16(f, rec);
                if (g == 0xFFFF) break;
                if (g == gid) return rd32(f, rec + 2);
                continue;
            }
            if (unit_size < 8) return null;
            const last = rd16(f, rec);
            const first = rd16(f, rec + 2);
            if (last == 0xFFFF and first == 0xFFFF) break;
            if (gid < first or gid > last) continue;
            if (format == 2) return rd32(f, rec + 4);
            const values = table + rd16(f, rec + 4);
            const vrec = values + @as(usize, gid - first) * 4;
            if (vrec + 4 > f.len) return null;
            return rd32(f, vrec);
        }
        return null;
    }
    if (format == 8) {
        if (table + 6 > f.len) return null;
        const first = rd16(f, table + 2);
        const count = rd16(f, table + 4);
        if (gid < first or gid >= first + count) return null;
        const rec = table + 6 + @as(usize, gid - first) * 4;
        if (rec + 4 > f.len) return null;
        return rd32(f, rec);
    }
    return null;
}
const AatState = struct {
    n_classes: u32,
    class_table: usize,
    state_array: usize,
    entry_table: usize,
};
fn aatStateHeaderAt(f: *const Font, state_start: usize) ?AatState {
    if (state_start + 16 > f.len) return null;
    const n_classes = rd32(f, state_start);
    if (n_classes == 0 or n_classes > 1024) return null;
    return .{
        .n_classes = n_classes,
        .class_table = state_start + rd32(f, state_start + 4),
        .state_array = state_start + rd32(f, state_start + 8),
        .entry_table = state_start + rd32(f, state_start + 12),
    };
}
fn aatClassOf(f: *const Font, st: AatState, gid: u32, is_eot: bool) u32 {
    if (is_eot) return 0;
    const cls = aatLookup(f, st.class_table, gid) orelse return 1;
    if (cls >= st.n_classes) return 1;
    return cls;
}
fn morxInsertGlyphs(glyphs: *Vec(u32), at_in: usize, list: []const u32) usize {
    var at = @min(at_in, glyphs.len);
    var inserted: usize = 0;
    for (list) |gid| {
        if (!glyphs.push(0)) break;
        inserted += 1;
        var j = glyphs.len - 1;
        while (j > at) : (j -= 1) glyphs.items.?[j] = glyphs.items.?[j - 1];
        glyphs.items.?[at] = gid;
        at += 1;
    }
    return inserted;
}
fn morxApplySubtable(f: *const Font, subtable: usize, glyphs: *Vec(u32)) bool {
    if (subtable + 12 > f.len) return false;
    const coverage = rd32(f, subtable + 4);
    const sub_type = coverage & 0xFF;
    const state_start = subtable + 12;
    if (sub_type == 4) {
        for (0..glyphs.len) |i| {
            if (aatLookup(f, state_start, glyphs.at(i))) |rep| {
                if (rep != 0 and rep < f.num_glyphs) glyphs.items.?[i] = rep;
            }
        }
        return true;
    }
    const st = aatStateHeaderAt(f, state_start) orelse return false;
    const entry_size: usize = switch (sub_type) {
        0 => 4,
        1, 5 => 8,
        2 => 6,
        else => return false,
    };
    var state: u32 = 0;
    var mark: ?usize = null;
    var mark_last: ?usize = null;
    var lig_pos = Vec(u32){};
    defer lig_pos.deinit();
    var i: usize = 0;
    var guard: usize = 0;
    while (i <= glyphs.len) {
        guard += 1;
        if (guard > glyphs.len * 16 + 4096) break;
        const is_eot = i >= glyphs.len;
        const gid: u32 = if (is_eot) 0 else glyphs.at(i);
        const cls = aatClassOf(f, st, gid, is_eot);
        const entry_index = rd16(f, st.state_array + (@as(usize, state) * st.n_classes + cls) * 2);
        const entry = st.entry_table + @as(usize, entry_index) * entry_size;
        if (entry + entry_size > f.len) break;
        const new_state = rd16(f, entry);
        const flags = rd16(f, entry + 2);
        var advance = (flags & 0x4000) == 0;
        if (sub_type == 0) {
            if ((flags & 0x8000) != 0 and !is_eot) mark = i;
            if ((flags & 0x2000) != 0 and !is_eot) mark_last = i;
            const verb = flags & 0x000F;
            if (verb != 0 and mark != null) {
                const start = mark.?;
                const end = if (mark_last) |ml| @min(ml + 1, glyphs.len) else @min(i + 1, glyphs.len);
                const map = [16]u8{ 0x00, 0x10, 0x01, 0x11, 0x20, 0x30, 0x02, 0x03, 0x12, 0x13, 0x21, 0x31, 0x22, 0x32, 0x23, 0x33 };
                const mv = map[verb];
                const l_count: usize = @min(@as(usize, mv >> 4), 2);
                const r_count: usize = @min(@as(usize, mv & 0x0F), 2);
                if (end > start and end - start >= l_count + r_count and end - start <= 256) {
                    var tmp: [256]u32 = undefined;
                    const seg_len = end - start;
                    for (0..seg_len) |k| tmp[k] = glyphs.at(start + k);
                    var out_pos = start;
                    var r_idx: usize = 0;
                    while (r_idx < r_count) : (r_idx += 1) {
                        const src = if ((mv & 0x0F) == 3) seg_len - 1 - r_idx else seg_len - r_count + r_idx;
                        glyphs.items.?[out_pos] = tmp[src];
                        out_pos += 1;
                    }
                    var mid = l_count;
                    while (mid < seg_len - r_count) : (mid += 1) {
                        glyphs.items.?[out_pos] = tmp[mid];
                        out_pos += 1;
                    }
                    var l_idx: usize = 0;
                    while (l_idx < l_count) : (l_idx += 1) {
                        const src = if ((mv >> 4) == 3) l_count - 1 - l_idx else l_idx;
                        glyphs.items.?[out_pos] = tmp[src];
                        out_pos += 1;
                    }
                }
                mark = null;
                mark_last = null;
            }
        } else if (sub_type == 1) {
            if ((flags & 0x8000) != 0 and !is_eot) mark = i;
            if (state_start + 20 <= f.len) {
                const subst_table = state_start + rd32(f, state_start + 16);
                const mark_index = rd16(f, entry + 4);
                const current_index = rd16(f, entry + 6);
                if (mark_index != 0xFFFF and mark != null and subst_table + @as(usize, mark_index) * 4 + 4 <= f.len) {
                    const lookup_rel = rd32(f, subst_table + @as(usize, mark_index) * 4);
                    if (lookup_rel != 0) {
                        if (aatLookup(f, subst_table + lookup_rel, glyphs.at(mark.?))) |rep| {
                            if (rep != 0 and rep < f.num_glyphs) glyphs.items.?[mark.?] = rep;
                        }
                    }
                }
                if (current_index != 0xFFFF and !is_eot and subst_table + @as(usize, current_index) * 4 + 4 <= f.len) {
                    const lookup_rel = rd32(f, subst_table + @as(usize, current_index) * 4);
                    if (lookup_rel != 0) {
                        if (aatLookup(f, subst_table + lookup_rel, glyphs.at(i))) |rep| {
                            if (rep != 0 and rep < f.num_glyphs) glyphs.items.?[i] = rep;
                        }
                    }
                }
            }
        } else if (sub_type == 2) {
            if ((flags & 0x8000) != 0 and !is_eot) {
                if (!lig_pos.push(@intCast(i))) return false;
            }
            const action_index = rd16(f, entry + 4);
            if ((flags & 0x2000) != 0 and action_index != 0xFFFF and state_start + 28 <= f.len) {
                const action_table = state_start + rd32(f, state_start + 16);
                const component_table = state_start + rd32(f, state_start + 20);
                const ligature_table = state_start + rd32(f, state_start + 24);
                var action_pos = action_table + @as(usize, action_index) * 4;
                var sum: i64 = 0;
                var first_pos: ?usize = null;
                var steps: usize = 0;
                var completed = false;
                while (steps < 64) : (steps += 1) {
                    if (action_pos + 4 > f.len) break;
                    const action = rd32(f, action_pos);
                    action_pos += 4;
                    const is_last = (action & 0x80000000) != 0;
                    const store = (action & 0x40000000) != 0 or is_last;
                    var offset: i64 = @intCast(action & 0x3FFFFFFF);
                    if (offset > 0x1FFFFFFF) offset -= 0x40000000;
                    if (lig_pos.len == 0) break;
                    const pos: usize = lig_pos.at(lig_pos.len - 1);
                    lig_pos.len -= 1;
                    if (first_pos == null or pos < first_pos.?) first_pos = pos;
                    if (store) {
                        const comp_index = offset + @as(i64, @intCast(glyphs.at(pos)));
                        if (comp_index < 0) break;
                        const comp_rec = component_table + @as(usize, @intCast(comp_index)) * 2;
                        if (comp_rec + 2 > f.len) break;
                        sum += rd16(f, comp_rec);
                    }
                    if (is_last) {
                        completed = true;
                        break;
                    }
                }
                if (completed and first_pos != null and sum >= 0) {
                    const lig_rec = ligature_table + @as(usize, @intCast(sum)) * 2;
                    if (lig_rec + 2 <= f.len) {
                        const lig_gid = rd16(f, lig_rec);
                        const span_start = first_pos.?;
                        const span_end = @min(i + 1, glyphs.len);
                        if (lig_gid < f.num_glyphs and span_end > span_start) {
                            glyphs.items.?[span_start] = lig_gid;
                            const tail = glyphs.len - span_end;
                            for (0..tail) |k| glyphs.items.?[span_start + 1 + k] = glyphs.items.?[span_end + k];
                            glyphs.len -= span_end - span_start - 1;
                            i = span_start;
                            advance = true;
                        }
                    }
                }
                lig_pos.len = 0;
            }
        } else if (sub_type == 5) {
            const current_count: usize = (flags >> 5) & 0x1F;
            const marked_count: usize = flags & 0x1F;
            const current_before = (flags & 0x0800) != 0;
            const marked_before = (flags & 0x0400) != 0;
            const current_index = rd16(f, entry + 4);
            const marked_index = rd16(f, entry + 6);
            if (state_start + 20 <= f.len) {
                const insert_table = state_start + rd32(f, state_start + 16);
                var shift: usize = 0;
                if (marked_count > 0 and marked_index != 0xFFFF and mark != null) {
                    var list: [31]u32 = undefined;
                    var valid = true;
                    for (0..marked_count) |k| {
                        const rec = insert_table + (@as(usize, marked_index) + k) * 2;
                        if (rec + 2 > f.len) {
                            valid = false;
                            break;
                        }
                        list[k] = rd16(f, rec);
                        if (list[k] >= f.num_glyphs) valid = false;
                    }
                    if (valid) {
                        const at = if (marked_before) mark.? else @min(mark.? + 1, glyphs.len);
                        shift += morxInsertGlyphs(glyphs, at, list[0..marked_count]);
                        if (at <= i) i += shift;
                        if (mark) |mk| {
                            if (at <= mk) mark = mk + shift;
                        }
                    }
                }
                if (current_count > 0 and current_index != 0xFFFF) {
                    var list: [31]u32 = undefined;
                    var valid = true;
                    for (0..current_count) |k| {
                        const rec = insert_table + (@as(usize, current_index) + k) * 2;
                        if (rec + 2 > f.len) {
                            valid = false;
                            break;
                        }
                        list[k] = rd16(f, rec);
                        if (list[k] >= f.num_glyphs) valid = false;
                    }
                    if (valid) {
                        const at = if (current_before) @min(i, glyphs.len) else @min(i + 1, glyphs.len);
                        const inserted = morxInsertGlyphs(glyphs, at, list[0..current_count]);
                        if (at <= i) i += inserted;
                    }
                }
            }
            if ((flags & 0x8000) != 0 and !is_eot) mark = i;
        }
        state = new_state;
        if (is_eot) break;
        if (advance) i += 1;
    }
    return true;
}
export fn if_font_morx_apply(font: ?*const Font, features: ?[*]const u32, feature_count: usize, vertical: bool, glyphs: ?[*]u32, count: usize, cap: usize, out_count: ?*usize) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const lp = out_count orelse return abi.ERR_INVALID;
    const g = glyphs orelse return abi.ERR_INVALID;
    lp.* = count;
    if (!f.morx.present or f.morx.len < 8) return abi.ERR_NOT_FOUND;
    var buf = Vec(u32){};
    defer buf.deinit();
    for (0..count) |i| {
        if (!buf.push(g[i])) return abi.ERR_OOM;
    }
    const n_chains = rd32(f, f.morx.off + 4);
    var chain = f.morx.off + 8;
    var ci: u32 = 0;
    while (ci < n_chains) : (ci += 1) {
        if (chain + 16 > f.morx.off + f.morx.len) return abi.ERR_PARSE;
        var flags = rd32(f, chain);
        const chain_len = rd32(f, chain + 4);
        const n_feature_entries = rd32(f, chain + 8);
        const n_subtables = rd32(f, chain + 12);
        var pos = chain + 16;
        for (0..n_feature_entries) |_| {
            if (pos + 12 > f.len) return abi.ERR_PARSE;
            const feature_type = rd16(f, pos);
            const feature_setting = rd16(f, pos + 2);
            const enable_flags = rd32(f, pos + 4);
            const disable_flags = rd32(f, pos + 8);
            var selected = false;
            if (features) |feats| {
                for (0..feature_count) |k| {
                    if (feats[k * 2] == feature_type and feats[k * 2 + 1] == feature_setting) selected = true;
                }
            }
            if (selected) {
                flags = (flags & ~disable_flags) | enable_flags;
            }
            pos += 12;
        }
        for (0..n_subtables) |_| {
            if (pos + 12 > f.len) return abi.ERR_PARSE;
            const sub_len = rd32(f, pos);
            const coverage = rd32(f, pos + 4);
            const sub_flags = rd32(f, pos + 8);
            const vertical_only = (coverage & 0x80000000) != 0;
            const both_directions = (coverage & 0x20000000) != 0;
            const descending = (coverage & 0x40000000) != 0;
            const direction_ok = both_directions or vertical_only == vertical;
            const active = (flags & sub_flags) != 0;
            if (active and direction_ok) {
                if (descending and buf.len > 1) {
                    var lo: usize = 0;
                    var hi: usize = buf.len;
                    while (lo + 1 < hi) {
                        hi -= 1;
                        const tmp = buf.items.?[lo];
                        buf.items.?[lo] = buf.items.?[hi];
                        buf.items.?[hi] = tmp;
                        lo += 1;
                    }
                    _ = morxApplySubtable(f, pos, &buf);
                    lo = 0;
                    hi = buf.len;
                    while (lo + 1 < hi) {
                        hi -= 1;
                        const tmp = buf.items.?[lo];
                        buf.items.?[lo] = buf.items.?[hi];
                        buf.items.?[hi] = tmp;
                        lo += 1;
                    }
                } else {
                    _ = morxApplySubtable(f, pos, &buf);
                }
            }
            if (sub_len == 0) break;
            pos += sub_len;
        }
        if (chain_len == 0) break;
        chain += chain_len;
    }
    if (buf.len > cap) {
        lp.* = buf.len;
        return abi.ERR_INVALID;
    }
    for (0..buf.len) |i| g[i] = buf.at(i);
    lp.* = buf.len;
    return abi.OK;
}
fn kerxVectorDefault(f: *const Font, subtable: usize, vector_off: usize, tuple_count: u32) ?i32 {
    if (tuple_count == 0) return null;
    const rec = subtable + vector_off;
    if (rec + 2 > f.len) return null;
    return rdi16(f, rec);
}
fn ankrPoint(f: *const Font, gid: u32, index: u32, out_x: *i32, out_y: *i32) bool {
    if (!f.ankr.present or f.ankr.len < 12) return false;
    const lookup_off = rd32(f, f.ankr.off + 4);
    const data_off = rd32(f, f.ankr.off + 8);
    const rel = aatLookup(f, f.ankr.off + lookup_off, gid) orelse return false;
    const rec = f.ankr.off + data_off + rel;
    if (rec + 4 > f.ankr.off + f.ankr.len) return false;
    const count = rd32(f, rec);
    if (index >= count) return false;
    const pt = rec + 4 + @as(usize, index) * 4;
    if (pt + 4 > f.ankr.off + f.ankr.len) return false;
    out_x.* = rdi16(f, pt);
    out_y.* = rdi16(f, pt + 2);
    return true;
}
fn kerxStatePair(f: *const Font, subtable: usize, coverage: u32, tuple_count: u32, left_glyph: u32, right_glyph: u32, vertical: bool, out_value: *i32) bool {
    const sub_type = coverage & 0xFF;
    const state_start = subtable + 12;
    const st = aatStateHeaderAt(f, state_start) orelse return false;
    const reverse = (coverage & 0x10000000) != 0;
    const pair = if (reverse) [2]u32{ right_glyph, left_glyph } else [2]u32{ left_glyph, right_glyph };
    const target_pos: usize = if (reverse) 1 else 0;
    var state: u32 = 0;
    var stack: [8]usize = undefined;
    var stack_len: usize = 0;
    var mark: ?usize = null;
    var total: i32 = 0;
    var found = false;
    var i: usize = 0;
    var guard: usize = 0;
    while (i <= 2) {
        guard += 1;
        if (guard > 64) break;
        const is_eot = i >= 2;
        const gid: u32 = if (is_eot) 0 else pair[i];
        const cls = aatClassOf(f, st, gid, is_eot);
        const entry_index = rd16(f, st.state_array + (@as(usize, state) * st.n_classes + cls) * 2);
        const entry = st.entry_table + @as(usize, entry_index) * 6;
        if (entry + 6 > f.len) break;
        const new_state = rd16(f, entry);
        const flags = rd16(f, entry + 2);
        const action_index = rd16(f, entry + 4);
        if (sub_type == 1) {
            if ((flags & 0x2000) != 0) stack_len = 0;
            if ((flags & 0x8000) != 0 and !is_eot and stack_len < 8) {
                stack[stack_len] = i;
                stack_len += 1;
            }
            if (action_index != 0xFFFF and state_start + 20 <= f.len) {
                const value_table = state_start + rd32(f, state_start + 16);
                var vi: usize = action_index;
                var steps: usize = 0;
                while (steps < 16) : (steps += 1) {
                    const rec = value_table + vi * 2;
                    if (rec + 2 > f.len) break;
                    const raw = rd16(f, rec);
                    if (raw == 0xFFFF) break;
                    if (stack_len == 0) break;
                    stack_len -= 1;
                    const pos = stack[stack_len];
                    var value: i32 = @as(i32, @intCast(raw));
                    if (value >= 32768) value -= 65536;
                    if (tuple_count > 0) {
                        value = kerxVectorDefault(f, subtable, raw, tuple_count) orelse 0;
                    }
                    if (pos == target_pos) {
                        total += value;
                        found = true;
                    }
                    vi += 1;
                    if (tuple_count > 0) vi += tuple_count - 1;
                }
            }
        } else if (sub_type == 4) {
            if ((flags & 0x8000) != 0 and !is_eot) mark = i;
            if (action_index != 0xFFFF and mark != null and !is_eot and state_start + 20 <= f.len) {
                const header_flags = rd32(f, state_start + 16);
                const action_type = header_flags >> 30;
                const action_table = state_start + (header_flags & 0x00FFFFFF);
                if (action_type == 2) {
                    const rec = action_table + @as(usize, action_index) * 8;
                    if (rec + 8 <= f.len) {
                        const mark_x = rdi16(f, rec);
                        const mark_y = rdi16(f, rec + 2);
                        const curr_x = rdi16(f, rec + 4);
                        const curr_y = rdi16(f, rec + 6);
                        if (mark.? == target_pos or i == target_pos) {
                            total += if (vertical) curr_y - mark_y else curr_x - mark_x;
                            found = true;
                        }
                    }
                } else if (action_type == 1) {
                    const rec = action_table + @as(usize, action_index) * 4;
                    if (rec + 4 <= f.len) {
                        var mark_x: i32 = 0;
                        var mark_y: i32 = 0;
                        var curr_x: i32 = 0;
                        var curr_y: i32 = 0;
                        if (ankrPoint(f, pair[mark.?], rd16(f, rec), &mark_x, &mark_y) and ankrPoint(f, pair[i], rd16(f, rec + 2), &curr_x, &curr_y)) {
                            total += if (vertical) curr_y - mark_y else curr_x - mark_x;
                            found = true;
                        }
                    }
                }
            }
        } else {
            return false;
        }
        state = new_state;
        if (is_eot) break;
        if ((flags & 0x4000) == 0) i += 1;
    }
    if (found) out_value.* = total;
    return found;
}
export fn if_font_kerx(font: ?*const Font, left_glyph: u32, right_glyph: u32, size: f32, vertical: bool, out_adjust: ?*f32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out_adjust orelse return abi.ERR_INVALID;
    o.* = 0;
    if (!f.kerx.present or f.kerx.len < 8) return abi.ERR_NOT_FOUND;
    const scale = size / @as(f32, @floatFromInt(f.units_per_em));
    const version = rd16(f, f.kerx.off);
    const n_tables = rd32(f, f.kerx.off + 4);
    var pos = f.kerx.off + 8;
    var total: i32 = 0;
    var found = false;
    for (0..@min(n_tables, 256)) |_| {
        if (pos + 12 > f.kerx.off + f.kerx.len) break;
        const sub_len = rd32(f, pos);
        const coverage = rd32(f, pos + 4);
        const tuple_count = if (version >= 4) rd32(f, pos + 8) else 0;
        const sub_type = coverage & 0xFF;
        const is_vertical = (coverage & 0x80000000) != 0;
        if (is_vertical == vertical) {
            if (sub_type == 0 and pos + 28 <= f.len) {
                const n_pairs = rd32(f, pos + 12);
                var lo: u32 = 0;
                var hi: u32 = n_pairs;
                while (lo < hi) {
                    const mid = lo + (hi - lo) / 2;
                    const rec = pos + 28 + @as(usize, mid) * 6;
                    if (rec + 6 > f.len) break;
                    const key = (rd16(f, rec) << 16) | rd16(f, rec + 2);
                    const want = (left_glyph << 16) | right_glyph;
                    if (want < key) {
                        hi = mid;
                    } else if (want > key) {
                        lo = mid + 1;
                    } else {
                        if (tuple_count > 0) {
                            total += kerxVectorDefault(f, pos, rd16(f, rec + 4), tuple_count) orelse 0;
                        } else {
                            total += rdi16(f, rec + 4);
                        }
                        found = true;
                        break;
                    }
                }
            } else if (sub_type == 2 and pos + 28 <= f.len) {
                const left_class_off = rd32(f, pos + 16);
                const right_class_off = rd32(f, pos + 20);
                const array_off = rd32(f, pos + 24);
                const left_class = aatLookup(f, pos + left_class_off, left_glyph) orelse 0;
                const right_class = aatLookup(f, pos + right_class_off, right_glyph) orelse 0;
                const rec = pos + array_off + left_class + right_class;
                if (rec + 2 <= f.len and (left_class != 0 or right_class != 0)) {
                    if (tuple_count > 0) {
                        total += kerxVectorDefault(f, pos, rd16(f, rec), tuple_count) orelse 0;
                    } else {
                        total += rdi16(f, rec);
                    }
                    found = true;
                }
            } else if (sub_type == 6 and pos + 32 <= f.len) {
                const fmt_flags = rd32(f, pos + 12);
                const values_long = (fmt_flags & 1) != 0;
                const row_count = rd16(f, pos + 16);
                const column_count = rd16(f, pos + 18);
                const row_off = rd32(f, pos + 20);
                const col_off = rd32(f, pos + 24);
                const array_off = rd32(f, pos + 28);
                const row_index = if (values_long) (aatLookup32(f, pos + row_off, left_glyph) orelse 0) else (aatLookup(f, pos + row_off, left_glyph) orelse 0);
                const col_index = if (values_long) (aatLookup32(f, pos + col_off, right_glyph) orelse 0) else (aatLookup(f, pos + col_off, right_glyph) orelse 0);
                const index = row_index + col_index;
                if (row_count > 0 and column_count > 0 and index < @as(u32, row_count) * column_count and (row_index != 0 or col_index != 0)) {
                    if (values_long) {
                        const rec = pos + array_off + @as(usize, index) * 4;
                        if (rec + 4 <= f.len) {
                            const raw: i32 = @bitCast(rd32(f, rec));
                            if (tuple_count > 0) {
                                const vec_base = if (pos + 36 <= f.len) rd32(f, pos + 32) else 0;
                                total += kerxVectorDefault(f, pos + vec_base, @intCast(@max(raw, 0)), tuple_count) orelse 0;
                            } else {
                                total += raw;
                            }
                            found = true;
                        }
                    } else {
                        const rec = pos + array_off + @as(usize, index) * 2;
                        if (rec + 2 <= f.len) {
                            if (tuple_count > 0) {
                                const vec_base = if (pos + 36 <= f.len) rd32(f, pos + 32) else 0;
                                total += kerxVectorDefault(f, pos + vec_base, rd16(f, rec), tuple_count) orelse 0;
                            } else {
                                total += rdi16(f, rec);
                            }
                            found = true;
                        }
                    }
                }
            } else if (sub_type == 1 or sub_type == 4) {
                var value: i32 = 0;
                if (kerxStatePair(f, pos, coverage, tuple_count, left_glyph, right_glyph, vertical, &value)) {
                    total += value;
                    found = true;
                }
            }
        }
        if (sub_len == 0) break;
        pos += sub_len;
    }
    o.* = @as(f32, @floatFromInt(total)) * scale;
    return if (found) abi.OK else abi.ERR_NOT_FOUND;
}
export fn if_font_anchor_point(font: ?*const Font, glyph_id: u32, size: f32, out_x: ?*f32, out_y: ?*f32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const ox = out_x orelse return abi.ERR_INVALID;
    const oy = out_y orelse return abi.ERR_INVALID;
    var x: i32 = 0;
    var y: i32 = 0;
    if (!ankrPoint(f, glyph_id, 0, &x, &y)) return abi.ERR_NOT_FOUND;
    const scale = size / @as(f32, @floatFromInt(f.units_per_em));
    ox.* = @as(f32, @floatFromInt(x)) * scale;
    oy.* = @as(f32, @floatFromInt(y)) * scale;
    return abi.OK;
}
export fn if_font_tracking(font: ?*const Font, track: f32, size: f32, vertical: bool, out_adjust: ?*f32) callconv(.c) c_int {
    const f = font orelse return abi.ERR_INVALID;
    const o = out_adjust orelse return abi.ERR_INVALID;
    o.* = 0;
    if (!f.trak.present or f.trak.len < 12) return abi.ERR_NOT_FOUND;
    const horiz_off = rd16(f, f.trak.off + 6);
    const vert_off = rd16(f, f.trak.off + 8);
    const data_off = if (vertical) vert_off else horiz_off;
    if (data_off == 0) return abi.ERR_NOT_FOUND;
    const data = f.trak.off + data_off;
    if (data + 6 > f.trak.off + f.trak.len) return abi.ERR_PARSE;
    const n_tracks = rd16(f, data);
    const n_sizes = rd16(f, data + 2);
    const size_table = data + rd32(f, data + 4);
    var best: ?usize = null;
    var best_diff: f32 = 1e30;
    for (0..n_tracks) |i| {
        const rec = data + 6 + i * 8;
        if (rec + 8 > f.len) break;
        const value = fixed1616At(f, rec);
        const diff = @abs(value - track);
        if (diff < best_diff) {
            best_diff = diff;
            best = rec;
        }
    }
    const rec = best orelse return abi.ERR_NOT_FOUND;
    const values = data + rd16(f, rec + 6);
    if (n_sizes == 0) return abi.ERR_PARSE;
    var result: f32 = @floatFromInt(rdi16(f, values));
    var prev_size: f32 = fixed1616At(f, size_table);
    var prev_value = result;
    for (1..n_sizes) |i| {
        const sz = fixed1616At(f, size_table + i * 4);
        const val: f32 = @floatFromInt(rdi16(f, values + i * 2));
        if (size <= sz) {
            if (sz > prev_size) {
                const t = (size - prev_size) / (sz - prev_size);
                result = prev_value + t * (val - prev_value);
            } else {
                result = val;
            }
            o.* = result;
            return abi.OK;
        }
        prev_size = sz;
        prev_value = val;
        result = val;
    }
    o.* = result;
    return abi.OK;
}
