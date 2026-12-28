#define _DEFAULT_SOURCE 1
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <stdint.h>
#include <math.h>
#include <time.h>
#include <unistd.h>
#include "if_font.h"
#include "if_css2.h"
#include "group_m_fixtures.h"
typedef struct { unsigned char *data; size_t len; size_t cap; } Buf;
static int fails = 0, checks = 0;
#define CHECK(cond, msg) do { checks++; if (!(cond)) { fails++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, msg); } } while (0)
static const char *bufstr(Buf *b) { if (!b->data) return ""; b->data[b->len] = 0; return (const char *)b->data; }
int if_registrable_domain(const char *, Buf *);
int if_registrable_domain_ex(const char *, bool, Buf *);
int if_public_suffix(const char *, bool, Buf *);
bool if_is_public_suffix(const char *, bool);
size_t if_psl_rule_count(bool);
size_t if_psl_public_suffix_label_count(const char *, bool);
bool if_psl_is_subdomain(const char *, const char *);
bool if_psl_cookie_domain_allowed(const char *, const char *, bool);
bool if_psl_same_registrable_domain(const char *, const char *, bool);
bool if_same_site(const char *, const char *);
int if_x509_verify_pem(const unsigned char *, size_t, const unsigned char *, size_t, const char *, int64_t, char *, size_t);
static uint32_t be32(const unsigned char *p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3];
}
static long color_ink(const IllcaColorBitmap *b, int channel, int minv) {
    long n = 0;
    if (!b->pixels) return 0;
    for (int y = 0; y < b->height; y++)
        for (int x = 0; x < b->width; x++) {
            const unsigned char *px = b->pixels + y * b->stride + x * 4;
            if (px[3] > 200 && px[channel] > minv) n++;
        }
    return n;
}
static void test_woff2(void) {
    unsigned char *out = NULL;
    size_t out_len = 0;
    CHECK(if_font_woff2_decode(group_m_dejavu_woff2, group_m_dejavu_woff2_len, &out, &out_len) == 0, "woff2 decode");
    CHECK(out_len > 2000, "woff2 decoded size");
    if (out) {
        uint32_t sum = 0;
        for (size_t i = 0; i + 4 <= out_len; i += 4) sum += be32(out + i);
        CHECK(sum == 0xB1B0AFBAu, "woff2 checksum adjustment");
    }
    IllcaFont *font = NULL;
    CHECK(if_font_load_memory(group_m_dejavu_woff2, group_m_dejavu_woff2_len, 0, &font) == 0, "woff2 load");
    CHECK(font != NULL, "woff2 font");
    if (font) {
        CHECK(if_font_family_name(font) && strstr(if_font_family_name(font), "DejaVu"), "woff2 family");
        CHECK(if_font_glyph_id(font, 'A') != 0, "woff2 gid A");
        CHECK(if_font_glyph_id(font, 0xE9) != 0, "woff2 gid eacute composite");
        CHECK(if_font_glyph_id(font, 0x3A9) != 0, "woff2 gid Omega");
        IllcaGlyphBitmap bmp = {0};
        CHECK(if_font_rasterize_codepoint(font, 0xE9, 48, 0, &bmp) == 0, "woff2 raster eacute");
        long ink = 0;
        if (bmp.pixels) for (int i = 0; i < bmp.height * bmp.stride; i++) ink += bmp.pixels[i];
        CHECK(ink > 10000, "woff2 eacute ink");
        if_font_bitmap_free(&bmp);
        IllcaFont *font2 = NULL;
        CHECK(if_font_load_memory(out, out_len, 0, &font2) == 0, "woff2 decoded sfnt load");
        if (font2) {
            float a1 = if_font_codepoint_advance(font, 'A', 48);
            float a2 = if_font_codepoint_advance(font2, 'A', 48);
            CHECK(fabsf(a1 - a2) < 0.001f, "woff2 advance matches sfnt");
            if_font_destroy(font2);
        }
        if_font_destroy(font);
    }
    free(out);
    IllcaFont *cjk = NULL;
    CHECK(if_font_load_memory(group_m_cjk_woff2, group_m_cjk_woff2_len, 0, &cjk) == 0, "woff2 cff load");
    if (cjk) {
        uint32_t gid = if_font_glyph_id(cjk, 0x3042);
        CHECK(gid != 0, "woff2 cff gid");
        IllcaGlyphBitmap bmp = {0};
        CHECK(if_font_rasterize_glyph(cjk, gid, 48, 0, &bmp) == 0, "woff2 cff raster");
        long ink = 0;
        if (bmp.pixels) for (int i = 0; i < bmp.height * bmp.stride; i++) ink += bmp.pixels[i];
        CHECK(ink > 1000, "woff2 cff ink");
        if_font_bitmap_free(&bmp);
        if_font_destroy(cjk);
    }
    unsigned char *bad = malloc(group_m_dejavu_woff2_len);
    memcpy(bad, group_m_dejavu_woff2, group_m_dejavu_woff2_len);
    bad[group_m_dejavu_woff2_len / 2] ^= 0xFF;
    IllcaFont *badfont = NULL;
    int rc = if_font_load_memory(bad, group_m_dejavu_woff2_len, 0, &badfont);
    if (rc == 0 && badfont) if_font_destroy(badfont);
    CHECK(if_font_load_memory(group_m_dejavu_woff2, 20, 0, &badfont) != 0, "woff2 truncated rejected");
    free(bad);
}
static void test_colr(void) {
    IllcaFont *font = NULL;
    CHECK(if_font_load_memory(group_m_colr_ttf, group_m_colr_ttf_len, 0, &font) == 0, "colr load");
    if (!font) return;
    CHECK(if_font_colr_version(font) == 1, "colr version 1");
    CHECK(if_font_has_color(font), "colr has color");
    uint32_t gid_a = if_font_glyph_id(font, 'A');
    IllcaPaintOp ops[64];
    size_t nops = 0;
    CHECK(if_font_colr_v1_ops(font, gid_a, 0, 0x000000FF, NULL, 0, ops, 64, &nops) == 0, "colr ops A");
    CHECK(nops == 4, "colr ops A count");
    if (nops == 4) {
        CHECK(ops[0].kind == 2 && ops[0].mode == 0, "colr A gradient op");
        CHECK(ops[1].kind == 3 && ops[2].kind == 3, "colr A stops");
        CHECK(ops[3].kind == 1, "colr A fill op");
        CHECK(fabsf(ops[3].alpha - 0.5f) < 0.01f, "colr A fill alpha");
    }
    IllcaColorLayer layers[8];
    size_t nlayers = 0;
    CHECK(if_font_color_layers(font, gid_a, 0, layers, 8, &nlayers) == 0, "colr layers v1");
    CHECK(nlayers == 2, "colr layers v1 count");
    IllcaColorBitmap bmp = {0};
    CHECK(if_font_colr_v1_bitmap(font, gid_a, 64, 0, 0x000000FF, NULL, 0, &bmp) == 0, "colr bitmap A");
    CHECK(bmp.width > 20 && bmp.height > 20, "colr bitmap A size");
    CHECK(color_ink(&bmp, 0, 100) > 20, "colr bitmap A red channel");
    CHECK(color_ink(&bmp, 2, 100) > 20, "colr bitmap A blue channel");
    CHECK(color_ink(&bmp, 1, 60) > 20, "colr bitmap A green layer");
    if_font_color_bitmap_free(&bmp);
    uint32_t gid_e = if_font_glyph_id(font, 'e');
    CHECK(if_font_colr_v1_ops(font, gid_e, 0, 0x000000FF, NULL, 0, ops, 64, &nops) == 0, "colr ops e");
    CHECK(nops >= 5 && ops[0].kind == 4 && ops[0].mode == 23, "colr e composite multiply");
    CHECK(if_font_color_bitmap(font, gid_e, 64, &bmp) == 0, "colr bitmap e via color_bitmap");
    CHECK(color_ink(&bmp, 0, 50) > 10, "colr bitmap e ink");
    if_font_color_bitmap_free(&bmp);
    uint32_t gid_g = if_font_glyph_id(font, 'g');
    CHECK(if_font_colr_v1_bitmap(font, gid_g, 64, 0, 0x000000FF, NULL, 0, &bmp) == 0, "colr bitmap g sweep");
    CHECK(color_ink(&bmp, 0, 100) > 10 && color_ink(&bmp, 2, 100) > 10, "colr sweep colors");
    if_font_color_bitmap_free(&bmp);
    uint32_t gid_omega = if_font_glyph_id(font, 0x3A9);
    CHECK(if_font_colr_v1_ops(font, gid_omega, 0, 0x000000FF, NULL, 0, ops, 64, &nops) == 0, "colr ops omega");
    CHECK(nops == 2 && ops[0].kind == 7, "colr omega clip op");
    CHECK(if_font_colr_v1_bitmap(font, gid_omega, 64, 0, 0x000000FF, NULL, 0, &bmp) == 0, "colr bitmap omega rotated");
    CHECK(color_ink(&bmp, 0, 150) > 20 && color_ink(&bmp, 2, 150) > 20, "colr omega magenta");
    if_font_color_bitmap_free(&bmp);
    uint32_t gid_eacute = if_font_glyph_id(font, 0xE9);
    CHECK(if_font_colr_v1_ops(font, gid_eacute, 0, 0x000000FF, NULL, 0, ops, 64, &nops) == 0, "colr ops eacute colrglyph");
    CHECK(nops == 4, "colr eacute recursed ops");
    if (nops >= 1) CHECK(fabsf(ops[0].matrix[0] - 0.5f) < 0.01f, "colr eacute scale matrix");
    uint32_t gid_space = if_font_glyph_id(font, ' ');
    float coord0 = 0, coord1 = 1;
    CHECK(if_font_colr_v1_ops(font, gid_space, 0, 0x000000FF, &coord0, 1, ops, 64, &nops) == 0, "colr var ops coord0");
    CHECK(nops == 1 && fabsf(ops[0].alpha - 1.0f) < 0.01f, "colr var alpha at 0");
    CHECK(if_font_colr_v1_ops(font, gid_space, 0, 0x000000FF, &coord1, 1, ops, 64, &nops) == 0, "colr var ops coord1");
    CHECK(nops == 1 && fabsf(ops[0].alpha - 0.5f) < 0.01f, "colr var alpha at 1");
    if_font_destroy(font);
}
static IllcaGridItem item(float w, float h) {
    IllcaGridItem it;
    memset(&it, 0, sizeof(it));
    it.content_w = w;
    it.content_h = h;
    it.width = -1;
    it.height = -1;
    it.justify_self = -1;
    it.align_self = -1;
    return it;
}
static void test_masonry(void) {
    IllcaGridParams par;
    memset(&par, 0, sizeof(par));
    par.container_w = 320;
    par.container_h = 0;
    par.gap_x = 10;
    par.gap_y = 10;
    par.justify_items = 3;
    par.align_items = 3;
    IllcaGridItem items[5];
    float heights[5] = {50, 80, 30, 40, 60};
    for (int i = 0; i < 5; i++) items[i] = item(100, heights[i]);
    IllcaGridRect out[5];
    float sizes[8];
    size_t ntracks = 0;
    float total = 0;
    CHECK(if_grid_masonry_layout_css("100px 100px 100px", 16, items, 5, &par, 0, out, sizes, 8, &ntracks, &total) == 0, "masonry layout");
    CHECK(ntracks == 3, "masonry ntracks");
    CHECK(out[0].x == 0 && out[0].y == 0 && out[0].col == 0, "masonry item0");
    CHECK(out[1].x == 110 && out[1].y == 0 && out[1].col == 1, "masonry item1");
    CHECK(out[2].x == 220 && out[2].y == 0 && out[2].col == 2, "masonry item2");
    CHECK(out[3].col == 2 && out[3].y == 40, "masonry item3 shortest column");
    CHECK(out[4].col == 0 && out[4].y == 60, "masonry item4 next column");
    CHECK(fabsf(total - 120) < 0.01f, "masonry total height");
    items[0].col_span = 2;
    items[0].content_h = 20;
    CHECK(if_grid_masonry_layout_css("100px 100px 100px", 16, items, 5, &par, 0, out, sizes, 8, &ntracks, &total) == 0, "masonry span layout");
    CHECK(out[0].w == 210, "masonry span width");
    CHECK(out[3].col == 1 && out[3].y == 30, "masonry span placement");
    for (int i = 0; i < 5; i++) items[i] = item(100, heights[i]);
    items[0].col_start = 3;
    CHECK(if_grid_masonry_layout_css("1fr 1fr 1fr", 16, items, 5, &par, 0, out, sizes, 8, &ntracks, &total) == 0, "masonry fr definite");
    CHECK(out[0].col == 2, "masonry definite column");
    CHECK(fabsf(sizes[0] - 100) < 0.01f, "masonry fr size");
    CHECK(if_grid_is_masonry(" masonry "), "is masonry");
    CHECK(!if_grid_is_masonry("100px"), "is not masonry");
    float col_sizes[8], row_sizes[8];
    size_t ncols = 0, nrows = 0;
    for (int i = 0; i < 5; i++) items[i] = item(100, heights[i]);
    CHECK(if_grid_layout_css("100px 100px 100px", "masonry", 16, items, 5, &par, out, col_sizes, 8, row_sizes, 8, &ncols, &nrows) == 0, "masonry via layout_css rows");
    CHECK(out[3].col == 2 && out[3].y == 40, "masonry via layout_css placement");
    CHECK(fabsf(row_sizes[0] - 120) < 0.01f, "masonry via layout_css total");
    IllcaGridParams par2;
    memset(&par2, 0, sizeof(par2));
    par2.container_h = 320;
    par2.gap_x = 10;
    par2.gap_y = 10;
    par2.align_items = 3;
    par2.justify_items = 3;
    float widths[5] = {50, 80, 30, 40, 60};
    for (int i = 0; i < 5; i++) items[i] = item(widths[i], 100);
    CHECK(if_grid_masonry_layout_css("100px 100px 100px", 16, items, 5, &par2, 1, out, sizes, 8, &ntracks, &total) == 0, "masonry axis1");
    CHECK(out[3].row == 2 && out[3].x == 40, "masonry axis1 placement");
    CHECK(fabsf(total - 120) < 0.01f, "masonry axis1 total");
    par.container_h = 200;
    par.align_content = 1;
    for (int i = 0; i < 5; i++) items[i] = item(100, heights[i]);
    CHECK(if_grid_masonry_layout_css("100px 100px 100px", 16, items, 5, &par, 0, out, sizes, 8, &ntracks, &total) == 0, "masonry align center");
    CHECK(fabsf(out[0].y - 40) < 0.01f, "masonry align center offset");
}
static void check_domain(const char *host, const char *want) {
    Buf dom = {0};
    int rc = if_registrable_domain(host, &dom);
    checks++;
    if (rc != 0 || strcmp(bufstr(&dom), want) != 0) {
        fails++;
        printf("FAIL registrable %s -> %s want %s\n", host, bufstr(&dom), want);
    }
    free(dom.data);
}
static void test_psl(void) {
    CHECK(if_psl_rule_count(true) > 10000, "psl rule count");
    check_domain("www.example.co.jp", "example.co.jp");
    check_domain("www.example.com", "example.com");
    check_domain("foo.github.io", "foo.github.io");
    check_domain("www.foo.github.io", "foo.github.io");
    check_domain("city.kawasaki.jp", "city.kawasaki.jp");
    check_domain("www.city.kawasaki.jp", "city.kawasaki.jp");
    check_domain("www.foo.kawasaki.jp", "www.foo.kawasaki.jp");
    check_domain("a.b.example.sch.uk", "b.example.sch.uk");
    check_domain("www.example.xn--q9jyb4c", "example.xn--q9jyb4c");
    check_domain("www.example.\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa", "example.\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa");
    check_domain("127.0.0.1", "127.0.0.1");
    CHECK(if_is_public_suffix("co.uk", true), "psl co.uk suffix");
    CHECK(if_is_public_suffix("github.io", true), "psl github.io private suffix");
    CHECK(!if_is_public_suffix("github.io", false), "psl github.io not icann suffix");
    CHECK(if_is_public_suffix("foo.kawasaki.jp", true), "psl wildcard suffix");
    CHECK(!if_is_public_suffix("city.kawasaki.jp", true), "psl exception not suffix");
    CHECK(!if_is_public_suffix("example.com", true), "psl example.com not suffix");
    Buf dom = {0};
    CHECK(if_registrable_domain_ex("www.foo.github.io", false, &dom) == 0, "psl registrable no private");
    CHECK(strcmp(bufstr(&dom), "github.io") == 0, "psl registrable no private value");
    free(dom.data);
    Buf suffix = {0};
    CHECK(if_public_suffix("www.example.co.jp", true, &suffix) == 0, "psl public suffix");
    CHECK(strcmp(bufstr(&suffix), "co.jp") == 0, "psl public suffix value");
    free(suffix.data);
    CHECK(if_same_site("https://www.example.co.jp/a", "https://api.example.co.jp/b"), "psl same site jp");
    CHECK(!if_same_site("https://foo.github.io/", "https://bar.github.io/"), "psl github.io cross site");
    CHECK(if_psl_rule_count(true) == 10611, "psl canonical rule count");
    CHECK(if_psl_rule_count(false) == 6953, "psl canonical icann count");
    CHECK(if_is_public_suffix("xn--q9jyb4c", true), "psl punycode suffix");
    CHECK(if_is_public_suffix("\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa", true), "psl unicode suffix");
    CHECK(if_is_public_suffix("XN--Q9JYB4C", true), "psl uppercase punycode suffix");
    CHECK(!if_is_public_suffix("example.xn--q9jyb4c", true), "psl punycode registrable not suffix");
    CHECK(!if_is_public_suffix("example.\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa", true), "psl unicode registrable not suffix");
    CHECK(if_is_public_suffix("CO.UK.", true), "psl uppercase trailing dot suffix");
    CHECK(!if_is_public_suffix("EXAMPLE.COM.", true), "psl uppercase trailing dot not suffix");
    CHECK(if_is_public_suffix(".co.uk", true), "psl leading dot suffix");
    CHECK(if_is_public_suffix("foo.ck", true), "psl wildcard ck suffix");
    CHECK(!if_is_public_suffix("www.ck", true), "psl exception ck not suffix");
    check_domain("www.www.ck", "www.ck");
    check_domain("www.foo.ck", "www.foo.ck");
    check_domain("WWW.EXAMPLE.CO.UK", "EXAMPLE.CO.UK");
    check_domain("www.example.co.uk.", "example.co.uk");
    check_domain("_dmarc.example.co.uk", "example.co.uk");
    check_domain("www.b\xc3\xbc" "cher.de", "b\xc3\xbc" "cher.de");
    check_domain("www.xn--bcher-kva.de", "xn--bcher-kva.de");
    check_domain("www.example\xe3\x80\x82\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa", "example\xe3\x80\x82\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa");
    CHECK(if_psl_public_suffix_label_count("www.example.co.uk", true) == 2, "psl suffix label count");
    CHECK(if_psl_public_suffix_label_count("www.example.\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa", true) == 1, "psl suffix label count idn");
    CHECK(if_psl_same_registrable_domain("www.example.\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa", "api.example.xn--q9jyb4c", true), "psl same registrable mixed idn");
    CHECK(!if_psl_same_registrable_domain("www.foo.github.io", "www.bar.github.io", true), "psl same registrable private");
    CHECK(if_psl_same_registrable_domain("www.foo.github.io", "www.bar.github.io", false), "psl same registrable no private");
    CHECK(if_psl_is_subdomain("www.example.\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa", "example.xn--q9jyb4c"), "psl subdomain mixed idn");
    CHECK(!if_psl_cookie_domain_allowed("www.example.\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa", "xn--q9jyb4c", true), "psl cookie idn suffix rejected");
    CHECK(if_psl_cookie_domain_allowed("www.example.\xe3\x81\xbf\xe3\x82\x93\xe3\x81\xaa", "example.xn--q9jyb4c", true), "psl cookie mixed idn domain");
    CHECK(!if_psl_cookie_domain_allowed("www.foo.github.io", "github.io", true), "psl cookie private suffix rejected");
    CHECK(if_psl_cookie_domain_allowed("www.foo.github.io", "github.io", false), "psl cookie private ignored");
}
static unsigned char *read_file(const char *path, size_t *len) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long size = ftell(f);
    fseek(f, 0, SEEK_SET);
    unsigned char *buf = malloc(size + 1);
    if (fread(buf, 1, size, f) != (size_t)size) { fclose(f); free(buf); return NULL; }
    fclose(f);
    buf[size] = 0;
    *len = size;
    return buf;
}
static void test_certs(void) {
    char dir[] = "/tmp/illca-group-m-XXXXXX";
    if (!mkdtemp(dir)) { CHECK(0, "cert mkdtemp"); return; }
    char cmd[4096];
    snprintf(cmd, sizeof(cmd),
        "cd %s && "
        "printf 'basicConstraints=critical,CA:true\\nkeyUsage=critical,keyCertSign,cRLSign\\nnameConstraints=critical,permitted;DNS:example.com\\n' > ca.ext && "
        "openssl req -x509 -newkey rsa:2048 -keyout ca.key -out ca.pem -days 365 -nodes -subj /CN=GroupMCA -extensions v3_ca -extfile ca.ext >/dev/null 2>&1 || "
        "openssl req -x509 -newkey rsa:2048 -keyout ca.key -out ca.pem -days 365 -nodes -subj /CN=GroupMCA -addext basicConstraints=critical,CA:true -addext keyUsage=critical,keyCertSign -addext 'nameConstraints=critical,permitted;DNS:example.com' >/dev/null 2>&1; "
        "printf 'basicConstraints=critical,CA:false\\nkeyUsage=critical,digitalSignature\\nextendedKeyUsage=serverAuth\\nsubjectAltName=DNS:www.example.com\\n' > leaf.ext && "
        "openssl req -newkey rsa:2048 -keyout leaf.key -out leaf.csr -nodes -subj /CN=www.example.com >/dev/null 2>&1 && "
        "openssl x509 -req -in leaf.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out leaf.pem -days 365 -extfile leaf.ext >/dev/null 2>&1; "
        "printf 'basicConstraints=critical,CA:false\\nkeyUsage=critical,digitalSignature\\nextendedKeyUsage=serverAuth\\nsubjectAltName=DNS:localhost\\n' > leaf2.ext && "
        "openssl req -newkey rsa:2048 -keyout leaf2.key -out leaf2.csr -nodes -subj /CN=localhost >/dev/null 2>&1 && "
        "openssl x509 -req -in leaf2.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out leaf2.pem -days 365 -extfile leaf2.ext >/dev/null 2>&1; "
        "openssl req -x509 -newkey rsa:2048 -keyout self.key -out self.pem -days 365 -nodes -subj /CN=localhost -addext subjectAltName=DNS:localhost -addext extendedKeyUsage=serverAuth >/dev/null 2>&1; "
        "printf 'basicConstraints=critical,CA:true,pathlen:0\nkeyUsage=critical,keyCertSign\nextendedKeyUsage=codeSigning\nsubjectAltName=DNS:inter.example.com\n' > inter.ext && "
        "openssl req -newkey rsa:2048 -keyout inter.key -out inter.csr -nodes -subj /CN=GroupMInter >/dev/null 2>&1 && "
        "openssl x509 -req -in inter.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out inter.pem -days 365 -extfile inter.ext >/dev/null 2>&1 && "
        "openssl req -newkey rsa:2048 -keyout leaf3.key -out leaf3.csr -nodes -subj /CN=www.example.com >/dev/null 2>&1 && "
        "openssl x509 -req -in leaf3.csr -CA inter.pem -CAkey inter.key -CAcreateserial -out leaf3.pem -days 365 -extfile leaf.ext >/dev/null 2>&1 && "
        "cat leaf3.pem inter.pem > chain3.pem; "
        "openssl req -newkey rsa:2048 -keyout leaf4.key -out leaf4.csr -nodes -subj /CN=www.example.com >/dev/null 2>&1 && "
        "cp leaf.ext leaf4.ext && printf '1.2.3.4.5=critical,DER:05:00\n' >> leaf4.ext && openssl x509 -req -in leaf4.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out leaf4.pem -days 365 -extfile leaf4.ext >/dev/null 2>&1",
        dir);
    int rc = system(cmd);
    CHECK(rc == 0, "cert generation");
    char path[512];
    size_t ca_len = 0, leaf_len = 0, leaf2_len = 0, self_len = 0, chain3_len = 0, leaf4_len = 0;
    snprintf(path, sizeof(path), "%s/ca.pem", dir);
    unsigned char *ca = read_file(path, &ca_len);
    snprintf(path, sizeof(path), "%s/leaf.pem", dir);
    unsigned char *leaf = read_file(path, &leaf_len);
    snprintf(path, sizeof(path), "%s/leaf2.pem", dir);
    unsigned char *leaf2 = read_file(path, &leaf2_len);
    snprintf(path, sizeof(path), "%s/self.pem", dir);
    unsigned char *self = read_file(path, &self_len);
    snprintf(path, sizeof(path), "%s/chain3.pem", dir);
    unsigned char *chain3 = read_file(path, &chain3_len);
    snprintf(path, sizeof(path), "%s/leaf4.pem", dir);
    unsigned char *leaf4 = read_file(path, &leaf4_len);
    CHECK(ca && leaf && leaf2 && self, "cert files");
    if (ca && leaf && leaf2 && self) {
        char err[256];
        int64_t now = (int64_t)time(NULL);
        CHECK(if_x509_verify_pem(leaf, leaf_len, ca, ca_len, "www.example.com", now, err, sizeof(err)) == 0, "nc permitted leaf accepted");
        CHECK(if_x509_verify_pem(leaf2, leaf2_len, ca, ca_len, "localhost", now, err, sizeof(err)) != 0, "nc localhost-only leaf rejected");
        CHECK(if_x509_verify_pem(self, self_len, self, self_len, "localhost", now, err, sizeof(err)) == 0, "anchor exact match accepted");
        if (chain3) CHECK(if_x509_verify_pem(chain3, chain3_len, ca, ca_len, "www.example.com", now, err, sizeof(err)) != 0, "intermediate eku codeSigning rejected");
        if (leaf4) CHECK(if_x509_verify_pem(leaf4, leaf4_len, ca, ca_len, "www.example.com", now, err, sizeof(err)) != 0, "unknown critical extension rejected");
    }
    free(ca); free(leaf); free(leaf2); free(self); free(chain3); free(leaf4);
    snprintf(cmd, sizeof(cmd), "rm -rf %s", dir);
    (void)system(cmd);
}
int main(void) {
    test_woff2();
    test_colr();
    test_masonry();
    test_psl();
    test_certs();
    printf("group_m: %d checks, %d failures\n", checks, fails);
    return fails ? 1 : 0;
}
