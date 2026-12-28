#include "if_css2.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

static int checks = 0;
static int failures = 0;

#define CHECK(cond) do { \
    checks++; \
    if (!(cond)) { \
        failures++; \
        printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); \
    } \
} while (0)

#define CHECK_NEAR(a, b, tol) do { \
    checks++; \
    double va_ = (a), vb_ = (b); \
    if (fabs(va_ - vb_) > (tol)) { \
        failures++; \
        printf("FAIL %s:%d: %s=%.4f expected %s=%.4f\n", __FILE__, __LINE__, #a, va_, #b, vb_); \
    } \
} while (0)

static int ch_r(uint32_t c) { return (int)((c >> 24) & 0xFF); }
static int ch_g(uint32_t c) { return (int)((c >> 16) & 0xFF); }
static int ch_b(uint32_t c) { return (int)((c >> 8) & 0xFF); }
static int ch_a(uint32_t c) { return (int)(c & 0xFF); }

#define CHECK_COLOR(c, r, g, b, tol) do { \
    checks++; \
    uint32_t vc_ = (c); \
    if (abs(ch_r(vc_) - (r)) > (tol) || abs(ch_g(vc_) - (g)) > (tol) || abs(ch_b(vc_) - (b)) > (tol)) { \
        failures++; \
        printf("FAIL %s:%d: color %08x expected rgb(%d,%d,%d)\n", __FILE__, __LINE__, vc_, (r), (g), (b)); \
    } \
} while (0)

static IllcaGridItem item_auto(float cw, float ch) {
    IllcaGridItem it;
    memset(&it, 0, sizeof(it));
    it.col_span = 1;
    it.row_span = 1;
    it.content_w = cw;
    it.content_h = ch;
    it.width = -1;
    it.height = -1;
    it.justify_self = -1;
    it.align_self = -1;
    return it;
}

static IllcaGridParams params(float w, float h) {
    IllcaGridParams p;
    memset(&p, 0, sizeof(p));
    p.container_w = w;
    p.container_h = h;
    p.justify_content = IF_GRID_ALIGN_START;
    p.align_content = IF_GRID_ALIGN_START;
    p.justify_items = IF_GRID_ALIGN_STRETCH;
    p.align_items = IF_GRID_ALIGN_STRETCH;
    p.auto_flow = IF_GRID_FLOW_ROW;
    return p;
}

static void test_grid_parse(void) {
    IllcaGridTrack tracks[16];
    size_t n = 0;
    CHECK(if_grid_parse_tracks("100px 1fr 2fr", 16, tracks, 16, &n) == IF_OK);
    CHECK(n == 3);
    CHECK(tracks[0].kind == IF_GRID_TRACK_PX && tracks[0].value == 100);
    CHECK(tracks[1].kind == IF_GRID_TRACK_FR && tracks[1].value == 1);
    CHECK(tracks[2].kind == IF_GRID_TRACK_FR && tracks[2].value == 2);
    CHECK(if_grid_parse_tracks("repeat(3, 1fr) minmax(50px, 200px)", 16, tracks, 16, &n) == IF_OK);
    CHECK(n == 4);
    CHECK(tracks[3].kind == IF_GRID_TRACK_MINMAX);
    CHECK(tracks[3].min_kind == IF_GRID_TRACK_PX && tracks[3].min_value == 50);
    CHECK(tracks[3].max_kind == IF_GRID_TRACK_PX && tracks[3].max_value == 200);
    CHECK(if_grid_parse_tracks("repeat(2, 100px 1fr)", 16, tracks, 16, &n) == IF_OK);
    CHECK(n == 4 && tracks[0].value == 100 && tracks[1].kind == IF_GRID_TRACK_FR && tracks[2].value == 100);
    CHECK(if_grid_parse_tracks("25% auto 2em minmax(10%, 1fr)", 16, tracks, 16, &n) == IF_OK);
    CHECK(n == 4 && tracks[0].kind == IF_GRID_TRACK_PERCENT && tracks[0].value == 25);
    CHECK(tracks[1].kind == IF_GRID_TRACK_AUTO);
    CHECK(tracks[2].kind == IF_GRID_TRACK_PX && tracks[2].value == 32);
    CHECK(tracks[3].max_kind == IF_GRID_TRACK_FR);
    CHECK(if_grid_parse_tracks("none", 16, tracks, 16, &n) == IF_OK && n == 0);
    CHECK(if_grid_parse_tracks("repeat(auto-fill, 100px)", 16, tracks, 16, &n) == IF_ERR_UNSUPPORTED);
    CHECK(if_grid_parse_tracks_for("repeat(auto-fill, 100px)", 16, 320, 10, tracks, 16, &n) == IF_OK);
    CHECK(n == 3);
    CHECK(if_grid_parse_tracks_for("repeat(auto-fit, minmax(80px, 1fr))", 16, 400, 0, tracks, 16, &n) == IF_OK);
    CHECK(n == 5);
    CHECK(if_grid_parse_tracks("100zz", 16, tracks, 16, &n) == IF_ERR_PARSE);
    int start = 0, span = 0, end = 0;
    CHECK(if_grid_parse_placement("2 / 4", &start, &span, &end) == IF_OK);
    CHECK(start == 2 && span == 2 && end == 0);
    CHECK(if_grid_parse_placement("span 3", &start, &span, &end) == IF_OK);
    CHECK(start == 0 && span == 3);
    CHECK(if_grid_parse_placement("1 / -1", &start, &span, &end) == IF_OK);
    CHECK(start == 1 && end == -1);
    CHECK(if_grid_parse_placement("auto", &start, &span, &end) == IF_OK);
    CHECK(start == 0 && span == 1);
    int rs = 0, cs = 0, rspan = 0, cspan = 0;
    CHECK(if_grid_parse_area("1 / 2 / 3 / 4", &rs, &cs, &rspan, &cspan) == IF_OK);
    CHECK(rs == 1 && cs == 2 && rspan == 2 && cspan == 2);
    float rg = 0, cg = 0;
    CHECK(if_grid_parse_gap("10px 20px", 16, 0, 0, &rg, &cg) == IF_OK);
    CHECK(rg == 10 && cg == 20);
    CHECK(if_grid_parse_gap("5%", 16, 200, 100, &rg, &cg) == IF_OK);
    CHECK_NEAR(rg, 5, 0.01);
    CHECK_NEAR(cg, 10, 0.01);
    int align = -1;
    CHECK(if_grid_parse_align("space-between", &align) == IF_OK && align == IF_GRID_ALIGN_SPACE_BETWEEN);
    CHECK(if_grid_parse_align("center", &align) == IF_OK && align == IF_GRID_ALIGN_CENTER);
}

static void test_grid_layout(void) {
    IllcaGridRect rects[8];
    float cs[16], rs[16];
    size_t nc = 0, nr = 0;
    IllcaGridItem items[8];
    for (int i = 0; i < 8; i++) items[i] = item_auto(10, 10);
    IllcaGridParams p = params(300, 100);
    CHECK(if_grid_layout_css("100px 1fr 1fr", "50px 50px", 16, items, 4, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK(nc == 3 && nr == 2);
    CHECK_NEAR(cs[0], 100, 0.01); CHECK_NEAR(cs[1], 100, 0.01); CHECK_NEAR(cs[2], 100, 0.01);
    CHECK_NEAR(rects[0].x, 0, 0.01); CHECK_NEAR(rects[0].w, 100, 0.01); CHECK_NEAR(rects[0].h, 50, 0.01);
    CHECK_NEAR(rects[1].x, 100, 0.01);
    CHECK_NEAR(rects[2].x, 200, 0.01);
    CHECK_NEAR(rects[3].x, 0, 0.01); CHECK_NEAR(rects[3].y, 50, 0.01);
    CHECK(rects[3].col == 0 && rects[3].row == 1);
    p = params(300, 50);
    CHECK(if_grid_layout_css("1fr 2fr", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(cs[0], 100, 0.01); CHECK_NEAR(cs[1], 200, 0.01);
    p = params(320, 50);
    p.gap_x = 20;
    CHECK(if_grid_layout_css("1fr 1fr", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(cs[0], 150, 0.01); CHECK_NEAR(rects[1].x, 170, 0.01);
    p = params(400, 50);
    CHECK(if_grid_layout_css("25% 75%", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(cs[0], 100, 0.01); CHECK_NEAR(cs[1], 300, 0.01);
    CHECK(if_grid_layout_css("minmax(50px, 150px) 1fr", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(cs[0], 150, 0.01); CHECK_NEAR(cs[1], 250, 0.01);
    p = params(300, 50);
    CHECK(if_grid_layout_css("minmax(200px, 1fr) 1fr", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(cs[0], 200, 0.01); CHECK_NEAR(cs[1], 100, 0.01);
    items[0] = item_auto(80, 10);
    items[1] = item_auto(10, 10);
    CHECK(if_grid_layout_css("auto 1fr", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(cs[0], 80, 0.01); CHECK_NEAR(cs[1], 220, 0.01);
    items[0] = item_auto(80, 10);
    items[1] = item_auto(0, 10);
    p = params(100, 50);
    CHECK(if_grid_layout_css("1fr 1fr", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(cs[0], 80, 0.01); CHECK_NEAR(cs[1], 20, 0.01);
    for (int i = 0; i < 8; i++) items[i] = item_auto(10, 10);
    items[0].col_start = 2;
    items[0].col_span = 2;
    items[0].row_start = 1;
    p = params(200, 40);
    CHECK(if_grid_layout_css("repeat(4, 50px)", "40px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(rects[0].x, 50, 0.01); CHECK_NEAR(rects[0].w, 100, 0.01);
    CHECK_NEAR(rects[1].x, 0, 0.01); CHECK(rects[1].col == 0);
    items[0] = item_auto(10, 10);
    items[0].col_start = -2;
    items[0].row_start = 1;
    p = params(150, 40);
    CHECK(if_grid_layout_css("50px 50px 50px", "40px", 16, items, 1, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(rects[0].x, 100, 0.01);
    items[0] = item_auto(10, 10);
    items[0].col_start = 1;
    items[0].col_end = -1;
    items[0].row_start = 1;
    CHECK(if_grid_layout_css("50px 50px 50px", "40px", 16, items, 1, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(rects[0].w, 150, 0.01);
    items[0] = item_auto(10, 10); items[0].col_span = 2;
    items[1] = item_auto(10, 10); items[1].col_span = 2;
    items[2] = item_auto(10, 10);
    p = params(30, 30);
    CHECK(if_grid_layout_css("10px 10px 10px", "10px 10px 10px", 16, items, 3, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK(rects[1].row == 1 && rects[1].col == 0);
    CHECK(rects[2].row == 1 && rects[2].col == 2);
    p.auto_flow = IF_GRID_FLOW_ROW_DENSE;
    CHECK(if_grid_layout_css("10px 10px 10px", "10px 10px 10px", 16, items, 3, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK(rects[2].row == 0 && rects[2].col == 2);
    for (int i = 0; i < 3; i++) items[i] = item_auto(10, 10);
    p = params(30, 20);
    p.auto_flow = IF_GRID_FLOW_COLUMN;
    CHECK(if_grid_layout_css("10px 10px 10px", "10px 10px", 16, items, 3, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(rects[1].y, 10, 0.01); CHECK_NEAR(rects[2].x, 10, 0.01); CHECK_NEAR(rects[2].y, 0, 0.01);
    p = params(300, 200);
    p.justify_content = IF_GRID_ALIGN_CENTER;
    p.align_content = IF_GRID_ALIGN_END;
    CHECK(if_grid_layout_css("50px 50px", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(rects[0].x, 100, 0.01); CHECK_NEAR(rects[1].x, 150, 0.01); CHECK_NEAR(rects[0].y, 150, 0.01);
    p.justify_content = IF_GRID_ALIGN_SPACE_BETWEEN;
    CHECK(if_grid_layout_css("50px 50px", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(rects[0].x, 0, 0.01); CHECK_NEAR(rects[1].x, 250, 0.01);
    p.justify_content = IF_GRID_ALIGN_SPACE_EVENLY;
    CHECK(if_grid_layout_css("50px 50px", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(rects[0].x, 200.0 / 3, 0.01);
    items[0] = item_auto(40, 20);
    items[0].justify_self = IF_GRID_ALIGN_CENTER;
    items[0].align_self = IF_GRID_ALIGN_CENTER;
    p = params(100, 100);
    CHECK(if_grid_layout_css("100px", "100px", 16, items, 1, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(rects[0].x, 30, 0.01); CHECK_NEAR(rects[0].y, 40, 0.01);
    CHECK_NEAR(rects[0].w, 40, 0.01); CHECK_NEAR(rects[0].h, 20, 0.01);
    items[0].width = 30;
    items[0].justify_self = IF_GRID_ALIGN_END;
    CHECK(if_grid_layout_css("100px", "100px", 16, items, 1, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(rects[0].x, 70, 0.01); CHECK_NEAR(rects[0].w, 30, 0.01);
    items[0] = item_auto(50, 10);
    items[1] = item_auto(50, 10);
    p = params(300, 50);
    p.justify_content = IF_GRID_ALIGN_STRETCH;
    CHECK(if_grid_layout_css("auto auto", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(cs[0], 150, 0.01); CHECK_NEAR(cs[1], 150, 0.01);
    items[0] = item_auto(200, 10);
    items[0].col_span = 2;
    p = params(0, 50);
    CHECK(if_grid_layout_css("auto auto", "50px", 16, items, 1, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(cs[0], 100, 0.01); CHECK_NEAR(cs[1], 100, 0.01); CHECK_NEAR(rects[0].w, 200, 0.01);
    for (int i = 0; i < 3; i++) items[i] = item_auto(10, 20);
    p = params(100, 0);
    CHECK(if_grid_layout_css("50px 50px", "30px", 16, items, 3, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK(nr == 2);
    CHECK_NEAR(rects[2].y, 30, 0.01); CHECK_NEAR(rects[2].h, 20, 0.01);
    p = params(300, 50);
    CHECK(if_grid_layout_css("200px 200px", "50px", 16, items, 2, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK_NEAR(cs[0], 200, 0.01); CHECK_NEAR(rects[1].x, 200, 0.01);
    items[0] = item_auto(10, 10);
    items[0].col_start = 1; items[0].row_start = 1; items[0].row_span = 2;
    items[1] = item_auto(10, 10);
    items[2] = item_auto(10, 10);
    p = params(100, 100);
    CHECK(if_grid_layout_css("50px 50px", "50px 50px", 16, items, 3, &p, rects, cs, 16, rs, 16, &nc, &nr) == IF_OK);
    CHECK(rects[1].col == 1 && rects[1].row == 0);
    CHECK(rects[2].col == 1 && rects[2].row == 1);
    CHECK_NEAR(rects[0].h, 100, 0.01);
}

static void test_anim_timing(void) {
    IllcaTiming t;
    CHECK_NEAR(if_anim_cubic_bezier(0, 0, 1, 1, 0.3f), 0.3, 0.001);
    CHECK(if_anim_parse_timing("ease", &t) == IF_OK);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.5f), 0.8024, 0.002);
    CHECK_NEAR(if_anim_eval_timing(&t, 0), 0, 0.001);
    CHECK_NEAR(if_anim_eval_timing(&t, 1), 1, 0.001);
    CHECK(if_anim_parse_timing("ease-in-out", &t) == IF_OK);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.5f), 0.5, 0.001);
    CHECK(if_anim_parse_timing("ease-in", &t) == IF_OK);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.5f), 0.315, 0.005);
    CHECK(if_anim_parse_timing("ease-out", &t) == IF_OK);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.5f), 0.685, 0.005);
    CHECK(if_anim_parse_timing("cubic-bezier(0.42, 0, 0.58, 1)", &t) == IF_OK);
    CHECK(t.kind == IF_TIMING_CUBIC_BEZIER);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.5f), 0.5, 0.001);
    CHECK(if_anim_parse_timing("cubic-bezier(2, 0, 0, 1)", &t) == IF_ERR_PARSE);
    CHECK(if_anim_parse_timing("steps(4, end)", &t) == IF_OK);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.3f), 0.25, 0.001);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.99f), 0.75, 0.001);
    CHECK_NEAR(if_anim_eval_timing(&t, 1), 1, 0.001);
    CHECK(if_anim_parse_timing("steps(4, jump-start)", &t) == IF_OK);
    CHECK_NEAR(if_anim_eval_timing(&t, 0), 0.25, 0.001);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.3f), 0.5, 0.001);
    CHECK(if_anim_parse_timing("steps(3, jump-none)", &t) == IF_OK);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.5f), 0.5, 0.001);
    CHECK(if_anim_parse_timing("steps(2, jump-both)", &t) == IF_OK);
    CHECK_NEAR(if_anim_eval_timing(&t, 0), 1.0 / 3, 0.001);
    CHECK(if_anim_parse_timing("step-start", &t) == IF_OK);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.01f), 1, 0.001);
    CHECK(if_anim_parse_timing("step-end", &t) == IF_OK);
    CHECK_NEAR(if_anim_eval_timing(&t, 0.99f), 0, 0.001);
    float sec = 0;
    CHECK(if_anim_parse_time("250ms", &sec) == IF_OK);
    CHECK_NEAR(sec, 0.25, 0.001);
    CHECK(if_anim_parse_time("-0.5s", &sec) == IF_OK);
    CHECK_NEAR(sec, -0.5, 0.001);
    CHECK(if_anim_parse_time("2", &sec) == IF_ERR_PARSE);
}

static void test_anim_values(void) {
    IllcaAnimValue a, b, out;
    CHECK(if_anim_parse_value("0.5", 16, 0, &a) == IF_OK);
    CHECK(a.type == IF_ANIM_VALUE_NUMBER);
    CHECK_NEAR(a.number, 0.5, 0.001);
    CHECK(if_anim_parse_value("2em", 16, 0, &a) == IF_OK);
    CHECK(a.type == IF_ANIM_VALUE_LENGTH);
    CHECK_NEAR(a.number, 32, 0.001);
    CHECK(if_anim_parse_value("50%", 16, 200, &a) == IF_OK);
    CHECK_NEAR(a.number, 100, 0.001);
    CHECK(if_anim_parse_value("#ff0000", 16, 0, &a) == IF_OK);
    CHECK(a.type == IF_ANIM_VALUE_COLOR && a.color == 0xFF0000FFu);
    CHECK(if_anim_parse_value("translate(10px, 20px) rotate(45deg)", 16, 0, &a) == IF_OK);
    CHECK(a.type == IF_ANIM_VALUE_TRANSFORM && a.transform_len == 2);
    CHECK(a.transform[0].kind == IF_TF_TRANSLATE);
    CHECK_NEAR(a.transform[1].v[0], 45, 0.001);
    CHECK(if_anim_parse_value("visible", 16, 0, &a) == IF_OK);
    CHECK(a.type == IF_ANIM_VALUE_KEYWORD && strcmp(a.keyword, "visible") == 0);
    if_anim_parse_value("0", 16, 0, &a);
    if_anim_parse_value("100", 16, 0, &b);
    CHECK(if_anim_interpolate(&a, &b, 0.25f, &out) == IF_OK);
    CHECK_NEAR(out.number, 25, 0.001);
    if_anim_parse_value("red", 16, 0, &a);
    if_anim_parse_value("blue", 16, 0, &b);
    if_anim_interpolate(&a, &b, 0.5f, &out);
    CHECK_COLOR(out.color, 128, 0, 128, 1);
    CHECK(ch_a(out.color) == 255);
    if_anim_parse_value("rgba(255, 0, 0, 0)", 16, 0, &a);
    if_anim_interpolate(&a, &b, 0.5f, &out);
    CHECK_COLOR(out.color, 0, 0, 255, 1);
    CHECK(abs(ch_a(out.color) - 128) <= 1);
    if_anim_parse_value("translate(0px, 0px) rotate(0deg) scale(1)", 16, 0, &a);
    if_anim_parse_value("translate(100px, 50px) rotate(90deg) scale(2)", 16, 0, &b);
    if_anim_interpolate(&a, &b, 0.5f, &out);
    CHECK(out.transform_len == 3);
    CHECK_NEAR(out.transform[0].v[0], 50, 0.001);
    CHECK_NEAR(out.transform[0].v[1], 25, 0.001);
    CHECK_NEAR(out.transform[1].v[0], 45, 0.001);
    CHECK_NEAR(out.transform[2].v[0], 1.5, 0.001);
    CHECK(if_anim_lerp_color(0x000000FFu, 0xFFFFFFFFu, 0.5f) == 0x808080FFu);
}

static void test_anim_keyframes(void) {
    static IllcaKeyframes kf;
    const char *css =
        "@keyframes fade { from { opacity: 0; transform: translateX(0px); background-color: red; }"
        " 50% { opacity: 0.8; }"
        " to { opacity: 1; transform: translateX(100px); background-color: blue; } }"
        "@keyframes spin { from { transform: rotate(0deg); } to { transform: rotate(360deg); } }";
    char names[4][64];
    size_t nn = 0;
    CHECK(if_anim_keyframes_names(css, names, 4, &nn) == IF_OK);
    CHECK(nn == 2 && strcmp(names[0], "fade") == 0 && strcmp(names[1], "spin") == 0);
    CHECK(if_anim_parse_keyframes(css, "fade", &kf) == IF_OK);
    CHECK(strcmp(kf.name, "fade") == 0);
    CHECK(kf.frame_count == 3);
    CHECK_NEAR(kf.frames[0].offset, 0, 0.001);
    CHECK_NEAR(kf.frames[1].offset, 0.5, 0.001);
    CHECK_NEAR(kf.frames[2].offset, 1, 0.001);
    IllcaTiming linear;
    if_anim_parse_timing("linear", &linear);
    IllcaAnimValue out;
    CHECK(if_anim_sample(&kf, "opacity", 0.25f, &linear, NULL, &out) == IF_OK);
    CHECK_NEAR(out.number, 0.4, 0.001);
    CHECK(if_anim_sample(&kf, "opacity", 0.75f, &linear, NULL, &out) == IF_OK);
    CHECK_NEAR(out.number, 0.9, 0.001);
    CHECK(if_anim_sample(&kf, "transform", 0.5f, &linear, NULL, &out) == IF_OK);
    CHECK_NEAR(out.transform[0].v[0], 50, 0.001);
    CHECK(if_anim_sample(&kf, "background-color", 0.5f, &linear, NULL, &out) == IF_OK);
    CHECK_COLOR(out.color, 128, 0, 128, 1);
    CHECK(if_anim_sample(&kf, "width", 0.5f, &linear, NULL, &out) == IF_ERR_NOT_FOUND);
    CHECK(if_anim_parse_keyframes(css, "missing", &kf) == IF_ERR_NOT_FOUND);
    const char *css2 = "@keyframes pulse { 50% { opacity: 1; } }";
    CHECK(if_anim_parse_keyframes(css2, "pulse", &kf) == IF_OK);
    IllcaAnimValue base;
    if_anim_parse_value("0", 16, 0, &base);
    CHECK(if_anim_sample(&kf, "opacity", 0.25f, &linear, &base, &out) == IF_OK);
    CHECK_NEAR(out.number, 0.5, 0.001);
    CHECK(if_anim_sample(&kf, "opacity", 0.75f, &linear, &base, &out) == IF_OK);
    CHECK_NEAR(out.number, 0.5, 0.001);
    const char *css3 = "@keyframes jump { from { opacity: 0; animation-timing-function: steps(1, end); } to { opacity: 1; } }";
    CHECK(if_anim_parse_keyframes(css3, "jump", &kf) == IF_OK);
    CHECK(if_anim_sample(&kf, "opacity", 0.5f, &linear, NULL, &out) == IF_OK);
    CHECK_NEAR(out.number, 0, 0.001);
    const char *css4 = "@keyframes multi { 0%, 100% { opacity: 0; } 50% { opacity: 1; } }";
    CHECK(if_anim_parse_keyframes(css4, "multi", &kf) == IF_OK);
    CHECK(kf.frame_count == 3);
    CHECK(if_anim_sample(&kf, "opacity", 0.5f, &linear, NULL, &out) == IF_OK);
    CHECK_NEAR(out.number, 1, 0.001);
}

static void test_anim_shorthand(void) {
    IllcaAnimation anim;
    CHECK(if_anim_parse_animation("spin 2s ease-in-out -0.5s infinite alternate both", &anim) == IF_OK);
    CHECK(strcmp(anim.name, "spin") == 0);
    CHECK_NEAR(anim.duration_s, 2, 0.001);
    CHECK_NEAR(anim.delay_s, -0.5, 0.001);
    CHECK(anim.timing.kind == IF_TIMING_EASE_IN_OUT);
    CHECK_NEAR(anim.iteration_count, -1, 0.001);
    CHECK(anim.direction == IF_ANIM_DIR_ALTERNATE);
    CHECK(anim.fill_mode == IF_ANIM_FILL_BOTH);
    IllcaAnimation list[4];
    size_t n = 0;
    CHECK(if_anim_parse_animation_list("fade 1s linear, spin 2s 3 reverse forwards", list, 4, &n) == IF_OK);
    CHECK(n == 2);
    CHECK(strcmp(list[1].name, "spin") == 0);
    CHECK_NEAR(list[1].iteration_count, 3, 0.001);
    CHECK(list[1].direction == IF_ANIM_DIR_REVERSE);
    CHECK(list[1].fill_mode == IF_ANIM_FILL_FORWARDS);
    float progress = 0;
    bool active = false;
    if_anim_parse_animation("x 2s linear 1s backwards", &anim);
    CHECK(if_anim_progress(&anim, 0.5f, &progress, &active) == IF_OK);
    CHECK(active && progress == 0);
    if_anim_parse_animation("x 2s linear 1s", &anim);
    if_anim_progress(&anim, 0.5f, &progress, &active);
    CHECK(!active);
    if_anim_progress(&anim, 2.0f, &progress, &active);
    CHECK(active);
    CHECK_NEAR(progress, 0.5, 0.001);
    if_anim_parse_animation("x 2s linear 2 alternate forwards", &anim);
    if_anim_progress(&anim, 2.5f, &progress, &active);
    CHECK_NEAR(progress, 0.75, 0.001);
    if_anim_progress(&anim, 10.0f, &progress, &active);
    CHECK(active);
    CHECK_NEAR(progress, 0, 0.001);
    if_anim_parse_animation("x 2s linear infinite alternate", &anim);
    if_anim_progress(&anim, 10.5f, &progress, &active);
    CHECK(active);
    CHECK_NEAR(progress, 0.75, 0.001);
    if_anim_parse_animation("x 2s linear reverse", &anim);
    if_anim_progress(&anim, 0.5f, &progress, &active);
    CHECK_NEAR(progress, 0.75, 0.001);
    static IllcaKeyframes kf;
    const char *css = "@keyframes grow { from { width: 0px; } to { width: 200px; } }";
    if_anim_parse_keyframes(css, "grow", &kf);
    if_anim_parse_animation("grow 4s linear", &anim);
    IllcaAnimValue out;
    CHECK(if_anim_value_at(&kf, &anim, "width", 1.0f, NULL, &out) == IF_OK);
    CHECK_NEAR(out.number, 50, 0.001);
    CHECK(if_anim_value_at(&kf, &anim, "width", 10.0f, NULL, &out) == IF_ERR_NOT_FOUND);
    IllcaTransition tr;
    CHECK(if_anim_parse_transition("opacity 0.3s ease 0.1s", &tr) == IF_OK);
    CHECK(strcmp(tr.property, "opacity") == 0);
    CHECK_NEAR(tr.duration_s, 0.3, 0.001);
    CHECK_NEAR(tr.delay_s, 0.1, 0.001);
    IllcaTransition trs[4];
    CHECK(if_anim_parse_transition_list("opacity 1s linear, width 2s ease-in", trs, 4, &n) == IF_OK);
    CHECK(n == 2 && strcmp(trs[1].property, "width") == 0);
    if_anim_parse_transition("opacity 2s linear 1s", &tr);
    IllcaAnimValue from, to;
    if_anim_parse_value("0", 16, 0, &from);
    if_anim_parse_value("1", 16, 0, &to);
    if_transition_value(&tr, &from, &to, 0.5f, &out);
    CHECK_NEAR(out.number, 0, 0.001);
    if_transition_value(&tr, &from, &to, 2.0f, &out);
    CHECK_NEAR(out.number, 0.5, 0.001);
    if_transition_value(&tr, &from, &to, 5.0f, &out);
    CHECK_NEAR(out.number, 1, 0.001);
}

static void apply_pt(const IllcaMatrix *m, float x, float y, float z, float *ox, float *oy, float *oz) {
    if_matrix_apply(m, x, y, z, ox, oy, oz);
}

static void test_transform(void) {
    IllcaMatrix m, m2, inv;
    float x, y, z;
    size_t llen = 0;
    CHECK(if_transform_parse("translate(10px, 20px)", 16, 0, 0, &m, NULL, 0, &llen) == IF_OK);
    CHECK(llen == 1);
    apply_pt(&m, 1, 2, 0, &x, &y, &z);
    CHECK_NEAR(x, 11, 0.001); CHECK_NEAR(y, 22, 0.001);
    CHECK(if_transform_parse("rotate(90deg)", 16, 0, 0, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 1, 0, 0, &x, &y, &z);
    CHECK_NEAR(x, 0, 0.001); CHECK_NEAR(y, 1, 0.001);
    CHECK(if_transform_parse("rotate(0.25turn)", 16, 0, 0, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 1, 0, 0, &x, &y, &z);
    CHECK_NEAR(y, 1, 0.001);
    CHECK(if_transform_parse("translate(10px, 0px) scale(2)", 16, 0, 0, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 1, 1, 0, &x, &y, &z);
    CHECK_NEAR(x, 12, 0.001); CHECK_NEAR(y, 2, 0.001);
    CHECK(if_transform_parse("scale(2) translate(10px, 0px)", 16, 0, 0, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 1, 1, 0, &x, &y, &z);
    CHECK_NEAR(x, 22, 0.001); CHECK_NEAR(y, 2, 0.001);
    CHECK(if_transform_parse("translate(50%, 25%)", 16, 200, 80, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 0, 0, 0, &x, &y, &z);
    CHECK_NEAR(x, 100, 0.001); CHECK_NEAR(y, 20, 0.001);
    CHECK(if_transform_parse("skewX(45deg)", 16, 0, 0, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 0, 1, 0, &x, &y, &z);
    CHECK_NEAR(x, 1, 0.001); CHECK_NEAR(y, 1, 0.001);
    CHECK(if_transform_parse("matrix(1, 0, 0, 1, 30, 40)", 16, 0, 0, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 1, 1, 0, &x, &y, &z);
    CHECK_NEAR(x, 31, 0.001); CHECK_NEAR(y, 41, 0.001);
    CHECK(if_transform_parse("matrix3d(1,0,0,0, 0,1,0,0, 0,0,1,0, 5,6,7,1)", 16, 0, 0, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 1, 1, 1, &x, &y, &z);
    CHECK_NEAR(x, 6, 0.001); CHECK_NEAR(y, 7, 0.001); CHECK_NEAR(z, 8, 0.001);
    CHECK(if_transform_parse("rotateX(90deg)", 16, 0, 0, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 0, 1, 0, &x, &y, &z);
    CHECK_NEAR(y, 0, 0.001); CHECK_NEAR(z, 1, 0.001);
    CHECK(if_transform_parse("rotateY(90deg)", 16, 0, 0, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 1, 0, 0, &x, &y, &z);
    CHECK_NEAR(x, 0, 0.001); CHECK_NEAR(z, -1, 0.001);
    CHECK(if_transform_parse("perspective(100px) translateZ(50px)", 16, 0, 0, &m, NULL, 0, NULL) == IF_OK);
    apply_pt(&m, 10, 0, 0, &x, &y, &z);
    CHECK_NEAR(x, 20, 0.001); CHECK_NEAR(z, 100, 0.001);
    CHECK(if_transform_parse("none", 16, 0, 0, &m, NULL, 0, &llen) == IF_OK);
    CHECK(llen == 0);
    apply_pt(&m, 3, 4, 0, &x, &y, &z);
    CHECK_NEAR(x, 3, 0.001); CHECK_NEAR(y, 4, 0.001);
    CHECK(if_transform_parse("bogus(1)", 16, 0, 0, &m, NULL, 0, NULL) == IF_ERR_PARSE);
    float ox = 0, oy = 0, oz = 0;
    CHECK(if_transform_parse_origin("right bottom", 100, 50, &ox, &oy, &oz) == IF_OK);
    CHECK_NEAR(ox, 100, 0.001); CHECK_NEAR(oy, 50, 0.001);
    CHECK(if_transform_parse_origin("25% 75%", 200, 80, &ox, &oy, &oz) == IF_OK);
    CHECK_NEAR(ox, 50, 0.001); CHECK_NEAR(oy, 60, 0.001);
    CHECK(if_transform_parse_origin("center", 100, 50, &ox, &oy, &oz) == IF_OK);
    CHECK_NEAR(ox, 50, 0.001); CHECK_NEAR(oy, 25, 0.001);
    CHECK(if_transform_parse_origin("left top", 100, 50, &ox, &oy, &oz) == IF_OK);
    CHECK_NEAR(ox, 0, 0.001); CHECK_NEAR(oy, 0, 0.001);
    if_matrix_rotate_z(90, &m);
    if_transform_with_origin(&m, 10, 10, 0, &m2);
    apply_pt(&m2, 20, 10, 0, &x, &y, &z);
    CHECK_NEAR(x, 10, 0.001); CHECK_NEAR(y, 20, 0.001);
    if_transform_parse("translate(10px, 5px) rotate(30deg) scale(2, 3)", 16, 0, 0, &m, NULL, 0, NULL);
    CHECK(if_matrix_inverse(&m, &inv) == IF_OK);
    apply_pt(&m, 7, -3, 0, &x, &y, &z);
    float bx, by, bz;
    apply_pt(&inv, x, y, z, &bx, &by, &bz);
    CHECK_NEAR(bx, 7, 0.01); CHECK_NEAR(by, -3, 0.01);
    if_matrix_scale(2, 3, 1, &m);
    CHECK_NEAR(if_matrix_determinant(&m), 6, 0.001);
    if_matrix_scale(0, 1, 1, &m);
    CHECK(if_matrix_inverse(&m, &inv) == IF_ERR_INVALID);
    if_matrix_rotate_z(90, &m);
    float rx, ry, rw, rh;
    if_transform_rect_bounds(&m, 0, 0, 10, 20, &rx, &ry, &rw, &rh);
    CHECK_NEAR(rx, -20, 0.01); CHECK_NEAR(ry, 0, 0.01);
    CHECK_NEAR(rw, 20, 0.01); CHECK_NEAR(rh, 10, 0.01);
    IllcaTransformFn list[4];
    CHECK(if_transform_parse("translateX(5px) scale(2)", 16, 0, 0, NULL, list, 4, &llen) == IF_OK);
    CHECK(llen == 2);
    CHECK(if_transform_list_matrix(list, llen, &m) == IF_OK);
    apply_pt(&m, 1, 1, 0, &x, &y, &z);
    CHECK_NEAR(x, 7, 0.001); CHECK_NEAR(y, 2, 0.001);
}

static void test_filter(void) {
    IllcaFilter filters[8];
    size_t n = 0;
    CHECK(if_filter_parse("blur(5px) brightness(150%) contrast(0.5)", 16, filters, 8, &n) == IF_OK);
    CHECK(n == 3);
    CHECK(filters[0].kind == IF_FILTER_BLUR);
    CHECK_NEAR(filters[0].amount, 5, 0.001);
    CHECK(filters[1].kind == IF_FILTER_BRIGHTNESS);
    CHECK_NEAR(filters[1].amount, 1.5, 0.001);
    CHECK(if_filter_parse("none", 16, filters, 8, &n) == IF_OK && n == 0);
    CHECK(if_filter_parse("drop-shadow(2px 3px 4px red)", 16, filters, 8, &n) == IF_OK);
    CHECK(n == 1 && filters[0].kind == IF_FILTER_DROP_SHADOW);
    CHECK_NEAR(filters[0].dx, 2, 0.001); CHECK_NEAR(filters[0].dy, 3, 0.001); CHECK_NEAR(filters[0].blur, 4, 0.001);
    CHECK(filters[0].color == 0xFF0000FFu);
    uint32_t px;
    if_filter_parse("brightness(0.5)", 16, filters, 8, &n);
    px = if_filter_apply_pixel(filters, n, 0xC86432FFu);
    CHECK_COLOR(px, 100, 50, 25, 1);
    if_filter_parse("contrast(0)", 16, filters, 8, &n);
    px = if_filter_apply_pixel(filters, n, 0xFF0000FFu);
    CHECK_COLOR(px, 128, 128, 128, 1);
    if_filter_parse("grayscale(1)", 16, filters, 8, &n);
    px = if_filter_apply_pixel(filters, n, 0xFF0000FFu);
    CHECK_COLOR(px, 54, 54, 54, 1);
    if_filter_parse("sepia(1)", 16, filters, 8, &n);
    px = if_filter_apply_pixel(filters, n, 0xFFFFFFFFu);
    CHECK_COLOR(px, 255, 255, 239, 2);
    if_filter_parse("invert(1)", 16, filters, 8, &n);
    px = if_filter_apply_pixel(filters, n, 0xFF0000FFu);
    CHECK_COLOR(px, 0, 255, 255, 0);
    if_filter_parse("opacity(0.5)", 16, filters, 8, &n);
    px = if_filter_apply_pixel(filters, n, 0xFF0000FFu);
    CHECK(abs(ch_a(px) - 128) <= 1);
    CHECK_COLOR(px, 255, 0, 0, 0);
    if_filter_parse("saturate(0)", 16, filters, 8, &n);
    px = if_filter_apply_pixel(filters, n, 0xFF0000FFu);
    CHECK_COLOR(px, 54, 54, 54, 1);
    if_filter_parse("hue-rotate(0deg)", 16, filters, 8, &n);
    px = if_filter_apply_pixel(filters, n, 0xFF8000FFu);
    CHECK_COLOR(px, 255, 128, 0, 1);
    if_filter_parse("hue-rotate(120deg)", 16, filters, 8, &n);
    px = if_filter_apply_pixel(filters, n, 0xFF0000FFu);
    CHECK_COLOR(px, 0, 113, 0, 3);
    uint32_t img[25];
    for (int i = 0; i < 25; i++) img[i] = 0;
    img[12] = 0xFFFFFFFFu;
    if_filter_parse("blur(1px)", 16, filters, 8, &n);
    CHECK(if_filter_apply_image(filters, n, img, 5, 5) == IF_OK);
    CHECK(ch_a(img[12]) < 255 && ch_a(img[12]) > 30);
    CHECK(ch_a(img[11]) > 0 && ch_a(img[11]) < ch_a(img[12]));
    CHECK(ch_a(img[0]) > 0);
    int total = 0;
    for (int i = 0; i < 25; i++) total += ch_a(img[i]);
    CHECK(abs(total - 255) < 30);
    for (int i = 0; i < 25; i++) img[i] = 0;
    img[12] = 0x0000FFFFu;
    if_filter_parse("drop-shadow(1px 0px 0px red)", 16, filters, 8, &n);
    CHECK(if_filter_apply_image(filters, n, img, 5, 5) == IF_OK);
    CHECK_COLOR(img[12], 0, 0, 255, 0);
    CHECK_COLOR(img[13], 255, 0, 0, 0);
    CHECK(ch_a(img[11]) == 0);
}

static void test_radius_shadow(void) {
    IllcaBorderRadius r;
    CHECK(if_border_radius_parse("10px", 16, 100, 100, &r) == IF_OK);
    CHECK_NEAR(r.tl_x, 10, 0.001); CHECK_NEAR(r.br_y, 10, 0.001);
    CHECK(if_border_radius_parse("10px 20px / 5px", 16, 100, 100, &r) == IF_OK);
    CHECK_NEAR(r.tl_x, 10, 0.001); CHECK_NEAR(r.tr_x, 20, 0.001);
    CHECK_NEAR(r.br_x, 10, 0.001); CHECK_NEAR(r.bl_x, 20, 0.001);
    CHECK_NEAR(r.tl_y, 5, 0.001); CHECK_NEAR(r.br_y, 5, 0.001);
    CHECK(if_border_radius_parse("50%", 16, 200, 100, &r) == IF_OK);
    CHECK_NEAR(r.tl_x, 100, 0.001); CHECK_NEAR(r.tl_y, 50, 0.001);
    CHECK(if_border_radius_parse("60px", 16, 100, 100, &r) == IF_OK);
    CHECK_NEAR(r.tl_x, 50, 0.001);
    if_border_radius_parse("20px", 16, 100, 100, &r);
    CHECK(if_border_radius_contains(&r, 100, 100, 50, 50));
    CHECK(!if_border_radius_contains(&r, 100, 100, 1, 1));
    CHECK(if_border_radius_contains(&r, 100, 100, 19, 19));
    CHECK(!if_border_radius_contains(&r, 100, 100, -1, 50));
    CHECK_NEAR(if_border_radius_coverage(&r, 100, 100, 50, 50), 1, 0.001);
    CHECK_NEAR(if_border_radius_coverage(&r, 100, 100, 0, 0), 0, 0.001);
    uint32_t fb[100];
    for (int i = 0; i < 100; i++) fb[i] = 0xFFFFFFFFu;
    if_border_radius_parse("5px", 16, 10, 10, &r);
    CHECK(if_paint_rounded_rect(fb, 10, 10, 0, 0, 10, 10, &r, 0xFF0000FFu) == IF_OK);
    CHECK_COLOR(fb[55], 255, 0, 0, 0);
    CHECK_COLOR(fb[0], 255, 255, 255, 0);
    IllcaBoxShadow shadows[4];
    size_t n = 0;
    CHECK(if_box_shadow_parse("5px 5px 10px 2px rgba(0, 0, 0, 0.5), inset 1px 2px red", 16, shadows, 4, &n) == IF_OK);
    CHECK(n == 2);
    CHECK_NEAR(shadows[0].dx, 5, 0.001); CHECK_NEAR(shadows[0].blur, 10, 0.001); CHECK_NEAR(shadows[0].spread, 2, 0.001);
    CHECK(!shadows[0].inset);
    CHECK(abs(ch_a(shadows[0].color) - 128) <= 1);
    CHECK(shadows[1].inset);
    CHECK(shadows[1].color == 0xFF0000FFu);
    CHECK(if_box_shadow_parse("none", 16, shadows, 4, &n) == IF_OK && n == 0);
    uint32_t fb2[400];
    for (int i = 0; i < 400; i++) fb2[i] = 0xFFFFFFFFu;
    if_border_radius_parse("0px", 16, 10, 10, &r);
    if_box_shadow_parse("5px 5px 0px black", 16, shadows, 4, &n);
    CHECK(if_paint_box_shadow(fb2, 20, 20, 5, 5, 10, 10, &r, &shadows[0]) == IF_OK);
    CHECK_COLOR(fb2[17 * 20 + 17], 0, 0, 0, 0);
    CHECK_COLOR(fb2[12 * 20 + 12], 255, 255, 255, 0);
    CHECK_COLOR(fb2[2 * 20 + 2], 255, 255, 255, 0);
    for (int i = 0; i < 400; i++) fb2[i] = 0xFFFFFFFFu;
    if_box_shadow_parse("inset 3px 0px 0px black", 16, shadows, 4, &n);
    CHECK(if_paint_box_shadow(fb2, 20, 20, 5, 5, 10, 10, &r, &shadows[0]) == IF_OK);
    CHECK_COLOR(fb2[10 * 20 + 5], 0, 0, 0, 0);
    CHECK_COLOR(fb2[10 * 20 + 10], 255, 255, 255, 0);
    CHECK_COLOR(fb2[10 * 20 + 2], 255, 255, 255, 0);
    for (int i = 0; i < 400; i++) fb2[i] = 0xFFFFFFFFu;
    if_box_shadow_parse("0px 0px 8px black", 16, shadows, 4, &n);
    CHECK(if_paint_box_shadow(fb2, 20, 20, 5, 5, 10, 10, &r, &shadows[0]) == IF_OK);
    CHECK(ch_r(fb2[3 * 20 + 10]) > 0 && ch_r(fb2[3 * 20 + 10]) < 255);
    CHECK(ch_r(fb2[0]) > ch_r(fb2[3 * 20 + 10]));
}

static void test_gradient(void) {
    IllcaGradient g;
    uint32_t col = 0;
    CHECK(if_css2_parse_color("hsl(120, 100%, 50%)", &col));
    CHECK(col == 0x00FF00FFu);
    CHECK(if_css2_parse_color("rgb(100%, 0%, 0%)", &col));
    CHECK(col == 0xFF0000FFu);
    CHECK(if_css2_parse_color("#f008", &col));
    CHECK(ch_r(col) == 255 && abs(ch_a(col) - 136) <= 1);
    CHECK(if_gradient_parse("linear-gradient(to right, red, blue)", 16, &g) == IF_OK);
    CHECK(g.kind == IF_GRADIENT_LINEAR && g.stop_count == 2);
    CHECK_COLOR(if_gradient_sample(&g, 0, 50, 100, 100), 255, 0, 0, 1);
    CHECK_COLOR(if_gradient_sample(&g, 100, 50, 100, 100), 0, 0, 255, 1);
    CHECK_COLOR(if_gradient_sample(&g, 50, 50, 100, 100), 128, 0, 128, 1);
    CHECK(if_gradient_parse("linear-gradient(0deg, red, blue)", 16, &g) == IF_OK);
    CHECK_COLOR(if_gradient_sample(&g, 50, 0, 100, 100), 0, 0, 255, 1);
    CHECK_COLOR(if_gradient_sample(&g, 50, 100, 100, 100), 255, 0, 0, 1);
    CHECK(if_gradient_parse("linear-gradient(red, lime, blue)", 16, &g) == IF_OK);
    CHECK_COLOR(if_gradient_sample(&g, 50, 50, 100, 100), 0, 255, 0, 1);
    CHECK(if_gradient_parse("linear-gradient(to right, red 0%, blue 20%)", 16, &g) == IF_OK);
    CHECK_COLOR(if_gradient_sample(&g, 50, 50, 100, 100), 0, 0, 255, 1);
    CHECK_COLOR(if_gradient_sample(&g, 10, 50, 100, 100), 128, 0, 128, 1);
    CHECK(if_gradient_parse("linear-gradient(to right, red 0 20%, blue 20% 100%)", 16, &g) == IF_OK);
    CHECK(g.stop_count == 4);
    CHECK_COLOR(if_gradient_sample(&g, 10, 50, 100, 100), 255, 0, 0, 1);
    CHECK_COLOR(if_gradient_sample(&g, 60, 50, 100, 100), 0, 0, 255, 1);
    CHECK(if_gradient_parse("radial-gradient(circle 50px at center, red, blue)", 16, &g) == IF_OK);
    CHECK(g.kind == IF_GRADIENT_RADIAL);
    CHECK_COLOR(if_gradient_sample(&g, 50, 50, 100, 100), 255, 0, 0, 1);
    CHECK_COLOR(if_gradient_sample(&g, 100, 50, 100, 100), 0, 0, 255, 1);
    CHECK_COLOR(if_gradient_sample(&g, 75, 50, 100, 100), 128, 0, 128, 1);
    CHECK(if_gradient_parse("radial-gradient(circle closest-side at center, red, blue)", 16, &g) == IF_OK);
    CHECK_COLOR(if_gradient_sample(&g, 100, 50, 100, 100), 0, 0, 255, 1);
    CHECK(if_gradient_parse("conic-gradient(from 0deg, red, blue)", 16, &g) == IF_OK);
    CHECK(g.kind == IF_GRADIENT_CONIC);
    CHECK_COLOR(if_gradient_sample(&g, 50, 0, 100, 100), 255, 0, 0, 2);
    CHECK_COLOR(if_gradient_sample(&g, 50, 100, 100, 100), 128, 0, 128, 2);
    CHECK_COLOR(if_gradient_sample(&g, 100, 50, 100, 100), 191, 0, 64, 2);
    CHECK(if_gradient_parse("repeating-linear-gradient(to right, red 0%, blue 10%, red 20%)", 16, &g) == IF_OK);
    CHECK(g.repeating);
    uint32_t c1 = if_gradient_sample(&g, 5, 50, 100, 100);
    uint32_t c2 = if_gradient_sample(&g, 25, 50, 100, 100);
    CHECK(c1 == c2);
    CHECK_COLOR(c1, 128, 0, 128, 2);
    uint32_t fb[100];
    for (int i = 0; i < 100; i++) fb[i] = 0xFFFFFFFFu;
    if_gradient_parse("linear-gradient(to right, red, blue)", 16, &g);
    CHECK(if_paint_gradient(fb, 10, 10, 0, 0, 10, 10, &g) == IF_OK);
    CHECK(ch_r(fb[0]) > 200 && ch_b(fb[0]) < 60);
    CHECK(ch_b(fb[9]) > 200 && ch_r(fb[9]) < 60);
    CHECK(if_gradient_parse("linear-gradient(to top right, red, blue)", 16, &g) == IF_OK);
    CHECK_COLOR(if_gradient_sample(&g, 100, 0, 100, 100), 0, 0, 255, 2);
    CHECK_COLOR(if_gradient_sample(&g, 0, 100, 100, 100), 255, 0, 0, 2);
}

int main(void) {
    test_grid_parse();
    test_grid_layout();
    test_anim_timing();
    test_anim_values();
    test_anim_keyframes();
    test_anim_shorthand();
    test_transform();
    test_filter();
    test_radius_shadow();
    test_gradient();
    printf("test_css2: %d checks, %d failures\n", checks, failures);
    return failures == 0 ? 0 : 1;
}
