#include "illca.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int checks = 0;
static int failures = 0;

#define CHECK(cond) do { checks++; if (!(cond)) { failures++; printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } } while (0)
#define CHECK_STR(actual, expected) do { checks++; const char *a_ = (actual); const char *e_ = (expected); if (!a_ || strcmp(a_, e_) != 0) { failures++; printf("FAIL %s:%d: got [%s] want [%s]\n", __FILE__, __LINE__, a_ ? a_ : "(null)", e_); } } while (0)

static void count_iter(const char *key, void *value, void *ud) {
    (void)key;
    long *sum = (long *)ud;
    *sum += (long)(intptr_t)value;
}

static void test_arena(void) {
    IllcaArena *a = if_arena_new(256);
    CHECK(a != NULL);
    void *p1 = if_arena_alloc(a, 13, 1);
    void *p8 = if_arena_alloc(a, 24, 8);
    void *p16 = if_arena_alloc(a, 32, 16);
    void *p64 = if_arena_alloc(a, 32, 64);
    CHECK(p1 != NULL && p8 != NULL && p16 != NULL && p64 != NULL);
    CHECK((uintptr_t)p8 % 8 == 0);
    CHECK((uintptr_t)p16 % 16 == 0);
    CHECK((uintptr_t)p64 % 64 == 0);
    unsigned char *z = (unsigned char *)if_arena_alloc_zero(a, 128, 8);
    CHECK(z != NULL);
    int allzero = 1;
    for (int i = 0; i < 128; i++) if (z[i] != 0) allzero = 0;
    CHECK(allzero);
    char *s = if_arena_strdup(a, "illca");
    CHECK_STR(s, "illca");
    char *s2 = if_arena_strndup(a, "illca-engine", 8);
    CHECK_STR(s2, "illca");
    void *big = if_arena_alloc(a, 100000, 16);
    CHECK(big != NULL);
    CHECK((uintptr_t)big % 16 == 0);
    CHECK(if_arena_bytes_used(a) >= 100000);
    CHECK(if_arena_bytes_reserved(a) >= if_arena_bytes_used(a));
    CHECK(if_arena_alloc(a, 8, 3) == NULL);
    CHECK(if_arena_strdup(a, NULL) == NULL);
    if_arena_destroy(a);
    if_arena_destroy(NULL);
    CHECK(if_arena_bytes_used(NULL) == 0);
}

static void test_sv_buf(void) {
    CHECK(if_sv_eq(if_sv("abc"), if_sv_n("abcdef", 3)));
    CHECK(!if_sv_eq(if_sv("abc"), if_sv("abd")));
    CHECK(if_sv_eq_cstr(if_sv_n("hello!", 5), "hello"));
    CHECK(if_sv_eq_ci(if_sv("Content-Type"), "content-type"));
    CHECK(!if_sv_eq_ci(if_sv("abc"), "abcd"));
    IllcaStrView t = if_sv_trim(if_sv("  \t hello world \n "));
    CHECK(t.len == 11);
    CHECK(if_sv_eq_cstr(t, "hello world"));
    CHECK(if_sv_trim(if_sv("   ")).len == 0);
    IllcaBuf b;
    if_buf_init(&b);
    CHECK_STR(if_buf_cstr(&b), "");
    CHECK(if_buf_append_str(&b, "hello") == 0);
    CHECK(if_buf_append_char(&b, ' ') == 0);
    CHECK(if_buf_append_sv(&b, if_sv_n("world!", 5)) == 0);
    CHECK(if_buf_appendf(&b, " %d-%s-%.2f", 42, "x", 3.14159) == 0);
    CHECK_STR(if_buf_cstr(&b), "hello world 42-x-3.14");
    CHECK(b.len == strlen("hello world 42-x-3.14"));
    for (int i = 0; i < 10000; i++) if_buf_append_char(&b, 'y');
    CHECK(b.len == strlen("hello world 42-x-3.14") + 10000);
    CHECK(b.data[b.len] == '\0');
    if_buf_free(&b);
    CHECK(b.data == NULL && b.len == 0 && b.cap == 0);
}

static void test_hash(void) {
    IllcaHash *h = if_hash_new(0);
    CHECK(h != NULL);
    CHECK(if_hash_size(h) == 0);
    CHECK(if_hash_set(h, "one", (void *)(intptr_t)1) == 0);
    CHECK(if_hash_set(h, "two", (void *)(intptr_t)2) == 0);
    CHECK(if_hash_set(h, "one", (void *)(intptr_t)11) == 0);
    CHECK(if_hash_size(h) == 2);
    CHECK((intptr_t)if_hash_get(h, "one") == 11);
    CHECK(if_hash_has(h, "two"));
    CHECK(!if_hash_has(h, "three"));
    CHECK(if_hash_get(h, "three") == NULL);
    CHECK(if_hash_set(h, "nullval", NULL) == 0);
    CHECK(if_hash_has(h, "nullval"));
    CHECK(if_hash_get(h, "nullval") == NULL);
    CHECK(if_hash_remove(h, "two") == 0);
    CHECK(!if_hash_has(h, "two"));
    CHECK(if_hash_remove(h, "two") == IF_ERR_NOT_FOUND);
    char key[32];
    for (int i = 0; i < 10000; i++) {
        snprintf(key, sizeof(key), "key-%d", i);
        if (if_hash_set(h, key, (void *)(intptr_t)(i + 1)) != 0) {
            CHECK(0);
            break;
        }
    }
    CHECK(if_hash_size(h) == 10002);
    int ok = 1;
    for (int i = 0; i < 10000; i++) {
        snprintf(key, sizeof(key), "key-%d", i);
        if ((intptr_t)if_hash_get(h, key) != i + 1) ok = 0;
    }
    CHECK(ok);
    for (int i = 0; i < 10000; i += 2) {
        snprintf(key, sizeof(key), "key-%d", i);
        if_hash_remove(h, key);
    }
    CHECK(if_hash_size(h) == 5002);
    ok = 1;
    for (int i = 0; i < 10000; i++) {
        snprintf(key, sizeof(key), "key-%d", i);
        if (i % 2 == 0 && if_hash_has(h, key)) ok = 0;
        if (i % 2 == 1 && (intptr_t)if_hash_get(h, key) != i + 1) ok = 0;
    }
    CHECK(ok);
    for (int i = 0; i < 10000; i += 2) {
        snprintf(key, sizeof(key), "key-%d", i);
        if_hash_set(h, key, (void *)(intptr_t)(i + 100));
    }
    CHECK(if_hash_size(h) == 10002);
    long sum = 0;
    if_hash_foreach(h, count_iter, &sum);
    CHECK(sum > 0);
    if_hash_destroy(h);
    if_hash_destroy(NULL);
}

static void test_utf8(void) {
    uint32_t cp = 0;
    char out[4];
    CHECK(if_utf8_decode("A", 1, &cp) == 1 && cp == 0x41);
    CHECK(if_utf8_encode(0x7F, out) == 1);
    CHECK(if_utf8_encode(0x80, out) == 2 && (unsigned char)out[0] == 0xC2 && (unsigned char)out[1] == 0x80);
    CHECK(if_utf8_encode(0x7FF, out) == 2);
    CHECK(if_utf8_encode(0x800, out) == 3);
    CHECK(if_utf8_encode(0xFFFF, out) == 3);
    CHECK(if_utf8_encode(0x10000, out) == 4);
    CHECK(if_utf8_encode(0x10FFFF, out) == 4);
    size_t n = if_utf8_encode(0x1F600, out);
    CHECK(n == 4);
    CHECK(if_utf8_decode(out, n, &cp) == 4 && cp == 0x1F600);
    n = if_utf8_encode(0xD800, out);
    CHECK(n == 3 && if_utf8_decode(out, n, &cp) == 3 && cp == 0xFFFD);
    n = if_utf8_encode(0x110000, out);
    CHECK(n == 3 && if_utf8_decode(out, n, &cp) == 3 && cp == 0xFFFD);
    const char jp[] = "\xe3\x81\x82\xe3\x81\x84\xe3\x81\x86";
    CHECK(if_utf8_count(jp, 9) == 3);
    CHECK(if_utf8_valid(jp, 9));
    CHECK(if_utf8_decode(jp, 9, &cp) == 3 && cp == 0x3042);
    CHECK(if_utf8_count("a\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80", 10) == 4);
    CHECK(if_utf8_valid("", 0));
    CHECK(if_utf8_decode("", 0, &cp) == 0 && cp == 0xFFFD);
    CHECK(if_utf8_decode("\xc0\x80", 2, &cp) == 1 && cp == 0xFFFD);
    CHECK(!if_utf8_valid("\xc0\x80", 2));
    CHECK(!if_utf8_valid("\xed\xa0\x80", 3));
    CHECK(if_utf8_decode("\xed\xa0\x80", 3, &cp) == 1 && cp == 0xFFFD);
    CHECK(!if_utf8_valid("\xf4\x90\x80\x80", 4));
    CHECK(!if_utf8_valid("\xe0\x80\x80", 3));
    CHECK(!if_utf8_valid("\xf0\x80\x80\x80", 4));
    CHECK(!if_utf8_valid("\xe3\x81", 2));
    CHECK(if_utf8_decode("\xe3\x81", 2, &cp) == 1 && cp == 0xFFFD);
    CHECK(!if_utf8_valid("\x80", 1));
    CHECK(!if_utf8_valid("\xff", 1));
    CHECK(if_utf8_valid("\xef\xbf\xbd", 3));
    CHECK(if_utf8_count("\xff\xfe" "a", 3) == 3);
}

static void test_json(void) {
    IllcaArena *a = if_arena_new(4096);
    char err[128];
    IllcaJson *v = NULL;
    const char *doc = "{\"name\":\"illca\",\"version\":1,\"pi\":3.14,\"ok\":true,\"no\":false,\"nil\":null,\"list\":[1,\"two\",3.5,null],\"nested\":{\"x\":-2e3}}";
    CHECK(if_json_parse(a, doc, strlen(doc), &v, err, sizeof(err)) == 0);
    CHECK(v != NULL && v->type == IF_JSON_OBJECT);
    CHECK_STR(if_json_get_str(v, "name", "?"), "illca");
    CHECK(if_json_get_num(v, "version", 0) == 1);
    CHECK(if_json_get_num(v, "pi", 0) > 3.13 && if_json_get_num(v, "pi", 0) < 3.15);
    CHECK(if_json_get(v, "ok") != NULL && if_json_get(v, "ok")->boolean == true);
    CHECK(if_json_get(v, "no") != NULL && if_json_get(v, "no")->boolean == false);
    CHECK(if_json_get(v, "nil") != NULL && if_json_get(v, "nil")->type == IF_JSON_NULL);
    const IllcaJson *list = if_json_get(v, "list");
    CHECK(list != NULL && list->type == IF_JSON_ARRAY && list->len == 4);
    CHECK(list != NULL && list->items[1]->type == IF_JSON_STR);
    CHECK_STR(list ? list->items[1]->string : NULL, "two");
    const IllcaJson *nested = if_json_get(v, "nested");
    CHECK(if_json_get_num(nested, "x", 0) == -2000);
    CHECK_STR(if_json_get_str(v, "missing", "fallback"), "fallback");
    CHECK(if_json_get_num(v, "missing", 7.5) == 7.5);
    CHECK(if_json_get(v, "missing") == NULL);
    IllcaBuf b;
    if_buf_init(&b);
    CHECK(if_json_stringify(v, &b) == 0);
    CHECK_STR(if_buf_cstr(&b), "{\"name\":\"illca\",\"version\":1,\"pi\":3.14,\"ok\":true,\"no\":false,\"nil\":null,\"list\":[1,\"two\",3.5,null],\"nested\":{\"x\":-2000}}");
    IllcaJson *v2 = NULL;
    CHECK(if_json_parse(a, b.data, b.len, &v2, err, sizeof(err)) == 0);
    IllcaBuf b2;
    if_buf_init(&b2);
    CHECK(if_json_stringify(v2, &b2) == 0);
    CHECK_STR(if_buf_cstr(&b2), if_buf_cstr(&b));
    if_buf_free(&b);
    if_buf_free(&b2);
    const char *esc = "\"a\\nb\\t\\\"c\\\\d\\/e\\u00e9\\u3042\\ud83d\\ude00\"";
    CHECK(if_json_parse(a, esc, strlen(esc), &v, err, sizeof(err)) == 0);
    CHECK(v != NULL && v->type == IF_JSON_STR);
    CHECK_STR(v ? v->string : NULL, "a\nb\t\"c\\d/e\xc3\xa9\xe3\x81\x82\xf0\x9f\x98\x80");
    if_buf_init(&b);
    CHECK(if_json_stringify(v, &b) == 0);
    CHECK_STR(if_buf_cstr(&b), "\"a\\nb\\t\\\"c\\\\d/e\xc3\xa9\xe3\x81\x82\xf0\x9f\x98\x80\"");
    if_buf_free(&b);
    CHECK(if_json_parse(a, "[]", 2, &v, err, sizeof(err)) == 0 && v->len == 0);
    CHECK(if_json_parse(a, "{}", 2, &v, err, sizeof(err)) == 0 && v->len == 0);
    CHECK(if_json_parse(a, "  -0.5e-2 ", 10, &v, err, sizeof(err)) == 0 && v->number == -0.005);
    CHECK(if_json_parse(a, "{\"a\":1,\"a\":2}", 13, &v, err, sizeof(err)) == 0);
    CHECK(if_json_get_num(v, "a", 0) == 2);
    CHECK(if_json_parse(a, "{\"a\":1} garbage", 15, &v, err, sizeof(err)) != 0);
    CHECK(err[0] != '\0');
    CHECK(if_json_parse(a, "[1,]", 4, &v, err, sizeof(err)) != 0);
    CHECK(if_json_parse(a, "{\"a\":}", 6, &v, err, sizeof(err)) != 0);
    CHECK(if_json_parse(a, "\"unterminated", 13, &v, err, sizeof(err)) != 0);
    CHECK(if_json_parse(a, "01", 2, &v, err, sizeof(err)) != 0);
    CHECK(if_json_parse(a, "tru", 3, &v, err, sizeof(err)) != 0);
    CHECK(if_json_parse(a, "", 0, &v, err, sizeof(err)) != 0);
    CHECK(if_json_parse(a, "\"bad\\x\"", 7, &v, err, sizeof(err)) != 0);
    IllcaBuf deep;
    if_buf_init(&deep);
    for (int i = 0; i < 200; i++) if_buf_append_char(&deep, '[');
    for (int i = 0; i < 200; i++) if_buf_append_char(&deep, ']');
    CHECK(if_json_parse(a, deep.data, deep.len, &v, err, sizeof(err)) != 0);
    if_buf_free(&deep);
    IllcaBuf deep_ok;
    if_buf_init(&deep_ok);
    for (int i = 0; i < 50; i++) if_buf_append_char(&deep_ok, '[');
    if_buf_append_char(&deep_ok, '1');
    for (int i = 0; i < 50; i++) if_buf_append_char(&deep_ok, ']');
    CHECK(if_json_parse(a, deep_ok.data, deep_ok.len, &v, err, sizeof(err)) == 0);
    if_buf_free(&deep_ok);
    if_arena_destroy(a);
}

static void check_resolve(IllcaArena *a, const char *base, const char *rel, const char *expected) {
    char *out = NULL;
    int rc = if_url_resolve(a, base, rel, &out);
    checks++;
    if (rc != 0 || !out || strcmp(out, expected) != 0) {
        failures++;
        printf("FAIL resolve base=[%s] rel=[%s] got [%s] rc=%d want [%s]\n", base, rel, out ? out : "(null)", rc, expected);
    }
}

static void test_url(void) {
    IllcaArena *a = if_arena_new(8192);
    IllcaUrl u;
    CHECK(if_url_parse(a, "https://user:pass@Example.COM:8443/a/b%20c?q=1&r=%2F#frag", &u) == 0);
    CHECK_STR(u.scheme, "https");
    CHECK_STR(u.username, "user");
    CHECK_STR(u.password, "pass");
    CHECK_STR(u.host, "example.com");
    CHECK(u.port == 8443);
    CHECK_STR(u.path, "/a/b%20c");
    CHECK_STR(u.query, "q=1&r=%2F");
    CHECK_STR(u.fragment, "frag");
    CHECK(u.has_authority);
    IllcaBuf b;
    if_buf_init(&b);
    CHECK(if_url_serialize(&u, &b) == 0);
    CHECK_STR(if_buf_cstr(&b), "https://user:pass@example.com:8443/a/b%20c?q=1&r=%2F#frag");
    if_buf_free(&b);
    CHECK(if_url_parse(a, "http://[::1]:8080/x", &u) == 0);
    CHECK_STR(u.host, "::1");
    CHECK(u.port == 8080);
    if_buf_init(&b);
    CHECK(if_url_serialize(&u, &b) == 0);
    CHECK_STR(if_buf_cstr(&b), "http://[::1]:8080/x");
    if_buf_free(&b);
    CHECK(if_url_parse(a, "http://example.com", &u) == 0);
    CHECK(u.port == -1);
    CHECK_STR(u.path, "");
    CHECK(u.query == NULL && u.fragment == NULL);
    if_buf_init(&b);
    if_url_serialize(&u, &b);
    CHECK_STR(if_buf_cstr(&b), "http://example.com/");
    if_buf_free(&b);
    CHECK(if_url_parse(a, "mailto:someone@example.com", &u) == 0);
    CHECK_STR(u.scheme, "mailto");
    CHECK(!u.has_authority);
    CHECK_STR(u.path, "someone@example.com");
    CHECK(if_url_parse(a, "file:///etc/hosts", &u) == 0);
    CHECK_STR(u.host, "");
    CHECK_STR(u.path, "/etc/hosts");
    CHECK(if_url_parse(a, "http://example.com:99999/", &u) != 0);
    CHECK(if_url_parse(a, "http://example.com:abc/", &u) != 0);
    CHECK(if_url_parse(a, "http:///path", &u) != 0);
    const char *base = "http://a/b/c/d;p?q";
    check_resolve(a, base, "g:h", "g:h");
    check_resolve(a, base, "g", "http://a/b/c/g");
    check_resolve(a, base, "./g", "http://a/b/c/g");
    check_resolve(a, base, "g/", "http://a/b/c/g/");
    check_resolve(a, base, "/g", "http://a/g");
    check_resolve(a, base, "//g", "http://g/");
    check_resolve(a, base, "?y", "http://a/b/c/d;p?y");
    check_resolve(a, base, "g?y", "http://a/b/c/g?y");
    check_resolve(a, base, "#s", "http://a/b/c/d;p?q#s");
    check_resolve(a, base, "g#s", "http://a/b/c/g#s");
    check_resolve(a, base, "g?y#s", "http://a/b/c/g?y#s");
    check_resolve(a, base, ";x", "http://a/b/c/;x");
    check_resolve(a, base, "g;x", "http://a/b/c/g;x");
    check_resolve(a, base, "", "http://a/b/c/d;p?q");
    check_resolve(a, base, ".", "http://a/b/c/");
    check_resolve(a, base, "./", "http://a/b/c/");
    check_resolve(a, base, "..", "http://a/b/");
    check_resolve(a, base, "../", "http://a/b/");
    check_resolve(a, base, "../g", "http://a/b/g");
    check_resolve(a, base, "../..", "http://a/");
    check_resolve(a, base, "../../", "http://a/");
    check_resolve(a, base, "../../g", "http://a/g");
    check_resolve(a, base, "../../../g", "http://a/g");
    check_resolve(a, base, "../../../../g", "http://a/g");
    check_resolve(a, base, "/./g", "http://a/g");
    check_resolve(a, base, "/../g", "http://a/g");
    check_resolve(a, base, "g.", "http://a/b/c/g.");
    check_resolve(a, base, ".g", "http://a/b/c/.g");
    check_resolve(a, base, "g..", "http://a/b/c/g..");
    check_resolve(a, base, "..g", "http://a/b/c/..g");
    check_resolve(a, base, "./../g", "http://a/b/g");
    check_resolve(a, base, "./g/.", "http://a/b/c/g/");
    check_resolve(a, base, "g/./h", "http://a/b/c/g/h");
    check_resolve(a, base, "g/../h", "http://a/b/c/h");
    check_resolve(a, base, "g;x=1/./y", "http://a/b/c/g;x=1/y");
    check_resolve(a, base, "g;x=1/../y", "http://a/b/c/y");
    check_resolve(a, "https://example.com/dir/page.html", "../img.png", "https://example.com/img.png");
    check_resolve(a, "https://example.com/dir/", "//cdn.example.net/lib.js", "https://cdn.example.net/lib.js");
    check_resolve(a, "http://example.com/a/b", "https://other.example/x/../y", "https://other.example/y");
    char *origin = NULL;
    CHECK(if_url_origin(a, "https://example.com/path", &origin) == 0);
    CHECK_STR(origin, "https://example.com:443");
    CHECK(if_url_origin(a, "http://example.com:8080/path", &origin) == 0);
    CHECK_STR(origin, "http://example.com:8080");
    CHECK(if_url_origin(a, "http://[::1]/x", &origin) == 0);
    CHECK_STR(origin, "http://[::1]:80");
    CHECK(if_url_origin(a, "file:///etc/hosts", &origin) == 0);
    CHECK_STR(origin, "null");
    CHECK(if_url_origin(a, "data:text/plain,hi", &origin) == 0);
    CHECK_STR(origin, "null");
    CHECK(if_url_same_origin("http://example.com/a", "http://example.com:80/b"));
    CHECK(if_url_same_origin("https://EXAMPLE.com/a", "https://example.com:443/b"));
    CHECK(!if_url_same_origin("http://example.com/a", "https://example.com/a"));
    CHECK(!if_url_same_origin("http://example.com:8080/a", "http://example.com/a"));
    CHECK(!if_url_same_origin("file:///a", "file:///b"));
    CHECK(if_url_default_port("http") == 80);
    CHECK(if_url_default_port("https") == 443);
    CHECK(if_url_default_port("ws") == 80);
    CHECK(if_url_default_port("wss") == 443);
    CHECK(if_url_default_port("ftp") == 21);
    CHECK(if_url_default_port("gopher") == -1);
    CHECK(if_url_default_port(NULL) == -1);
    if_arena_destroy(a);
}

int main(void) {
    test_arena();
    test_sv_buf();
    test_hash();
    test_utf8();
    test_json();
    test_url();
    printf("test_base: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
