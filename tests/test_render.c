#include "illca.h"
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

static IllcaDocument *parse(const char *html) {
    IllcaDocument *doc = if_document_new();
    if (!doc) return NULL;
    if (if_html_parse(doc, html, strlen(html)) != IF_OK) {
        if_document_destroy(doc);
        return NULL;
    }
    return doc;
}

static size_t count_sel(IllcaDocument *doc, const char *sel) {
    IllcaNodeList l;
    if (if_dom_query_selector_all(doc->root, sel, &l) != IF_OK) return 0;
    size_t n = l.len;
    if_node_list_free(&l);
    return n;
}

static char *text_of(IllcaNode *node) {
    static char buf[1024];
    IllcaBuf b;
    if_buf_init(&b);
    if_dom_text_content(node, &b);
    snprintf(buf, sizeof(buf), "%s", if_buf_cstr(&b));
    if_buf_free(&b);
    return buf;
}

static bool near(float a, float b) { return fabsf(a - b) < 0.6f; }

int main(void) {
    IllcaDocument *doc = parse(
        "<!DOCTYPE html><html lang=\"en\"><head><title> Hello &amp; World </title>"
        "<meta charset=utf-8><style>.x{color:red}</style></head>"
        "<body><h1 id=\"main\" class=\"big title\">Hi</h1>"
        "<p class=\"big\">one<p>two"
        "<ul><li>a<li>b<li>c</ul>"
        "<br><img src=\"x.png\" alt=\"pic\"><hr>"
        "<input type=text value=hello disabled>"
        "<script>if (a<b) { x = \"</p>\"; }</script>"
        "<!-- a comment -->"
        "<div data-kind=\"card\" data-n='42'><span>inner</span></div>"
        "</body></html>");
    CHECK(doc != NULL);
    CHECK(doc->title != NULL && strcmp(doc->title, "Hello & World") == 0);
    CHECK(count_sel(doc, "html") == 1);
    CHECK(count_sel(doc, "head") == 1);
    CHECK(count_sel(doc, "body") == 1);
    CHECK(count_sel(doc, "p") == 2);
    CHECK(count_sel(doc, "li") == 3);
    CHECK(count_sel(doc, "br") == 1);
    CHECK(count_sel(doc, "img") == 1);
    CHECK(count_sel(doc, ".big") == 2);
    CHECK(count_sel(doc, "#main") == 1);
    CHECK(count_sel(doc, "h1.big.title") == 1);
    CHECK(count_sel(doc, "body > ul") == 1);
    CHECK(count_sel(doc, "body li") == 3);
    CHECK(count_sel(doc, "ul > li") == 3);
    CHECK(count_sel(doc, "div span") == 1);
    CHECK(count_sel(doc, "body > span") == 0);
    CHECK(count_sel(doc, "[data-kind]") == 1);
    CHECK(count_sel(doc, "[data-kind=card]") == 1);
    CHECK(count_sel(doc, "[data-kind=\"card\"]") == 1);
    CHECK(count_sel(doc, "[data-n='42']") == 1);
    CHECK(count_sel(doc, "li:first-child") == 1);
    CHECK(count_sel(doc, "li:last-child") == 1);
    CHECK(count_sel(doc, "li:nth-child(2)") == 1);
    CHECK(count_sel(doc, "li:nth-child(odd)") == 2);
    CHECK(count_sel(doc, "li:nth-child(2n)") == 1);
    CHECK(count_sel(doc, ":root") == 1);
    CHECK(count_sel(doc, "h1, img") == 2);
    CHECK(count_sel(doc, "*") >= 15);
    CHECK(count_sel(doc, "a:hover") == 0);
    IllcaNode *h1 = if_dom_get_element_by_id(doc, "main");
    CHECK(h1 != NULL && strcmp(h1->tag, "h1") == 0);
    CHECK(if_dom_has_class(h1, "big"));
    CHECK(!if_dom_has_class(h1, "small"));
    IllcaNode *input = if_dom_query_selector(doc->root, "input");
    CHECK(input != NULL && strcmp(if_dom_get_attr(input, "value"), "hello") == 0);
    CHECK(input != NULL && if_dom_get_attr(input, "disabled") != NULL);
    IllcaNode *script = if_dom_query_selector(doc->root, "script");
    CHECK(script != NULL && strstr(text_of(script), "a<b") != NULL);
    CHECK(script != NULL && strstr(text_of(script), "</p>") != NULL);
    IllcaNode *style = if_dom_query_selector(doc->root, "style");
    CHECK(style != NULL && strstr(text_of(style), ".x{color:red}") != NULL);
    IllcaNode *img = if_dom_query_selector(doc->root, "img");
    CHECK(img != NULL && img->first_child == NULL);
    IllcaNode *li2 = if_dom_query_selector(doc->root, "li:nth-child(2)");
    CHECK(li2 != NULL && strcmp(text_of(li2), "b") == 0);
    if_document_destroy(doc);

    doc = parse("<p>bare &lt;tag&gt; &quot;q&quot; &apos;a&apos; &#65; &#x42; &#x1F600; &nbsp;end</p>");
    CHECK(doc != NULL);
    CHECK(count_sel(doc, "html") == 1);
    CHECK(count_sel(doc, "body") == 1);
    IllcaNode *p = if_dom_query_selector(doc->root, "p");
    CHECK(p != NULL && strstr(text_of(p), "bare <tag> \"q\" 'a' A B") != NULL);
    CHECK(p != NULL && strstr(text_of(p), "\xF0\x9F\x98\x80") != NULL);
    CHECK(p != NULL && strstr(text_of(p), "\xC2\xA0") != NULL);
    if_document_destroy(doc);

    doc = parse("<table><tr><td>1<td>2<tr><td>3<td>4</table><select><option>a<option>b</select>");
    CHECK(count_sel(doc, "tr") == 2);
    CHECK(count_sel(doc, "td") == 4);
    CHECK(count_sel(doc, "option") == 2);
    if_document_destroy(doc);

    doc = parse("<div id=\"host\"></div>");
    IllcaNode *host = if_dom_get_element_by_id(doc, "host");
    IllcaNode *child = if_dom_create_element(doc, "SPAN");
    CHECK(child != NULL && strcmp(child->tag, "span") == 0);
    if_dom_append_child(host, child);
    if_dom_set_attr(doc, child, "class", "added");
    if_dom_set_text_content(doc, child, "made");
    CHECK(count_sel(doc, ".added") == 1);
    CHECK(strcmp(text_of(child), "made") == 0);
    if_dom_remove_child(host, child);
    CHECK(count_sel(doc, ".added") == 0);
    IllcaBuf dump;
    if_buf_init(&dump);
    CHECK(if_dom_dump(doc->root, &dump) == IF_OK);
    CHECK(strstr(if_buf_cstr(&dump), "<div id=\"host\">") != NULL);
    if_buf_free(&dump);
    if_document_destroy(doc);

    uint32_t color = 0;
    CHECK(if_css_parse_color("red", &color) && color == 0xFF0000FFu);
    CHECK(if_css_parse_color("#0f8", &color) && color == 0x00FF88FFu);
    CHECK(if_css_parse_color("#11223344", &color) && color == 0x11223344u);
    CHECK(if_css_parse_color("rgb(10, 20, 30)", &color) && color == 0x0A141EFFu);
    CHECK(if_css_parse_color("rgba(255, 0, 0, 0.5)", &color) && (color & 0xFFu) >= 127 && (color & 0xFFu) <= 128);
    CHECK(if_css_parse_color("transparent", &color) && color == 0);
    CHECK(!if_css_parse_color("notacolor", &color));

    doc = parse("<body><div id=\"a\" class=\"box\"><span id=\"inner\">x</span></div>"
                "<div id=\"b\" class=\"box\" style=\"color: rgb(0, 128, 0)\">y</div></body>");
    const char *css =
        ":root{--accent:#123456;--pad:12px}"
        "div{color:#111111;font-size:20px}"
        ".box{color:#222222;background-color:var(--accent);padding:var(--pad)}"
        "#a{color:#333333}"
        "#b{color:#444444 !important}"
        "span{font-weight:bold}"
        "@media (max-width: 500px){.box{font-size:10px}}"
        "@media (min-width: 900px){.box{font-size:30px}}"
        "@keyframes spin{from{opacity:0}to{opacity:1}}"
        ".box{border:2px solid #ff0000;margin:4px 8px}";
    IllcaStylesheet *sheet = NULL;
    CHECK(if_css_parse(doc->arena, css, strlen(css), &sheet) == IF_OK);
    CHECK(if_css_rule_count(sheet) == 9);
    CHECK(if_css_compute(doc, sheet, 800, 600) == IF_OK);
    IllcaNode *a = if_dom_get_element_by_id(doc, "a");
    IllcaNode *b = if_dom_get_element_by_id(doc, "b");
    IllcaNode *inner = if_dom_get_element_by_id(doc, "inner");
    const IllcaComputedStyle *sa = if_css_computed(a);
    const IllcaComputedStyle *sb = if_css_computed(b);
    const IllcaComputedStyle *si = if_css_computed(inner);
    CHECK(sa != NULL && sa->color == 0x333333FFu);
    CHECK(sb != NULL && sb->color == 0x444444FFu);
    CHECK(sa->has_background && sa->background_color == 0x123456FFu);
    CHECK(near(sa->padding[0].value, 12) && sa->padding[0].unit == IF_LEN_PX);
    CHECK(near(sa->margin[0].value, 4) && near(sa->margin[1].value, 8));
    CHECK(near(sa->border_width[0], 2) && sa->border_color == 0xFF0000FFu);
    CHECK(near(sa->font_size, 20));
    CHECK(si != NULL && si->color == 0x333333FFu);
    CHECK(si != NULL && near(si->font_size, 20));
    CHECK(si != NULL && si->font_weight == 700);
    CHECK(sa->custom_props != NULL && if_hash_get(sa->custom_props, "--accent") != NULL);
    CHECK(if_css_compute(doc, sheet, 400, 600) == IF_OK);
    sa = if_css_computed(a);
    CHECK(near(sa->font_size, 10));
    CHECK(if_css_compute(doc, sheet, 1000, 600) == IF_OK);
    sa = if_css_computed(a);
    CHECK(near(sa->font_size, 30));
    if_css_stylesheet_destroy(sheet);
    if_document_destroy(doc);

    doc = parse("<body style=\"margin:0\">"
                "<div id=\"wrap\" style=\"display:flex;gap:10px;width:300px\">"
                "<div class=\"card\" style=\"width:80px;height:50px;background-color:#ff0000\">A</div>"
                "<div class=\"card\" style=\"width:80px;height:50px;background-color:#00ff00\">B</div>"
                "<div class=\"card\" style=\"width:80px;height:50px;background-color:#0000ff\">C</div>"
                "</div>"
                "<div id=\"gone\" style=\"display:none;background-color:#ffff00;height:40px\">hidden</div>"
                "<p id=\"para\" style=\"width:120px\">hello world this is a wrapping paragraph of text</p>"
                "</body>");
    CHECK(if_css_compute(doc, NULL, 800, 600) == IF_OK);
    IllcaDisplayList dl;
    CHECK(if_layout(doc, 800, 600, &dl) == IF_OK);
    CHECK(dl.len > 0);
    CHECK(dl.content_height > 50);
    float card_x[3] = {-1, -1, -1};
    int card_found = 0;
    bool yellow_found = false;
    bool text_found = false;
    for (size_t i = 0; i < dl.len; i++) {
        IllcaDrawItem *it = &dl.items[i];
        if (it->kind == IF_DRAW_RECT && it->w > 70 && it->w < 90 && near(it->h, 50)) {
            if (card_found < 3) card_x[card_found++] = it->x;
        }
        if (it->kind == IF_DRAW_RECT && it->color == 0xFFFF00FFu) yellow_found = true;
        if (it->kind == IF_DRAW_TEXT && it->text && strcmp(it->text, "hello") == 0) text_found = true;
    }
    CHECK(card_found == 3);
    CHECK(card_x[0] >= 0 && card_x[1] > card_x[0] && card_x[2] > card_x[1]);
    CHECK(near(card_x[1] - card_x[0], 90));
    CHECK(!yellow_found);
    CHECK(text_found);
    IllcaFramebuffer fb;
    CHECK(if_framebuffer_new(&fb, 400, 300, 0xFFFFFFFFu) == IF_OK);
    if_rasterize(&dl, &fb, 0);
    uint32_t px = fb.pixels[(size_t)25 * 400 + (size_t)(card_x[0] + 40)];
    CHECK(px == 0xFF0000FFu);
    uint32_t px2 = fb.pixels[(size_t)25 * 400 + (size_t)(card_x[1] + 40)];
    CHECK(px2 == 0x00FF00FFu);
    const char *ppm_path = "/tmp/if_test_render.ppm";
    CHECK(if_framebuffer_write_ppm(&fb, ppm_path) == IF_OK);
    FILE *f = fopen(ppm_path, "rb");
    CHECK(f != NULL);
    if (f) {
        char header[32] = {0};
        size_t got = fread(header, 1, 15, f);
        CHECK(got >= 11 && memcmp(header, "P6\n400 300\n255\n", 15) == 0);
        fseek(f, 0, SEEK_END);
        long size = ftell(f);
        CHECK(size == 15 + 400L * 300L * 3L);
        fclose(f);
    }
    if_framebuffer_free(&fb);
    if_display_list_destroy(&dl);
    if_document_destroy(doc);

    doc = parse("<body style=\"margin:0;background-color:#102030\">"
                "<div style=\"position:relative;width:200px;height:100px\">"
                "<div id=\"abs\" style=\"position:absolute;right:0;bottom:0;width:40px;height:20px;background-color:#abcdef\"></div>"
                "</div>"
                "<div style=\"position:fixed;left:5px;top:5px;width:10px;height:10px;background-color:#fedcba\"></div>"
                "</body>");
    if_css_compute(doc, NULL, 400, 300);
    CHECK(if_layout(doc, 400, 300, &dl) == IF_OK);
    bool abs_found = false;
    bool fixed_found = false;
    for (size_t i = 0; i < dl.len; i++) {
        IllcaDrawItem *it = &dl.items[i];
        if (it->kind == IF_DRAW_RECT && it->color == 0xABCDEFFFu) {
            abs_found = near(it->x, 160) && near(it->y, 80);
        }
        if (it->kind == IF_DRAW_RECT && it->color == 0xFEDCBAFFu) {
            fixed_found = near(it->x, 5) && near(it->y, 5);
        }
    }
    CHECK(abs_found);
    CHECK(fixed_found);
    CHECK(if_framebuffer_new(&fb, 400, 300, 0xFFFFFFFFu) == IF_OK);
    if_rasterize(&dl, &fb, 0);
    CHECK(fb.pixels[0] == 0x102030FFu);
    CHECK(fb.pixels[(size_t)90 * 400 + 180] == 0xABCDEFFFu);
    if_framebuffer_free(&fb);
    if_display_list_destroy(&dl);
    if_document_destroy(doc);

    CHECK(if_text_width("hello", 20) > 35 && if_text_width("hello", 20) < 75);
    CHECK(if_text_width("WWWWW", 20) > if_text_width("iiiii", 20));
    CHECK(if_text_width("\xe6\x97\xa5\xe6\x9c\xac\xe8\xaa\x9e", 20) > 40);
    CHECK(near(if_text_width("", 20), 0));

    printf("%d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
