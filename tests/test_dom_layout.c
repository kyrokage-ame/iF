#include "illca.h"
#include "if_css2.h"
#include "if_font.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
static int checks = 0;
static int failures = 0;
#define CHECK(cond) do { checks++; if (!(cond)) { failures++; printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } } while (0)
#define CHECK_NEAR(a, b) do { checks++; double va_ = (a), vb_ = (b); if (fabs(va_ - vb_) > 0.6) { failures++; printf("FAIL %s:%d: %s=%g expected %g\n", __FILE__, __LINE__, #a, va_, vb_); } } while (0)
static const unsigned char test_ttf[] = {
    0,1,0,0,0,14,0,128,0,3,0,0,104,101,97,100,
    0,0,0,0,0,0,0,236,0,0,0,54,104,104,101,97,
    0,0,0,0,0,0,1,36,0,0,0,36,109,97,120,112,
    0,0,0,0,0,0,1,72,0,0,0,32,104,109,116,120,
    0,0,0,0,0,0,1,104,0,0,0,8,99,109,97,112,
    0,0,0,0,0,0,1,112,0,0,0,44,103,108,121,102,
    0,0,0,0,0,0,1,156,0,0,0,38,108,111,99,97,
    0,0,0,0,0,0,1,196,0,0,0,6,110,97,109,101,
    0,0,0,0,0,0,1,204,0,0,0,48,79,83,47,50,
    0,0,0,0,0,0,1,252,0,0,0,96,67,79,76,82,
    0,0,0,0,0,0,2,92,0,0,0,24,67,80,65,76,
    0,0,0,0,0,0,2,116,0,0,0,18,102,112,103,109,
    0,0,0,0,0,0,2,136,0,0,0,7,112,114,101,112,
    0,0,0,0,0,0,2,144,0,0,0,1,99,118,116,32,
    0,0,0,0,0,0,2,148,0,0,0,2,0,1,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,3,232,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    0,0,0,0,2,0,2,188,0,0,0,0,0,0,0,0,
    0,0,0,0,0,1,0,0,3,32,255,56,0,0,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    0,0,0,0,0,0,0,2,0,1,0,0,0,2,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    0,0,0,0,0,0,0,0,2,88,0,0,2,88,0,0,
    0,0,0,1,0,3,0,1,0,0,0,12,0,4,0,32,
    0,0,0,4,0,4,0,1,0,0,0,65,255,255,0,0,
    0,65,255,255,255,192,0,1,0,0,0,0,0,1,0,0,
    0,0,2,0,2,188,0,3,0,3,176,5,41,1,1,1,
    1,0,0,2,0,0,0,254,0,0,0,0,0,2,188,0,
    0,0,0,0,0,0,0,0,0,19,0,0,0,0,0,2,
    0,30,0,3,0,1,4,9,0,1,0,18,0,0,0,3,
    0,1,4,9,0,16,0,18,0,0,0,84,0,101,0,115,
    0,116,0,32,0,83,0,97,0,110,0,115,0,4,0,0,
    2,188,0,5,0,0,0,0,0,0,0,0,0,0,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    0,0,0,0,0,0,0,0,0,0,0,32,0,0,0,0,
    3,32,255,56,0,0,0,0,0,0,0,0,0,0,0,0,
    0,0,1,244,2,188,0,0,0,0,0,0,0,0,0,1,
    0,0,0,14,0,0,0,20,0,1,0,1,0,0,0,1,
    0,1,0,0,0,0,0,1,0,1,0,1,0,0,0,14,
    0,0,0,0,255,255,0,0,176,5,42,176,1,45,43,0,
    23,0,0,0,1,244,0,0,
};
static const unsigned char test_woff[] = {
    119,79,70,70,0,1,0,0,0,0,2,92,0,14,0,0,
    0,0,2,152,0,1,0,0,0,0,0,0,0,0,0,0,
    0,0,0,0,0,0,0,0,0,0,0,0,104,101,97,100,
    0,0,1,68,0,0,0,24,0,0,0,54,0,0,0,0,
    104,104,101,97,0,0,1,92,0,0,0,20,0,0,0,36,
    0,0,0,0,109,97,120,112,0,0,1,112,0,0,0,16,
    0,0,0,32,0,0,0,0,104,109,116,120,0,0,1,128,
    0,0,0,8,0,0,0,8,0,0,0,0,99,109,97,112,
    0,0,1,136,0,0,0,38,0,0,0,44,0,0,0,0,
    103,108,121,102,0,0,1,174,0,0,0,37,0,0,0,38,
    0,0,0,0,108,111,99,97,0,0,1,211,0,0,0,6,
    0,0,0,6,0,0,0,0,110,97,109,101,0,0,1,217,
    0,0,0,47,0,0,0,48,0,0,0,0,79,83,47,50,
    0,0,2,8,0,0,0,33,0,0,0,96,0,0,0,0,
    67,79,76,82,0,0,2,41,0,0,0,23,0,0,0,24,
    0,0,0,0,67,80,65,76,0,0,2,64,0,0,0,18,
    0,0,0,18,0,0,0,0,102,112,103,109,0,0,2,82,
    0,0,0,7,0,0,0,7,0,0,0,0,112,114,101,112,
    0,0,2,89,0,0,0,1,0,0,0,1,0,0,0,0,
    99,118,116,32,0,0,2,90,0,0,0,2,0,0,0,2,
    0,0,0,0,120,156,99,96,100,64,3,204,47,208,69,64,
    128,137,129,105,15,130,7,0,40,215,1,173,120,156,99,96,
    100,96,96,86,248,111,193,128,27,48,1,0,40,195,1,94,
    120,156,99,96,100,96,96,96,98,192,9,0,0,117,0,4,
    2,88,0,0,2,88,0,0,120,156,99,96,96,96,100,96,
    6,98,6,6,30,6,22,6,5,32,205,2,132,32,190,227,
    255,255,16,242,255,1,48,159,1,0,77,147,6,125,120,156,
    99,96,100,0,2,38,6,166,61,12,204,12,204,27,88,53,
    25,129,0,36,192,192,240,143,1,44,181,7,72,0,0,57,
    120,3,104,0,0,0,0,0,19,120,156,99,96,96,96,98,
    144,99,96,102,96,100,225,100,96,100,16,98,96,128,178,5,
    192,236,16,134,84,134,98,134,18,6,5,134,96,134,68,134,
    60,134,98,0,44,142,3,205,120,156,99,96,97,96,96,218,
    195,192,202,64,30,80,0,17,204,10,255,45,80,133,25,191,
    0,205,4,3,0,124,41,3,245,120,156,99,96,96,96,100,
    96,96,224,3,98,17,32,11,196,6,147,0,2,59,0,40,
    0,0,0,1,0,1,0,1,0,0,0,14,0,0,0,0,
    255,255,176,5,42,176,1,45,43,23,1,244,
};
static IllcaDocument *parse_doc(const char *html) {
    IllcaDocument *doc = if_document_new();
    if (!doc) return NULL;
    if (if_html_parse(doc, html, strlen(html)) != 0) { if_document_destroy(doc); return NULL; }
    return doc;
}
static int count_sel(IllcaNode *root, const char *sel) {
    IllcaNodeList list = {0};
    if (if_dom_query_selector_all(root, sel, &list) != 0) return -1;
    int n = (int)list.len;
    if_node_list_free(&list);
    return n;
}
static void test_html(void) {
    IllcaDocument *doc = parse_doc("<body><b><i>bold-italic</b>italic-only</i> plain</body>");
    CHECK(doc != NULL);
    CHECK(count_sel(doc->root, "b > i") == 1);
    CHECK(count_sel(doc->root, "body > i") == 1);
    if_document_destroy(doc);
    doc = parse_doc("<body>hello<table>world<tr><td>cell</td></tr></table><p>after</p></body>");
    CHECK(doc != NULL);
    CHECK(count_sel(doc->root, "table > tbody > tr > td") == 1);
    IllcaNode *body = if_dom_query_selector(doc->root, "body");
    IllcaBuf buf; if_buf_init(&buf);
    CHECK(if_dom_inner_html(body, &buf) == 0);
    CHECK(strstr(if_buf_cstr(&buf), "helloworld<table>") != NULL);
    if_buf_free(&buf);
    if_document_destroy(doc);
    doc = parse_doc("<body><template id=\"t\"><tr><td>in-template</td></tr></template><div id=\"host\"><span slot=\"x\">light</span></div></body>");
    CHECK(doc != NULL);
    IllcaNode *tpl = if_dom_query_selector(doc->root, "#t");
    IllcaNode *content = if_dom_template_content(tpl);
    CHECK(content != NULL);
    CHECK(count_sel(content, "td") == 1);
    CHECK(count_sel(doc->root, "td") == 0);
    IllcaNode *host = if_dom_query_selector(doc->root, "#host");
    IllcaNode *shadow = if_dom_attach_shadow(doc, host, 0);
    CHECK(shadow != NULL);
    CHECK(if_dom_shadow_root(host) == shadow);
    CHECK(if_dom_is_shadow_root(shadow));
    const char *slot_html = "<slot name=\"x\"></slot>";
    CHECK(if_dom_set_inner_html(doc, shadow, slot_html, strlen(slot_html)) == 0);
    IllcaNode *span = if_dom_query_selector(doc->root, "span");
    IllcaNode *slot = if_dom_assigned_slot(span);
    CHECK(slot != NULL);
    if_document_destroy(doc);
    doc = parse_doc("<body><div id=\"host2\"><template shadowrootmode=\"open\"><p class=\"in\">shadow</p><slot></slot></template><span>light</span></div></body>");
    CHECK(doc != NULL);
    IllcaNode *host2 = if_dom_query_selector(doc->root, "#host2");
    IllcaNode *shadow2 = if_dom_shadow_root(host2);
    CHECK(shadow2 != NULL);
    CHECK(count_sel(shadow2, ".in") == 1);
    CHECK(count_sel(doc->root, "template") == 0);
    if_document_destroy(doc);
    doc = parse_doc("<body><iframe id=\"f\" srcdoc=\"<p id='inner'>hi</p>\"></iframe></body>");
    CHECK(doc != NULL);
    IllcaNode *iframe = if_dom_query_selector(doc->root, "#f");
    IllcaDocument *inner = if_dom_iframe_content_document(iframe);
    CHECK(inner != NULL);
    CHECK(inner && if_dom_query_selector(inner->root, "#inner") != NULL);
    if_document_destroy(doc);
    doc = parse_doc("<body><svg viewBox=\"0 0 10 10\"><foreignObject><div id=\"inside\">html</div></foreignObject><circle r=\"5\"></circle><textPath>tp</textPath></svg><math><mi>x</mi></math></body>");
    CHECK(doc != NULL);
    IllcaNode *circle = if_dom_query_selector(doc->root, "circle");
    CHECK(circle != NULL && if_dom_namespace(circle) == IF_NS_SVG);
    CHECK(count_sel(doc->root, "svg|circle") == 1);
    CHECK(count_sel(doc->root, "foreignObject > div") == 1);
    if_document_destroy(doc);
    doc = parse_doc("<body><div class=\"a\"><span class=\"x\"></span></div><p class=\"y\"></p><p class=\"z\"></p></body>");
    CHECK(doc != NULL);
    CHECK(count_sel(doc->root, "div:has(> .x)") == 1);
    CHECK(count_sel(doc->root, "div:has(+ .y)") == 1);
    CHECK(count_sel(doc->root, "div:has(~ .z)") == 1);
    CHECK(count_sel(doc->root, ":is(div, p):not(.y)") == 2);
    CHECK(count_sel(doc->root, "p:nth-child(2 of p)") == 1);
    IllcaNode *div = if_dom_query_selector(doc->root, "div");
    char pseudo[32] = {0};
    CHECK(if_dom_matches_ext(div, "div::before", pseudo, sizeof(pseudo)));
    CHECK(strcmp(pseudo, "before") == 0);
    CHECK(!if_dom_matches(div, "div::before"));
    int sa = 0, sb = 0, sc = 0;
    CHECK(if_selector_specificity("#a .b c::before", &sa, &sb, &sc) == 0);
    CHECK(sa == 1 && sb == 1 && sc == 2);
    if_document_destroy(doc);
    doc = parse_doc("<body><form id=\"f\" action=\"/search\" method=\"get\"><input name=\"q\" value=\"a b\"><input type=\"checkbox\" name=\"c\" checked><select name=\"s\"><option value=\"1\">one<option value=\"2\" selected>two</select><textarea name=\"t\">hi there</textarea><input type=\"submit\" name=\"go\" value=\"Go\"></form></body>");
    CHECK(doc != NULL);
    IllcaNode *form = if_dom_query_selector(doc->root, "#f");
    IllcaNode *submit = if_dom_query_selector(doc->root, "input[type=submit]");
    IllcaBuf form_body; if_buf_init(&form_body);
    char ctype[128] = {0};
    CHECK(if_form_encode(form, submit, "application/x-www-form-urlencoded", NULL, &form_body, ctype, sizeof(ctype)) == 0);
    CHECK(strcmp(if_buf_cstr(&form_body), "q=a+b&c=on&s=2&t=hi+there&go=Go") == 0);
    if_buf_free(&form_body);
    IllcaBuf url; if_buf_init(&url);
    IllcaBuf post_body; if_buf_init(&post_body);
    char method[16] = {0};
    CHECK(if_form_submit_target(form, submit, "https://example.com/page?old=1", &url, method, sizeof(method), &post_body, ctype, sizeof(ctype)) == 0);
    CHECK(strcmp(method, "GET") == 0);
    CHECK(strcmp(if_buf_cstr(&url), "https://example.com/search?q=a+b&c=on&s=2&t=hi+there&go=Go") == 0);
    if_buf_free(&url);
    if_buf_free(&post_body);
    if_document_destroy(doc);
    doc = parse_doc("<body><form><input type=\"email\" name=\"e\" value=\"not-an-email\" required><input type=\"number\" name=\"n\" value=\"5\" min=\"10\"></form></body>");
    CHECK(doc != NULL);
    CHECK(count_sel(doc->root, "input:invalid") == 2);
    IllcaNode *bad_form = if_dom_query_selector(doc->root, "form");
    IllcaNode *first_invalid = NULL;
    CHECK(!if_form_validate(bad_form, &first_invalid));
    CHECK(first_invalid != NULL);
    if_document_destroy(doc);
    doc = parse_doc("<!DOCTYPE html PUBLIC \"-//W3C//DTD HTML 4.01 Transitional//EN\"><html><body><p>x</p></body></html>");
    CHECK(doc != NULL);
    CHECK(if_document_quirks_mode(doc) == 1);
    if_document_destroy(doc);
}
static IllcaFlexItem flex_item(float basis) {
    IllcaFlexItem it;
    memset(&it, 0, sizeof(it));
    it.basis = basis;
    it.shrink = 1;
    it.max_main = -1;
    it.cross_size = 20;
    it.max_cross = -1;
    it.align_self = -1;
    it.baseline = -1;
    return it;
}
static void test_layout_modules(void) {
    IllcaGridArea areas[8];
    size_t na = 0, rows = 0, cols = 0;
    CHECK(if_grid_parse_template_areas("\"head head\" \"side main\" \"side main\"", areas, 8, &na, &rows, &cols) == 0);
    CHECK(na == 3 && rows == 3 && cols == 2);
    IllcaGridArea area;
    CHECK(if_grid_area_lookup(areas, na, "main", &area) == 0 && area.row == 2 && area.col == 2 && area.row_span == 2);
    CHECK(if_grid_parse_template_areas("\"a a\" \"a b\"", areas, 8, &na, &rows, &cols) != 0);
    IllcaGridTrack tracks[8];
    IllcaGridNamedLine lines[8];
    size_t nt = 0, nl = 0;
    bool subgrid = false;
    CHECK(if_grid_parse_named_lines("[first] 100px [mid] 1fr [last]", 16, 300, 0, tracks, 8, &nt, lines, 8, &nl, &subgrid) == 0);
    CHECK(nt == 2 && nl == 3 && !subgrid);
    int line = 0;
    CHECK(if_grid_resolve_line_name(lines, nl, "mid", 1, &line) == 0 && line == 2);
    CHECK(if_grid_parse_named_lines("subgrid [a] [b]", 16, -1, 0, tracks, 8, &nt, lines, 8, &nl, &subgrid) == 0 && subgrid && nl == 2);
    float parent[3] = {100, 50, 200};
    float sizes[4], offsets[4], total = 0;
    size_t nsub = 0;
    CHECK(if_grid_subgrid_tracks(parent, 3, 10, 2, 2, sizes, offsets, 4, &nsub, &total) == 0);
    CHECK(nsub == 2);
    CHECK_NEAR(sizes[0], 50);
    CHECK_NEAR(offsets[1], 60);
    CHECK_NEAR(total, 260);
    IllcaGridTrack row_tracks[8], col_tracks[8];
    size_t nta = 0, nrt = 0, nct = 0;
    CHECK(if_grid_parse_template("\"head head\" 60px \"side main\" 1fr / 200px 1fr", 16, areas, 8, &nta, row_tracks, 8, &nrt, col_tracks, 8, &nct) == 0);
    CHECK(nta == 3 && nrt == 2 && nct == 2);
    CHECK_NEAR(if_fit_content_width(50, 300, 200), 200);
    CHECK_NEAR(if_fit_content_width(50, 300, 30), 50);
    IllcaFlexItem items[4];
    IllcaFlexRect rects[4];
    size_t nlines = 0;
    float main_used = 0, cross_used = 0;
    for (int i = 0; i < 4; i++) items[i] = flex_item(80);
    IllcaFlexParams fp = {300, 100, 10, 5, 1, false, 0, 0, 3};
    CHECK(if_flex_layout(items, 4, &fp, rects, &nlines, &main_used, &cross_used) == 0);
    CHECK(nlines == 2 && rects[3].line == 1);
    CHECK_NEAR(rects[1].main_pos, 90);
    for (int i = 0; i < 3; i++) { items[i] = flex_item(50); items[i].grow = 1; }
    items[0].max_main = 80;
    IllcaFlexParams fp2 = {300, 40, 0, 0, 0, false, 0, 0, 3};
    CHECK(if_flex_layout(items, 3, &fp2, rects, &nlines, &main_used, &cross_used) == 0);
    CHECK_NEAR(rects[0].main_size, 80);
    CHECK_NEAR(rects[1].main_size, 110);
    for (int i = 0; i < 2; i++) { items[i] = flex_item(50); items[i].grow = 0.25f; }
    CHECK(if_flex_layout(items, 2, &fp2, rects, &nlines, &main_used, &cross_used) == 0);
    CHECK_NEAR(rects[0].main_size, 100);
    for (int i = 0; i < 3; i++) items[i] = flex_item(100);
    items[0].min_main = 90;
    IllcaFlexParams fp3 = {240, 40, 0, 0, 0, false, 0, 0, 3};
    CHECK(if_flex_layout(items, 3, &fp3, rects, &nlines, &main_used, &cross_used) == 0);
    CHECK_NEAR(rects[0].main_size, 90);
    CHECK_NEAR(rects[1].main_size, 75);
    for (int i = 0; i < 3; i++) items[i] = flex_item(80);
    IllcaFlexParams fp5 = {-1, -1, 10, 5, 1, false, 0, 0, 3};
    float measure_w = 0, measure_h = 0;
    CHECK(if_flex_measure(items, 3, &fp5, 200, &measure_w, &measure_h) == 0);
    CHECK_NEAR(measure_w, 170);
    CHECK_NEAR(measure_h, 45);
    IllcaTableCell cells[4] = {
        {0, 0, 1, 1, 40, 80, -1, -1, 20, -1},
        {0, 1, 1, 1, 30, 60, -1, -1, 20, -1},
        {1, 0, 1, 2, 100, 200, -1, -1, 30, -1},
        {0, 2, 2, 1, 20, 40, -1, -1, 70, -1},
    };
    IllcaTableParams tp = {300, 2, 2, false, 0, 0};
    IllcaTableRect table_rects[4];
    float col_widths[4], row_heights[4], total_w = 0, total_h = 0;
    size_t tnc = 0, tnr = 0;
    CHECK(if_table_layout(cells, 4, &tp, table_rects, col_widths, 4, row_heights, 4, &tnc, &tnr, &total_w, &total_h) == 0);
    CHECK(tnc == 3 && tnr == 2);
    CHECK_NEAR(total_w, 300);
    IllcaTableCell fixed_cells[2] = {
        {0, 0, 1, 1, 10, 500, 100, -1, 20, -1},
        {0, 1, 1, 1, 10, 500, -1, -1, 20, -1},
    };
    IllcaTableParams ftp = {300, 0, 0, true, 0, 0};
    CHECK(if_table_layout(fixed_cells, 2, &ftp, table_rects, col_widths, 4, row_heights, 4, &tnc, &tnr, &total_w, &total_h) == 0);
    CHECK_NEAR(col_widths[0], 100);
    CHECK_NEAR(col_widths[1], 200);
}
static void test_anim_text_font(void) {
    IllcaFilter filters[8];
    size_t n = 0;
    CHECK(if_filter_interpolate("blur(0px) brightness(1)", "blur(10px) brightness(2) grayscale(1)", 16, 0.5f, filters, 8, &n) == 0);
    CHECK(n == 3);
    CHECK_NEAR(filters[0].amount, 5);
    CHECK_NEAR(filters[1].amount, 1.5);
    CHECK_NEAR(filters[2].amount, 0.5);
    IllcaBoxShadow shadows[4];
    CHECK(if_box_shadow_interpolate("none", "10px 20px 30px 5px rgba(0,0,0,0.5)", 16, 0.5f, shadows, 4, &n) == 0);
    CHECK(n == 1);
    CHECK_NEAR(shadows[0].dx, 5);
    CHECK_NEAR(shadows[0].blur, 15);
    IllcaBorderRadius radius;
    CHECK(if_border_radius_interpolate("0px", "20px 40px", 16, 200, 100, 0.5f, &radius) == 0);
    CHECK_NEAR(radius.tl_x, 10);
    CHECK_NEAR(radius.tr_x, 20);
    float pos_x = 0, pos_y = 0;
    CHECK(if_background_position_interpolate("left top", "right bottom", 16, 200, 100, 0.5f, &pos_x, &pos_y) == 0);
    CHECK_NEAR(pos_x, 100);
    CHECK_NEAR(pos_y, 50);
    IllcaAnimValue a, b, out;
    CHECK(if_anim_parse_value("translateX(0px)", 16, 100, &a) == 0);
    CHECK(if_anim_parse_value("rotate(90deg) scale(2)", 16, 100, &b) == 0);
    CHECK(if_anim_interpolate(&a, &b, 0.5f, &out) == 0);
    float matrix[16];
    CHECK(if_anim_transform_matrix(&out, matrix) == 0);
    CHECK(matrix[0] > 0.5f && matrix[4] > 0.5f);
    CHECK(if_anim_parse_value("rotate3d(0, 0, 1, 90deg)", 16, 100, &a) == 0);
    CHECK(if_anim_transform_matrix(&a, matrix) == 0);
    CHECK_NEAR(matrix[0], 0);
    CHECK_NEAR(matrix[4], 1);
    CHECK(if_anim_parse_value("matrix3d(1,0,0,0, 0,1,0,0, 0,0,1,0, 30,40,0,1)", 16, 100, &a) == 0);
    CHECK(if_anim_transform_matrix(&a, matrix) == 0);
    CHECK_NEAR(matrix[3], 30);
    CHECK_NEAR(matrix[7], 40);
    unsigned char text_out[256];
    size_t text_len = 0;
    const char *spaced = "  hello \n\t  world  ";
    CHECK(if_text_white_space_process((const unsigned char *)spaced, strlen(spaced), 0, text_out, sizeof(text_out), &text_len) == 0);
    text_out[text_len] = 0;
    CHECK(strcmp((char *)text_out, "hello world") == 0);
    const char *pre_line = "a  b\nc   d";
    CHECK(if_text_white_space_process((const unsigned char *)pre_line, strlen(pre_line), 4, text_out, sizeof(text_out), &text_len) == 0);
    text_out[text_len] = 0;
    CHECK(strcmp((char *)text_out, "a b\nc d") == 0);
    const char *words = "hello world foo";
    CHECK(if_text_transform((const unsigned char *)words, strlen(words), 3, false, text_out, sizeof(text_out), &text_len) == 0);
    text_out[text_len] = 0;
    CHECK(strcmp((char *)text_out, "Hello World Foo") == 0);
    size_t break_offsets[64];
    unsigned char break_mandatory[64];
    size_t break_count = 0;
    CHECK(if_text_break_opportunities_ex((const unsigned char *)"hello", 5, 1, 0, 0, 0, break_offsets, break_mandatory, 64, &break_count) == 0);
    CHECK(break_count >= 4);
    for (int variant = 0; variant < 2; variant++) {
        IllcaFont *font = NULL;
        const unsigned char *data = variant == 0 ? test_ttf : test_woff;
        size_t data_len = variant == 0 ? sizeof(test_ttf) : sizeof(test_woff);
        CHECK(if_font_load_memory(data, data_len, 0, &font) == 0);
        CHECK(font != NULL);
        if (!font) continue;
        CHECK(if_font_glyph_id(font, 'A') == 1);
        CHECK(if_font_has_color(font));
        CHECK(if_font_has_hinting(font));
        IllcaColorLayer layers[4];
        size_t layer_count = 0;
        CHECK(if_font_color_layers(font, 1, 0, layers, 4, &layer_count) == 0 && layer_count == 1);
        CHECK(layers[0].color == 0xFF0000FFu);
        float points[32];
        unsigned char on_curve[16];
        uint32_t contour_ends[8];
        size_t point_count = 0, contour_count = 0;
        bool hinted = false;
        CHECK(if_font_hint_glyph(font, 1, 16, points, on_curve, contour_ends, 16, 8, &point_count, &contour_count, &hinted) == 0);
        CHECK(point_count == 4 && hinted);
        CHECK_NEAR(points[2], 8);
        IllcaFontChain *chain = if_font_chain_new();
        CHECK(chain != NULL);
        CHECK(if_font_chain_add(chain, font, false) == 0);
        size_t resolved = 99;
        CHECK(if_font_resolve(chain, "'Test Sans', sans-serif", 700, 0, 100, 'A', &resolved) == 0 && resolved == 0);
        if_font_chain_destroy(chain);
        if_font_destroy(font);
    }
}
int main(void) {
    test_html();
    test_layout_modules();
    test_anim_text_font();
    printf("%d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
