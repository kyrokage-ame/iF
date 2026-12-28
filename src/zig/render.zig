const abi = @import("abi.zig");
const builtin = @import("builtin");
const c = abi.c;
extern fn if_utf8_count(s: [*]const u8, len: usize) usize;
extern fn if_utf8_decode(s: [*]const u8, len: usize, out_cp: *u32) usize;
const ColorStop = extern struct { color: u32, pos: f32, pos_kind: c_int, has_pos: bool };
const Gradient = extern struct { kind: c_int, repeating: bool, angle_deg: f32, cx: f32, cy: f32, rx: f32, ry: f32, shape: c_int, size_kind: c_int, stop_count: c_int, stops: [16]ColorStop };
const CssFilter = extern struct { kind: c_int, amount: f32, dx: f32, dy: f32, blur: f32, color: u32 };
extern fn if_gradient_parse(s: [*:0]const u8, font_size: f32, out: *Gradient) c_int;
extern fn if_gradient_sample(g: *const Gradient, x: f32, y: f32, width: f32, height: f32) u32;
extern fn if_gradient_pack_mixed(pct: f32, px: f32) f32;
extern fn if_gradient_mixed_parts(code: f32, out_pct: ?*f32, out_px: ?*f32) bool;
extern fn if_gradient_stop_is_hint(pos_kind: c_int) bool;
extern fn if_gradient_scale_stop_pos(pos: f32, pos_kind: c_int, scale: f32, out_pos: ?*f32, out_kind: ?*c_int) bool;
extern fn if_gradient_scale_size_branch(stored: f32, scale: f32) f32;
extern fn if_gradient_scale_center_code(code: c_int, coarse: bool, scale: f32) c_int;
extern fn if_gradient_center2_in_rx(kind: c_int) bool;
extern fn if_gradient_center2_stored(shape: c_int, stored: f32) bool;
extern fn if_gradient_scale_center2(stored: f32, scale: f32) f32;
extern fn if_gradient_scale_shape_size_branch(shape: c_int, scale: f32) c_int;
extern fn if_filter_parse(s: [*:0]const u8, font_size: f32, out: [*]CssFilter, cap: usize, out_len: *usize) c_int;
extern fn if_filter_apply_image(filters: [*]const CssFilter, len: usize, pixels: [*]u32, width: c_int, height: c_int) c_int;
extern "c" fn sin(x: f64) f64;
extern "c" fn cos(x: f64) f64;
extern "c" fn atan2(y: f64, x: f64) f64;
extern "c" fn pow(x: f64, y: f64) f64;
const glyph_rows = [_][7][]const u8{
    .{ ".....", ".....", ".....", ".....", ".....", ".....", "....." },
    .{ "..#..", "..#..", "..#..", "..#..", "..#..", ".....", "..#.." },
    .{ ".#.#.", ".#.#.", ".#.#.", ".....", ".....", ".....", "....." },
    .{ ".#.#.", ".#.#.", "#####", ".#.#.", "#####", ".#.#.", ".#.#." },
    .{ "..#..", ".####", "#.#..", ".###.", "..#.#", "####.", "..#.." },
    .{ "##..#", "##.#.", "....#", "...#.", "..#..", ".#...", "#..##" },
    .{ ".##..", "#..#.", "#.#..", ".#...", "#.#.#", "#..#.", ".##.#" },
    .{ "..#..", "..#..", ".#...", ".....", ".....", ".....", "....." },
    .{ "...#.", "..#..", ".#...", ".#...", ".#...", "..#..", "...#." },
    .{ ".#...", "..#..", "...#.", "...#.", "...#.", "..#..", ".#..." },
    .{ ".....", ".#.#.", "..#..", "#####", "..#..", ".#.#.", "....." },
    .{ ".....", "..#..", "..#..", "#####", "..#..", "..#..", "....." },
    .{ ".....", ".....", ".....", ".....", ".##..", ".##..", ".#..." },
    .{ ".....", ".....", ".....", "#####", ".....", ".....", "....." },
    .{ ".....", ".....", ".....", ".....", ".....", ".##..", ".##.." },
    .{ "....#", "....#", "...#.", "..#..", ".#...", "#....", "#...." },
    .{ ".###.", "#..##", "#.#.#", "##..#", "#...#", "#...#", ".###." },
    .{ "..#..", ".##..", "#.#..", "..#..", "..#..", "..#..", "#####" },
    .{ ".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####" },
    .{ ".###.", "#...#", "....#", "..##.", "....#", "#...#", ".###." },
    .{ "...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#." },
    .{ "#####", "#....", "####.", "....#", "....#", "#...#", ".###." },
    .{ "..##.", ".#...", "#....", "####.", "#...#", "#...#", ".###." },
    .{ "#####", "....#", "...#.", "..#..", "..#..", "..#..", "..#.." },
    .{ ".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###." },
    .{ ".###.", "#...#", "#...#", ".####", "....#", "...#.", ".##.." },
    .{ ".....", ".##..", ".##..", ".....", ".##..", ".##..", "....." },
    .{ ".....", ".##..", ".##..", ".....", ".##..", ".##..", ".#..." },
    .{ "...#.", "..#..", ".#...", "#....", ".#...", "..#..", "...#." },
    .{ ".....", ".....", "#####", ".....", "#####", ".....", "....." },
    .{ ".#...", "..#..", "...#.", "....#", "...#.", "..#..", ".#..." },
    .{ ".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#.." },
    .{ ".###.", "#...#", "#.###", "#.#.#", "#.#..", "#....", ".###." },
    .{ ".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#" },
    .{ "####.", "#...#", "#...#", "####.", "#...#", "#...#", "####." },
    .{ ".###.", "#...#", "#....", "#....", "#....", "#...#", ".###." },
    .{ "###..", "#..#.", "#...#", "#...#", "#...#", "#..#.", "###.." },
    .{ "#####", "#....", "#....", "####.", "#....", "#....", "#####" },
    .{ "#####", "#....", "#....", "####.", "#....", "#....", "#...." },
    .{ ".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###." },
    .{ "#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#" },
    .{ ".###.", "..#..", "..#..", "..#..", "..#..", "..#..", ".###." },
    .{ "..###", "....#", "....#", "....#", "....#", "#...#", ".###." },
    .{ "#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#" },
    .{ "#....", "#....", "#....", "#....", "#....", "#....", "#####" },
    .{ "#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#" },
    .{ "#...#", "##..#", "##..#", "#.#.#", "#..##", "#..##", "#...#" },
    .{ ".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###." },
    .{ "####.", "#...#", "#...#", "####.", "#....", "#....", "#...." },
    .{ ".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#" },
    .{ "####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#" },
    .{ ".####", "#....", "#....", ".###.", "....#", "....#", "####." },
    .{ "#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.." },
    .{ "#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###." },
    .{ "#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.." },
    .{ "#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#" },
    .{ "#...#", ".#.#.", "..#..", "..#..", "..#..", ".#.#.", "#...#" },
    .{ "#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.." },
    .{ "#####", "....#", "...#.", "..#..", ".#...", "#....", "#####" },
    .{ "..##.", "..#..", "..#..", "..#..", "..#..", "..#..", "..##." },
    .{ "#....", "#....", ".#...", "..#..", "...#.", "....#", "....#" },
    .{ ".##..", "..#..", "..#..", "..#..", "..#..", "..#..", ".##.." },
    .{ "..#..", ".#.#.", "#...#", ".....", ".....", ".....", "....." },
    .{ ".....", ".....", ".....", ".....", ".....", ".....", "#####" },
    .{ "..#..", "..#..", "...#.", ".....", ".....", ".....", "....." },
    .{ ".....", ".....", ".###.", "....#", ".####", "#...#", ".####" },
    .{ "#....", "#....", "####.", "#...#", "#...#", "#...#", "####." },
    .{ ".....", ".....", ".###.", "#....", "#....", "#...#", ".###." },
    .{ "....#", "....#", ".####", "#...#", "#...#", "#...#", ".####" },
    .{ ".....", ".....", ".###.", "#...#", "#####", "#....", ".###." },
    .{ "..##.", ".#...", ".#...", "####.", ".#...", ".#...", ".#..." },
    .{ ".....", ".####", "#...#", "#...#", ".####", "....#", ".###." },
    .{ "#....", "#....", "####.", "#...#", "#...#", "#...#", "#...#" },
    .{ "..#..", ".....", ".##..", "..#..", "..#..", "..#..", ".###." },
    .{ "...#.", ".....", "..##.", "...#.", "...#.", "#..#.", ".##.." },
    .{ "#....", "#....", "#..#.", "#.#..", "##...", "#.#..", "#..#." },
    .{ ".##..", "..#..", "..#..", "..#..", "..#..", "..#..", ".###." },
    .{ ".....", ".....", "##.#.", "#.#.#", "#.#.#", "#.#.#", "#.#.#" },
    .{ ".....", ".....", "####.", "#...#", "#...#", "#...#", "#...#" },
    .{ ".....", ".....", ".###.", "#...#", "#...#", "#...#", ".###." },
    .{ ".....", "####.", "#...#", "#...#", "####.", "#....", "#...." },
    .{ ".....", ".####", "#...#", "#...#", ".####", "....#", "....#" },
    .{ ".....", ".....", "#.##.", "##..#", "#....", "#....", "#...." },
    .{ ".....", ".....", ".####", "#....", ".###.", "....#", "####." },
    .{ ".#...", ".#...", "####.", ".#...", ".#...", ".#..#", "..##." },
    .{ ".....", ".....", "#...#", "#...#", "#...#", "#..##", ".##.#" },
    .{ ".....", ".....", "#...#", "#...#", "#...#", ".#.#.", "..#.." },
    .{ ".....", ".....", "#...#", "#.#.#", "#.#.#", "#.#.#", ".#.#." },
    .{ ".....", ".....", "#...#", ".#.#.", "..#..", ".#.#.", "#...#" },
    .{ ".....", ".....", "#...#", "#...#", "#...#", ".####", "....#" },
    .{ ".....", ".....", "#####", "...#.", "..#..", ".#...", "#####" },
    .{ "...##", "..#..", "..#..", ".##..", "..#..", "..#..", "...##" },
    .{ "..#..", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.." },
    .{ "##...", "..#..", "..#..", "..##.", "..#..", "..#..", "##..." },
    .{ ".....", ".....", ".##.#", "#..##", ".....", ".....", "....." },
};
const glyphs: [95][7]u5 = blk: {
    @setEvalBranchQuota(100000);
    var g: [95][7]u5 = undefined;
    for (glyph_rows, 0..) |rows, i| {
        for (rows, 0..) |row, j| {
            var bits: u5 = 0;
            for (row, 0..) |ch, k| {
                if (ch == '#') bits |= @as(u5, 1) << @intCast(4 - k);
            }
            g[i][j] = bits;
        }
    }
    break :blk g;
};

const FontHandle = opaque {};
const GlyphBitmap = extern struct { width: c_int, height: c_int, left: c_int, top: c_int, stride: c_int, advance_x: f32, advance_y: f32, pixels: ?[*]u8 };
extern fn if_font_load_file(path: [*:0]const u8, face_index: c_int, out: *?*FontHandle) c_int;
extern fn if_font_load_memory(data: ?[*]const u8, len: usize, face_index: c_int, out: *?*FontHandle) c_int;
extern fn if_font_data_create(data: ?[*]const u8, len: usize, out: *?*anyopaque) c_int;
extern fn if_font_data_destroy(blob: ?*anyopaque) void;
extern fn if_font_load_shared(blob: ?*anyopaque, face_index: c_int, out: *?*FontHandle) c_int;
extern fn if_font_destroy(font: ?*FontHandle) void;
extern fn if_font_file_face_count(path: [*:0]const u8) c_int;
extern fn if_font_collection_face_count(data: ?[*]const u8, len: usize) usize;
extern fn if_font_last_file_errno() c_int;
extern fn if_font_last_file_stage() c_int;
extern fn if_font_last_mmap_errno() c_int;
extern "c" fn strerror(errnum: c_int) ?[*:0]const u8;
extern "c" fn opendir(name: [*:0]const u8) ?*anyopaque;
extern "c" fn readdir(dir: ?*anyopaque) ?*anyopaque;
extern "c" fn closedir(dir: ?*anyopaque) c_int;
extern "c" fn __errno_location() *c_int;
extern "c" fn __errno() *c_int;
extern "c" fn __error() *c_int;
extern "c" fn _errno() *c_int;
fn renderErrno() c_int {
    if (comptime builtin.os.tag == .windows) return _errno().*;
    if (comptime builtin.abi == .android or builtin.abi == .androideabi) return __errno().*;
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) return __error().*;
    return __errno_location().*;
}
extern fn if_font_family_name(font: ?*const FontHandle) ?[*:0]const u8;
extern fn if_font_is_mapped(font: ?*const FontHandle) bool;
extern fn if_font_data_bytes(font: ?*const FontHandle) usize;
extern fn if_font_set_variation(font: ?*FontHandle, tag: u32, value: f32) c_int;
extern fn if_font_has_variation(font: ?*const FontHandle) bool;
extern fn if_font_color_format(font: ?*const FontHandle) u32;
extern fn if_font_sbix_info(font: ?*const FontHandle, out_strikes: ?*u32, out_min_ppem: ?*u32, out_max_ppem: ?*u32) c_int;
extern fn if_font_sbix_graphic_counts(font: ?*const FontHandle, out_png: ?*u32, out_jpg: ?*u32, out_tiff: ?*u32, out_dupe: ?*u32, out_other: ?*u32, out_empty: ?*u32) c_int;
extern fn if_font_sbix_glyph_info(font: ?*const FontHandle, glyph_id: u32, ppem: u32, out_tag: ?*u32, out_len: ?*u32, out_left: ?*c_int, out_top: ?*c_int, out_strike_ppem: ?*u32, out_head: ?*u32) c_int;
extern fn if_font_sbix_other_tag(font: ?*const FontHandle, out_tag: ?*u32, out_count: ?*u32) c_int;
extern fn if_font_sbix_glyph_head(font: ?*const FontHandle, glyph_id: u32, ppem: u32, buf: ?[*]u8, cap: usize, out_len: ?*u32) c_int;
extern fn if_font_sbix_glyph_slice(font: ?*const FontHandle, glyph_id: u32, ppem: u32, offset: u32, buf: ?[*]u8, cap: usize, out_len: ?*u32, out_total: ?*u32) c_int;
extern fn if_font_sbix_emj1_scan(font: ?*const FontHandle, glyph_id: u32, ppem: u32, out_first_magic: ?*u32, out_first_offset: ?*u32, out_block_count: ?*u32) c_int;
extern fn if_font_sbix_emj1_block_fields(font: ?*const FontHandle, glyph_id: u32, ppem: u32, out_fields: ?[*]u32, cap: usize) c_int;
extern fn if_font_sbix_emj1_bvx2_probe(font: ?*const FontHandle, glyph_id: u32, ppem: u32, out_mask: ?*u32) c_int;
extern fn if_font_sbix_emj1_offsets(font: ?*const FontHandle, glyph_id: u32, ppem: u32, out_offsets: ?[*]u32, out_magics: ?[*]u32, cap: usize, out_count: ?*u32) c_int;
extern fn if_font_sbix_emj1_bvx2_packed_probe(font: ?*const FontHandle, glyph_id: u32, ppem: u32, out_fields: ?[*]u32, cap: usize, out_mask: ?*u32) c_int;
extern fn if_font_glyph_id(font: ?*const FontHandle, codepoint: u32) u32;
extern fn if_font_color_bitmap_scaled(font: ?*const FontHandle, glyph_id: u32, size: f32, out: *ColorBitmap) c_int;
extern fn if_font_color_bitmap_free(bitmap: *ColorBitmap) void;
fn diagTagText(tag: u32, buf: *[5]u8) [*:0]const u8 {
    for (0..4) |i| {
        const ch: u8 = @intCast((tag >> @intCast(24 - i * 8)) & 0xFF);
        buf[i] = if (ch >= 0x20 and ch < 0x7F) ch else '.';
    }
    buf[4] = 0;
    return @ptrCast(buf);
}
extern fn if_font_has_glyph(font: ?*const FontHandle, codepoint: u32) bool;
extern fn if_font_codepoint_advance(font: ?*const FontHandle, codepoint: u32, size: f32) f32;
extern fn if_font_rasterize_codepoint(font: ?*const FontHandle, codepoint: u32, size: f32, flags: c_int, out: *GlyphBitmap) c_int;
extern fn if_font_bitmap_free(bitmap: *GlyphBitmap) void;
extern "c" var stderr: ?*anyopaque;
var font_regular: ?*FontHandle = null;
var font_bold: ?*FontHandle = null;
var font_cjk: ?*FontHandle = null;
var font_cjk_bold: ?*FontHandle = null;
var font_emoji: ?*FontHandle = null;
var fonts_tried: bool = false;
var font_load_attempts: usize = 0;
var font_diag_buf: [65536]u8 = @splat(0);
var font_diag_len: usize = 0;
var font_diag_truncated: bool = false;
var font_debug_checked: bool = false;
var font_debug: bool = false;
fn fontDebugEnabled() bool {
    if (!font_debug_checked) {
        font_debug_checked = true;
        if (c.getenv("IF_FONT_DEBUG")) |v| font_debug = v[0] != 0 and v[0] != '0';
    }
    return font_debug;
}
fn diagAppend(text: []const u8) void {
    if (fontDebugEnabled()) _ = c.fprintf(stderr, "%s", text.ptr);
    if (font_diag_len + text.len >= font_diag_buf.len) {
        font_diag_truncated = true;
        return;
    }
    _ = c.memcpy(font_diag_buf[font_diag_len..].ptr, text.ptr, text.len);
    font_diag_len += text.len;
    font_diag_buf[font_diag_len] = 0;
}
fn diagLine(comptime fmt: [*:0]const u8, args: anytype) void {
    var tmp: [1200]u8 = undefined;
    const n = @call(.auto, c.snprintf, .{ &tmp, tmp.len, fmt } ++ args);
    if (n <= 0) return;
    const len = @min(@as(usize, @intCast(n)), tmp.len - 1);
    diagAppend(tmp[0..len]);
}
export fn if_font_diag_snapshot(buf: ?[*]u8, cap: usize) callconv(.c) usize {
    const was_tried = fonts_tried;
    ensureFonts();
    if (was_tried and font_load_attempts < 4 and (font_chain == null or if_font_chain_count(font_chain) == 0)) {
        diagLine("font retry reason=snapshot-empty-chain attempt=%zu\n", .{font_load_attempts + 1});
        loadMissingRoles();
    }
    var state: [8192]u8 = undefined;
    var cache_bytes: usize = 0;
    var cache_entries: usize = 0;
    var cache_budget: usize = 0;
    if_render_font_cache_stats(&cache_bytes, &cache_entries, &cache_budget);
    var emoji_sbix_strikes: u32 = 0;
    var emoji_sbix_min: u32 = 0;
    var emoji_sbix_max: u32 = 0;
    if (font_emoji) |f| _ = if_font_sbix_info(f, &emoji_sbix_strikes, &emoji_sbix_min, &emoji_sbix_max);
    var emoji_sbix_png: u32 = 0;
    var emoji_sbix_jpg: u32 = 0;
    var emoji_sbix_tiff: u32 = 0;
    var emoji_sbix_dupe: u32 = 0;
    var emoji_sbix_other: u32 = 0;
    var emoji_sbix_empty: u32 = 0;
    var emoji_sbix_counts_rc: c_int = -8;
    if (font_emoji) |f| emoji_sbix_counts_rc = if_font_sbix_graphic_counts(f, &emoji_sbix_png, &emoji_sbix_jpg, &emoji_sbix_tiff, &emoji_sbix_dupe, &emoji_sbix_other, &emoji_sbix_empty);
    var emoji_sbix_other_tag: u32 = 0;
    var emoji_sbix_other_tag_count: u32 = 0;
    if (font_emoji) |f| _ = if_font_sbix_other_tag(f, &emoji_sbix_other_tag, &emoji_sbix_other_tag_count);
    var emoji_probe_gid: u32 = 0;
    var emoji_probe_info_rc: c_int = -8;
    var emoji_probe_tag: u32 = 0;
    var emoji_probe_len: u32 = 0;
    var emoji_probe_left: c_int = 0;
    var emoji_probe_top: c_int = 0;
    var emoji_probe_strike: u32 = 0;
    var emoji_probe_head: u32 = 0;
    var emoji_probe_rc: c_int = -8;
    var emoji_probe_w: c_int = 0;
    var emoji_probe_h: c_int = 0;
    var emoji_probe_bleft: c_int = 0;
    var emoji_probe_btop: c_int = 0;
    var emoji_probe_alpha_nz: usize = 0;
    if (font_emoji) |f| {
        emoji_probe_gid = if_font_glyph_id(f, 0x1F600);
        if (emoji_probe_gid != 0) {
            emoji_probe_info_rc = if_font_sbix_glyph_info(f, emoji_probe_gid, 160, &emoji_probe_tag, &emoji_probe_len, &emoji_probe_left, &emoji_probe_top, &emoji_probe_strike, &emoji_probe_head);
            var probe_bmp = ColorBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
            emoji_probe_rc = if_font_color_bitmap_scaled(f, emoji_probe_gid, 20, &probe_bmp);
            emoji_probe_w = probe_bmp.width;
            emoji_probe_h = probe_bmp.height;
            emoji_probe_bleft = probe_bmp.left;
            emoji_probe_btop = probe_bmp.top;
            if (probe_bmp.pixels != null and probe_bmp.width > 0 and probe_bmp.height > 0 and probe_bmp.stride > 0) {
                var py: c_int = 0;
                while (py < probe_bmp.height) : (py += 1) {
                    var px: c_int = 0;
                    while (px < probe_bmp.width) : (px += 1) {
                        if (probe_bmp.pixels.?[@intCast(py * probe_bmp.stride + px * 4 + 3)] != 0) emoji_probe_alpha_nz += 1;
                    }
                }
            }
            if_font_color_bitmap_free(&probe_bmp);
        }
    }
    var emoji_emj1_head: [256]u8 = @splat(0);
    var emoji_emj1_head_len: u32 = 0;
    var emoji_emj1_head_rc: c_int = -8;
    var emoji_emj1_offsets: [4]u32 = @splat(0);
    var emoji_emj1_magics: [4]u32 = @splat(0);
    var emoji_emj1_offsets_count: u32 = 0;
    var emoji_emj1_packed: [11]u32 = @splat(0);
    var emoji_emj1_packed_mask: u32 = 0;
    var emoji_emj1_magic: u32 = 0;
    var emoji_emj1_offset: u32 = 0;
    var emoji_emj1_blocks: u32 = 0;
    var emoji_emj1_scan_rc: c_int = -8;
    var emoji_emj1_blk: [8]u32 = @splat(0);
    var emoji_emj1_blk_rc: c_int = -8;
    var emoji_emj1_bvx2_probe: u32 = 0;
    var emoji_emj1_mid: [512]u8 = @splat(0);
    var emoji_emj1_mid_len: u32 = 0;
    var emoji_emj1_mid_total: u32 = 0;
    var emoji_emj1_tail: [128]u8 = @splat(0);
    var emoji_emj1_tail_len: u32 = 0;
    var emoji_emj1_small: [256]u8 = @splat(0);
    var emoji_emj1_small_len: u32 = 0;
    var emoji_emj1_small_total: u32 = 0;
    var emoji_emj1_small_packed: [11]u32 = @splat(0);
    var emoji_emj1_small_mask: u32 = 0;
    var emoji_emj1_other_gid: u32 = 0;
    var emoji_emj1_other: [256]u8 = @splat(0);
    var emoji_emj1_other_len: u32 = 0;
    var emoji_emj1_other_total: u32 = 0;
    var emoji_emj1_other_packed: [11]u32 = @splat(0);
    var emoji_emj1_other_mask: u32 = 0;
    var emoji_emj1_pay: [128]u8 = @splat(0);
    var emoji_emj1_pay_len: u32 = 0;
    var emoji_emj1_pay_off: u32 = 0;
    var emoji_emj1_hdr_size: u32 = 0;
    if (font_emoji) |f| {
        if (emoji_probe_gid != 0) {
            emoji_emj1_head_rc = if_font_sbix_glyph_head(f, emoji_probe_gid, 160, &emoji_emj1_head, emoji_emj1_head.len, &emoji_emj1_head_len);
            _ = if_font_sbix_glyph_slice(f, emoji_probe_gid, 160, 256, &emoji_emj1_mid, emoji_emj1_mid.len, &emoji_emj1_mid_len, &emoji_emj1_mid_total);
            if (emoji_emj1_mid_total > 128) _ = if_font_sbix_glyph_slice(f, emoji_probe_gid, 160, emoji_emj1_mid_total - 128, &emoji_emj1_tail, emoji_emj1_tail.len, &emoji_emj1_tail_len, null);
            _ = if_font_sbix_glyph_slice(f, emoji_probe_gid, 40, 0, &emoji_emj1_small, emoji_emj1_small.len, &emoji_emj1_small_len, &emoji_emj1_small_total);
            _ = if_font_sbix_emj1_bvx2_packed_probe(f, emoji_probe_gid, 40, &emoji_emj1_small_packed, emoji_emj1_small_packed.len, &emoji_emj1_small_mask);
            emoji_emj1_other_gid = if_font_glyph_id(f, 0x1F601);
            if (emoji_emj1_other_gid != 0) {
                _ = if_font_sbix_glyph_slice(f, emoji_emj1_other_gid, 160, 0, &emoji_emj1_other, emoji_emj1_other.len, &emoji_emj1_other_len, &emoji_emj1_other_total);
                _ = if_font_sbix_emj1_bvx2_packed_probe(f, emoji_emj1_other_gid, 160, &emoji_emj1_other_packed, emoji_emj1_other_packed.len, &emoji_emj1_other_mask);
            }
            _ = if_font_sbix_emj1_offsets(f, emoji_probe_gid, 160, &emoji_emj1_offsets, &emoji_emj1_magics, emoji_emj1_offsets.len, &emoji_emj1_offsets_count);
            _ = if_font_sbix_emj1_bvx2_packed_probe(f, emoji_probe_gid, 160, &emoji_emj1_packed, emoji_emj1_packed.len, &emoji_emj1_packed_mask);
            emoji_emj1_scan_rc = if_font_sbix_emj1_scan(f, emoji_probe_gid, 160, &emoji_emj1_magic, &emoji_emj1_offset, &emoji_emj1_blocks);
            emoji_emj1_blk_rc = if_font_sbix_emj1_block_fields(f, emoji_probe_gid, 160, &emoji_emj1_blk, emoji_emj1_blk.len);
            _ = if_font_sbix_emj1_bvx2_probe(f, emoji_probe_gid, 160, &emoji_emj1_bvx2_probe);
            if (emoji_emj1_head_len >= 44) {
                emoji_emj1_hdr_size = @as(u32, emoji_emj1_head[40]) | (@as(u32, emoji_emj1_head[41]) << 8) | (@as(u32, emoji_emj1_head[42]) << 16) | (@as(u32, emoji_emj1_head[43]) << 24);
                if (emoji_emj1_hdr_size >= 28 and emoji_emj1_hdr_size <= 4096) {
                    emoji_emj1_pay_off = 16 + 4 + emoji_emj1_hdr_size;
                    _ = if_font_sbix_glyph_slice(f, emoji_probe_gid, 160, emoji_emj1_pay_off, &emoji_emj1_pay, emoji_emj1_pay.len, &emoji_emj1_pay_len, null);
                }
            }
        }
    }
    var emoji_emj1_head_hex: [129]u8 = @splat(0);
    var emoji_emj1_chunk_hex: [16][33]u8 = @splat(@splat(0));
    var emoji_emj1_mid_hex: [32][33]u8 = @splat(@splat(0));
    var emoji_emj1_tail_hex: [8][33]u8 = @splat(@splat(0));
    var emoji_emj1_small_hex: [16][33]u8 = @splat(@splat(0));
    var emoji_emj1_other_hex: [16][33]u8 = @splat(@splat(0));
    var emoji_emj1_pay_hex: [8][33]u8 = @splat(@splat(0));
    {
        const hexdigits = "0123456789abcdef";
        const hn = @min(@as(usize, emoji_emj1_head_len), 64);
        for (0..hn) |hi| {
            emoji_emj1_head_hex[hi * 2] = hexdigits[emoji_emj1_head[hi] >> 4];
            emoji_emj1_head_hex[hi * 2 + 1] = hexdigits[emoji_emj1_head[hi] & 15];
        }
        emoji_emj1_head_hex[hn * 2] = 0;
        for (0..16) |chunk| {
            const start = chunk * 16;
            const cn = if (emoji_emj1_head_len > start) @min(@as(usize, emoji_emj1_head_len) - start, 16) else 0;
            for (0..cn) |hi| {
                emoji_emj1_chunk_hex[chunk][hi * 2] = hexdigits[emoji_emj1_head[start + hi] >> 4];
                emoji_emj1_chunk_hex[chunk][hi * 2 + 1] = hexdigits[emoji_emj1_head[start + hi] & 15];
            }
            emoji_emj1_chunk_hex[chunk][cn * 2] = 0;
        }
    }
    {
        const hexdigits = "0123456789abcdef";
        for (0..32) |chunk| {
            const start = chunk * 16;
            const cn = if (emoji_emj1_mid_len > start) @min(@as(usize, emoji_emj1_mid_len) - start, 16) else 0;
            for (0..cn) |hi| {
                emoji_emj1_mid_hex[chunk][hi * 2] = hexdigits[emoji_emj1_mid[start + hi] >> 4];
                emoji_emj1_mid_hex[chunk][hi * 2 + 1] = hexdigits[emoji_emj1_mid[start + hi] & 15];
            }
            emoji_emj1_mid_hex[chunk][cn * 2] = 0;
        }
        for (0..8) |chunk| {
            const start = chunk * 16;
            const cn = if (emoji_emj1_tail_len > start) @min(@as(usize, emoji_emj1_tail_len) - start, 16) else 0;
            for (0..cn) |hi| {
                emoji_emj1_tail_hex[chunk][hi * 2] = hexdigits[emoji_emj1_tail[start + hi] >> 4];
                emoji_emj1_tail_hex[chunk][hi * 2 + 1] = hexdigits[emoji_emj1_tail[start + hi] & 15];
            }
            emoji_emj1_tail_hex[chunk][cn * 2] = 0;
        }
        for (0..16) |chunk| {
            const start = chunk * 16;
            const cn = if (emoji_emj1_small_len > start) @min(@as(usize, emoji_emj1_small_len) - start, 16) else 0;
            for (0..cn) |hi| {
                emoji_emj1_small_hex[chunk][hi * 2] = hexdigits[emoji_emj1_small[start + hi] >> 4];
                emoji_emj1_small_hex[chunk][hi * 2 + 1] = hexdigits[emoji_emj1_small[start + hi] & 15];
            }
            emoji_emj1_small_hex[chunk][cn * 2] = 0;
        }
        for (0..8) |chunk| {
            const start = chunk * 16;
            const cn = if (emoji_emj1_pay_len > start) @min(@as(usize, emoji_emj1_pay_len) - start, 16) else 0;
            for (0..cn) |hi| {
                emoji_emj1_pay_hex[chunk][hi * 2] = hexdigits[emoji_emj1_pay[start + hi] >> 4];
                emoji_emj1_pay_hex[chunk][hi * 2 + 1] = hexdigits[emoji_emj1_pay[start + hi] & 15];
            }
            emoji_emj1_pay_hex[chunk][cn * 2] = 0;
        }
        for (0..16) |chunk| {
            const start = chunk * 16;
            const cn = if (emoji_emj1_other_len > start) @min(@as(usize, emoji_emj1_other_len) - start, 16) else 0;
            for (0..cn) |hi| {
                emoji_emj1_other_hex[chunk][hi * 2] = hexdigits[emoji_emj1_other[start + hi] >> 4];
                emoji_emj1_other_hex[chunk][hi * 2 + 1] = hexdigits[emoji_emj1_other[start + hi] & 15];
            }
            emoji_emj1_other_hex[chunk][cn * 2] = 0;
        }
    }
    var emoji_emj1_magic_buf: [5]u8 = undefined;
    const emoji_emj1_magic_text = diagTagText(emoji_emj1_magic, &emoji_emj1_magic_buf);
    var other_tag_buf: [5]u8 = undefined;
    var probe_tag_buf: [5]u8 = undefined;
    const other_tag_text = diagTagText(emoji_sbix_other_tag, &other_tag_buf);
    const probe_tag_text = diagTagText(emoji_probe_tag, &probe_tag_buf);
    const state_n = c.snprintf(&state, state.len, "font state scale=%.3f baseline_mode=%d linear_text=%d text_gamma=%.3f hinting=%d cache_bytes=%zu cache_entries=%zu cache_budget=%zu chain=%zu webfonts=%zu latin=%s latin_bold=%s cjk=%s cjk_bold=%s emoji=%s jp_probe=%d jp_kana=%d jp_kanji=%d cjk_bold_kana=%d latin_probe=%d latin_bold_probe=%d emoji_probe=%d attempts=%zu memory_profile=%d measure_limit=%zu shaped_limit=%zu emoji_format=%u emoji_sbix_strikes=%u emoji_sbix_ppem=%u-%u emoji_sbix_png=%u emoji_sbix_jpg=%u emoji_sbix_tiff=%u emoji_sbix_dupe=%u emoji_sbix_other=%u emoji_sbix_empty=%u emoji_sbix_counts_rc=%d emoji_sbix_other_tag=%s emoji_sbix_other_tag_hex=%08X emoji_sbix_other_tag_count=%u emoji_probe_gid=%u emoji_probe_info_rc=%d emoji_probe_tag=%s emoji_probe_tag_hex=%08X emoji_probe_len=%u emoji_probe_left=%d emoji_probe_top=%d emoji_probe_strike=%u emoji_probe_head=%08X emoji_probe_rc=%d emoji_probe_w=%d emoji_probe_h=%d emoji_probe_bleft=%d emoji_probe_btop=%d emoji_probe_alpha_nz=%zu emoji_emj1_scan_rc=%d emoji_emj1_magic=%s emoji_emj1_magic_hex=%08X emoji_emj1_offset=%u emoji_emj1_blocks=%u emoji_emj1_head64=%s emoji_emj1_blk_rc=%d emoji_emj1_blk0=%u emoji_emj1_blk1=%u emoji_emj1_blk2=%u emoji_emj1_blk3=%u emoji_emj1_blk4=%u emoji_emj1_blk5=%u emoji_emj1_blk6=%u emoji_emj1_blk7=%u emoji_emj1_bvx2_probe=%u emoji_emj1_head_rc=%d emoji_emj1_head_len=%u emoji_emj1_h00=%s emoji_emj1_h01=%s emoji_emj1_h02=%s emoji_emj1_h03=%s emoji_emj1_h04=%s emoji_emj1_h05=%s emoji_emj1_h06=%s emoji_emj1_h07=%s emoji_emj1_h08=%s emoji_emj1_h09=%s emoji_emj1_h10=%s emoji_emj1_h11=%s emoji_emj1_h12=%s emoji_emj1_h13=%s emoji_emj1_h14=%s emoji_emj1_h15=%s emoji_emj1_h16=%s emoji_emj1_h17=%s emoji_emj1_h18=%s emoji_emj1_h19=%s emoji_emj1_h20=%s emoji_emj1_h21=%s emoji_emj1_h22=%s emoji_emj1_h23=%s emoji_emj1_h24=%s emoji_emj1_h25=%s emoji_emj1_h26=%s emoji_emj1_h27=%s emoji_emj1_h28=%s emoji_emj1_h29=%s emoji_emj1_h30=%s emoji_emj1_h31=%s emoji_emj1_small_len=%u emoji_emj1_small_total=%u emoji_emj1_small_mask=%u emoji_emj1_sp0=%u emoji_emj1_sp1=%u emoji_emj1_sp2=%u emoji_emj1_sp3=%u emoji_emj1_sp4=%u emoji_emj1_sp5=%u emoji_emj1_sp6=%u emoji_emj1_sp7=%u emoji_emj1_sp8=%u emoji_emj1_sp9=%u emoji_emj1_sp10=%u emoji_emj1_s00=%s emoji_emj1_s01=%s emoji_emj1_s02=%s emoji_emj1_s03=%s emoji_emj1_s04=%s emoji_emj1_s05=%s emoji_emj1_s06=%s emoji_emj1_s07=%s emoji_emj1_s08=%s emoji_emj1_s09=%s emoji_emj1_s10=%s emoji_emj1_s11=%s emoji_emj1_s12=%s emoji_emj1_s13=%s emoji_emj1_s14=%s emoji_emj1_s15=%s emoji_emj1_other_gid=%u emoji_emj1_other_len=%u emoji_emj1_other_total=%u emoji_emj1_other_mask=%u emoji_emj1_op0=%u emoji_emj1_op1=%u emoji_emj1_op2=%u emoji_emj1_op3=%u emoji_emj1_op4=%u emoji_emj1_op5=%u emoji_emj1_op6=%u emoji_emj1_op7=%u emoji_emj1_op8=%u emoji_emj1_op9=%u emoji_emj1_op10=%u emoji_emj1_o00=%s emoji_emj1_o01=%s emoji_emj1_o02=%s emoji_emj1_o03=%s emoji_emj1_o04=%s emoji_emj1_o05=%s emoji_emj1_o06=%s emoji_emj1_o07=%s emoji_emj1_o08=%s emoji_emj1_o09=%s emoji_emj1_o10=%s emoji_emj1_o11=%s emoji_emj1_o12=%s emoji_emj1_o13=%s emoji_emj1_o14=%s emoji_emj1_o15=%s emoji_emj1_h32=%s emoji_emj1_h33=%s emoji_emj1_h34=%s emoji_emj1_h35=%s emoji_emj1_h36=%s emoji_emj1_h37=%s emoji_emj1_h38=%s emoji_emj1_h39=%s emoji_emj1_h40=%s emoji_emj1_h41=%s emoji_emj1_h42=%s emoji_emj1_h43=%s emoji_emj1_h44=%s emoji_emj1_h45=%s emoji_emj1_h46=%s emoji_emj1_h47=%s emoji_emj1_tail_len=%u emoji_emj1_t00=%s emoji_emj1_t01=%s emoji_emj1_t02=%s emoji_emj1_t03=%s emoji_emj1_t04=%s emoji_emj1_t05=%s emoji_emj1_t06=%s emoji_emj1_t07=%s emoji_emj1_off_count=%u emoji_emj1_off0=%u emoji_emj1_off1=%u emoji_emj1_off2=%u emoji_emj1_off3=%u emoji_emj1_mag0=%08X emoji_emj1_mag1=%08X emoji_emj1_mag2=%08X emoji_emj1_mag3=%08X emoji_emj1_packed_mask=%u emoji_emj1_p0=%u emoji_emj1_p1=%u emoji_emj1_p2=%u emoji_emj1_p3=%u emoji_emj1_p4=%u emoji_emj1_p5=%u emoji_emj1_p6=%u emoji_emj1_p7=%u emoji_emj1_p8=%u emoji_emj1_p9=%u emoji_emj1_p10=%u emoji_emj1_hdr_size=%u emoji_emj1_pay_off=%u emoji_emj1_pay_len=%u emoji_emj1_x00=%s emoji_emj1_x01=%s emoji_emj1_x02=%s emoji_emj1_x03=%s emoji_emj1_x04=%s emoji_emj1_x05=%s emoji_emj1_x06=%s emoji_emj1_x07=%s diag_len=%zu diag_truncated=%d\n", @as(f64, currentRenderScale()), if_render_baseline_mode(), @as(c_int, if (if_render_linear_text_blend()) 1 else 0), @as(f64, if_render_text_gamma()), @as(c_int, if (fontHintingEnabled()) 1 else 0), cache_bytes, cache_entries, cache_budget, if (font_chain != null) if_font_chain_count(font_chain) else 0, if_render_webfont_count(), if (font_regular) |f| if_font_family_name(f) orelse "" else "none", if (font_bold) |f| if_font_family_name(f) orelse "" else "none", if (font_cjk) |f| if_font_family_name(f) orelse "" else "none", if (font_cjk_bold) |f| if_font_family_name(f) orelse "" else "none", if (font_emoji) |f| if_font_family_name(f) orelse "" else "none", @as(c_int, if (font_cjk != null and if_font_has_glyph(font_cjk, 0x3042)) 1 else 0), @as(c_int, if (font_cjk != null and if_font_has_glyph(font_cjk, 0x306E) and if_font_has_glyph(font_cjk, 0x308B)) 1 else 0), @as(c_int, if (font_cjk != null and if_font_has_glyph(font_cjk, 0x7528) and if_font_has_glyph(font_cjk, 0x6F22)) 1 else 0), @as(c_int, if (font_cjk_bold != null and if_font_has_glyph(font_cjk_bold, 0x306E) and if_font_has_glyph(font_cjk_bold, 0x308B)) 1 else 0), @as(c_int, if (font_regular != null and if_font_has_glyph(font_regular, 'A')) 1 else 0), @as(c_int, if (font_bold != null and if_font_has_glyph(font_bold, 'A')) 1 else 0), @as(c_int, if (font_emoji != null and if_font_has_glyph(font_emoji, 0x1F600)) 1 else 0), font_load_attempts, memory_profile, measure_cache_limit, shaped_cache_limit, if (font_emoji) |f| if_font_color_format(f) else 0, emoji_sbix_strikes, emoji_sbix_min, emoji_sbix_max, emoji_sbix_png, emoji_sbix_jpg, emoji_sbix_tiff, emoji_sbix_dupe, emoji_sbix_other, emoji_sbix_empty, emoji_sbix_counts_rc, other_tag_text, emoji_sbix_other_tag, emoji_sbix_other_tag_count, emoji_probe_gid, emoji_probe_info_rc, probe_tag_text, emoji_probe_tag, emoji_probe_len, emoji_probe_left, emoji_probe_top, emoji_probe_strike, emoji_probe_head, emoji_probe_rc, emoji_probe_w, emoji_probe_h, emoji_probe_bleft, emoji_probe_btop, emoji_probe_alpha_nz, emoji_emj1_scan_rc, emoji_emj1_magic_text, emoji_emj1_magic, emoji_emj1_offset, emoji_emj1_blocks, @as([*:0]const u8, @ptrCast(&emoji_emj1_head_hex)), emoji_emj1_blk_rc, emoji_emj1_blk[0], emoji_emj1_blk[1], emoji_emj1_blk[2], emoji_emj1_blk[3], emoji_emj1_blk[4], emoji_emj1_blk[5], emoji_emj1_blk[6], emoji_emj1_blk[7], emoji_emj1_bvx2_probe, emoji_emj1_head_rc, emoji_emj1_head_len, @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[0])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[1])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[2])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[3])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[4])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[5])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[6])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[7])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[8])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[9])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[10])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[11])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[12])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[13])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[14])), @as([*:0]const u8, @ptrCast(&emoji_emj1_chunk_hex[15])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[0])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[1])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[2])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[3])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[4])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[5])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[6])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[7])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[8])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[9])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[10])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[11])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[12])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[13])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[14])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[15])), emoji_emj1_small_len, emoji_emj1_small_total, emoji_emj1_small_mask, emoji_emj1_small_packed[0], emoji_emj1_small_packed[1], emoji_emj1_small_packed[2], emoji_emj1_small_packed[3], emoji_emj1_small_packed[4], emoji_emj1_small_packed[5], emoji_emj1_small_packed[6], emoji_emj1_small_packed[7], emoji_emj1_small_packed[8], emoji_emj1_small_packed[9], emoji_emj1_small_packed[10], @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[0])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[1])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[2])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[3])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[4])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[5])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[6])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[7])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[8])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[9])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[10])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[11])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[12])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[13])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[14])), @as([*:0]const u8, @ptrCast(&emoji_emj1_small_hex[15])), emoji_emj1_other_gid, emoji_emj1_other_len, emoji_emj1_other_total, emoji_emj1_other_mask, emoji_emj1_other_packed[0], emoji_emj1_other_packed[1], emoji_emj1_other_packed[2], emoji_emj1_other_packed[3], emoji_emj1_other_packed[4], emoji_emj1_other_packed[5], emoji_emj1_other_packed[6], emoji_emj1_other_packed[7], emoji_emj1_other_packed[8], emoji_emj1_other_packed[9], emoji_emj1_other_packed[10], @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[0])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[1])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[2])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[3])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[4])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[5])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[6])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[7])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[8])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[9])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[10])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[11])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[12])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[13])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[14])), @as([*:0]const u8, @ptrCast(&emoji_emj1_other_hex[15])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[16])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[17])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[18])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[19])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[20])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[21])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[22])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[23])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[24])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[25])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[26])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[27])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[28])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[29])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[30])), @as([*:0]const u8, @ptrCast(&emoji_emj1_mid_hex[31])), emoji_emj1_tail_len, @as([*:0]const u8, @ptrCast(&emoji_emj1_tail_hex[0])), @as([*:0]const u8, @ptrCast(&emoji_emj1_tail_hex[1])), @as([*:0]const u8, @ptrCast(&emoji_emj1_tail_hex[2])), @as([*:0]const u8, @ptrCast(&emoji_emj1_tail_hex[3])), @as([*:0]const u8, @ptrCast(&emoji_emj1_tail_hex[4])), @as([*:0]const u8, @ptrCast(&emoji_emj1_tail_hex[5])), @as([*:0]const u8, @ptrCast(&emoji_emj1_tail_hex[6])), @as([*:0]const u8, @ptrCast(&emoji_emj1_tail_hex[7])), emoji_emj1_offsets_count, emoji_emj1_offsets[0], emoji_emj1_offsets[1], emoji_emj1_offsets[2], emoji_emj1_offsets[3], emoji_emj1_magics[0], emoji_emj1_magics[1], emoji_emj1_magics[2], emoji_emj1_magics[3], emoji_emj1_packed_mask, emoji_emj1_packed[0], emoji_emj1_packed[1], emoji_emj1_packed[2], emoji_emj1_packed[3], emoji_emj1_packed[4], emoji_emj1_packed[5], emoji_emj1_packed[6], emoji_emj1_packed[7], emoji_emj1_packed[8], emoji_emj1_packed[9], emoji_emj1_packed[10], emoji_emj1_hdr_size, emoji_emj1_pay_off, emoji_emj1_pay_len, @as([*:0]const u8, @ptrCast(&emoji_emj1_pay_hex[0])), @as([*:0]const u8, @ptrCast(&emoji_emj1_pay_hex[1])), @as([*:0]const u8, @ptrCast(&emoji_emj1_pay_hex[2])), @as([*:0]const u8, @ptrCast(&emoji_emj1_pay_hex[3])), @as([*:0]const u8, @ptrCast(&emoji_emj1_pay_hex[4])), @as([*:0]const u8, @ptrCast(&emoji_emj1_pay_hex[5])), @as([*:0]const u8, @ptrCast(&emoji_emj1_pay_hex[6])), @as([*:0]const u8, @ptrCast(&emoji_emj1_pay_hex[7])), font_diag_len, @as(c_int, if (font_diag_truncated) 1 else 0));
    const state_len: usize = if (state_n > 0) @min(@as(usize, @intCast(state_n)), state.len - 1) else 0;
    const total = font_diag_len + state_len;
    const out = buf orelse return total;
    if (cap == 0) return total;
    const n = @min(font_diag_len, cap - 1);
    _ = c.memcpy(out, &font_diag_buf, n);
    var written = n;
    if (written < cap - 1 and state_len > 0) {
        const m = @min(state_len, cap - 1 - written);
        _ = c.memcpy(out + written, &state, m);
        written += m;
    }
    out[written] = 0;
    return total;
}
export fn if_font_diag_clear() callconv(.c) void {
    font_diag_len = 0;
    font_diag_buf[0] = 0;
    font_diag_truncated = false;
}
const FontRole = enum { latin, latin_bold, cjk, cjk_bold, emoji, extra };
fn roleName(role: FontRole) [*:0]const u8 {
    return switch (role) {
        .latin => "latin",
        .latin_bold => "latin-bold",
        .cjk => "cjk",
        .cjk_bold => "cjk-bold",
        .emoji => "emoji",
        .extra => "extra",
    };
}
fn roleWeight(role: FontRole) c_int {
    return switch (role) {
        .latin_bold, .cjk_bold => 700,
        else => 400,
    };
}
fn roleProbe(role: FontRole) u32 {
    return switch (role) {
        .cjk, .cjk_bold => 0x3042,
        .emoji => 0x1F600,
        .extra => 0,
        else => 'A',
    };
}
fn roleProbeCount(role: FontRole, font: *FontHandle) i32 {
    const probes: []const u32 = switch (role) {
        .cjk, .cjk_bold => &.{ 0x3042, 0x306E, 0x308B, 0x30A2, 0x7528, 0x6F22, 0x65E5, 0x672C },
        .emoji => &.{ 0x1F600, 0x1F389, 0x2764, 0x2B50 },
        .extra => &.{},
        else => &.{ 'A', 'a', 'g', '0', 0x00E9 },
    };
    var count: i32 = 0;
    for (probes) |cp| {
        if (if_font_has_glyph(font, cp)) count += 1;
    }
    return count;
}
fn containsCiZ(hay: [*:0]const u8, needle: []const u8) bool {
    const hlen = c.strlen(hay);
    if (needle.len == 0 or needle.len > hlen) return false;
    for (0..hlen - needle.len + 1) |i| {
        var ok = true;
        for (needle, 0..) |nc, j| {
            var hc = hay[i + j];
            var lc = nc;
            if (hc >= 'A' and hc <= 'Z') hc += 32;
            if (lc >= 'A' and lc <= 'Z') lc += 32;
            if (hc != lc) {
                ok = false;
                break;
            }
        }
        if (ok) return true;
    }
    return false;
}
fn familyRoleScore(role: FontRole, family: [*:0]const u8) i32 {
    var score: i32 = 0;
    switch (role) {
        .latin, .latin_bold => {
            if (containsCiZ(family, "sf pro") or containsCiZ(family, "sf ui") or containsCiZ(family, ".sf")) score += 300;
            if (containsCiZ(family, "helvetica")) score += 200;
            if (containsCiZ(family, "arial")) score += 100;
            if (containsCiZ(family, "noto sans")) score += 50;
            if (containsCiZ(family, "narrow") or containsCiZ(family, "condensed")) score -= 500;
            if (containsCiZ(family, "rounded")) score -= 200;
            if (containsCiZ(family, "serif") or containsCiZ(family, "mono")) score -= 400;
        },
        .cjk, .cjk_bold => {
            if (containsCiZ(family, "hiragino")) score += 400;
            if (containsCiZ(family, " jp") or containsCiZ(family, "japanese")) score += 300;
            if (containsCiZ(family, "yu gothic")) score += 250;
            if (containsCiZ(family, "meiryo")) score += 200;
            if (containsCiZ(family, "noto sans cjk")) score += 150;
            if (containsCiZ(family, "pingfang")) score += 100;
            if (containsCiZ(family, " sc") or containsCiZ(family, " tc") or containsCiZ(family, " kr") or containsCiZ(family, " hk") or containsCiZ(family, " gb")) score -= 400;
            if (containsCiZ(family, "mincho") or containsCiZ(family, "serif")) score -= 300;
        },
        .emoji => {
            if (containsCiZ(family, "emoji")) score += 400;
        },
        .extra => {},
    }
    return score;
}
fn fileStageName(stage: c_int) [*:0]const u8 {
    return switch (stage) {
        1 => "open",
        2 => "seek",
        3 => "size",
        4 => "read",
        else => "open",
    };
}
fn faceScore(role: FontRole, font: *FontHandle, has_probe: bool) i32 {
    var info: FontInfo = undefined;
    _ = c.memset(&info, 0, @sizeOf(FontInfo));
    _ = if_font_info(font, &info);
    const desired = roleWeight(role);
    var weight_dist: i32 = @intCast(@abs(@min(@max(info.weight_class, -10000), 10000) - desired));
    if (if_font_set_variation(font, 0x77676874, @floatFromInt(desired)) == 0) weight_dist = 0;
    const family = if_font_family_name(font) orelse "";
    var score = familyRoleScore(role, family) - weight_dist * 2 + roleProbeCount(role, font) * 2000;
    if (info.is_italic) score -= 800;
    score -= @as(i32, @intCast(@abs(@min(@max(info.width_class, -1000), 1000) - 5))) * 100;
    if (!has_probe) score -= 10000;
    return score;
}
fn loadBestFaceMemory(role: FontRole, data: [*]const u8, len: usize, forced_face: ?c_int) ?*FontHandle {
    const face_count = if_font_collection_face_count(data, len);
    if (face_count == 0) return null;
    var blob: ?*anyopaque = null;
    if (if_font_data_create(data, len, &blob) != 0 or blob == null) return null;
    defer if_font_data_destroy(blob);
    const total_faces: c_int = if (forced_face) |_| 1 else @intCast(@min(face_count, 64));
    var best: ?*FontHandle = null;
    var best_score: i32 = -1000000;
    var idx: c_int = 0;
    while (idx < total_faces) : (idx += 1) {
        const face = if (forced_face) |ff| ff else idx;
        var f: ?*FontHandle = null;
        if (if_font_load_shared(blob, face, &f) != 0 or f == null) continue;
        const font = f.?;
        const probe = roleProbe(role);
        const has_probe = probe == 0 or if_font_has_glyph(font, probe);
        if (!has_probe and forced_face == null) {
            if_font_destroy(font);
            continue;
        }
        const score = faceScore(role, font, has_probe);
        if (best == null or score > best_score) {
            if (best) |old| if_font_destroy(old);
            best = font;
            best_score = score;
        } else {
            if_font_destroy(font);
        }
    }
    return best;
}
fn loadBestFace(role: FontRole, path: [*:0]const u8, forced_face: ?c_int, quiet_missing: bool) ?*FontHandle {
    var score: i32 = 0;
    return loadBestFaceScored(role, path, forced_face, quiet_missing, &score);
}
fn loadBestFaceScored(role: FontRole, path: [*:0]const u8, forced_face: ?c_int, quiet_missing: bool, out_score: *i32) ?*FontHandle {
    out_score.* = -1000000;
    const face_count = if_font_file_face_count(path);
    if (face_count < 0) {
        if (!quiet_missing) {
            const err_no = if_font_last_file_errno();
            diagLine("font role=%s path=%s result=fail rc=%d errno=%d stage=%s error=%s\n", .{ roleName(role), path, face_count, err_no, fileStageName(if_font_last_file_stage()), strerror(err_no) orelse "" });
        }
        return null;
    }
    const total_faces: c_int = if (forced_face) |_| 1 else @min(face_count, 64);
    var best: ?*FontHandle = null;
    var best_score: i32 = -1000000;
    var best_face: c_int = -1;
    var probe_ok: c_int = 0;
    var load_fail_rc: c_int = 0;
    var load_fail_errno: c_int = 0;
    var load_fail_stage: c_int = 0;
    var best_mmap_errno: c_int = 0;
    var idx: c_int = 0;
    while (idx < total_faces) : (idx += 1) {
        const face = if (forced_face) |ff| ff else idx;
        var f: ?*FontHandle = null;
        const rc = if_font_load_file(path, face, &f);
        if (rc != 0 or f == null) {
            load_fail_rc = rc;
            load_fail_errno = if_font_last_file_errno();
            load_fail_stage = if_font_last_file_stage();
            continue;
        }
        const font = f.?;
        const probe = roleProbe(role);
        const has_probe = probe == 0 or if_font_has_glyph(font, probe);
        if (has_probe) probe_ok += 1;
        if (!has_probe and forced_face == null) {
            if_font_destroy(font);
            continue;
        }
        const score = faceScore(role, font, has_probe);
        if (best == null or score > best_score) {
            if (best) |old| if_font_destroy(old);
            best = font;
            best_mmap_errno = if_font_last_mmap_errno();
            best_score = score;
            best_face = face;
        } else {
            if_font_destroy(font);
        }
    }
    if (best) |font| {
        var info: FontInfo = undefined;
        _ = c.memset(&info, 0, @sizeOf(FontInfo));
        _ = if_font_info(font, &info);
        const family = if_font_family_name(font) orelse "";
        diagLine("font role=%s path=%s result=ok faces=%d probe_ok=%d face=%d family=%s weight=%d italic=%d mapped=%d mmap_errno=%d bytes=%zu latin=%d jp=%d jp_kana=%d jp_kanji=%d emoji=%d probes=%d score=%d color_format=%u\n", .{
            roleName(role), path, face_count, probe_ok, best_face, family, info.weight_class,
            @as(c_int, if (info.is_italic) 1 else 0), @as(c_int, if (if_font_is_mapped(font)) 1 else 0), best_mmap_errno,
            if_font_data_bytes(font),
            @as(c_int, if (if_font_has_glyph(font, 'A')) 1 else 0),
            @as(c_int, if (if_font_has_glyph(font, 0x3042)) 1 else 0),
            @as(c_int, if (if_font_has_glyph(font, 0x306E) and if_font_has_glyph(font, 0x308B)) 1 else 0),
            @as(c_int, if (if_font_has_glyph(font, 0x7528) and if_font_has_glyph(font, 0x6F22)) 1 else 0),
            @as(c_int, if (if_font_has_glyph(font, 0x1F600)) 1 else 0),
            roleProbeCount(role, font),
            best_score,
            if_font_color_format(font),
        });
        out_score.* = best_score;
        return font;
    }
    if (!quiet_missing) diagLine("font role=%s path=%s result=fail faces=%d probe_ok=%d rc=%d errno=%d stage=face-select file_stage=%s error=%s\n", .{ roleName(role), path, face_count, probe_ok, load_fail_rc, load_fail_errno, fileStageName(load_fail_stage), strerror(load_fail_errno) orelse "" });
    return null;
}
fn loadCandidate(role: FontRole, path: [*:0]const u8, forced_face: ?c_int, quiet_missing: bool) ?*FontHandle {
    if (c.strncmp(path, "/System/", 8) == 0) {
        const root_names = [_][*:0]const u8{ "IF_FONT_ROOT", "SIMULATOR_ROOT", "IPHONE_SIMULATOR_ROOT", "DYLD_ROOT_PATH" };
        var seen: [4][*:0]const u8 = .{ "", "", "", "" };
        var seen_count: usize = 0;
        for (root_names) |name| {
            const root = c.getenv(name) orelse continue;
            if (root[0] == 0 or (root[0] == '/' and root[1] == 0)) continue;
            var duplicate = false;
            for (seen[0..seen_count]) |prev| {
                if (c.strcmp(prev, root) == 0) duplicate = true;
            }
            if (duplicate) continue;
            seen[seen_count] = root;
            seen_count += 1;
            var root_len = c.strlen(root);
            while (root_len > 1 and root[root_len - 1] == '/') root_len -= 1;
            const path_len = c.strlen(path);
            if (root_len + path_len >= 1024) continue;
            if (path_len > root_len and c.strncmp(path, root, root_len) == 0 and path[root_len] == '/') continue;
            var buf: [1024]u8 = undefined;
            _ = c.memcpy(&buf, root, root_len);
            _ = c.memcpy(buf[root_len..].ptr, path, path_len + 1);
            if (loadBestFace(role, @ptrCast(&buf), forced_face, quiet_missing)) |f| return f;
        }
    }
    return loadBestFace(role, path, forced_face, quiet_missing);
}

fn fontFileName(name: []const u8) bool {
    if (name.len < 5) return false;
    const ext = name[name.len - 4 ..];
    const exts = [_][]const u8{ ".ttf", ".ttc", ".otf", ".otc" };
    for (exts) |e| {
        var ok = true;
        for (ext, e) |a, b| {
            var ca = a;
            if (ca >= 'A' and ca <= 'Z') ca += 32;
            if (ca != b) ok = false;
        }
        if (ok) return true;
    }
    return false;
}
fn scanNameWanted(role: FontRole, name: []const u8) bool {
    var buf: [256]u8 = undefined;
    if (name.len >= buf.len) return false;
    _ = c.memcpy(&buf, name.ptr, name.len);
    buf[name.len] = 0;
    const z: [*:0]const u8 = @ptrCast(&buf);
    const words: []const []const u8 = switch (role) {
        .cjk, .cjk_bold => &.{ "hiragino", "pingfang", "noto", "yu", "meiryo", "heiti", "gothic", "mincho", "japan", "cjk", "jp" },
        .emoji => &.{"emoji"},
        .extra => &.{},
        else => &.{ "sf", "helvetica", "arial", "noto", "liberation", "dejavu" },
    };
    for (words) |w| {
        if (containsCiZ(z, w)) return true;
    }
    return false;
}
fn scanFontDir(role: FontRole, dir_path: [*:0]const u8, wanted_only: bool, best: *?*FontHandle, best_score: *i32, tried: *usize) void {
    if (comptime builtin.os.tag == .windows) return;
    const dir = opendir(dir_path) orelse {
        if (!wanted_only) diagLine("font scan role=%s dir=%s result=fail errno=%d error=%s\n", .{ roleName(role), dir_path, renderErrno(), strerror(renderErrno()) orelse "" });
        return;
    };
    defer _ = closedir(dir);
    const name_off: usize = switch (builtin.os.tag) {
        .macos, .ios, .tvos, .watchos, .visionos => 21,
        else => 19,
    };
    var entries: usize = 0;
    var font_files: usize = 0;
    var tried_dir: usize = 0;
    var capped: c_int = 0;
    while (readdir(dir)) |ent| {
        entries += 1;
        if (entries > 1024 or tried.* >= 256 or tried_dir >= 24) {
            capped = 1;
            break;
        }
        const base: [*]const u8 = @ptrCast(ent);
        const name_ptr: [*:0]const u8 = @ptrCast(base + name_off);
        const name_len = c.strlen(name_ptr);
        if (name_len == 0 or name_len > 255) continue;
        const name = name_ptr[0..name_len];
        if (!fontFileName(name)) continue;
        font_files += 1;
        if (wanted_only != scanNameWanted(role, name)) continue;
        tried.* += 1;
        tried_dir += 1;
        var path_buf: [1024]u8 = undefined;
        const dir_len = c.strlen(dir_path);
        if (dir_len + 1 + name_len >= path_buf.len) continue;
        _ = c.memcpy(&path_buf, dir_path, dir_len);
        path_buf[dir_len] = '/';
        _ = c.memcpy(path_buf[dir_len + 1 ..].ptr, name.ptr, name_len + 1);
        var score: i32 = 0;
        if (loadBestFaceScored(role, @ptrCast(&path_buf), null, true, &score)) |f| {
            if (best.* == null or score > best_score.*) {
                if (best.*) |old| if_font_destroy(old);
                best.* = f;
                best_score.* = score;
            } else {
                if_font_destroy(f);
            }
        }
    }
    diagLine("font scan role=%s dir=%s pass=%s entries=%zu font_files=%zu tried=%zu capped=%d best_score=%d\n", .{ roleName(role), dir_path, if (wanted_only) "name" else "rest", entries, font_files, tried.*, capped, best_score.* });
}
fn scanFontDirs(role: FontRole) ?*FontHandle {
    var best: ?*FontHandle = null;
    var best_score: i32 = -1000000;
    var tried: usize = 0;
    const dirs = [_][*:0]const u8{
        "/System/Library/Fonts/Core",
        "/System/Library/Fonts/CoreAddition",
        "/System/Library/Fonts/LanguageSupport",
        "/System/Library/Fonts/Supplemental",
        "/System/Library/Fonts",
        "/Library/Fonts",
        "/usr/share/fonts/truetype/noto",
        "/usr/share/fonts/opentype/noto",
        "/usr/share/fonts/truetype/dejavu",
        "/usr/share/fonts/truetype/liberation",
        "/system/fonts",
        "/product/fonts",
        "/vendor/fonts",
        "/odm/fonts",
        "/data/fonts",
    };
    const root_names = [_][*:0]const u8{ "IF_FONT_ROOT", "SIMULATOR_ROOT", "IPHONE_SIMULATOR_ROOT", "DYLD_ROOT_PATH" };
    for ([_]bool{ true, false }) |wanted_only| {
        for (dirs) |dir| {
            scanFontDir(role, dir, wanted_only, &best, &best_score, &tried);
            for (root_names) |root_name| {
                const root = c.getenv(root_name) orelse continue;
                if (root[0] == 0 or (root[0] == '/' and root[1] == 0)) continue;
                var root_len = c.strlen(root);
                while (root_len > 1 and root[root_len - 1] == '/') root_len -= 1;
                const dir_len = c.strlen(dir);
                if (root_len + dir_len >= 1024) continue;
                var buf: [1024]u8 = undefined;
                _ = c.memcpy(&buf, root, root_len);
                _ = c.memcpy(buf[root_len..].ptr, dir, dir_len + 1);
                scanFontDir(role, @ptrCast(&buf), wanted_only, &best, &best_score, &tried);
            }
            if (tried >= 256) break;
        }
        if (best != null and wanted_only) break;
    }
    if (best) |f| {
        diagLine("font scan role=%s result=ok family=%s score=%d jp_kana=%d jp_kanji=%d latin=%d emoji=%d\n", .{
            roleName(role), if_font_family_name(f) orelse "", best_score,
            @as(c_int, if (if_font_has_glyph(f, 0x306E) and if_font_has_glyph(f, 0x308B)) 1 else 0),
            @as(c_int, if (if_font_has_glyph(f, 0x7528) and if_font_has_glyph(f, 0x6F22)) 1 else 0),
            @as(c_int, if (if_font_has_glyph(f, 'A')) 1 else 0),
            @as(c_int, if (if_font_has_glyph(f, 0x1F600)) 1 else 0),
        });
    } else {
        diagLine("font scan role=%s result=none tried=%zu\n", .{ roleName(role), tried });
    }
    return best;
}
fn tryLoadRole(role: FontRole, paths: []const [*:0]const u8) ?*FontHandle {
    for (paths) |path| {
        if (loadCandidate(role, path, null, false)) |f| return f;
    }
    diagLine("font role=%s result=none stage=candidates\n", .{roleName(role)});
    return scanFontDirs(role);
}
fn loadEnvRole(role: FontRole, env_name: [*:0]const u8) ?*FontHandle {
    const value = c.getenv(env_name) orelse {
        diagLine("font role=%s env=%s result=unset\n", .{ roleName(role), env_name });
        return null;
    };
    if (value[0] == 0) {
        diagLine("font role=%s env=%s result=empty\n", .{ roleName(role), env_name });
        return null;
    }
    var buf: [1024]u8 = undefined;
    const vlen = c.strlen(value);
    if (vlen >= buf.len) {
        diagLine("font role=%s env=%s result=fail stage=path-too-long\n", .{ roleName(role), env_name });
        return null;
    }
    _ = c.memcpy(&buf, value, vlen + 1);
    var forced_face: ?c_int = null;
    var i = vlen;
    while (i > 0 and buf[i - 1] >= '0' and buf[i - 1] <= '9') i -= 1;
    if (i > 0 and i < vlen and buf[i - 1] == '#') {
        var face: c_int = 0;
        for (buf[i..vlen]) |ch| { if (face > 100000) break; face = face * 10 + (ch - '0'); }
        buf[i - 1] = 0;
        forced_face = face;
    }
    diagLine("font role=%s env=%s path=%s forced_face=%d\n", .{ roleName(role), env_name, @as([*:0]const u8, @ptrCast(&buf)), forced_face orelse -1 });
    const loaded = loadCandidate(role, @ptrCast(&buf), forced_face, false);
    if (loaded == null) diagLine("font role=%s env=%s result=fail fallback=candidates\n", .{ roleName(role), env_name });
    return loaded;
}
fn diagFontRoots() void {
    diagLine("font roots attempt=%zu IF_FONT_ROOT=%s SIMULATOR_ROOT=%s IPHONE_SIMULATOR_ROOT=%s DYLD_ROOT_PATH=%s\n", .{
        font_load_attempts,
        c.getenv("IF_FONT_ROOT") orelse "unset",
        c.getenv("SIMULATOR_ROOT") orelse "unset",
        c.getenv("IPHONE_SIMULATOR_ROOT") orelse "unset",
        c.getenv("DYLD_ROOT_PATH") orelse "unset",
    });
}
fn loadMissingRoles() void {
    variation_chain_gen += 1;
    font_load_attempts += 1;
    diagFontRoots();
    if (font_regular == null) font_regular = loadEnvRole(.latin, "IF_FONT") orelse tryLoadRole(.latin, &.{
        "/System/Library/Fonts/Core/SFUI.ttf",
        "/System/Library/Fonts/Core/SFNS.ttf",
        "/System/Library/Fonts/Core/SFUIText.ttf",
        "/System/Library/Fonts/Core/SFUIDisplay.ttf",
        "/System/Library/Fonts/Core/SFNSDisplay.ttf",
        "/System/Library/Fonts/Core/SFNSRounded.ttf",
        "/System/Library/Fonts/Core/SFCompact.ttf",
        "/System/Library/Fonts/Core/SFCompactRounded.ttf",
        "/System/Library/Fonts/LanguageSupport/SFNS.ttf",
        "/System/Library/Fonts/Core/SFPro.ttf",
        "/System/Library/Fonts/Core/NewYork.ttf",
        "/System/Library/Fonts/Core/SFNSMono.ttf",
        "/System/Library/Fonts/Core/Helvetica.ttc",
        "/System/Library/Fonts/Helvetica.ttc",
        "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
        "/usr/share/fonts/TTF/DejaVuSans.ttf",
        "/system/fonts/Roboto-Regular.ttf",
        "/system/fonts/RobotoFlex-Regular.ttf",
        "/product/fonts/Roboto-Regular.ttf",
        "/product/fonts/RobotoFlex-Regular.ttf",
        "C:\\Windows\\Fonts\\arial.ttf",
        "C:\\Windows\\Fonts\\segoeui.ttf",
    });
    if (font_bold == null) font_bold = tryLoadRole(.latin_bold, &.{
        "/System/Library/Fonts/Core/SFUI.ttf",
        "/System/Library/Fonts/Core/SFNS.ttf",
        "/System/Library/Fonts/Core/SFUIText.ttf",
        "/System/Library/Fonts/Core/SFUIDisplay.ttf",
        "/System/Library/Fonts/Core/SFNSDisplay.ttf",
        "/System/Library/Fonts/Core/SFNSRounded.ttf",
        "/System/Library/Fonts/Core/SFCompact.ttf",
        "/System/Library/Fonts/Core/SFCompactRounded.ttf",
        "/System/Library/Fonts/LanguageSupport/SFNS.ttf",
        "/System/Library/Fonts/Core/SFPro.ttf",
        "/System/Library/Fonts/Core/NewYork.ttf",
        "/System/Library/Fonts/Core/SFNSMono.ttf",
        "/System/Library/Fonts/Core/Helvetica.ttc",
        "/System/Library/Fonts/Helvetica.ttc",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
        "/system/fonts/Roboto-Bold.ttf",
        "/product/fonts/Roboto-Bold.ttf",
        "C:\\Windows\\Fonts\\arialbd.ttf",
        "C:\\Windows\\Fonts\\segoeuib.ttf",
    });
    if (font_cjk == null) font_cjk = loadEnvRole(.cjk, "IF_FONT_CJK") orelse tryLoadRole(.cjk, &.{
        "/System/Library/Fonts/Core/HiraginoKakuGothic.ttc",
        "/System/Library/Fonts/LanguageSupport/HiraginoKakuGothic.ttc",
        "/System/Library/Fonts/Core/HiraginoSans.ttc",
        "/System/Library/Fonts/LanguageSupport/HiraginoSans.ttc",
        "/System/Library/Fonts/Core/PingFang.ttc",
        "/System/Library/Fonts/LanguageSupport/PingFang.ttc",
        "/System/Library/Fonts/LanguageSupport/AppleSDGothicNeo.ttc",
        "/System/Library/Fonts/Core/AppleSDGothicNeo.ttc",
        "/System/Library/Fonts/LanguageSupport/STHeiti Medium.ttc",
        "/System/Library/Fonts/Core/HiraginoSansGB.ttc",
        "/System/Library/Fonts/LanguageSupport/HiraginoSansGB.ttc",
        "/System/Library/Fonts/Core/PingFangHK.ttc",
        "/System/Library/Fonts/LanguageSupport/PingFangHK.ttc",
        "/System/Library/Fonts/Core/HiraginoMinchoProN.ttc",
        "/System/Library/Fonts/LanguageSupport/HiraginoMinchoProN.ttc",
        "/System/Library/Fonts/Hiragino Sans GB.ttc",
        "/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc",
        "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
        "/usr/share/fonts/truetype/noto/NotoSansCJK-Regular.ttc",
        "/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc",
        "/system/fonts/NotoSansCJK-Regular.ttc",
        "/system/fonts/NotoSansJP-Regular.otf",
        "/product/fonts/NotoSansCJK-Regular.ttc",
        "/product/fonts/NotoSansJP-Regular.otf",
        "/system/fonts/DroidSansFallback.ttf",
        "C:\\Windows\\Fonts\\YuGothM.ttc",
        "C:\\Windows\\Fonts\\msgothic.ttc",
        "C:\\Windows\\Fonts\\meiryo.ttc",
    });
    if (font_cjk_bold == null) font_cjk_bold = tryLoadRole(.cjk_bold, &.{
        "/System/Library/Fonts/Core/HiraginoKakuGothic.ttc",
        "/System/Library/Fonts/LanguageSupport/HiraginoKakuGothic.ttc",
        "/System/Library/Fonts/Core/HiraginoSans.ttc",
        "/System/Library/Fonts/LanguageSupport/HiraginoSans.ttc",
        "/System/Library/Fonts/Core/PingFang.ttc",
        "/System/Library/Fonts/LanguageSupport/PingFang.ttc",
        "/System/Library/Fonts/LanguageSupport/AppleSDGothicNeo.ttc",
        "/System/Library/Fonts/Core/AppleSDGothicNeo.ttc",
        "/System/Library/Fonts/LanguageSupport/STHeiti Medium.ttc",
        "/System/Library/Fonts/Core/HiraginoSansGB.ttc",
        "/System/Library/Fonts/LanguageSupport/HiraginoSansGB.ttc",
        "/System/Library/Fonts/Core/PingFangHK.ttc",
        "/System/Library/Fonts/LanguageSupport/PingFangHK.ttc",
        "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc",
        "/usr/share/fonts/truetype/noto/NotoSansCJK-Bold.ttc",
        "/system/fonts/NotoSansCJK-Bold.ttc",
        "/system/fonts/NotoSansJP-Bold.otf",
        "/product/fonts/NotoSansCJK-Bold.ttc",
        "/product/fonts/NotoSansJP-Bold.otf",
        "C:\\Windows\\Fonts\\YuGothB.ttc",
        "C:\\Windows\\Fonts\\meiryob.ttc",
    });
    if (font_emoji == null) font_emoji = loadEnvRole(.emoji, "IF_FONT_EMOJI") orelse tryLoadRole(.emoji, &.{
        "/System/Library/Fonts/CoreAddition/AppleColorEmoji-160px.ttc",
        "/System/Library/Fonts/Core/AppleColorEmoji.ttc",
        "/System/Library/Fonts/LanguageSupport/AppleColorEmoji.ttc",
        "/System/Library/Fonts/Core/AppleColorEmoji-160px.ttc",
        "/System/Library/Fonts/LanguageSupport/AppleColorEmoji-160px.ttc",
        "/System/Library/Fonts/Apple Color Emoji.ttc",
        "/System/Library/Fonts/Supplemental/AppleColorEmoji.ttc",
        "/System/Library/Fonts/Core/AppleColorEmoji@2x.ttc",
        "/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf",
        "/system/fonts/NotoColorEmoji.ttf",
        "/product/fonts/NotoColorEmoji.ttf",
        "C:\\Windows\\Fonts\\seguiemj.ttf",
    });
    buildFontChain();
    if (font_diag_truncated) diagAppend("font diag truncated=1\n");
}
fn ensureFonts() void {
    if (fonts_tried) return;
    fonts_tried = true;
    loadMissingRoles();
}
export fn if_render_font_chain() callconv(.c) ?*FontChainHandle {
    ensureFonts();
    return font_chain;
}
fn fontRoleFromInt(role: c_int) ?FontRole {
    return switch (role) {
        0 => .latin,
        1 => .latin_bold,
        2 => .cjk,
        3 => .cjk_bold,
        4 => .emoji,
        else => null,
    };
}
fn fontRoleSlot(role: FontRole) *?*FontHandle {
    return switch (role) {
        .latin => &font_regular,
        .latin_bold => &font_bold,
        .cjk => &font_cjk,
        .cjk_bold => &font_cjk_bold,
        .emoji => &font_emoji,
        .extra => &font_regular,
    };
}
fn removeFontFromChain(font: *FontHandle) void {
    const chain = font_chain orelse return;
    var i: usize = 0;
    while (i < if_font_chain_count(chain)) {
        if (if_font_chain_font(chain, i) == font) {
            const before = if_font_chain_count(chain);
            _ = if_font_chain_remove(chain, i);
            if (if_font_chain_count(chain) >= before) break;
        } else {
            i += 1;
        }
    }
}
fn chainIndexOf(font: *FontHandle) ?usize {
    const chain = font_chain orelse return null;
    for (0..if_font_chain_count(chain)) |i| {
        if (if_font_chain_font(chain, i) == font) return i;
    }
    return null;
}
fn restoreChainPosition(font: *FontHandle, index: ?usize) void {
    const chain = font_chain orelse return;
    const to = index orelse return;
    const from = chainIndexOf(font) orelse return;
    const count = if_font_chain_count(chain);
    if (count == 0) return;
    _ = if_font_chain_move(chain, from, @min(to, count - 1));
}
export fn if_render_set_font_file(role: c_int, path: ?[*:0]const u8) callconv(.c) c_int {
    if (render_rasterizing) return -1;
    const r = fontRoleFromInt(role) orelse return -1;
    ensureFonts();
    const slot = fontRoleSlot(r);
    if (path == null or path.?[0] == 0) {
        var old_index: ?usize = null;
        if (slot.*) |old| {
            old_index = chainIndexOf(old);
            removeFontFromChain(old);
            if_font_destroy(old);
            slot.* = null;
        }
        diagLine("font setting role=%s result=clear\n", .{roleName(r)});
        loadMissingRoles();
        if (slot.*) |loaded| restoreChainPosition(loaded, old_index);
        if_render_font_cache_clear();
        return if (slot.* != null) 0 else -1;
    }
    var buf: [1024]u8 = undefined;
    var plen: usize = 0;
    while (plen < buf.len and path.?[plen] != 0) plen += 1;
    if (plen >= buf.len) return -1;
    _ = c.memcpy(&buf, path.?, plen + 1);
    var forced_face: ?c_int = null;
    var i = plen;
    while (i > 0 and buf[i - 1] >= '0' and buf[i - 1] <= '9') i -= 1;
    if (i > 0 and i < plen and buf[i - 1] == '#') {
        var face: c_int = 0;
        for (buf[i..plen]) |ch| { if (face > 100000) break; face = face * 10 + (ch - '0'); }
        buf[i - 1] = 0;
        forced_face = face;
    }
    const loaded = loadCandidate(r, @ptrCast(&buf), forced_face, false) orelse {
        diagLine("font setting role=%s path=%s result=fail keep=old\n", .{ roleName(r), path.? });
        return -1;
    };
    var old_index: ?usize = null;
    if (slot.*) |old| {
        old_index = chainIndexOf(old);
        removeFontFromChain(old);
        if_font_destroy(old);
    }
    slot.* = loaded;
    buildFontChain();
    restoreChainPosition(loaded, old_index);
    if_render_font_cache_clear();
    diagLine("font setting role=%s path=%s result=ok family=%s jp_kana=%d jp_kanji=%d latin=%d emoji=%d\n", .{
        roleName(r), path.?, if_font_family_name(loaded) orelse "",
        @as(c_int, if (if_font_has_glyph(loaded, 0x306E) and if_font_has_glyph(loaded, 0x308B)) 1 else 0),
        @as(c_int, if (if_font_has_glyph(loaded, 0x7528) and if_font_has_glyph(loaded, 0x6F22)) 1 else 0),
        @as(c_int, if (if_font_has_glyph(loaded, 'A')) 1 else 0),
        @as(c_int, if (if_font_has_glyph(loaded, 0x1F600)) 1 else 0),
    });
    return 0;
}
export fn if_render_set_font_data(role: c_int, data: ?[*]const u8, len: usize, face_index: c_int) callconv(.c) c_int {
    if (render_rasterizing) return -1;
    const r = fontRoleFromInt(role) orelse return -1;
    ensureFonts();
    const slot = fontRoleSlot(r);
    if (data == null or len == 0) {
        var old_index: ?usize = null;
        if (slot.*) |old| {
            old_index = chainIndexOf(old);
            removeFontFromChain(old);
            if_font_destroy(old);
            slot.* = null;
        }
        diagLine("font setting role=%s source=data result=clear\n", .{roleName(r)});
        loadMissingRoles();
        if (slot.*) |loaded| restoreChainPosition(loaded, old_index);
        if_render_font_cache_clear();
        return if (slot.* != null) 0 else -1;
    }
    if (len > 64 * 1024 * 1024 or face_index > 100000) return -1;
    const loaded = loadBestFaceMemory(r, data.?, len, if (face_index >= 0) face_index else null) orelse {
        diagLine("font setting role=%s source=data bytes=%zu result=fail keep=old\n", .{ roleName(r), len });
        return -1;
    };
    var old_index: ?usize = null;
    if (slot.*) |old| {
        old_index = chainIndexOf(old);
        removeFontFromChain(old);
        if_font_destroy(old);
    }
    slot.* = loaded;
    buildFontChain();
    restoreChainPosition(loaded, old_index);
    if_render_font_cache_clear();
    diagLine("font setting role=%s source=data bytes=%zu result=ok family=%s jp_kana=%d jp_kanji=%d latin=%d emoji=%d\n", .{
        roleName(r), len, if_font_family_name(loaded) orelse "",
        @as(c_int, if (if_font_has_glyph(loaded, 0x306E) and if_font_has_glyph(loaded, 0x308B)) 1 else 0),
        @as(c_int, if (if_font_has_glyph(loaded, 0x7528) and if_font_has_glyph(loaded, 0x6F22)) 1 else 0),
        @as(c_int, if (if_font_has_glyph(loaded, 'A')) 1 else 0),
        @as(c_int, if (if_font_has_glyph(loaded, 0x1F600)) 1 else 0),
    });
    return 0;
}
export fn if_render_font_role_family(role: c_int, buf: ?[*]u8, cap: usize) callconv(.c) c_int {
    const r = fontRoleFromInt(role) orelse return -1;
    ensureFonts();
    const out = buf orelse return -1;
    if (cap == 0) return -1;
    const family = if (fontRoleSlot(r).*) |f| if_font_family_name(f) orelse "" else "";
    const len = @min(c.strlen(family), cap - 1);
    _ = c.memcpy(out, family, len);
    out[len] = 0;
    return if (fontRoleSlot(r).* != null) 0 else -1;
}
export fn if_render_font_role_has_glyph(role: c_int, codepoint: u32) callconv(.c) c_int {
    const r = fontRoleFromInt(role) orelse return -1;
    ensureFonts();
    const f = fontRoleSlot(r).* orelse return -1;
    return if (if_font_has_glyph(f, codepoint)) 1 else 0;
}
fn isFormatCpR(cp: u32) bool {
    return cp == 0x00AD or cp == 0x034F or cp == 0x061C or cp == 0x180E or (cp >= 0x200B and cp <= 0x200F) or (cp >= 0x202A and cp <= 0x202E) or (cp >= 0x2060 and cp <= 0x2064) or (cp >= 0x2066 and cp <= 0x206F) or cp == 0xFEFF or (cp >= 0xFFF9 and cp <= 0xFFFB) or cp == 0xE0001 or (cp >= 0xE0020 and cp <= 0xE007F);
}
fn isWideCpR(cp: u32) bool {
    return (cp >= 0x1100 and cp <= 0x11FF) or (cp >= 0x2E80 and cp <= 0xA4CF) or (cp >= 0xAC00 and cp <= 0xD7A3) or (cp >= 0xF900 and cp <= 0xFAFF) or (cp >= 0xFE30 and cp <= 0xFE6F) or (cp >= 0xFF00 and cp <= 0xFF60) or (cp >= 0xFFE0 and cp <= 0xFFE6) or (cp >= 0x20000 and cp <= 0x3FFFD);
}
fn pickFont(cp: u32, weight: c_int) ?*FontHandle {
    ensureFonts();
    const bold = weight >= 600;
    const latin = if (bold and font_bold != null) font_bold else font_regular;
    const cjk = if (bold and font_cjk_bold != null) font_cjk_bold else font_cjk;
    if (font_emoji != null and cp >= 0x1F000 and if_font_has_glyph(font_emoji, cp)) return font_emoji;
    if (isWideCpR(cp)) {
        if (cjk != null and if_font_has_glyph(cjk, cp)) return cjk;
        if (latin != null and if_font_has_glyph(latin, cp)) return latin;
        if (font_emoji != null and if_font_has_glyph(font_emoji, cp)) return font_emoji;
        return cjk;
    }
    if (latin != null and if_font_has_glyph(latin, cp)) return latin;
    if (cjk != null and if_font_has_glyph(cjk, cp)) return cjk;
    if (font_emoji != null and if_font_has_glyph(font_emoji, cp)) return font_emoji;
    return latin;
}
const AdvEntry = struct { cp: u32 = 0, adv: f32 = 0, size_q: i16 = 0, weight: i16 = 0 };
var adv_cache: [4096]AdvEntry = @splat(.{});
fn glyphAdvance(cp: u32, font_size_in: f32, weight: c_int) f32 {
    if (cp == 0) return 0;
    const font_size: f32 = if (font_size_in > 0 and font_size_in <= 4096) font_size_in else if (font_size_in > 4096) 4096.0 else 16.0;
    const size_q: i32 = @intFromFloat(font_size * 4.0 + 0.5);
    const cacheable = size_q >= -32768 and size_q <= 32767 and weight >= -32768 and weight <= 32767;
    var slot: u32 = 0;
    if (cacheable) {
        const base_slot = (cp *% 2654435761 +% @as(u32, @bitCast(size_q)) *% 40503 +% @as(u32, if (weight > 0) @intCast(weight) else 0) *% 97) & 4095;
        slot = base_slot;
        for (0..4) |k| {
            const cand = &adv_cache[(base_slot + k) & 4095];
            if (cand.cp == cp and cand.size_q == size_q and cand.weight == weight) return cand.adv;
            if (cand.cp == 0) {
                slot = @intCast((base_slot + k) & 4095);
                break;
            }
        }
    }
    var adv: f32 = 0;
    if (pickFont(cp, weight)) |f| {
        adv = if_font_codepoint_advance(f, cp, font_size);
    }
    if (!(adv > 0) or adv > font_size * 16) {
        adv = if (isWideCpR(cp)) font_size else font_size * 0.55;
        if (cp == 32) adv = font_size * 0.28;
    }
    if (cacheable) adv_cache[slot] = .{ .cp = cp, .size_q = @intCast(size_q), .weight = @intCast(weight), .adv = adv };
    return adv;
}
var font_cache_budget: usize = 8 * 1024 * 1024;
var glyph_cache_bytes: usize = 0;
var shaped_cache_bytes: usize = 0;
var cache_generation: u64 = 0;
fn cacheBytesTotal() usize {
    return glyph_cache_bytes + shaped_cache_bytes;
}
fn phaseOf(v: f32, out_floor: *i32) c_int {
    const vc = if (v == v) @min(@max(v, -1.0e7), 1.0e7) else 0;
    const fl = @floor(vc);
    var q: i32 = @intFromFloat(@round((vc - fl) * 4.0));
    var origin: i32 = @intFromFloat(fl);
    if (q >= 4) {
        q = 0;
        origin += 1;
    }
    if (q < 0) q = 0;
    out_floor.* = origin;
    return q;
}
const GlyphEntry = struct { cp: u32 = 0, size_q: i16 = 0, weight: i16 = 0, gen: u64 = 0, state: u8 = 0, width: i16 = 0, height: i16 = 0, left: i16 = 0, top: i16 = 0, pixels: ?[*]u8 = null };
fn glyphEntryBytes(entry: *const GlyphEntry) usize {
    if (entry.pixels == null or entry.width <= 0 or entry.height <= 0) return 0;
    return @as(usize, @intCast(entry.width)) * @as(usize, @intCast(entry.height));
}
var glyph_cache: [4096]GlyphEntry = @splat(.{});
fn cachedGlyph(cp: u32, font_size_in: f32, weight: c_int, phase_x: c_int, phase_y: c_int) *GlyphEntry {
    const font_size: f32 = if (font_size_in > 0 and font_size_in <= 4096) font_size_in else if (font_size_in > 4096) 4096.0 else 16.0;
    const size_q: i32 = @intFromFloat(font_size * 2.0 + 0.5);
    const phase = phase_x + phase_y * 4;
    const cacheable = size_q >= -32768 and size_q <= 32767 and weight >= -32768 and weight <= 32767;
    const base_slot = (cp *% 2654435761 +% @as(u32, @intCast(size_q)) *% 40503 +% @as(u32, @intCast(@max(weight, 0))) *% 97 +% @as(u32, @intCast(phase)) *% 13) & 4095;
    var slot: usize = base_slot;
    for (0..4) |k| {
        const cand = &glyph_cache[(base_slot + k) & 4095];
        if (cacheable and (cand.state & 16) != 0 and cand.cp == cp and cand.size_q == size_q and cand.weight == weight and (cand.state & 15) == phase) {
            cache_generation += 1;
            cand.gen = cache_generation;
            return cand;
        }
        if ((cand.state & 16) == 0) {
            slot = (base_slot + k) & 4095;
            break;
        }
    }
    const entry = &glyph_cache[slot];
    glyph_cache_bytes -= @min(glyph_cache_bytes, glyphEntryBytes(entry));
    c.free(@ptrCast(entry.pixels));
    cache_generation += 1;
    entry.* = .{ .cp = cp, .size_q = if (cacheable) @intCast(size_q) else 0, .weight = if (cacheable) @intCast(weight) else 0, .state = @as(u8, @intCast(phase)) | (if (cacheable) @as(u8, 16) else 0), .gen = cache_generation };
    const f = pickFont(cp, weight) orelse return entry;
    if (!if_font_has_glyph(f, cp)) return entry;
    var bmp = GlyphBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
    const render_size = @as(f32, @floatFromInt(size_q)) / 2.0;
    const flags: c_int = (phase_x << 8) | (phase_y << 10);
    if (if_font_rasterize_codepoint(f, cp, render_size, flags, &bmp) != 0) return entry;
    entry.state |= 32;
    if (bmp.width >= -32768 and bmp.width <= 32767 and bmp.height >= -32768 and bmp.height <= 32767 and bmp.left >= -32768 and bmp.left <= 32767 and bmp.top >= -32768 and bmp.top <= 32767 and (bmp.width <= 0 or bmp.height <= 0 or bmp.stride == bmp.width)) {
        entry.width = @intCast(bmp.width);
        entry.height = @intCast(bmp.height);
        entry.left = @intCast(bmp.left);
        entry.top = @intCast(bmp.top);
        entry.pixels = bmp.pixels;
    } else {
        c.free(@ptrCast(bmp.pixels));
        entry.state &= ~@as(u8, 32);
    }
    if (glyphEntryBytes(entry) > font_cache_budget) {
        c.free(@ptrCast(entry.pixels));
        entry.pixels = null;
        entry.state &= ~@as(u8, 32);
    } else if (glyphEntryBytes(entry) > 0) {
        glyph_cache_bytes += glyphEntryBytes(entry);
        enforceFontCacheBudget();
    }
    return entry;
}
const FontChainHandle = opaque {};
const ShapedGlyph = extern struct { glyph_id: u32, cluster: u32, font_index: c_int, codepoint: u32, x_advance: f32, x_offset: f32, y_offset: f32 };
const ColorBitmap = extern struct { width: c_int, height: c_int, left: c_int, top: c_int, stride: c_int, advance_x: f32, advance_y: f32, pixels: ?[*]u8 };
const FontInfo = extern struct { units_per_em: c_int, num_glyphs: c_int, ascender: c_int, descender: c_int, line_gap: c_int, weight_class: c_int, width_class: c_int, cap_height: c_int, x_height: c_int, x_min: c_int, y_min: c_int, x_max: c_int, y_max: c_int, cff_charstrings: c_int, is_cff: bool, is_bold: bool, is_italic: bool };
extern fn if_font_chain_new() ?*FontChainHandle;
extern fn if_font_chain_add(chain: ?*FontChainHandle, font: ?*FontHandle, take_ownership: bool) c_int;
extern fn if_font_chain_remove(chain: ?*FontChainHandle, index: usize) c_int;
extern fn if_font_chain_move(chain: ?*FontChainHandle, from: usize, to: usize) c_int;
extern fn if_font_chain_count(chain: ?*const FontChainHandle) usize;
extern fn if_font_chain_font(chain: ?*const FontChainHandle, index: usize) ?*const FontHandle;
extern fn if_font_rasterize_glyph(font: ?*const FontHandle, glyph_id: u32, size: f32, flags: c_int, out: *GlyphBitmap) c_int;
extern fn if_font_has_color(font: ?*const FontHandle) bool;
extern fn if_font_apply_variation_settings(font: ?*FontHandle, css: ?[*:0]const u8) c_int;
extern fn if_font_reset_variations(font: ?*FontHandle) void;
extern fn if_font_synthesis_plan(font: ?*const FontHandle, desired_weight: c_int, desired_style: c_int, desired_oblique_deg: f32, want_small_caps: bool, allow_weight: bool, allow_style: bool, allow_small_caps: bool, out: ?*SynthesisPlan) c_int;
const GlyphMetrics = extern struct { advance_x: f32, advance_y: f32, left_bearing: f32, x_min: f32, y_min: f32, x_max: f32, y_max: f32, point_count: c_int, contour_count: c_int };
extern fn if_font_glyph_metrics(font: ?*const FontHandle, glyph_id: u32, size: f32, out: *GlyphMetrics) c_int;
extern fn if_font_info(font: ?*const FontHandle, out: *FontInfo) c_int;
const FaceDescriptor = extern struct { family: [128]u8, weight_min: c_int, weight_max: c_int, style: c_int, stretch_min: f32, stretch_max: f32, unicode_ranges: [8][2]u32, unicode_count: c_int, font_display: c_int, size_adjust: f32, ascent_override: f32, descent_override: f32, line_gap_override: f32 };
extern fn if_font_set_face_descriptor(font: ?*FontHandle, desc: ?*const FaceDescriptor) c_int;
extern fn if_font_get_face_descriptor(font: ?*const FontHandle, out: ?*FaceDescriptor) c_int;
extern fn if_font_clone(font: ?*const FontHandle, out: *?*FontHandle) c_int;
extern fn if_font_full_name(font: ?*const FontHandle) ?[*:0]const u8;
extern fn if_font_postscript_name(font: ?*const FontHandle) ?[*:0]const u8;
extern fn if_font_resolve(chain: ?*const FontChainHandle, families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, codepoint: u32, out_index: ?*usize) c_int;
extern fn if_font_rasterize_glyph_ex(font: ?*const FontHandle, glyph_id: u32, size: f32, flags: c_int, bold_strength: f32, oblique_deg: f32, out: *GlyphBitmap) c_int;
extern fn if_font_color_bitmap_scaled_phase(font: ?*const FontHandle, glyph_id: u32, size: f32, phase_x_q: c_int, phase_y_q: c_int, out: *ColorBitmap) c_int;
extern fn if_text_shape_css(chain: ?*const FontChainHandle, families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, text: [*]const u8, len: usize, size: f32, flags: c_int, out: ?[*]ShapedGlyph, cap: usize, out_count: ?*usize, out_width: ?*f32) c_int;
extern fn if_text_measure_css(chain: ?*const FontChainHandle, families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, text: [*]const u8, len: usize, size: f32, letter_spacing: f32, word_spacing: f32, out_width: ?*f32) c_int;
var font_chain: ?*FontChainHandle = null;
const SynthesisPlan = extern struct { bold_strength: f32, oblique_deg: f32, small_caps_scale: f32, needs_bold: bool, needs_oblique: bool, needs_small_caps: bool };
const FontSpec = struct { families: ?[*:0]const u8 = null, style: c_int = 0, stretch: f32 = 100, letter: f32 = 0, word: f32 = 0, flags: c_int = 0, variation: ?[*:0]const u8 = null };
fn chainAddFont(font: ?*FontHandle, take_ownership: bool) void {
    const chain = font_chain orelse return;
    const f = font orelse return;
    for (0..if_font_chain_count(chain)) |i| {
        if (if_font_chain_font(chain, i) == f) return;
    }
    _ = if_font_chain_add(chain, f, take_ownership);
}
var extra_fonts_loaded: usize = 0;
var extra_fonts_tried: bool = false;
var extra_fonts_missing: usize = 0;
fn chainAddPath(path: [*:0]const u8) void {
    if (loadCandidate(.extra, path, null, true)) |f| {
        chainAddFont(f, true);
        extra_fonts_loaded += 1;
    } else {
        extra_fonts_missing += 1;
    }
}
fn buildFontChain() void {
    if (font_chain == null) font_chain = if_font_chain_new();
    if (font_chain == null) return;
    chainAddFont(font_regular, false);
    chainAddFont(font_bold, false);
    chainAddFont(font_cjk, false);
    chainAddFont(font_cjk_bold, false);
    chainAddFont(font_emoji, false);
    if (!extra_fonts_tried or extra_fonts_loaded == 0) {
        extra_fonts_tried = true;
        extra_fonts_missing = 0;
        const extra_paths = [_][*:0]const u8{
        "/usr/share/fonts/truetype/liberation/LiberationSans-Italic.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-BoldItalic.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Oblique.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-BoldOblique.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSerif-Regular.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSerif-Italic.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSerif-BoldItalic.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationMono-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationMono-Italic.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationMono-BoldItalic.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf",
        "/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansSymbols2-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoNaskhArabic-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansHebrew-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansThai-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansKhmer-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansLao-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansMyanmar-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansBengali-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansTamil-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansTelugu-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansKannada-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansMalayalam-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansGujarati-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansGurmukhi-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansOriya-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansSinhala-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansArmenian-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansGeorgian-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansEthiopic-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansMongolian-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansCherokee-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansCanadianAboriginal-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSerifTibetan-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansDevanagari-Regular.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansSymbols-Regular.ttf",
        "/System/Library/Fonts/Supplemental/Arial Italic.ttf",
        "/System/Library/Fonts/Supplemental/Arial Bold Italic.ttf",
        "/System/Library/Fonts/Supplemental/Times New Roman.ttf",
        "/System/Library/Fonts/Supplemental/Times New Roman Bold.ttf",
        "/System/Library/Fonts/Supplemental/Times New Roman Italic.ttf",
        "/System/Library/Fonts/Supplemental/Courier New.ttf",
        "/System/Library/Fonts/CoreAddition/AppleColorEmoji-160px.ttc",
        "/System/Library/Fonts/Apple Color Emoji.ttc",
        "/System/Library/Fonts/LanguageSupport/AppleColorEmoji.ttc",
        "/System/Library/Fonts/LanguageSupport/PingFang.ttc",
        "/System/Library/Fonts/LanguageSupport/HiraginoKakuGothic.ttc",
        "/System/Library/Fonts/Core/AppleColorEmoji.ttc",
        "/System/Library/Fonts/LanguageSupport/HiraginoSans.ttc",
        "/System/Library/Fonts/Core/HiraginoSans.ttc",
        "/System/Library/Fonts/Core/SFUIText.ttf",
        "/System/Library/Fonts/Core/SFUIDisplay.ttf",
        "/System/Library/Fonts/Core/SFNS.ttf",
        "/System/Library/Fonts/Core/SFNSDisplay.ttf",
        "/System/Library/Fonts/LanguageSupport/AppleSDGothicNeo.ttc",
        "/System/Library/Fonts/Core/SFCompact.ttf",
        "/System/Library/Fonts/Core/HiraginoSansGB.ttc",
        "/System/Library/Fonts/LanguageSupport/PingFangHK.ttc",
        "/System/Library/Fonts/Supplemental/AppleColorEmoji.ttc",
        "/System/Library/Fonts/Core/SFPro.ttf",
        "/System/Library/Fonts/Core/HiraginoMinchoProN.ttc",
        "/System/Library/Fonts/Core/AppleColorEmoji@2x.ttc",
        "C:\\Windows\\Fonts\\ariali.ttf",
        "C:\\Windows\\Fonts\\arialbi.ttf",
        "C:\\Windows\\Fonts\\times.ttf",
        "C:\\Windows\\Fonts\\timesbd.ttf",
        "C:\\Windows\\Fonts\\timesi.ttf",
        "C:\\Windows\\Fonts\\cour.ttf",
        "C:\\Windows\\Fonts\\seguiemj.ttf",
        "C:\\Windows\\Fonts\\seguisym.ttf",
    };
        for (extra_paths) |path| chainAddPath(path);
    }
    diagLine("font chain count=%zu extra_loaded=%zu extra_missing=%zu\n", .{ if_font_chain_count(font_chain), extra_fonts_loaded, extra_fonts_missing });
}
var render_scale: f32 = 1;
var render_scale_checked: bool = false;
fn clampRenderScale(v: f32) f32 {
    if (!(v > 0) or v != v) return 1;
    if (v < 0.5) return 0.5;
    if (v > 4) return 4;
    return v;
}
fn currentRenderScale() f32 {
    if (!render_scale_checked) {
        render_scale_checked = true;
        if (c.getenv("IF_RENDER_SCALE")) |v| {
            var end: [*]u8 = @constCast(v);
            const parsed = c.strtod(v, &end);
            if (@intFromPtr(end) != @intFromPtr(v)) render_scale = clampRenderScale(@floatCast(parsed));
        }
    }
    return render_scale;
}
export fn if_render_set_scale(scale: f32) callconv(.c) f32 {
    if (render_rasterizing) return render_scale;
    render_scale_checked = true;
    render_scale = clampRenderScale(scale);
    return render_scale;
}
export fn if_render_scale() callconv(.c) f32 {
    return currentRenderScale();
}
fn scaledDrawItem(it: *const abi.DrawItem) abi.DrawItem {
    var out = it.*;
    const scale = currentRenderScale();
    if (scale != 1) {
        out.x *= scale;
        out.y *= scale;
        out.w *= scale;
        out.h *= scale;
        out.radius *= scale;
        if (out.kind != 7) out.font_size *= scale;
    }
    return out;
}
fn scaleFilterAmounts(filters: [*]CssFilter, n: usize) void {
    const scale = currentRenderScale();
    if (scale == 1) return;
    for (0..n) |i| {
        if (filters[i].kind == 0) filters[i].amount *= scale;
        filters[i].dx *= scale;
        filters[i].dy *= scale;
        filters[i].blur *= scale;
    }
}
var webfont_fonts: [64]?*FontHandle = @splat(null);
var webfont_count: usize = 0;
export fn if_render_register_webfont(data: ?[*]const u8, len: usize, face_index: c_int) callconv(.c) c_int {
    if (render_rasterizing) return abi.ERR_INVALID;
    if (data == null or len == 0 or len > 64 * 1024 * 1024 or face_index < -1 or face_index > 100000) return abi.ERR_INVALID;
    ensureFonts();
    if (webfont_count >= webfont_fonts.len) return abi.ERR_OOM;
    if (font_chain == null) return abi.ERR_OOM;
    var f: ?*FontHandle = null;
    const rc = if_font_load_memory(data, len, face_index, &f);
    if (rc != 0 or f == null) {
        diagLine("font role=webfont result=fail rc=%d bytes=%zu face=%d\n", .{ rc, len, face_index });
        return rc;
    }
    const family = if_font_family_name(f) orelse "";
    diagLine("font role=webfont result=ok family=%s bytes=%zu face=%d jp=%d latin=%d\n", .{
        family, len, face_index,
        @as(c_int, if (if_font_has_glyph(f, 0x3042)) 1 else 0),
        @as(c_int, if (if_font_has_glyph(f, 'A')) 1 else 0),
    });
    if (if_font_chain_add(font_chain, f, true) != 0) {
        if_font_destroy(f);
        return abi.ERR_OOM;
    }
    webfont_fonts[webfont_count] = f;
    webfont_count += 1;
    if_render_font_cache_clear();
    return abi.OK;
}
export fn if_render_webfont_count() callconv(.c) usize {
    return webfont_count;
}
export fn if_render_clear_webfonts() callconv(.c) void {
    if (render_rasterizing) {
        webfont_clear_pending = true;
        return;
    }
    if (font_chain) |chain| {
        for (0..webfont_count) |wi| {
            const target = webfont_fonts[wi] orelse continue;
            var i: usize = 0;
            while (i < if_font_chain_count(chain)) : (i += 1) {
                if (if_font_chain_font(chain, i) == target) {
                    _ = if_font_chain_remove(chain, i);
                    break;
                }
            }
        }
    }
    webfont_fonts = @splat(null);
    webfont_count = 0;
    if_render_font_cache_clear();
}

export fn if_render_register_webfont_ex(data: ?[*]const u8, len: usize, face_index: c_int, desc: ?*const FaceDescriptor) callconv(.c) c_int {
    if (render_rasterizing) return abi.ERR_INVALID;
    if (data == null or len == 0 or len > 64 * 1024 * 1024 or face_index < -1 or face_index > 100000) return abi.ERR_INVALID;
    ensureFonts();
    if (webfont_count >= webfont_fonts.len) return abi.ERR_OOM;
    if (font_chain == null) return abi.ERR_OOM;
    var f: ?*FontHandle = null;
    const rc = if_font_load_memory(data, len, face_index, &f);
    if (rc != 0 or f == null) {
        diagLine("font role=webfont result=fail rc=%d bytes=%zu face=%d\n", .{ rc, len, face_index });
        return rc;
    }
    if (desc) |d| {
        const drc = if_font_set_face_descriptor(f, d);
        if (drc != 0) {
            if_font_destroy(f);
            return drc;
        }
    }
    const family = if (desc != null and desc.?.family[0] != 0) @as([*:0]const u8, @ptrCast(&desc.?.family)) else (if_font_family_name(f) orelse "");
    diagLine("font role=webfont result=ok family=%s bytes=%zu face=%d display=%d unicode_count=%d weight=%d-%d style=%d\n", .{
        family, len, face_index,
        if (desc) |d| d.font_display else 0,
        if (desc) |d| d.unicode_count else 0,
        if (desc) |d| d.weight_min else 0,
        if (desc) |d| d.weight_max else 0,
        if (desc) |d| d.style else -1,
    });
    if (if_font_chain_add(font_chain, f, true) != 0) {
        if_font_destroy(f);
        return abi.ERR_OOM;
    }
    webfont_fonts[webfont_count] = f;
    webfont_count += 1;
    if_render_font_cache_clear();
    return abi.OK;
}
fn nameEqCi(a: [*:0]const u8, b: [*:0]const u8) bool {
    var i: usize = 0;
    while (a[i] != 0 and b[i] != 0) : (i += 1) {
        var x = a[i];
        var y = b[i];
        if (x >= 'A' and x <= 'Z') x += 32;
        if (y >= 'A' and y <= 'Z') y += 32;
        if (x != y) return false;
    }
    return a[i] == b[i];
}
export fn if_render_register_webfont_local(local_name: ?[*:0]const u8, desc: ?*const FaceDescriptor) callconv(.c) c_int {
    if (render_rasterizing) return abi.ERR_INVALID;
    const name = local_name orelse return abi.ERR_INVALID;
    if (name[0] == 0) return abi.ERR_INVALID;
    ensureFonts();
    if (webfont_count >= webfont_fonts.len) return abi.ERR_OOM;
    const chain = font_chain orelse return abi.ERR_OOM;
    var found: ?*const FontHandle = null;
    for (0..if_font_chain_count(chain)) |i| {
        const f = if_font_chain_font(chain, i) orelse continue;
        const names = [_]?[*:0]const u8{ if_font_family_name(f), if_font_full_name(f), if_font_postscript_name(f) };
        for (names) |candidate| {
            if (candidate) |cand| {
                if (nameEqCi(name, cand)) found = f;
            }
        }
        if (found != null) break;
    }
    const src = found orelse {
        diagLine("font role=webfont-local result=not-found name=%s\n", .{name});
        return abi.ERR_NOT_FOUND;
    };
    var f: ?*FontHandle = null;
    const rc = if_font_clone(src, &f);
    if (rc != 0 or f == null) return rc;
    if (desc) |d| {
        const drc = if_font_set_face_descriptor(f, d);
        if (drc != 0) {
            if_font_destroy(f);
            return drc;
        }
    }
    diagLine("font role=webfont-local result=ok name=%s family=%s\n", .{ name, if_font_family_name(f) orelse "" });
    if (if_font_chain_add(font_chain, f, true) != 0) {
        if_font_destroy(f);
        return abi.ERR_OOM;
    }
    webfont_fonts[webfont_count] = f;
    webfont_count += 1;
    if_render_font_cache_clear();
    return abi.OK;
}
export fn if_render_webfont_display_state(font_display: c_int, elapsed_ms: c_int, loaded: bool) callconv(.c) c_int {
    if (loaded) return 2;
    const elapsed = @max(elapsed_ms, 0);
    const block_ms: c_int = switch (font_display) {
        2 => 0,
        3, 4 => 100,
        else => 3000,
    };
    if (elapsed < block_ms) return 0;
    if (font_display == 4) return 3;
    if (font_display == 3 and elapsed >= 3100) return 3;
    return 1;
}
var memory_warning_pending: bool = false;
fn freeClipOverflowSaved() void {
    if (clip_overflow_saved) |saved| {
        c.free(@ptrCast(saved));
        clip_overflow_saved = null;
        clip_overflow_saved_cap = 0;
        renderBudgetRelease(clip_overflow_budget_bytes);
        clip_overflow_budget_bytes = 0;
    }
}
export fn if_render_memory_warning() callconv(.c) void {
    if (render_rasterizing) {
        font_cache_clear_pending = true;
        memory_warning_pending = true;
        return;
    }
    if_render_font_cache_clear();
    baseline_cache = @splat(.{});
    freeClipOverflowSaved();
    freeMatchCache();
    freeSparseCache();
}
const RenderFontMetrics = extern struct { ascent: f32, descent: f32, line_gap: f32, baseline_offset: f32, x_height: f32, cap_height: f32 };
export fn if_render_font_metrics(families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, font_size: f32, out: ?*RenderFontMetrics) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (!(font_size > 0) or font_size > 4096) return abi.ERR_INVALID;
    ensureFonts();
    const chain = font_chain orelse return abi.ERR_NOT_FOUND;
    var index: usize = 0;
    const families = families_css orelse "sans-serif, emoji";
    if (if_font_resolve(chain, families, weight, style, stretch_percent, 'A', &index) != 0) return abi.ERR_NOT_FOUND;
    const f = if_font_chain_font(chain, index) orelse return abi.ERR_NOT_FOUND;
    var info: FontInfo = undefined;
    _ = c.memset(&info, 0, @sizeOf(FontInfo));
    if (if_font_info(f, &info) != 0 or info.units_per_em <= 0) return abi.ERR_PARSE;
    const scale = font_size / @as(f32, @floatFromInt(info.units_per_em));
    o.ascent = @as(f32, @floatFromInt(info.ascender)) * scale;
    o.descent = -@as(f32, @floatFromInt(info.descender)) * scale;
    o.line_gap = @as(f32, @floatFromInt(info.line_gap)) * scale;
    o.x_height = @as(f32, @floatFromInt(info.x_height)) * scale;
    o.cap_height = @as(f32, @floatFromInt(info.cap_height)) * scale;
    var desc: FaceDescriptor = undefined;
    if (if_font_get_face_descriptor(f, &desc) == 0) {
        if (desc.ascent_override >= 0 and desc.ascent_override <= 10000) o.ascent = desc.ascent_override * font_size / 100.0;
        if (desc.descent_override >= 0 and desc.descent_override <= 10000) o.descent = desc.descent_override * font_size / 100.0;
        if (desc.line_gap_override >= 0 and desc.line_gap_override <= 10000) o.line_gap = desc.line_gap_override * font_size / 100.0;
    }
    o.baseline_offset = o.ascent;
    diagLine("font metrics family=%s index=%zu upem=%d asc=%d desc=%d gap=%d\n", .{ if_font_family_name(f) orelse "", index, info.units_per_em, info.ascender, info.descender, info.line_gap });
    return abi.OK;
}
fn parseFontSpec(it: *const abi.DrawItem, buf: []u8) FontSpec {
    var spec = FontSpec{};
    const raw = it.image_url orelse return spec;
    if (!startsWith2(raw, 'F', ' ')) return spec;
    var len: usize = 0;
    while (len < buf.len and raw[len] != 0) len += 1;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        if (raw[i] == 2) {
            len = i;
            break;
        }
        if (i + 2 < len and raw[i] == ';' and raw[i + 1] == 'A' and raw[i + 2] == ' ') {
            len = i;
            break;
        }
    }
    if (len >= buf.len) len = buf.len - 1;
    _ = c.memcpy(buf.ptr, raw, len);
    buf[len] = 0;
    var p: [*]u8 = buf.ptr + 2;
    var vals: [5]f64 = .{ 0, 100, 0, 0, 0 };
    for (0..5) |vi| {
        var end: [*]u8 = p;
        vals[vi] = c.strtod(@ptrCast(p), &end);
        if (@intFromPtr(end) == @intFromPtr(p)) return FontSpec{};
        p = end;
        while (p[0] == ' ') p += 1;
    }
    spec.style = @intFromFloat(if (vals[0] == vals[0]) @min(@max(vals[0], -128), 127) else 0);
    spec.stretch = @floatCast(if (vals[1] == vals[1]) @min(@max(vals[1], 1), 1000) else 100);
    spec.letter = @as(f32, @floatCast(if (vals[2] == vals[2]) @min(@max(vals[2], -4096), 4096) else 0)) * currentRenderScale();
    spec.word = @as(f32, @floatCast(if (vals[3] == vals[3]) @min(@max(vals[3], -4096), 4096) else 0)) * currentRenderScale();
    spec.flags = @intFromFloat(if (vals[4] == vals[4]) @min(@max(vals[4], -2147483647), 2147483647) else 0);
    if (p[0] != 0) spec.families = @ptrCast(p);
    {
        var q: [*]u8 = p;
        while (q[0] != 0) : (q += 1) {
            if (q[0] == 3) {
                q[0] = 0;
                if (q[1] != 0) spec.variation = @ptrCast(q + 1);
                break;
            }
        }
    }
    return spec;
}
const MeasureEntry = struct { text: ?[*:0]u8 = null, flags: c_int = 0, var_hash: u32 = 0, hash: u32 = 0, width: f32 = 0, letter_q: i16 = 0, word_q: i16 = 0, size_q: i16 = 0, weight: i16 = 0, stretch_q: i16 = 0, gen: u64 = 0, style: i8 = 0, fam_idx: i8 = -1 };
var measure_cache_gen: u64 = 0;
var measure_cache: ?[*]MeasureEntry = null;
var empty_measure_cache: [0]MeasureEntry = .{};
var empty_shaped_cache: [0]ShapedCacheEntry = .{};
fn measureCacheSlice() []MeasureEntry {
    if (measure_cache == null) {
        const raw = c.calloc(measure_cache_limit, @sizeOf(MeasureEntry)) orelse return &empty_measure_cache;
        measure_cache = @ptrCast(@alignCast(raw));
    }
    return measure_cache.?[0..measure_cache_limit];
}
fn shapedCacheSlice() []ShapedCacheEntry {
    if (shaped_cache == null) {
        const raw = c.calloc(shaped_cache_limit, @sizeOf(ShapedCacheEntry)) orelse return &empty_shaped_cache;
        shaped_cache = @ptrCast(@alignCast(raw));
    }
    return shaped_cache.?[0..shaped_cache_limit];
}
var measure_cache_hits: u64 = 0;
var measure_cache_misses: u64 = 0;
var shaped_cache_hits: u64 = 0;
var shaped_cache_misses: u64 = 0;
export fn if_render_text_cache_stats(out_measure_hits: ?*u64, out_measure_misses: ?*u64, out_shaped_hits: ?*u64, out_shaped_misses: ?*u64) callconv(.c) void {
    if (out_measure_hits) |o| o.* = measure_cache_hits;
    if (out_measure_misses) |o| o.* = measure_cache_misses;
    if (out_shaped_hits) |o| o.* = shaped_cache_hits;
    if (out_shaped_misses) |o| o.* = shaped_cache_misses;
}
var measure_cache_limit: usize = 8192;
var shaped_cache_limit: usize = 2048;
var memory_profile: c_int = 1;
fn pow2Clamp(value: usize, min_value: usize, max_value: usize) usize {
    var v = min_value;
    while (v * 2 <= @min(@max(value, min_value), max_value)) v *= 2;
    return v;
}
fn clearMeasureShapedCaches() void {
    if (measure_cache) |cache| {
        for (cache[0..measure_cache_limit]) |*entry| {
            c.free(@ptrCast(entry.text));
            entry.* = .{};
        }
        c.free(@ptrCast(cache));
        measure_cache = null;
    }
    if (shaped_cache) |cache| {
        for (cache[0..shaped_cache_limit]) |*entry| {
            c.free(@ptrCast(entry.text));
            c.free(@ptrCast(entry.glyphs));
            entry.* = .{};
        }
        c.free(@ptrCast(cache));
        shaped_cache = null;
    }
}
export fn if_render_set_text_cache_limits(measure_entries: usize, shaped_entries: usize, out_measure_entries: ?*usize, out_shaped_entries: ?*usize) callconv(.c) void {
    if (render_rasterizing) {
        if (out_measure_entries) |o| o.* = measure_cache_limit;
        if (out_shaped_entries) |o| o.* = shaped_cache_limit;
        return;
    }
    const next_measure = pow2Clamp(measure_entries, 256, 8192);
    const next_shaped = pow2Clamp(shaped_entries, 128, 2048);
    if (next_measure != measure_cache_limit or next_shaped != shaped_cache_limit) {
        clearMeasureShapedCaches();
        measure_cache_limit = next_measure;
        shaped_cache_limit = next_shaped;
        memory_profile = -1;
    }
    if (out_measure_entries) |o| o.* = measure_cache_limit;
    if (out_shaped_entries) |o| o.* = shaped_cache_limit;
}
export fn if_render_set_memory_profile(profile: c_int) callconv(.c) c_int {
    if (render_rasterizing) {
        pending_memory_profile = if (profile == 0) 0 else if (profile == 2) 2 else 1;
        return pending_memory_profile;
    }
    switch (profile) {
        0 => {
            if_render_set_text_cache_limits(1024, 512, null, null);
            _ = if_render_set_font_cache_budget(4 * 1024 * 1024);
            render_profile_budget = 64 * 1024 * 1024;
            _ = applyRenderBudget();
            _ = if_image_registry_set_budget(16 * 1024 * 1024);
            memory_profile = 0;
            return 0;
        },
        2 => {
            if_render_set_text_cache_limits(8192, 2048, null, null);
            _ = if_render_set_font_cache_budget(32 * 1024 * 1024);
            render_profile_budget = 128 * 1024 * 1024;
            _ = applyRenderBudget();
            _ = if_image_registry_set_budget(128 * 1024 * 1024);
            memory_profile = 2;
            return 2;
        },
        else => {
            if_render_set_text_cache_limits(8192, 2048, null, null);
            _ = if_render_set_font_cache_budget(16 * 1024 * 1024);
            render_profile_budget = 128 * 1024 * 1024;
            _ = applyRenderBudget();
            _ = if_image_registry_set_budget(24 * 1024 * 1024);
            memory_profile = 1;
            return 1;
        },
    }
}
fn variationHash(spec: FontSpec) u32 {
    var h: u32 = 2166136261;
    if (spec.variation) |vv| {
        var p: [*]const u8 = vv;
        var scanned: usize = 0;
        while (p[0] != 0 and scanned < 8192) : ({
            p += 1;
            scanned += 1;
        }) h = (h ^ p[0]) *% 16777619;
        h = (h ^ @as(u32, @truncate(scanned))) *% 16777619;
    }
    const stretch_c = if (spec.stretch == spec.stretch) @min(@max(spec.stretch, -1000), 1000) else 100;
    const stretch_q: u32 = @bitCast(@as(i32, @intFromFloat(stretch_c * 4.0 + 0.5)));
    h = (h ^ stretch_q) *% 16777619;
    h = (h ^ @as(u32, @bitCast(spec.style))) *% 16777619;
    return h;
}
fn measureHash(text: [*:0]const u8, text_len: usize, families: ?[*:0]const u8, size_q: i32, weight: c_int, spec: FontSpec) u64 {
    var h: u64 = 1469598103934665603;
    h ^= @as(u64, @intCast(text_len)) *% 1099511628211;
    if (text_len <= 16384) {
        var p: [*]const u8 = text;
        while (p[0] != 0) : (p += 1) h = (h ^ p[0]) *% 1099511628211;
    } else {
        for (0..4096) |i| h = (h ^ text[i]) *% 1099511628211;
        const mid = text_len / 2 - 2048;
        for (0..4096) |i| h = (h ^ text[mid + i]) *% 1099511628211;
        for (0..4096) |i| h = (h ^ text[text_len - 4096 + i]) *% 1099511628211;
    }
    if (families) |fam| {
        var p: [*]const u8 = fam;
        var scanned: usize = 0;
        while (p[0] != 0 and scanned < 8192) : ({
            p += 1;
            scanned += 1;
        }) h = (h ^ p[0]) *% 1099511628211;
        h ^= @as(u64, @intCast(scanned)) *% 1099511628211;
    }
    h ^= @as(u64, @intCast(@as(u32, @bitCast(size_q)))) *% 1099511628211;
    h ^= @as(u64, @intCast(@as(u32, @bitCast(weight)))) *% 1099511628211;
    h ^= @as(u64, @intCast(@as(u32, @bitCast(spec.flags)))) *% 1099511628211;
    h ^= @as(u64, variationHash(spec)) *% 1099511628211;
    const letter_c = if (spec.letter == spec.letter) @min(@max(spec.letter, -10000), 10000) else 0;
    const word_c = if (spec.word == spec.word) @min(@max(spec.word, -10000), 10000) else 0;
    const letter_q: i32 = @intFromFloat(letter_c * 64.0 + if (letter_c >= 0) @as(f32, 0.5) else @as(f32, -0.5));
    const word_q: i32 = @intFromFloat(word_c * 64.0 + if (word_c >= 0) @as(f32, 0.5) else @as(f32, -0.5));
    h ^= @as(u64, @intCast(@as(u32, @bitCast(letter_q)))) *% 1099511628211;
    h ^= @as(u64, @intCast(@as(u32, @bitCast(word_q)))) *% 1099511628211;
    h ^= @as(u64, @intCast(@as(u32, @bitCast(spec.style)))) *% 1099511628211;
    return h;
}
fn dupZ(text: [*:0]const u8) ?[*:0]u8 {
    const n = c.strlen(text);
    const raw = c.malloc(n + 1) orelse return null;
    _ = c.memcpy(raw, text, n + 1);
    return @ptrCast(raw);
}
var families_intern: [64]?[*:0]u8 = @splat(null);
fn internFamiliesIndex(text: [*:0]const u8) i8 {
    var text_len: usize = 0;
    while (text_len <= 4096 and text[text_len] != 0) : (text_len += 1) {}
    if (text_len > 4096) return -1;
    for (&families_intern, 0..) |*slot, idx| {
        if (slot.*) |existing| {
            if (c.strcmp(existing, text) == 0) return @intCast(idx);
        } else {
            const copy = dupZ(text) orelse return -1;
            slot.* = copy;
            return @intCast(idx);
        }
    }
    return -1;
}
fn familiesByIndex(idx: i8) ?[*:0]u8 {
    if (idx < 0) return null;
    return families_intern[@intCast(idx)];
}
fn effectiveFamilies(spec: FontSpec) [*:0]const u8 {
    if (spec.families) |fam| {
        if (fam[0] != 0) return fam;
    }
    return "sans-serif, emoji";
}
fn saneTextF(v: f32, lo: f32, hi: f32, fallback: f32) f32 {
    if (v != v) return fallback;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}
fn saneWidth(v: f32) f32 {
    if (v != v) return 0;
    if (v < -1.0e7) return -1.0e7;
    if (v > 1.0e7) return 1.0e7;
    return v;
}
fn measureShaped(text: [*:0]const u8, font_size_in: f32, weight: c_int, spec_in: FontSpec) f32 {
    const text_len = c.strlen(text);
    if (text_len > 16384) {
        var total: f32 = 0;
        var start: usize = 0;
        while (start < text_len) {
            var end = @min(start + 4096, text_len);
            if (end < text_len) {
                var cut = end;
                while (cut > start + 1024 and text[cut - 1] != ' ' and text[cut - 1] != '\n') cut -= 1;
                if (cut > start + 1024) {
                    end = cut;
                } else {
                    while (end > start and (text[end] & 0xC0) == 0x80) end -= 1;
                    if (end == start) end = @min(start + 4096, text_len);
                }
            }
            var buf: [4097]u8 = undefined;
            const n = end - start;
            _ = c.memcpy(&buf, text + start, n);
            buf[n] = 0;
            total += measureShaped(@ptrCast(&buf), font_size_in, weight, spec_in);
            start = end;
        }
        return saneWidth(total);
    }
    ensureFonts();
    const font_size = saneTextF(font_size_in, 0, 4096, 16);
    var spec = spec_in;
    spec.stretch = saneTextF(spec.stretch, 0, 1000, 100);
    spec.letter = saneTextF(spec.letter, -4096, 4096, 0);
    spec.word = saneTextF(spec.word, -4096, 4096, 0);
    const size_q: i32 = @intFromFloat(font_size * 4.0 + 0.5);
    const stretch_q: i32 = @intFromFloat(saneTextF(spec.stretch, 0, 1000, 100) * 4.0 + 0.5);
    const letter_c = if (spec.letter == spec.letter) @min(@max(spec.letter, -10000), 10000) else 0;
    const word_c = if (spec.word == spec.word) @min(@max(spec.word, -10000), 10000) else 0;
    const letter_q: i32 = @intFromFloat(letter_c * 64.0 + if (letter_c >= 0) @as(f32, 0.5) else @as(f32, -0.5));
    const word_q: i32 = @intFromFloat(word_c * 64.0 + if (word_c >= 0) @as(f32, 0.5) else @as(f32, -0.5));
    const full_hash = measureHash(text, text_len, spec.families, size_q, weight, spec);
    const base_slot: usize = @intCast(full_hash & @as(u64, @intCast(measure_cache_limit - 1)));
    var slot = base_slot;
    const var_hash = variationHash(spec);
    const mcache = measureCacheSlice();
    var probe_gens: [16]u64 = @splat(0);
    var probe_slots: [16]usize = @splat(0);
    var probe_count: usize = 0;
    for (0..16) |k| {
        if (mcache.len == 0) break;
        const cand = &mcache[(base_slot + k) & (measure_cache_limit - 1)];
        if (cand.text == null) {
            slot = (base_slot + k) & (measure_cache_limit - 1);
            break;
        }
        probe_gens[probe_count] = cand.gen;
        probe_slots[probe_count] = (base_slot + k) & (measure_cache_limit - 1);
        probe_count += 1;
        if (cand.hash == @as(u32, @truncate(full_hash ^ (full_hash >> 32))) and cand.var_hash == var_hash and cand.size_q == size_q and cand.weight == weight and cand.style == spec.style and cand.stretch_q == stretch_q and cand.letter_q == letter_q and cand.word_q == word_q and cand.flags == spec.flags and cand.text != null and c.strcmp(cand.text.?, text) == 0) {
            const cand_fam = familiesByIndex(cand.fam_idx);
            var fam_len: usize = 0;
            if (spec.families) |fam| {
                while (fam_len <= 4096 and fam[fam_len] != 0) fam_len += 1;
            }
            const fam_match = (cand_fam == null and spec.families == null) or (cand_fam != null and spec.families != null and fam_len <= 4096 and c.strcmp(cand_fam.?, spec.families.?) == 0);
            if (fam_match) {
                measure_cache_hits += 1;
                measure_cache_gen +%= 1;
                cand.gen = measure_cache_gen;
                return saneWidth(cand.width);
            }
        }
    }
    if (probe_count == 16) {
        var order: [16]usize = .{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 };
        for (0..16) |a| {
            for (a + 1..16) |b| {
                if ((measure_cache_gen -% probe_gens[order[b]]) > (measure_cache_gen -% probe_gens[order[a]])) {
                    const tmp = order[a];
                    order[a] = order[b];
                    order[b] = tmp;
                }
            }
        }
        slot = probe_slots[order[8]];
    }
    measure_cache_misses += 1;
    const entry: ?*MeasureEntry = if (mcache.len > 0) &mcache[slot] else null;
    var width: f32 = 0;
    var measured = false;
    applyVariation(spec, weight, font_size);
    defer resetVariation(spec);
    if (font_chain != null and if_font_chain_count(font_chain) > 0) {
        if (spec.flags == 0) {
            measured = if_text_measure_css(font_chain, effectiveFamilies(spec), weight, spec.style, spec.stretch, text, text_len, font_size, spec.letter, spec.word, &width) == 0;
        } else {
            var shaped_width: f32 = 0;
            if (if_text_shape_css(font_chain, effectiveFamilies(spec), weight, spec.style, spec.stretch, text, text_len, font_size, spec.flags | @as(c_int, if (spec.letter != 0) 0x100 else 0), null, 0, null, &shaped_width) == 0) {
                width = shaped_width;
                var p: [*]const u8 = text;
                var remaining = text_len;
                var graphemes: usize = 0;
                while (remaining > 0) {
                    var cp: u32 = 0;
                    var adv = if_utf8_decode(p, remaining, &cp);
                    if (adv == 0) adv = 1;
                    if (cp == ' ') width += spec.word;
                    if (!(cp >= 0x300 and cp <= 0x36F)) graphemes += 1;
                    p += adv;
                    remaining -= @min(adv, remaining);
                }
                if (graphemes > 1) width += spec.letter * @as(f32, @floatFromInt(graphemes - 1));
                measured = true;
            }
        }
    }
    if (!measured) {
        var p: [*]const u8 = text;
        var remaining = text_len;
        var graphemes: usize = 0;
        while (remaining > 0) {
            var cp: u32 = 0;
            var adv = if_utf8_decode(p, remaining, &cp);
            if (adv == 0) {
                adv = 1;
                cp = 0xFFFD;
            }
            width += glyphAdvance(cp, font_size, weight);
            if (cp == ' ') width += spec.word;
            if (!(cp >= 0x300 and cp <= 0x36F)) graphemes += 1;
            p += adv;
            remaining -= @min(adv, remaining);
        }
        if (graphemes > 1) width += spec.letter * @as(f32, @floatFromInt(graphemes - 1));
    }
    width = saneWidth(width);
    if (entry) |e| if (text_len <= 1024 and size_q >= -32768 and size_q <= 32767 and weight >= -32768 and weight <= 32767 and stretch_q >= -32768 and stretch_q <= 32767 and spec.style >= -128 and spec.style <= 127 and letter_q >= -32768 and letter_q <= 32767 and word_q >= -32768 and word_q <= 32767) {
        const fam_idx: i8 = if (spec.families) |fam| internFamiliesIndex(fam) else -1;
        if (spec.families == null or fam_idx >= 0) {
            c.free(@ptrCast(e.text));
            measure_cache_gen +%= 1;
            e.* = .{ .text = dupZ(text), .fam_idx = fam_idx, .size_q = @intCast(size_q), .weight = @intCast(weight), .style = @intCast(spec.style), .stretch_q = @intCast(stretch_q), .letter_q = @intCast(letter_q), .word_q = @intCast(word_q), .flags = spec.flags, .var_hash = var_hash, .hash = @truncate(full_hash ^ (full_hash >> 32)), .width = width, .gen = measure_cache_gen };
        }
    };
    return saneWidth(width);
}
fn measureWithTabs(text: [*:0]const u8, font_size: f32, weight: c_int, spec: FontSpec) f32 {
    var has_tab = false;
    var scan: usize = 0;
    while (text[scan] != 0) : (scan += 1) if (text[scan] == '\t') {
        has_tab = true;
    };
    if (!has_tab) return measureShaped(text, font_size, weight, spec);
    var total: f32 = 0;
    var start: usize = 0;
    var i: usize = 0;
    const tab_width = measureShaped(" ", font_size, weight, spec) * 4.0;
    while (true) {
        if (text[i] == '\t' or text[i] == 0) {
            var seg = start;
            while (seg < i) {
                var buf: [1024]u8 = undefined;
                var n = @min(i - seg, buf.len - 1);
                while (n > 0 and seg + n < i and (text[seg + n] & 0xC0) == 0x80) n -= 1;
                if (n == 0) n = @min(i - seg, buf.len - 1);
                _ = c.memcpy(&buf, text + seg, n);
                buf[n] = 0;
                total += measureShaped(@ptrCast(&buf), font_size, weight, spec);
                seg += n;
            }
            if (text[i] == 0) break;
            total += tab_width;
            i += 1;
            start = i;
            continue;
        }
        i += 1;
    }
    return saneWidth(total);
}
export fn if_text_width_css(families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, text: ?[*:0]const u8, font_size: f32, letter_spacing: f32, word_spacing: f32, flags: c_int) callconv(.c) f32 {
    const t = text orelse return 0;
    return measureWithTabs(t, font_size, weight, .{ .families = families_css, .style = style, .stretch = stretch_percent, .letter = letter_spacing, .word = word_spacing, .flags = flags });
}
const ShapedBitmapEntry = struct { font_index: i16 = -1, glyph_id: u32 = 0, size_q: i16 = 0, flags: i16 = 0, var_hash: u32 = 0, weight: i16 = 0, style: i8 = 0, state: u8 = 0, gen: u64 = 0, spec_flags: c_int = 0, width: i16 = 0, height: i16 = 0, left: i16 = 0, top: i16 = 0, pixels: ?[*]u8 = null };
fn shapedEntryStride(entry: *const ShapedBitmapEntry) c_int {
    return if ((entry.state & 4) != 0) @as(c_int, entry.width) * 4 else entry.width;
}
fn shapedEntryBytes(entry: *const ShapedBitmapEntry) usize {
    if (entry.pixels == null or entry.width <= 0 or entry.height <= 0) return 0;
    return @as(usize, @intCast(shapedEntryStride(entry))) * @as(usize, @intCast(entry.height));
}
fn cacheEntryAge(gen: u64) u64 {
    return cache_generation -% gen;
}
var shaped_bitmap_cache: [4096]ShapedBitmapEntry = @splat(.{});
fn enforceFontCacheBudget() void {
    if (cacheBytesTotal() <= font_cache_budget) return;
    const target = font_cache_budget * 3 / 4;
    var age: u64 = 4096;
    while (cacheBytesTotal() > target) {
        var evicted: usize = 0;
        for (&glyph_cache) |*entry| {
            if (glyphEntryBytes(entry) > 0 and cacheEntryAge(entry.gen) >= age) {
                glyph_cache_bytes -= @min(glyph_cache_bytes, glyphEntryBytes(entry));
                c.free(@ptrCast(entry.pixels));
                entry.* = .{};
                evicted += 1;
                if (cacheBytesTotal() <= target) break;
            }
        }
        if (cacheBytesTotal() > target) {
            for (&shaped_bitmap_cache) |*entry| {
                if (shapedEntryBytes(entry) > 0 and cacheEntryAge(entry.gen) >= age) {
                    shaped_cache_bytes -= @min(shaped_cache_bytes, shapedEntryBytes(entry));
                    c.free(@ptrCast(entry.pixels));
                    entry.* = .{};
                    evicted += 1;
                    if (cacheBytesTotal() <= target) break;
                }
            }
        }
        if (cacheBytesTotal() <= target) break;
        if (age == 0) break;
        age = if (evicted == 0) age / 4 else age / 2;
        if (age < 16) age = 0;
    }
}
export fn if_render_set_font_cache_budget(bytes: usize) callconv(.c) usize {
    font_cache_budget = if (bytes < 256 * 1024) 256 * 1024 else if (bytes > 256 * 1024 * 1024) 256 * 1024 * 1024 else bytes;
    if (render_rasterizing) {
        font_budget_pending = true;
    } else {
        enforceFontCacheBudget();
    }
    return font_cache_budget;
}
export fn if_render_font_cache_stats(out_bytes: ?*usize, out_entries: ?*usize, out_budget: ?*usize) callconv(.c) void {
    var entries: usize = 0;
    for (&glyph_cache) |*entry| if ((entry.state & 16) != 0 and glyphEntryBytes(entry) > 0) {
        entries += 1;
    };
    for (&shaped_bitmap_cache) |*entry| if ((entry.state & 1) != 0 and shapedEntryBytes(entry) > 0) {
        entries += 1;
    };
    if (out_bytes) |o| o.* = cacheBytesTotal();
    if (out_entries) |o| o.* = entries;
    if (out_budget) |o| o.* = font_cache_budget;
}
export fn if_render_font_cache_clear() callconv(.c) void {
    if (render_rasterizing) {
        font_cache_clear_pending = true;
        return;
    }
    variation_chain_gen += 1;
    for (&glyph_cache) |*entry| {
        c.free(@ptrCast(entry.pixels));
        entry.* = .{};
    }
    for (&shaped_bitmap_cache) |*entry| {
        c.free(@ptrCast(entry.pixels));
        entry.* = .{};
    }
    glyph_cache_bytes = 0;
    shaped_cache_bytes = 0;
    clearMeasureShapedCaches();
    adv_cache = @splat(.{});
    baseline_cache = @splat(.{});
}
var hinting_checked: bool = false;
var hinting_enabled: bool = false;
fn fontHintingEnabled() bool {
    if (!hinting_checked) {
        hinting_checked = true;
        if (c.getenv("IF_FONT_HINTING")) |v| hinting_enabled = v[0] == '1';
    }
    return hinting_enabled;
}
var text_gamma_exp: f32 = 0.85;
var text_gamma_checked: bool = false;
var text_gamma_lut: [256]u8 = @splat(0);
var text_gamma_lut_ready: bool = false;
fn rebuildGammaLut() void {
    for (0..256) |i| {
        const v = @as(f64, @floatFromInt(i)) / 255.0;
        text_gamma_lut[i] = @intFromFloat(@round(pow(v, @as(f64, text_gamma_exp)) * 255.0));
    }
    text_gamma_lut[0] = 0;
    text_gamma_lut[255] = 255;
    text_gamma_lut_ready = true;
}
export fn if_render_text_gamma() callconv(.c) f32 {
    if (!text_gamma_checked) {
        text_gamma_checked = true;
        if (c.getenv("IF_FONT_GAMMA")) |v| {
            var end: [*]u8 = @constCast(v);
            const parsed = c.strtod(v, &end);
            if (@intFromPtr(end) != @intFromPtr(v) and parsed > 0.2 and parsed < 3) text_gamma_exp = @floatCast(parsed);
        }
    }
    return text_gamma_exp;
}
fn div255(n: u32) u32 {
    return ((n >> 8) + n + 1) >> 8;
}
fn gammaCoverage(cov: u32) u32 {
    if (cov == 0 or cov >= 255) return cov;
    if (!text_gamma_lut_ready) {
        _ = if_render_text_gamma();
        if (!text_gamma_lut_ready) rebuildGammaLut();
    }
    return text_gamma_lut[@intCast(cov)];
}
var linear_text_blend: bool = false;
var linear_text_checked: bool = false;
var srgb_to_linear_lut: [256]f32 = @splat(0);
var linear_lut_ready: bool = false;
fn linearTextBlendEnabled() bool {
    if (!linear_text_checked) {
        linear_text_checked = true;
        if (c.getenv("IF_LINEAR_TEXT")) |v| linear_text_blend = v[0] == '1';
    }
    return linear_text_blend;
}
export fn if_render_linear_text_blend() callconv(.c) bool {
    return linearTextBlendEnabled();
}
fn textCoverageAlpha(cov: u32, color_alpha: u32) u32 {
    if (linearTextBlendEnabled()) return div255(cov * color_alpha);
    return div255(color_alpha * gammaCoverage(cov));
}
fn blendTextPixel(fb: *abi.Framebuffer, x: i32, y: i32, color: u32) void {
    if (!linearTextBlendEnabled()) {
        blendPixel(fb, x, y, color);
        return;
    }
    const a = color & 0xFF;
    if (a == 0) return;
    if (a == 255) {
        blendPixel(fb, x, y, color);
        return;
    }
    const dev_x = x + render_off_x;
    const dev_y = y + render_off_y;
    if (dev_x < 0 or dev_y < 0 or dev_x >= fb.width or dev_y >= fb.height) return;
    if (clip_len > 0 and !clipAllows(@as(f32, @floatFromInt(x)) + 0.5, @as(f32, @floatFromInt(y)) + 0.5 + render_scroll)) return;
    const pixels = fb.pixels orelse return;
    if (!linear_lut_ready) {
        for (0..256) |i| {
            const v = @as(f64, @floatFromInt(i)) / 255.0;
            srgb_to_linear_lut[i] = @floatCast(if (v <= 0.04045) v / 12.92 else pow((v + 0.055) / 1.055, 2.4));
        }
        linear_lut_ready = true;
    }
    const dst = &pixels[@as(usize, @intCast(dev_y)) * @as(usize, @intCast(fb.width)) + @as(usize, @intCast(dev_x))];
    const af = @as(f32, @floatFromInt(a)) / 255.0;
    const da = dst.* & 0xFF;
    var out_rgb: [3]u32 = undefined;
    const shifts = [3]u5{ 24, 16, 8 };
    for (0..3) |ch| {
        const sr = srgb_to_linear_lut[@intCast((color >> shifts[ch]) & 0xFF)];
        const dr = srgb_to_linear_lut[@intCast((dst.* >> shifts[ch]) & 0xFF)];
        const lin = sr * af + dr * (1 - af);
        const enc = if (lin <= 0.0031308) lin * 12.92 else 1.055 * @as(f32, @floatCast(pow(@as(f64, lin), 1.0 / 2.4))) - 0.055;
        out_rgb[ch] = @intFromFloat(@min(@max(@round(enc * 255.0), 0), 255));
    }
    const out_a = a + da * (255 - a) / 255;
    dst.* = (out_rgb[0] << 24) | (out_rgb[1] << 16) | (out_rgb[2] << 8) | out_a;
}
var baseline_mode: c_int = 0;
var baseline_mode_checked: bool = false;
export fn if_render_baseline_mode() callconv(.c) c_int {
    if (!baseline_mode_checked) {
        baseline_mode_checked = true;
        if (c.getenv("IF_BASELINE_METRICS")) |v| baseline_mode = if (v[0] == '1') 1 else 0;
    }
    return baseline_mode;
}
const BaselineCacheEntry = struct { hash: u32 = 0, offset: f32 = 0, size_q: i16 = 0, weight: i16 = 0, stretch_q: i16 = 0, style: i8 = 0 };
var baseline_cache: [256]BaselineCacheEntry = @splat(.{});
fn baselineOffsetFor(spec: FontSpec, weight: c_int, font_size_in: f32) f32 {
    const font_size = saneTextF(font_size_in, 0, 4096, 16);
    if (if_render_baseline_mode() != 1) return font_size * 0.8;
    var h: u64 = 1469598103934665603;
    var p: [*]const u8 = effectiveFamilies(spec);
    while (p[0] != 0) : (p += 1) h = (h ^ p[0]) *% 1099511628211;
    const size_q: i32 = @intFromFloat(font_size * 4.0 + 0.5);
    const stretch_q: i32 = @intFromFloat(saneTextF(spec.stretch, 0, 1000, 100) * 4.0 + 0.5);
    const slot: usize = @intCast((h ^ @as(u64, @bitCast(@as(i64, size_q))) ^ @as(u64, @bitCast(@as(i64, weight)))) & 255);
    const entry = &baseline_cache[slot];
    const cacheable = size_q >= -32768 and size_q <= 32767 and weight >= -32768 and weight <= 32767 and spec.style >= -128 and spec.style <= 127 and stretch_q >= -32768 and stretch_q <= 32767;
    const h32: u32 = @as(u32, @truncate(h ^ (h >> 32))) | 1;
    if (cacheable and entry.hash == h32 and entry.size_q == size_q and entry.weight == weight and entry.style == spec.style and entry.stretch_q == stretch_q) return entry.offset;
    var met: RenderFontMetrics = undefined;
    var offset = font_size * 0.8;
    if (if_render_font_metrics(effectiveFamilies(spec), weight, spec.style, saneTextF(spec.stretch, 0, 1000, 100), font_size, &met) == 0 and met.baseline_offset > 0) offset = met.baseline_offset;
    if (cacheable) entry.* = .{ .hash = h32, .size_q = @intCast(size_q), .weight = @intCast(weight), .style = @intCast(spec.style), .stretch_q = @intCast(stretch_q), .offset = offset };
    return offset;
}
const HostColorGlyphFn = *const fn (ctx: ?*anyopaque, glyph_id: u32, size_px: f32, out: *ColorBitmap) callconv(.c) c_int;
var host_color_glyph_fn: ?HostColorGlyphFn = null;
var host_color_glyph_ctx: ?*anyopaque = null;
export fn if_render_set_host_color_glyph_callback(cb: ?HostColorGlyphFn, ctx: ?*anyopaque) callconv(.c) c_int {
    if (render_rasterizing) return abi.ERR_INVALID;
    host_color_glyph_fn = cb;
    host_color_glyph_ctx = ctx;
    if_render_font_cache_clear();
    return 0;
}
fn shapedBitmap(font_index: c_int, glyph_id: u32, font_size_in: f32, weight: c_int, style: c_int, phase_x: c_int, phase_y: c_int, spec_flags: c_int, var_hash: u32) *ShapedBitmapEntry {
    ensureFonts();
    const font_size: f32 = if (font_size_in > 0 and font_size_in <= 4096) font_size_in else if (font_size_in > 4096) 4096.0 else 16.0;
    const size_q: i32 = @intFromFloat(font_size * 2.0 + 0.5);
    const font = if (font_chain != null and font_index >= 0) if_font_chain_font(font_chain, @intCast(font_index)) else null;
    var raster_flags: c_int = if (fontHintingEnabled()) 4 else 0;
    raster_flags |= (@as(c_int, @min(@max(phase_x, 0), 3)) << 8) | (@as(c_int, @min(@max(phase_y, 0), 3)) << 10);
    const cacheable = font_index >= -32768 and font_index <= 32767 and size_q >= -32768 and size_q <= 32767 and weight >= -32768 and weight <= 32767 and style >= -128 and style <= 127;
    const base_slot = (glyph_id *% 2654435761 +% @as(u32, @intCast(@max(font_index, 0))) *% 40503 +% @as(u32, @intCast(size_q)) *% 97 +% @as(u32, @intCast(raster_flags)) *% 31 +% @as(u32, @intCast(@max(weight, 0))) *% 7 +% @as(u32, @intCast(@max(style, 0))) *% 17 +% @as(u32, @bitCast(spec_flags)) *% 19 +% var_hash *% 131) & 4095;
    var slot: usize = base_slot;
    for (0..4) |k| {
        const cand = &shaped_bitmap_cache[(base_slot + k) & 4095];
        if (cacheable and (cand.state & 1) != 0 and cand.font_index == font_index and cand.glyph_id == glyph_id and cand.size_q == size_q and (cand.flags & ~@as(i16, 3)) == raster_flags and cand.var_hash == var_hash and cand.weight == weight and cand.style == style and cand.spec_flags == spec_flags) {
            cache_generation += 1;
            cand.gen = cache_generation;
            return cand;
        }
        if ((cand.state & 1) == 0) {
            slot = (base_slot + k) & 4095;
            break;
        }
    }
    const entry = &shaped_bitmap_cache[slot];
    var synth_bold_strength: f32 = 0;
    var synth_oblique_deg: f32 = 0;
    if (font != null and (spec_flags & 0x1000) == 0) {
        var plan: SynthesisPlan = undefined;
        _ = c.memset(&plan, 0, @sizeOf(SynthesisPlan));
        if (if_font_synthesis_plan(font, weight, style, 0, false, true, true, true, &plan) == 0) {
            if (plan.needs_bold) {
                raster_flags |= 1;
                synth_bold_strength = saneTextF(plan.bold_strength, 0, 10, 0);
            }
            if (plan.needs_oblique) {
                raster_flags |= 2;
                synth_oblique_deg = saneTextF(plan.oblique_deg, -90, 90, 0);
            }
        } else {
            var info: FontInfo = undefined;
            _ = c.memset(&info, 0, @sizeOf(FontInfo));
            if (if_font_info(font, &info) == 0) {
                if (weight >= 600 and !info.is_bold and info.weight_class < 600) raster_flags |= 1;
                if (style != 0 and !info.is_italic) raster_flags |= 2;
            }
        }
    }
    shaped_cache_bytes -= @min(shaped_cache_bytes, shapedEntryBytes(entry));
    c.free(@ptrCast(entry.pixels));
    cache_generation += 1;
    entry.* = .{ .font_index = if (cacheable) @intCast(font_index) else -1, .glyph_id = glyph_id, .size_q = if (cacheable) @intCast(size_q) else 0, .flags = @intCast(raster_flags), .var_hash = var_hash, .weight = if (cacheable) @intCast(weight) else 0, .style = if (cacheable) @intCast(style) else 0, .spec_flags = spec_flags, .state = if (cacheable) 1 else 0, .gen = cache_generation };
    const f = font orelse return entry;
    const render_size = @as(f32, @floatFromInt(size_q)) / 2.0;
    if (if_font_has_color(f)) {
        var bmp = ColorBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
        if (if_font_color_bitmap_scaled_phase(f, glyph_id, render_size, phase_x, phase_y, &bmp) == 0 and bmp.pixels != null and bmp.width > 0 and bmp.width <= 32767 and bmp.height > 0 and bmp.height <= 32767 and bmp.stride == bmp.width * 4) {
            entry.state |= 6;
            if (bmp.width >= -32768 and bmp.width <= 32767 and bmp.height >= -32768 and bmp.height <= 32767 and bmp.left >= -32768 and bmp.left <= 32767 and bmp.top >= -32768 and bmp.top <= 32767) {
                entry.width = @intCast(bmp.width);
                entry.height = @intCast(bmp.height);
                entry.left = @intCast(bmp.left);
                entry.top = @intCast(bmp.top);
                entry.pixels = bmp.pixels;
            } else {
                if_font_color_bitmap_free(&bmp);
                entry.state &= ~@as(u8, 6);
            }
            if (shapedEntryBytes(entry) > font_cache_budget) {
                c.free(@ptrCast(entry.pixels));
                entry.pixels = null;
                entry.state &= ~@as(u8, 6);
            } else if (shapedEntryBytes(entry) > 0) {
                shaped_cache_bytes += shapedEntryBytes(entry);
                enforceFontCacheBudget();
            }
            return entry;
        }
        if_font_color_bitmap_free(&bmp);
        if (host_color_glyph_fn) |host_fn| {
            var host_bmp = ColorBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
            if (host_fn(host_color_glyph_ctx, glyph_id, render_size, &host_bmp) == 0 and host_bmp.pixels != null and host_bmp.width > 0 and host_bmp.width <= 32767 and host_bmp.height > 0 and host_bmp.height <= 32767 and host_bmp.stride == host_bmp.width * 4) {
                entry.state |= 6;
                if (host_bmp.width <= 32767 and host_bmp.height <= 32767 and host_bmp.left >= -32768 and host_bmp.left <= 32767 and host_bmp.top >= -32768 and host_bmp.top <= 32767) {
                    entry.width = @intCast(host_bmp.width);
                    entry.height = @intCast(host_bmp.height);
                    entry.left = @intCast(host_bmp.left);
                    entry.top = @intCast(host_bmp.top);
                    entry.pixels = host_bmp.pixels;
                } else {
                    c.free(@ptrCast(host_bmp.pixels));
                    entry.state &= ~@as(u8, 6);
                }
                if (shapedEntryBytes(entry) > font_cache_budget) {
                    c.free(@ptrCast(entry.pixels));
                    entry.pixels = null;
                    entry.state &= ~@as(u8, 6);
                } else if (shapedEntryBytes(entry) > 0) {
                    shaped_cache_bytes += shapedEntryBytes(entry);
                    enforceFontCacheBudget();
                }
                return entry;
            }
            c.free(@ptrCast(host_bmp.pixels));
        }
    }
    var bmp = GlyphBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
    if (if_font_rasterize_glyph_ex(f, glyph_id, render_size, raster_flags, synth_bold_strength, synth_oblique_deg, &bmp) != 0) return entry;
    entry.state |= 2;
    if (bmp.width >= -32768 and bmp.width <= 32767 and bmp.height >= -32768 and bmp.height <= 32767 and bmp.left >= -32768 and bmp.left <= 32767 and bmp.top >= -32768 and bmp.top <= 32767 and (bmp.width <= 0 or bmp.height <= 0 or bmp.stride == bmp.width)) {
        entry.width = @intCast(bmp.width);
        entry.height = @intCast(bmp.height);
        entry.left = @intCast(bmp.left);
        entry.top = @intCast(bmp.top);
        entry.pixels = bmp.pixels;
    } else {
        c.free(@ptrCast(bmp.pixels));
        entry.state &= ~@as(u8, 2);
    }
    if (shapedEntryBytes(entry) > font_cache_budget) {
        c.free(@ptrCast(entry.pixels));
        entry.pixels = null;
        entry.state &= ~@as(u8, 2);
    } else if (shapedEntryBytes(entry) > 0) {
        shaped_cache_bytes += shapedEntryBytes(entry);
        enforceFontCacheBudget();
    }
    return entry;
}
fn restoreRoleVariations() void {
    if (font_regular) |f| _ = if_font_set_variation(f, 0x77676874, 400);
    if (font_bold) |f| _ = if_font_set_variation(f, 0x77676874, 700);
    if (font_cjk) |f| _ = if_font_set_variation(f, 0x77676874, 400);
    if (font_cjk_bold) |f| _ = if_font_set_variation(f, 0x77676874, 700);
}
var variation_fonts: [128]?*const FontHandle = @splat(null);
var variation_font_count: usize = 0;
var variation_chain_gen: u64 = 1;
var variation_cache_gen: u64 = 0;
fn variationFonts() []?*const FontHandle {
    if (variation_cache_gen != variation_chain_gen) {
        variation_cache_gen = variation_chain_gen;
        variation_font_count = 0;
        if (font_chain) |chain| {
            for (0..if_font_chain_count(chain)) |i| {
                const f = if_font_chain_font(chain, i) orelse continue;
                if (!if_font_has_variation(f)) continue;
                if (variation_font_count < variation_fonts.len) {
                    variation_fonts[variation_font_count] = f;
                    variation_font_count += 1;
                }
            }
        }
    }
    return variation_fonts[0..variation_font_count];
}
fn applyVariation(spec: FontSpec, weight: c_int, opsz_css: f32) void {
    if (font_chain == null) return;
    const desired: f32 = @floatFromInt(if (weight <= 0) 400 else weight);
    for (variationFonts()) |maybe_f| {
        const f = maybe_f orelse continue;
        const mf = @constCast(f);
        _ = if_font_set_variation(mf, 0x77676874, desired);
        if (spec.stretch > 0) _ = if_font_set_variation(mf, 0x77647468, spec.stretch);
        if (opsz_css > 0) _ = if_font_set_variation(mf, 0x6F70737A, opsz_css);
        _ = if_font_set_variation(mf, 0x6974616C, if (spec.style != 0) 1 else 0);
        _ = if_font_set_variation(mf, 0x736C6E74, if (spec.style != 0) -14 else 0);
    }
    if (spec.variation) |vv| {
        if (vv[0] != 0) {
            for (variationFonts()) |maybe_f| {
                if (maybe_f) |f| _ = if_font_apply_variation_settings(@constCast(f), vv);
            }
        }
    }
}
fn resetVariation(spec: FontSpec) void {
    _ = spec;
    if (font_chain == null) return;
    for (variationFonts()) |maybe_f| {
        if (maybe_f) |f| if_font_reset_variations(@constCast(f));
    }
    restoreRoleVariations();
}
const ShapedCacheEntry = struct { text: ?[*:0]u8 = null, glyphs: ?[*]ShapedGlyph = null, flags: c_int = 0, var_hash: u32 = 0, hash: u32 = 0, size_q: i16 = 0, weight: i16 = 0, stretch_q: i16 = 0, gen: u64 = 0, count: u16 = 0, style: i8 = 0, fam_idx: i8 = -1, pins: u32 = 0 };
var shaped_cache_gen: u64 = 0;
var shaped_cache: ?[*]ShapedCacheEntry = null;
fn shapeTextRelease(slot: i64) void {
    if (slot < 0) return;
    const scache = shapedCacheSlice();
    if (@as(usize, @intCast(slot)) >= scache.len) return;
    const entry = &scache[@intCast(slot)];
    if (entry.pins > 0) entry.pins -= 1;
}
fn shapeText(it: *const abi.DrawItem, spec: FontSpec, out_glyphs: *?[*]ShapedGlyph, out_count: *usize, out_slot: *i64) bool {
    ensureFonts();
    out_glyphs.* = null;
    out_count.* = 0;
    out_slot.* = -1;
    const text = it.text orelse return false;
    if (font_chain == null or if_font_chain_count(font_chain) == 0) return false;
    const len = c.strlen(text);
    if (len > 1 << 20) return false;
    const eff_flags = spec.flags | @as(c_int, if (spec.letter != 0) 0x100 else 0);
    const size_q: i32 = @intFromFloat(saneTextF(it.font_size, 0, 4096, 16) * 4.0 + 0.5);
    const stretch_q: i32 = @intFromFloat(saneTextF(spec.stretch, 0, 1000, 100) * 4.0 + 0.5);
    const var_hash = variationHash(spec);
    const families = effectiveFamilies(spec);
    var slot: usize = 0;
    var shaped_hash: u32 = 0;
    const scache = shapedCacheSlice();
    const cacheable = len <= 512 and scache.len > 0 and size_q >= -32768 and size_q <= 32767 and it.font_weight >= -32768 and it.font_weight <= 32767 and stretch_q >= -32768 and stretch_q <= 32767 and spec.style >= -128 and spec.style <= 127;
    if (cacheable) {
        var h: u64 = 1469598103934665603;
        var q: [*]const u8 = text;
        while (q[0] != 0) : (q += 1) h = (h ^ q[0]) *% 1099511628211;
        q = families;
        while (q[0] != 0) : (q += 1) h = (h ^ q[0]) *% 1099511628211;
        h ^= @as(u64, @bitCast(@as(i64, size_q))) *% 1099511628211;
        h ^= @as(u64, @bitCast(@as(i64, it.font_weight))) *% 31;
        h ^= @as(u64, @bitCast(@as(i64, spec.style))) *% 131;
        h ^= @as(u64, @bitCast(@as(i64, stretch_q))) *% 137;
        h ^= @as(u64, @bitCast(@as(i64, eff_flags))) *% 139;
        h ^= @as(u64, var_hash) *% 149;
        const base_slot: usize = @intCast(h & @as(u64, @intCast(shaped_cache_limit - 1)));
        shaped_hash = @truncate(h ^ (h >> 32));
        slot = base_slot;
        var probe_gens: [16]u64 = @splat(0);
        var probe_slots: [16]usize = @splat(0);
        var probe_pinned: [16]bool = @splat(false);
        var probe_count: usize = 0;
        for (0..16) |k| {
            const cand = &scache[(base_slot + k) & (shaped_cache_limit - 1)];
            if (cand.text == null) {
                slot = (base_slot + k) & (shaped_cache_limit - 1);
                break;
            }
            probe_gens[probe_count] = cand.gen;
            probe_slots[probe_count] = (base_slot + k) & (shaped_cache_limit - 1);
            probe_pinned[probe_count] = cand.pins > 0;
            probe_count += 1;
            if (cand.hash == shaped_hash and cand.size_q == size_q and cand.weight == it.font_weight and cand.style == spec.style and cand.stretch_q == stretch_q and cand.flags == eff_flags and cand.var_hash == var_hash and cand.text != null and cand.glyphs != null and c.strcmp(cand.text.?, text) == 0 and familiesByIndex(cand.fam_idx) != null and c.strcmp(familiesByIndex(cand.fam_idx).?, families) == 0) {
                out_glyphs.* = cand.glyphs;
                out_count.* = cand.count;
                out_slot.* = @intCast((base_slot + k) & (shaped_cache_limit - 1));
                if (cand.pins < 4294967295) cand.pins += 1;
                shaped_cache_hits += 1;
                shaped_cache_gen +%= 1;
                cand.gen = shaped_cache_gen;
                return true;
            }
        }
        if (probe_count == 16) {
            var order: [16]usize = .{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 };
            for (0..16) |a| {
                for (a + 1..16) |b| {
                    if ((shaped_cache_gen -% probe_gens[order[b]]) > (shaped_cache_gen -% probe_gens[order[a]])) {
                        const tmp = order[a];
                        order[a] = order[b];
                        order[b] = tmp;
                    }
                }
            }
            slot = probe_slots[order[8]];
            for (order) |oi| {
                if (!probe_pinned[oi]) {
                    slot = probe_slots[oi];
                    break;
                }
            }
        }
        shaped_cache_misses += 1;
    }
    var cap = len * 2 + 16;
    if (cap < 16) cap = 16;
    const raw = c.malloc(cap * @sizeOf(ShapedGlyph)) orelse return false;
    const shaped: [*]ShapedGlyph = @ptrCast(@alignCast(raw));
    var count: usize = 0;
    var width: f32 = 0;
    if (if_text_shape_css(font_chain, families, it.font_weight, spec.style, spec.stretch, text, len, it.font_size, eff_flags, shaped, cap, &count, &width) != 0) {
        c.free(raw);
        return false;
    }
    var result = shaped;
    if (count > cap) {
        if (count > (1 << 22)) {
            c.free(raw);
            return false;
        }
        c.free(raw);
        const raw2 = c.malloc(count * @sizeOf(ShapedGlyph)) orelse return false;
        const glyphs2: [*]ShapedGlyph = @ptrCast(@alignCast(raw2));
        var count2: usize = 0;
        if (if_text_shape_css(font_chain, families, it.font_weight, spec.style, spec.stretch, text, len, it.font_size, eff_flags, glyphs2, count, &count2, &width) != 0) {
            c.free(raw2);
            return false;
        }
        if (count2 > count) {
            c.free(raw2);
            return false;
        }
        result = glyphs2;
        count = count2;
    }
    if (cacheable and count <= 1024 and scache[slot].pins == 0) {
        const entry = &scache[slot];
        c.free(@ptrCast(entry.text));
        c.free(@ptrCast(entry.glyphs));
        const fam_idx = internFamiliesIndex(families);
        const copy_raw = if (fam_idx >= 0) c.malloc(@max(count, 1) * @sizeOf(ShapedGlyph)) else null;
        if (copy_raw) |cr| {
            if (count > 0) _ = c.memcpy(cr, result, count * @sizeOf(ShapedGlyph));
            shaped_cache_gen +%= 1;
            entry.* = .{ .text = dupZ(text), .fam_idx = fam_idx, .glyphs = @ptrCast(@alignCast(cr)), .count = @intCast(count), .size_q = @intCast(size_q), .weight = @intCast(it.font_weight), .style = @intCast(spec.style), .stretch_q = @intCast(stretch_q), .flags = eff_flags, .var_hash = var_hash, .hash = shaped_hash, .gen = shaped_cache_gen };
        } else {
            entry.* = .{};
        }
    }
    out_glyphs.* = result;
    out_count.* = count;
    return true;
}
const VerticalGlyph = extern struct { glyph_id: u32, cluster: u32, font_index: c_int, codepoint: u32, advance_y: f32, orientation: c_int, substituted: bool };
extern fn if_text_shape_vertical(chain: ?*const FontChainHandle, text: ?[*]const u8, len: usize, size: f32, out: ?[*]VerticalGlyph, cap: usize, out_count: ?*usize, out_height: ?*f32) c_int;
extern fn if_text_shape_vertical_css(chain: ?*const FontChainHandle, families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, text: ?[*]const u8, len: usize, size: f32, out: ?[*]VerticalGlyph, cap: usize, out_count: ?*usize, out_height: ?*f32) c_int;
extern fn if_text_shape_vertical_css_ex(chain: ?*const FontChainHandle, families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, text: ?[*]const u8, len: usize, size: f32, flags: c_int, out: ?[*]VerticalGlyph, cap: usize, out_count: ?*usize, out_height: ?*f32) c_int;
extern fn if_text_tcy_runs(text: ?[*]const u8, len: usize, max_run: u32, out_starts: ?[*]usize, out_ends: ?[*]usize, cap: usize, out_count: ?*usize) c_int;
const RubyLayout = extern struct { total_inline: f32, total_block: f32, base_offset_inline: f32, base_offset_block: f32, ruby_offset_inline: f32, ruby_offset_block: f32, ruby_letter_spacing: f32, overhang_start: f32, overhang_end: f32, line_extra_block: f32, ruby_font_size: f32 };
extern fn if_text_ruby_layout(base_inline: f32, base_font_size: f32, ruby_inline: f32, ruby_cluster_count: u32, align_mode: c_int, position: c_int, vertical: bool, ruby_font_size: f32, allow_overhang: bool, out: ?*RubyLayout) c_int;
extern fn if_text_grapheme_starts(text: ?[*]const u8, len: usize, out_starts: ?[*]usize, cap: usize, out_count: ?*usize) c_int;
fn drawVerticalText(fb: *abi.Framebuffer, it: *const abi.DrawItem, y: f32, spec: FontSpec) bool {
    const text = it.text orelse return false;
    ensureFonts();
    if (font_chain == null) return false;
    const len = c.strlen(text);
    if (len > 1 << 20) return false;
    const cap = len + 4;
    const raw = c.malloc(cap * @sizeOf(VerticalGlyph)) orelse return false;
    defer c.free(raw);
    const vglyphs: [*]VerticalGlyph = @ptrCast(@alignCast(raw));
    var count: usize = 0;
    var height: f32 = 0;
    applyVariation(spec, it.font_weight, it.font_size / currentRenderScale());
    defer resetVariation(spec);
    if (if_text_shape_vertical_css_ex(font_chain, effectiveFamilies(spec), it.font_weight, spec.style, spec.stretch, text, len, it.font_size, spec.flags, vglyphs, cap, &count, &height) != 0) return false;
    if (count > cap) count = cap;
    var tcy_starts: [64]usize = undefined;
    var tcy_ends: [64]usize = undefined;
    var tcy_count: usize = 0;
    if ((spec.flags & 0x800) != 0 and (spec.flags & 0x4000) == 0) {
        _ = if_text_tcy_runs(text, len, 4, &tcy_starts, &tcy_ends, 64, &tcy_count);
        if (tcy_count > 64) tcy_count = 64;
    }
    var pen_y = y;
    const var_hash = variationHash(spec);
    const base_off_v = baselineOffsetFor(spec, it.font_weight, it.font_size);
    var prev_pen_y = y;
    var prev_advance_y: f32 = 0;
    var prev_center_x: f32 = 0;
    var prev_center_y: f32 = 0;
    var prev_has_center = false;
    var i: usize = 0;
    while (i < count) {
        const g = vglyphs[i];
        var in_tcy = false;
        var tcy_end: usize = 0;
        for (0..tcy_count) |ti| {
            if (g.cluster >= tcy_starts[ti] and g.cluster < tcy_ends[ti]) {
                in_tcy = true;
                tcy_end = tcy_ends[ti];
                break;
            }
        }
        if (in_tcy) {
            var run_w: f32 = 0;
            var j = i;
            while (j < count and vglyphs[j].cluster < tcy_end) : (j += 1) {
                run_w += glyphAdvance(vglyphs[j].codepoint, it.font_size * 0.7, it.font_weight);
            }
            var pen_x = it.x + (it.font_size - run_w) / 2.0;
            var k = i;
            while (k < j) : (k += 1) {
                drawGlyph(fb, pen_x, pen_y, vglyphs[k].codepoint, it.font_size * 0.7, it.font_weight, it.color);
                pen_x += glyphAdvance(vglyphs[k].codepoint, it.font_size * 0.7, it.font_weight);
            }
            pen_y += it.font_size;
            prev_has_center = false;
            i = j;
            continue;
        }
        const zero_cp = isFormatCpR(g.codepoint) or (g.codepoint >= 0xFE00 and g.codepoint <= 0xFE0F) or ((g.codepoint >= 0x1F3FB and g.codepoint <= 0x1F3FF) and g.advance_y <= 0) or (g.codepoint >= 0x300 and g.codepoint <= 0x36F);
        if (!zero_cp and g.codepoint != 32 and g.codepoint != 160 and g.codepoint != 9) {
            const entry = shapedBitmap(g.font_index, g.glyph_id, it.font_size, it.font_weight, spec.style, 0, 0, spec.flags, var_hash);
            if ((entry.state & 2) != 0 and entry.pixels != null) {
                const enclosing = g.codepoint >= 0x20D0 and g.codepoint <= 0x20F0 and i > 0 and prev_advance_y > 0;
                const rotated = !enclosing and (g.orientation == 1 or g.orientation == 2) and !g.substituted;
                const base_off = base_off_v;
                const center_narrow = !rotated and !g.substituted and !isWideCpR(g.codepoint) and g.codepoint < 0x1F000;
                const ox: i32 = if (enclosing and prev_has_center) @as(i32, @intFromFloat(@round(prev_center_x - @as(f32, @floatFromInt(entry.width)) / 2.0))) else if (enclosing) @as(i32, @intFromFloat(@round(it.x + (it.font_size - @as(f32, @floatFromInt(entry.width))) / 2.0))) else if (rotated) @as(i32, @intFromFloat(@round(it.x + base_off))) + entry.top - entry.height + 1 else if (center_narrow) @as(i32, @intFromFloat(@round(it.x + (it.font_size - @as(f32, @floatFromInt(entry.width))) / 2.0))) else @as(i32, @intFromFloat(@round(it.x))) + entry.left;
                const oy: i32 = if (enclosing and prev_has_center) @as(i32, @intFromFloat(@round(prev_center_y - @as(f32, @floatFromInt(entry.height)) / 2.0))) else if (enclosing) @as(i32, @intFromFloat(@round(prev_pen_y + (prev_advance_y - @as(f32, @floatFromInt(entry.height))) / 2.0))) else if (rotated) @as(i32, @intFromFloat(@round(pen_y))) + entry.left else @as(i32, @intFromFloat(@round(pen_y + base_off))) - entry.top;
                if (g.advance_y > 0) {
                    const drawn_w: f32 = @floatFromInt(if (rotated) entry.height else entry.width);
                    const drawn_h: f32 = @floatFromInt(if (rotated) entry.width else entry.height);
                    prev_center_x = @as(f32, @floatFromInt(ox)) + drawn_w / 2.0;
                    prev_center_y = @as(f32, @floatFromInt(oy)) + drawn_h / 2.0;
                    prev_has_center = true;
                }
                const src = entry.pixels.?;
                var row: i32 = 0;
                while (row < entry.height) : (row += 1) {
                    var col: i32 = 0;
                    while (col < entry.width) : (col += 1) {
                        const dst_x = if (rotated) ox + (entry.height - 1 - row) else ox + col;
                        const dst_y = if (rotated) oy + col else oy + row;
                        if ((entry.state & 4) != 0) {
                            const off = @as(usize, @intCast(row * shapedEntryStride(entry) + col * 4));
                            const a = @as(u32, src[off + 3]) * (it.color & 0xFF) / 255;
                            if (a == 0) continue;
                            blendPixel(fb, dst_x, dst_y, (@as(u32, src[off]) << 24) | (@as(u32, src[off + 1]) << 16) | (@as(u32, src[off + 2]) << 8) | a);
                        } else {
                            const cov: u32 = src[@as(usize, @intCast(row * shapedEntryStride(entry) + col))];
                            if (cov == 0) continue;
                            const a = textCoverageAlpha(cov, it.color & 0xFF);
                            if (a == 0) continue;
                            blendTextPixel(fb, dst_x, dst_y, (it.color & 0xFFFFFF00) | a);
                        }
                    }
                }
            } else {
                if (g.advance_y > 0) prev_has_center = false;
                drawGlyph(fb, it.x, pen_y, g.codepoint, it.font_size, it.font_weight, it.color);
            }
        }
        if (g.advance_y > 0) {
            if (zero_cp or g.codepoint == 32 or g.codepoint == 160 or g.codepoint == 9) prev_has_center = false;
            prev_pen_y = pen_y;
            prev_advance_y = if (g.advance_y > 0 and g.advance_y < 1.0e6) @min(g.advance_y, it.font_size * 4 + 64) else 0;
        }
        pen_y += if (g.advance_y > 0 and g.advance_y < 1.0e6) @min(g.advance_y, it.font_size * 4 + 64) else 0;
        i += 1;
    }
    return true;
}
fn drawShapedText(fb: *abi.Framebuffer, it: *const abi.DrawItem, y: f32) bool {
    var spec_buf: [1024]u8 = undefined;
    const spec = parseFontSpec(it, &spec_buf);
    if ((spec.flags & 0x400) != 0) return drawVerticalText(fb, it, y, spec);
    applyVariation(spec, it.font_weight, it.font_size / currentRenderScale());
    defer resetVariation(spec);
    var glyphs_opt: ?[*]ShapedGlyph = null;
    var count: usize = 0;
    var shaped_slot: i64 = -1;
    if (!shapeText(it, spec, &glyphs_opt, &count, &shaped_slot)) return false;
    const shaped = glyphs_opt orelse return false;
    defer {
        if (shaped_slot >= 0) shapeTextRelease(shaped_slot) else c.free(@ptrCast(shaped));
    }
    var pen = it.x;
    const baseline = y + baselineOffsetFor(spec, it.font_weight, it.font_size);
    const var_hash = variationHash(spec);
    var pen_monotonic = spec.letter >= 0 and spec.word >= 0;
    if (pen_monotonic) {
        for (0..count) |gi| {
            if (!(shaped[gi].x_advance >= 0)) {
                pen_monotonic = false;
                break;
            }
        }
    }
    for (0..count) |i| {
        if (pen_monotonic and pen > @as(f32, @floatFromInt(fb.width - render_off_x)) + it.font_size) break;
        const g = shaped[i];
        if (g.codepoint == 9) {
            pen += measureShaped(" ", it.font_size, it.font_weight, spec) * 4.0;
            continue;
        }
        if (g.glyph_id != 0 and g.codepoint != 32 and g.codepoint != 160 and !isFormatCpR(g.codepoint)) {
            var origin_x: i32 = 0;
            var origin_y: i32 = 0;
            const phase_x = phaseOf(pen + g.x_offset, &origin_x);
            const phase_y = phaseOf(baseline + g.y_offset, &origin_y);
            var glyph_size = it.font_size;
            if ((spec.flags & 0x72000) != 0 and font_chain != null and g.font_index >= 0) {
                if (if_font_chain_font(font_chain, @intCast(g.font_index))) |f| {
                    var gm: GlyphMetrics = undefined;
                    const upper_cp: u32 = if (g.codepoint >= 'a' and g.codepoint <= 'z') g.codepoint - 32 else 0;
                    const is_upper_glyph = upper_cp != 0 and g.glyph_id == if_font_glyph_id(f, upper_cp);
                    const have_gm = if_font_glyph_metrics(f, g.glyph_id, it.font_size, &gm) == 0;
                    const tall_small_cap = upper_cp != 0 and have_gm and gm.y_max > it.font_size * 0.65;
                    const caps_scale: f32 = if ((spec.flags & 0x60000) != 0) 0.7 else 0.8;
                    if (is_upper_glyph or tall_small_cap or (have_gm and gm.advance_x > 0 and g.x_advance < gm.advance_x * 0.9)) glyph_size = it.font_size * caps_scale;
                }
            }
            const entry = shapedBitmap(g.font_index, g.glyph_id, glyph_size, it.font_weight, spec.style, phase_x, phase_y, spec.flags, var_hash);
            if ((entry.state & 2) != 0 and entry.pixels != null) {
                const ox: i32 = origin_x + entry.left;
                const oy: i32 = origin_y - entry.top;
                if (ox + entry.width + render_off_x <= 0 or oy + entry.height + render_off_y <= 0 or ox + render_off_x >= fb.width or oy + render_off_y >= fb.height) {
                    pen += g.x_advance;
                    if (g.codepoint == ' ') pen += spec.word;
                    if (i + 1 < count and shaped[i + 1].cluster != g.cluster) pen += spec.letter;
                    continue;
                }
                const src = entry.pixels.?;
                var row: i32 = 0;
                while (row < entry.height) : (row += 1) {
                    var col: i32 = 0;
                    while (col < entry.width) : (col += 1) {
                        if ((entry.state & 4) != 0) {
                            const off = @as(usize, @intCast(row * shapedEntryStride(entry) + col * 4));
                            const a = @as(u32, src[off + 3]) * (it.color & 0xFF) / 255;
                            if (a == 0) continue;
                            blendPixel(fb, ox + col, oy + row, (@as(u32, src[off]) << 24) | (@as(u32, src[off + 1]) << 16) | (@as(u32, src[off + 2]) << 8) | a);
                        } else {
                            const cov: u32 = src[@as(usize, @intCast(row * shapedEntryStride(entry) + col))];
                            if (cov == 0) continue;
                            const a = textCoverageAlpha(cov, it.color & 0xFF);
                            if (a == 0) continue;
                            blendTextPixel(fb, ox + col, oy + row, (it.color & 0xFFFFFF00) | a);
                        }
                    }
                }
            } else {
                drawGlyph(fb, pen + g.x_offset, y + g.y_offset, g.codepoint, it.font_size, it.font_weight, it.color);
            }
        }
        pen += g.x_advance;
        if (g.codepoint == ' ') pen += spec.word;
        if (i + 1 < count and shaped[i + 1].cluster != g.cluster) pen += spec.letter;
    }
    return true;
}
const MaskPlacement = struct { font_index: c_int = -1, glyph_id: u32 = 0, phase_x: c_int = 0, phase_y: c_int = 0, ox: i32 = 0, oy: i32 = 0, width: c_int = 0, height: c_int = 0, size: f32 = 0 };
export fn if_text_mask_css(families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, text: ?[*:0]const u8, font_size: f32, out_mask: ?*?[*]u8, out_width: ?*c_int, out_height: ?*c_int, out_left: ?*c_int, out_top: ?*c_int) callconv(.c) c_int {
    return if_text_mask_css_ex(families_css, weight, style, stretch_percent, text, font_size, 0, 0, 0, out_mask, out_width, out_height, out_left, out_top);
}
export fn if_text_mask_css_ex(families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, text: ?[*:0]const u8, font_size: f32, letter_spacing: f32, word_spacing: f32, flags: c_int, out_mask: ?*?[*]u8, out_width: ?*c_int, out_height: ?*c_int, out_left: ?*c_int, out_top: ?*c_int) callconv(.c) c_int {
    const om = out_mask orelse return abi.ERR_INVALID;
    const ow = out_width orelse return abi.ERR_INVALID;
    const oh = out_height orelse return abi.ERR_INVALID;
    const ol = out_left orelse return abi.ERR_INVALID;
    const ot = out_top orelse return abi.ERR_INVALID;
    om.* = null;
    ow.* = 0;
    oh.* = 0;
    ol.* = 0;
    ot.* = 0;
    const t = text orelse return abi.ERR_INVALID;
    if (!(font_size > 0) or font_size > 4096) return abi.ERR_INVALID;
    const len = c.strlen(t);
    if (len > 65536) return abi.ERR_INVALID;
    ensureFonts();
    if (font_chain == null or if_font_chain_count(font_chain) == 0) return abi.ERR_NOT_FOUND;
    const stretch: f32 = if (stretch_percent > 0) stretch_percent else 100;
    const spec = FontSpec{ .families = families_css, .style = style, .stretch = stretch, .letter = letter_spacing, .word = word_spacing, .flags = flags };
    applyVariation(spec, weight, font_size);
    defer resetVariation(spec);
    var cap = len * 2 + 16;
    const raw = c.malloc(cap * @sizeOf(ShapedGlyph)) orelse return abi.ERR_OOM;
    var shaped: [*]ShapedGlyph = @ptrCast(@alignCast(raw));
    var count: usize = 0;
    var shaped_width: f32 = 0;
    const eff_flags = flags | @as(c_int, if (letter_spacing != 0) 0x100 else 0);
    var rc = if_text_shape_css(font_chain, effectiveFamilies(spec), weight, style, stretch, t, len, font_size, eff_flags, shaped, cap, &count, &shaped_width);
    if (rc == 0 and count > cap) {
        if (count > len * 4 + 64) {
            c.free(raw);
            return abi.ERR_OOM;
        }
        c.free(raw);
        cap = count;
        const raw2 = c.malloc(cap * @sizeOf(ShapedGlyph)) orelse return abi.ERR_OOM;
        shaped = @ptrCast(@alignCast(raw2));
        rc = if_text_shape_css(font_chain, effectiveFamilies(spec), weight, style, stretch, t, len, font_size, eff_flags, shaped, cap, &count, &shaped_width);
        if (rc != 0 or count > cap) {
            c.free(raw2);
            return if (rc != 0) rc else abi.ERR_OOM;
        }
        return textMaskFromShaped(spec, weight, style, font_size, shaped, count, om, ow, oh, ol, ot);
    }
    if (rc != 0) {
        c.free(raw);
        return rc;
    }
    return textMaskFromShaped(spec, weight, style, font_size, shaped, count, om, ow, oh, ol, ot);
}
fn textMaskFromShaped(spec: FontSpec, weight: c_int, style: c_int, font_size: f32, shaped: [*]ShapedGlyph, count: usize, om: *?[*]u8, ow: *c_int, oh: *c_int, ol: *c_int, ot: *c_int) c_int {
    defer c.free(@ptrCast(shaped));
    const praw = c.malloc(@max(count, 1) * @sizeOf(MaskPlacement)) orelse return abi.ERR_OOM;
    defer c.free(praw);
    const placements: [*]MaskPlacement = @ptrCast(@alignCast(praw));
    var placed: usize = 0;
    const var_hash = variationHash(spec);
    var pen: f32 = 0;
    const baseline = font_size * 0.8;
    var min_x: i32 = 0;
    var min_y: i32 = 0;
    var max_x: i32 = 0;
    var max_y: i32 = 0;
    var have_ink = false;
    var saw_nonspace = false;
    for (0..count) |i| {
        const g = shaped[i];
        if (g.codepoint == 9) {
            pen += measureShaped(" ", font_size, weight, spec) * 4.0;
            continue;
        }
        if (g.codepoint != 32 and g.codepoint != 160 and !isFormatCpR(g.codepoint)) saw_nonspace = true;
        if (g.glyph_id != 0 and g.codepoint != 32 and g.codepoint != 160 and !isFormatCpR(g.codepoint)) {
            var origin_x: i32 = 0;
            var origin_y: i32 = 0;
            const phase_x = phaseOf(pen + g.x_offset, &origin_x);
            const phase_y = phaseOf(baseline + g.y_offset, &origin_y);
            var glyph_size = font_size;
            if ((spec.flags & 0x72000) != 0 and font_chain != null and g.font_index >= 0) {
                if (if_font_chain_font(font_chain, @intCast(g.font_index))) |f| {
                    var gm: GlyphMetrics = undefined;
                    const upper_cp: u32 = if (g.codepoint >= 'a' and g.codepoint <= 'z') g.codepoint - 32 else 0;
                    const is_upper_glyph = upper_cp != 0 and g.glyph_id == if_font_glyph_id(f, upper_cp);
                    const have_gm = if_font_glyph_metrics(f, g.glyph_id, font_size, &gm) == 0;
                    const tall_small_cap = upper_cp != 0 and have_gm and gm.y_max > font_size * 0.65;
                    const caps_scale: f32 = if ((spec.flags & 0x60000) != 0) 0.7 else 0.8;
                    if (is_upper_glyph or tall_small_cap or (have_gm and gm.advance_x > 0 and g.x_advance < gm.advance_x * 0.9)) glyph_size = font_size * caps_scale;
                }
            }
            const entry = shapedBitmap(g.font_index, g.glyph_id, glyph_size, weight, style, phase_x, phase_y, spec.flags, var_hash);
            if ((entry.state & 2) != 0 and entry.pixels != null and entry.width > 0 and entry.height > 0) {
                const ox = origin_x + entry.left;
                const oy = origin_y - entry.top;
                placements[placed] = .{ .font_index = g.font_index, .glyph_id = g.glyph_id, .phase_x = phase_x, .phase_y = phase_y, .ox = ox, .oy = oy, .width = entry.width, .height = entry.height, .size = glyph_size };
                placed += 1;
                if (!have_ink) {
                    min_x = ox;
                    min_y = oy;
                    max_x = ox + entry.width;
                    max_y = oy + entry.height;
                    have_ink = true;
                } else {
                    min_x = @min(min_x, ox);
                    min_y = @min(min_y, oy);
                    max_x = @max(max_x, ox + entry.width);
                    max_y = @max(max_y, oy + entry.height);
                }
            }
        }
        pen += g.x_advance;
        if (g.codepoint == ' ') pen += spec.word;
        if (i + 1 < count and shaped[i + 1].cluster != g.cluster) pen += spec.letter;
    }
    if (!have_ink) {
        if (saw_nonspace) return abi.ERR_NOT_FOUND;
        const mraw = c.malloc(1) orelse return abi.ERR_OOM;
        const mask: [*]u8 = @ptrCast(mraw);
        mask[0] = 0;
        om.* = mask;
        ow.* = 1;
        oh.* = 1;
        ol.* = 0;
        ot.* = 0;
        return abi.OK;
    }
    const mask_w = max_x - min_x;
    const mask_h = max_y - min_y;
    if (mask_w <= 0 or mask_h <= 0 or mask_w > 16384 or mask_h > 16384) return abi.ERR_INVALID;
    const total = @as(usize, @intCast(mask_w)) * @as(usize, @intCast(mask_h));
    if (total > 64 * 1024 * 1024) return abi.ERR_INVALID;
    const mraw = c.malloc(total) orelse return abi.ERR_OOM;
    const mask: [*]u8 = @ptrCast(mraw);
    _ = c.memset(mask, 0, total);
    for (0..placed) |i| {
        const p = placements[i];
        const entry = shapedBitmap(p.font_index, p.glyph_id, if (p.size > 0) p.size else font_size, weight, style, p.phase_x, p.phase_y, spec.flags, var_hash);
        if ((entry.state & 2) == 0 or entry.pixels == null) continue;
        const src = entry.pixels.?;
        var row: i32 = 0;
        while (row < entry.height and row < p.height) : (row += 1) {
            const dy = p.oy + row - min_y;
            if (dy < 0 or dy >= mask_h) continue;
            var col: i32 = 0;
            while (col < entry.width and col < p.width) : (col += 1) {
                const dx = p.ox + col - min_x;
                if (dx < 0 or dx >= mask_w) continue;
                var a: u32 = 0;
                if ((entry.state & 4) != 0) {
                    a = src[@as(usize, @intCast(row * shapedEntryStride(entry) + col * 4 + 3))];
                } else {
                    const cov: u32 = src[@as(usize, @intCast(row * shapedEntryStride(entry) + col))];
                    if (cov == 0) continue;
                    a = textCoverageAlpha(cov, 255);
                }
                if (a == 0) continue;
                const idx = @as(usize, @intCast(dy)) * @as(usize, @intCast(mask_w)) + @as(usize, @intCast(dx));
                const dst: u32 = mask[idx];
                mask[idx] = @intCast(@min(a + div255(dst * (255 - a)), 255));
            }
        }
    }
    om.* = mask;
    ow.* = mask_w;
    oh.* = mask_h;
    ol.* = min_x;
    ot.* = min_y;
    return abi.OK;
}
export fn if_render_ruby_layout(families_css: ?[*:0]const u8, weight: c_int, style: c_int, stretch_percent: f32, base_text: ?[*:0]const u8, ruby_text: ?[*:0]const u8, font_size: f32, align_mode: c_int, position: c_int, vertical: bool, allow_overhang: bool, out: ?*RubyLayout) callconv(.c) c_int {
    const base = base_text orelse return abi.ERR_INVALID;
    const ruby = ruby_text orelse return abi.ERR_INVALID;
    if (!(font_size > 0) or font_size > 4096) return abi.ERR_INVALID;
    if (c.strlen(base) > 65536 or c.strlen(ruby) > 65536) return abi.ERR_INVALID;
    const spec = FontSpec{ .families = families_css, .style = style, .stretch = stretch_percent };
    const ruby_size = font_size * 0.5;
    var base_inline: f32 = undefined;
    var ruby_inline: f32 = undefined;
    if (vertical) {
        ensureFonts();
        var h: f32 = 0;
        var count: usize = 0;
        if (if_text_shape_vertical_css(font_chain, effectiveFamilies(spec), weight, style, stretch_percent, base, c.strlen(base), font_size, null, 0, &count, &h) != 0) return abi.ERR_NOT_FOUND;
        base_inline = h;
        if (if_text_shape_vertical_css(font_chain, effectiveFamilies(spec), weight, style, stretch_percent, ruby, c.strlen(ruby), ruby_size, null, 0, &count, &h) != 0) return abi.ERR_NOT_FOUND;
        ruby_inline = h;
    } else {
        base_inline = measureShaped(base, font_size, weight, spec);
        ruby_inline = measureShaped(ruby, ruby_size, weight, spec);
    }
    var clusters: usize = 0;
    _ = if_text_grapheme_starts(ruby, c.strlen(ruby), null, 0, &clusters);
    if (clusters > 65536) return abi.ERR_INVALID;
    return if_text_ruby_layout(base_inline, font_size, ruby_inline, @intCast(clusters), align_mode, position, vertical, ruby_size, allow_overhang, out);
}
const ImageEntry = struct { url: ?[*:0]u8 = null, pixels: ?[*]u8 = null, width: c_int = 0, height: c_int = 0, last_use: u64 = 0, dead: bool = false, url_len: usize = 0 };
var image_registry: ?[*]ImageEntry = null;
var image_registry_len: usize = 0;
var image_registry_cap: usize = 0;
var image_registry_bytes: usize = 0;
var image_registry_budget: usize = 24 * 1024 * 1024;
export fn if_image_registry_set_budget(bytes: usize) callconv(.c) usize {
    image_registry_budget = if (bytes < 1024 * 1024) 1024 * 1024 else if (bytes > 512 * 1024 * 1024) 512 * 1024 * 1024 else bytes;
    if (render_rasterizing) {
        registry_trim_pending = true;
    } else {
        _ = if_image_registry_trim(image_registry_budget);
    }
    return image_registry_budget;
}
var image_index: [8192]i32 = @splat(-1);
var image_use_tick: u64 = 0;
fn imageTouch(entry: *ImageEntry) void {
    image_use_tick +%= 1;
    entry.last_use = image_use_tick;
}
fn imageUrlLen(url: [*:0]const u8) ?usize {
    var n: usize = 0;
    while (n <= 8 * 1024 * 1024) : (n += 1) {
        if (url[n] == 0) return n;
    }
    return null;
}
fn imageUrlHash(url: [*:0]const u8) usize {
    var hash: usize = 1469598103934665603;
    const len = imageUrlLen(url) orelse return 0;
    hash ^= len;
    hash *%= 1099511628211;
    const head = @min(len, 4096);
    for (0..head) |i| {
        hash ^= url[i];
        hash *%= 1099511628211;
    }
    if (len > 4096) {
        const tail_start = len - 4096;
        for (tail_start..len) |i| {
            hash ^= url[i];
            hash *%= 1099511628211;
        }
    }
    return hash & 8191;
}
fn imageIndexRebuild() void {
    image_index = @splat(-1);
    const items = image_registry orelse return;
    for (0..image_registry_len) |i| {
        const url = items[i].url orelse continue;
        var slot = imageUrlHash(url);
        var probes: usize = 0;
        while (image_index[slot] >= 0 and probes < 8192) : (probes += 1) slot = (slot + 1) & 8191;
        if (probes < 8192) image_index[slot] = @intCast(i);
    }
}
fn imageIndexInsert(i: usize) void {
    const items = image_registry orelse return;
    const url = items[i].url orelse return;
    var slot = imageUrlHash(url);
    var probes: usize = 0;
    while (image_index[slot] >= 0 and probes < 8192) : (probes += 1) slot = (slot + 1) & 8191;
    if (probes < 8192) image_index[slot] = @intCast(i);
}
fn imageEntryBytes(e: *const ImageEntry) usize {
    const px = @as(usize, @intCast(@max(e.width, 0))) * @as(usize, @intCast(@max(e.height, 0))) * 4;
    return px + (if (e.url != null) e.url_len + 1 else 0);
}
fn imageRegistryCompact() void {
    const items = image_registry orelse return;
    var write: usize = 0;
    for (0..image_registry_len) |i| {
        if (items[i].dead) {
            image_registry_bytes -= @min(image_registry_bytes, imageEntryBytes(&items[i]));
            c.free(@ptrCast(items[i].url));
            c.free(@ptrCast(items[i].pixels));
        } else {
            if (write != i) items[write] = items[i];
            write += 1;
        }
    }
    image_registry_len = write;
    imageIndexRebuild();
}
fn imageRegistryEvictLruTarget(need: usize, protect: ?usize, max_len: usize, target_bytes: usize) void {
    const items = image_registry orelse return;
    if (image_registry_len <= max_len and image_registry_bytes + need <= target_bytes) return;
    const order_raw = c.malloc(@max(image_registry_len, 1) * @sizeOf(u32)) orelse return;
    defer c.free(order_raw);
    const tmp_raw = c.malloc(@max(image_registry_len, 1) * @sizeOf(u32)) orelse return;
    defer c.free(tmp_raw);
    const order: [*]u32 = @ptrCast(@alignCast(order_raw));
    const tmp: [*]u32 = @ptrCast(@alignCast(tmp_raw));
    var count: usize = 0;
    for (0..image_registry_len) |i| {
        if (items[i].dead) continue;
        if (protect != null and protect.? == i) continue;
        order[count] = @intCast(i);
        count += 1;
    }
    var width: usize = 1;
    while (width < count) : (width *= 2) {
        var lo: usize = 0;
        while (lo < count) : (lo += width * 2) {
            const mid = @min(lo + width, count);
            const hi = @min(lo + width * 2, count);
            var a = lo;
            var b = mid;
            var k = lo;
            while (a < mid and b < hi) {
                if (items[order[b]].last_use < items[order[a]].last_use) {
                    tmp[k] = order[b];
                    b += 1;
                } else {
                    tmp[k] = order[a];
                    a += 1;
                }
                k += 1;
            }
            while (a < mid) : (a += 1) {
                tmp[k] = order[a];
                k += 1;
            }
            while (b < hi) : (b += 1) {
                tmp[k] = order[b];
                k += 1;
            }
            for (lo..hi) |i| order[i] = tmp[i];
        }
    }
    var alive = image_registry_len;
    var bytes = image_registry_bytes;
    var marked = false;
    for (0..count) |oi| {
        if (alive <= max_len and bytes + need <= target_bytes) break;
        const v = order[oi];
        items[v].dead = true;
        marked = true;
        alive -= 1;
        bytes -= @min(bytes, imageEntryBytes(&items[v]));
    }
    if (marked) imageRegistryCompact();
}
fn imageRegistryEvictLru(need: usize, protect: ?usize, max_len: usize) void {
    imageRegistryEvictLruTarget(need, protect, max_len, image_registry_budget);
}
export fn if_image_register(url: ?[*:0]const u8, rgba: ?[*]const u8, width: c_int, height: c_int) callconv(.c) c_int {
    if (render_rasterizing) return abi.ERR_INVALID;
    const u = url orelse return abi.ERR_INVALID;
    const px = rgba orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    const url_len_in = imageUrlLen(u) orelse return abi.ERR_INVALID;
    if (url_len_in == 0 or url_len_in > 8 * 1024 * 1024) return abi.ERR_INVALID;
    const total_new = @as(usize, @intCast(width)) * @as(usize, @intCast(height)) * 4 + url_len_in + 1;
    if (total_new > image_registry_budget) return abi.ERR_OOM;
    const px_bytes = @as(usize, @intCast(width)) * @as(usize, @intCast(height)) * 4;
    if (findImageIdx(u)) |i| {
        const items = image_registry orelse return abi.ERR_OOM;
        const raw = c.malloc(px_bytes) orelse return abi.ERR_OOM;
        _ = c.memcpy(raw, px, px_bytes);
        const old_total = imageEntryBytes(&items[i]);
        image_registry_bytes -= @min(image_registry_bytes, old_total);
        c.free(@ptrCast(items[i].pixels));
        items[i].pixels = @ptrCast(raw);
        items[i].width = width;
        items[i].height = height;
        image_registry_bytes += total_new;
        imageTouch(&items[i]);
        if (image_registry_bytes > image_registry_budget) {
            imageRegistryEvictLru(0, i, image_registry_len);
        }
        return abi.OK;
    }
    if (image_registry_len == image_registry_cap) {
        const ncap = if (image_registry_cap != 0) image_registry_cap * 2 else 32;
        const raw = c.realloc(@ptrCast(image_registry), ncap * @sizeOf(ImageEntry)) orelse return abi.ERR_OOM;
        image_registry = @ptrCast(@alignCast(raw));
        image_registry_cap = ncap;
    }
    const raw = c.malloc(px_bytes) orelse return abi.ERR_OOM;
    _ = c.memcpy(raw, px, px_bytes);
    const url_raw = c.malloc(url_len_in + 1) orelse {
        c.free(raw);
        return abi.ERR_OOM;
    };
    _ = c.memcpy(url_raw, u, url_len_in + 1);
    imageRegistryEvictLru(total_new, null, 4095);
    if (image_registry_len >= 4096) {
        c.free(raw);
        c.free(url_raw);
        return abi.ERR_OOM;
    }
    const items = image_registry orelse {
        c.free(raw);
        c.free(url_raw);
        return abi.ERR_OOM;
    };
    items[image_registry_len] = .{ .url = @ptrCast(url_raw), .pixels = @ptrCast(raw), .width = width, .height = height, .url_len = url_len_in };
    imageTouch(&items[image_registry_len]);
    image_registry_len += 1;
    image_registry_bytes += total_new;
    imageIndexInsert(image_registry_len - 1);
    return abi.OK;
}
fn findImageIdx(url: [*:0]const u8) ?usize {
    const url_len = imageUrlLen(url) orelse return null;
    const items = image_registry orelse return null;
    var slot = imageUrlHash(url);
    var probes: usize = 0;
    while (probes < 8192) : (probes += 1) {
        const idx = image_index[slot];
        if (idx < 0) return null;
        if (@as(usize, @intCast(idx)) < image_registry_len) {
            const e = &items[@intCast(idx)];
            if (!e.dead and e.url != null and e.url_len == url_len and c.memcmp(e.url.?, url, url_len) == 0) return @intCast(idx);
        }
        slot = (slot + 1) & 8191;
    }
    return null;
}
fn findImage(url: [*:0]const u8) ?*ImageEntry {
    const idx = findImageIdx(url) orelse return null;
    const items = image_registry orelse return null;
    const entry = &items[idx];
    imageTouch(entry);
    return entry;
}
export fn if_image_natural_size(url: ?[*:0]const u8, out_w: ?*c_int, out_h: ?*c_int) callconv(.c) bool {
    const u = url orelse return false;
    const entry = findImage(u) orelse return false;
    if (out_w) |w| w.* = entry.width;
    if (out_h) |h| h.* = entry.height;
    return true;
}
export fn if_image_registry_clear() callconv(.c) void {
    if (render_rasterizing) {
        image_registry_clear_pending = true;
        return;
    }
    if (image_registry) |items| {
        for (0..image_registry_len) |i| {
            c.free(@ptrCast(items[i].url));
            c.free(@ptrCast(items[i].pixels));
        }
    }
    image_registry_len = 0;
    image_registry_bytes = 0;
    image_index = @splat(-1);
    if (image_registry_cap > 256) {
        c.free(@ptrCast(image_registry));
        image_registry = null;
        image_registry_cap = 0;
    }
}
export fn if_image_registry_trim(max_bytes: usize) callconv(.c) usize {
    if (render_rasterizing) {
        registry_trim_pending = true;
        return image_registry_bytes;
    }
    if (image_registry_bytes > max_bytes) {
        imageRegistryEvictLruTarget(0, null, image_registry_len, max_bytes);
    }
    if (image_registry_cap > 1024 and image_registry_len * 4 < image_registry_cap) {
        const ncap = @max(image_registry_len * 2, 32);
        if (c.realloc(@ptrCast(image_registry), ncap * @sizeOf(ImageEntry))) |raw| {
            image_registry = @ptrCast(@alignCast(raw));
            image_registry_cap = ncap;
        }
    }
    return image_registry_bytes;
}
fn drawImageItem(fb: *abi.Framebuffer, it: *const abi.DrawItem, y: f32) void {
    const url = it.image_url orelse return;
    const entry = findImage(url) orelse return;
    const src = entry.pixels orelse return;
    if (!(it.w > 0) or !(it.h > 0) or !(it.x > -1.0e6 and it.x < 1.0e6) or !(y > -1.0e6 and y < 1.0e6) or it.w > 1.0e6 or it.h > 1.0e6) return;
    const x0: i32 = @intFromFloat(@floor(it.x));
    const y0: i32 = @intFromFloat(@floor(y));
    const dst_w: i32 = @as(i32, @intFromFloat(@ceil(it.x + it.w))) - x0;
    const dst_h: i32 = @as(i32, @intFromFloat(@ceil(y + it.h))) - y0;
    if (dst_w <= 0 or dst_h <= 0) return;
    const opacity_a = it.color & 0xFF;
    var crop_x: f32 = 0;
    var crop_y: f32 = 0;
    var crop_w: f32 = 1;
    var crop_h: f32 = 1;
    if (it.text) |crop_text| {
        var vals: [4]f32 = .{ 0, 0, 1, 1 };
        var q: [*]const u8 = crop_text;
        for (0..4) |i| {
            var end: [*]u8 = @constCast(q);
            vals[i] = @floatCast(c.strtod(@ptrCast(q), &end));
            q = end;
            if (q[0] == ',') q += 1;
        }
        if (vals[0] > -2 and vals[0] < 2 and vals[1] > -2 and vals[1] < 2 and vals[2] > 0 and vals[2] <= 1 and vals[3] > 0 and vals[3] <= 1) {
            crop_x = vals[0];
            crop_y = vals[1];
            crop_w = vals[2];
            crop_h = vals[3];
        }
    }
    const sw: f32 = @floatFromInt(entry.width);
    const sh: f32 = @floatFromInt(entry.height);
    if (it.radius <= 0.5 and crop_x == 0 and crop_y == 0 and crop_w == 1 and crop_h == 1 and it.x == @floor(it.x) and y == @floor(y) and it.w == sw and it.h == sh) {
        var fy2: i32 = @max(y0, -render_off_y);
        const fy2_end: i32 = @min(y0 + entry.height, fb.height - render_off_y);
        const fx2_start: i32 = @max(x0, -render_off_x);
        const fx2_end: i32 = @min(x0 + entry.width, fb.width - render_off_x);
        while (fy2 < fy2_end) : (fy2 += 1) {
            var fx2 = fx2_start;
            while (fx2 < fx2_end) : (fx2 += 1) {
                const off = (@as(usize, @intCast(fy2 - y0)) * @as(usize, @intCast(entry.width)) + @as(usize, @intCast(fx2 - x0))) * 4;
                const sa: f32 = @floatFromInt(src[off + 3]);
                if (sa <= 0) continue;
                const a: u32 = @intFromFloat(@min(255, sa + 0.5) * @as(f32, @floatFromInt(opacity_a)) / 255.0);
                if (a == 0) continue;
                blendPixel(fb, fx2, fy2, (@as(u32, src[off]) << 24) | (@as(u32, src[off + 1]) << 16) | (@as(u32, src[off + 2]) << 8) | a);
            }
        }
        return;
    }
    var dy: i32 = @max(0, -render_off_y - y0);
    const dy_end: i32 = @min(dst_h, fb.height - render_off_y - y0);
    while (dy < dy_end) : (dy += 1) {
        const fy = y0 + dy;
        var src_y = (crop_y + ((@as(f32, @floatFromInt(fy)) + 0.5 - y) / it.h) * crop_h) * sh - 0.5;
        if (src_y < 0) src_y = 0;
        if (src_y > sh - 1) src_y = sh - 1;
        const sy0: usize = @intFromFloat(src_y);
        const sy1: usize = if (sy0 + 1 < entry.height) sy0 + 1 else sy0;
        const ty = src_y - @as(f32, @floatFromInt(sy0));
        var dx: i32 = @max(0, -render_off_x - x0);
        const dx_end: i32 = @min(dst_w, fb.width - render_off_x - x0);
        while (dx < dx_end) : (dx += 1) {
            const fx = x0 + dx;
            const cov = if (it.radius <= 0.5 and @as(f32, @floatFromInt(fx)) >= it.x and @as(f32, @floatFromInt(fx)) + 1 <= it.x + it.w and @as(f32, @floatFromInt(fy)) >= y and @as(f32, @floatFromInt(fy)) + 1 <= y + it.h) @as(f32, 1) else roundedRectCoverage(fx, fy, it.x, y, it.w, it.h, it.radius);
            if (cov <= 0) continue;
            var src_x = (crop_x + ((@as(f32, @floatFromInt(fx)) + 0.5 - it.x) / it.w) * crop_w) * sw - 0.5;
            if (src_x < 0) src_x = 0;
            if (src_x > sw - 1) src_x = sw - 1;
            const sx0: usize = @intFromFloat(src_x);
            const sx1: usize = if (sx0 + 1 < entry.width) sx0 + 1 else sx0;
            const tx = src_x - @as(f32, @floatFromInt(sx0));
            var acc: [4]f32 = .{ 0, 0, 0, 0 };
            const corners = [4][2]usize{ .{ sx0, sy0 }, .{ sx1, sy0 }, .{ sx0, sy1 }, .{ sx1, sy1 } };
            const weights = [4]f32{ (1 - tx) * (1 - ty), tx * (1 - ty), (1 - tx) * ty, tx * ty };
            for (0..4) |k| {
                const off = (corners[k][1] * @as(usize, @intCast(entry.width)) + corners[k][0]) * 4;
                const a: f32 = @floatFromInt(src[off + 3]);
                acc[0] += @as(f32, @floatFromInt(src[off])) * a * weights[k];
                acc[1] += @as(f32, @floatFromInt(src[off + 1])) * a * weights[k];
                acc[2] += @as(f32, @floatFromInt(src[off + 2])) * a * weights[k];
                acc[3] += a * weights[k];
            }
            if (acc[3] <= 0) continue;
            const r: u32 = @intFromFloat(@min(255, acc[0] / acc[3] + 0.5));
            const g: u32 = @intFromFloat(@min(255, acc[1] / acc[3] + 0.5));
            const b: u32 = @intFromFloat(@min(255, acc[2] / acc[3] + 0.5));
            const a: u32 = @intFromFloat(@min(255, acc[3] + 0.5) * cov * @as(f32, @floatFromInt(opacity_a)) / 255.0);
            if (a == 0) continue;
            blendPixel(fb, fx, fy, (r << 24) | (g << 16) | (b << 8) | a);
        }
    }
}
export fn if_text_width(text: ?[*:0]const u8, font_size: f32) callconv(.c) f32 {
    const t = text orelse return 0;
    return measureWithTabs(t, font_size, 400, .{});
}
export fn if_text_width_weight(text: ?[*:0]const u8, font_size: f32, weight: c_int) callconv(.c) f32 {
    const t = text orelse return 0;
    return measureWithTabs(t, font_size, weight, .{});
}
export fn if_framebuffer_new(fb: ?*abi.Framebuffer, width: c_int, height: c_int, clear_rgba: u32) callconv(.c) c_int {
    if (render_rasterizing) return abi.ERR_INVALID;
    const f = fb orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    const total = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    if (total > 32 * 1024 * 1024) return abi.ERR_INVALID;
    if (f.pixels != null and f.width == width and f.height == height) {
        @memset(f.pixels.?[0..total], clear_rgba);
        return abi.OK;
    }
    const raw = c.malloc(total * @sizeOf(u32)) orelse return abi.ERR_OOM;
    const pixels: [*]u32 = @ptrCast(@alignCast(raw));
    c.free(@ptrCast(f.pixels));
    f.width = width;
    f.height = height;
    f.pixels = pixels;
    @memset(pixels[0..total], clear_rgba);
    return abi.OK;
}
export fn if_framebuffer_free(fb: ?*abi.Framebuffer) callconv(.c) void {
    if (render_rasterizing) return;
    const f = fb orelse return;
    c.free(@ptrCast(f.pixels));
    f.pixels = null;
    f.width = 0;
    f.height = 0;
}
const ClipEntry = struct {
    x: f32 = 0,
    y: f32 = 0,
    w: f32 = 0,
    h: f32 = 0,
    radius: f32 = 0,
    font_size: f32 = 16,
    shape: c_int = 0,
    params: [8]f32 = @splat(0),
    even_odd: bool = false,
    has_enc: bool = false,
    enc: AffineEnc = .{ .m = .{ 1, 0, 0, 0, 1, 0, 0, 0, 1 }, .ox = 0, .oy = 0, .ow = 0, .oh = 0 },
    pts: [8192]f32 = @splat(0),
    npts: usize = 0,
    starts: [256]usize = @splat(0),
    nstarts: usize = 0,
    bbox: [4]f32 = .{ 0, 0, 0, 0 },
    has_bbox: bool = false,
    cross_x: [512]f32 = @splat(0),
    cross_dir: [512]i8 = @splat(0),
    cross_wind: [512]i32 = @splat(0),
    cross_n: usize = 0,
    cross_y: f32 = 1.0e30,
    cross_overflow: bool = false,
};
var clip_stack: [64]ClipEntry = @splat(.{});
var clip_len: usize = 0;
var clip_overflow: usize = 0;
const ClipOverflowState = struct { rect: [4]f32 = .{ 0, 0, 0, 0 }, valid: bool = false, blocked: usize = 0 };
var clip_overflow_state: ClipOverflowState = .{};
var clip_overflow_saved: ?[*]ClipOverflowState = null;
var clip_overflow_saved_cap: usize = 0;
var clip_overflow_budget_bytes: usize = 0;
var clip_overflow_extra: usize = 0;
var clip_overflow_base: usize = 0;
fn clipOverflowEnsure(need: usize) bool {
    if (need <= clip_overflow_saved_cap) return clip_overflow_saved != null;
    if (need > 16384) return false;
    var ncap: usize = if (clip_overflow_saved_cap == 0) 1024 else clip_overflow_saved_cap;
    while (ncap < need) ncap *= 2;
    const delta = (ncap - clip_overflow_saved_cap) * @sizeOf(ClipOverflowState);
    if (!renderBudgetAcquire(delta)) return false;
    const raw = c.realloc(@ptrCast(clip_overflow_saved), ncap * @sizeOf(ClipOverflowState)) orelse {
        renderBudgetRelease(delta);
        return false;
    };
    clip_overflow_budget_bytes += delta;
    clip_overflow_saved = @ptrCast(@alignCast(raw));
    clip_overflow_saved_cap = ncap;
    return true;
}
fn clipOverflowPush(it: *const abi.DrawItem) void {
    if (!clipOverflowEnsure(clip_overflow_base + clip_overflow + 1)) {
        clip_overflow_extra += 1;
        clip_overflow += 1;
        return;
    }
    (clip_overflow_saved orelse unreachable)[clip_overflow_base + clip_overflow] = clip_overflow_state;
    clip_overflow += 1;
    const plain = it.w >= 0 and it.h >= 0 and it.text == null and it.radius <= 0.5 and affineEncFor(it) == null and it.x == it.x and it.y == it.y and it.w == it.w and it.h == it.h and @abs(it.x) < 1.0e7 and @abs(it.y) < 1.0e7 and @abs(it.w) < 1.0e7 and @abs(it.h) < 1.0e7;
    if (!plain) {
        clip_overflow_state.blocked += 1;
        return;
    }
    if (!clip_overflow_state.valid) {
        clip_overflow_state.rect = .{ it.x, it.y, it.x + it.w, it.y + it.h };
        clip_overflow_state.valid = true;
        return;
    }
    const r = &clip_overflow_state.rect;
    r[0] = @max(r[0], it.x);
    r[1] = @max(r[1], it.y);
    r[2] = @min(r[2], it.x + it.w);
    r[3] = @min(r[3], it.y + it.h);
}
fn clipOverflowPop() void {
    if (clip_overflow == 0) return;
    clip_overflow -= 1;
    if (clip_overflow_extra > 0) {
        clip_overflow_extra -= 1;
        return;
    }
    if (clip_overflow_saved) |saved| {
        if (clip_overflow_base + clip_overflow < clip_overflow_saved_cap) {
            clip_overflow_state = saved[clip_overflow_base + clip_overflow];
            return;
        }
    }
    clip_overflow_state = .{ .blocked = 1 };
}
var render_off_x: i32 = 0;
var render_off_y: i32 = 0;
var render_scroll: f32 = 0;
var render_group_depth: i32 = 0;
var render_nest_depth: i32 = 0;
var render_dest_gamut: c_int = 0;
var render_live_bytes: usize = 0;
var render_budget_bytes: usize = 128 * 1024 * 1024;
var render_profile_budget: usize = 128 * 1024 * 1024;
var render_fb_budget: usize = 0;
fn applyRenderBudget() usize {
    var v = render_profile_budget;
    if (render_fb_budget != 0) v = @min(v, render_fb_budget);
    render_budget_bytes = if (v < 256 * 1024) 256 * 1024 else if (v > 1024 * 1024 * 1024) 1024 * 1024 * 1024 else v;
    return render_budget_bytes;
}
export fn if_render_set_budget_bytes(bytes: usize) callconv(.c) usize {
    render_profile_budget = if (bytes < 256 * 1024) 256 * 1024 else if (bytes > 1024 * 1024 * 1024) 1024 * 1024 * 1024 else bytes;
    render_fb_budget = 0;
    return applyRenderBudget();
}
export fn if_render_budget_bytes() callconv(.c) usize {
    return render_budget_bytes;
}
export fn if_render_set_budget_for_framebuffer(width: c_int, height: c_int) callconv(.c) usize {
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return render_budget_bytes;
    const pixels = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    if (pixels > 32 * 1024 * 1024) return render_budget_bytes;
    const want = pixels * @sizeOf(u32) * 8;
    render_fb_budget = if (want < 8 * 1024 * 1024) 8 * 1024 * 1024 else if (want > 128 * 1024 * 1024) 128 * 1024 * 1024 else want;
    return applyRenderBudget();
}
var render_clip_snapshot_bytes: usize = 0;
var render_rasterizing: bool = false;
var pending_memory_profile: c_int = -1;
var registry_trim_pending: bool = false;
var font_budget_pending: bool = false;
var font_cache_clear_pending: bool = false;
var webfont_clear_pending: bool = false;
var image_registry_clear_pending: bool = false;
fn renderBudgetAcquire(bytes: usize) bool {
    if (bytes > render_budget_bytes or render_live_bytes > render_budget_bytes - bytes) return false;
    render_live_bytes += bytes;
    return true;
}
fn renderBudgetRelease(bytes: usize) void {
    render_live_bytes -= @min(render_live_bytes, bytes);
}
fn shapeLength(tok: [*]const u8, n: usize, basis: f32, font_size: f32, out: *f32) bool {
    var buf: [96]u8 = undefined;
    var m = n;
    if (m >= buf.len) m = buf.len - 1;
    _ = c.memcpy(&buf, tok, m);
    buf[m] = 0;
    var end: [*]u8 = @ptrCast(&buf);
    const v = c.strtod(@ptrCast(&buf), &end);
    if (@intFromPtr(end) == @intFromPtr(&buf)) return false;
    if (!(v > -1.0e15 and v < 1.0e15)) return false;
    var mult: f64 = currentRenderScale();
    if (end[0] == '%') {
        mult = basis / 100.0;
    } else if (c.strcasecmp(@ptrCast(end), "em") == 0) {
        mult = font_size;
    } else if (c.strcasecmp(@ptrCast(end), "rem") == 0) {
        mult = 16;
    } else if (end[0] != 0 and c.strcasecmp(@ptrCast(end), "px") != 0) return false;
    const result: f32 = @floatCast(v * mult);
    if (!(result > -1.0e7 and result < 1.0e7)) return false;
    out.* = result;
    return true;
}
fn shapeTokens(text: [*:0]const u8, toks: *[512][2]usize) usize {
    var n: usize = 0;
    var i: usize = 0;
    while (text[i] != 0 and n < 512) {
        while (text[i] == ' ' or text[i] == ',' or text[i] == '\t' or text[i] == '\n' or text[i] == '(' or text[i] == ')') i += 1;
        if (text[i] == 0) break;
        const start = i;
        while (text[i] != 0 and text[i] != ' ' and text[i] != ',' and text[i] != '\t' and text[i] != '(' and text[i] != ')') i += 1;
        toks[n] = .{ start, i - start };
        n += 1;
    }
    return n;
}
fn tokEq(text: [*:0]const u8, tok: [2]usize, word: [*:0]const u8) bool {
    const wl = c.strlen(word);
    return tok[1] == wl and c.strncasecmp(@ptrCast(text + tok[0]), word, wl) == 0;
}
fn parseClipShape(entry: *ClipEntry, text_in: [*:0]const u8) void {
    var text = text_in;
    var len: usize = 0;
    while (len < 32768 and text[len] != 0) len += 1;
    var i: usize = 0;
    while (i + 2 < len) : (i += 1) {
        if (text[i] == ';' and text[i + 1] == 'A' and text[i + 2] == ' ') {
            len = i;
            break;
        }
    }
    var buf: [32768]u8 = undefined;
    var bn = len;
    if (bn >= buf.len) bn = buf.len - 1;
    _ = c.memcpy(&buf, text, bn);
    buf[bn] = 0;
    text = @ptrCast(&buf);
    if ((c.strncasecmp(@ptrCast(text), "poly ", 5) == 0) or (c.strncasecmp(@ptrCast(text), "polye ", 6) == 0)) {
        entry.shape = 1;
        entry.even_odd = text[4] == 'e';
        var p: [*]const u8 = text + 4;
        if (entry.even_odd) p += 1;
        var start_idx: usize = 0;
        entry.starts[0] = 0;
        entry.nstarts = 1;
        while (p[0] != 0) {
            while (p[0] == ' ' or p[0] == '\t') p += 1;
            if (p[0] == '|') {
                p += 1;
                clipAddStart(entry);
                continue;
            }
            if (p[0] == 0) break;
            var end: [*]u8 = @constCast(p);
            const vx = c.strtod(@ptrCast(p), &end);
            if (@intFromPtr(end) == @intFromPtr(p)) break;
            if (!(vx > -1.0e7 and vx < 1.0e7)) break;
            p = end;
            if (p[0] == ',') p += 1;
            end = @constCast(p);
            const vy = c.strtod(@ptrCast(p), &end);
            if (@intFromPtr(end) == @intFromPtr(p)) break;
            if (!(vy > -1.0e7 and vy < 1.0e7)) break;
            p = end;
            if (entry.npts < 4096) {
                entry.pts[entry.npts * 2] = @floatCast(vx);
                entry.pts[entry.npts * 2 + 1] = @floatCast(vy);
                entry.npts += 1;
            }
            _ = &start_idx;
        }
        return;
    }
    var toks: [512][2]usize = undefined;
    const nt = shapeTokens(text, &toks);
    if (nt == 0) return;
    const w = if (entry.has_enc) entry.enc.ow else entry.w;
    const h = if (entry.has_enc) entry.enc.oh else entry.h;
    if (tokEq(text, toks[0], "inset") or tokEq(text, toks[0], "rect")) {
        const is_rect = tokEq(text, toks[0], "rect");
        var vals: [4]f32 = .{ 0, 0, 0, 0 };
        var nv: usize = 0;
        var radius: f32 = 0;
        var ti: usize = 1;
        while (ti < nt) : (ti += 1) {
            if (tokEq(text, toks[ti], "round")) {
                if (ti + 1 < nt) _ = shapeLength(text + toks[ti + 1][0], toks[ti + 1][1], w, entry.font_size, &radius);
                break;
            }
            if (nv < 4) {
                const basis = if (nv == 0 or nv == 2) h else w;
                if (shapeLength(text + toks[ti][0], toks[ti][1], basis, entry.font_size, &vals[nv])) nv += 1;
            }
        }
        if (nv == 1) {
            vals = .{ vals[0], vals[0], vals[0], vals[0] };
        } else if (nv == 2) {
            vals = .{ vals[0], vals[1], vals[0], vals[1] };
        } else if (nv == 3) {
            vals = .{ vals[0], vals[1], vals[2], vals[1] };
        }
        entry.shape = if (is_rect) 6 else 2;
        entry.params = .{ vals[0], vals[1], vals[2], vals[3], radius, 0, 0, 0 };
        return;
    }
    if (tokEq(text, toks[0], "xywh")) {
        var vals: [4]f32 = .{ 0, 0, 0, 0 };
        var nv: usize = 0;
        var radius: f32 = 0;
        var ti: usize = 1;
        while (ti < nt) : (ti += 1) {
            if (tokEq(text, toks[ti], "round")) {
                if (ti + 1 < nt) _ = shapeLength(text + toks[ti + 1][0], toks[ti + 1][1], w, entry.font_size, &radius);
                break;
            }
            if (nv < 4) {
                const basis = if (nv == 0 or nv == 2) w else h;
                if (shapeLength(text + toks[ti][0], toks[ti][1], basis, entry.font_size, &vals[nv])) nv += 1;
            }
        }
        entry.shape = 7;
        entry.params = .{ vals[0], vals[1], vals[2], vals[3], radius, 0, 0, 0 };
        return;
    }
    if (tokEq(text, toks[0], "circle") or tokEq(text, toks[0], "ellipse")) {
        const is_circle = tokEq(text, toks[0], "circle");
        var rx: f32 = @min(w, h) / 2;
        var ry: f32 = rx;
        var cx: f32 = w / 2;
        var cy: f32 = h / 2;
        var ti: usize = 1;
        var radii: [2]f32 = .{ -1, -1 };
        var nr: usize = 0;
        while (ti < nt and !tokEq(text, toks[ti], "at")) : (ti += 1) {
            if (tokEq(text, toks[ti], "closest-side")) {
                radii[nr] = -2;
                nr += 1;
            } else if (tokEq(text, toks[ti], "farthest-side")) {
                radii[nr] = -3;
                nr += 1;
            } else if (nr < 2) {
                const basis = if (is_circle) @sqrt(w * w + h * h) / 1.41421356 else if (nr == 0) w else h;
                if (shapeLength(text + toks[ti][0], toks[ti][1], basis, entry.font_size, &radii[nr])) nr += 1;
            }
            if (nr >= 2) break;
        }
        if (ti < nt and tokEq(text, toks[ti], "at")) {
            ti += 1;
            var have_x = false;
            var have_y = false;
            while (ti < nt) : (ti += 1) {
                if (tokEq(text, toks[ti], "left")) {
                    cx = 0;
                    have_x = true;
                } else if (tokEq(text, toks[ti], "right")) {
                    cx = w;
                    have_x = true;
                } else if (tokEq(text, toks[ti], "top")) {
                    cy = 0;
                    have_y = true;
                } else if (tokEq(text, toks[ti], "bottom")) {
                    cy = h;
                    have_y = true;
                } else if (tokEq(text, toks[ti], "center")) {
                    if (!have_x) {
                        cx = w / 2;
                        have_x = true;
                    } else if (!have_y) {
                        cy = h / 2;
                        have_y = true;
                    }
                } else {
                    var v: f32 = 0;
                    if (!have_x) {
                        if (shapeLength(text + toks[ti][0], toks[ti][1], w, entry.font_size, &v)) cx = v;
                        have_x = true;
                    } else if (!have_y) {
                        if (shapeLength(text + toks[ti][0], toks[ti][1], h, entry.font_size, &v)) cy = v;
                        have_y = true;
                    }
                }
            }
        }
        const closest_x = @min(cx, w - cx);
        const closest_y = @min(cy, h - cy);
        const farthest_x = @max(cx, w - cx);
        const farthest_y = @max(cy, h - cy);
        if (is_circle) {
            if (nr >= 1) {
                if (radii[0] == -2) rx = @min(closest_x, closest_y) else if (radii[0] == -3) rx = @max(farthest_x, farthest_y) else if (radii[0] >= 0) rx = radii[0];
            } else rx = @min(closest_x, closest_y);
            ry = rx;
        } else {
            if (nr >= 1) {
                if (radii[0] == -2) rx = closest_x else if (radii[0] == -3) rx = farthest_x else if (radii[0] >= 0) rx = radii[0];
            } else rx = closest_x;
            if (nr >= 2) {
                if (radii[1] == -2) ry = closest_y else if (radii[1] == -3) ry = farthest_y else if (radii[1] >= 0) ry = radii[1];
            } else ry = closest_y;
        }
        entry.shape = if (is_circle) 3 else 4;
        entry.params = .{ cx, cy, rx, ry, 0, 0, 0, 0 };
        return;
    }
    if (tokEq(text, toks[0], "polygon")) {
        entry.shape = 5;
        var ti: usize = 1;
        if (ti < nt and tokEq(text, toks[ti], "evenodd")) {
            entry.even_odd = true;
            ti += 1;
        }
        entry.starts[0] = 0;
        entry.nstarts = 1;
        while (ti + 1 < nt and entry.npts < 4096) {
            var vx: f32 = 0;
            var vy: f32 = 0;
            if (!shapeLength(text + toks[ti][0], toks[ti][1], w, entry.font_size, &vx)) break;
            if (!shapeLength(text + toks[ti + 1][0], toks[ti + 1][1], h, entry.font_size, &vy)) break;
            entry.pts[entry.npts * 2] = vx;
            entry.pts[entry.npts * 2 + 1] = vy;
            entry.npts += 1;
            ti += 2;
        }
        return;
    }
    if (tokEq(text, toks[0], "path")) {
        entry.shape = 5;
        if (nt > 1 and tokEq(text, toks[1], "evenodd")) entry.even_odd = true;
        var p: [*]const u8 = text;
        while (p[0] != 0 and p[0] != '"' and p[0] != '\'') p += 1;
        if (p[0] == 0) return;
        const quote = p[0];
        p += 1;
        var cmd: u8 = 0;
        var cur_x: f32 = 0;
        var cur_y: f32 = 0;
        var start_x: f32 = 0;
        var start_y: f32 = 0;
        var prev_cx: f32 = 0;
        var prev_cy: f32 = 0;
        var prev_cubic = false;
        var prev_qx: f32 = 0;
        var prev_qy: f32 = 0;
        var prev_quad = false;
        entry.starts[0] = 0;
        entry.nstarts = 1;
        while (p[0] != 0 and p[0] != quote and entry.npts < 4096) {
            while (p[0] == ' ' or p[0] == ',' or p[0] == '\t' or p[0] == '\n') p += 1;
            if (p[0] == 0 or p[0] == quote) break;
            if ((p[0] >= 'A' and p[0] <= 'Z') or (p[0] >= 'a' and p[0] <= 'z')) {
                cmd = p[0];
                p += 1;
            } else if (cmd == 0) break;
            const rel = cmd >= 'a' and cmd <= 'z';
            const upper = if (rel) cmd - 32 else cmd;
            if (upper == 'Z') {
                entry.pts[entry.npts * 2] = start_x;
                entry.pts[entry.npts * 2 + 1] = start_y;
                entry.npts += 1;
                cur_x = start_x;
                cur_y = start_y;
                prev_cubic = false;
                prev_quad = false;
                cmd = 0;
                continue;
            }
            var nums: [7]f32 = @splat(0);
            const need: usize = if (upper == 'H' or upper == 'V') 1 else if (upper == 'C') 6 else if (upper == 'A') 7 else if (upper == 'Q' or upper == 'S') 4 else 2;
            var ok = true;
            for (0..need) |ni| {
                while (p[0] == ' ' or p[0] == ',' or p[0] == '\t') p += 1;
                if (upper == 'A' and (ni == 3 or ni == 4)) {
                    if (p[0] == '0' or p[0] == '1') {
                        nums[ni] = @floatFromInt(p[0] - '0');
                        p += 1;
                        continue;
                    }
                }
                var end: [*]u8 = @constCast(p);
                nums[ni] = @floatCast(c.strtod(@ptrCast(p), &end));
                if (@intFromPtr(end) == @intFromPtr(p) or !(nums[ni] > -1.0e7 and nums[ni] < 1.0e7)) {
                    ok = false;
                    break;
                }
                p = end;
            }
            if (!ok) break;
            const ox = if (rel) cur_x else 0;
            const oy = if (rel) cur_y else 0;
            if (upper == 'M') {
                cur_x = nums[0] + ox;
                cur_y = nums[1] + oy;
                start_x = cur_x;
                start_y = cur_y;
                if (entry.npts > 0) clipAddStart(entry);
                entry.pts[entry.npts * 2] = cur_x;
                entry.pts[entry.npts * 2 + 1] = cur_y;
                entry.npts += 1;
                prev_cubic = false;
                prev_quad = false;
                cmd = if (rel) 'l' else 'L';
            } else if (upper == 'L' or upper == 'H' or upper == 'V') {
                if (upper == 'L') {
                    cur_x = nums[0] + ox;
                    cur_y = nums[1] + oy;
                } else if (upper == 'H') {
                    cur_x = nums[0] + ox;
                } else {
                    cur_y = nums[0] + oy;
                }
                entry.pts[entry.npts * 2] = cur_x;
                entry.pts[entry.npts * 2 + 1] = cur_y;
                entry.npts += 1;
                prev_cubic = false;
                prev_quad = false;
            } else if (upper == 'A') {
                const ex = nums[5] + ox;
                const ey = nums[6] + oy;
                var rx = @abs(nums[0]);
                var ry = @abs(nums[1]);
                const large = nums[3] != 0;
                const sweep = nums[4] != 0;
                if (rx == 0 or ry == 0 or (cur_x == ex and cur_y == ey)) {
                    entry.pts[entry.npts * 2] = ex;
                    entry.pts[entry.npts * 2 + 1] = ey;
                    entry.npts += 1;
                } else {
                    const phi = nums[2] * 3.14159265 / 180.0;
                    const cos_phi = @cos(phi);
                    const sin_phi = @sin(phi);
                    const dx = (cur_x - ex) / 2;
                    const dy = (cur_y - ey) / 2;
                    const x1p = cos_phi * dx + sin_phi * dy;
                    const y1p = -sin_phi * dx + cos_phi * dy;
                    const lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry);
                    if (lambda > 1) {
                        const sc = @sqrt(lambda);
                        rx *= sc;
                        ry *= sc;
                    }
                    const num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p;
                    const den = rx * rx * y1p * y1p + ry * ry * x1p * x1p;
                    var co: f32 = 0;
                    if (den > 0) co = @sqrt(@max(num / den, 0));
                    if (large == sweep) co = -co;
                    const cxp = co * rx * y1p / ry;
                    const cyp = -co * ry * x1p / rx;
                    const cx = cos_phi * cxp - sin_phi * cyp + (cur_x + ex) / 2;
                    const cy = sin_phi * cxp + cos_phi * cyp + (cur_y + ey) / 2;
                    const ux = (x1p - cxp) / rx;
                    const uy = (y1p - cyp) / ry;
                    const vx = (-x1p - cxp) / rx;
                    const vy = (-y1p - cyp) / ry;
                    const start_ang: f32 = @floatCast(atan2(uy, ux));
                    var delta: f32 = @floatCast(atan2(ux * vy - uy * vx, ux * vx + uy * vy));
                    if (!sweep and delta > 0) delta -= 2 * 3.14159265;
                    if (sweep and delta < 0) delta += 2 * 3.14159265;
                    const steps: usize = @intFromFloat(@min(@max(@abs(delta) * 16, 4), 96));
                    for (1..steps + 1) |step| {
                        if (entry.npts >= 4096) break;
                        const ang = start_ang + delta * @as(f32, @floatFromInt(step)) / @as(f32, @floatFromInt(steps));
                        const exx = rx * @cos(ang);
                        const eyy = ry * @sin(ang);
                        entry.pts[entry.npts * 2] = cos_phi * exx - sin_phi * eyy + cx;
                        entry.pts[entry.npts * 2 + 1] = sin_phi * exx + cos_phi * eyy + cy;
                        entry.npts += 1;
                    }
                }
                cur_x = ex;
                cur_y = ey;
                prev_cubic = false;
                prev_quad = false;
            } else if (upper == 'C' or upper == 'S') {
                const ex = nums[need - 2] + ox;
                const ey = nums[need - 1] + oy;
                var c1x: f32 = 0;
                var c1y: f32 = 0;
                var c2x: f32 = 0;
                var c2y: f32 = 0;
                if (upper == 'C') {
                    c1x = nums[0] + ox;
                    c1y = nums[1] + oy;
                    c2x = nums[2] + ox;
                    c2y = nums[3] + oy;
                } else {
                    c1x = if (prev_cubic) 2 * cur_x - prev_cx else cur_x;
                    c1y = if (prev_cubic) 2 * cur_y - prev_cy else cur_y;
                    c2x = nums[0] + ox;
                    c2y = nums[1] + oy;
                }
                for (1..17) |step| {
                    if (entry.npts >= 4096) break;
                    const t = @as(f32, @floatFromInt(step)) / 16;
                    const u = 1 - t;
                    entry.pts[entry.npts * 2] = u * u * u * cur_x + 3 * u * u * t * c1x + 3 * u * t * t * c2x + t * t * t * ex;
                    entry.pts[entry.npts * 2 + 1] = u * u * u * cur_y + 3 * u * u * t * c1y + 3 * u * t * t * c2y + t * t * t * ey;
                    entry.npts += 1;
                }
                prev_cx = c2x;
                prev_cy = c2y;
                prev_cubic = true;
                prev_quad = false;
                cur_x = ex;
                cur_y = ey;
            } else if (upper == 'Q' or upper == 'T') {
                const ex = nums[need - 2] + ox;
                const ey = nums[need - 1] + oy;
                var qx: f32 = 0;
                var qy: f32 = 0;
                if (upper == 'Q') {
                    qx = nums[0] + ox;
                    qy = nums[1] + oy;
                } else {
                    qx = if (prev_quad) 2 * cur_x - prev_qx else cur_x;
                    qy = if (prev_quad) 2 * cur_y - prev_qy else cur_y;
                }
                for (1..17) |step| {
                    if (entry.npts >= 4096) break;
                    const t = @as(f32, @floatFromInt(step)) / 16;
                    const u = 1 - t;
                    entry.pts[entry.npts * 2] = u * u * cur_x + 2 * u * t * qx + t * t * ex;
                    entry.pts[entry.npts * 2 + 1] = u * u * cur_y + 2 * u * t * qy + t * t * ey;
                    entry.npts += 1;
                }
                prev_qx = qx;
                prev_qy = qy;
                prev_quad = true;
                prev_cubic = false;
                cur_x = ex;
                cur_y = ey;
            } else break;
        }
        return;
    }
}
fn clipAddStart(entry: *ClipEntry) void {
    if (entry.nstarts < 256) {
        entry.starts[entry.nstarts] = entry.npts;
        entry.nstarts += 1;
        return;
    }
    var best: usize = 1;
    var best_cost: f32 = 1.0e30;
    for (1..entry.nstarts) |k| {
        const a0 = entry.starts[k - 1];
        const a1 = entry.starts[k];
        const b1 = if (k + 1 < entry.nstarts) entry.starts[k + 1] else entry.npts;
        if (a1 == a0 or b1 == a1 or a0 >= entry.npts or a1 >= entry.npts or b1 > entry.npts or b1 == 0) {
            best = k;
            best_cost = -1;
            break;
        }
        const dx1 = entry.pts[(a1 - 1) * 2] - entry.pts[a1 * 2];
        const dy1 = entry.pts[(a1 - 1) * 2 + 1] - entry.pts[a1 * 2 + 1];
        const dx2 = entry.pts[(b1 - 1) * 2] - entry.pts[a0 * 2];
        const dy2 = entry.pts[(b1 - 1) * 2 + 1] - entry.pts[a0 * 2 + 1];
        const cost = dx1 * dx1 + dy1 * dy1 + dx2 * dx2 + dy2 * dy2;
        if (cost == cost and cost < best_cost) {
            best_cost = cost;
            best = k;
        }
    }
    for (best..entry.nstarts - 1) |k| entry.starts[k] = entry.starts[k + 1];
    entry.starts[entry.nstarts - 1] = entry.npts;
}
fn pointInClipPoly(entry: *ClipEntry, px: f32, py: f32) bool {
    if (!(px == px) or !(py == py)) return false;
    if (entry.npts < 3) return false;
    if (entry.has_bbox and (px < entry.bbox[0] or px > entry.bbox[2] or py < entry.bbox[1] or py > entry.bbox[3])) return false;
    if (entry.cross_y != py) {
        entry.cross_y = py;
        entry.cross_n = 0;
        entry.cross_overflow = false;
        for (0..entry.nstarts) |si| {
            const s0 = entry.starts[si];
            const s1 = if (si + 1 < entry.nstarts) entry.starts[si + 1] else entry.npts;
            if (s1 - s0 < 3) continue;
            for (s0..s1) |i| {
                const j = if (i + 1 < s1) i + 1 else s0;
                const x1 = entry.pts[i * 2];
                const y1 = entry.pts[i * 2 + 1];
                const x2 = entry.pts[j * 2];
                const y2 = entry.pts[j * 2 + 1];
                if ((y1 <= py and y2 > py) or (y2 <= py and y1 > py)) {
                    if (entry.cross_n >= 512) {
                        entry.cross_overflow = true;
                        break;
                    }
                    const t = (py - y1) / (y2 - y1);
                    entry.cross_x[entry.cross_n] = x1 + t * (x2 - x1);
                    entry.cross_dir[entry.cross_n] = if (y2 > y1) 1 else -1;
                    entry.cross_n += 1;
                }
            }
            if (entry.cross_overflow) break;
        }
        if (!entry.cross_overflow) {
            var tmp_x: [512]f32 = undefined;
            var tmp_d: [512]i8 = undefined;
            var width: usize = 1;
            while (width < entry.cross_n) : (width *= 2) {
                var lo: usize = 0;
                while (lo < entry.cross_n) : (lo += width * 2) {
                    const mid = @min(lo + width, entry.cross_n);
                    const hi = @min(lo + width * 2, entry.cross_n);
                    var a = lo;
                    var b = mid;
                    var k = lo;
                    while (a < mid and b < hi) {
                        if (entry.cross_x[b] < entry.cross_x[a]) {
                            tmp_x[k] = entry.cross_x[b];
                            tmp_d[k] = entry.cross_dir[b];
                            b += 1;
                        } else {
                            tmp_x[k] = entry.cross_x[a];
                            tmp_d[k] = entry.cross_dir[a];
                            a += 1;
                        }
                        k += 1;
                    }
                    while (a < mid) : (a += 1) {
                        tmp_x[k] = entry.cross_x[a];
                        tmp_d[k] = entry.cross_dir[a];
                        k += 1;
                    }
                    while (b < hi) : (b += 1) {
                        tmp_x[k] = entry.cross_x[b];
                        tmp_d[k] = entry.cross_dir[b];
                        k += 1;
                    }
                    for (lo..hi) |i| {
                        entry.cross_x[i] = tmp_x[i];
                        entry.cross_dir[i] = tmp_d[i];
                    }
                }
            }
            var suffix: i32 = 0;
            var ri = entry.cross_n;
            while (ri > 0) {
                ri -= 1;
                suffix += entry.cross_dir[ri];
                entry.cross_wind[ri] = suffix;
            }
        }
    }
    if (entry.cross_overflow) {
        var winding: i32 = 0;
        var crossings: usize = 0;
        for (0..entry.nstarts) |si| {
            const s0 = entry.starts[si];
            const s1 = if (si + 1 < entry.nstarts) entry.starts[si + 1] else entry.npts;
            if (s1 - s0 < 3) continue;
            for (s0..s1) |i| {
                const j = if (i + 1 < s1) i + 1 else s0;
                const x1 = entry.pts[i * 2];
                const y1 = entry.pts[i * 2 + 1];
                const x2 = entry.pts[j * 2];
                const y2 = entry.pts[j * 2 + 1];
                if ((y1 <= py and y2 > py) or (y2 <= py and y1 > py)) {
                    const t = (py - y1) / (y2 - y1);
                    if (x1 + t * (x2 - x1) > px) {
                        crossings += 1;
                        winding += if (y2 > y1) @as(i32, 1) else @as(i32, -1);
                    }
                }
            }
        }
        if (entry.even_odd) return crossings % 2 == 1;
        return winding != 0;
    }
    var lo: usize = 0;
    var hi: usize = entry.cross_n;
    while (lo < hi) {
        const mid = (lo + hi) / 2;
        if (entry.cross_x[mid] <= px) lo = mid + 1 else hi = mid;
    }
    if (entry.even_odd) return (entry.cross_n - lo) % 2 == 1;
    if (lo >= entry.cross_n) return false;
    return entry.cross_wind[lo] != 0;
}
fn clipAllows(doc_x: f32, doc_y: f32) bool {
    if (clip_overflow_extra > 0 or clip_overflow_state.blocked > 0) return false;
    if (clip_overflow_state.valid) {
        const r = clip_overflow_state.rect;
        if (doc_x < r[0] or doc_x >= r[2] or doc_y < r[1] or doc_y >= r[3]) return false;
    }
    for (0..clip_len) |i| {
        const entry = &clip_stack[i];
        var lx = doc_x;
        var ly = doc_y;
        var bx = entry.x;
        var by = entry.y;
        var bw = entry.w;
        var bh = entry.h;
        if (entry.has_enc) {
            const m = entry.enc.m;
            const a11 = m[0] - m[6] * doc_x;
            const a12 = m[1] - m[7] * doc_x;
            const a21 = m[3] - m[6] * doc_y;
            const a22 = m[4] - m[7] * doc_y;
            const det = a11 * a22 - a12 * a21;
            if (!(@abs(det) >= 1e-12)) return false;
            const rx = doc_x - m[2];
            const ry = doc_y - m[5];
            lx = (rx * a22 - a12 * ry) / det;
            ly = (a11 * ry - rx * a21) / det;
            bx = entry.enc.ox;
            by = entry.enc.oy;
            bw = entry.enc.ow;
            bh = entry.enc.oh;
        }
        if (entry.shape == 1) {
            if (!pointInClipPoly(entry, lx, ly)) return false;
            continue;
        }
        if (!insideRounded(lx, ly, bx, by, bw, bh, entry.radius)) return false;
        const rx = lx - bx;
        const ry = ly - by;
        switch (entry.shape) {
            2 => {
                if (!insideRounded(rx, ry, entry.params[3], entry.params[0], bw - entry.params[3] - entry.params[1], bh - entry.params[0] - entry.params[2], entry.params[4])) return false;
            },
            6 => {
                if (!insideRounded(rx, ry, entry.params[3], entry.params[0], entry.params[1] - entry.params[3], entry.params[2] - entry.params[0], entry.params[4])) return false;
            },
            7 => {
                if (!insideRounded(rx, ry, entry.params[0], entry.params[1], entry.params[2], entry.params[3], entry.params[4])) return false;
            },
            3, 4 => {
                if (entry.params[2] <= 0 or entry.params[3] <= 0) return false;
                const dx = (rx - entry.params[0]) / entry.params[2];
                const dy = (ry - entry.params[1]) / entry.params[3];
                if (dx * dx + dy * dy > 1) return false;
            },
            5 => {
                if (!pointInClipPoly(entry, rx, ry)) return false;
            },
            else => {},
        }
    }
    return true;
}

fn gamutDecode(v: f64, kind: c_int) f64 {
    const x = v / 255.0;
    if (kind == 2) {
        const alpha: f64 = 1.09929682680944;
        const beta: f64 = 0.018053968510807;
        return if (x < 4.5 * beta) x / 4.5 else pow((x + alpha - 1) / alpha, 1.0 / 0.45);
    }
    return if (x <= 0.04045) x / 12.92 else pow((x + 0.055) / 1.055, 2.4);
}
fn gamutEncode(v: f64, kind: c_int) u32 {
    const cval = if (v < 0) 0 else if (v > 1) 1 else v;
    var x: f64 = 0;
    if (kind == 2) {
        const alpha: f64 = 1.09929682680944;
        const beta: f64 = 0.018053968510807;
        x = if (cval < beta) 4.5 * cval else alpha * pow(cval, 0.45) - (alpha - 1);
    } else {
        x = if (cval <= 0.0031308) 12.92 * cval else 1.055 * pow(cval, 1.0 / 2.4) - 0.055;
    }
    if (x < 0) x = 0;
    if (x > 1) x = 1;
    return @intFromFloat(x * 255.0 + 0.5);
}
fn gamutToXyz(kind: c_int, rgb: [3]f64, out: *[3]f64) void {
    const r = rgb[0];
    const g = rgb[1];
    const b = rgb[2];
    if (kind == 1) {
        out[0] = 0.4865709486482162 * r + 0.26566769316909306 * g + 0.1982172852343625 * b;
        out[1] = 0.2289745640697488 * r + 0.6917385218365064 * g + 0.079286914093745 * b;
        out[2] = 0.04511338185890264 * g + 1.043944368900976 * b;
    } else if (kind == 2) {
        out[0] = 0.6369580483012914 * r + 0.14461690358620832 * g + 0.1688809751641721 * b;
        out[1] = 0.2627002120112671 * r + 0.6779980715188708 * g + 0.05930171646986196 * b;
        out[2] = 0.028072693049087428 * g + 1.060985057710791 * b;
    } else {
        out[0] = 0.41239079926595934 * r + 0.357584339383878 * g + 0.1804807884018343 * b;
        out[1] = 0.21263900587151027 * r + 0.715168678767756 * g + 0.07219231536073371 * b;
        out[2] = 0.01933081871559182 * r + 0.11919477979462598 * g + 0.9505321522496607 * b;
    }
}
fn xyzToGamut(kind: c_int, xyz: [3]f64, out: *[3]f64) void {
    const x = xyz[0];
    const y = xyz[1];
    const z = xyz[2];
    if (kind == 1) {
        out[0] = 2.493496911941425 * x - 0.9313836179191239 * y - 0.40271078445071684 * z;
        out[1] = -0.8294889695615747 * x + 1.7626640603183463 * y + 0.023624685841943577 * z;
        out[2] = 0.03584583024378447 * x - 0.07617238926804182 * y + 0.9568845240076872 * z;
    } else if (kind == 2) {
        out[0] = 1.716651187971267 * x - 0.35567078377639233 * y - 0.25336628137365974 * z;
        out[1] = -0.6666843518324892 * x + 1.6164812366349395 * y + 0.01576854581391113 * z;
        out[2] = 0.017639857445310783 * x - 0.042770613257808524 * y + 0.9421031212354738 * z;
    } else {
        out[0] = 3.240969941904521 * x - 1.5373831775700939 * y - 0.49861076029300328 * z;
        out[1] = -0.9692436362808798 * x + 1.8759675015077206 * y + 0.04155505740717561 * z;
        out[2] = 0.05563007969699366 * x - 0.20397695888897652 * y + 1.0569715142428786 * z;
    }
}
export fn if_render_gamut_map(color: u32, src_kind: c_int, dst_kind: c_int) callconv(.c) u32 {
    if (src_kind == dst_kind) return color;
    const src = if (src_kind < 0 or src_kind > 2) 0 else src_kind;
    const dst = if (dst_kind < 0 or dst_kind > 2) 0 else dst_kind;
    const lin = [3]f64{
        gamutDecode(@floatFromInt((color >> 24) & 0xFF), src),
        gamutDecode(@floatFromInt((color >> 16) & 0xFF), src),
        gamutDecode(@floatFromInt((color >> 8) & 0xFF), src),
    };
    var xyz: [3]f64 = undefined;
    gamutToXyz(src, lin, &xyz);
    var out_lin: [3]f64 = undefined;
    xyzToGamut(dst, xyz, &out_lin);
    var lo: f64 = 0;
    var hi: f64 = 1;
    for (0..3) |i| {
        if (out_lin[i] < lo) lo = out_lin[i];
        if (out_lin[i] > hi) hi = out_lin[i];
    }
    if (lo < 0 or hi > 1) {
        const gray = 0.2126 * out_lin[0] + 0.7152 * out_lin[1] + 0.0722 * out_lin[2];
        var scale: f64 = 1;
        for (0..3) |i| {
            const d = out_lin[i] - gray;
            if (d > 0 and gray + d > 1) scale = @min(scale, (1 - gray) / d);
            if (d < 0 and gray + d < 0 and gray > 0) scale = @min(scale, gray / -d);
        }
        if (scale < 0) scale = 0;
        for (0..3) |i| out_lin[i] = gray + (out_lin[i] - gray) * scale;
    }
    return (gamutEncode(out_lin[0], dst) << 24) | (gamutEncode(out_lin[1], dst) << 16) | (gamutEncode(out_lin[2], dst) << 8) | (color & 0xFF);
}
export fn if_render_set_destination_gamut(kind: c_int) callconv(.c) void {
    gamut_cache_kind = -1;
    render_dest_gamut = if (kind < 0 or kind > 2) 0 else kind;
}
export fn if_render_destination_gamut() callconv(.c) c_int {
    return render_dest_gamut;
}
var gamut_cache_in: u32 = 0;
var gamut_cache_out: u32 = 0;
var gamut_cache_kind: c_int = -1;
fn blendPixel(fb: *abi.Framebuffer, x: i32, y: i32, color_in: u32) void {
    const dev_x = x + render_off_x;
    const dev_y = y + render_off_y;
    if (dev_x < 0 or dev_y < 0 or dev_x >= fb.width or dev_y >= fb.height) return;
    if (clip_len > 0 and !clipAllows(@as(f32, @floatFromInt(x)) + 0.5, @as(f32, @floatFromInt(y)) + 0.5 + render_scroll)) return;
    var color = color_in;
    if (render_dest_gamut != 0 and render_group_depth == 0) {
        if (gamut_cache_kind == render_dest_gamut and gamut_cache_in == color_in) {
            color = gamut_cache_out;
        } else {
            color = if_render_gamut_map(color_in, 0, render_dest_gamut);
            gamut_cache_in = color_in;
            gamut_cache_out = color;
            gamut_cache_kind = render_dest_gamut;
        }
    }
    const a = color & 0xFF;
    if (a == 0) return;
    const pixels = fb.pixels orelse return;
    const dst = &pixels[@as(usize, @intCast(dev_y)) * @as(usize, @intCast(fb.width)) + @as(usize, @intCast(dev_x))];
    if (a == 255) {
        dst.* = color;
        return;
    }
    const sr = (color >> 24) & 0xFF;
    const sg = (color >> 16) & 0xFF;
    const sb = (color >> 8) & 0xFF;
    const dr = (dst.* >> 24) & 0xFF;
    const dg = (dst.* >> 16) & 0xFF;
    const db = (dst.* >> 8) & 0xFF;
    const da = dst.* & 0xFF;
    const ia = 255 - a;
    const r = div255(sr * a + dr * ia);
    const g = div255(sg * a + dg * ia);
    const b = div255(sb * a + db * ia);
    const out_a = a + div255(da * ia);
    dst.* = (r << 24) | (g << 16) | (b << 8) | out_a;
}
fn roundI(v: f32) i32 {
    if (v != v) return 0;
    if (v > 1000000000) return 1000000000;
    if (v < -1000000000) return -1000000000;
    return @intFromFloat(@round(v));
}
fn fillRect(fb: *abi.Framebuffer, x: f32, y: f32, w: f32, h: f32, color: u32) void {
    fillRectR(fb, x, y, w, h, color, 0);
}
fn roundedRectCoverage(xx: i32, yy: i32, x: f32, y: f32, w: f32, h: f32, radius_in: f32) f32 {
    if (w <= 0 or h <= 0) return 0;
    var radius = radius_in;
    if (radius > w / 2.0) radius = w / 2.0;
    if (radius > h / 2.0) radius = h / 2.0;
    if (!(radius >= 0)) radius = 0;
    const px0 = @as(f32, @floatFromInt(xx));
    const py0 = @as(f32, @floatFromInt(yy));
    if (radius <= 0.5) {
        const cov_x = @min(px0 + 1, x + w) - @max(px0, x);
        const cov_y = @min(py0 + 1, y + h) - @max(py0, y);
        if (cov_x <= 0 or cov_y <= 0) return 0;
        return @min(cov_x, 1) * @min(cov_y, 1);
    }
    if (px0 >= x and px0 + 1 <= x + w and py0 >= y and py0 + 1 <= y + h and ((px0 >= x + radius and px0 + 1 <= x + w - radius) or (py0 >= y + radius and py0 + 1 <= y + h - radius))) return 1;
    var inside: f32 = 0;
    for (0..4) |sy| {
        for (0..4) |sx| {
            const px = px0 + (@as(f32, @floatFromInt(sx)) + 0.5) / 4.0;
            const py = py0 + (@as(f32, @floatFromInt(sy)) + 0.5) / 4.0;
            if (insideRounded(px, py, x, y, w, h, radius)) inside += 1;
        }
    }
    return inside / 16.0;
}
fn fillRectR(fb: *abi.Framebuffer, x: f32, y: f32, w: f32, h: f32, color: u32, radius_in: f32) void {
    if (!(w > 0) or !(h > 0) or !(x > -1.0e7 and x < 1.0e7) or !(y > -1.0e7 and y < 1.0e7)) return;
    const x0: i32 = @max(@as(i32, @intFromFloat(@floor(@max(x, -1.0e6)))), -render_off_x);
    const y0: i32 = @max(@as(i32, @intFromFloat(@floor(@max(y, -1.0e6)))), -render_off_y);
    const x1: i32 = @min(@as(i32, @intFromFloat(@ceil(@min(x + w, 1.0e6)))), fb.width - render_off_x);
    const y1: i32 = @min(@as(i32, @intFromFloat(@ceil(@min(y + h, 1.0e6)))), fb.height - render_off_y);
    if (x1 <= x0 or y1 <= y0) return;
    const base_a = color & 0xFF;
    if (base_a == 0) return;
    if (base_a == 255 and clip_len == 0 and (render_dest_gamut == 0 or render_group_depth > 0) and radius_in <= 0.5 and x == @floor(x) and y == @floor(y) and w == @floor(w) and h == @floor(h)) {
        if (fb.pixels) |pixels| {
            var fy3 = y0;
            while (fy3 < y1) : (fy3 += 1) {
                const row_off = @as(usize, @intCast(fy3 + render_off_y)) * @as(usize, @intCast(fb.width)) + @as(usize, @intCast(x0 + render_off_x));
                @memset(pixels[row_off..][0..@intCast(x1 - x0)], color);
            }
            return;
        }
    }
    var fast_interior = false;
    var in_x0: i32 = 0;
    var in_x1: i32 = 0;
    var in_y0: i32 = 0;
    var in_y1: i32 = 0;
    var in2_x0: i32 = 0;
    var in2_x1: i32 = 0;
    var in2_y0: i32 = 0;
    var in2_y1: i32 = 0;
    if (base_a == 255 and clip_len == 0 and (render_dest_gamut == 0 or render_group_depth > 0) and fb.pixels != null) {
        fast_interior = true;
        const pixels = fb.pixels.?;
        var radius = radius_in;
        if (radius > w / 2.0) radius = w / 2.0;
        if (radius > h / 2.0) radius = h / 2.0;
        if (!(radius >= 0)) radius = 0;
        const ix0: i32 = roundI(@ceil(x + radius));
        const ix1: i32 = roundI(@floor(x + w - radius));
        const iy0: i32 = roundI(@ceil(y));
        const iy1: i32 = roundI(@floor(y + h));
        in_x0 = ix0;
        in_x1 = ix1;
        in_y0 = iy0;
        in_y1 = iy1;
        var fy = @max(iy0, -render_off_y);
        const fy1 = @min(iy1, fb.height - render_off_y);
        while (fy < fy1) : (fy += 1) {
            const fx = @max(ix0, -render_off_x);
            const fx1 = @min(ix1, fb.width - render_off_x);
            const row_off = @as(usize, @intCast(fy + render_off_y)) * @as(usize, @intCast(fb.width));
            if (fx1 > fx) @memset(pixels[row_off + @as(usize, @intCast(fx + render_off_x)) .. row_off + @as(usize, @intCast(fx1 + render_off_x))], color);
        }
        const jx0: i32 = roundI(@ceil(x));
        const jx1: i32 = roundI(@floor(x + w));
        const jy0: i32 = roundI(@ceil(y + radius));
        const jy1: i32 = roundI(@floor(y + h - radius));
        in2_x0 = jx0;
        in2_x1 = jx1;
        in2_y0 = jy0;
        in2_y1 = jy1;
        var gy = @max(jy0, -render_off_y);
        const gy1 = @min(jy1, fb.height - render_off_y);
        while (gy < gy1) : (gy += 1) {
            const gx = @max(jx0, -render_off_x);
            const gx1 = @min(jx1, fb.width - render_off_x);
            const row_off = @as(usize, @intCast(gy + render_off_y)) * @as(usize, @intCast(fb.width));
            if (gx1 > gx) @memset(pixels[row_off + @as(usize, @intCast(gx + render_off_x)) .. row_off + @as(usize, @intCast(gx1 + render_off_x))], color);
        }
    }
    var yy = y0;
    while (yy < y1) : (yy += 1) {
        var xx = x0;
        while (xx < x1) : (xx += 1) {
            if (fast_interior and ((xx >= in_x0 and xx < in_x1 and yy >= in_y0 and yy < in_y1) or (xx >= in2_x0 and xx < in2_x1 and yy >= in2_y0 and yy < in2_y1))) continue;
            const cov = roundedRectCoverage(xx, yy, x, y, w, h, radius_in);
            if (cov <= 0) continue;
            if (cov >= 0.999) {
                blendPixel(fb, xx, yy, color);
            } else {
                const a: u32 = @intFromFloat(@as(f32, @floatFromInt(base_a)) * cov + 0.5);
                if (a == 0) continue;
                blendPixel(fb, xx, yy, (color & 0xFFFFFF00) | a);
            }
        }
    }
}
fn insideRounded(px: f32, py: f32, x: f32, y: f32, w: f32, h: f32, radius_in: f32) bool {
    if (px < x or py < y or px >= x + w or py >= y + h) return false;
    var radius = radius_in;
    if (!(radius >= 0)) radius = 0;
    if (radius > w / 2.0) radius = w / 2.0;
    if (radius > h / 2.0) radius = h / 2.0;
    if (radius <= 0.5) return true;
    var cx = px;
    var cy = py;
    if (cx < x + radius) cx = x + radius;
    if (cx > x + w - radius) cx = x + w - radius;
    if (cy < y + radius) cy = y + radius;
    if (cy > y + h - radius) cy = y + h - radius;
    const dx = px - cx;
    const dy = py - cy;
    return dx * dx + dy * dy <= radius * radius;
}
fn strokeRectR(fb: *abi.Framebuffer, x: f32, y: f32, w: f32, h: f32, color: u32, radius: f32, thickness: f32) void {
    if (!(w > 0) or !(h > 0) or !(thickness > 0) or !(x > -1.0e7 and x < 1.0e7) or !(y > -1.0e7 and y < 1.0e7)) return;
    const x0: i32 = @max(@as(i32, @intFromFloat(@floor(@max(x, -1.0e6)))), -render_off_x);
    const y0: i32 = @max(@as(i32, @intFromFloat(@floor(@max(y, -1.0e6)))), -render_off_y);
    const x1: i32 = @min(@as(i32, @intFromFloat(@ceil(@min(x + w, 1.0e6)))), fb.width - render_off_x);
    const y1: i32 = @min(@as(i32, @intFromFloat(@ceil(@min(y + h, 1.0e6)))), fb.height - render_off_y);
    if (x1 <= x0 or y1 <= y0) return;
    const base_a = color & 0xFF;
    if (base_a == 0) return;
    const inner_r = if (radius > thickness) radius - thickness else 0;
    const band: i32 = roundI(thickness + radius + 2);
    var yy = y0;
    while (yy < y1) : (yy += 1) {
        const row_edge = @as(f32, @floatFromInt(yy)) < y + @as(f32, @floatFromInt(band)) or @as(f32, @floatFromInt(yy)) > y + h - @as(f32, @floatFromInt(band));
        var xx = x0;
        while (xx < x1) : (xx += 1) {
            if (!row_edge and @as(f32, @floatFromInt(xx)) >= x + @as(f32, @floatFromInt(band)) and @as(f32, @floatFromInt(xx)) <= x + w - @as(f32, @floatFromInt(band))) continue;
            const outer = roundedRectCoverage(xx, yy, x, y, w, h, radius);
            if (outer <= 0) continue;
            const inner = roundedRectCoverage(xx, yy, x + thickness, y + thickness, w - thickness * 2.0, h - thickness * 2.0, inner_r);
            const cov = outer - inner;
            if (cov <= 0.001) continue;
            if (cov >= 0.999) {
                blendPixel(fb, xx, yy, color);
            } else {
                const a: u32 = @intFromFloat(@as(f32, @floatFromInt(base_a)) * cov + 0.5);
                if (a == 0) continue;
                blendPixel(fb, xx, yy, (color & 0xFFFFFF00) | a);
            }
        }
    }
}
fn drawGlyph(fb: *abi.Framebuffer, x: f32, y: f32, cp: u32, font_size: f32, weight: c_int, color: u32) void {
    if (cp == 32 or cp == 160 or cp == 0x200B or cp == 0xFEFF) return;
    const baseline = y + baselineOffsetFor(.{}, weight, font_size);
    var origin_x: i32 = 0;
    var origin_y: i32 = 0;
    const phase_x = phaseOf(x, &origin_x);
    const phase_y = phaseOf(baseline, &origin_y);
    const entry = cachedGlyph(cp, font_size, weight, phase_x, phase_y);
    if ((entry.state & 32) != 0 and entry.pixels != null and entry.width > 0 and entry.height > 0) {
        const ox: i32 = origin_x + entry.left;
        const oy: i32 = origin_y - entry.top;
        const src = entry.pixels.?;
        var row: i32 = 0;
        while (row < entry.height) : (row += 1) {
            var col: i32 = 0;
            while (col < entry.width) : (col += 1) {
                const cov: u32 = src[@as(usize, @intCast(row)) * @as(usize, @intCast(entry.width)) + @as(usize, @intCast(col))];
                if (cov == 0) continue;
                const a = textCoverageAlpha(cov, color & 0xFF);
                if (a == 0) continue;
                blendTextPixel(fb, ox + col, oy + row, (color & 0xFFFFFF00) | a);
            }
        }
        return;
    }
    const advance = glyphAdvance(cp, font_size, weight);
    const pw = advance / 6.0;
    const ph = font_size / 7.0;
    const passes: usize = if (weight >= 600) 2 else 1;
    var bold_dx = pw * 0.7;
    if (bold_dx < 1.0) bold_dx = 1.0;
    for (0..passes) |pass| {
        const ox = x + if (pass != 0) bold_dx else 0;
        if (cp >= 32 and cp <= 126) {
            const g = glyphs[cp - 32];
            for (0..7) |row| {
                for (0..5) |col| {
                    if ((g[row] >> @intCast(4 - col)) & 1 != 0) {
                        fillRect(fb, ox + @as(f32, @floatFromInt(col)) * pw, y + @as(f32, @floatFromInt(row)) * ph, pw, ph, color);
                    }
                }
            }
        } else {
            const bw = advance * 0.85;
            const bh = font_size * 0.75;
            const by = y + font_size * 0.12;
            const t = if (pw < 1.0) @as(f32, 1.0) else pw;
            fillRect(fb, ox, by, bw, t, color);
            fillRect(fb, ox, by + bh - t, bw, t, color);
            fillRect(fb, ox, by, t, bh, color);
            fillRect(fb, ox + bw - t, by, t, bh, color);
        }
    }
}
fn blurMask(mask: [*]f32, w: usize, h: usize, sigma_in: f32) bool {
    if (!(sigma_in > 0.01) or w == 0 or h == 0) return true;
    var sigma = sigma_in;
    if (sigma > 64) sigma = 64;
    var block_cap: usize = 1048576 / (h + 1);
    if (block_cap > 32) block_cap = 32;
    if (block_cap == 0) block_cap = 1;
    if (block_cap > w) block_cap = w;
    const blur_bytes = w * h * @sizeOf(f32) + (@max(w, h) + 1) * @sizeOf(f32) + block_cap * (h + 1) * @sizeOf(f32);
    if (!renderBudgetAcquire(blur_bytes)) return false;
    defer renderBudgetRelease(blur_bytes);
    const tmp_raw = c.malloc(w * h * @sizeOf(f32)) orelse return false;
    defer c.free(tmp_raw);
    const tmp: [*]f32 = @ptrCast(@alignCast(tmp_raw));
    const max_dim = @max(w, h);
    const prefix_raw = c.malloc((max_dim + 1) * @sizeOf(f32)) orelse return false;
    defer c.free(prefix_raw);
    const prefix: [*]f32 = @ptrCast(@alignCast(prefix_raw));
    const radius = sigma * 1.5;
    const window = radius * 2 + 1;
    var pass: usize = 0;
    while (pass < 3) : (pass += 1) {
        for (0..h) |yy| {
            prefix[0] = 0;
            for (0..w) |x| prefix[x + 1] = prefix[x] + mask[yy * w + x];
            for (0..w) |x| {
                const lo = @as(f32, @floatFromInt(x)) - radius;
                const hi = @as(f32, @floatFromInt(x)) + radius + 1;
                tmp[yy * w + x] = (prefixAt(prefix, w, hi) - prefixAt(prefix, w, lo)) / window;
            }
        }
        const block = block_cap;
        const col_prefix_raw = c.malloc(block * (h + 1) * @sizeOf(f32));
        if (col_prefix_raw) |cp_raw| {
            defer c.free(cp_raw);
            const col_prefix: [*]f32 = @ptrCast(@alignCast(cp_raw));
            var x_base: usize = 0;
            while (x_base < w) : (x_base += block) {
                const cols = @min(block, w - x_base);
                for (0..cols) |ci| col_prefix[ci * (h + 1)] = 0;
                for (0..h) |y| {
                    const row = y * w + x_base;
                    for (0..cols) |ci| {
                        col_prefix[ci * (h + 1) + y + 1] = col_prefix[ci * (h + 1) + y] + tmp[row + ci];
                    }
                }
                for (0..h) |y| {
                    const lo = @as(f32, @floatFromInt(y)) - radius;
                    const hi = @as(f32, @floatFromInt(y)) + radius + 1;
                    const row = y * w + x_base;
                    for (0..cols) |ci| {
                        const cp = col_prefix + ci * (h + 1);
                        mask[row + ci] = (prefixAt(cp, h, hi) - prefixAt(cp, h, lo)) / window;
                    }
                }
            }
        } else {
            for (0..w) |xx| {
                prefix[0] = 0;
                for (0..h) |y| prefix[y + 1] = prefix[y] + tmp[y * w + xx];
                for (0..h) |y| {
                    const lo = @as(f32, @floatFromInt(y)) - radius;
                    const hi = @as(f32, @floatFromInt(y)) + radius + 1;
                    mask[y * w + xx] = (prefixAt(prefix, h, hi) - prefixAt(prefix, h, lo)) / window;
                }
            }
        }
    }
    return true;
}
fn prefixAt(prefix: [*]const f32, n: usize, pos_in: f32) f32 {
    if (pos_in <= 0) return 0;
    if (pos_in >= @as(f32, @floatFromInt(n))) return prefix[n];
    const idx: usize = @intFromFloat(@floor(pos_in));
    const frac = pos_in - @as(f32, @floatFromInt(idx));
    return prefix[idx] + (prefix[idx + 1] - prefix[idx]) * frac;
}
fn shadowParams(it: *const abi.DrawItem, out: *[3]f32) void {
    if (it.text) |text| {
        if (startsWith2(text, 'S', ' ')) {
            var p: [*]const u8 = text + 2;
            var ok = true;
            for (0..3) |i| {
                var end: [*]u8 = @constCast(p);
                out[i] = @floatCast(c.strtod(@ptrCast(p), &end));
                if (@intFromPtr(end) == @intFromPtr(p)) ok = false;
                p = end;
            }
            if (ok) {
                const scale = currentRenderScale();
                out[0] *= scale;
                out[1] *= scale;
                out[2] *= scale;
                return;
            }
        }
    }
    const pk: u32 = @bitCast(it.font_weight);
    out[0] = @floatFromInt(@as(i32, @intCast(pk & 0x3FF)) - 512);
    out[1] = @floatFromInt(@as(i32, @intCast((pk >> 10) & 0x3FF)) - 512);
    out[2] = @floatFromInt(@as(i32, @intCast((pk >> 20) & 0x3FF)) - 512);
    const scale = currentRenderScale();
    out[0] *= scale;
    out[1] *= scale;
    out[2] *= scale;
}
fn drawShadowItem(fb: *abi.Framebuffer, it: *const abi.DrawItem, y: f32, inset: bool) void {
    const blur = if (it.font_size > 0) it.font_size else 0;
    const pad = blur * 2.5 + 2;
    const box_x = it.x;
    const box_y = y;
    const box_w = it.w;
    const box_h = it.h;
    var inner_x: f32 = 0;
    var inner_y: f32 = 0;
    var inner_w: f32 = 0;
    var inner_h: f32 = 0;
    var inner_radius: f32 = 0;
    if (inset) {
        var sp: [3]f32 = undefined;
        shadowParams(it, &sp);
        const dx = sp[0];
        const dy = sp[1];
        const spread = sp[2];
        inner_x = box_x + dx + spread;
        inner_y = box_y + dy + spread;
        inner_w = box_w - spread * 2;
        inner_h = box_h - spread * 2;
        inner_radius = if (it.radius > spread) it.radius - spread else 0;
    }
    var rx0 = roundI((if (inset) @min(box_x, inner_x) else box_x) - pad);
    var ry0 = roundI((if (inset) @min(box_y, inner_y) else box_y) - pad);
    var rx1 = roundI((if (inset) @max(box_x + box_w, inner_x + inner_w) else box_x + box_w) + pad);
    var ry1 = roundI((if (inset) @max(box_y + box_h, inner_y + inner_h) else box_y + box_h) + pad);
    const cx0 = @max(rx0, -render_off_x);
    const cy0 = @max(ry0, -render_off_y);
    const cx1 = @min(rx1, fb.width - render_off_x);
    const cy1 = @min(ry1, fb.height - render_off_y);
    if (cx1 <= cx0 or cy1 <= cy0) return;
    const pad_i: i32 = @intFromFloat(@min(pad, 4096));
    rx0 = @max(rx0, cx0 - pad_i);
    ry0 = @max(ry0, cy0 - pad_i);
    rx1 = @min(rx1, cx1 + pad_i);
    ry1 = @min(ry1, cy1 + pad_i);
    const mw: usize = @intCast(rx1 - rx0);
    const mh: usize = @intCast(ry1 - ry0);
    if (mw == 0 or mh == 0 or mw > 8192 or mh > 8192 or mw * mh > 16777216) {
        if (!inset) fillRectR(fb, box_x, box_y, box_w, box_h, it.color, it.radius);
        return;
    }
    if (!renderBudgetAcquire(mw * mh * @sizeOf(f32))) return;
    defer renderBudgetRelease(mw * mh * @sizeOf(f32));
    const raw = c.malloc(mw * mh * @sizeOf(f32)) orelse return;
    defer c.free(raw);
    const mask: [*]f32 = @ptrCast(@alignCast(raw));
    _ = c.memset(mask, 0, mw * mh * @sizeOf(f32));
    var shadow_sp: [3]f32 = .{ 0, 0, 0 };
    if (!inset) shadowParams(it, &shadow_sp);
    const scan_y0: usize = @intCast(@max(roundI(@floor(if (inset) @min(box_y, inner_y) else box_y)) - ry0, 0));
    const scan_y1: usize = @intCast(@min(roundI(@ceil(if (inset) @max(box_y + box_h, inner_y + inner_h) else box_y + box_h)) - ry0, @as(i32, @intCast(mh))));
    const scan_x0: usize = @intCast(@max(roundI(@floor(if (inset) @min(box_x, inner_x) else box_x)) - rx0, 0));
    const scan_x1: usize = @intCast(@min(roundI(@ceil(if (inset) @max(box_x + box_w, inner_x + inner_w) else box_x + box_w)) - rx0, @as(i32, @intCast(mw))));
    for (scan_y0..scan_y1) |yy| {
        if (!inset and it.radius <= 0.5) {
            const py0 = @as(f32, @floatFromInt(ry0 + @as(i32, @intCast(yy))));
            if (py0 >= box_y and py0 + 1 <= box_y + box_h) {
                const ix0 = @max(roundI(@ceil(box_x)) - rx0, 0);
                const ix1 = @min(roundI(@floor(box_x + box_w)) - rx0, @as(i32, @intCast(mw)));
                if (ix1 > ix0) @memset(mask[yy * mw + @as(usize, @intCast(ix0)) .. yy * mw + @as(usize, @intCast(ix1))], 1);
            }
        }
        for (scan_x0..scan_x1) |xx| {
            if (mask[yy * mw + xx] >= 1) continue;
            var cov: f32 = 0;
            for (0..2) |sy| {
                for (0..2) |sx| {
                    const px = @as(f32, @floatFromInt(rx0 + @as(i32, @intCast(xx)))) + 0.25 + @as(f32, @floatFromInt(sx)) * 0.5;
                    const py = @as(f32, @floatFromInt(ry0 + @as(i32, @intCast(yy)))) + 0.25 + @as(f32, @floatFromInt(sy)) * 0.5;
                    var inside = false;
                    if (inset) {
                        inside = insideRounded(px, py, box_x, box_y, box_w, box_h, it.radius) and !(inner_w > 0 and inner_h > 0 and insideRounded(px, py, inner_x, inner_y, inner_w, inner_h, inner_radius));
                    } else {
                        inside = insideRounded(px, py, box_x, box_y, box_w, box_h, it.radius);
                    }
                    if (inside) cov += 0.25;
                }
            }
            mask[yy * mw + xx] = cov;
        }
    }
    if (!blurMask(mask, mw, mh, blur / 2.0)) return;
    const base_a: f32 = @floatFromInt(it.color & 0xFF);
    var fy = cy0;
    while (fy < cy1) : (fy += 1) {
        var fx = cx0;
        while (fx < cx1) : (fx += 1) {
            const px = @as(f32, @floatFromInt(fx)) + 0.5;
            const py = @as(f32, @floatFromInt(fy)) + 0.5;
            if (inset) {
                if (!insideRounded(px, py, box_x, box_y, box_w, box_h, it.radius)) continue;
            } else {
                const off_x = shadow_sp[0];
                const off_y = shadow_sp[1];
                const spread = shadow_sp[2];
                const br = if (it.radius > spread) it.radius - spread else 0;
                if (insideRounded(px, py, it.x + off_x, y + off_y, it.w - spread * 2, it.h - spread * 2, br)) continue;
            }
            const m = mask[@as(usize, @intCast(fy - ry0)) * mw + @as(usize, @intCast(fx - rx0))];
            if (m <= 0.001) continue;
            const a: u32 = @intFromFloat(@min(255, m * base_a + 0.5));
            if (a == 0) continue;
            blendPixel(fb, fx, fy, (it.color & 0xFFFFFF00) | a);
        }
    }
}
fn scalePackedMixedPos(code: f32, scale: f32) f32 {
    var pct: f32 = 0;
    var px: f32 = 0;
    if (!if_gradient_mixed_parts(code, &pct, &px)) return code;
    return if_gradient_pack_mixed(pct, px * scale);
}
fn scaleGradientCenter(v: f32, scale: f32) f32 {
    if (v >= 20000 and v < 17020000) return scalePackedMixedPos(v, scale);
    if (v < 0) return -((-v - 1) * scale) - 1;
    return v;
}
fn parseGradientScaled(text: [*:0]const u8, physical_font_size: f32, grad: *Gradient) bool {
    const scale = currentRenderScale();
    const css_font: f32 = if (physical_font_size > 0) physical_font_size / scale else 16;
    _ = c.memset(grad, 0, @sizeOf(Gradient));
    if (if_gradient_parse(text, css_font, grad) != 0) return false;
    if (scale != 1) {
        const n: usize = @intCast(@min(@max(grad.stop_count, 0), 16));
        for (0..n) |i| {
            var out_pos: f32 = grad.stops[i].pos;
            var out_kind: c_int = grad.stops[i].pos_kind;
            if (if_gradient_scale_stop_pos(grad.stops[i].pos, grad.stops[i].pos_kind, scale, &out_pos, &out_kind)) {
                grad.stops[i].pos = out_pos;
                grad.stops[i].pos_kind = out_kind;
            }
        }
        grad.cx = scaleGradientCenter(grad.cx, scale);
        grad.cy = scaleGradientCenter(grad.cy, scale);
        if (if_gradient_center2_in_rx(grad.kind)) {
            if (if_gradient_center2_stored(grad.shape, grad.rx)) grad.rx = if_gradient_scale_center2(grad.rx, scale);
        } else if (if_gradient_center2_stored(grad.shape, grad.angle_deg)) {
            grad.angle_deg = if_gradient_scale_center2(grad.angle_deg, scale);
        }
        if (grad.size_kind == 10) {
            grad.shape = if_gradient_scale_shape_size_branch(grad.shape, scale);
        } else {
            const center_code: c_int = (grad.shape >> 10) & 0x3FFFF;
            const center_coarse = ((grad.shape >> 30) & 1) != 0;
            if (center_code != 0 or center_coarse) {
                const scaled_code = if_gradient_scale_center_code(center_code, center_coarse, scale);
                if (scaled_code >= 0 and scaled_code <= 0x3FFFF) {
                    grad.shape = (grad.shape & ~@as(c_int, 0x0FFFFC00)) | ((scaled_code & 0x3FFFF) << 10);
                }
            }
        }
        if (grad.size_kind == 4) {
            grad.rx *= scale;
            grad.ry *= scale;
        } else if (grad.size_kind == 6) {
            grad.rx = scalePackedMixedPos(grad.rx, scale);
            grad.ry = scalePackedMixedPos(grad.ry, scale);
        } else if (grad.size_kind == 7) {
            grad.rx = scalePackedMixedPos(grad.rx, scale);
            grad.ry = if_gradient_scale_size_branch(grad.ry, scale);
        } else if (grad.size_kind == 8 or grad.size_kind == 9 or grad.size_kind == 10) {
            grad.rx = scalePackedMixedPos(grad.rx, scale);
            grad.ry = scalePackedMixedPos(grad.ry, scale);
            grad.angle_deg = if_gradient_scale_size_branch(grad.angle_deg, scale);
        }
    }
    return true;
}
fn roundedRectSdf(px: f32, py: f32, x: f32, y: f32, w: f32, h: f32, radius_in: f32) f32 {
    var radius = radius_in;
    if (radius > w / 2.0) radius = w / 2.0;
    if (radius > h / 2.0) radius = h / 2.0;
    if (!(radius >= 0)) radius = 0;
    const qx = @abs(px - (x + w / 2.0)) - (w / 2.0 - radius);
    const qy = @abs(py - (y + h / 2.0)) - (h / 2.0 - radius);
    const ax = @max(qx, 0);
    const ay = @max(qy, 0);
    return @sqrt(ax * ax + ay * ay) + @min(@max(qx, qy), 0) - radius;
}
fn drawGradientItem(fb: *abi.Framebuffer, it: *const abi.DrawItem, y: f32) void {
    const text = it.text orelse return;
    var grad: Gradient = undefined;
    if (!parseGradientScaled(text, it.font_size, &grad)) return;
    const x0 = @max(roundI(@floor(it.x)), -render_off_x);
    const y0 = @max(roundI(@floor(y)), -render_off_y);
    const x1 = @min(roundI(@ceil(it.x + it.w)), fb.width - render_off_x);
    const y1 = @min(roundI(@ceil(y + it.h)), fb.height - render_off_y);
    if (x1 <= x0 or y1 <= y0) return;
    const area: i64 = @as(i64, x1 - x0) * @as(i64, y1 - y0);
    const css_area = @as(f64, @floatFromInt(area)) / (@as(f64, currentRenderScale()) * @as(f64, currentRenderScale()));
    const step: i32 = if (css_area > 8000000) @as(i32, 4) else if (css_area > 2000000) @as(i32, 2) else @as(i32, 1);
    var fy: i32 = y0;
    while (fy < y1) : (fy += step) {
        var fx: i32 = x0;
        while (fx < x1) : (fx += step) {
            const px = @as(f32, @floatFromInt(fx)) + 0.5 - it.x;
            const py = @as(f32, @floatFromInt(fy)) + 0.5 - y;
            const cov = if (step == 1) roundedRectCoverage(fx, fy, it.x, y, it.w, it.h, it.radius) else if (insideRounded(px + it.x, py + y, it.x, y, it.w, it.h, it.radius)) @as(f32, 1) else 0;
            if (cov <= 0) continue;
            var col = if_gradient_sample(&grad, px, py, it.w, it.h);
            const oa = it.color & 0xFF;
            const ga: u32 = @intFromFloat(@as(f32, @floatFromInt(col & 0xFF)) * cov * @as(f32, @floatFromInt(oa)) / 255.0 + 0.5);
            if (ga == 0) continue;
            col = (col & 0xFFFFFF00) | ga;
            if (step == 1) {
                blendPixel(fb, fx, fy, col);
            } else {
                fillRect(fb, @floatFromInt(fx), @floatFromInt(fy), @floatFromInt(step), @floatFromInt(step), col);
            }
        }
    }
}
fn drawFilterItem(fb: *abi.Framebuffer, it: *const abi.DrawItem, y: f32) void {
    const text = it.text orelse return;
    var filters: [16]CssFilter = undefined;
    var n: usize = 0;
    if (if_filter_parse(text, if (it.font_size > 0) it.font_size else 16, &filters, 16, &n) != 0 or n == 0) return;
    if (n > 16) n = 16;
    scaleFilterAmounts(&filters, n);
    const x0 = @max(roundI(it.x), -render_off_x);
    const y0 = @max(roundI(y), -render_off_y);
    const x1 = @min(roundI(it.x + it.w), fb.width - render_off_x);
    const y1 = @min(roundI(y + it.h), fb.height - render_off_y);
    if (x1 <= x0 or y1 <= y0) return;
    const dw: usize = @intCast(x1 - x0);
    const dh: usize = @intCast(y1 - y0);
    if (dw * dh > 16777216) return;
    var ext_f: f32 = 0;
    for (0..n) |fi| {
        const f = filters[fi];
        if (f.kind == 0 and f.amount == f.amount) ext_f += @min(@abs(f.amount) * 3 + 2, 258);
        if (f.kind == 9 and f.blur == f.blur) ext_f += @min(@abs(f.blur) * 1.5 + 2, 258);
    }
    var ext: usize = @intFromFloat(@min(ext_f, 2048));
    while (ext > 0 and (dw + ext * 2) * (dh + ext * 2) > 16777216) ext /= 2;
    const w = dw + ext * 2;
    const h = dh + ext * 2;
    if (!renderBudgetAcquire(w * h * @sizeOf(u32))) return;
    defer renderBudgetRelease(w * h * @sizeOf(u32));
    const raw = c.malloc(w * h * @sizeOf(u32)) orelse return;
    defer c.free(raw);
    const buf: [*]u32 = @ptrCast(@alignCast(raw));
    if (ext > 0) {
        _ = c.memset(buf, 0, ext * w * @sizeOf(u32));
        _ = c.memset(buf + (dh + ext) * w, 0, ext * w * @sizeOf(u32));
        for (0..dh) |yy| {
            _ = c.memset(buf + (yy + ext) * w, 0, ext * @sizeOf(u32));
            _ = c.memset(buf + (yy + ext) * w + ext + dw, 0, ext * @sizeOf(u32));
        }
    }
    const pixels = fb.pixels orelse return;
    for (0..dh) |yy| {
        _ = c.memcpy(buf + (yy + ext) * w + ext, pixels + @as(usize, @intCast(y0 + @as(i32, @intCast(yy)) + render_off_y)) * @as(usize, @intCast(fb.width)) + @as(usize, @intCast(x0 + render_off_x)), dw * @sizeOf(u32));
    }
    if (if_filter_apply_image(&filters, n, buf, @intCast(w), @intCast(h)) != 0) return;
    if (clip_len == 0) {
        for (0..dh) |yy| {
            _ = c.memcpy(pixels + @as(usize, @intCast(y0 + @as(i32, @intCast(yy)) + render_off_y)) * @as(usize, @intCast(fb.width)) + @as(usize, @intCast(x0 + render_off_x)), buf + (yy + ext) * w + ext, dw * @sizeOf(u32));
        }
        return;
    }
    for (0..dh) |yy| {
        for (0..dw) |xx| {
            const fx = x0 + @as(i32, @intCast(xx));
            const fy = y0 + @as(i32, @intCast(yy));
            if (clip_len > 0 and !clipAllows(@as(f32, @floatFromInt(fx)) + 0.5, @as(f32, @floatFromInt(fy)) + 0.5 + render_scroll)) continue;
            pixels[@as(usize, @intCast(fy + render_off_y)) * @as(usize, @intCast(fb.width)) + @as(usize, @intCast(fx + render_off_x))] = buf[(yy + ext) * w + xx + ext];
        }
    }
}
fn drawRotatedItem(fb: *abi.Framebuffer, it: *const abi.DrawItem, y: f32) void {
    const ang = @as(f64, it.font_size) * 3.141592653589793 / 180.0;
    const ca = cos(ang);
    const sa = sin(ang);
    const cx = @as(f64, it.x) + @as(f64, it.w) / 2.0;
    const cy = @as(f64, y) + @as(f64, it.h) / 2.0;
    const hw = @as(f64, it.w) / 2.0;
    const hh = @as(f64, it.h) / 2.0;
    const ext_x = @abs(hw * ca) + @abs(hh * sa);
    const ext_y = @abs(hw * sa) + @abs(hh * ca);
    const x0 = @max(roundI(@floatCast(cx - ext_x)), -render_off_x);
    const y0 = @max(roundI(@floatCast(cy - ext_y)), -render_off_y);
    const x1 = @min(roundI(@floatCast(cx + ext_x)), fb.width - render_off_x);
    const y1 = @min(roundI(@floatCast(cy + ext_y)), fb.height - render_off_y);
    const thickness: f32 = if (it.font_weight > 0) @as(f32, @floatFromInt(it.font_weight)) / 100.0 * currentRenderScale() else 0;
    var fy = y0;
    while (fy < y1) : (fy += 1) {
        var fx = x0;
        while (fx < x1) : (fx += 1) {
            const dx = @as(f64, @floatFromInt(fx)) + 0.5 - cx;
            const dy = @as(f64, @floatFromInt(fy)) + 0.5 - cy;
            const lx: f32 = @floatCast(dx * ca + dy * sa + hw);
            const ly: f32 = @floatCast(-dx * sa + dy * ca + hh);
            if (!insideRounded(lx, ly, 0, 0, it.w, it.h, it.radius)) continue;
            if (thickness > 0) {
                const inner_r = if (it.radius > thickness) it.radius - thickness else 0;
                if (insideRounded(lx, ly, thickness, thickness, it.w - thickness * 2, it.h - thickness * 2, inner_r)) continue;
            }
            blendPixel(fb, fx, fy, it.color);
        }
    }
}

const AffineEnc = struct { m: [9]f32, ox: f32, oy: f32, ow: f32, oh: f32 };
fn startsWith2(text: [*]const u8, a: u8, b: u8) bool {
    return text[0] == a and text[1] == b;
}
fn parseAffineEnc(text: ?[*:0]const u8) ?AffineEnc {
    const t = text orelse return null;
    var q: [*]const u8 = t;
    if (!startsWith2(q, 'A', ' ')) {
        var found = false;
        var scan: usize = 0;
        while (q[0] != 0 and scan < 65536) : ({
            q += 1;
            scan += 1;
        }) {
            if (q[0] == ';' and startsWith2(q + 1, 'A', ' ')) {
                q += 1;
                found = true;
                break;
            }
        }
        if (!found) return null;
    }
    q += 2;
    var vals: [13]f32 = undefined;
    for (0..13) |i| {
        var end: [*]u8 = @constCast(q);
        vals[i] = @floatCast(c.strtod(@ptrCast(q), &end));
        if (@intFromPtr(end) == @intFromPtr(q)) return null;
        const lim: f32 = if (i == 2 or i == 5 or i >= 9) 1.0e8 else 1.0e7;
        if (!(vals[i] > -lim and vals[i] < lim)) return null;
        q = end;
    }
    return .{ .m = .{ vals[0], vals[1], vals[2], vals[3], vals[4], vals[5], vals[6], vals[7], vals[8] }, .ox = vals[9], .oy = vals[10], .ow = vals[11], .oh = vals[12] };
}
const AffineCacheEntry = struct {
    ptr: usize = 0,
    off: usize = 0,
    len: usize = 0,
    valid: bool = false,
    enc: ?AffineEnc = null,
    bytes: [512]u8 = @splat(0),
};
var affine_cache: [32]AffineCacheEntry = @splat(.{});
var affine_cache_next: usize = 0;
fn affineEncFor(it: *const abi.DrawItem) ?AffineEnc {
    const src: ?[*:0]const u8 = switch (it.kind) {
        1, 5, 20 => it.image_url,
        0, 2, 3, 4, 6, 8, 9, 11, 13, 16, 18 => it.text,
        else => null,
    };
    const text = src orelse return null;
    for (&affine_cache) |*e| {
        if (!e.valid or e.ptr != @intFromPtr(text) or e.len == 0) continue;
        var same = true;
        for (0..e.off) |i| {
            if (text[i] == 0) {
                same = false;
                break;
            }
            if (text[i] == ';' and startsWith2(text + i + 1, 'A', ' ')) {
                same = false;
                break;
            }
        }
        if (!same) continue;
        if (e.off > 0 and !(text[e.off - 1] == ';' and startsWith2(text + e.off, 'A', ' '))) continue;
        for (0..e.len) |i| {
            if (text[e.off + i] == 0 or text[e.off + i] != e.bytes[i]) {
                same = false;
                break;
            }
        }
        if (!same) continue;
        if (text[e.off + e.len] != 0) continue;
        return e.enc;
    }
    const enc = parseAffineEnc(text);
    var off: usize = 0;
    var found = false;
    if (startsWith2(text, 'A', ' ')) {
        found = true;
    } else {
        var scan: usize = 0;
        while (text[scan] != 0 and scan < 65536) : (scan += 1) {
            if (text[scan] == ';' and startsWith2(text + scan + 1, 'A', ' ')) {
                off = scan + 1;
                found = true;
                break;
            }
        }
    }
    if (!found) off = 0;
    if (found or enc == null) {
        const e = &affine_cache[affine_cache_next];
        affine_cache_next = (affine_cache_next + 1) % affine_cache.len;
        var len: usize = 0;
        while (len < e.bytes.len and text[off + len] != 0) : (len += 1) e.bytes[len] = text[off + len];
        if (len < e.bytes.len and len > 0) {
            e.ptr = @intFromPtr(text);
            e.off = off;
            e.len = len;
            e.enc = enc;
            e.valid = true;
        } else {
            e.valid = false;
        }
    }
    return enc;
}
fn scaledAffineEnc(enc: AffineEnc) AffineEnc {
    const scale = currentRenderScale();
    if (scale == 1) return enc;
    return .{
        .m = .{ enc.m[0], enc.m[1], enc.m[2] * scale, enc.m[3], enc.m[4], enc.m[5] * scale, enc.m[6] / scale, enc.m[7] / scale, enc.m[8] },
        .ox = enc.ox * scale,
        .oy = enc.oy * scale,
        .ow = enc.ow * scale,
        .oh = enc.oh * scale,
    };
}
fn glyphAlphaAt(cp: u32, gx: f32, gy: f32, font_size: f32, weight: c_int, lx: f32, ly: f32) u32 {
    if (cp == 32 or cp == 160 or cp == 0x200B or cp == 0xFEFF) return 0;
    const entry = cachedGlyph(cp, font_size, weight, 0, 0);
    if ((entry.state & 32) != 0 and entry.pixels != null and entry.width > 0 and entry.height > 0) {
        const baseline = gy + baselineOffsetFor(.{}, weight, font_size);
        const ox: i32 = roundI(gx) + entry.left;
        const oy: i32 = roundI(baseline) - entry.top;
        const col: i32 = roundI(@floor(lx)) - ox;
        const row: i32 = roundI(@floor(ly)) - oy;
        if (col < 0 or row < 0 or col >= entry.width or row >= entry.height) return 0;
        return entry.pixels.?[@as(usize, @intCast(row)) * @as(usize, @intCast(entry.width)) + @as(usize, @intCast(col))];
    }
    const advance = glyphAdvance(cp, font_size, weight);
    if (!(advance > 0) or !(font_size > 0)) return 0;
    const pw = advance / 6.0;
    const ph = font_size / 7.0;
    const passes: usize = if (weight >= 600) 2 else 1;
    var bold_dx = pw * 0.7;
    if (bold_dx < 1.0) bold_dx = 1.0;
    for (0..passes) |pass| {
        const ox = gx + if (pass != 0) bold_dx else 0;
        if (cp >= 32 and cp <= 126) {
            if (lx < ox or ly < gy) continue;
            const col_f = (lx - ox) / pw;
            const row_f = (ly - gy) / ph;
            if (!(col_f < 5) or !(row_f < 7)) continue;
            const col: usize = @intFromFloat(col_f);
            const row: usize = @intFromFloat(row_f);
            if (col < 5 and row < 7 and (glyphs[cp - 32][row] >> @intCast(4 - col)) & 1 != 0) return 255;
        } else {
            const bw = advance * 0.85;
            const bh = font_size * 0.75;
            const by = gy + font_size * 0.12;
            const t = if (pw < 1.0) @as(f32, 1.0) else pw;
            if (lx >= ox and lx < ox + bw and ly >= by and ly < by + bh) {
                if (ly < by + t or ly >= by + bh - t or lx < ox + t or lx >= ox + bw - t) return 255;
            }
        }
    }
    return 0;
}
fn textAlphaAt(it: *const abi.DrawItem, enc: AffineEnc, lx: f32, ly: f32, text_len: usize) u32 {
    const text = it.text orelse return 0;
    if (ly < enc.oy - it.font_size * 0.5 or ly > enc.oy + it.font_size * 1.5) return 0;
    if (lx < enc.ox - it.font_size) return 0;
    var cx = enc.ox;
    var q: [*]const u8 = text;
    var remaining = text_len;
    var best: u32 = 0;
    while (remaining > 0) {
        var cp: u32 = 0;
        var adv = if_utf8_decode(q, remaining, &cp);
        if (adv == 0) {
            adv = 1;
            cp = 0xFFFD;
        }
        if (cp == 9) {
            cx += glyphAdvance(32, it.font_size, it.font_weight) * 4.0;
        } else {
            const gw = glyphAdvance(cp, it.font_size, it.font_weight);
            if (lx >= cx - it.font_size and lx <= cx + gw + it.font_size) {
                const a = glyphAlphaAt(cp, cx, enc.oy, it.font_size, it.font_weight, lx, ly);
                if (a > best) best = a;
                if (best >= 255) return 255;
            }
            cx += gw;
            if (cx > lx + it.font_size * 2) break;
        }
        q += adv;
        remaining -= @min(adv, remaining);
    }
    return best;
}
fn originsSorted(origins: [*]f32, count: usize) bool {
    if (count < 2) return true;
    for (1..count) |i| {
        if (origins[i] < origins[i - 1]) return false;
    }
    return true;
}
fn shapedTextSample(it: *const abi.DrawItem, spec: FontSpec, var_hash: u32, shaped: [*]ShapedGlyph, count: usize, origins: [*]f32, sorted: bool, baseline: f32, lx: f32, ly: f32, out: *[4]f32) void {
    out.* = .{ 0, 0, 0, 0 };
    var lo: usize = 0;
    var hi: usize = count;
    if (sorted and count > 32) {
        const reach = @max(it.font_size, 1) * 3;
        var a: usize = 0;
        var b: usize = count;
        while (a < b) {
            const mid = (a + b) / 2;
            if (origins[mid] < lx - reach) a = mid + 1 else b = mid;
        }
        lo = a;
        a = lo;
        b = count;
        while (a < b) {
            const mid = (a + b) / 2;
            if (origins[mid] <= lx + reach) a = mid + 1 else b = mid;
        }
        hi = a;
    }
    for (lo..hi) |i| {
        const g = shaped[i];
        if (g.glyph_id == 0 or g.codepoint == 32 or g.codepoint == 160 or g.codepoint == 9 or isFormatCpR(g.codepoint)) continue;
        const entry = shapedBitmap(g.font_index, g.glyph_id, it.font_size, it.font_weight, spec.style, 0, 0, spec.flags, var_hash);
        if ((entry.state & 2) == 0 or entry.pixels == null) continue;
        const ox: i32 = roundI(origins[i] + g.x_offset) + entry.left;
        const oy: i32 = roundI(baseline + g.y_offset) - entry.top;
        const col: i32 = roundI(@floor(lx)) - ox;
        const row: i32 = roundI(@floor(ly)) - oy;
        if (col < 0 or row < 0 or col >= entry.width or row >= entry.height) continue;
        const src = entry.pixels.?;
        if ((entry.state & 4) != 0) {
            const off = @as(usize, @intCast(row * shapedEntryStride(entry) + col * 4));
            const a: f32 = @floatFromInt(src[off + 3]);
            if (a <= 0) continue;
            const inv = 1.0 - out[3] / 255.0;
            out[0] += @as(f32, @floatFromInt(src[off])) * a / 255.0 * inv;
            out[1] += @as(f32, @floatFromInt(src[off + 1])) * a / 255.0 * inv;
            out[2] += @as(f32, @floatFromInt(src[off + 2])) * a / 255.0 * inv;
            out[3] += a * inv;
        } else {
            const cov: f32 = @floatFromInt(src[@as(usize, @intCast(row * shapedEntryStride(entry) + col))]);
            if (cov <= 0) continue;
            const inv = 1.0 - out[3] / 255.0;
            out[0] += @as(f32, @floatFromInt((it.color >> 24) & 0xFF)) * cov / 255.0 * inv;
            out[1] += @as(f32, @floatFromInt((it.color >> 16) & 0xFF)) * cov / 255.0 * inv;
            out[2] += @as(f32, @floatFromInt((it.color >> 8) & 0xFF)) * cov / 255.0 * inv;
            out[3] += cov * inv;
        }
    }
}

fn parseClipText(it: *const abi.DrawItem, box: *[4]f32, grad_buf: []u8) ?[*:0]const u8 {
    const raw = it.image_url orelse return null;
    var seps: [2]usize = .{ 0, 0 };
    var nsep: usize = 0;
    var i: usize = 0;
    while (i < 65536 and raw[i] != 0 and nsep < 2) : (i += 1) {
        if (raw[i] == 2) {
            seps[nsep] = i;
            nsep += 1;
        }
    }
    if (nsep < 2) return null;
    var q: [*]const u8 = raw + seps[0] + 1;
    if (!startsWith2(q, 'G', ' ')) return null;
    q += 2;
    for (0..4) |vi| {
        var end: [*]u8 = @constCast(q);
        box[vi] = @floatCast(c.strtod(@ptrCast(q), &end));
        if (@intFromPtr(end) == @intFromPtr(q)) return null;
        q = end;
    }
    const grad_start = raw + seps[1] + 1;
    var glen: usize = 0;
    while (glen < grad_buf.len and grad_start[glen] != 0) glen += 1;
    var gi: usize = 0;
    while (gi + 2 < glen) : (gi += 1) {
        if (grad_start[gi] == ';' and grad_start[gi + 1] == 'A' and grad_start[gi + 2] == ' ') {
            glen = gi;
            break;
        }
    }
    if (glen >= grad_buf.len) glen = grad_buf.len - 1;
    _ = c.memcpy(grad_buf.ptr, grad_start, glen);
    grad_buf[glen] = 0;
    return @ptrCast(grad_buf.ptr);
}
fn drawGradientText(fb: *abi.Framebuffer, it: *const abi.DrawItem, y: f32) void {
    var box: [4]f32 = undefined;
    defer resetVariation(.{});
    var grad_buf: [2048]u8 = undefined;
    const grad_text = parseClipText(it, &box, &grad_buf) orelse return;
    var grad: Gradient = undefined;
    if (!parseGradientScaled(grad_text, it.font_size, &grad)) return;
    {
        const scale = currentRenderScale();
        box[0] *= scale;
        box[1] *= scale;
        box[2] *= scale;
        box[3] *= scale;
    }
    const bw = if (box[2] > 0) box[2] else it.w;
    const bh = if (box[3] > 0) box[3] else it.font_size;
    const scroll = it.y - y;
    var spec_buf: [1024]u8 = undefined;
    const spec = parseFontSpec(it, &spec_buf);
    applyVariation(spec, it.font_weight, it.font_size / currentRenderScale());
    var glyphs_opt: ?[*]ShapedGlyph = null;
    var count: usize = 0;
    var glyphs_slot: i64 = -1;
    var origins: ?[*]f32 = null;
    defer {
        if (glyphs_slot >= 0) shapeTextRelease(glyphs_slot) else if (glyphs_opt) |g| c.free(@ptrCast(g));
    }
    defer if (origins) |o| c.free(@ptrCast(o));
    const shaped_ok = shapeText(it, spec, &glyphs_opt, &count, &glyphs_slot);
    if (shaped_ok) {
        if (c.malloc(@max(count, 1) * @sizeOf(f32))) |raw| {
            origins = @ptrCast(@alignCast(raw));
            var pen = it.x;
            for (0..count) |gi| {
                origins.?[gi] = pen;
                const g = glyphs_opt.?[gi];
                if (g.codepoint == 9) {
                    pen += measureShaped(" ", it.font_size, it.font_weight, spec) * 4.0;
                } else {
                    pen += g.x_advance;
                    if (g.codepoint == ' ') pen += spec.word;
                    if (gi + 1 < count and glyphs_opt.?[gi + 1].cluster != g.cluster) pen += spec.letter;
                }
            }
        }
    }
    const x0 = @max(roundI(it.x - 2), -render_off_x);
    const y0 = @max(roundI(y - it.font_size * 0.3), -render_off_y);
    const x1 = @min(roundI(it.x + it.w + 2), fb.width - render_off_x);
    const y1 = @min(roundI(y + it.font_size * 1.3), fb.height - render_off_y);
    const baseline = y + baselineOffsetFor(spec, it.font_weight, it.font_size);
    const origins_sorted = if (origins) |o| originsSorted(o, count) else false;
    const grad_text_var_hash = variationHash(spec);
    const fake_enc = AffineEnc{ .m = .{ 1, 0, 0, 0, 1, 0, 0, 0, 1 }, .ox = it.x, .oy = it.y, .ow = it.w, .oh = it.h };
    var fy = y0;
    while (fy < y1) : (fy += 1) {
        var fx = x0;
        while (fx < x1) : (fx += 1) {
            var cov: f32 = 0;
            if (shaped_ok and glyphs_opt != null and origins != null) {
                var acc: [4]f32 = undefined;
                shapedTextSample(it, spec, grad_text_var_hash, glyphs_opt.?, count, origins.?, origins_sorted, baseline, @as(f32, @floatFromInt(fx)) + 0.5, @as(f32, @floatFromInt(fy)) + 0.5, &acc);
                cov = acc[3];
            } else {
                cov = @floatFromInt(textAlphaAt(it, fake_enc, @as(f32, @floatFromInt(fx)) + 0.5, @as(f32, @floatFromInt(fy)) + 0.5 + scroll, if (it.text) |t| c.strlen(t) else 0));
            }
            if (cov <= 0.5) continue;
            var col = if_gradient_sample(&grad, @as(f32, @floatFromInt(fx)) + 0.5 - box[0], @as(f32, @floatFromInt(fy)) + 0.5 + scroll - box[1], bw, bh);
            const a: u32 = @intFromFloat(@as(f32, @floatFromInt(col & 0xFF)) * cov / 255.0 * @as(f32, @floatFromInt(it.color & 0xFF)) / 255.0 + 0.5);
            if (a == 0) continue;
            col = (col & 0xFFFFFF00) | a;
            blendPixel(fb, fx, fy, col);
        }
    }
}
fn drawAffineItem(fb: *abi.Framebuffer, it: *const abi.DrawItem, y: f32, enc: AffineEnc) void {
    const scroll = it.y - y;
    var expand: f32 = 0;
    if (it.kind == 4 or it.kind == 8) {
        const m0 = enc.m;
        const scale = @max(@max(@sqrt(m0[0] * m0[0] + m0[3] * m0[3]), @sqrt(m0[1] * m0[1] + m0[4] * m0[4])), @max(@sqrt(m0[0] * m0[0] + m0[1] * m0[1]), @sqrt(m0[3] * m0[3] + m0[4] * m0[4])));
        expand = ((if (it.font_size > 0) it.font_size else 0) * 2.5 + 2) * @max(scale, 0.001);
    } else if (it.kind == 1 or it.kind == 20) {
        expand = it.font_size * 0.6;
    }
    const x0 = @max(roundI(it.x - expand), -render_off_x);
    const y0 = @max(roundI(y - expand), -render_off_y);
    const x1 = @min(roundI(it.x + it.w + expand), fb.width - render_off_x);
    const y1 = @min(roundI(y + it.h + expand), fb.height - render_off_y);
    if (x1 <= x0 or y1 <= y0) return;
    var shadow_mask: ?[*]f32 = null;
    var shadow_mw: usize = 0;
    var shadow_mh: usize = 0;
    var shadow_rx0: i32 = 0;
    var shadow_ry0: i32 = 0;
    var shadow_border_x: f32 = 0;
    var shadow_border_y: f32 = 0;
    var shadow_border_w: f32 = 0;
    var shadow_border_h: f32 = 0;
    var shadow_border_r: f32 = 0;
    var shadow_budget_bytes: usize = 0;
    defer {
        if (shadow_mask) |sm| c.free(@ptrCast(sm));
        if (shadow_budget_bytes > 0) renderBudgetRelease(shadow_budget_bytes);
    }
    if (it.kind == 4 or it.kind == 8) {
        const blur = if (it.font_size > 0) it.font_size else 0;
        const pad = blur * 2.5 + 2;
        var sp: [3]f32 = undefined;
        shadowParams(it, &sp);
        const pv0 = sp[0];
        const pv1 = sp[1];
        const spread = sp[2];
        var inner_x: f32 = 0;
        var inner_y: f32 = 0;
        var inner_w: f32 = 0;
        var inner_h: f32 = 0;
        var inner_r: f32 = 0;
        if (it.kind == 8) {
            shadow_border_x = enc.ox;
            shadow_border_y = enc.oy;
            shadow_border_w = enc.ow;
            shadow_border_h = enc.oh;
            shadow_border_r = it.radius;
            inner_x = enc.ox + pv0 + spread;
            inner_y = enc.oy + pv1 + spread;
            inner_w = enc.ow - spread * 2;
            inner_h = enc.oh - spread * 2;
            inner_r = if (it.radius > spread) it.radius - spread else 0;
        } else {
            shadow_border_x = enc.ox + pv0;
            shadow_border_y = enc.oy + pv1;
            shadow_border_w = enc.ow - spread * 2;
            shadow_border_h = enc.oh - spread * 2;
            shadow_border_r = if (it.radius > spread) it.radius - spread else 0;
        }
        shadow_rx0 = roundI(@floor(enc.ox - pad));
        shadow_ry0 = roundI(@floor(enc.oy - pad));
        const shadow_rx1: i32 = roundI(@ceil(enc.ox + enc.ow + pad));
        const shadow_ry1: i32 = roundI(@ceil(enc.oy + enc.oh + pad));
        if (shadow_rx1 > shadow_rx0 and shadow_ry1 > shadow_ry0) {
            shadow_mw = @intCast(shadow_rx1 - shadow_rx0);
            shadow_mh = @intCast(shadow_ry1 - shadow_ry0);
            if (shadow_mw <= 8192 and shadow_mh <= 8192 and shadow_mw * shadow_mh <= 16777216 and renderBudgetAcquire(shadow_mw * shadow_mh * @sizeOf(f32))) {
                shadow_budget_bytes = shadow_mw * shadow_mh * @sizeOf(f32);
                if (c.calloc(shadow_mw * shadow_mh, @sizeOf(f32))) |raw| {
                    shadow_mask = @ptrCast(@alignCast(raw));
                    const sm = shadow_mask.?;
                    const scan_lo_x = if (it.kind == 8) @min(enc.ox, inner_x) else enc.ox;
                    const scan_lo_y = if (it.kind == 8) @min(enc.oy, inner_y) else enc.oy;
                    const scan_hi_x = if (it.kind == 8) @max(enc.ox + enc.ow, inner_x + inner_w) else enc.ox + enc.ow;
                    const scan_hi_y = if (it.kind == 8) @max(enc.oy + enc.oh, inner_y + inner_h) else enc.oy + enc.oh;
                    const scan_x0: usize = @intCast(@max(roundI(@floor(scan_lo_x)) - shadow_rx0, 0));
                    const scan_y0: usize = @intCast(@max(roundI(@floor(scan_lo_y)) - shadow_ry0, 0));
                    const scan_x1: usize = @intCast(@min(roundI(@ceil(scan_hi_x)) - shadow_rx0, @as(i32, @intCast(shadow_mw))));
                    const scan_y1: usize = @intCast(@min(roundI(@ceil(scan_hi_y)) - shadow_ry0, @as(i32, @intCast(shadow_mh))));
                    for (scan_y0..scan_y1) |yy| {
                        for (scan_x0..scan_x1) |xx| {
                            var cov: f32 = 0;
                            for (0..2) |sy2| {
                                for (0..2) |sx2| {
                                    const px = @as(f32, @floatFromInt(shadow_rx0 + @as(i32, @intCast(xx)))) + 0.25 + @as(f32, @floatFromInt(sx2)) * 0.5;
                                    const py = @as(f32, @floatFromInt(shadow_ry0 + @as(i32, @intCast(yy)))) + 0.25 + @as(f32, @floatFromInt(sy2)) * 0.5;
                                    var inside = insideRounded(px, py, enc.ox, enc.oy, enc.ow, enc.oh, it.radius);
                                    if (inside and it.kind == 8 and inner_w > 0 and inner_h > 0 and insideRounded(px, py, inner_x, inner_y, inner_w, inner_h, inner_r)) inside = false;
                                    if (inside) cov += 0.25;
                                }
                            }
                            sm[yy * shadow_mw + xx] = cov;
                        }
                    }
                    if (!blurMask(sm, shadow_mw, shadow_mh, blur / 2.0)) {
                        c.free(@ptrCast(sm));
                        shadow_mask = null;
                        renderBudgetRelease(shadow_budget_bytes);
                        shadow_budget_bytes = 0;
                    }
                }
            }
        }
    }
    var grad: Gradient = undefined;
    var have_grad = false;
    var clip_box: [4]f32 = .{ 0, 0, 0, 0 };
    if (it.kind == 5) {
        const text = it.text orelse return;
        if (!parseGradientScaled(text, it.font_size, &grad)) return;
        have_grad = true;
    } else if (it.kind == 20) {
        var grad_buf: [2048]u8 = undefined;
        const grad_text = parseClipText(it, &clip_box, &grad_buf) orelse return;
        const scale = currentRenderScale();
        clip_box[0] *= scale;
        clip_box[1] *= scale;
        clip_box[2] *= scale;
        clip_box[3] *= scale;
        if (!parseGradientScaled(grad_text, it.font_size, &grad)) return;
        have_grad = true;
    }
    var crop_x: f32 = 0;
    var crop_y: f32 = 0;
    var crop_w: f32 = 1;
    var crop_h: f32 = 1;
    if (it.kind == 2) {
        if (it.text) |crop_text| {
            if (!startsWith2(crop_text, 'A', ' ')) {
                var vals: [4]f32 = .{ 0, 0, 1, 1 };
                var q: [*]const u8 = crop_text;
                for (0..4) |i| {
                    var end: [*]u8 = @constCast(q);
                    vals[i] = @floatCast(c.strtod(@ptrCast(q), &end));
                    q = end;
                    if (q[0] == ',') q += 1;
                }
                if (vals[0] > -2 and vals[0] < 2 and vals[1] > -2 and vals[1] < 2 and vals[2] > 0 and vals[2] <= 1 and vals[3] > 0 and vals[3] <= 1) {
                    crop_x = vals[0];
                    crop_y = vals[1];
                    crop_w = vals[2];
                    crop_h = vals[3];
                }
            }
        }
    }
    var spec_buf: [1024]u8 = undefined;
    const spec = parseFontSpec(it, &spec_buf);
    applyVariation(spec, it.font_weight, it.font_size / currentRenderScale());
    defer resetVariation(spec);
    var shaped_glyphs: ?[*]ShapedGlyph = null;
    var shaped_count: usize = 0;
    var shaped_slot2: i64 = -1;
    var shaped_origins: ?[*]f32 = null;
    defer {
        if (shaped_slot2 >= 0) shapeTextRelease(shaped_slot2) else if (shaped_glyphs) |g| c.free(@ptrCast(g));
    }
    defer if (shaped_origins) |o| c.free(@ptrCast(o));
    if ((it.kind == 1 or it.kind == 20) and shapeText(it, spec, &shaped_glyphs, &shaped_count, &shaped_slot2)) {
        if (c.malloc(@max(shaped_count, 1) * @sizeOf(f32))) |raw| {
            shaped_origins = @ptrCast(@alignCast(raw));
            var pen = enc.ox;
            for (0..shaped_count) |gi| {
                shaped_origins.?[gi] = pen;
                const g = shaped_glyphs.?[gi];
                if (g.codepoint == 9) {
                    pen += measureShaped(" ", it.font_size, it.font_weight, spec) * 4.0;
                } else {
                    pen += g.x_advance;
                    if (g.codepoint == ' ') pen += spec.word;
                    if (gi + 1 < shaped_count and shaped_glyphs.?[gi + 1].cluster != g.cluster) pen += spec.letter;
                }
            }
        }
    }
    const shaped_sorted = if (shaped_origins) |o| originsSorted(o, shaped_count) else false;
    const item_text_len: usize = if (it.text) |t| c.strlen(t) else 0;
    const affine_var_hash = variationHash(spec);
    const affine_image: ?*ImageEntry = if (it.kind == 2) (if (it.image_url) |url| findImage(url) else null) else null;
    const m = enc.m;
    var fy = y0;
    while (fy < y1) : (fy += 1) {
        var fx = x0;
        while (fx < x1) : (fx += 1) {
            const px = @as(f32, @floatFromInt(fx)) + 0.5;
            const py = @as(f32, @floatFromInt(fy)) + 0.5 + scroll;
            const a11 = m[0] - m[6] * px;
            const a12 = m[1] - m[7] * px;
            const a21 = m[3] - m[6] * py;
            const a22 = m[4] - m[7] * py;
            const det = a11 * a22 - a12 * a21;
            if (!(@abs(det) >= 1e-12)) continue;
            const rx = px - m[2];
            const ry = py - m[5];
            const lx = (rx * a22 - a12 * ry) / det;
            const ly = (a11 * ry - rx * a21) / det;
            const local_px = @sqrt(@abs(det));
            const edge_cov: f32 = if (it.kind == 0 or it.kind == 2 or it.kind == 3 or it.kind == 5) @min(@max(0.5 - roundedRectSdf(lx, ly, enc.ox, enc.oy, enc.ow, enc.oh, it.radius) / @max(local_px, 0.001), 0), 1) else 1;
            switch (it.kind) {
                0 => {
                    if (edge_cov > 0) {
                        const av: u32 = @intFromFloat(@as(f32, @floatFromInt(it.color & 0xFF)) * edge_cov + 0.5);
                        if (av > 0) blendPixel(fb, fx, fy, (it.color & 0xFFFFFF00) | av);
                    }
                },
                3 => {
                    const thickness = if (it.font_size > 0) it.font_size else 1;
                    const inner_r = if (it.radius > thickness) it.radius - thickness else 0;
                    const inner_cov = @min(@max(0.5 - roundedRectSdf(lx, ly, enc.ox + thickness, enc.oy + thickness, enc.ow - thickness * 2, enc.oh - thickness * 2, inner_r) / @max(local_px, 0.001), 0), 1);
                    const cov = @max(edge_cov - inner_cov, 0);
                    if (cov > 0) {
                        const av: u32 = @intFromFloat(@as(f32, @floatFromInt(it.color & 0xFF)) * cov + 0.5);
                        if (av > 0) blendPixel(fb, fx, fy, (it.color & 0xFFFFFF00) | av);
                    }
                },
                5 => {
                    if (!have_grad) continue;
                    if (edge_cov <= 0) continue;
                    var col = if_gradient_sample(&grad, lx - enc.ox, ly - enc.oy, enc.ow, enc.oh);
                    const oa = it.color & 0xFF;
                    const ga: u32 = @intFromFloat(@as(f32, @floatFromInt(col & 0xFF)) * edge_cov * @as(f32, @floatFromInt(oa)) / 255.0 + 0.5);
                    if (ga == 0) continue;
                    col = (col & 0xFFFFFF00) | ga;
                    blendPixel(fb, fx, fy, col);
                },
                2 => {
                    if (edge_cov <= 0) continue;
                    const entry = affine_image orelse continue;
                    const src = entry.pixels orelse continue;
                    if (enc.ow <= 0 or enc.oh <= 0) continue;
                    const sw: f32 = @floatFromInt(entry.width);
                    const sh: f32 = @floatFromInt(entry.height);
                    var src_x = (crop_x + (lx - enc.ox) * crop_w / enc.ow) * sw - 0.5;
                    var src_y = (crop_y + (ly - enc.oy) * crop_h / enc.oh) * sh - 0.5;
                    if (src_x < 0) src_x = 0;
                    if (src_x > sw - 1) src_x = sw - 1;
                    if (src_y < 0) src_y = 0;
                    if (src_y > sh - 1) src_y = sh - 1;
                    const sx0: usize = @intFromFloat(src_x);
                    const sy0: usize = @intFromFloat(src_y);
                    const sx1: usize = if (sx0 + 1 < entry.width) sx0 + 1 else sx0;
                    const sy1: usize = if (sy0 + 1 < entry.height) sy0 + 1 else sy0;
                    const tx = src_x - @as(f32, @floatFromInt(sx0));
                    const ty = src_y - @as(f32, @floatFromInt(sy0));
                    var acc: [4]f32 = .{ 0, 0, 0, 0 };
                    const corners = [4][2]usize{ .{ sx0, sy0 }, .{ sx1, sy0 }, .{ sx0, sy1 }, .{ sx1, sy1 } };
                    const weights = [4]f32{ (1 - tx) * (1 - ty), tx * (1 - ty), (1 - tx) * ty, tx * ty };
                    for (0..4) |k| {
                        const off = (corners[k][1] * @as(usize, @intCast(entry.width)) + corners[k][0]) * 4;
                        const av: f32 = @floatFromInt(src[off + 3]);
                        acc[0] += @as(f32, @floatFromInt(src[off])) * av * weights[k];
                        acc[1] += @as(f32, @floatFromInt(src[off + 1])) * av * weights[k];
                        acc[2] += @as(f32, @floatFromInt(src[off + 2])) * av * weights[k];
                        acc[3] += av * weights[k];
                    }
                    if (acc[3] <= 0) continue;
                    const r: u32 = @intFromFloat(@min(255, acc[0] / acc[3] + 0.5));
                    const g: u32 = @intFromFloat(@min(255, acc[1] / acc[3] + 0.5));
                    const b: u32 = @intFromFloat(@min(255, acc[2] / acc[3] + 0.5));
                    const av: u32 = @intFromFloat(@min(255, acc[3] + 0.5) * edge_cov * @as(f32, @floatFromInt(it.color & 0xFF)) / 255.0);
                    if (av == 0) continue;
                    blendPixel(fb, fx, fy, (r << 24) | (g << 16) | (b << 8) | av);
                },
                4, 8 => {
                    const sm = shadow_mask orelse continue;
                    if (it.kind == 8) {
                        if (!insideRounded(lx, ly, shadow_border_x, shadow_border_y, shadow_border_w, shadow_border_h, shadow_border_r)) continue;
                    } else if (shadow_border_w > 0 and shadow_border_h > 0 and insideRounded(lx, ly, shadow_border_x, shadow_border_y, shadow_border_w, shadow_border_h, shadow_border_r)) continue;
                    const sx = lx - @as(f32, @floatFromInt(shadow_rx0)) - 0.5;
                    const sy = ly - @as(f32, @floatFromInt(shadow_ry0)) - 0.5;
                    const gx0: i32 = @intFromFloat(@floor(sx));
                    const gy0: i32 = @intFromFloat(@floor(sy));
                    const tx = sx - @as(f32, @floatFromInt(gx0));
                    const ty = sy - @as(f32, @floatFromInt(gy0));
                    var mv: f32 = 0;
                    for (0..2) |oy| {
                        for (0..2) |ox| {
                            const gx = gx0 + @as(i32, @intCast(ox));
                            const gy = gy0 + @as(i32, @intCast(oy));
                            if (gx < 0 or gy < 0 or gx >= @as(i32, @intCast(shadow_mw)) or gy >= @as(i32, @intCast(shadow_mh))) continue;
                            mv += sm[@as(usize, @intCast(gy)) * shadow_mw + @as(usize, @intCast(gx))] * (if (ox == 0) 1 - tx else tx) * (if (oy == 0) 1 - ty else ty);
                        }
                    }
                    if (mv <= 0.001) continue;
                    const av: u32 = @intFromFloat(@min(255, mv * @as(f32, @floatFromInt(it.color & 0xFF)) + 0.5));
                    if (av == 0) continue;
                    blendPixel(fb, fx, fy, (it.color & 0xFFFFFF00) | av);
                },
                1 => {
                    if (shaped_glyphs != null and shaped_origins != null) {
                        var acc: [4]f32 = .{ 0, 0, 0, 0 };
                        const baseline = enc.oy + baselineOffsetFor(spec, it.font_weight, it.font_size);
                        const offsets = [4][2]f32{ .{ -0.25, -0.25 }, .{ 0.25, -0.25 }, .{ -0.25, 0.25 }, .{ 0.25, 0.25 } };
                        for (offsets) |off| {
                            var sample: [4]f32 = undefined;
                            shapedTextSample(it, spec, affine_var_hash, shaped_glyphs.?, shaped_count, shaped_origins.?, shaped_sorted, baseline, lx + off[0], ly + off[1], &sample);
                            for (0..4) |ch| acc[ch] += sample[ch] / 4.0;
                        }
                        if (acc[3] <= 0.5) continue;
                        const r: u32 = @intFromFloat(@min(255, acc[0] * 255.0 / acc[3] + 0.5));
                        const g: u32 = @intFromFloat(@min(255, acc[1] * 255.0 / acc[3] + 0.5));
                        const b: u32 = @intFromFloat(@min(255, acc[2] * 255.0 / acc[3] + 0.5));
                        const av: u32 = @intFromFloat(@min(255, acc[3] * @as(f32, @floatFromInt(it.color & 0xFF)) / 255.0 + 0.5));
                        if (av == 0) continue;
                        blendPixel(fb, fx, fy, (r << 24) | (g << 16) | (b << 8) | av);
                    } else {
                        const cov = (textAlphaAt(it, enc, lx - 0.25, ly - 0.25, item_text_len) + textAlphaAt(it, enc, lx + 0.25, ly - 0.25, item_text_len) + textAlphaAt(it, enc, lx - 0.25, ly + 0.25, item_text_len) + textAlphaAt(it, enc, lx + 0.25, ly + 0.25, item_text_len) + 2) / 4;
                        if (cov == 0) continue;
                        const av = textCoverageAlpha(cov, it.color & 0xFF);
                        if (av == 0) continue;
                        blendTextPixel(fb, fx, fy, (it.color & 0xFFFFFF00) | av);
                    }
                },
                20 => {
                    if (!have_grad) continue;
                    var cov: f32 = 0;
                    if (shaped_glyphs != null and shaped_origins != null) {
                        var acc: [4]f32 = .{ 0, 0, 0, 0 };
                        const baseline = enc.oy + baselineOffsetFor(spec, it.font_weight, it.font_size);
                        const offsets = [4][2]f32{ .{ -0.25, -0.25 }, .{ 0.25, -0.25 }, .{ -0.25, 0.25 }, .{ 0.25, 0.25 } };
                        for (offsets) |off| {
                            var sample: [4]f32 = undefined;
                            shapedTextSample(it, spec, affine_var_hash, shaped_glyphs.?, shaped_count, shaped_origins.?, shaped_sorted, baseline, lx + off[0], ly + off[1], &sample);
                            for (0..4) |ch| acc[ch] += sample[ch] / 4.0;
                        }
                        cov = acc[3];
                    } else {
                        cov = @floatFromInt((textAlphaAt(it, enc, lx - 0.25, ly - 0.25, item_text_len) + textAlphaAt(it, enc, lx + 0.25, ly - 0.25, item_text_len) + textAlphaAt(it, enc, lx - 0.25, ly + 0.25, item_text_len) + textAlphaAt(it, enc, lx + 0.25, ly + 0.25, item_text_len) + 2) / 4);
                    }
                    if (cov <= 0.5) continue;
                    const gbw = if (clip_box[2] > 0) clip_box[2] else enc.ow;
                    const gbh = if (clip_box[3] > 0) clip_box[3] else it.font_size;
                    var col = if_gradient_sample(&grad, lx - clip_box[0], ly - clip_box[1], gbw, gbh);
                    const a: u32 = @intFromFloat(@as(f32, @floatFromInt(col & 0xFF)) * cov / 255.0 * @as(f32, @floatFromInt(it.color & 0xFF)) / 255.0 + 0.5);
                    if (a == 0) continue;
                    col = (col & 0xFFFFFF00) | a;
                    blendPixel(fb, fx, fy, col);
                },
                else => {},
            }
        }
    }
}
fn stripAffineSuffix(text: [*:0]const u8, buf: []u8) [*:0]const u8 {
    var i: usize = 0;
    while (i < 65536 and text[i] != 0) : (i += 1) {
        if (text[i] == ';' and startsWith2(text + i + 1, 'A', ' ')) {
            var len = i;
            if (len >= buf.len) len = buf.len - 1;
            _ = c.memcpy(buf.ptr, text, len);
            buf[len] = 0;
            return @ptrCast(buf.ptr);
        }
    }
    return text;
}
var match_end: ?[*]u32 = null;
var match_sep: ?[*]u32 = null;
var match_sticky_prefix: ?[*]u32 = null;
var match_clip_prefix: ?[*]u32 = null;
var match_stack_idx: ?[*]u32 = null;
var match_stack_cat: ?[*]u8 = null;
var match_stack_sep: ?[*]u32 = null;
var match_kinds: ?[*]c_int = null;
var match_cap: usize = 0;
var match_items: ?[*]abi.DrawItem = null;
var match_len: usize = 0;
var match_valid: bool = false;
var match_kind_hash: u64 = 0;
var match_kind_hash2: u64 = 0;
var match_built: bool = false;
const MatchMemoEntry = struct { start: u32 = 0xFFFFFFFF, end: u32 = 0xFFFFFFFF, sep: u32 = 0xFFFFFFFF, gen: u32 = 0, cat: u8 = 0 };
var match_memo: [16384]MatchMemoEntry = @splat(.{});
var match_memo_gen: u32 = 0;
var match_memo_items: ?[*]abi.DrawItem = null;
var match_memo_len: usize = 0;
fn matchMemoSlot(start: usize, cat: u8) usize {
    var h: u64 = @as(u64, @intCast(start)) *% 0x9E3779B97F4A7C15;
    h ^= @as(u64, cat) *% 0xC2B2AE3D27D4EB4F;
    h ^= h >> 29;
    return @intCast(h & 16383);
}
fn matchMemoReset(list: *const abi.DisplayList) void {
    match_memo_gen +%= 1;
    if (match_memo_gen == 0) {
        match_memo = @splat(.{});
        match_memo_gen = 1;
    }
    match_memo_items = list.items;
    match_memo_len = list.len;
}
fn matchMemoGet(list: *const abi.DisplayList, start: usize, cat: u8) ?MatchMemoEntry {
    if (start > 0xFFFFFFFE) return null;
    if (@intFromPtr(list.items) != @intFromPtr(match_memo_items) or list.len != match_memo_len) return null;
    const slot = matchMemoSlot(start, cat);
    for ([2]usize{ slot, (slot + 1) & 16383 }) |si| {
        const entry = match_memo[si];
        if (entry.gen == match_memo_gen and entry.cat == cat and entry.start == @as(u32, @intCast(start))) return entry;
    }
    return null;
}
fn matchMemoPut(list: *const abi.DisplayList, start: usize, cat: u8, end: usize, sep: usize) void {
    if (start > 0xFFFFFFFE or end > 0xFFFFFFFF or sep > 0xFFFFFFFF) return;
    if (@intFromPtr(list.items) != @intFromPtr(match_memo_items) or list.len != match_memo_len) return;
    const slot = matchMemoSlot(start, cat);
    const cur = match_memo[slot];
    const target = if (cur.gen == match_memo_gen and cur.cat == cat and cur.start != @as(u32, @intCast(start))) (slot + 1) & 16383 else slot;
    match_memo[target] = .{ .start = @intCast(start), .end = @intCast(end), .sep = @intCast(sep), .gen = match_memo_gen, .cat = cat };
}
const MatchScanFrame = struct { idx: usize = 0, first_sep: usize = 0xFFFFFFFF, last_sep: usize = 0xFFFFFFFF };
var match_scan_stack: [8192]MatchScanFrame = @splat(.{});
const match_bss_bytes: usize = @sizeOf(@TypeOf(match_memo)) + @sizeOf(@TypeOf(match_scan_stack));
var sparse_clip_pos: ?[*]u32 = null;
var sparse_clip_len: usize = 0;
var sparse_clip_cap: usize = 0;
var sparse_sticky_pos: ?[*]u32 = null;
var sparse_sticky_len: usize = 0;
var sparse_sticky_cap: usize = 0;
var sparse_items: ?[*]abi.DrawItem = null;
var sparse_len: usize = 0;
var sparse_valid: bool = false;
fn freeSparseCache() void {
    c.free(@ptrCast(sparse_clip_pos));
    c.free(@ptrCast(sparse_sticky_pos));
    sparse_clip_pos = null;
    sparse_sticky_pos = null;
    sparse_clip_len = 0;
    sparse_sticky_len = 0;
    sparse_clip_cap = 0;
    sparse_sticky_cap = 0;
    sparse_items = null;
    sparse_len = 0;
    sparse_valid = false;
}
fn freeMatchCache() void {
    c.free(@ptrCast(match_end));
    c.free(@ptrCast(match_sep));
    c.free(@ptrCast(match_sticky_prefix));
    c.free(@ptrCast(match_clip_prefix));
    c.free(@ptrCast(match_stack_idx));
    c.free(@ptrCast(match_stack_cat));
    c.free(@ptrCast(match_stack_sep));
    c.free(@ptrCast(match_kinds));
    match_end = null;
    match_sep = null;
    match_sticky_prefix = null;
    match_clip_prefix = null;
    match_stack_idx = null;
    match_stack_cat = null;
    match_stack_sep = null;
    match_kinds = null;
    match_cap = 0;
    match_items = null;
    match_len = 0;
    match_valid = false;
    match_built = false;
}
fn sparseEnsure(pos: *?[*]u32, cap: *usize, need: usize) bool {
    if (need > 1 << 22 or cap.* > 1 << 22) return false;
    if (need <= cap.*) return pos.* != null or need == 0;
    var ncap: usize = if (cap.* == 0) 1024 else cap.*;
    while (ncap < need) ncap *= 2;
    const raw = c.realloc(@ptrCast(pos.*), ncap * @sizeOf(u32)) orelse return false;
    pos.* = @ptrCast(@alignCast(raw));
    cap.* = ncap;
    return true;
}
fn buildSparsePositions(list: *const abi.DisplayList) void {
    sparse_valid = false;
    sparse_clip_len = 0;
    sparse_sticky_len = 0;
    const items = list.items orelse return;
    if (list.len <= 1 << 20) {
        if (sparse_clip_cap + sparse_sticky_cap > 262144) freeSparseCache();
        return;
    }
    var clip_count: usize = 0;
    var sticky_count: usize = 0;
    for (0..list.len) |i| {
        if (items[i].kind == 11) clip_count += 1;
        if (items[i].kind == 18) sticky_count += 1;
    }
    if ((clip_count + sticky_count) * 2 * @sizeOf(u32) + match_bss_bytes > render_budget_bytes) { freeSparseCache(); return; }
    if (!sparseEnsure(&sparse_clip_pos, &sparse_clip_cap, clip_count)) return;
    if (!sparseEnsure(&sparse_sticky_pos, &sparse_sticky_cap, sticky_count)) return;
    for (0..list.len) |i| {
        if (items[i].kind == 11) {
            (sparse_clip_pos orelse unreachable)[sparse_clip_len] = @intCast(i);
            sparse_clip_len += 1;
        }
        if (items[i].kind == 18) {
            (sparse_sticky_pos orelse unreachable)[sparse_sticky_len] = @intCast(i);
            sparse_sticky_len += 1;
        }
    }
    sparse_items = items;
    sparse_len = list.len;
    sparse_valid = true;
}
fn sparseLowerBound(pos: ?[*]u32, len: usize, value: usize) usize {
    const arr = pos orelse return 0;
    var lo: usize = 0;
    var hi: usize = len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (@as(usize, arr[mid]) < value) lo = mid + 1 else hi = mid;
    }
    return lo;
}
fn sparseCountIn(list: *const abi.DisplayList, start: usize, end: usize, sticky: bool) ?usize {
    if (!sparse_valid) return null;
    if (@intFromPtr(list.items) != @intFromPtr(sparse_items) or list.len != sparse_len) return null;
    const pos = if (sticky) sparse_sticky_pos else sparse_clip_pos;
    const len = if (sticky) sparse_sticky_len else sparse_clip_len;
    return sparseLowerBound(pos, len, end) - sparseLowerBound(pos, len, start);
}
fn buildMatchCache(list: *const abi.DisplayList) void {
    match_valid = false;
    matchMemoReset(list);
    buildSparsePositions(list);
    var kind_hash: u64 = 1469598103934665603 ^ @as(u64, @intCast(list.len));
    var kind_hash2: u64 = 1099511628211 ^ (@as(u64, @intCast(list.len)) *% 1469598103934665603);
    if (list.items != null and list.len > 0 and list.len <= 1 << 20) {
        const kinds = list.items.?;
        for (0..list.len) |i| {
            const k = @as(u64, @bitCast(@as(i64, kinds[i].kind)));
            kind_hash = (kind_hash ^ k) *% 1099511628211;
            kind_hash2 = (kind_hash2 ^ (k +% @as(u64, @intCast(i)) *% 0x9E3779B97F4A7C15)) *% 14029467366897019727;
            kind_hash2 ^= kind_hash2 >> 29;
        }
    }
    if (list.items != null and list.len > 0 and list.len <= 1 << 20 and !(match_cap > 262144 and list.len < match_cap / 4) and match_built and @intFromPtr(list.items) == @intFromPtr(match_items) and list.len == match_len) {
        if (kind_hash == match_kind_hash and kind_hash2 == match_kind_hash2) {
            if (match_kinds) |saved_kinds| {
                var same = true;
                const cur_items = list.items.?;
                for (0..list.len) |i| {
                    if (saved_kinds[i] != cur_items[i].kind) {
                        same = false;
                        break;
                    }
                }
                if (same) {
                    match_valid = true;
                    return;
                }
            }
        }
    }
    match_built = false;
    match_items = null;
    match_len = 0;
    if (match_cap > 262144 and list.len < match_cap / 4) freeMatchCache();
    const items = list.items orelse return;
    if (list.len > 1 << 20) {
        freeMatchCache();
        return;
    }
    if (list.len == 0) return;
    if (match_cap < list.len + 1) {
        var ncap: usize = if (match_cap == 0) 1024 else match_cap;
        while (ncap < list.len + 1) ncap *= 2;
        if (ncap * 29 + match_bss_bytes > render_budget_bytes) { freeMatchCache(); return; }
        const raw1 = c.realloc(@ptrCast(match_end), ncap * @sizeOf(u32)) orelse return;
        match_end = @ptrCast(@alignCast(raw1));
        const raw2 = c.realloc(@ptrCast(match_sep), ncap * @sizeOf(u32)) orelse return;
        match_sep = @ptrCast(@alignCast(raw2));
        const raw3 = c.realloc(@ptrCast(match_sticky_prefix), ncap * @sizeOf(u32)) orelse return;
        match_sticky_prefix = @ptrCast(@alignCast(raw3));
        const raw7 = c.realloc(@ptrCast(match_clip_prefix), ncap * @sizeOf(u32)) orelse return;
        match_clip_prefix = @ptrCast(@alignCast(raw7));
        const raw4 = c.realloc(@ptrCast(match_stack_idx), ncap * @sizeOf(u32)) orelse return;
        match_stack_idx = @ptrCast(@alignCast(raw4));
        const raw5 = c.realloc(@ptrCast(match_stack_cat), ncap * @sizeOf(u8)) orelse return;
        match_stack_cat = @ptrCast(@alignCast(raw5));
        const raw6 = c.realloc(@ptrCast(match_stack_sep), ncap * @sizeOf(u32)) orelse return;
        match_stack_sep = @ptrCast(@alignCast(raw6));
        const raw8 = c.realloc(@ptrCast(match_kinds), ncap * @sizeOf(c_int)) orelse return;
        match_kinds = @ptrCast(@alignCast(raw8));
        match_cap = ncap;
    }
    const ends = match_end orelse return;
    const seps = match_sep orelse return;
    const sticky_prefix = match_sticky_prefix orelse return;
    const clip_prefix = match_clip_prefix orelse return;
    const stack_idx = match_stack_idx orelse return;
    const stack_cat = match_stack_cat orelse return;
    const stack_sep = match_stack_sep orelse return;
    const saved_kinds = match_kinds orelse return;
    var depth: usize = 0;
    var sticky_total: u32 = 0;
    var clip_total: u32 = 0;
    sticky_prefix[0] = 0;
    clip_prefix[0] = 0;
    for (0..list.len) |i| {
        const kind = items[i].kind;
        saved_kinds[i] = kind;
        ends[i] = 0xFFFFFFFF;
        seps[i] = 0xFFFFFFFF;
        if (kind == 18) sticky_total += 1;
        sticky_prefix[i + 1] = sticky_total;
        if (kind == 11) clip_total += 1;
        clip_prefix[i + 1] = clip_total;
        const open_cat: u8 = if (kind == 9 or kind == 13) 1 else if (kind == 21) 2 else if (kind == 18) 3 else 0;
        const close_cat: u8 = if (kind == 10 or kind == 14) 1 else if (kind == 22) 2 else if (kind == 19) 3 else 0;
        if (open_cat != 0) {
            if (depth >= match_cap) return;
            stack_idx[depth] = @intCast(i);
            stack_cat[depth] = open_cat;
            stack_sep[depth] = 0xFFFFFFFF;
            depth += 1;
        } else if (close_cat != 0) {
            if (depth == 0 or stack_cat[depth - 1] != close_cat) return;
            depth -= 1;
            ends[stack_idx[depth]] = @intCast(i);
        } else if (kind == 17 and depth > 0 and stack_cat[depth - 1] == 1 and items[stack_idx[depth - 1]].kind == 13) {
            seps[i] = 0xFFFFFFFF;
            const open = stack_idx[depth - 1];
            if (seps[open] == 0xFFFFFFFF) seps[open] = @intCast(i);
            if (stack_sep[depth - 1] != 0xFFFFFFFF) seps[stack_sep[depth - 1]] = @intCast(i);
            stack_sep[depth - 1] = @intCast(i);
        }
    }
    match_kind_hash = kind_hash;
    match_kind_hash2 = kind_hash2;
    match_built = true;
    match_items = items;
    match_len = list.len;
    match_valid = true;
}
fn matchCacheFor(list: *const abi.DisplayList, start: usize) ?u32 {
    if (!match_valid or start >= match_len) return null;
    if (@intFromPtr(list.items) != @intFromPtr(match_items) or list.len != match_len) return null;
    const ends = match_end orelse return null;
    return ends[start];
}
fn findGroupEnd(list: *const abi.DisplayList, start: usize, end: usize, separator: *usize) usize {
    if (matchCacheFor(list, start)) |cached| {
        separator.* = end;
        if (match_sep) |seps| {
            const sep = seps[start];
            if (sep != 0xFFFFFFFF and sep < end) separator.* = sep;
        }
        if (cached != 0xFFFFFFFF and cached < end) return cached;
        return end;
    }
    if (matchMemoGet(list, start, 1)) |memo| {
        separator.* = end;
        if (memo.sep != 0xFFFFFFFF and memo.sep < end) separator.* = memo.sep;
        if (memo.end != 0xFFFFFFFF and memo.end < end) return memo.end;
        return end;
    }
    const items = list.items orelse return end;
    var depth: i32 = 0;
    var tracked: usize = 0;
    var overflow: usize = 0;
    separator.* = end;
    var i = start;
    while (i < end) : (i += 1) {
        const kind = items[i].kind;
        if (kind == 9 or kind == 13) {
            depth += 1;
            if (overflow == 0 and tracked < match_scan_stack.len) {
                match_scan_stack[tracked] = .{ .idx = i };
                tracked += 1;
            } else {
                overflow += 1;
            }
        } else if (kind == 10 or kind == 14) {
            depth -= 1;
            if (overflow > 0) {
                overflow -= 1;
            } else if (tracked > 0) {
                tracked -= 1;
                const frame = match_scan_stack[tracked];
                if (frame.last_sep != 0xFFFFFFFF) matchMemoPut(list, frame.last_sep, 4, 0xFFFFFFFF, 0xFFFFFFFF);
                matchMemoPut(list, frame.idx, 1, i, frame.first_sep);
            }
            if (depth == 0) return i;
        } else if (kind == 17 and overflow == 0 and tracked > 0 and depth == @as(i32, @intCast(tracked))) {
            const frame = &match_scan_stack[tracked - 1];
            if (items[frame.idx].kind == 13) {
                if (frame.first_sep == 0xFFFFFFFF) frame.first_sep = i;
                if (frame.last_sep != 0xFFFFFFFF) matchMemoPut(list, frame.last_sep, 4, i, 0xFFFFFFFF);
                frame.last_sep = i;
            }
            if (depth == 1 and separator.* == end) separator.* = i;
        }
    }
    return end;
}
fn samplePremul(buf: [*]const u32, w: usize, h: usize, sx: f32, sy: f32, out: *[4]f32) void {
    out.* = .{ 0, 0, 0, 0 };
    if (w == 0 or h == 0 or !(sx > -1.0e6 and sx < 1.0e6) or !(sy > -1.0e6 and sy < 1.0e6)) return;
    const x0: i32 = @intFromFloat(@floor(sx));
    const y0: i32 = @intFromFloat(@floor(sy));
    const tx = sx - @as(f32, @floatFromInt(x0));
    const ty = sy - @as(f32, @floatFromInt(y0));
    for (0..2) |oy| {
        for (0..2) |ox| {
            const gx = x0 + @as(i32, @intCast(ox));
            const gy = y0 + @as(i32, @intCast(oy));
            if (gx < 0 or gy < 0 or gx >= @as(i32, @intCast(w)) or gy >= @as(i32, @intCast(h))) continue;
            const weight = (if (ox == 0) 1 - tx else tx) * (if (oy == 0) 1 - ty else ty);
            const px = buf[@as(usize, @intCast(gy)) * w + @as(usize, @intCast(gx))];
            const a: f32 = @floatFromInt(px & 0xFF);
            out[0] += @as(f32, @floatFromInt((px >> 24) & 0xFF)) * a / 255.0 * weight;
            out[1] += @as(f32, @floatFromInt((px >> 16) & 0xFF)) * a / 255.0 * weight;
            out[2] += @as(f32, @floatFromInt((px >> 8) & 0xFF)) * a / 255.0 * weight;
            out[3] += a * weight;
        }
    }
}
fn compositeBuffer(fb: *abi.Framebuffer, it: *const abi.DrawItem, scroll_y: f32, buf: [*]const u32, bw: usize, bh: usize, ox: f32, oy: f32, enc_in: ?AffineEnc) void {
    const opacity_a: f32 = @floatFromInt(it.color & 0xFF);
    if (enc_in) |raw_enc| {
        const enc = scaledAffineEnc(raw_enc);
        const x0 = @max(roundI(it.x), -render_off_x);
        const y0 = @max(roundI(it.y - scroll_y), -render_off_y);
        const x1 = @min(roundI(it.x + it.w), fb.width - render_off_x);
        const y1 = @min(roundI(it.y - scroll_y + it.h), fb.height - render_off_y);
        var fy = y0;
        while (fy < y1) : (fy += 1) {
            var fx = x0;
            while (fx < x1) : (fx += 1) {
                const px = @as(f32, @floatFromInt(fx)) + 0.5;
                const py = @as(f32, @floatFromInt(fy)) + 0.5 + scroll_y;
                const m = enc.m;
                const a11 = m[0] - m[6] * px;
                const a12 = m[1] - m[7] * px;
                const a21 = m[3] - m[6] * py;
                const a22 = m[4] - m[7] * py;
                const det = a11 * a22 - a12 * a21;
                if (!(@abs(det) >= 1e-12)) continue;
                const rx = px - m[2];
                const ry = py - m[5];
                const lx = (rx * a22 - a12 * ry) / det;
                const ly = (a11 * ry - rx * a21) / det;
                var acc: [4]f32 = undefined;
                samplePremul(buf, bw, bh, lx - ox + 0.5, ly - oy + 0.5, &acc);
                if (acc[3] <= 0.5) continue;
                const r: u32 = @intFromFloat(@min(255, acc[0] * 255.0 / acc[3] + 0.5));
                const g: u32 = @intFromFloat(@min(255, acc[1] * 255.0 / acc[3] + 0.5));
                const b: u32 = @intFromFloat(@min(255, acc[2] * 255.0 / acc[3] + 0.5));
                const a: u32 = @intFromFloat(@min(255, acc[3] * opacity_a / 255.0 + 0.5));
                if (a == 0) continue;
                blendPixel(fb, fx, fy, (r << 24) | (g << 16) | (b << 8) | a);
            }
        }
        return;
    }
    if (ox == @floor(ox) and oy == @floor(oy) and scroll_y == @floor(scroll_y) and ox > -1.0e6 and ox < 1.0e6 and oy > -1.0e6 and oy < 1.0e6 and scroll_y > -1.0e6 and scroll_y < 1.0e6) {
        const ix0 = @max(@max(roundI(@floor(ox) - 1), -render_off_x), roundI(ox) - 1);
        const ix1 = @min(@min(roundI(@ceil(ox + it.w) + 1), fb.width - render_off_x), roundI(ox) - 1 + @as(i32, @intCast(bw)));
        const iy0 = @max(roundI(@floor(oy - scroll_y) - 1), -render_off_y);
        const iy1 = @min(roundI(@ceil(oy - scroll_y + it.h) + 1), fb.height - render_off_y);
        var fy2 = iy0;
        while (fy2 < iy1) : (fy2 += 1) {
            const by: i32 = fy2 + @as(i32, @intFromFloat(scroll_y)) - @as(i32, @intFromFloat(oy)) + 1;
            if (by < 0 or by >= @as(i32, @intCast(bh))) continue;
            var fx2 = ix0;
            while (fx2 < ix1) : (fx2 += 1) {
                const bx: i32 = fx2 - @as(i32, @intFromFloat(ox)) + 1;
                if (bx < 0 or bx >= @as(i32, @intCast(bw))) continue;
                const px = buf[@as(usize, @intCast(by)) * bw + @as(usize, @intCast(bx))];
                const pa: u32 = px & 0xFF;
                if (pa == 0) continue;
                const a: u32 = @intFromFloat(@min(255, @as(f32, @floatFromInt(pa)) * opacity_a / 255.0 + 0.5));
                if (a == 0) continue;
                blendPixel(fb, fx2, fy2, (px & 0xFFFFFF00) | a);
            }
        }
        return;
    }
    const x0 = @max(roundI(@floor(ox) - 1), -render_off_x);
    const x1 = @min(roundI(@ceil(ox + it.w) + 1), fb.width - render_off_x);
    const y0 = @max(roundI(@floor(oy - scroll_y) - 1), -render_off_y);
    const y1 = @min(roundI(@ceil(oy - scroll_y + it.h) + 1), fb.height - render_off_y);
    var fy = y0;
    while (fy < y1) : (fy += 1) {
        var fx = x0;
        while (fx < x1) : (fx += 1) {
            var acc: [4]f32 = undefined;
            samplePremul(buf, bw, bh, @as(f32, @floatFromInt(fx)) - ox + 1, @as(f32, @floatFromInt(fy)) + scroll_y - oy + 1, &acc);
            if (acc[3] <= 0.5) continue;
            const r: u32 = @intFromFloat(@min(255, acc[0] * 255.0 / acc[3] + 0.5));
            const g: u32 = @intFromFloat(@min(255, acc[1] * 255.0 / acc[3] + 0.5));
            const b: u32 = @intFromFloat(@min(255, acc[2] * 255.0 / acc[3] + 0.5));
            const a: u32 = @intFromFloat(@min(255, acc[3] * opacity_a / 255.0 + 0.5));
            if (a == 0) continue;
            blendPixel(fb, fx, fy, (r << 24) | (g << 16) | (b << 8) | a);
        }
    }
}
fn renderGroup(list: *const abi.DisplayList, start: usize, end: usize, fb: *abi.Framebuffer, scroll_y: f32) void {
    const items = list.items orelse return;
    const it = &items[start];
    var separator: usize = end;
    const group_end = findGroupEnd(list, start, end, &separator);
    const content_end = if (it.kind == 13 and separator < group_end) separator else group_end;
    const scale = currentRenderScale();
    var ox = it.x * scale;
    var oy = it.y * scale;
    var ow = it.w * scale;
    var oh = it.h * scale;
    const group_enc = affineEncFor(it);
    if (group_enc) |raw_enc| {
        const enc = scaledAffineEnc(raw_enc);
        ox = enc.ox;
        oy = enc.oy;
        ow = enc.ow;
        oh = enc.oh;
    }
    if (!(ow > 0) or !(oh > 0) or ow > 65536 or oh > 65536 or !(ox > -1.0e7 and ox < 1.0e7) or !(oy > -1.0e7 and oy < 1.0e7)) return;
    var group_filters: [16]CssFilter = undefined;
    var group_nfilters: usize = 0;
    var group_margin: f32 = 512;
    var group_ext: f32 = 0;
    if (it.kind == 9) {
        if (it.text) |text| {
            var filter_buf: [1024]u8 = undefined;
            const filter_text = stripAffineSuffix(text, &filter_buf);
            if (if_filter_parse(filter_text, if (it.font_size > 0) it.font_size * scale else 16, &group_filters, 16, &group_nfilters) != 0) group_nfilters = 0;
            if (group_nfilters > 16) group_nfilters = 16;
            if (group_nfilters > 0) {
                scaleFilterAmounts(&group_filters, group_nfilters);
                var ext: f32 = 0;
                for (0..group_nfilters) |fi| {
                    const f = group_filters[fi];
                    if (f.kind == 0 and f.amount == f.amount) ext += @min(@abs(f.amount) * 3 + 2, 258);
                    if (f.kind == 9 and f.blur == f.blur and f.dx == f.dx and f.dy == f.dy) ext += @min(@abs(f.blur) * 1.5 + 2, 258) + @min(@max(@abs(f.dx), @abs(f.dy)), 4096);
                }
                if (ext == ext) group_margin = @min(@max(ext + 64, 512), 4224);
                group_ext = @min(ext, 2048);
            }
        }
    }
    if (group_ext > 0) {
        while (group_ext > 0 and (ow + group_ext * 2 + 2) * (oh + group_ext * 2 + 2) > 16777216) group_ext *= 0.5;
        ox -= group_ext;
        oy -= group_ext;
        ow += group_ext * 2;
        oh += group_ext * 2;
    }
    if (ow * oh > 2097152 or ow > 8192 or oh > 8192) {
        const margin: f32 = group_margin;
        const view_x0 = @as(f32, @floatFromInt(-render_off_x)) - margin;
        const view_x1 = @as(f32, @floatFromInt(fb.width - render_off_x)) + margin;
        const view_y0 = scroll_y + @as(f32, @floatFromInt(-render_off_y)) - margin;
        const view_y1 = scroll_y + @as(f32, @floatFromInt(fb.height - render_off_y)) + margin;
        const sub_x0 = @max(ox, view_x0);
        const sub_y0 = @max(oy, view_y0);
        const sub_x1 = @min(ox + ow, view_x1);
        const sub_y1 = @min(oy + oh, view_y1);
        if (sub_x1 <= sub_x0 or sub_y1 <= sub_y0) return;
        ow = sub_x1 - sub_x0;
        oh = sub_y1 - sub_y0;
        ox = sub_x0;
        oy = sub_y0;
    }
    if (ow > 8192 or oh > 8192) return;
    {
        const margin: f32 = @max(1024, group_margin);
        const view_y = oy - scroll_y;
        if (ox + ow < @as(f32, @floatFromInt(-render_off_x)) - margin or ox > @as(f32, @floatFromInt(fb.width - render_off_x)) + margin) return;
        if (view_y + oh < @as(f32, @floatFromInt(-render_off_y)) - margin or view_y > @as(f32, @floatFromInt(fb.height - render_off_y)) + margin) return;
    }
    var bw: usize = @as(usize, @intFromFloat(@ceil(ow))) + 2;
    var bh: usize = @as(usize, @intFromFloat(@ceil(oh))) + 2;
    if (bw * bh > 16777216) return;
    const group_buffers: usize = if (it.kind == 13 and separator < group_end) 3 else 1;
    var group_budget_bytes = bw * bh * @sizeOf(u32) * group_buffers + bh * 2 * @sizeOf(i32);
    var mask_dropped = false;
    if (!renderBudgetAcquire(group_budget_bytes)) {
        var acquired = false;
        if (group_ext > 0) {
            ox += group_ext;
            oy += group_ext;
            ow -= group_ext * 2;
            oh -= group_ext * 2;
            group_ext = 0;
            bw = @as(usize, @intFromFloat(@ceil(ow))) + 2;
            bh = @as(usize, @intFromFloat(@ceil(oh))) + 2;
            group_budget_bytes = bw * bh * @sizeOf(u32) * group_buffers + bh * 2 * @sizeOf(i32);
            acquired = renderBudgetAcquire(group_budget_bytes);
        }
        if (!acquired) {
            const small_bytes = bw * bh * @sizeOf(u32) + bh * 2 * @sizeOf(i32);
            if (group_buffers == 3 and renderBudgetAcquire(small_bytes)) {
                group_budget_bytes = small_bytes;
                mask_dropped = true;
            } else {
                renderRange(list, start + 1, content_end, fb, scroll_y);
                return;
            }
        }
    }
    defer renderBudgetRelease(group_budget_bytes);
    const raw = c.calloc(bw * bh, @sizeOf(u32)) orelse {
        renderRange(list, start + 1, content_end, fb, scroll_y);
        return;
    };
    defer c.free(raw);
    const buf: [*]u32 = @ptrCast(@alignCast(raw));
    var off_fb = abi.Framebuffer{ .width = @intCast(bw), .height = @intCast(bh), .pixels = buf };
    const saved_clip_len = clip_len;
    const saved_clip_overflow = clip_overflow;
    const saved_clip_overflow_state = clip_overflow_state;
    const saved_clip_overflow_extra = clip_overflow_extra;
    var saved_clip_entries: ?[*]ClipEntry = null;
    if (saved_clip_len > 0 and rangeHasClipPush(list, start + 1, group_end)) {
        saved_clip_entries = clipSnapshotSave(saved_clip_len);
        if (saved_clip_entries == null) {
            renderRange(list, start + 1, content_end, fb, scroll_y);
            return;
        }
    }
    const saved_off_x = render_off_x;
    const saved_off_y = render_off_y;
    const saved_scroll = render_scroll;
    const saved_clip_overflow_base = clip_overflow_base;
    clip_overflow_base = @min(clip_overflow_base + saved_clip_overflow, 16384);
    clip_len = 0;
    clip_overflow = 0;
    clip_overflow_state = .{};
    clip_overflow_extra = 0;
    render_off_x = -@as(i32, @intFromFloat(@round(ox))) + 1;
    render_off_y = 0;
    const group_scroll = @round(oy) - 1;
    render_group_depth += 1;
    renderRange(list, start + 1, content_end, &off_fb, group_scroll);
    render_group_depth -= 1;
    if (it.kind == 9) {
        if (group_nfilters > 0) {
            _ = if_filter_apply_image(&group_filters, group_nfilters, buf, @intCast(bw), @intCast(bh));
        }
    } else if (it.kind == 13 and separator < group_end and !mask_dropped) mask_blk: {
        var seps: [64]usize = @splat(0);
        var nseps: usize = 0;
        if (matchCacheFor(list, start) != null) {
            if (match_sep) |chain| {
                var cur = chain[start];
                while (cur != 0xFFFFFFFF and cur < group_end and nseps < 64) {
                    seps[nseps] = cur;
                    nseps += 1;
                    cur = chain[cur];
                }
            }
        } else if (separator < group_end and matchMemoGet(list, separator, 4) != null) {
            var cur: usize = separator;
            var chain_complete = false;
            while (cur != 0xFFFFFFFF and cur < group_end and nseps < 64) {
                seps[nseps] = cur;
                nseps += 1;
                const memo = matchMemoGet(list, cur, 4) orelse break;
                cur = memo.end;
                if (cur == 0xFFFFFFFF or cur >= group_end) chain_complete = true;
            }
            if (!chain_complete and nseps < 64) {
                nseps = 0;
                var depth: i32 = 0;
                var i = start;
                while (i < group_end) : (i += 1) {
                    const kind = items[i].kind;
                    if (kind == 9 or kind == 13) {
                        depth += 1;
                    } else if (kind == 10 or kind == 14) {
                        depth -= 1;
                    } else if (kind == 17 and depth == 1 and nseps < 64) {
                        seps[nseps] = i;
                        nseps += 1;
                    }
                }
            }
        } else {
            var depth: i32 = 0;
            var i = start;
            while (i < group_end) : (i += 1) {
                const kind = items[i].kind;
                if (kind == 9 or kind == 13) {
                    depth += 1;
                } else if (kind == 10 or kind == 14) {
                    depth -= 1;
                } else if (kind == 17 and depth == 1 and nseps < 64) {
                    seps[nseps] = i;
                    nseps += 1;
                }
            }
        }
        const raw2 = c.calloc(bw * bh, @sizeOf(u32)) orelse break :mask_blk;
        defer c.free(raw2);
        const mask_buf: [*]u32 = @ptrCast(@alignCast(raw2));
        const acc_raw = c.malloc(bw * bh * @sizeOf(f32)) orelse break :mask_blk;
        defer c.free(acc_raw);
        const acc: [*]f32 = @ptrCast(@alignCast(acc_raw));
        if (nseps == 0) break :mask_blk;
        const buf_ranges_raw = c.malloc(bh * 2 * @sizeOf(i32));
        defer c.free(buf_ranges_raw);
        const buf_ranges: ?[*]i32 = if (buf_ranges_raw) |rr| @ptrCast(@alignCast(rr)) else null;
        if (buf_ranges) |rr| {
            for (0..bh) |yy| {
                var rx0: i32 = @intCast(bw);
                var rx1: i32 = 0;
                for (0..bw) |xx| {
                    if ((buf[yy * bw + xx] & 0xFF) != 0) {
                        if (@as(i32, @intCast(xx)) < rx0) rx0 = @intCast(xx);
                        if (@as(i32, @intCast(xx)) + 1 > rx1) rx1 = @intCast(xx + 1);
                    }
                }
                rr[yy * 2] = if (rx1 == 0) 0 else rx0;
                rr[yy * 2 + 1] = rx1;
            }
        }
        var li = nseps;
        while (li > 0) {
            li -= 1;
            const seg_start = seps[li] + 1;
            const seg_end = if (li + 1 < nseps) seps[li + 1] else group_end;
            if (li + 1 != nseps) {
                _ = c.memset(mask_buf, 0, bw * bh * @sizeOf(u32));
            }
            var mask_fb = abi.Framebuffer{ .width = @intCast(bw), .height = @intCast(bh), .pixels = mask_buf };
            render_group_depth += 1;
            renderRange(list, seg_start, seg_end, &mask_fb, group_scroll);
            render_group_depth -= 1;
            const sep_text = items[seps[li]].text;
            var luminance = it.text == null or c.strncmp(it.text.?, "alpha:", 6) != 0;
            var op: [*:0]const u8 = "add";
            if (sep_text) |stext| {
                if (c.strncmp(stext, "lum:", 4) == 0) {
                    luminance = true;
                    op = stext + 4;
                } else if (c.strncmp(stext, "alpha:", 6) == 0) {
                    luminance = false;
                    op = stext + 6;
                }
            }
            const op_kind: c_int = if (c.strcmp(op, "subtract") == 0) 1 else if (c.strcmp(op, "intersect") == 0) 2 else if (c.strcmp(op, "exclude") == 0) 3 else 0;
            for (0..bh) |yy| {
              const rx0: usize = if (buf_ranges) |rr| @intCast(@max(rr[yy * 2], 0)) else 0;
              const rx1: usize = if (buf_ranges) |rr| @intCast(@max(rr[yy * 2 + 1], 0)) else bw;
              for (rx0..rx1) |xx| {
                const i = yy * bw + xx;
                const mp = mask_buf[i];
                if (mp == 0) {
                    if (li + 1 == nseps or op_kind == 1 or op_kind == 2) {
                        acc[i] = 0;
                    }
                    continue;
                }
                const ma: f32 = @floatFromInt(mp & 0xFF);
                var factor = ma / 255.0;
                if (luminance) {
                    const lum = 0.2126 * @as(f32, @floatFromInt((mp >> 24) & 0xFF)) + 0.7152 * @as(f32, @floatFromInt((mp >> 16) & 0xFF)) + 0.0722 * @as(f32, @floatFromInt((mp >> 8) & 0xFF));
                    factor *= lum / 255.0;
                }
                if (li + 1 == nseps) {
                    acc[i] = factor;
                } else if (op_kind == 1) {
                    acc[i] = factor * (1 - acc[i]);
                } else if (op_kind == 2) {
                    acc[i] = factor * acc[i];
                } else if (op_kind == 3) {
                    acc[i] = factor + acc[i] - 2 * factor * acc[i];
                } else {
                    acc[i] = factor + acc[i] - factor * acc[i];
                }
              }
            }
        }
        for (0..bh) |yy| {
            const rx0: usize = if (buf_ranges) |rr| @intCast(@max(rr[yy * 2], 0)) else 0;
            const rx1: usize = if (buf_ranges) |rr| @intCast(@max(rr[yy * 2 + 1], 0)) else bw;
            for (rx0..rx1) |xx| {
                const i = yy * bw + xx;
                const px = buf[i];
                if ((px & 0xFF) == 0) continue;
                const a: u32 = @intFromFloat(@as(f32, @floatFromInt(px & 0xFF)) * acc[i] + 0.5);
                buf[i] = (px & 0xFFFFFF00) | a;
            }
        }
    }
    clipSnapshotRestore(saved_clip_entries, saved_clip_len);
    clip_len = saved_clip_len;
    clip_overflow = saved_clip_overflow;
    clip_overflow_state = saved_clip_overflow_state;
    clip_overflow_extra = saved_clip_overflow_extra;
    clip_overflow_base = saved_clip_overflow_base;
    render_off_x = saved_off_x;
    render_off_y = saved_off_y;
    render_scroll = saved_scroll;
    var scaled_it = scaledDrawItem(it);
    scaled_it.x = ox;
    scaled_it.y = oy;
    scaled_it.w = ow;
    scaled_it.h = oh;
    compositeBuffer(fb, &scaled_it, scroll_y, buf, bw, bh, ox, oy, group_enc);
}
fn drawBackdropItem(fb: *abi.Framebuffer, it: *const abi.DrawItem, scroll_y: f32) void {
    const raw_text = it.text orelse return;
    var filter_buf: [1024]u8 = undefined;
    const text = stripAffineSuffix(raw_text, &filter_buf);
    var filters: [16]CssFilter = undefined;
    var n: usize = 0;
    if (if_filter_parse(text, if (it.font_size > 0) it.font_size else 16, &filters, 16, &n) != 0 or n == 0) return;
    if (n > 16) n = 16;
    scaleFilterAmounts(&filters, n);
    var ext_l: f32 = 0;
    var ext_t: f32 = 0;
    var ext_r: f32 = 0;
    var ext_b: f32 = 0;
    for (0..n) |i| {
        const f = filters[i];
        if (f.kind == 0) {
            const e = @min(@max(f.amount, 0) * 3 + 2, 258);
            ext_l += e;
            ext_t += e;
            ext_r += e;
            ext_b += e;
        } else if (f.kind == 9) {
            const e = @min(@max(f.blur, 0) * 1.5 + 2, 258);
            ext_l += @max(0, e - f.dx);
            ext_r += @max(0, e + f.dx);
            ext_t += @max(0, e - f.dy);
            ext_b += @max(0, e + f.dy);
        }
    }
    const dest_x0 = @max(roundI(it.x), -render_off_x);
    const dest_y0 = @max(roundI(it.y - scroll_y), -render_off_y);
    const dest_x1 = @min(roundI(it.x + it.w), fb.width - render_off_x);
    const dest_y1 = @min(roundI(it.y - scroll_y + it.h), fb.height - render_off_y);
    if (dest_x1 <= dest_x0 or dest_y1 <= dest_y0) return;
    ext_l = @min(@max(if (ext_l == ext_l) ext_l else 0, 0), 4224);
    ext_t = @min(@max(if (ext_t == ext_t) ext_t else 0, 0), 4224);
    ext_r = @min(@max(if (ext_r == ext_r) ext_r else 0, 0), 4224);
    ext_b = @min(@max(if (ext_b == ext_b) ext_b else 0, 0), 4224);
    while ((@as(f64, @floatFromInt(dest_x1 - dest_x0)) + ext_l + ext_r) * (@as(f64, @floatFromInt(dest_y1 - dest_y0)) + ext_t + ext_b) > 16777216 and (ext_l + ext_t + ext_r + ext_b) > 0) {
        ext_l *= 0.5;
        ext_t *= 0.5;
        ext_r *= 0.5;
        ext_b *= 0.5;
    }
    var src_x0 = dest_x0 - @as(i32, @intFromFloat(@ceil(ext_l)));
    var src_y0 = dest_y0 - @as(i32, @intFromFloat(@ceil(ext_t)));
    var src_x1 = dest_x1 + @as(i32, @intFromFloat(@ceil(ext_r)));
    var src_y1 = dest_y1 + @as(i32, @intFromFloat(@ceil(ext_b)));
    if (src_x1 <= src_x0 or src_y1 <= src_y0) return;
    var bw: usize = @intCast(src_x1 - src_x0);
    var bh: usize = @intCast(src_y1 - src_y0);
    if (bw * bh > 16777216) return;
    while (!renderBudgetAcquire(bw * bh * @sizeOf(u32))) {
        if (ext_l + ext_t + ext_r + ext_b <= 0) return;
        if (ext_l + ext_t + ext_r + ext_b < 4) {
            ext_l = 0;
            ext_t = 0;
            ext_r = 0;
            ext_b = 0;
        } else {
            ext_l *= 0.5;
            ext_t *= 0.5;
            ext_r *= 0.5;
            ext_b *= 0.5;
        }
        src_x0 = dest_x0 - @as(i32, @intFromFloat(@ceil(ext_l)));
        src_y0 = dest_y0 - @as(i32, @intFromFloat(@ceil(ext_t)));
        src_x1 = dest_x1 + @as(i32, @intFromFloat(@ceil(ext_r)));
        src_y1 = dest_y1 + @as(i32, @intFromFloat(@ceil(ext_b)));
        bw = @intCast(src_x1 - src_x0);
        bh = @intCast(src_y1 - src_y0);
    }
    defer renderBudgetRelease(bw * bh * @sizeOf(u32));
    const raw = c.malloc(bw * bh * @sizeOf(u32)) orelse return;
    defer c.free(raw);
    const buf: [*]u32 = @ptrCast(@alignCast(raw));
    const pixels = fb.pixels orelse return;
    if (clip_len == 0) {
        const copy_y0: usize = @intCast(@max(-src_y0 - render_off_y, 0));
        const copy_y1: usize = @intCast(@min(fb.height - src_y0 - render_off_y, @as(i32, @intCast(bh))));
        const copy_x0: usize = @intCast(@max(-src_x0 - render_off_x, 0));
        const copy_x1: usize = @intCast(@min(fb.width - src_x0 - render_off_x, @as(i32, @intCast(bw))));
        if (copy_y1 > copy_y0 and copy_x1 > copy_x0) {
            if (copy_y0 > 0) _ = c.memset(buf, 0, copy_y0 * bw * @sizeOf(u32));
            if (copy_y1 < bh) _ = c.memset(buf + copy_y1 * bw, 0, (bh - copy_y1) * bw * @sizeOf(u32));
            for (copy_y0..copy_y1) |yy| {
                if (copy_x0 > 0) _ = c.memset(buf + yy * bw, 0, copy_x0 * @sizeOf(u32));
                if (copy_x1 < bw) _ = c.memset(buf + yy * bw + copy_x1, 0, (bw - copy_x1) * @sizeOf(u32));
            }
        } else {
            _ = c.memset(buf, 0, bw * bh * @sizeOf(u32));
        }
    } else {
        _ = c.memset(buf, 0, bw * bh * @sizeOf(u32));
    }
    for (0..bh) |yy| {
        const fy = src_y0 + @as(i32, @intCast(yy)) + render_off_y;
        if (fy < 0 or fy >= fb.height) continue;
        if (clip_len == 0) {
            const fx0 = @max(src_x0 + render_off_x, 0);
            const fx1 = @min(src_x0 + @as(i32, @intCast(bw)) + render_off_x, fb.width);
            if (fx1 > fx0) {
                const dst_off = yy * bw + @as(usize, @intCast(fx0 - src_x0 - render_off_x));
                _ = c.memcpy(buf + dst_off, pixels + @as(usize, @intCast(fy)) * @as(usize, @intCast(fb.width)) + @as(usize, @intCast(fx0)), @as(usize, @intCast(fx1 - fx0)) * @sizeOf(u32));
            }
            continue;
        }
        for (0..bw) |xx| {
            const fx = src_x0 + @as(i32, @intCast(xx)) + render_off_x;
            if (fx < 0 or fx >= fb.width) continue;
            if (!clipAllows(@as(f32, @floatFromInt(src_x0 + @as(i32, @intCast(xx)))) + 0.5, @as(f32, @floatFromInt(src_y0 + @as(i32, @intCast(yy)))) + 0.5 + scroll_y)) continue;
            buf[yy * bw + xx] = pixels[@as(usize, @intCast(fy)) * @as(usize, @intCast(fb.width)) + @as(usize, @intCast(fx))];
        }
    }
    if (if_filter_apply_image(&filters, n, buf, @intCast(bw), @intCast(bh)) != 0) return;
    const enc = if (affineEncFor(it)) |raw_enc| scaledAffineEnc(raw_enc) else null;
    if (enc == null and it.radius <= 0.5 and clip_len == 0) {
        const mix_a: u32 = it.color & 0xFF;
        if (mix_a == 0) return;
        const in_x0 = @max(dest_x0, roundI(@ceil(it.x - 0.5)));
        const in_x1 = @min(dest_x1, roundI(@ceil(it.x + it.w - 0.5)));
        const in_y0 = @max(dest_y0, roundI(@ceil(it.y - scroll_y - 0.5)));
        const in_y1 = @min(dest_y1, roundI(@ceil(it.y - scroll_y + it.h - 0.5)));
        var fy2 = in_y0;
        while (fy2 < in_y1) : (fy2 += 1) {
            const by: usize = @intCast(fy2 - src_y0);
            const dst_row = @as(usize, @intCast(fy2 + render_off_y)) * @as(usize, @intCast(fb.width)) + @as(usize, @intCast(in_x0 + render_off_x));
            const src_row = by * bw + @as(usize, @intCast(in_x0 - src_x0));
            if (mix_a >= 255) {
                if (in_x1 > in_x0) _ = c.memcpy(pixels + dst_row, buf + src_row, @as(usize, @intCast(in_x1 - in_x0)) * @sizeOf(u32));
            } else {
                var fx2 = in_x0;
                while (fx2 < in_x1) : (fx2 += 1) {
                    const dst_idx = dst_row + @as(usize, @intCast(fx2 - in_x0));
                    const orig = pixels[dst_idx];
                    const filtered = buf[src_row + @as(usize, @intCast(fx2 - in_x0))];
                    const r = (((filtered >> 24) & 0xFF) * mix_a + ((orig >> 24) & 0xFF) * (255 - mix_a)) / 255;
                    const g = (((filtered >> 16) & 0xFF) * mix_a + ((orig >> 16) & 0xFF) * (255 - mix_a)) / 255;
                    const b = (((filtered >> 8) & 0xFF) * mix_a + ((orig >> 8) & 0xFF) * (255 - mix_a)) / 255;
                    const a = ((filtered & 0xFF) * mix_a + (orig & 0xFF) * (255 - mix_a)) / 255;
                    pixels[dst_idx] = (r << 24) | (g << 16) | (b << 8) | a;
                }
            }
        }
        return;
    }
    var fy = dest_y0;
    while (fy < dest_y1) : (fy += 1) {
        var fx = dest_x0;
        while (fx < dest_x1) : (fx += 1) {
            const px = @as(f32, @floatFromInt(fx)) + 0.5;
            const py = @as(f32, @floatFromInt(fy)) + 0.5 + scroll_y;
            var inside = false;
            if (enc) |e| {
                const m = e.m;
                const a11 = m[0] - m[6] * px;
                const a12 = m[1] - m[7] * px;
                const a21 = m[3] - m[6] * py;
                const a22 = m[4] - m[7] * py;
                const det = a11 * a22 - a12 * a21;
                if (!(@abs(det) >= 1e-12)) continue;
                const rx = px - m[2];
                const ry = py - m[5];
                const lx = (rx * a22 - a12 * ry) / det;
                const ly = (a11 * ry - rx * a21) / det;
                inside = insideRounded(lx, ly, e.ox, e.oy, e.ow, e.oh, it.radius);
            } else {
                inside = insideRounded(px, py, it.x, it.y, it.w, it.h, it.radius);
            }
            if (!inside) continue;
            if (!clipAllows(px, py)) continue;
            const dev_x = fx + render_off_x;
            const dev_y = fy + render_off_y;
            if (dev_x < 0 or dev_y < 0 or dev_x >= fb.width or dev_y >= fb.height) continue;
            const bx: usize = @intCast(fx - src_x0);
            const by: usize = @intCast(fy - src_y0);
            const dst_idx = @as(usize, @intCast(dev_y)) * @as(usize, @intCast(fb.width)) + @as(usize, @intCast(dev_x));
            const orig = pixels[dst_idx];
            const filtered = buf[by * bw + bx];
            const mix_a: u32 = it.color & 0xFF;
            if (mix_a >= 255) {
                pixels[dst_idx] = filtered;
            } else if (mix_a > 0) {
                const r = (((filtered >> 24) & 0xFF) * mix_a + ((orig >> 24) & 0xFF) * (255 - mix_a)) / 255;
                const g = (((filtered >> 16) & 0xFF) * mix_a + ((orig >> 16) & 0xFF) * (255 - mix_a)) / 255;
                const b = (((filtered >> 8) & 0xFF) * mix_a + ((orig >> 8) & 0xFF) * (255 - mix_a)) / 255;
                const a = ((filtered & 0xFF) * mix_a + (orig & 0xFF) * (255 - mix_a)) / 255;
                pixels[dst_idx] = (r << 24) | (g << 16) | (b << 8) | a;
            }
        }
    }
}

fn findFixedEnd(list: *const abi.DisplayList, start: usize, end: usize) usize {
    if (matchCacheFor(list, start)) |cached| {
        if (cached != 0xFFFFFFFF and cached < end) return cached;
        return end;
    }
    if (matchMemoGet(list, start, 2)) |memo| {
        if (memo.end != 0xFFFFFFFF and memo.end < end) return memo.end;
        return end;
    }
    const items = list.items orelse return end;
    var depth: i32 = 0;
    var tracked: usize = 0;
    var overflow: usize = 0;
    var i = start;
    while (i < end) : (i += 1) {
        const kind = items[i].kind;
        if (kind == 21) {
            depth += 1;
            if (overflow == 0 and tracked < match_scan_stack.len) {
                match_scan_stack[tracked] = .{ .idx = i };
                tracked += 1;
            } else {
                overflow += 1;
            }
        } else if (kind == 22) {
            depth -= 1;
            if (overflow > 0) {
                overflow -= 1;
            } else if (tracked > 0) {
                tracked -= 1;
                matchMemoPut(list, match_scan_stack[tracked].idx, 2, i, 0xFFFFFFFF);
            }
            if (depth == 0) return i;
        }
    }
    return end;
}
fn findStickyEnd(list: *const abi.DisplayList, start: usize, end: usize) usize {
    if (matchCacheFor(list, start)) |cached| {
        if (cached != 0xFFFFFFFF and cached < end) return cached;
        return end;
    }
    if (matchMemoGet(list, start, 3)) |memo| {
        if (memo.end != 0xFFFFFFFF and memo.end < end) return memo.end;
        return end;
    }
    const items = list.items orelse return end;
    var depth: i32 = 0;
    var tracked: usize = 0;
    var overflow: usize = 0;
    var i = start;
    while (i < end) : (i += 1) {
        if (items[i].kind == 18) {
            depth += 1;
            if (overflow == 0 and tracked < match_scan_stack.len) {
                match_scan_stack[tracked] = .{ .idx = i };
                tracked += 1;
            } else {
                overflow += 1;
            }
        } else if (items[i].kind == 19) {
            depth -= 1;
            if (overflow > 0) {
                overflow -= 1;
            } else if (tracked > 0) {
                tracked -= 1;
                matchMemoPut(list, match_scan_stack[tracked].idx, 3, i, 0xFFFFFFFF);
            }
            if (depth == 0) return i;
        }
    }
    return end;
}
fn stickyDy(it: *const abi.DrawItem, fb: *abi.Framebuffer, scroll_y: f32) f32 {
    if (render_group_depth > 0) return 0;
    var parent_top: f32 = -1e9;
    var parent_bottom: f32 = 1e9;
    if (it.text) |text| {
        if (!startsWith2(text, 'A', ' ')) {
            var q: [*]const u8 = text;
            var vals: [2]f32 = .{ 0, 0 };
            var ok = true;
            for (0..2) |vi| {
                var endp: [*]u8 = @constCast(q);
                vals[vi] = @floatCast(c.strtod(@ptrCast(q), &endp));
                if (@intFromPtr(endp) == @intFromPtr(q)) ok = false;
                q = endp;
            }
            if (ok) {
                parent_top = vals[0];
                parent_bottom = vals[1];
            }
        }
    }
    const top_inset = it.font_size;
    const bottom_inset = it.radius;
    if (!(parent_top > -1.0e7 and parent_top < 1.0e7)) parent_top = -1e9;
    if (!(parent_bottom > -1.0e7 and parent_bottom < 1.0e7)) parent_bottom = 1e9;
    if (top_inset < 1e8) {
        var dy = scroll_y + top_inset - it.y;
        if (dy < 0) dy = 0;
        var max_dy = parent_bottom - it.h - it.y;
        if (max_dy < 0) max_dy = 0;
        if (dy > max_dy) dy = max_dy;
        return if (dy == dy and dy > -1.0e7 and dy < 1.0e7) dy else 0;
    }
    if (bottom_inset < 1e8) {
        const viewport_bottom = scroll_y + @as(f32, @floatFromInt(fb.height)) / currentRenderScale();
        var dy = viewport_bottom - bottom_inset - it.h - it.y;
        if (dy > 0) dy = 0;
        var min_dy = parent_top - it.y;
        if (min_dy > 0) min_dy = 0;
        if (dy < min_dy) dy = min_dy;
        return if (dy == dy and dy > -1.0e7 and dy < 1.0e7) dy else 0;
    }
    return 0;
}
const DeferredSticky = struct {
    start: usize = 0,
    end: usize = 0,
    dy: f32 = 0,
    clip_snapshot: ?[*]ClipEntry = null,
    clip_n: usize = 0,
    clip_overflow_n: usize = 0,
    clip_overflow_state: ClipOverflowState = .{},
    clip_overflow_extra: usize = 0,
    clip_overflow_base: usize = 0,
    clip_overflow_saved: ?[*]ClipOverflowState = null,
    clip_overflow_saved_n: usize = 0,
    clip_shared: bool = false,
};
fn clipEntryEq(a: *const ClipEntry, b: *const ClipEntry) bool {
    if (a.npts != b.npts or a.nstarts != b.nstarts) return false;
    const pts_off = @offsetOf(ClipEntry, "pts");
    if (c.memcmp(@ptrCast(a), @ptrCast(b), pts_off) != 0) return false;
    const npts = @min(a.npts, 4096);
    if (npts > 0 and c.memcmp(@ptrCast(&a.pts), @ptrCast(&b.pts), npts * 2 * @sizeOf(f32)) != 0) return false;
    const nstarts = @min(a.nstarts, 256);
    if (nstarts > 0 and c.memcmp(@ptrCast(&a.starts), @ptrCast(&b.starts), nstarts * @sizeOf(usize)) != 0) return false;
    return true;
}
fn copyClipEntry(dst: *ClipEntry, src: *const ClipEntry) void {
    const pts_off = @offsetOf(ClipEntry, "pts");
    _ = c.memcpy(@ptrCast(dst), @ptrCast(src), pts_off);
    const npts = @min(src.npts, 4096);
    if (npts > 0) _ = c.memcpy(@ptrCast(&dst.pts), @ptrCast(&src.pts), npts * 2 * @sizeOf(f32));
    dst.npts = src.npts;
    const nstarts = @min(src.nstarts, 256);
    if (nstarts > 0) _ = c.memcpy(@ptrCast(&dst.starts), @ptrCast(&src.starts), nstarts * @sizeOf(usize));
    dst.nstarts = src.nstarts;
    dst.bbox = src.bbox;
    dst.has_bbox = src.has_bbox;
    dst.cross_n = 0;
    dst.cross_y = 1.0e30;
    dst.cross_overflow = false;
}
fn rangeHasClipPush(list: *const abi.DisplayList, start: usize, end: usize) bool {
    if (start >= end) return false;
    if (match_valid and @intFromPtr(list.items) == @intFromPtr(match_items) and list.len == match_len and end <= match_len) {
        if (match_clip_prefix) |prefix| return prefix[end] > prefix[start];
    }
    if (sparseCountIn(list, start, end, false)) |count| return count > 0;
    const items = list.items orelse return false;
    const hi = @min(end, list.len);
    for (start..hi) |i| {
        if (items[i].kind == 11) return true;
    }
    return false;
}
fn clipSnapshotSave(n: usize) ?[*]ClipEntry {
    if (n == 0 or n > clip_stack.len) return null;
    const bytes = n * @sizeOf(ClipEntry);
    if (!renderBudgetAcquire(bytes)) return null;
    const raw = c.malloc(bytes) orelse {
        renderBudgetRelease(bytes);
        return null;
    };
    const snap: [*]ClipEntry = @ptrCast(@alignCast(raw));
    for (0..n) |ci| copyClipEntry(&snap[ci], &clip_stack[ci]);
    return snap;
}
fn clipSnapshotFree(snap: ?[*]ClipEntry, n: usize) void {
    if (snap) |entries| {
        c.free(@ptrCast(entries));
        renderBudgetRelease(n * @sizeOf(ClipEntry));
    }
}
fn clipSnapshotRestore(snap: ?[*]ClipEntry, n: usize) void {
    if (snap) |entries| {
        for (0..n) |ci| copyClipEntry(&clip_stack[ci], &entries[ci]);
        clipSnapshotFree(entries, n);
    }
}
fn renderRangePass(list: *const abi.DisplayList, start: usize, end: usize, fb: *abi.Framebuffer, scroll_y: f32, pass: usize, deferred: ?[*]DeferredSticky, deferred_cap: usize, deferred_len: *usize, clip_floor: usize, clip_overflow_floor: usize) void {
    const items = list.items orelse return;
    const saved_scroll = render_scroll;
    render_scroll = scroll_y;
    defer render_scroll = saved_scroll;
    var i = start;
    while (i < end) : (i += 1) {
        const scaled_item = scaledDrawItem(&items[i]);
        const it = &scaled_item;
        const y = it.y - scroll_y;
        if (it.kind == 9 or it.kind == 13) {
            var separator: usize = end;
            const group_end = findGroupEnd(list, i, end, &separator);
            if (pass == 0 and render_group_depth < 32) {
                renderGroup(list, i, end, fb, scroll_y);
            } else if (pass == 0 and render_group_depth < 256) {
                const content_end = if (it.kind == 13 and separator < group_end) separator else group_end;
                render_group_depth += 1;
                renderRange(list, i + 1, content_end, fb, scroll_y);
                render_group_depth -= 1;
            }
            i = group_end;
            continue;
        }
        if (it.kind == 21) {
            const fixed_end = findFixedEnd(list, i, end);
            if (pass == 0 and render_nest_depth >= 64 and render_nest_depth < 256) {
                render_nest_depth += 1;
                renderRange(list, i + 1, fixed_end, fb, 0);
                render_nest_depth -= 1;
            } else if (pass == 0 and render_nest_depth < 64) {
                const saved_clip_len = clip_len;
                const saved_clip_overflow = clip_overflow;
                const saved_clip_overflow_state = clip_overflow_state;
                const saved_clip_overflow_extra = clip_overflow_extra;
                var saved_clip_entries: ?[*]ClipEntry = null;
                var clip_reset = true;
                if (saved_clip_len > 0 and rangeHasClipPush(list, i + 1, fixed_end)) {
                    saved_clip_entries = clipSnapshotSave(saved_clip_len);
                    if (saved_clip_entries == null) clip_reset = false;
                }
                const saved_clip_overflow_base = clip_overflow_base;
                if (clip_reset) {
                    clip_overflow_base = @min(clip_overflow_base + saved_clip_overflow, 16384);
                    clip_len = 0;
                    clip_overflow = 0;
                    clip_overflow_state = .{};
                    clip_overflow_extra = 0;
                }
                render_nest_depth += 1;
                renderRange(list, i + 1, fixed_end, fb, 0);
                render_nest_depth -= 1;
                clipSnapshotRestore(saved_clip_entries, saved_clip_len);
                clip_len = saved_clip_len;
                clip_overflow = saved_clip_overflow;
                clip_overflow_state = saved_clip_overflow_state;
                clip_overflow_extra = saved_clip_overflow_extra;
                clip_overflow_base = saved_clip_overflow_base;
            }
            i = fixed_end;
            continue;
        }
        if (it.kind == 22) continue;
        if (it.kind == 18) {
            const sticky_end = findStickyEnd(list, i, end);
            const dy = stickyDy(&items[i], fb, scroll_y / currentRenderScale());
            if (pass == 0 and dy != 0 and deferred != null and deferred_len.* < deferred_cap and render_nest_depth < 64) {
                const slot = &(deferred orelse unreachable)[deferred_len.*];
                slot.start = i + 1;
                slot.end = sticky_end;
                slot.dy = dy;
                slot.clip_n = clip_len;
                slot.clip_overflow_n = clip_overflow;
                slot.clip_overflow_state = clip_overflow_state;
                slot.clip_overflow_extra = clip_overflow_extra;
                slot.clip_overflow_base = clip_overflow_base;
                slot.clip_overflow_saved = null;
                slot.clip_overflow_saved_n = 0;
                slot.clip_snapshot = null;
                slot.clip_shared = false;
                if (clip_len > 0 and deferred_len.* > 0) {
                    var back: usize = 1;
                    while (back <= 8 and back <= deferred_len.*) : (back += 1) {
                        const prev = &(deferred orelse unreachable)[deferred_len.* - back];
                        if (prev.clip_snapshot) |snap| {
                            if (prev.clip_n == clip_len) {
                                var same = true;
                                for (0..clip_len) |ci| {
                                    if (!clipEntryEq(&snap[ci], &clip_stack[ci])) {
                                        same = false;
                                        break;
                                    }
                                }
                                if (same) {
                                    slot.clip_snapshot = snap;
                                    slot.clip_shared = true;
                                    break;
                                }
                            }
                        }
                    }
                }
                if (clip_len > 0 and slot.clip_snapshot == null and render_clip_snapshot_bytes + clip_len * @sizeOf(ClipEntry) <= 4 * 1024 * 1024) {
                    if (clipSnapshotSave(clip_len)) |snap| {
                        render_clip_snapshot_bytes += clip_len * @sizeOf(ClipEntry);
                        slot.clip_snapshot = snap;
                    }
                }
                var overflow_snapshot_ok = true;
                if ((clip_len == 0 or slot.clip_snapshot != null) and clip_overflow > 0 and clip_overflow_base < clip_overflow_saved_cap) {
                    const saved_n = @min(clip_overflow, clip_overflow_saved_cap - clip_overflow_base);
                    const saved_bytes = saved_n * @sizeOf(ClipOverflowState);
                    if (!renderBudgetAcquire(saved_bytes)) {
                        overflow_snapshot_ok = false;
                    } else if (c.malloc(saved_bytes)) |raw_saved| {
                        const saved_copy: [*]ClipOverflowState = @ptrCast(@alignCast(raw_saved));
                        for (0..saved_n) |si| saved_copy[si] = (clip_overflow_saved orelse unreachable)[clip_overflow_base + si];
                        slot.clip_overflow_saved = saved_copy;
                        slot.clip_overflow_saved_n = saved_n;
                    } else {
                        renderBudgetRelease(saved_bytes);
                        overflow_snapshot_ok = false;
                    }
                }
                if ((clip_len == 0 or slot.clip_snapshot != null) and overflow_snapshot_ok) {
                    deferred_len.* += 1;
                } else {
                    if (!slot.clip_shared and slot.clip_snapshot != null) {
                        render_clip_snapshot_bytes -= @min(render_clip_snapshot_bytes, slot.clip_n * @sizeOf(ClipEntry));
                        clipSnapshotFree(slot.clip_snapshot, slot.clip_n);
                        slot.clip_snapshot = null;
                    }
                    render_nest_depth += 1;
                    renderRange(list, i + 1, sticky_end, fb, scroll_y - dy * currentRenderScale());
                    render_nest_depth -= 1;
                }
            } else if (((pass == 0 and (dy == 0 or (deferred != null and deferred_len.* >= deferred_cap))) or (pass == 1 and dy != 0)) and render_nest_depth < 256) {
                render_nest_depth += 1;
                renderRange(list, i + 1, sticky_end, fb, scroll_y - dy * currentRenderScale());
                render_nest_depth -= 1;
            }
            i = sticky_end;
            continue;
        }
        if (it.kind == 10 or it.kind == 14 or it.kind == 17 or it.kind == 19) continue;
        if (it.kind == 11) {
            if (clip_len >= clip_stack.len) {
                clipOverflowPush(it);
                continue;
            }
            {
                const entry = &clip_stack[clip_len];
                entry.x = it.x;
                entry.y = it.y;
                entry.w = it.w;
                entry.h = it.h;
                entry.radius = it.radius;
                entry.font_size = if (it.font_size > 0) it.font_size else 16;
                entry.shape = 0;
                entry.params = @splat(0);
                entry.even_odd = false;
                entry.has_enc = false;
                entry.npts = 0;
                entry.nstarts = 0;
                entry.has_bbox = false;
                entry.cross_n = 0;
                entry.cross_y = 1.0e30;
                entry.cross_overflow = false;
                if (affineEncFor(it)) |enc| {
                    entry.has_enc = true;
                    entry.enc = scaledAffineEnc(enc);
                }
                if (it.text) |text| parseClipShape(entry, text);
                if (entry.npts > 0) {
                    var mnx: f32 = entry.pts[0];
                    var mny: f32 = entry.pts[1];
                    var mxx: f32 = entry.pts[0];
                    var mxy: f32 = entry.pts[1];
                    for (0..entry.npts) |pi| {
                        mnx = @min(mnx, entry.pts[pi * 2]);
                        mny = @min(mny, entry.pts[pi * 2 + 1]);
                        mxx = @max(mxx, entry.pts[pi * 2]);
                        mxy = @max(mxy, entry.pts[pi * 2 + 1]);
                    }
                    entry.bbox = .{ mnx, mny, mxx, mxy };
                    entry.has_bbox = true;
                }
                clip_len += 1;
            }
            continue;
        }
        if (it.kind == 12) {
            if (clip_overflow > clip_overflow_floor) {
                clipOverflowPop();
            } else if (clip_len > clip_floor) {
                clip_len -= 1;
            }
            continue;
        }
        if (pass == 1) continue;
        if (it.kind == 16) {
            if (y + it.h >= -1024 and y <= @as(f32, @floatFromInt(fb.height)) + 1024) drawBackdropItem(fb, it, scroll_y);
            continue;
        }
        if (it.w > 0 and it.kind != 16) {
            const hpad: f32 = if (it.kind == 1 or it.kind == 20) 1.0e7 else if (it.kind == 4 or it.kind == 8) (if (it.font_size > 0) it.font_size else 0) * 2.5 + 8192 else if (it.kind == 7) @max(@abs(it.w), @abs(it.h)) else if (it.kind == 6) 1024 else 0;
            if (it.x + it.w + hpad < @as(f32, @floatFromInt(-render_off_x)) or it.x - hpad > @as(f32, @floatFromInt(fb.width - render_off_x))) continue;
        }
        {
            const ypad: f32 = if (it.kind == 4 or it.kind == 8) (if (it.font_size > 0) it.font_size else 0) * 2.5 + 8192 else if (it.kind == 7) @max(@abs(it.w), @abs(it.h)) else if (it.kind == 6) 1024 else if (it.kind == 1 or it.kind == 20) @max(it.font_size, 0) + 64 else 64;
            if (y + it.h + ypad < 0 or y - ypad > @as(f32, @floatFromInt(fb.height))) continue;
        }
        if (affineEncFor(it)) |enc| {
            const senc = scaledAffineEnc(enc);
            if (senc.ox + senc.ow >= @as(f32, @floatFromInt(-render_off_x)) - 64 and senc.ox <= @as(f32, @floatFromInt(fb.width - render_off_x)) + 64 and y + it.h >= -64 and y <= @as(f32, @floatFromInt(fb.height)) + 64) drawAffineItem(fb, it, y, senc);
            continue;
        }
        if (it.kind == 0) {
            if (y + it.h < 0 or y > @as(f32, @floatFromInt(fb.height))) continue;
            fillRectR(fb, it.x, y, it.w, it.h, it.color, it.radius);
        } else if (it.kind == 3) {
            if (y + it.h < 0 or y > @as(f32, @floatFromInt(fb.height))) continue;
            strokeRectR(fb, it.x, y, it.w, it.h, it.color, it.radius, if (it.font_size > 0) it.font_size else 1);
        } else if (it.kind == 4 or it.kind == 8) {
            const spad = (if (it.font_size > 0) it.font_size else 0) * 2.5 + 2;
            if (y + it.h + spad >= 0 and y - spad <= @as(f32, @floatFromInt(fb.height))) drawShadowItem(fb, it, y, it.kind == 8);
        } else if (it.kind == 5) {
            if (y + it.h >= 0 and y <= @as(f32, @floatFromInt(fb.height))) drawGradientItem(fb, it, y);
        } else if (it.kind == 6) {
            if (y + it.h >= 0 and y <= @as(f32, @floatFromInt(fb.height))) drawFilterItem(fb, it, y);
        } else if (it.kind == 7) {
            const rext = @max(@abs(it.w), @abs(it.h));
            if (y + it.h + rext >= 0 and y - rext <= @as(f32, @floatFromInt(fb.height))) drawRotatedItem(fb, it, y);
        } else if (it.kind == 2) {
            if (y + it.h < 0 or y > @as(f32, @floatFromInt(fb.height))) continue;
            drawImageItem(fb, it, y);
        } else if (it.kind == 20) {
            if (y + it.font_size < 0 or y > @as(f32, @floatFromInt(fb.height))) continue;
            drawGradientText(fb, it, y);
        } else if (it.kind == 1) {
            const text = it.text orelse continue;
            if (y + it.font_size < 0 or y > @as(f32, @floatFromInt(fb.height))) continue;
            if (drawShapedText(fb, it, y)) continue;
            var cx = it.x;
            var p: [*]const u8 = text;
            var remaining = c.strlen(text);
            while (remaining > 0) {
                if (cx > @as(f32, @floatFromInt(fb.width - render_off_x)) + it.font_size) break;
                var cp: u32 = 0;
                var adv = if_utf8_decode(p, remaining, &cp);
                if (adv == 0) {
                    adv = 1;
                    cp = 0xFFFD;
                }
                if (cp == 9) {
                    cx += glyphAdvance(32, it.font_size, it.font_weight) * 4.0;
                } else {
                    const adv_w = glyphAdvance(cp, it.font_size, it.font_weight);
                    if (cx + adv_w >= @as(f32, @floatFromInt(-render_off_x)) - it.font_size) {
                        drawGlyph(fb, cx, y, cp, it.font_size, it.font_weight, it.color);
                    }
                    cx += adv_w;
                }
                p += adv;
                remaining -= @min(adv, remaining);
            }
        }
    }
}
fn renderRange(list: *const abi.DisplayList, start: usize, end: usize, fb: *abi.Framebuffer, scroll_y: f32) void {
    if (start > end) return;
    const items = list.items orelse return;
    const entry_clip_len = clip_len;
    const entry_clip_overflow = clip_overflow;
    const entry_clip_overflow_state = clip_overflow_state;
    const entry_clip_overflow_extra = clip_overflow_extra;
    const entry_clip_overflow_base = clip_overflow_base;
    defer {
        clip_len = entry_clip_len;
        clip_overflow = entry_clip_overflow;
        clip_overflow_state = entry_clip_overflow_state;
        clip_overflow_extra = entry_clip_overflow_extra;
        clip_overflow_base = entry_clip_overflow_base;
    }
    var sticky_count: usize = 0;
    if (match_valid and @intFromPtr(list.items) == @intFromPtr(match_items) and list.len == match_len and end <= match_len) {
        if (match_sticky_prefix) |prefix| sticky_count = prefix[end] - prefix[start];
    } else if (sparseCountIn(list, start, end, true)) |count| {
        sticky_count = count;
    } else {
        for (start..end) |i| {
            if (items[i].kind == 18) {
                sticky_count += 1;
                if (sticky_count > 65536) break;
            }
        }
    }
    var deferred_len: usize = 0;
    var saved_clip_entries: ?[*]ClipEntry = null;
    var entry_snapshot_failed = false;
    if (sticky_count > 0 and sticky_count <= 65536 and entry_clip_len > 0) {
        saved_clip_entries = clipSnapshotSave(entry_clip_len);
        entry_snapshot_failed = saved_clip_entries == null;
    }
    defer clipSnapshotRestore(saved_clip_entries, entry_clip_len);
    if (sticky_count == 0) {
        renderRangePass(list, start, end, fb, scroll_y, 0, null, 0, &deferred_len, entry_clip_len, entry_clip_overflow);
        return;
    }
    const saved_clip_len = clip_len;
    const saved_clip_overflow = clip_overflow;
    const saved_clip_overflow_state = clip_overflow_state;
    const saved_clip_overflow_extra = clip_overflow_extra;
    if (sticky_count > 65536 or entry_snapshot_failed) {
        renderRangePass(list, start, end, fb, scroll_y, 0, null, 0, &deferred_len, entry_clip_len, entry_clip_overflow);
        clip_len = saved_clip_len;
        clip_overflow = saved_clip_overflow;
        clip_overflow_state = saved_clip_overflow_state;
        clip_overflow_extra = saved_clip_overflow_extra;
        renderRangePass(list, start, end, fb, scroll_y, 1, null, 0, &deferred_len, entry_clip_len, entry_clip_overflow);
        clip_len = saved_clip_len;
        clip_overflow = saved_clip_overflow;
        clip_overflow_state = saved_clip_overflow_state;
        clip_overflow_extra = saved_clip_overflow_extra;
        return;
    }
    var stack_deferred: [32]DeferredSticky = @splat(.{});
    var heap_deferred: ?[*]DeferredSticky = null;
    var heap_deferred_bytes: usize = 0;
    defer {
        c.free(@ptrCast(heap_deferred));
        if (heap_deferred_bytes > 0) renderBudgetRelease(heap_deferred_bytes);
    }
    const deferred: [*]DeferredSticky = if (sticky_count <= 32) @ptrCast(&stack_deferred) else blk: {
        heap_deferred_bytes = sticky_count * @sizeOf(DeferredSticky);
        if (!renderBudgetAcquire(heap_deferred_bytes)) heap_deferred_bytes = 0;
        const raw = if (heap_deferred_bytes == 0) null else c.calloc(sticky_count, @sizeOf(DeferredSticky)) orelse {
            renderRangePass(list, start, end, fb, scroll_y, 0, null, 0, &deferred_len, entry_clip_len, entry_clip_overflow);
            clip_len = saved_clip_len;
            clip_overflow = saved_clip_overflow;
            clip_overflow_state = saved_clip_overflow_state;
            clip_overflow_extra = saved_clip_overflow_extra;
            renderRangePass(list, start, end, fb, scroll_y, 1, null, 0, &deferred_len, entry_clip_len, entry_clip_overflow);
            clip_len = saved_clip_len;
            clip_overflow = saved_clip_overflow;
            clip_overflow_state = saved_clip_overflow_state;
            clip_overflow_extra = saved_clip_overflow_extra;
            return;
        };
        heap_deferred = @ptrCast(@alignCast(raw));
        break :blk heap_deferred.?;
    };
    renderRangePass(list, start, end, fb, scroll_y, 0, deferred, sticky_count, &deferred_len, entry_clip_len, entry_clip_overflow);
    for (0..deferred_len) |di| {
        const slot = &deferred[di];
        if (slot.clip_snapshot) |snap| {
            for (0..slot.clip_n) |ci| copyClipEntry(&clip_stack[ci], &snap[ci]);
        }
        clip_len = slot.clip_n;
        clip_overflow = slot.clip_overflow_n;
        clip_overflow_state = slot.clip_overflow_state;
        clip_overflow_extra = slot.clip_overflow_extra;
        clip_overflow_base = slot.clip_overflow_base;
        if (slot.clip_overflow_saved) |saved_copy| {
            if (clipOverflowEnsure(slot.clip_overflow_base + slot.clip_overflow_saved_n)) {
                for (0..slot.clip_overflow_saved_n) |si| (clip_overflow_saved orelse unreachable)[slot.clip_overflow_base + si] = saved_copy[si];
            } else {
                clip_overflow_state.blocked += 1;
                clip_overflow_extra = clip_overflow;
            }
        }
        render_nest_depth += 1;
        renderRange(list, slot.start, slot.end, fb, scroll_y - slot.dy * currentRenderScale());
        render_nest_depth -= 1;
    }
    for (0..deferred_len) |di| {
        if (!deferred[di].clip_shared and deferred[di].clip_snapshot != null) {
            render_clip_snapshot_bytes -= @min(render_clip_snapshot_bytes, deferred[di].clip_n * @sizeOf(ClipEntry));
            clipSnapshotFree(deferred[di].clip_snapshot, deferred[di].clip_n);
        }
        if (deferred[di].clip_overflow_saved) |saved_copy| {
            c.free(@ptrCast(saved_copy));
            renderBudgetRelease(deferred[di].clip_overflow_saved_n * @sizeOf(ClipOverflowState));
        }
    }
    clip_len = saved_clip_len;
    clip_overflow = saved_clip_overflow;
}
export fn if_rasterize(dl: ?*const abi.DisplayList, fb: ?*abi.Framebuffer, scroll_y: f32) callconv(.c) void {
    if (render_rasterizing) return;
    const list = dl orelse return;
    const frame = fb orelse return;
    if (frame.pixels == null) return;
    if (frame.width <= 0 or frame.height <= 0 or frame.width > 16384 or frame.height > 16384) return;
    if (@as(usize, @intCast(frame.width)) * @as(usize, @intCast(frame.height)) > 32 * 1024 * 1024) return;
    if (list.items == null or list.len > 1 << 22) return;
    const scroll_clamped = if (scroll_y == scroll_y and scroll_y > -1.0e7 and scroll_y < 1.0e7) scroll_y else 0;
    const scroll_phys = scroll_clamped * currentRenderScale();
    clip_len = 0;
    clip_overflow = 0;
    clip_overflow_state = .{};
    clip_overflow_extra = 0;
    clip_overflow_base = 0;
    render_off_x = 0;
    render_off_y = 0;
    render_group_depth = 0;
    render_nest_depth = 0;
    render_live_bytes = clip_overflow_budget_bytes + match_bss_bytes;
    render_clip_snapshot_bytes = 0;
    render_scroll = scroll_phys;
    render_rasterizing = true;
    buildMatchCache(list);
    renderRange(list, 0, list.len, frame, scroll_phys);
    render_rasterizing = false;
    render_live_bytes = 0;
    render_clip_snapshot_bytes = 0;
    match_valid = false;
    sparse_valid = false;
    match_memo_items = null;
    match_memo_len = 0;
    clip_len = 0;
    clip_overflow = 0;
    clip_overflow_state = .{};
    clip_overflow_extra = 0;
    clip_overflow_base = 0;
    render_off_x = 0;
    render_off_y = 0;
    render_group_depth = 0;
    render_nest_depth = 0;
    render_scroll = 0;
    if (memory_warning_pending) {
        memory_warning_pending = false;
        baseline_cache = @splat(.{});
        freeClipOverflowSaved();
        freeMatchCache();
        freeSparseCache();
    }
    if (webfont_clear_pending) {
        webfont_clear_pending = false;
        if_render_clear_webfonts();
    }
    if (image_registry_clear_pending) {
        image_registry_clear_pending = false;
        if_image_registry_clear();
    }
    if (font_cache_clear_pending) {
        font_cache_clear_pending = false;
        if_render_font_cache_clear();
    }
    if (registry_trim_pending) {
        registry_trim_pending = false;
        _ = if_image_registry_trim(image_registry_budget);
    }
    if (font_budget_pending) {
        font_budget_pending = false;
        enforceFontCacheBudget();
    }
    if (pending_memory_profile >= 0) {
        const pending = pending_memory_profile;
        pending_memory_profile = -1;
        _ = if_render_set_memory_profile(pending);
    }
}
export fn if_rasterize_scaled(dl: ?*const abi.DisplayList, fb: ?*abi.Framebuffer, scroll_y: f32, scale: f32) callconv(.c) void {
    if (render_rasterizing) return;
    const saved = currentRenderScale();
    _ = if_render_set_scale(scale);
    if_rasterize(dl, fb, scroll_y);
    _ = if_render_set_scale(saved);
}
export fn if_framebuffer_write_ppm(fb: ?*const abi.Framebuffer, path: ?[*:0]const u8) callconv(.c) c_int {
    if (render_rasterizing) return abi.ERR_INVALID;
    const frame = fb orelse return abi.ERR_INVALID;
    const pixels = frame.pixels orelse return abi.ERR_INVALID;
    const p = path orelse return abi.ERR_INVALID;
    if (frame.width <= 0 or frame.height <= 0 or frame.width > 16384 or frame.height > 16384) return abi.ERR_INVALID;
    if (@as(usize, @intCast(frame.width)) * @as(usize, @intCast(frame.height)) > 32 * 1024 * 1024) return abi.ERR_INVALID;
    const f = c.fopen(p, "wb") orelse return abi.ERR_IO;
    _ = c.fprintf(f, "P6\n%d %d\n255\n", frame.width, frame.height);
    const row_raw = c.malloc(@as(usize, @intCast(frame.width)) * 3) orelse {
        _ = c.fclose(f);
        return abi.ERR_OOM;
    };
    defer c.free(row_raw);
    const row: [*]u8 = @ptrCast(row_raw);
    for (0..@as(usize, @intCast(frame.height))) |yy| {
        for (0..@as(usize, @intCast(frame.width))) |xx| {
            const px = pixels[yy * @as(usize, @intCast(frame.width)) + xx];
            row[xx * 3] = @truncate((px >> 24) & 0xFF);
            row[xx * 3 + 1] = @truncate((px >> 16) & 0xFF);
            row[xx * 3 + 2] = @truncate((px >> 8) & 0xFF);
        }
        if (c.fwrite(row, 1, @as(usize, @intCast(frame.width)) * 3, f) != @as(usize, @intCast(frame.width)) * 3) {
            _ = c.fclose(f);
            return abi.ERR_IO;
        }
    }
    if (c.fclose(f) != 0) return abi.ERR_IO;
    return abi.OK;
}
