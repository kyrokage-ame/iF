#include "if_i18n.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int checks = 0;
static int failures = 0;

#define CHECK(cond) do { checks++; if (!(cond)) { failures++; printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } } while (0)
#define CHECK_STR(actual, expected) do { checks++; const char *a_ = (actual); const char *e_ = (expected); if (!a_ || strcmp(a_, e_) != 0) { failures++; printf("FAIL %s:%d: got [%s] want [%s]\n", __FILE__, __LINE__, a_ ? a_ : "(null)", e_); } } while (0)

static void buf_clear(IllcaBuf *b) {
    free(b->data);
    b->data = NULL;
    b->len = 0;
    b->cap = 0;
}
static int buf_eq_bytes(IllcaBuf *b, const unsigned char *want, size_t n) {
    return b->len == n && (n == 0 || memcmp(b->data, want, n) == 0);
}
static int decode_eq(IllcaEncoding enc, const unsigned char *data, size_t len, const char *want_utf8) {
    IllcaBuf out = {0};
    size_t errors = 999;
    int rc = if_enc_decode_append_utf8(enc, data, len, &out, &errors);
    int ok = rc == 0 && out.len == strlen(want_utf8) && memcmp(out.data, want_utf8, out.len) == 0;
    if (!ok) printf("decode enc=%d rc=%d len=%zu errors=%zu\n", (int)enc, rc, out.len, errors);
    buf_clear(&out);
    return ok;
}
static int encode_eq(IllcaEncoding enc, const char *utf8, const unsigned char *want, size_t n) {
    IllcaBuf out = {0};
    size_t errors = 999;
    int rc = if_enc_encode_append_utf8(enc, utf8, strlen(utf8), &out, &errors);
    int ok = rc == 0 && buf_eq_bytes(&out, want, n);
    if (!ok) {
        printf("encode enc=%d rc=%d len=%zu errors=%zu bytes=", (int)enc, rc, out.len, errors);
        for (size_t i = 0; i < out.len; i++) printf("%02x", (unsigned char)out.data[i]);
        printf("\n");
    }
    buf_clear(&out);
    return ok;
}
static int roundtrip(IllcaEncoding enc, const char *utf8) {
    IllcaBuf encoded = {0};
    IllcaBuf back = {0};
    size_t e1 = 0;
    size_t e2 = 0;
    int rc1 = if_enc_encode_append_utf8(enc, utf8, strlen(utf8), &encoded, &e1);
    int rc2 = if_enc_decode_append_utf8(enc, (unsigned char *)encoded.data, encoded.len, &back, &e2);
    int ok = rc1 == 0 && rc2 == 0 && e1 == 0 && e2 == 0 && back.len == strlen(utf8) && memcmp(back.data, utf8, back.len) == 0;
    if (!ok) printf("roundtrip enc=%d rc=%d/%d errors=%zu/%zu\n", (int)enc, rc1, rc2, e1, e2);
    buf_clear(&encoded);
    buf_clear(&back);
    return ok;
}

static void test_labels_bom_sniff(void) {
    IllcaEncoding enc = IF_ENC_UNKNOWN;
    CHECK(if_enc_from_label(" UTF-8 ", &enc) == 0 && enc == IF_ENC_UTF8);
    CHECK(if_enc_from_label("Shift_JIS", &enc) == 0 && enc == IF_ENC_SHIFT_JIS);
    CHECK(if_enc_from_label("windows-31j", &enc) == 0 && enc == IF_ENC_SHIFT_JIS);
    CHECK(if_enc_from_label("x-euc-jp", &enc) == 0 && enc == IF_ENC_EUC_JP);
    CHECK(if_enc_from_label("iso-2022-jp", &enc) == 0 && enc == IF_ENC_ISO2022JP);
    CHECK(if_enc_from_label("latin1", &enc) == 0 && enc == IF_ENC_ISO8859_1);
    CHECK(if_enc_from_label("utf-16", &enc) == 0 && enc == IF_ENC_UTF16LE);
    CHECK(if_enc_from_label("no-such-encoding", &enc) != 0 && enc == IF_ENC_UNKNOWN);
    CHECK_STR(if_enc_name(IF_ENC_SHIFT_JIS), "Shift_JIS");
    CHECK_STR(if_enc_name(IF_ENC_UTF8), "UTF-8");
    size_t bom = 99;
    const unsigned char b_utf8[] = {0xEF, 0xBB, 0xBF, 'a'};
    const unsigned char b_utf16le[] = {0xFF, 0xFE, 'a', 0};
    const unsigned char b_utf16be[] = {0xFE, 0xFF, 0, 'a'};
    const unsigned char b_utf32le[] = {0xFF, 0xFE, 0, 0, 'a', 0, 0, 0};
    const unsigned char b_utf32be[] = {0, 0, 0xFE, 0xFF, 0, 0, 0, 'a'};
    const unsigned char b_none[] = {'a', 'b'};
    CHECK(if_enc_detect_bom(b_utf8, sizeof(b_utf8), &enc, &bom) && enc == IF_ENC_UTF8 && bom == 3);
    CHECK(if_enc_detect_bom(b_utf16le, sizeof(b_utf16le), &enc, &bom) && enc == IF_ENC_UTF16LE && bom == 2);
    CHECK(if_enc_detect_bom(b_utf16be, sizeof(b_utf16be), &enc, &bom) && enc == IF_ENC_UTF16BE && bom == 2);
    CHECK(if_enc_detect_bom(b_utf32le, sizeof(b_utf32le), &enc, &bom) && enc == IF_ENC_UTF32LE && bom == 4);
    CHECK(if_enc_detect_bom(b_utf32be, sizeof(b_utf32be), &enc, &bom) && enc == IF_ENC_UTF32BE && bom == 4);
    CHECK(!if_enc_detect_bom(b_none, sizeof(b_none), &enc, &bom) && bom == 0);
    const char *meta1 = "<html><head><meta charset=\"Shift_JIS\"></head>";
    CHECK(if_enc_sniff((const unsigned char *)meta1, strlen(meta1), &enc, &bom) == 2 && enc == IF_ENC_SHIFT_JIS);
    const char *meta2 = "<META http-equiv=\"Content-Type\" content=\"text/html; charset=euc-jp\">";
    CHECK(if_enc_sniff((const unsigned char *)meta2, strlen(meta2), &enc, &bom) == 2 && enc == IF_ENC_EUC_JP);
    const char *meta3 = "<meta charset='iso-2022-jp'>";
    CHECK(if_enc_sniff((const unsigned char *)meta3, strlen(meta3), &enc, &bom) == 2 && enc == IF_ENC_ISO2022JP);
    const char *meta4 = "<meta charset=utf-16>";
    CHECK(if_enc_sniff((const unsigned char *)meta4, strlen(meta4), &enc, &bom) == 2 && enc == IF_ENC_UTF8);
    const char *plain = "<html><body>hello</body>";
    CHECK(if_enc_sniff((const unsigned char *)plain, strlen(plain), &enc, &bom) == 0 && enc == IF_ENC_UTF8);
    CHECK(if_enc_sniff(b_utf8, sizeof(b_utf8), &enc, &bom) == 1 && enc == IF_ENC_UTF8 && bom == 3);
}

static void test_utf(void) {
    uint32_t cp = 0;
    CHECK(if_enc_utf8_next("あ", 3, &cp) == 3 && cp == 0x3042);
    CHECK(if_enc_utf8_next("a", 1, &cp) == 1 && cp == 'a');
    CHECK(if_enc_utf8_next("\xF0\x9F\x98\x80", 4, &cp) == 4 && cp == 0x1F600);
    char out4[4] = {0};
    CHECK(if_enc_utf8_encode_cp(0x3042, out4) == 3 && memcmp(out4, "あ", 3) == 0);
    CHECK(if_enc_utf8_encode_cp(0x1F600, out4) == 4 && memcmp(out4, "\xF0\x9F\x98\x80", 4) == 0);
    CHECK(if_enc_utf8_encode_cp(0xD800, out4) == 3 && memcmp(out4, "\xEF\xBF\xBD", 3) == 0);
    CHECK(if_enc_utf8_count_cp("aあ😀b", strlen("aあ😀b")) == 4);
    CHECK(if_enc_utf8_is_valid("日本語abc", strlen("日本語abc")));
    CHECK(!if_enc_utf8_is_valid("\xC0\x80", 2));
    CHECK(!if_enc_utf8_is_valid("\xED\xA0\x80", 3));
    CHECK(if_enc_utf8_is_valid("\xEF\xBF\xBD", 3));
    CHECK(if_enc_lower_cp('A') == 'a');
    CHECK(if_enc_lower_cp(0xC0) == 0xE0);
    CHECK(if_enc_upper_cp('a') == 'A');
    CHECK(if_enc_is_space_cp(0x3000));
    CHECK(!if_enc_is_space_cp('a'));
    CHECK(roundtrip(IF_ENC_UTF8, "日本語😀abc"));
    CHECK(roundtrip(IF_ENC_UTF16LE, "日本語😀abc"));
    CHECK(roundtrip(IF_ENC_UTF16BE, "日本語😀abc"));
    CHECK(roundtrip(IF_ENC_UTF32LE, "日本語😀abc"));
    CHECK(roundtrip(IF_ENC_UTF32BE, "日本語😀abc"));
    const unsigned char u16le_a[] = {0x42, 0x30};
    CHECK(decode_eq(IF_ENC_UTF16LE, u16le_a, sizeof(u16le_a), "あ"));
    const unsigned char u16be_a[] = {0x30, 0x42};
    CHECK(decode_eq(IF_ENC_UTF16BE, u16be_a, sizeof(u16be_a), "あ"));
    const unsigned char u16le_emoji[] = {0x3D, 0xD8, 0x00, 0xDE};
    CHECK(decode_eq(IF_ENC_UTF16LE, u16le_emoji, sizeof(u16le_emoji), "😀"));
    CHECK(encode_eq(IF_ENC_UTF16LE, "😀", u16le_emoji, sizeof(u16le_emoji)));
    const unsigned char u32be_a[] = {0, 0, 0x30, 0x42};
    CHECK(decode_eq(IF_ENC_UTF32BE, u32be_a, sizeof(u32be_a), "あ"));
    const unsigned char u16_bom[] = {0xFF, 0xFE, 'a', 0};
    CHECK(decode_eq(IF_ENC_UTF16LE, u16_bom, sizeof(u16_bom), "a"));
    const unsigned char lone_high[] = {0x00, 0xD8, 'a', 0};
    IllcaBuf out = {0};
    size_t errors = 0;
    CHECK(if_enc_decode_append_utf8(IF_ENC_UTF16LE, lone_high, sizeof(lone_high), &out, &errors) == 0);
    CHECK(errors == 1 && out.len == 4 && memcmp(out.data, "\xEF\xBF\xBD" "a", 4) == 0);
    buf_clear(&out);
    const unsigned char invalid_utf8[] = {'a', 0xFF, 'b'};
    CHECK(if_enc_decode_append_utf8(IF_ENC_UTF8, invalid_utf8, sizeof(invalid_utf8), &out, &errors) == 0);
    CHECK(errors == 1 && out.len == 5 && memcmp(out.data, "a\xEF\xBF\xBD" "b", 5) == 0);
    buf_clear(&out);
    const unsigned char truncated[] = {0xE3, 0x81};
    CHECK(if_enc_decode_append_utf8(IF_ENC_UTF8, truncated, sizeof(truncated), &out, &errors) == 0);
    CHECK(errors == 1 && out.len == 3 && memcmp(out.data, "\xEF\xBF\xBD", 3) == 0);
    buf_clear(&out);
}

static void test_japanese(void) {
    const unsigned char sjis_nihongo[] = {0x93, 0xFA, 0x96, 0x7B, 0x8C, 0xEA};
    const unsigned char euc_nihongo[] = {0xC6, 0xFC, 0xCB, 0xDC, 0xB8, 0xEC};
    const unsigned char iso_nihongo[] = {0x1B, 0x24, 0x42, 0x46, 0x7C, 0x4B, 0x5C, 0x38, 0x6C, 0x1B, 0x28, 0x42};
    CHECK(decode_eq(IF_ENC_SHIFT_JIS, sjis_nihongo, sizeof(sjis_nihongo), "日本語"));
    CHECK(encode_eq(IF_ENC_SHIFT_JIS, "日本語", sjis_nihongo, sizeof(sjis_nihongo)));
    CHECK(decode_eq(IF_ENC_EUC_JP, euc_nihongo, sizeof(euc_nihongo), "日本語"));
    CHECK(encode_eq(IF_ENC_EUC_JP, "日本語", euc_nihongo, sizeof(euc_nihongo)));
    CHECK(decode_eq(IF_ENC_ISO2022JP, iso_nihongo, sizeof(iso_nihongo), "日本語"));
    CHECK(encode_eq(IF_ENC_ISO2022JP, "日本語", iso_nihongo, sizeof(iso_nihongo)));
    const unsigned char sjis_konnichiha[] = {0x82, 0xB1, 0x82, 0xF1, 0x82, 0xC9, 0x82, 0xBF, 0x82, 0xCD};
    CHECK(decode_eq(IF_ENC_SHIFT_JIS, sjis_konnichiha, sizeof(sjis_konnichiha), "こんにちは"));
    CHECK(roundtrip(IF_ENC_SHIFT_JIS, "こんにちは、東京。漢字テスト123"));
    CHECK(roundtrip(IF_ENC_EUC_JP, "こんにちは、東京。漢字テスト123"));
    CHECK(roundtrip(IF_ENC_ISO2022JP, "こんにちは、東京。漢字テスト123"));
    CHECK(roundtrip(IF_ENC_ISO2022JP, "abc日本語def漢字ghi"));
    const unsigned char sjis_half[] = {0xB1, 0xB2, 0xB3};
    CHECK(decode_eq(IF_ENC_SHIFT_JIS, sjis_half, sizeof(sjis_half), "ｱｲｳ"));
    CHECK(encode_eq(IF_ENC_SHIFT_JIS, "ｱｲｳ", sjis_half, sizeof(sjis_half)));
    const unsigned char euc_half[] = {0x8E, 0xB1, 0x8E, 0xB2, 0x8E, 0xB3};
    CHECK(decode_eq(IF_ENC_EUC_JP, euc_half, sizeof(euc_half), "ｱｲｳ"));
    CHECK(encode_eq(IF_ENC_EUC_JP, "ｱｲｳ", euc_half, sizeof(euc_half)));
    const unsigned char sjis_maru1[] = {0x87, 0x40};
    CHECK(decode_eq(IF_ENC_SHIFT_JIS, sjis_maru1, sizeof(sjis_maru1), "①"));
    CHECK(encode_eq(IF_ENC_SHIFT_JIS, "①", sjis_maru1, sizeof(sjis_maru1)));
    const unsigned char sjis_taka[] = {0xEE, 0xE0};
    CHECK(decode_eq(IF_ENC_SHIFT_JIS, sjis_taka, sizeof(sjis_taka), "髙"));
    CHECK(encode_eq(IF_ENC_SHIFT_JIS, "髙", sjis_taka, sizeof(sjis_taka)));
    const unsigned char sjis_wave[] = {0x81, 0x60};
    CHECK(decode_eq(IF_ENC_SHIFT_JIS, sjis_wave, sizeof(sjis_wave), "～"));
    CHECK(encode_eq(IF_ENC_SHIFT_JIS, "～", sjis_wave, sizeof(sjis_wave)));
    const unsigned char euc_wave[] = {0xA1, 0xC1};
    CHECK(decode_eq(IF_ENC_EUC_JP, euc_wave, sizeof(euc_wave), "〜"));
    const unsigned char euc_x0212[] = {0x8F, 0xA2, 0xAF};
    CHECK(decode_eq(IF_ENC_EUC_JP, euc_x0212, sizeof(euc_x0212), "˘"));
    CHECK(encode_eq(IF_ENC_EUC_JP, "˘", euc_x0212, sizeof(euc_x0212)));
    const unsigned char iso_roman[] = {0x1B, 0x28, 0x4A, 0x5C, 0x7E, 0x1B, 0x28, 0x42};
    CHECK(decode_eq(IF_ENC_ISO2022JP, iso_roman, sizeof(iso_roman), "¥‾"));
    const unsigned char iso_kana[] = {0x1B, 0x28, 0x49, 0x31, 0x32, 0x33, 0x1B, 0x28, 0x42};
    CHECK(decode_eq(IF_ENC_ISO2022JP, iso_kana, sizeof(iso_kana), "ｱｲｳ"));
    IllcaBuf out = {0};
    size_t errors = 0;
    const unsigned char bad_sjis[] = {0x82, 0x20, 'a'};
    CHECK(if_enc_decode_append_utf8(IF_ENC_SHIFT_JIS, bad_sjis, sizeof(bad_sjis), &out, &errors) == 0);
    CHECK(errors == 1 && out.len == 5 && memcmp(out.data, "\xEF\xBF\xBD a", 5) == 0);
    buf_clear(&out);
    CHECK(if_enc_encode_append_utf8(IF_ENC_SHIFT_JIS, "😀", strlen("😀"), &out, &errors) == 0);
    CHECK(errors == 1 && out.len == 1 && out.data[0] == '?');
    buf_clear(&out);
    CHECK(if_enc_convert(IF_ENC_SHIFT_JIS, IF_ENC_EUC_JP, sjis_nihongo, sizeof(sjis_nihongo), &out, &errors) == 0);
    CHECK(errors == 0 && buf_eq_bytes(&out, euc_nihongo, sizeof(euc_nihongo)));
    buf_clear(&out);
    CHECK(if_enc_convert(IF_ENC_EUC_JP, IF_ENC_UTF16LE, euc_nihongo, sizeof(euc_nihongo), &out, &errors) == 0);
    CHECK(out.len == 6);
    buf_clear(&out);
}

static void test_single_byte(void) {
    const unsigned char win_euro[] = {0x80};
    CHECK(decode_eq(IF_ENC_WINDOWS1252, win_euro, 1, "€"));
    CHECK(encode_eq(IF_ENC_WINDOWS1252, "€", win_euro, 1));
    const unsigned char win_quote[] = {0x93, 0x94};
    CHECK(decode_eq(IF_ENC_WINDOWS1252, win_quote, 2, "“”"));
    const unsigned char latin1_e[] = {0xE9};
    CHECK(decode_eq(IF_ENC_ISO8859_1, latin1_e, 1, "é"));
    CHECK(encode_eq(IF_ENC_ISO8859_1, "é", latin1_e, 1));
    const unsigned char win_undef[] = {0x81};
    IllcaBuf out = {0};
    size_t errors = 0;
    CHECK(if_enc_decode_append_utf8(IF_ENC_WINDOWS1252, win_undef, 1, &out, &errors) == 0);
    CHECK(errors == 0 && out.len == 2 && (unsigned char)out.data[0] == 0xC2 && (unsigned char)out.data[1] == 0x81);
    buf_clear(&out);
    CHECK(roundtrip(IF_ENC_WINDOWS1252, "café €100 “ok”"));
    CHECK(roundtrip(IF_ENC_ISO8859_1, "café £100"));
    CHECK(roundtrip(IF_ENC_ISO8859_15, "café €100"));
    CHECK(roundtrip(IF_ENC_WINDOWS1251, "Привет"));
    CHECK(roundtrip(IF_ENC_ISO8859_2, "Příliš"));
    CHECK(roundtrip(IF_ENC_WINDOWS1250, "Příliš"));
    CHECK(roundtrip(IF_ENC_ASCII, "hello 123"));
    const unsigned char ascii_bad[] = {'a', 0xE9};
    CHECK(if_enc_decode_append_utf8(IF_ENC_ASCII, ascii_bad, 2, &out, &errors) == 0);
    CHECK(errors == 1);
    buf_clear(&out);
}

static void test_idna(void) {
    IllcaBuf out = {0};
    CHECK(if_punycode_encode("日本語", strlen("日本語"), &out) == 0);
    CHECK_STR(out.data, "wgv71a119e");
    buf_clear(&out);
    CHECK(if_punycode_decode("wgv71a119e", 10, &out) == 0);
    CHECK_STR(out.data, "日本語");
    buf_clear(&out);
    CHECK(if_punycode_encode("bücher", strlen("bücher"), &out) == 0);
    CHECK_STR(out.data, "bcher-kva");
    buf_clear(&out);
    CHECK(if_punycode_decode("bcher-kva", 9, &out) == 0);
    CHECK_STR(out.data, "bücher");
    buf_clear(&out);
    CHECK(if_punycode_encode("münchen", strlen("münchen"), &out) == 0);
    CHECK_STR(out.data, "mnchen-3ya");
    buf_clear(&out);
    CHECK(if_idna_to_ascii("日本語.jp", &out) == 0);
    CHECK_STR(out.data, "xn--wgv71a119e.jp");
    buf_clear(&out);
    CHECK(if_idna_to_unicode("xn--wgv71a119e.jp", &out) == 0);
    CHECK_STR(out.data, "日本語.jp");
    buf_clear(&out);
    CHECK(if_idna_to_ascii("例え.テスト", &out) == 0);
    CHECK_STR(out.data, "xn--r8jz45g.xn--zckzah");
    buf_clear(&out);
    CHECK(if_idna_to_ascii("EXAMPLE.COM", &out) == 0);
    CHECK_STR(out.data, "example.com");
    buf_clear(&out);
    CHECK(if_idna_to_ascii("Ｂücher.example", &out) == 0);
    CHECK_STR(out.data, "xn--bcher-kva.example");
    buf_clear(&out);
    CHECK(if_idna_to_ascii("日本語。jp", &out) == 0);
    CHECK_STR(out.data, "xn--wgv71a119e.jp");
    buf_clear(&out);
    CHECK(if_idna_to_ascii("example.com.", &out) == 0);
    CHECK_STR(out.data, "example.com.");
    buf_clear(&out);
    CHECK(if_idna_to_ascii("-bad.com", &out) != 0);
    buf_clear(&out);
    CHECK(if_idna_to_ascii("bad-.com", &out) != 0);
    buf_clear(&out);
    CHECK(if_idna_to_ascii("a..b", &out) != 0);
    buf_clear(&out);
    CHECK(if_idna_to_ascii("under_score.com", &out) != 0);
    buf_clear(&out);
    CHECK(if_idna_is_ascii_label("abc-123", 7));
    CHECK(!if_idna_is_ascii_label("-abc", 4));
    CHECK(if_idna_url_host_to_ascii("https://日本語.jp/path?q=1", &out) == 0);
    CHECK_STR(out.data, "https://xn--wgv71a119e.jp/path?q=1");
    buf_clear(&out);
    CHECK(if_idna_url_host_to_ascii("https://user@bücher.example:8080/x", &out) == 0);
    CHECK_STR(out.data, "https://user@xn--bcher-kva.example:8080/x");
    buf_clear(&out);
    CHECK(if_idna_url_host_to_ascii("https://[::1]:8080/x", &out) == 0);
    CHECK_STR(out.data, "https://[::1]:8080/x");
    buf_clear(&out);
    CHECK(if_idna_url_host_to_ascii("https://%E6%97%A5%E6%9C%AC.jp/", &out) == 0);
    CHECK_STR(out.data, "https://xn--wgv71a.jp/");
    buf_clear(&out);
}

static IllcaNode *el(const char *tag, const char *text) {
    return if_a11y_node_new(tag, text);
}
static IllcaNode *tx(const char *text) {
    return if_a11y_node_new(NULL, text);
}
static void add(IllcaNode *parent, IllcaNode *child) {
    if_a11y_node_append(parent, child);
}
static void attr(IllcaNode *node, const char *name, const char *value) {
    if_a11y_node_set_attr(node, name, value);
}
static int name_eq(IllcaNode *node, const char *want) {
    IllcaBuf out = {0};
    int rc = if_a11y_compute_name(node, &out);
    int ok = rc == 0 && out.len == strlen(want) && (out.len == 0 || memcmp(out.data, want, out.len) == 0);
    if (!ok) printf("name got [%s] want [%s]\n", out.data ? out.data : "(null)", want);
    buf_clear(&out);
    return ok;
}
static const IllcaA11yItem *find_item(IllcaA11yTree *tree, IllcaA11yRole role, const char *name) {
    size_t n = if_a11y_tree_count(tree);
    for (size_t i = 0; i < n; i++) {
        const IllcaA11yItem *item = if_a11y_tree_item(tree, i);
        if (item && item->role == role && item->name && strcmp(item->name, name) == 0) return item;
    }
    return NULL;
}

static void test_a11y(void) {
    IllcaNode *body = el("body", NULL);
    IllcaNode *header = el("header", NULL);
    IllcaNode *h1 = el("h1", NULL);
    add(h1, tx("Site Title"));
    add(header, h1);
    add(body, header);
    IllcaNode *nav = el("nav", NULL);
    attr(nav, "aria-label", "Primary");
    IllcaNode *home = el("a", NULL);
    attr(home, "href", "/");
    add(home, tx("Home"));
    add(nav, home);
    add(body, nav);
    IllcaNode *main_el = el("main", NULL);
    add(body, main_el);
    IllcaNode *label_q = el("label", NULL);
    attr(label_q, "for", "q");
    add(label_q, tx("Search query"));
    add(main_el, label_q);
    IllcaNode *input_q = el("input", NULL);
    attr(input_q, "id", "q");
    attr(input_q, "type", "text");
    attr(input_q, "placeholder", "Type here");
    add(main_el, input_q);
    IllcaNode *button_go = el("button", NULL);
    add(button_go, tx("Go"));
    add(main_el, button_go);
    IllcaNode *wrap_label = el("label", NULL);
    add(wrap_label, tx("Your name"));
    IllcaNode *input_name = el("input", NULL);
    attr(input_name, "type", "text");
    add(wrap_label, input_name);
    add(main_el, wrap_label);
    IllcaNode *checkbox = el("input", NULL);
    attr(checkbox, "type", "checkbox");
    attr(checkbox, "checked", "");
    attr(checkbox, "aria-label", "Agree");
    add(main_el, checkbox);
    IllcaNode *img = el("img", NULL);
    attr(img, "alt", "Cat photo");
    add(main_el, img);
    IllcaNode *img_decor = el("img", NULL);
    attr(img_decor, "alt", "");
    add(main_el, img_decor);
    IllcaNode *ul = el("ul", NULL);
    IllcaNode *li1 = el("li", NULL);
    add(li1, tx("One"));
    IllcaNode *li2 = el("li", NULL);
    add(li2, tx("Two"));
    IllcaNode *li3 = el("li", NULL);
    add(li3, tx("Three"));
    add(ul, li1);
    add(ul, li2);
    add(ul, li3);
    add(main_el, ul);
    IllcaNode *described = el("span", NULL);
    attr(described, "id", "desc1");
    add(described, tx("More info here"));
    add(main_el, described);
    IllcaNode *button_desc = el("button", NULL);
    attr(button_desc, "aria-describedby", "desc1");
    attr(button_desc, "title", "Ignored title");
    add(button_desc, tx("Details"));
    add(main_el, button_desc);
    IllcaNode *labelledby_btn = el("button", NULL);
    attr(labelledby_btn, "aria-labelledby", "desc1");
    attr(labelledby_btn, "aria-label", "Should lose");
    add(labelledby_btn, tx("Inner"));
    add(main_el, labelledby_btn);
    IllcaNode *fieldset = el("fieldset", NULL);
    IllcaNode *legend = el("legend", NULL);
    add(legend, tx("Preferences"));
    add(fieldset, legend);
    add(main_el, fieldset);
    IllcaNode *select = el("select", NULL);
    attr(select, "multiple", "");
    attr(select, "aria-label", "Choices");
    IllcaNode *opt1 = el("option", NULL);
    attr(opt1, "selected", "");
    add(opt1, tx("Alpha"));
    IllcaNode *opt2 = el("option", NULL);
    add(opt2, tx("Beta"));
    add(select, opt1);
    add(select, opt2);
    add(main_el, select);
    IllcaNode *range = el("input", NULL);
    attr(range, "type", "range");
    attr(range, "value", "40");
    attr(range, "min", "0");
    attr(range, "max", "200");
    attr(range, "aria-label", "Volume");
    add(main_el, range);
    IllcaNode *toggle = el("div", NULL);
    attr(toggle, "role", "switch");
    attr(toggle, "aria-checked", "true");
    attr(toggle, "aria-expanded", "false");
    attr(toggle, "tabindex", "0");
    attr(toggle, "aria-label", "Dark mode");
    add(main_el, toggle);
    IllcaNode *tab2 = el("a", NULL);
    attr(tab2, "href", "/two");
    attr(tab2, "tabindex", "2");
    add(tab2, tx("Second"));
    add(main_el, tab2);
    IllcaNode *tab1 = el("button", NULL);
    attr(tab1, "tabindex", "1");
    add(tab1, tx("First"));
    add(main_el, tab1);
    IllcaNode *prog = el("div", NULL);
    attr(prog, "tabindex", "-1");
    attr(prog, "aria-label", "Programmatic");
    add(main_el, prog);
    IllcaNode *disabled_btn = el("button", NULL);
    attr(disabled_btn, "disabled", "");
    add(disabled_btn, tx("Disabled"));
    add(main_el, disabled_btn);
    IllcaNode *hidden_div = el("div", NULL);
    attr(hidden_div, "hidden", "");
    IllcaNode *hidden_btn = el("button", NULL);
    add(hidden_btn, tx("Hidden"));
    add(hidden_div, hidden_btn);
    add(main_el, hidden_div);
    IllcaNode *placeholder_input = el("input", NULL);
    attr(placeholder_input, "type", "search");
    attr(placeholder_input, "placeholder", "Search the site");
    add(main_el, placeholder_input);
    IllcaNode *submit = el("input", NULL);
    attr(submit, "type", "submit");
    add(main_el, submit);
    IllcaNode *save_btn = el("button", NULL);
    add(save_btn, tx("Save "));
    IllcaNode *save_img = el("img", NULL);
    attr(save_img, "alt", "icon");
    add(save_btn, save_img);
    add(main_el, save_btn);

    CHECK(if_a11y_role(header) == IF_ROLE_BANNER);
    CHECK(if_a11y_role(nav) == IF_ROLE_NAVIGATION);
    CHECK(if_a11y_role(main_el) == IF_ROLE_MAIN);
    CHECK(if_a11y_role(h1) == IF_ROLE_HEADING);
    CHECK(if_a11y_role(home) == IF_ROLE_LINK);
    CHECK(if_a11y_role(input_q) == IF_ROLE_TEXTBOX);
    CHECK(if_a11y_role(checkbox) == IF_ROLE_CHECKBOX);
    CHECK(if_a11y_role(img) == IF_ROLE_IMG);
    CHECK(if_a11y_role(img_decor) == IF_ROLE_NONE);
    CHECK(if_a11y_role(ul) == IF_ROLE_LIST);
    CHECK(if_a11y_role(li2) == IF_ROLE_LISTITEM);
    CHECK(if_a11y_role(select) == IF_ROLE_LISTBOX);
    CHECK(if_a11y_role(opt1) == IF_ROLE_OPTION);
    CHECK(if_a11y_role(range) == IF_ROLE_SLIDER);
    CHECK(if_a11y_role(toggle) == IF_ROLE_SWITCH);
    CHECK(if_a11y_role(submit) == IF_ROLE_BUTTON);
    CHECK_STR(if_a11y_role_name(IF_ROLE_NAVIGATION), "navigation");
    IllcaA11yRole parsed = IF_ROLE_GENERIC;
    CHECK(if_a11y_role_from_name("tablist", &parsed) == 0 && parsed == IF_ROLE_TABLIST);
    CHECK(if_a11y_role_from_name("presentation", &parsed) == 0 && parsed == IF_ROLE_NONE);
    CHECK(name_eq(h1, "Site Title"));
    CHECK(name_eq(nav, "Primary"));
    CHECK(name_eq(home, "Home"));
    CHECK(name_eq(input_q, "Search query"));
    CHECK(name_eq(input_name, "Your name"));
    CHECK(name_eq(button_go, "Go"));
    CHECK(name_eq(checkbox, "Agree"));
    CHECK(name_eq(img, "Cat photo"));
    CHECK(name_eq(img_decor, ""));
    CHECK(name_eq(labelledby_btn, "More info here"));
    CHECK(name_eq(fieldset, "Preferences"));
    CHECK(name_eq(placeholder_input, "Search the site"));
    CHECK(name_eq(submit, "Submit"));
    CHECK(name_eq(save_btn, "Save icon"));
    IllcaBuf desc = {0};
    CHECK(if_a11y_compute_description(button_desc, &desc) == 0);
    CHECK_STR(desc.data, "More info here");
    buf_clear(&desc);
    IllcaA11yState state;
    if_a11y_compute_state(checkbox, &state);
    CHECK(state.checked == 1 && state.focusable && !state.hidden);
    if_a11y_compute_state(toggle, &state);
    CHECK(state.checked == 1 && state.expanded == 0 && state.tabindex == 0 && state.focusable);
    if_a11y_compute_state(h1, &state);
    CHECK(state.level == 1);
    if_a11y_compute_state(li2, &state);
    CHECK(state.pos_in_set == 2 && state.set_size == 3);
    if_a11y_compute_state(opt1, &state);
    CHECK(state.selected == 1 && state.pos_in_set == 1 && state.set_size == 2);
    if_a11y_compute_state(range, &state);
    CHECK(state.has_value && state.value_now == 40 && state.value_max == 200);
    if_a11y_compute_state(disabled_btn, &state);
    CHECK(state.disabled && !state.focusable);
    CHECK(if_a11y_is_hidden(hidden_btn));
    CHECK(!if_a11y_is_hidden(button_go));
    CHECK(if_a11y_is_focusable(prog));
    CHECK(!if_a11y_is_focusable(disabled_btn));
    CHECK(!if_a11y_is_focusable(hidden_btn));
    IllcaA11yNodeList order = {0};
    CHECK(if_a11y_focus_order(body, &order) == 0);
    CHECK(order.len >= 4);
    CHECK(order.items[0] == tab1);
    CHECK(order.items[1] == tab2);
    CHECK(order.items[2] == home);
    int found_prog = 0;
    int found_disabled = 0;
    int found_hidden = 0;
    for (size_t i = 0; i < order.len; i++) {
        if (order.items[i] == prog) found_prog = 1;
        if (order.items[i] == disabled_btn) found_disabled = 1;
        if (order.items[i] == hidden_btn) found_hidden = 1;
    }
    CHECK(!found_prog && !found_disabled && !found_hidden);
    if_a11y_node_list_free(&order);
    IllcaA11yTree *tree = NULL;
    CHECK(if_a11y_build_tree(body, false, &tree) == 0 && tree != NULL);
    CHECK(if_a11y_tree_count(tree) > 10);
    CHECK(find_item(tree, IF_ROLE_HEADING, "Site Title") != NULL);
    CHECK(find_item(tree, IF_ROLE_NAVIGATION, "Primary") != NULL);
    CHECK(find_item(tree, IF_ROLE_TEXTBOX, "Search query") != NULL);
    CHECK(find_item(tree, IF_ROLE_BUTTON, "Go") != NULL);
    CHECK(find_item(tree, IF_ROLE_IMG, "Cat photo") != NULL);
    CHECK(find_item(tree, IF_ROLE_BUTTON, "Hidden") == NULL);
    const IllcaA11yItem *heading_item = find_item(tree, IF_ROLE_HEADING, "Site Title");
    CHECK(heading_item != NULL && heading_item->state.level == 1 && heading_item->depth >= 1);
    if_a11y_tree_free(tree);
    IllcaA11yTree *tree_generic = NULL;
    CHECK(if_a11y_build_tree(body, true, &tree_generic) == 0);
    CHECK(if_a11y_tree_count(tree_generic) > 10);
    if_a11y_tree_free(tree_generic);
    if_a11y_node_free_recursive(body);
}

static void test_input(void) {
    CHECK_STR(if_input_key_name(IF_KEY_ENTER, 0), "Enter");
    CHECK_STR(if_input_key_name(IF_KEY_LEFT, 0), "ArrowLeft");
    CHECK_STR(if_input_key_name(0, 'a'), "a");
    CHECK_STR(if_input_key_name(IF_KEY_F5, 0), "F5");
    CHECK(if_input_is_printable('a'));
    CHECK(if_input_is_printable(0x3042));
    CHECK(!if_input_is_printable(0x01));
    CHECK(!if_input_is_printable(0x7F));
    IllcaInputEvent ev = {0};
    ev.type = IF_INPUT_KEY_DOWN;
    ev.modifiers = IF_MOD_CTRL;
    ev.codepoint = 'S';
    CHECK(if_input_is_shortcut(&ev, IF_MOD_CTRL, 's'));
    CHECK(!if_input_is_shortcut(&ev, IF_MOD_CTRL | IF_MOD_SHIFT, 's'));
    CHECK(!if_input_is_shortcut(&ev, IF_MOD_CTRL, 'x'));
    ev.type = IF_INPUT_WHEEL;
    ev.delta_y = 3;
    ev.delta_mode = 1;
    float wx = 0;
    float wy = 0;
    if_input_wheel_pixels(&ev, 16, 800, &wx, &wy);
    CHECK(wx == 0 && wy == 48);
    ev.delta_mode = 2;
    ev.delta_y = 1;
    if_input_wheel_pixels(&ev, 16, 800, &wx, &wy);
    CHECK(wy == 800);
    CHECK_STR(if_input_button_name(2), "right");
    IllcaIme ime;
    if_ime_init(&ime);
    CHECK(!if_ime_is_composing(&ime));
    CHECK(if_ime_update(&ime, "か", 3) != 0);
    CHECK(if_ime_start(&ime) == 0);
    CHECK(if_ime_is_composing(&ime));
    CHECK(if_ime_start(&ime) != 0);
    CHECK(if_ime_update(&ime, "か", 3) == 0);
    CHECK_STR(ime.text, "か");
    CHECK(if_ime_update(&ime, "かな", 6) == 0);
    CHECK(ime.update_count == 2);
    IllcaBuf committed = {0};
    CHECK(if_ime_commit(&ime, "仮名", &committed) == 0);
    CHECK_STR(committed.data, "仮名");
    CHECK_STR(ime.committed, "仮名");
    CHECK(!if_ime_is_composing(&ime));
    buf_clear(&committed);
    CHECK(if_ime_commit(&ime, NULL, &committed) != 0);
    CHECK(if_ime_handle(&ime, IF_IME_ACTION_START, NULL, NULL) == 0);
    CHECK(if_ime_handle(&ime, IF_IME_ACTION_UPDATE, "にほ", NULL) == 0);
    CHECK(if_ime_handle(&ime, IF_IME_ACTION_CANCEL, NULL, NULL) == 0);
    CHECK(!if_ime_is_composing(&ime) && ime.len == 0);
    CHECK(if_ime_cancel(&ime) != 0);
    IllcaHitBox boxes[] = {
        {0, 0, 100, 100, 1, 0, true, false},
        {10, 10, 50, 50, 2, 5, true, false},
        {10, 10, 50, 50, 3, 9, true, true},
        {10, 10, 50, 50, 4, 9, false, false},
        {200, 200, 10, 10, 5, 0, true, false},
    };
    int hit_id = -99;
    CHECK(if_input_hit_test(boxes, 5, 20, 20, &hit_id) == 0 && hit_id == 2);
    CHECK(if_input_hit_test(boxes, 5, 90, 90, &hit_id) == 0 && hit_id == 1);
    CHECK(if_input_hit_test(boxes, 5, 500, 500, &hit_id) != 0 && hit_id == -1);
    CHECK(if_input_point_in_rect(5, 5, 0, 0, 10, 10));
    CHECK(!if_input_point_in_rect(10, 5, 0, 0, 10, 10));
    IllcaGesture gesture;
    IllcaGestureEvent gev;
    if_gesture_init(&gesture);
    CHECK(!if_gesture_feed(&gesture, IF_POINTER_DOWN, 1, 100, 100, 1000, &gev));
    CHECK(if_gesture_feed(&gesture, IF_POINTER_UP, 1, 102, 101, 1100, &gev));
    CHECK(gev.type == IF_GESTURE_TAP);
    CHECK(!if_gesture_feed(&gesture, IF_POINTER_DOWN, 1, 101, 100, 1250, &gev));
    CHECK(if_gesture_feed(&gesture, IF_POINTER_UP, 1, 101, 100, 1350, &gev));
    CHECK(gev.type == IF_GESTURE_DOUBLE_TAP);
    if_gesture_init(&gesture);
    CHECK(!if_gesture_feed(&gesture, IF_POINTER_DOWN, 1, 50, 50, 0, &gev));
    CHECK(!if_gesture_poll(&gesture, 300, &gev));
    CHECK(if_gesture_poll(&gesture, 600, &gev));
    CHECK(gev.type == IF_GESTURE_LONG_PRESS);
    CHECK(!if_gesture_poll(&gesture, 900, &gev));
    CHECK(!if_gesture_feed(&gesture, IF_POINTER_UP, 1, 50, 50, 950, &gev));
    if_gesture_init(&gesture);
    if_gesture_feed(&gesture, IF_POINTER_DOWN, 1, 0, 100, 0, &gev);
    CHECK(if_gesture_feed(&gesture, IF_POINTER_MOVE, 1, 30, 100, 50, &gev));
    CHECK(gev.type == IF_GESTURE_PAN);
    CHECK(if_gesture_feed(&gesture, IF_POINTER_UP, 1, 120, 105, 150, &gev));
    CHECK(gev.type == IF_GESTURE_SWIPE_RIGHT && gev.dx == 120);
    if_gesture_init(&gesture);
    if_gesture_feed(&gesture, IF_POINTER_DOWN, 1, 100, 200, 0, &gev);
    CHECK(if_gesture_feed(&gesture, IF_POINTER_UP, 1, 100, 80, 200, &gev));
    CHECK(gev.type == IF_GESTURE_SWIPE_UP);
    if_gesture_init(&gesture);
    if_gesture_feed(&gesture, IF_POINTER_DOWN, 1, 200, 100, 0, &gev);
    CHECK(if_gesture_feed(&gesture, IF_POINTER_UP, 1, 80, 100, 200, &gev));
    CHECK(gev.type == IF_GESTURE_SWIPE_LEFT);
    if_gesture_init(&gesture);
    if_gesture_feed(&gesture, IF_POINTER_DOWN, 1, 100, 100, 0, &gev);
    if_gesture_feed(&gesture, IF_POINTER_DOWN, 2, 200, 100, 10, &gev);
    CHECK(if_gesture_feed(&gesture, IF_POINTER_MOVE, 2, 260, 100, 100, &gev));
    CHECK(gev.type == IF_GESTURE_PINCH_OUT && gev.scale > 1.4f && gev.scale < 1.8f);
    CHECK(if_gesture_feed(&gesture, IF_POINTER_MOVE, 2, 180, 100, 200, &gev));
    CHECK(gev.type == IF_GESTURE_PINCH_IN && gev.scale < 1.0f);
    CHECK(!if_gesture_feed(&gesture, IF_POINTER_UP, 2, 180, 100, 250, &gev));
    CHECK_STR(if_gesture_name(IF_GESTURE_PINCH_OUT), "pinchout");
    CHECK_STR(if_gesture_name(IF_GESTURE_TAP), "tap");
}

int main(void) {
    test_labels_bom_sniff();
    test_utf();
    test_japanese();
    test_single_byte();
    test_idna();
    test_a11y();
    test_input();
    printf("test_i18n: %d checks, %d failures\n", checks, failures);
    return failures == 0 ? 0 : 1;
}
