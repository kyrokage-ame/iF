#ifndef IF_FONT_H
#define IF_FONT_H
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct IllcaFont IllcaFont;
typedef struct IllcaFontChain IllcaFontChain;
#define IF_FONT_SYNTHETIC_BOLD 1
#define IF_FONT_SYNTHETIC_ITALIC 2
typedef struct {
    int units_per_em;
    int num_glyphs;
    int ascender;
    int descender;
    int line_gap;
    int weight_class;
    int width_class;
    int cap_height;
    int x_height;
    int x_min;
    int y_min;
    int x_max;
    int y_max;
    int cff_charstrings;
    bool is_cff;
    bool is_bold;
    bool is_italic;
} IllcaFontInfo;
typedef struct {
    float advance_x;
    float advance_y;
    float left_bearing;
    float x_min;
    float y_min;
    float x_max;
    float y_max;
    int point_count;
    int contour_count;
} IllcaGlyphMetrics;
typedef struct {
    int width;
    int height;
    int left;
    int top;
    int stride;
    float advance_x;
    float advance_y;
    unsigned char *pixels;
} IllcaGlyphBitmap;
int if_font_load_memory(const unsigned char *data, size_t len, int face_index, IllcaFont **out);
typedef struct IllcaFontData IllcaFontData;
int if_font_data_create(const unsigned char *data, size_t len, IllcaFontData **out);
void if_font_data_destroy(IllcaFontData *blob);
int if_font_load_shared(IllcaFontData *blob, int face_index, IllcaFont **out);
size_t if_font_data_ref_count(const IllcaFont *font);
int if_font_load_file(const char *path, int face_index, IllcaFont **out);
void if_font_destroy(IllcaFont *font);
int if_font_info(const IllcaFont *font, IllcaFontInfo *out);
const char *if_font_family_name(const IllcaFont *font);
const char *if_font_style_name(const IllcaFont *font);
const char *if_font_full_name(const IllcaFont *font);
const char *if_font_postscript_name(const IllcaFont *font);
uint32_t if_font_glyph_id(const IllcaFont *font, uint32_t codepoint);
bool if_font_has_glyph(const IllcaFont *font, uint32_t codepoint);
int if_font_glyph_metrics(const IllcaFont *font, uint32_t glyph_id, float size, IllcaGlyphMetrics *out);
int if_font_codepoint_metrics(const IllcaFont *font, uint32_t codepoint, float size, IllcaGlyphMetrics *out);
float if_font_codepoint_advance(const IllcaFont *font, uint32_t codepoint, float size);
int if_font_glyph_outline(const IllcaFont *font, uint32_t glyph_id, float *points_xy, unsigned char *on_curve, uint32_t *contour_ends, size_t point_cap, size_t contour_cap, size_t *out_points, size_t *out_contours);
int if_font_rasterize_glyph(const IllcaFont *font, uint32_t glyph_id, float size, int flags, IllcaGlyphBitmap *out);
int if_font_rasterize_codepoint(const IllcaFont *font, uint32_t codepoint, float size, int flags, IllcaGlyphBitmap *out);
void if_font_bitmap_free(IllcaGlyphBitmap *bitmap);
int if_font_render_glyph(const IllcaFont *font, uint32_t glyph_id, float size, int flags, unsigned char *pixels, int width, int height, int stride, float origin_x, float baseline_y);
int if_font_kerning(const IllcaFont *font, uint32_t left_glyph, uint32_t right_glyph, float size, float *out_adjust);
int if_font_gsub_ligature(const IllcaFont *font, const uint32_t *glyphs, size_t count, uint32_t *out_glyph, size_t *out_consumed);
int if_font_gsub_single(const IllcaFont *font, uint32_t glyph, uint32_t *out_glyph);
int if_font_gpos_single(const IllcaFont *font, uint32_t glyph, float size, float *out_x_advance, float *out_x_offset, float *out_y_offset);
int if_font_gpos_mark(const IllcaFont *font, uint32_t base_glyph, uint32_t mark_glyph, float size, float *out_dx, float *out_dy);
IllcaFontChain *if_font_chain_new(void);
void if_font_chain_destroy(IllcaFontChain *chain);
int if_font_chain_add(IllcaFontChain *chain, IllcaFont *font, bool take_ownership);
size_t if_font_chain_count(const IllcaFontChain *chain);
const IllcaFont *if_font_chain_font(const IllcaFontChain *chain, size_t index);
int if_font_chain_lookup(const IllcaFontChain *chain, uint32_t codepoint, size_t *out_font_index, uint32_t *out_glyph);
int if_font_chain_measure_utf8(const IllcaFontChain *chain, const char *text, size_t len, float size, float *out_width);
int if_font_chain_rasterize_codepoint(const IllcaFontChain *chain, uint32_t codepoint, float size, int flags, IllcaGlyphBitmap *out);
typedef enum {
    IF_BIDI_L = 0,
    IF_BIDI_R = 1,
    IF_BIDI_AL = 2,
    IF_BIDI_EN = 3,
    IF_BIDI_AN = 4,
    IF_BIDI_ET = 5,
    IF_BIDI_ES = 6,
    IF_BIDI_CS = 7,
    IF_BIDI_NSM = 8,
    IF_BIDI_BN = 9,
    IF_BIDI_B = 10,
    IF_BIDI_S = 11,
    IF_BIDI_WS = 12,
    IF_BIDI_ON = 13,
    IF_BIDI_LRE = 14,
    IF_BIDI_RLE = 15,
    IF_BIDI_LRO = 16,
    IF_BIDI_RLO = 17,
    IF_BIDI_PDF = 18,
    IF_BIDI_LRI = 19,
    IF_BIDI_RLI = 20,
    IF_BIDI_FSI = 21,
    IF_BIDI_PDI = 22
} IllcaBidiClass;
typedef enum {
    IF_SCRIPT_COMMON = 0,
    IF_SCRIPT_LATIN = 1,
    IF_SCRIPT_GREEK = 2,
    IF_SCRIPT_CYRILLIC = 3,
    IF_SCRIPT_HEBREW = 4,
    IF_SCRIPT_ARABIC = 5,
    IF_SCRIPT_DEVANAGARI = 6,
    IF_SCRIPT_THAI = 7,
    IF_SCRIPT_HAN = 8,
    IF_SCRIPT_HIRAGANA = 9,
    IF_SCRIPT_KATAKANA = 10,
    IF_SCRIPT_HANGUL = 11,
    IF_SCRIPT_INHERITED = 12
} IllcaScript;
typedef struct {
    uint32_t glyph_id;
    uint32_t cluster;
    int font_index;
    uint32_t codepoint;
    float x_advance;
    float x_offset;
    float y_offset;
} IllcaShapedGlyph;
int if_text_bidi_class(uint32_t codepoint);
int if_text_script(uint32_t codepoint);
int if_text_bidi_levels(const char *text, size_t len, int base_direction, unsigned char *out_levels, uint32_t *out_visual_order, size_t cap, size_t *out_count);
size_t if_text_grapheme_next(const char *text, size_t len, size_t offset);
int if_text_grapheme_starts(const char *text, size_t len, size_t *out_starts, size_t cap, size_t *out_count);
int if_text_word_starts(const char *text, size_t len, size_t *out_starts, size_t cap, size_t *out_count);
int if_text_line_break_opportunities(const char *text, size_t len, size_t *out_offsets, unsigned char *out_mandatory, size_t cap, size_t *out_count);
int if_text_wrap(const IllcaFontChain *chain, const char *text, size_t len, float size, float max_width, size_t *out_line_starts, size_t cap, size_t *out_count);
int if_text_shape(const IllcaFontChain *chain, const char *text, size_t len, float size, int flags, IllcaShapedGlyph *out, size_t cap, size_t *out_count, float *out_width);
int if_text_shape_lang(const IllcaFontChain *chain, const char *text, size_t len, float size, int flags, const char *lang, IllcaShapedGlyph *out, size_t cap, size_t *out_count, float *out_width);
int if_text_shape_visual(const IllcaFontChain *chain, const char *text, size_t len, float size, int flags, int base_direction, IllcaShapedGlyph *out, size_t cap, size_t *out_count, float *out_width);
int if_text_shape_visual_lang(const IllcaFontChain *chain, const char *text, size_t len, float size, int flags, int base_direction, const char *lang, IllcaShapedGlyph *out, size_t cap, size_t *out_count, float *out_width);
int if_text_measure_lang(const IllcaFontChain *chain, const char *text, size_t len, float size, const char *lang, float *out_width);
int if_text_measure(const IllcaFontChain *chain, const char *text, size_t len, float size, float *out_width);
int if_text_render(const IllcaFontChain *chain, const char *text, size_t len, float size, int flags, unsigned char *pixels, int width, int height, int stride, float origin_x, float baseline_y);

int if_font_woff_decode(const unsigned char *data, size_t len, unsigned char **out_data, size_t *out_len);
int if_font_woff2_decode(const unsigned char *data, size_t len, unsigned char **out_data, size_t *out_len);
int if_font_colr_version(const IllcaFont *font);
typedef struct {
    int kind;
    uint32_t glyph_id;
    uint32_t color;
    float alpha;
    int mode;
    int extend;
    float matrix[6];
    float values[8];
} IllcaPaintOp;
int if_font_colr_v1_ops(const IllcaFont *font, uint32_t glyph_id, size_t palette, uint32_t foreground_rgba, const float *coords, size_t coord_count, IllcaPaintOp *out, size_t cap, size_t *out_len);
bool if_font_has_color(const IllcaFont *font);
size_t if_font_palette_count(const IllcaFont *font);
int if_font_palette_color(const IllcaFont *font, size_t palette, size_t color_index, uint32_t *out_rgba);
typedef struct { uint32_t glyph_id; uint16_t color_index; uint32_t color; } IllcaColorLayer;
int if_font_color_layers(const IllcaFont *font, uint32_t glyph_id, size_t palette, IllcaColorLayer *out, size_t cap, size_t *out_len);
int if_font_svg_glyph(const IllcaFont *font, uint32_t glyph_id, const unsigned char **out_data, size_t *out_len);
typedef struct { int width; int height; int left; int top; int stride; float advance_x; float advance_y; unsigned char *pixels; } IllcaColorBitmap;
int if_font_color_bitmap(const IllcaFont *font, uint32_t glyph_id, float size, IllcaColorBitmap *out);
int if_font_color_bitmap_scaled(const IllcaFont *font, uint32_t glyph_id, float size, IllcaColorBitmap *out);
int if_font_sbix_info(const IllcaFont *font, uint32_t *out_strikes, uint32_t *out_min_ppem, uint32_t *out_max_ppem);
int if_font_sbix_graphic_counts(const IllcaFont *font, uint32_t *out_png, uint32_t *out_jpg, uint32_t *out_tiff, uint32_t *out_dupe, uint32_t *out_other, uint32_t *out_empty);
int if_font_sbix_glyph_info(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_tag, uint32_t *out_len, int *out_left, int *out_top, uint32_t *out_strike_ppem, uint32_t *out_head);
int if_font_sbix_other_tag(const IllcaFont *font, uint32_t *out_tag, uint32_t *out_count);
int if_font_sbix_glyph_head(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, unsigned char *buf, size_t cap, uint32_t *out_len);
int if_font_sbix_glyph_slice(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t offset, unsigned char *buf, size_t cap, uint32_t *out_len, uint32_t *out_total);
int if_font_sbix_emj1_scan(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_first_magic, uint32_t *out_first_offset, uint32_t *out_block_count);
int if_font_sbix_emj1_block_fields(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_fields, size_t cap);
int if_font_sbix_emj1_bvx2_probe(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_mask);
int if_font_sbix_emj1_offsets(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_offsets, uint32_t *out_magics, size_t cap, uint32_t *out_count);
int if_font_sbix_emj1_bvx2_packed_probe(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_fields, size_t cap, uint32_t *out_mask);
void if_font_color_bitmap_free(IllcaColorBitmap *bitmap);
int if_font_colr_v1_bitmap(const IllcaFont *font, uint32_t glyph_id, float size, size_t palette, uint32_t foreground_rgba, const float *coords, size_t coord_count, IllcaColorBitmap *out);
bool if_font_has_hinting(const IllcaFont *font);
int if_font_hint_glyph(IllcaFont *font, uint32_t glyph_id, float size, float *points_xy, unsigned char *on_curve, uint32_t *contour_ends, size_t point_cap, size_t contour_cap, size_t *out_points, size_t *out_contours, bool *out_hinted);
int if_font_resolve(const IllcaFontChain *chain, const char *families_css, int weight, int style, float stretch_percent, uint32_t codepoint, size_t *out_index);
typedef struct {
    char family[128];
    char src_url[1024];
    char src_format[32];
    char src_local[128];
    int weight_min;
    int weight_max;
    int style;
    float stretch_min;
    float stretch_max;
    uint32_t unicode_ranges[8][2];
    int unicode_count;
    int font_display;
    float ascent_override;
    float descent_override;
    float line_gap_override;
    float size_adjust;
} IllcaFontFaceRule;
#ifndef IF_FACE_DESCRIPTOR_DEFINED
#define IF_FACE_DESCRIPTOR_DEFINED
typedef struct {
    char family[128];
    int weight_min;
    int weight_max;
    int style;
    float stretch_min;
    float stretch_max;
    uint32_t unicode_ranges[8][2];
    int unicode_count;
    int font_display;
    float size_adjust;
    float ascent_override;
    float descent_override;
    float line_gap_override;
} IllcaFaceDescriptor;
#endif
int if_font_parse_font_face(const char *css, IllcaFontFaceRule *out, size_t cap, size_t *out_len);
bool if_font_face_matches(const IllcaFontFaceRule *rule, const char *family, int weight, int style, float stretch_percent, uint32_t codepoint);
int if_font_face_select(const IllcaFontFaceRule *rules, size_t count, const char *families_css, int weight, int style, float stretch_percent, uint32_t codepoint, size_t *out_index);
int if_font_set_face_descriptor(IllcaFont *font, const IllcaFaceDescriptor *desc);
int if_font_get_face_descriptor(const IllcaFont *font, IllcaFaceDescriptor *out);
bool if_font_face_allows_codepoint(const IllcaFont *font, uint32_t codepoint);
int if_render_register_webfont(const unsigned char *data, size_t len, int face_index);
int if_render_set_font_file(int role, const char *path);
int if_render_set_font_data(int role, const unsigned char *data, size_t len, int face_index);
int if_render_font_role_family(int role, unsigned char *buf, size_t cap);
int if_render_font_role_has_glyph(int role, uint32_t codepoint);
typedef int (*IllcaHostColorGlyphFn)(void *ctx, uint32_t glyph_id, float size_px, IllcaColorBitmap *out);
int if_render_set_host_color_glyph_callback(IllcaHostColorGlyphFn cb, void *ctx);
int if_render_register_webfont_ex(const unsigned char *data, size_t len, int face_index, const IllcaFaceDescriptor *desc);
int if_render_register_webfont_local(const char *local_name, const IllcaFaceDescriptor *desc);
size_t if_render_webfont_count(void);
void if_render_clear_webfonts(void);
int if_render_webfont_display_state(int font_display, int elapsed_ms, bool loaded);
int if_text_white_space_process(const unsigned char *text, size_t len, int mode, unsigned char *out, size_t cap, size_t *out_len);
int if_text_break_opportunities_ex(const unsigned char *text, size_t len, int word_break, int overflow_wrap, int line_break, int hyphens, size_t *out_offsets, unsigned char *out_mandatory, size_t cap, size_t *out_count);
int if_text_transform(const unsigned char *text, size_t len, int mode, bool turkish, unsigned char *out, size_t cap, size_t *out_len);
int if_text_font_index_for(const IllcaFontChain *chain, const char *families_css, int weight, int style, float stretch_percent, uint32_t codepoint, size_t *out_index);
int if_text_shape_css(const IllcaFontChain *chain, const char *families_css, int weight, int style, float stretch_percent, const char *text, size_t len, float size, int flags, IllcaShapedGlyph *out, size_t cap, size_t *out_count, float *out_width);
int if_text_shape_css_lang(const IllcaFontChain *chain, const char *families_css, int weight, int style, float stretch_percent, const char *text, size_t len, float size, int flags, const char *lang, IllcaShapedGlyph *out, size_t cap, size_t *out_count, float *out_width);
int if_text_measure_css(const IllcaFontChain *chain, const char *families_css, int weight, int style, float stretch_percent, const char *text, size_t len, float size, float letter_spacing, float word_spacing, float *out_width);
int if_text_measure_css_lang(const IllcaFontChain *chain, const char *families_css, int weight, int style, float stretch_percent, const char *text, size_t len, float size, float letter_spacing, float word_spacing, const char *lang, float *out_width);
int if_text_measure_ex(const IllcaFontChain *chain, const unsigned char *text, size_t len, float size, float letter_spacing, float word_spacing, float tab_size, int white_space_mode, float *out_width);
int if_text_intrinsic_widths(const IllcaFontChain *chain, const unsigned char *text, size_t len, float size, float letter_spacing, float word_spacing, int white_space_mode, int word_break, int overflow_wrap, float *out_min, float *out_max);

/* woff2.zig */
int if_font_woff2_info(const unsigned char *data, size_t len, uint32_t *flavor_out, uint32_t *num_tables_out, uint32_t *major_out, uint32_t *minor_out);
int if_font_woff2_metadata(const unsigned char *data, size_t len, unsigned char **out_data, size_t *out_len);
int if_font_woff2_private_data(const unsigned char *data, size_t len, unsigned char **out_data, size_t *out_len);

#ifdef __cplusplus
}
#endif
#endif
