#include "if_font.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
static int checks = 0;
static int failures = 0;
#define CHECK(cond) do { checks++; if (!(cond)) { failures++; printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } } while (0)
static long ink_sum(const IllcaGlyphBitmap *b) {
    long total = 0;
    if (!b->pixels) return 0;
    for (int y = 0; y < b->height; y++)
        for (int x = 0; x < b->width; x++) total += b->pixels[y * b->stride + x];
    return total;
}
static int ink_pixels(const IllcaGlyphBitmap *b) {
    int total = 0;
    if (!b->pixels) return 0;
    for (int y = 0; y < b->height; y++)
        for (int x = 0; x < b->width; x++) if (b->pixels[y * b->stride + x] > 0) total++;
    return total;
}
static int aa_pixels(const IllcaGlyphBitmap *b) {
    int total = 0;
    if (!b->pixels) return 0;
    for (int y = 0; y < b->height; y++)
        for (int x = 0; x < b->width; x++) {
            unsigned char v = b->pixels[y * b->stride + x];
            if (v > 0 && v < 255) total++;
        }
    return total;
}
static int max_pixel(const IllcaGlyphBitmap *b) {
    int total = 0;
    if (!b->pixels) return 0;
    for (int y = 0; y < b->height; y++)
        for (int x = 0; x < b->width; x++) if (b->pixels[y * b->stride + x] > total) total = b->pixels[y * b->stride + x];
    return total;
}
static void print_bitmap(const char *label, const IllcaGlyphBitmap *b) {
    printf("%s %dx%d left=%d top=%d advance=%.2f ink=%ld inkpx=%d aa=%d max=%d\n", label, b->width, b->height, b->left, b->top, b->advance_x, ink_sum(b), ink_pixels(b), aa_pixels(b), max_pixel(b));
    if (!b->pixels) return;
    const char *ramp = " .:-=+*#%@";
    for (int y = 0; y < b->height; y++) {
        for (int x = 0; x < b->width; x++) putchar(ramp[b->pixels[y * b->stride + x] * 9 / 255]);
        putchar('\n');
    }
}
static bool contains_size(const size_t *arr, size_t n, size_t v) {
    for (size_t i = 0; i < n; i++) if (arr[i] == v) return true;
    return false;
}
int main(void) {
    const char *dejavu_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf";
    const char *arabic_path = "/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf";
    const char *cjk_path = "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc";
    IllcaFont *font = NULL;
    CHECK(if_font_load_file(dejavu_path, 0, &font) == 0);
    CHECK(font != NULL);
    if (!font) { printf("cannot load DejaVu\n"); return 1; }
    IllcaFontInfo info;
    CHECK(if_font_info(font, &info) == 0);
    CHECK(info.units_per_em == 2048);
    CHECK(info.num_glyphs > 6000);
    CHECK(info.ascender > 0);
    CHECK(info.descender < 0);
    CHECK(info.weight_class == 400);
    CHECK(info.cap_height > 1000);
    CHECK(!info.is_cff);
    CHECK(!info.is_bold);
    CHECK(if_font_family_name(font) != NULL && strstr(if_font_family_name(font), "DejaVu") != NULL);
    CHECK(if_font_style_name(font) != NULL);
    CHECK(if_font_full_name(font) != NULL && strstr(if_font_full_name(font), "DejaVu") != NULL);
    CHECK(if_font_postscript_name(font) != NULL);
    printf("font family=%s style=%s full=%s ps=%s upem=%d glyphs=%d asc=%d desc=%d cap=%d\n",
        if_font_family_name(font), if_font_style_name(font), if_font_full_name(font),
        if_font_postscript_name(font), info.units_per_em, info.num_glyphs, info.ascender, info.descender, info.cap_height);
    uint32_t gid_a = if_font_glyph_id(font, 'A');
    CHECK(gid_a != 0);
    CHECK(if_font_has_glyph(font, 'A'));
    CHECK(if_font_has_glyph(font, 0x03B1));
    CHECK(!if_font_has_glyph(font, 0x65E5));
    CHECK(if_font_glyph_id(font, 0x65E5) == 0);
    IllcaGlyphMetrics met;
    CHECK(if_font_codepoint_metrics(font, 'A', 48.0f, &met) == 0);
    CHECK(fabsf(met.advance_x - 1401.0f / 2048.0f * 48.0f) < 0.01f);
    CHECK(met.x_max > met.x_min);
    CHECK(met.y_max > 30.0f);
    CHECK(met.point_count >= 8);
    CHECK(met.contour_count >= 2);
    printf("A metrics advance=%.3f bbox=%.2f,%.2f..%.2f,%.2f points=%d contours=%d\n", met.advance_x, met.x_min, met.y_min, met.x_max, met.y_max, met.point_count, met.contour_count);
    float points[4096];
    unsigned char on_curve[2048];
    uint32_t contour_ends[128];
    size_t n_points = 0, n_contours = 0;
    CHECK(if_font_glyph_outline(font, gid_a, points, on_curve, contour_ends, 2048, 128, &n_points, &n_contours) == 0);
    CHECK(n_points >= 8);
    CHECK(n_contours >= 2);
    CHECK(contour_ends[n_contours - 1] == n_points - 1);
    IllcaGlyphMetrics met_e, met_eacute;
    CHECK(if_font_codepoint_metrics(font, 'e', 48.0f, &met_e) == 0);
    CHECK(if_font_codepoint_metrics(font, 0x00E9, 48.0f, &met_eacute) == 0);
    CHECK(met_eacute.point_count > met_e.point_count);
    CHECK(met_eacute.contour_count >= 2);
    printf("e points=%d eacute points=%d contours=%d\n", met_e.point_count, met_eacute.point_count, met_eacute.contour_count);
    IllcaGlyphBitmap bmp_a = {0};
    CHECK(if_font_rasterize_codepoint(font, 'A', 48.0f, 0, &bmp_a) == 0);
    CHECK(bmp_a.width >= 28 && bmp_a.width <= 36);
    CHECK(bmp_a.height >= 30 && bmp_a.height <= 38);
    CHECK(bmp_a.top >= 30);
    CHECK(ink_sum(&bmp_a) > 20000);
    CHECK(max_pixel(&bmp_a) == 255);
    CHECK(aa_pixels(&bmp_a) > 10);
    print_bitmap("A", &bmp_a);
    IllcaGlyphBitmap bmp_space = {0};
    CHECK(if_font_rasterize_codepoint(font, ' ', 48.0f, 0, &bmp_space) == 0);
    CHECK(bmp_space.width == 0 && bmp_space.height == 0);
    CHECK(bmp_space.advance_x > 10.0f);
    if_font_bitmap_free(&bmp_space);
    IllcaGlyphBitmap bmp_g = {0};
    CHECK(if_font_rasterize_codepoint(font, 'g', 48.0f, 0, &bmp_g) == 0);
    CHECK(bmp_g.height > bmp_a.height - 12);
    CHECK(bmp_g.height - bmp_g.top > 4);
    CHECK(ink_sum(&bmp_g) > 10000);
    print_bitmap("g", &bmp_g);
    if_font_bitmap_free(&bmp_g);
    IllcaGlyphBitmap bmp_o = {0};
    CHECK(if_font_rasterize_codepoint(font, 'O', 48.0f, 0, &bmp_o) == 0);
    CHECK(bmp_o.pixels != NULL);
    if (bmp_o.pixels) {
        int cx = bmp_o.width / 2, cy = bmp_o.height / 2;
        CHECK(bmp_o.pixels[cy * bmp_o.stride + cx] < 50);
        CHECK(ink_sum(&bmp_o) > 20000);
    }
    if_font_bitmap_free(&bmp_o);
    IllcaGlyphBitmap bmp_bold = {0}, bmp_italic = {0};
    CHECK(if_font_rasterize_codepoint(font, 'A', 48.0f, IF_FONT_SYNTHETIC_BOLD, &bmp_bold) == 0);
    CHECK(ink_sum(&bmp_bold) > ink_sum(&bmp_a));
    CHECK(if_font_rasterize_codepoint(font, 'A', 48.0f, IF_FONT_SYNTHETIC_ITALIC, &bmp_italic) == 0);
    CHECK(ink_sum(&bmp_italic) > 10000);
    if (bmp_italic.pixels) {
        double top_sum = 0, top_w = 0, bot_sum = 0, bot_w = 0;
        for (int y = 0; y < bmp_italic.height; y++)
            for (int x = 0; x < bmp_italic.width; x++) {
                double v = bmp_italic.pixels[y * bmp_italic.stride + x];
                if (y < bmp_italic.height / 3) { top_sum += v * x; top_w += v; }
                if (y >= bmp_italic.height * 2 / 3) { bot_sum += v * x; bot_w += v; }
            }
        CHECK(top_w > 0 && bot_w > 0 && top_sum / top_w > bot_sum / bot_w + 1.0);
        printf("italic centroid top=%.2f bottom=%.2f bold_ink=%ld normal_ink=%ld\n", top_sum / top_w, bot_sum / bot_w, ink_sum(&bmp_bold), ink_sum(&bmp_a));
    }
    if_font_bitmap_free(&bmp_bold);
    if_font_bitmap_free(&bmp_italic);
    unsigned char canvas[64 * 64];
    memset(canvas, 0, sizeof(canvas));
    CHECK(if_font_render_glyph(font, gid_a, 48.0f, 0, canvas, 64, 64, 64, 4.0f, 50.0f) == 0);
    long canvas_ink = 0;
    for (size_t i = 0; i < sizeof(canvas); i++) canvas_ink += canvas[i];
    CHECK(canvas_ink > 20000);
    CHECK(if_font_render_glyph(font, gid_a, 48.0f, 0, canvas, 64, 64, 64, -20.0f, 10.0f) == 0);
    CHECK(if_font_rasterize_glyph(font, gid_a, -1.0f, 0, &bmp_space) != 0);
    CHECK(if_font_glyph_metrics(font, 999999, 48.0f, &met) != 0);
    float kern = 0;
    uint32_t gid_v = if_font_glyph_id(font, 'V');
    CHECK(if_font_kerning(font, gid_a, gid_v, 48.0f, &kern) == 0);
    CHECK(kern < -1.0f);
    printf("kern AV at 48px = %.3f\n", kern);
    uint32_t pair[2] = { if_font_glyph_id(font, 'f'), if_font_glyph_id(font, 'i') };
    uint32_t lig = 0;
    size_t consumed = 0;
    CHECK(if_font_gsub_ligature(font, pair, 2, &lig, &consumed) == 0);
    CHECK(consumed == 2);
    CHECK(lig == if_font_glyph_id(font, 0xFB01));
    uint32_t single_in = if_font_glyph_id(font, 0x00A1);
    uint32_t single_out = 0;
    CHECK(if_font_gsub_single(font, single_in, &single_out) == 0);
    CHECK(single_out != 0 && single_out != single_in);
    float mark_dx = 0, mark_dy = 0;
    int mark_rc = if_font_gpos_mark(font, if_font_glyph_id(font, 0x05D0), if_font_glyph_id(font, 0x05B0), 48.0f, &mark_dx, &mark_dy);
    printf("gpos_mark hebrew rc=%d dx=%.3f dy=%.3f\n", mark_rc, mark_dx, mark_dy);
    CHECK(mark_rc == 0);
    CHECK(isfinite(mark_dx) && isfinite(mark_dy));
    IllcaFont *arabic = NULL;
    CHECK(if_font_load_file(arabic_path, 0, &arabic) == 0);
    CHECK(arabic != NULL);
    if (arabic) {
        IllcaFontInfo ainfo;
        CHECK(if_font_info(arabic, &ainfo) == 0);
        CHECK(ainfo.units_per_em == 1000);
        CHECK(if_font_has_glyph(arabic, 0x0628));
        CHECK(!if_font_has_glyph(arabic, 'A'));
        float gpos_adv = 0, gpos_x = 0, gpos_y = 0;
        int gpos_rc = if_font_gpos_single(arabic, if_font_glyph_id(arabic, 0x062F), 48.0f, &gpos_adv, &gpos_x, &gpos_y);
        printf("gpos_single arabic dal rc=%d adv=%.3f x=%.3f y=%.3f\n", gpos_rc, gpos_adv, gpos_x, gpos_y);
        CHECK(gpos_rc == 0);
    }
    IllcaFontChain *chain = if_font_chain_new();
    CHECK(chain != NULL);
    CHECK(if_font_chain_add(chain, font, false) == 0);
    if (arabic) CHECK(if_font_chain_add(chain, arabic, false) == 0);
    CHECK(if_font_chain_count(chain) == 2);
    size_t fi = 99;
    uint32_t fgid = 0;
    CHECK(if_font_chain_lookup(chain, 'A', &fi, &fgid) == 0 && fi == 0 && fgid == gid_a);
    CHECK(if_font_chain_lookup(chain, 0x0628, &fi, &fgid) == 0 && fgid != 0);
    IllcaFontChain *chain_arabic_first = if_font_chain_new();
    CHECK(chain_arabic_first != NULL);
    if (arabic) CHECK(if_font_chain_add(chain_arabic_first, arabic, false) == 0);
    CHECK(if_font_chain_add(chain_arabic_first, font, false) == 0);
    CHECK(if_font_chain_lookup(chain_arabic_first, 'A', &fi, &fgid) == 0 && fi == 1 && fgid == gid_a);
    CHECK(if_font_chain_lookup(chain_arabic_first, 0x0628, &fi, &fgid) == 0 && fi == 0 && fgid != 0);
    CHECK(if_font_chain_lookup(chain, 0x65E5, &fi, &fgid) != 0 && fgid == 0);
    float width = 0;
    CHECK(if_font_chain_measure_utf8(chain, "Hello", 5, 32.0f, &width) == 0 && width > 50.0f);
    IllcaGlyphBitmap bmp_chain = {0};
    CHECK(if_font_chain_rasterize_codepoint(chain, 0x0628, 48.0f, 0, &bmp_chain) == 0);
    CHECK(ink_sum(&bmp_chain) > 1000);
    print_bitmap("beh-fallback", &bmp_chain);
    if_font_bitmap_free(&bmp_chain);
    IllcaShapedGlyph shaped[64];
    size_t shaped_count = 0;
    float shaped_width = 0;
    CHECK(if_text_shape(chain, "fi", 2, 48.0f, 0, shaped, 64, &shaped_count, &shaped_width) == 0);
    CHECK(shaped_count == 1);
    CHECK(shaped[0].glyph_id == if_font_glyph_id(font, 0xFB01));
    CHECK(shaped_width > 20.0f);
    const char *office = "office";
    CHECK(if_text_shape(chain, office, strlen(office), 48.0f, 0, shaped, 64, &shaped_count, &shaped_width) == 0);
    printf("office shaped count=%zu width=%.2f glyphs=", shaped_count, shaped_width);
    for (size_t i = 0; i < shaped_count; i++) printf("%u ", shaped[i].glyph_id);
    printf("\n");
    CHECK(shaped_count < 6);
    const char *beh2 = "\xD8\xA8\xD8\xA8";
    CHECK(if_text_shape(chain, beh2, strlen(beh2), 48.0f, 0, shaped, 64, &shaped_count, &shaped_width) == 0);
    CHECK(shaped_count == 2);
    if (shaped_count == 2) {
        const IllcaFont *used = if_font_chain_font(chain, shaped[0].font_index);
        CHECK(shaped[0].glyph_id == if_font_glyph_id(used, 0xFE91));
        CHECK(shaped[1].glyph_id == if_font_glyph_id(used, 0xFE90));
    }
    CHECK(if_text_shape(chain_arabic_first, beh2, strlen(beh2), 48.0f, 0, shaped, 64, &shaped_count, &shaped_width) == 0);
    CHECK(shaped_count == 2);
    if (arabic && shaped_count == 2) {
        CHECK(shaped[0].font_index == 0);
        CHECK(shaped[0].glyph_id == if_font_glyph_id(arabic, 0xFE91));
        CHECK(shaped[1].glyph_id == if_font_glyph_id(arabic, 0xFE90));
    }
    printf("beh beh glyphs=%u %u width=%.2f\n", shaped[0].glyph_id, shaped_count > 1 ? shaped[1].glyph_id : 0, shaped_width);
    const char *beh1 = "\xD8\xA8";
    CHECK(if_text_shape(chain, beh1, strlen(beh1), 48.0f, 0, shaped, 64, &shaped_count, &shaped_width) == 0);
    CHECK(shaped_count == 1);
    CHECK(shaped[0].glyph_id == if_font_glyph_id(if_font_chain_font(chain, shaped[0].font_index), 0xFE8F));
    const char *salam = "\xD8\xB3\xD9\x84\xD8\xA7\xD9\x85";
    CHECK(if_text_shape(chain, salam, strlen(salam), 48.0f, 0, shaped, 64, &shaped_count, &shaped_width) == 0);
    printf("salam shaped count=%zu width=%.2f glyphs=", shaped_count, shaped_width);
    for (size_t i = 0; i < shaped_count; i++) printf("%u ", shaped[i].glyph_id);
    printf("\n");
    CHECK(shaped_count >= 2 && shaped_count <= 4);
    CHECK(shaped_width > 20.0f);
    const char *combining = "e\xCC\x81";
    CHECK(if_text_shape(chain, combining, strlen(combining), 48.0f, 0, shaped, 64, &shaped_count, &shaped_width) == 0);
    CHECK(shaped_count == 2);
    CHECK(shaped[1].x_advance == 0.0f);
    float e_width = 0;
    CHECK(if_text_measure(chain, "e", 1, 48.0f, &e_width) == 0);
    CHECK(fabsf(shaped_width - e_width) < 0.01f);
    float av_width = 0, a_width = 0, v_width = 0;
    CHECK(if_text_measure(chain, "AV", 2, 48.0f, &av_width) == 0);
    CHECK(if_text_measure(chain, "A", 1, 48.0f, &a_width) == 0);
    CHECK(if_text_measure(chain, "V", 1, 48.0f, &v_width) == 0);
    CHECK(av_width < a_width + v_width - 1.0f);
    printf("measure AV=%.3f A+V=%.3f\n", av_width, a_width + v_width);
    float hello_width = 0, hi_width = 0;
    CHECK(if_text_measure(chain, "Hello", 5, 32.0f, &hello_width) == 0);
    CHECK(if_text_measure(chain, "Hi", 2, 32.0f, &hi_width) == 0);
    CHECK(hello_width > hi_width);
    unsigned char text_canvas[256 * 80];
    memset(text_canvas, 0, sizeof(text_canvas));
    CHECK(if_text_render(chain, "Hello", 5, 48.0f, 0, text_canvas, 256, 80, 256, 4.0f, 56.0f) == 0);
    long text_ink = 0;
    for (size_t i = 0; i < sizeof(text_canvas); i++) text_ink += text_canvas[i];
    CHECK(text_ink > 30000);
    memset(text_canvas, 0, sizeof(text_canvas));
    CHECK(if_text_render(chain, salam, strlen(salam), 48.0f, 0, text_canvas, 256, 80, 256, 4.0f, 56.0f) == 0);
    text_ink = 0;
    for (size_t i = 0; i < sizeof(text_canvas); i++) text_ink += text_canvas[i];
    CHECK(text_ink > 5000);
    printf("rendered salam ink=%ld\n", text_ink);
    IllcaFont *cjk = NULL;
    CHECK(if_font_load_file(cjk_path, 0, &cjk) == 0);
    CHECK(cjk != NULL);
    if (cjk) {
        IllcaFontInfo cinfo;
        CHECK(if_font_info(cjk, &cinfo) == 0);
        CHECK(cinfo.is_cff);
        CHECK(cinfo.cff_charstrings > 1000);
        CHECK(if_font_family_name(cjk) != NULL && strstr(if_font_family_name(cjk), "Noto") != NULL);
        CHECK(if_font_has_glyph(cjk, 0x65E5));
        IllcaGlyphMetrics cmet;
        CHECK(if_font_codepoint_metrics(cjk, 0x65E5, 48.0f, &cmet) == 0);
        CHECK(cmet.advance_x > 40.0f);
        CHECK(cmet.point_count > 10);
        IllcaGlyphBitmap bmp_cjk = {0};
        CHECK(if_font_rasterize_codepoint(cjk, 0x65E5, 48.0f, 0, &bmp_cjk) == 0);
        CHECK(bmp_cjk.width > 30 && bmp_cjk.height > 30);
        CHECK(ink_sum(&bmp_cjk) > 20000);
        CHECK(aa_pixels(&bmp_cjk) > 5);
        print_bitmap("CFF U+65E5", &bmp_cjk);
        if_font_bitmap_free(&bmp_cjk);
        IllcaFont *bad_face = NULL;
        CHECK(if_font_load_file(cjk_path, 999, &bad_face) != 0);
        CHECK(bad_face == NULL);
    }
    IllcaFont *fmt4_font = NULL;
    CHECK(if_font_load_file("/usr/share/fonts/truetype/dejavu/DejaVuSans-ExtraLight.ttf", 0, &fmt4_font) == 0);
    if (fmt4_font) {
        CHECK(if_font_glyph_id(fmt4_font, 'A') != 0);
        CHECK(if_font_glyph_id(fmt4_font, 0x03B1) != 0);
        CHECK(if_font_glyph_id(fmt4_font, 0x1F600) == 0);
        IllcaGlyphBitmap bmp_fmt4 = {0};
        CHECK(if_font_rasterize_codepoint(fmt4_font, 'A', 48.0f, 0, &bmp_fmt4) == 0);
        CHECK(ink_sum(&bmp_fmt4) > 5000);
        if_font_bitmap_free(&bmp_fmt4);
        if_font_destroy(fmt4_font);
    }
    FILE *fp = fopen(dejavu_path, "rb");
    CHECK(fp != NULL);
    unsigned char *font_bytes = NULL;
    long font_len = 0;
    if (fp) {
        fseek(fp, 0, SEEK_END);
        font_len = ftell(fp);
        fseek(fp, 0, SEEK_SET);
        font_bytes = malloc(font_len);
        CHECK(font_bytes != NULL);
        CHECK(fread(font_bytes, 1, font_len, fp) == (size_t)font_len);
        fclose(fp);
    }
    if (font_bytes) {
        IllcaFont *tmp = NULL;
        CHECK(if_font_load_memory(font_bytes, 100, 0, &tmp) != 0);
        CHECK(if_font_load_memory(font_bytes, 12, 0, &tmp) != 0);
        unsigned char garbage[256];
        for (int i = 0; i < 256; i++) garbage[i] = (unsigned char)(i * 37 + 11);
        CHECK(if_font_load_memory(garbage, sizeof(garbage), 0, &tmp) != 0);
        CHECK(if_font_load_memory(NULL, 100, 0, &tmp) != 0);
        unsigned char *mutated = malloc(font_len);
        CHECK(mutated != NULL);
        if (mutated) {
            memcpy(mutated, font_bytes, font_len);
            for (int i = 12; i < 12 + 16 * 20 && i < font_len; i += 16) {
                mutated[i + 8] = 0xFF;
                mutated[i + 9] = 0xFF;
                mutated[i + 10] = 0xFF;
                mutated[i + 11] = 0xF0;
            }
            int rc = if_font_load_memory(mutated, font_len, 0, &tmp);
            CHECK(rc != 0 || tmp != NULL);
            if (tmp) {
                IllcaGlyphBitmap mb = {0};
                (void)if_font_rasterize_codepoint(tmp, 'A', 32.0f, 0, &mb);
                if_font_bitmap_free(&mb);
                if_font_destroy(tmp);
                tmp = NULL;
            }
            memcpy(mutated, font_bytes, font_len);
            for (long i = font_len / 2; i < font_len; i += 997) mutated[i] ^= 0xFF;
            rc = if_font_load_memory(mutated, font_len, 0, &tmp);
            CHECK(rc != 0 || tmp != NULL);
            if (tmp) {
                IllcaGlyphBitmap mb = {0};
                (void)if_font_rasterize_codepoint(tmp, 'A', 32.0f, 0, &mb);
                if_font_bitmap_free(&mb);
                (void)if_font_glyph_id(tmp, 'A');
                if_font_destroy(tmp);
                tmp = NULL;
            }
            free(mutated);
        }
        free(font_bytes);
    }
    CHECK(if_text_bidi_class('a') == IF_BIDI_L);
    CHECK(if_text_bidi_class(0x05D0) == IF_BIDI_R);
    CHECK(if_text_bidi_class(0x0628) == IF_BIDI_AL);
    CHECK(if_text_bidi_class('5') == IF_BIDI_EN);
    CHECK(if_text_bidi_class(0x0665) == IF_BIDI_AN);
    CHECK(if_text_bidi_class(0x0301) == IF_BIDI_NSM);
    CHECK(if_text_bidi_class(' ') == IF_BIDI_WS);
    CHECK(if_text_bidi_class('!') == IF_BIDI_ON);
    CHECK(if_text_script('a') == IF_SCRIPT_LATIN);
    CHECK(if_text_script(0x05D0) == IF_SCRIPT_HEBREW);
    CHECK(if_text_script(0x0628) == IF_SCRIPT_ARABIC);
    CHECK(if_text_script(0x65E5) == IF_SCRIPT_HAN);
    CHECK(if_text_script(0x3042) == IF_SCRIPT_HIRAGANA);
    unsigned char levels[64];
    uint32_t visual[64];
    size_t bidi_count = 0;
    const char *mixed1 = "abc \xD7\x90\xD7\x91\xD7\x92 def";
    CHECK(if_text_bidi_levels(mixed1, strlen(mixed1), -1, levels, visual, 64, &bidi_count) == 0);
    CHECK(bidi_count == 11);
    CHECK(levels[0] == 0 && levels[4] == 1 && levels[5] == 1 && levels[6] == 1 && levels[8] == 0);
    CHECK(visual[0] == 0 && visual[3] == 3 && visual[4] == 6 && visual[5] == 5 && visual[6] == 4 && visual[7] == 7);
    const char *mixed2 = "\xD7\x90\xD7\x91\xD7\x92 abc \xD7\x90\xD7\x91\xD7\x92";
    CHECK(if_text_bidi_levels(mixed2, strlen(mixed2), -1, levels, visual, 64, &bidi_count) == 0);
    CHECK(bidi_count == 11);
    CHECK(levels[0] == 1 && levels[4] == 2 && levels[5] == 2 && levels[10] == 1);
    const uint32_t expect_visual2[11] = {10, 9, 8, 7, 4, 5, 6, 3, 2, 1, 0};
    CHECK(memcmp(visual, expect_visual2, sizeof(expect_visual2)) == 0);
    const char *arabic_digits = "\xD8\xA7\xD8\xA8 123";
    CHECK(if_text_bidi_levels(arabic_digits, strlen(arabic_digits), -1, levels, visual, 64, &bidi_count) == 0);
    CHECK(bidi_count == 6);
    CHECK(levels[0] == 1 && levels[3] == 2 && levels[4] == 2 && levels[5] == 2);
    CHECK(visual[0] == 3 && visual[1] == 4 && visual[2] == 5);
    const char *ltr_digits = "abc 123 \xD7\x90\xD7\x91\xD7\x92";
    CHECK(if_text_bidi_levels(ltr_digits, strlen(ltr_digits), -1, levels, visual, 64, &bidi_count) == 0);
    CHECK(levels[4] == 0 && levels[8] == 1);
    const char *trailing = "\xD7\x90\xD7\x91\xD7\x92 ";
    CHECK(if_text_bidi_levels(trailing, strlen(trailing), 0, levels, visual, 64, &bidi_count) == 0);
    CHECK(levels[0] == 1 && levels[3] == 0);
    const char *embedded = "a \xE2\x80\xAB\xD7\x90\xD7\x91\xD7\x92\xE2\x80\xAC b";
    CHECK(if_text_bidi_levels(embedded, strlen(embedded), -1, levels, visual, 64, &bidi_count) == 0);
    CHECK(bidi_count == 9);
    CHECK(levels[3] >= 1 && levels[5] >= 1);
    bool found_reverse = false;
    for (size_t i = 0; i + 2 < bidi_count; i++) if (visual[i] == 5 && visual[i + 1] == 4 && visual[i + 2] == 3) found_reverse = true;
    CHECK(found_reverse);
    size_t starts[64];
    size_t seg_count = 0;
    const char *cluster1 = "e\xCC\x81x";
    CHECK(if_text_grapheme_starts(cluster1, strlen(cluster1), starts, 64, &seg_count) == 0);
    CHECK(seg_count == 2 && starts[0] == 0 && starts[1] == 3);
    CHECK(if_text_grapheme_next(cluster1, strlen(cluster1), 0) == 3);
    const char *family = "\xF0\x9F\x91\xA8\xE2\x80\x8D\xF0\x9F\x91\xA9\xE2\x80\x8D\xF0\x9F\x91\xA7";
    CHECK(if_text_grapheme_starts(family, strlen(family), starts, 64, &seg_count) == 0);
    CHECK(seg_count == 1);
    const char *flags = "\xF0\x9F\x87\xAF\xF0\x9F\x87\xB5\xF0\x9F\x87\xBA\xF0\x9F\x87\xB8";
    CHECK(if_text_grapheme_starts(flags, strlen(flags), starts, 64, &seg_count) == 0);
    CHECK(seg_count == 2);
    const char *jamo = "\xE1\x84\x80\xE1\x85\xA1\xE1\x86\xA8";
    CHECK(if_text_grapheme_starts(jamo, strlen(jamo), starts, 64, &seg_count) == 0);
    CHECK(seg_count == 1);
    const char *crlf = "a\r\nb";
    CHECK(if_text_grapheme_starts(crlf, strlen(crlf), starts, 64, &seg_count) == 0);
    CHECK(seg_count == 3);
    const char *indic = "\xE0\xA4\x95\xE0\xA5\x8D\xE0\xA4\xB7";
    CHECK(if_text_grapheme_starts(indic, strlen(indic), starts, 64, &seg_count) == 0);
    CHECK(seg_count == 1);
    const char *thumb = "\xF0\x9F\x91\x8D\xF0\x9F\x8F\xBD";
    CHECK(if_text_grapheme_starts(thumb, strlen(thumb), starts, 64, &seg_count) == 0);
    CHECK(seg_count == 1);
    CHECK(if_text_word_starts("hello world", 11, starts, 64, &seg_count) == 0);
    CHECK(seg_count == 3 && starts[0] == 0 && starts[1] == 5 && starts[2] == 6);
    CHECK(if_text_word_starts("don't stop", 10, starts, 64, &seg_count) == 0);
    CHECK(seg_count == 3 && starts[1] == 5);
    CHECK(if_text_word_starts("123,456.78", 10, starts, 64, &seg_count) == 0);
    CHECK(seg_count == 1);
    CHECK(if_text_word_starts("hello-world", 11, starts, 64, &seg_count) == 0);
    CHECK(seg_count == 3 && starts[1] == 5 && starts[2] == 6);
    size_t opps[64];
    unsigned char mandatory[64];
    size_t opp_count = 0;
    CHECK(if_text_line_break_opportunities("hello world", 11, opps, mandatory, 64, &opp_count) == 0);
    CHECK(contains_size(opps, opp_count, 6));
    CHECK(!contains_size(opps, opp_count, 2));
    CHECK(if_text_line_break_opportunities("hello-world", 11, opps, mandatory, 64, &opp_count) == 0);
    CHECK(contains_size(opps, opp_count, 6));
    CHECK(if_text_line_break_opportunities("don't", 5, opps, mandatory, 64, &opp_count) == 0);
    CHECK(opp_count == 1 && opps[0] == 5);
    CHECK(if_text_line_break_opportunities("(hello)", 7, opps, mandatory, 64, &opp_count) == 0);
    CHECK(!contains_size(opps, opp_count, 1));
    CHECK(!contains_size(opps, opp_count, 6));
    CHECK(if_text_line_break_opportunities("123,456", 7, opps, mandatory, 64, &opp_count) == 0);
    CHECK(opp_count == 1 && opps[0] == 7);
    const char *kana = "\xE3\x81\x82\xE3\x81\x84\xE3\x81\x86\xE3\x81\x88\xE3\x81\x8A";
    CHECK(if_text_line_break_opportunities(kana, strlen(kana), opps, mandatory, 64, &opp_count) == 0);
    CHECK(contains_size(opps, opp_count, 3));
    CHECK(contains_size(opps, opp_count, 6));
    CHECK(contains_size(opps, opp_count, 12));
    CHECK(if_text_line_break_opportunities("hello, world", 12, opps, mandatory, 64, &opp_count) == 0);
    CHECK(!contains_size(opps, opp_count, 5));
    CHECK(contains_size(opps, opp_count, 7));
    CHECK(if_text_line_break_opportunities("hello\nworld", 11, opps, mandatory, 64, &opp_count) == 0);
    CHECK(contains_size(opps, opp_count, 6));
    bool saw_mandatory = false;
    for (size_t i = 0; i < opp_count; i++) if (opps[i] == 6 && mandatory[i]) saw_mandatory = true;
    CHECK(saw_mandatory);
    size_t line_starts[64];
    size_t line_count = 0;
    const char *wrap_text = "hello world hello world";
    CHECK(if_text_wrap(chain, wrap_text, strlen(wrap_text), 16.0f, 70.0f, line_starts, 64, &line_count) == 0);
    CHECK(line_count >= 2);
    CHECK(line_starts[0] == 0);
    printf("wrap lines=%zu starts=", line_count);
    for (size_t i = 0; i < line_count; i++) printf("%zu ", line_starts[i]);
    printf("\n");
    CHECK(if_text_wrap(chain, "hello\nworld", 11, 16.0f, 500.0f, line_starts, 64, &line_count) == 0);
    CHECK(line_count == 2 && line_starts[1] == 6);
    const char *long_word = "aaaaaaaaaaaaaaaaaaaa";
    CHECK(if_text_wrap(chain, long_word, strlen(long_word), 16.0f, 50.0f, line_starts, 64, &line_count) == 0);
    CHECK(line_count >= 3);
    printf("long word wrap lines=%zu\n", line_count);
    if_font_bitmap_free(&bmp_a);
    if_font_chain_destroy(chain_arabic_first);
    if_font_chain_destroy(chain);
    if (cjk) if_font_destroy(cjk);
    if (arabic) if_font_destroy(arabic);
    if_font_destroy(font);
    printf("test_font: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
