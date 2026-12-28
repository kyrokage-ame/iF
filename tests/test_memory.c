#include "if_memory.h"
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "illca.h"

const char *if_buf_cstr_ex(IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t);
int if_buf_appendf_ex(IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t, const char *, ...);
int if_buf_reserve(IllcaBuf *, size_t);
int if_buf_reserve_ex(IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t, size_t);
int if_buf_append_sv_ex(IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t, IllcaStrView);
int if_json_stringify_ex(const IllcaJson *, IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t);
int if_url_serialize_ex(const IllcaUrl *, IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t);
bool if_url_same_origin_ex(const char *, const char *, IllcaMem *, int, uint32_t, uint32_t);
int if_percent_encode_ex(const uint8_t *, size_t, bool, IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t);
int if_percent_decode_ex(const uint8_t *, size_t, bool, IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t);
int if_base64_encode_ex(const uint8_t *, size_t, bool, bool, IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t);
int if_base64_decode_ex(const uint8_t *, size_t, IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t);
size_t if_arena_bytes_unused(const IllcaArena *);
size_t if_arena_impl_bytes(const IllcaArena *);
size_t if_arena_block_overhead_bytes(const IllcaArena *);
size_t if_arena_overhead_bytes(const IllcaArena *);
size_t if_sso_inline_bytes(void);
size_t if_sso_small_capacity(void);
size_t if_sso_small_payload_bytes(const IllcaSso *);
size_t if_mem_sso_registry_bytes(void);

static int checks = 0;
static int failures = 0;

#define CHECK(cond) do { checks++; if (!(cond)) { failures++; printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } } while (0)

typedef struct {
    IllcaMem *mem;
    void *chunks[8];
    size_t sizes[8];
    int order[16];
    int order_len;
} DegradeCtx;

static size_t degrade_cb(void *ud, int stage, size_t needed) {
    DegradeCtx *ctx = (DegradeCtx *)ud;
    (void)needed;
    if (ctx->order_len < 16) ctx->order[ctx->order_len++] = stage;
    if (stage >= 0 && stage < 8 && ctx->chunks[stage]) {
        size_t freed = ctx->sizes[stage];
        if_mem_free(ctx->mem, ctx->chunks[stage]);
        ctx->chunks[stage] = NULL;
        return freed;
    }
    return 0;
}

static void test_accounting(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    CHECK(mem != NULL);
    void *a = if_mem_alloc(mem, 100, 16, IF_MEM_CAT_DOM);
    void *b = if_mem_alloc_ex(mem, 200, 64, IF_MEM_CAT_JS, 7, 42);
    void *z = if_mem_alloc_zero(mem, 64, 8, IF_MEM_CAT_CSS);
    CHECK(a != NULL && b != NULL && z != NULL);
    CHECK((uintptr_t)a % 16 == 0);
    CHECK((uintptr_t)b % 64 == 0);
    int allzero = 1;
    for (int i = 0; i < 64; i++) if (((unsigned char *)z)[i] != 0) allzero = 0;
    CHECK(allzero);
    CHECK(if_mem_used(mem) == 364);
    CHECK(if_mem_peak(mem) == 364);
    CHECK(if_mem_live_count(mem) == 3);
    CHECK(if_mem_category_used(mem, IF_MEM_CAT_DOM) == 100);
    CHECK(if_mem_category_used(mem, IF_MEM_CAT_JS) == 200);
    CHECK(if_mem_category_count(mem, IF_MEM_CAT_CSS) == 1);
    CHECK(if_mem_tab_used(mem, 7) == 200);
    CHECK(if_mem_tab_peak(mem, 7) == 200);
    CHECK(if_mem_origin_used(mem, 42) == 200);
    CHECK(if_mem_tab_used(mem, 999) == 0);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_NORMAL);
    memset(a, 0x5a, 100);
    void *a2 = if_mem_realloc(mem, a, 300);
    CHECK(a2 != NULL);
    CHECK(((unsigned char *)a2)[0] == 0x5a && ((unsigned char *)a2)[99] == 0x5a);
    CHECK(if_mem_used(mem) == 564);
    CHECK(if_mem_category_used(mem, IF_MEM_CAT_DOM) == 300);
    void *a3 = if_mem_realloc(mem, a2, 50);
    CHECK(a3 == a2);
    CHECK(if_mem_used(mem) == 314);
    char *s = if_mem_strdup(mem, "illca", IF_MEM_CAT_GENERIC);
    CHECK(s != NULL && strcmp(s, "illca") == 0);
    CHECK(if_mem_used(mem) == 323);
    if_mem_free(mem, b);
    CHECK(if_mem_used(mem) == 123);
    CHECK(if_mem_tab_used(mem, 7) == 0);
    CHECK(if_mem_origin_used(mem, 42) == 0);
    CHECK(if_mem_free_count(mem) >= 2);
    if_mem_free(mem, NULL);
    void *tmp = if_mem_alloc(mem, 24, 8, 0);
    CHECK(tmp != NULL);
    if_mem_free(mem, tmp);
    size_t invalid_before = if_mem_invalid_free_count(mem);
    if_mem_free(mem, tmp);
    int stack_var = 0;
    if_mem_free(mem, &stack_var);
    CHECK(if_mem_invalid_free_count(mem) == invalid_before + 2);
    CHECK(if_mem_alloc(mem, 16, 3, 0) == NULL);
    CHECK(if_mem_failed_count(mem) >= 1);
    if_mem_reset_peak(mem);
    CHECK(if_mem_peak(mem) == if_mem_used(mem));
    size_t leaked = if_mem_destroy(mem);
    CHECK(leaked == 123);
    CHECK(if_mem_destroy(NULL) == 0);
    CHECK(if_mem_used(NULL) == 0);
    CHECK(if_mem_alloc(NULL, 16, 8, 0) == NULL);
}

static void test_budgets_pressure(void) {
    IllcaMem *mem = if_mem_new(1000, 0);
    CHECK(mem != NULL);
    void *a = if_mem_alloc(mem, 600, 8, IF_MEM_CAT_IMAGE);
    CHECK(a != NULL);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_NORMAL);
    void *b = if_mem_alloc(mem, 150, 8, IF_MEM_CAT_IMAGE);
    CHECK(b != NULL);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_CAUTION);
    void *c = if_mem_alloc(mem, 150, 8, IF_MEM_CAT_IMAGE);
    CHECK(c != NULL);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_TIGHT);
    void *d = if_mem_alloc(mem, 60, 8, IF_MEM_CAT_IMAGE);
    CHECK(d != NULL);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_EMERGENCY);
    CHECK(if_mem_alloc(mem, 100, 8, IF_MEM_CAT_IMAGE) == NULL);
    CHECK(if_mem_used(mem) == 960);
    if_mem_free(mem, d);
    if_mem_free(mem, c);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_CAUTION);
    CHECK(if_mem_set_category_budget(mem, IF_MEM_CAT_CACHE, 100) == 0);
    CHECK(if_mem_set_category_budget(mem, 99, 100) != 0);
    CHECK(if_mem_alloc(mem, 101, 8, IF_MEM_CAT_CACHE) == NULL);
    void *e = if_mem_alloc(mem, 100, 8, IF_MEM_CAT_CACHE);
    CHECK(e != NULL);
    CHECK(if_mem_set_tab_budget(mem, 3, 50) == 0);
    CHECK(if_mem_alloc_ex(mem, 51, 8, 0, 3, 0) == NULL);
    void *f = if_mem_alloc_ex(mem, 50, 8, 0, 3, 0);
    CHECK(f != NULL);
    CHECK(if_mem_set_origin_budget(mem, 9, 40) == 0);
    CHECK(if_mem_alloc_ex(mem, 41, 8, 0, 0, 9) == NULL);
    void *g = if_mem_alloc_ex(mem, 40, 8, 0, 0, 9);
    CHECK(g != NULL);
    if_mem_set_global_budget(mem, 0);
    void *h = if_mem_alloc(mem, 100000, 8, 0);
    CHECK(h != NULL);
    CHECK(if_mem_destroy(mem) > 0);
}

static void test_degrade_ladder(void) {
    IllcaMem *mem = if_mem_new(1000, 0);
    DegradeCtx ctx;
    memset(&ctx, 0, sizeof(ctx));
    ctx.mem = mem;
    for (int i = 0; i < 6; i++) {
        CHECK(if_mem_set_degrade(mem, i, degrade_cb, &ctx) == 0);
        ctx.chunks[i] = if_mem_alloc(mem, 100, 8, IF_MEM_CAT_CACHE);
        ctx.sizes[i] = 100;
        CHECK(ctx.chunks[i] != NULL);
    }
    CHECK(if_mem_used(mem) == 600);
    void *keep = if_mem_alloc(mem, 300, 8, IF_MEM_CAT_DOM);
    CHECK(keep != NULL);
    void *big = if_mem_alloc(mem, 350, 8, IF_MEM_CAT_DOM);
    CHECK(big != NULL);
    CHECK(ctx.order_len == 3);
    CHECK(ctx.order[0] == 0 && ctx.order[1] == 1 && ctx.order[2] == 2);
    CHECK(if_mem_degrade_calls(mem, 0) == 1);
    CHECK(if_mem_degrade_calls(mem, 3) == 0);
    CHECK(if_mem_degrade_runs(mem) == 1);
    ctx.order_len = 0;
    void *huge = if_mem_alloc(mem, 5000, 8, IF_MEM_CAT_DOM);
    CHECK(huge == NULL);
    CHECK(ctx.order_len == 6);
    int ordered = 1;
    for (int i = 0; i < 6; i++) if (ctx.order[i] != i) ordered = 0;
    CHECK(ordered);
    void *small = if_mem_alloc(mem, 10, 8, IF_MEM_CAT_DOM);
    CHECK(small != NULL);
    if_mem_destroy(mem);

    IllcaMem *mem2 = if_mem_new(10000, 0);
    DegradeCtx ctx2;
    memset(&ctx2, 0, sizeof(ctx2));
    ctx2.mem = mem2;
    for (int i = 0; i < 6; i++) {
        if_mem_set_degrade(mem2, i, degrade_cb, &ctx2);
        ctx2.chunks[i] = if_mem_alloc(mem2, 64, 8, IF_MEM_CAT_CACHE);
        ctx2.sizes[i] = 64;
    }
    size_t freed = if_mem_signal_pressure(mem2, IF_PRESSURE_CAUTION);
    CHECK(freed == 128);
    CHECK(ctx2.order_len == 2 && ctx2.order[0] == 0 && ctx2.order[1] == 1);
    CHECK(if_mem_pressure(mem2) == IF_PRESSURE_CAUTION);
    freed = if_mem_signal_pressure(mem2, IF_PRESSURE_EMERGENCY);
    CHECK(freed == 256);
    CHECK(ctx2.order_len == 8);
    CHECK(if_mem_pressure(mem2) == IF_PRESSURE_EMERGENCY);
    if_mem_signal_pressure(mem2, IF_PRESSURE_NORMAL);
    CHECK(if_mem_pressure(mem2) == IF_PRESSURE_NORMAL);
    CHECK(if_mem_set_degrade(mem2, 6, degrade_cb, &ctx2) != 0);
    if_mem_destroy(mem2);
}

static void test_oom_injection(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    if_mem_set_fail_at(mem, 3);
    void *a = if_mem_alloc(mem, 32, 8, 0);
    void *b = if_mem_alloc(mem, 32, 8, 0);
    void *c = if_mem_alloc(mem, 32, 8, 0);
    void *d = if_mem_alloc(mem, 32, 8, 0);
    CHECK(a != NULL && b != NULL);
    CHECK(c == NULL);
    CHECK(d != NULL);
    CHECK(if_mem_injected_count(mem) == 1);
    if_mem_set_fail_every(mem, 2);
    void *e = if_mem_alloc(mem, 32, 8, 0);
    void *f = if_mem_alloc(mem, 32, 8, 0);
    void *g = if_mem_alloc(mem, 32, 8, 0);
    void *h = if_mem_alloc(mem, 32, 8, 0);
    CHECK(e != NULL && f == NULL && g != NULL && h == NULL);
    if_mem_set_fail_every(mem, 0);
    if_mem_set_fail_permille(mem, 1000, 12345);
    CHECK(if_mem_alloc(mem, 32, 8, 0) == NULL);
    CHECK(if_mem_alloc(mem, 32, 8, 0) == NULL);
    if_mem_set_fail_permille(mem, 0, 0);
    void *i = if_mem_alloc(mem, 32, 8, 0);
    CHECK(i != NULL);
    if_mem_set_fail_permille(mem, 500, 987654321);
    int ok = 0;
    int failed = 0;
    void *ptrs[200];
    for (int k = 0; k < 200; k++) {
        ptrs[k] = if_mem_alloc(mem, 16, 8, 0);
        if (ptrs[k]) ok++;
        else failed++;
    }
    CHECK(ok > 40 && failed > 40);
    CHECK(ok + failed == 200);
    if_mem_set_fail_permille(mem, 0, 0);
    void *after = if_mem_alloc(mem, 16, 8, 0);
    CHECK(after != NULL);
    if_mem_destroy(mem);

    IllcaMem *mem2 = if_mem_new(0, 0);
    void *x = if_mem_alloc(mem2, 64, 8, 0);
    memset(x, 0x11, 64);
    if_mem_set_fail_at(mem2, 1);
    void *y = if_mem_realloc(mem2, x, 4096);
    CHECK(y == NULL);
    CHECK(((unsigned char *)x)[0] == 0x11);
    CHECK(if_mem_used(mem2) == 64);
    if_mem_destroy(mem2);
}

static void test_reserve(void) {
    IllcaMem *mem = if_mem_new(200, 4096);
    CHECK(mem != NULL);
    CHECK(if_mem_reserve_capacity(mem) == 4096);
    CHECK(if_mem_reserve_used(mem) == 0);
    void *r = if_mem_reserve_alloc(mem, 128, 16);
    CHECK(r != NULL);
    CHECK((uintptr_t)r % 16 == 0);
    CHECK(if_mem_reserve_used(mem) > 128);
    CHECK(if_mem_reserve_live(mem) == 1);
    CHECK(if_mem_reserve_reset(mem) != 0);
    memset(r, 0x22, 128);
    if_mem_free(mem, r);
    CHECK(if_mem_reserve_live(mem) == 0);
    CHECK(if_mem_reserve_reset(mem) == 0);
    CHECK(if_mem_reserve_used(mem) == 0);
    void *fill = if_mem_alloc(mem, 200, 8, 0);
    CHECK(fill != NULL);
    CHECK(if_mem_alloc(mem, 64, 8, 0) == NULL);
    if_mem_set_reserve_fallback(mem, true);
    void *emergency = if_mem_alloc(mem, 64, 8, 0);
    CHECK(emergency != NULL);
    CHECK(if_mem_reserve_live(mem) == 1);
    memset(emergency, 0x33, 64);
    if_mem_free(mem, emergency);
    CHECK(if_mem_reserve_live(mem) == 0);
    CHECK(if_mem_reserve_alloc(mem, 100000, 8) == NULL);
    void *still = if_mem_reserve_alloc(mem, 32, 8);
    CHECK(still != NULL);
    if_mem_destroy(mem);
}

typedef struct { int count; long sum; } PoolCtx;
static void pool_iter(uint32_t handle, void *elem, void *ud) {
    PoolCtx *ctx = (PoolCtx *)ud;
    (void)handle;
    ctx->count++;
    ctx->sum += *(long *)elem;
}

static void test_pool(void) {
    IllcaPool *pool = if_pool_new(sizeof(long));
    CHECK(pool != NULL);
    CHECK(if_pool_elem_size(pool) == sizeof(long));
    uint32_t h1 = if_pool_alloc(pool);
    uint32_t h2 = if_pool_alloc(pool);
    CHECK(h1 != 0 && h2 != 0 && h1 != h2);
    long *p1 = (long *)if_pool_get(pool, h1);
    long *p2 = (long *)if_pool_get(pool, h2);
    CHECK(p1 != NULL && p2 != NULL && p1 != p2);
    CHECK(*p1 == 0 && *p2 == 0);
    *p1 = 111;
    *p2 = 222;
    CHECK(if_pool_count(pool) == 2);
    CHECK(if_pool_free(pool, h1));
    CHECK(if_pool_get(pool, h1) == NULL);
    CHECK(!if_pool_free(pool, h1));
    uint32_t h3 = if_pool_alloc(pool);
    CHECK(h3 != 0 && h3 != h1);
    CHECK(if_pool_get(pool, h1) == NULL);
    long *p3 = (long *)if_pool_get(pool, h3);
    CHECK(p3 != NULL && *p3 == 0);
    *p3 = 333;
    CHECK(*(long *)if_pool_get(pool, h2) == 222);
    CHECK(if_pool_get(pool, 0) == NULL);
    CHECK(if_pool_get(pool, 0xffffffffu) == NULL);
    uint32_t handles[100];
    for (int i = 0; i < 100; i++) {
        handles[i] = if_pool_alloc(pool);
        CHECK(handles[i] != 0);
        *(long *)if_pool_get(pool, handles[i]) = i;
    }
    CHECK(if_pool_count(pool) == 102);
    CHECK(if_pool_capacity(pool) >= 102);
    PoolCtx ctx = {0, 0};
    if_pool_foreach(pool, pool_iter, &ctx);
    CHECK(ctx.count == 102);
    CHECK(ctx.sum == 222 + 333 + 4950);
    for (int i = 0; i < 100; i++) CHECK(if_pool_free(pool, handles[i]));
    CHECK(if_pool_count(pool) == 2);
    if_pool_destroy(pool);
    if_pool_destroy(NULL);
    CHECK(if_pool_new(0) == NULL);
}

static void test_intern_style(void) {
    IllcaIntern *intern = if_intern_new();
    CHECK(intern != NULL);
    const char *a = if_intern(intern, "display");
    const char *b = if_intern_n(intern, "display-block", 7);
    const char *c = if_intern(intern, "color");
    CHECK(a != NULL && a == b);
    CHECK(c != NULL && c != a);
    CHECK(strcmp(a, "display") == 0);
    CHECK(if_intern_lookup_n(intern, "display", 7) == a);
    CHECK(if_intern_lookup_n(intern, "missing", 7) == NULL);
    CHECK(if_intern_count(intern) == 2);
    uint32_t id1 = 0;
    uint32_t id2 = 0;
    const char *d = if_intern_with_id(intern, "margin", 6, &id1);
    const char *e = if_intern_with_id(intern, "margin", 6, &id2);
    CHECK(d != NULL && d == e && id1 != 0 && id1 == id2);
    CHECK(if_intern_id_of_n(intern, "margin", 6) == id1);
    CHECK(if_intern_id_of_n(intern, "nope", 4) == 0);
    const char *empty = if_intern(intern, "");
    CHECK(empty != NULL && empty[0] == '\0');
    CHECK(if_intern(intern, "") == empty);
    char buf[32];
    const char *first[200];
    for (int i = 0; i < 200; i++) {
        snprintf(buf, sizeof(buf), "prop-%d", i);
        first[i] = if_intern(intern, buf);
        CHECK(first[i] != NULL);
    }
    for (int i = 0; i < 200; i++) {
        snprintf(buf, sizeof(buf), "prop-%d", i);
        CHECK(if_intern(intern, buf) == first[i]);
    }
    CHECK(if_intern_count(intern) == 204);
    CHECK(if_intern_bytes(intern) > 0);
    CHECK(if_intern(intern, NULL) == NULL);
    if_intern_destroy(intern);

    IllcaStyleCache *cache = if_style_cache_new();
    CHECK(cache != NULL);
    unsigned char style1[64];
    unsigned char style2[64];
    unsigned char style3[64];
    memset(style1, 0x10, sizeof(style1));
    memset(style2, 0x10, sizeof(style2));
    memset(style3, 0x20, sizeof(style3));
    const void *s1 = if_style_intern(cache, style1, sizeof(style1));
    const void *s2 = if_style_intern(cache, style2, sizeof(style2));
    const void *s3 = if_style_intern(cache, style3, sizeof(style3));
    CHECK(s1 != NULL && s1 == s2);
    CHECK(s3 != NULL && s3 != s1);
    CHECK(memcmp(s1, style1, sizeof(style1)) == 0);
    CHECK(if_style_refcount(cache, s1) == 2);
    CHECK(if_style_cache_count(cache) == 2);
    CHECK(if_style_cache_hits(cache) == 1);
    CHECK(if_style_cache_misses(cache) == 2);
    CHECK(if_style_cache_bytes_saved(cache) == 64);
    CHECK(if_style_retain(cache, s1) == s1);
    CHECK(if_style_refcount(cache, s1) == 3);
    CHECK(if_style_release(cache, s1));
    CHECK(if_style_release(cache, s1));
    CHECK(if_style_refcount(cache, s1) == 1);
    CHECK(if_style_cache_count(cache) == 2);
    CHECK(if_style_release(cache, s1));
    CHECK(if_style_cache_count(cache) == 1);
    const void *s4 = if_style_intern(cache, style1, sizeof(style1));
    CHECK(s4 != NULL);
    CHECK(if_style_refcount(cache, s4) == 1);
    CHECK(!if_style_release(cache, style1));
    if_style_cache_destroy(cache);
}

static void test_sso(void) {
    IllcaSso s;
    if_sso_init(&s);
    CHECK(sizeof(IllcaSso) == 24);
    CHECK(if_sso_len(&s) == 0);
    CHECK(if_sso_is_small(&s));
    CHECK(strcmp(if_sso_cstr(&s), "") == 0);
    CHECK(if_sso_set_cstr(&s, "hello") == 0);
    CHECK(if_sso_len(&s) == 5);
    CHECK(if_sso_is_small(&s));
    CHECK(if_sso_eq_cstr(&s, "hello"));
    CHECK(!if_sso_eq_cstr(&s, "hell"));
    CHECK(if_sso_set_cstr(&s, "1234567890123456789012") == 0);
    CHECK(if_sso_len(&s) == 22);
    CHECK(if_sso_is_small(&s));
    CHECK(if_sso_append(&s, "3", 1) == 0);
    CHECK(if_sso_len(&s) == 23);
    CHECK(!if_sso_is_small(&s));
    CHECK(strcmp(if_sso_cstr(&s), "12345678901234567890123") == 0);
    CHECK(if_sso_append(&s, "-tail", 5) == 0);
    CHECK(if_sso_len(&s) == 28);
    CHECK(if_sso_eq_cstr(&s, "12345678901234567890123-tail"));
    IllcaSso t;
    if_sso_init(&t);
    CHECK(if_sso_copy(&t, &s) == 0);
    CHECK(if_sso_eq(&s, &t));
    CHECK(if_sso_hash(&s) == if_sso_hash(&t));
    CHECK(if_sso_set_cstr(&t, "short") == 0);
    CHECK(if_sso_is_small(&t));
    CHECK(!if_sso_eq(&s, &t));
    CHECK(if_sso_append(&t, "!", 1) == 0);
    CHECK(if_sso_eq_cstr(&t, "short!"));
    char big[5000];
    memset(big, 'x', sizeof(big) - 1);
    big[sizeof(big) - 1] = '\0';
    CHECK(if_sso_set_cstr(&t, big) == 0);
    CHECK(if_sso_len(&t) == 4999);
    CHECK(!if_sso_is_small(&t));
    CHECK(if_sso_cstr(&t)[4998] == 'x');
    CHECK(if_sso_set(&t, NULL, 3) != 0);
    CHECK(if_sso_len(&t) == 4999);
    if_sso_free(&s);
    if_sso_free(&t);
    CHECK(if_sso_len(&s) == 0 && if_sso_is_small(&s));
    if_sso_free(NULL);
    CHECK(if_sso_len(NULL) == 0);
}

static void test_value(void) {
    uint64_t v = if_value_from_double(3.5);
    CHECK(if_value_is_double(v));
    CHECK(if_value_tag(v) == IF_VALUE_DOUBLE);
    CHECK(if_value_to_double(v) == 3.5);
    CHECK(if_value_to_double(if_value_from_double(-0.0)) == 0.0);
    CHECK(signbit(if_value_to_double(if_value_from_double(-0.0))));
    CHECK(isinf(if_value_to_double(if_value_from_double(INFINITY))));
    uint64_t nanv = if_value_from_double(NAN);
    CHECK(if_value_is_double(nanv));
    CHECK(isnan(if_value_to_double(nanv)));
    CHECK(if_value_equals(nanv, nanv));
    CHECK(if_value_equals(if_value_from_double(0.0), if_value_from_double(-0.0)));
    int32_t out = 0;
    uint64_t iv = if_value_from_int32(-123456);
    CHECK(!if_value_is_double(iv));
    CHECK(if_value_tag(iv) == IF_VALUE_INT32);
    CHECK(if_value_to_int32(iv, &out) && out == -123456);
    CHECK(if_value_to_int32(if_value_from_int32(INT32_MAX), &out) && out == INT32_MAX);
    CHECK(if_value_to_int32(if_value_from_int32(INT32_MIN), &out) && out == INT32_MIN);
    CHECK(!if_value_to_int32(v, &out));
    CHECK(if_value_equals(if_value_from_int32(42), if_value_from_double(42.0)));
    CHECK(!if_value_equals(if_value_from_int32(42), if_value_from_double(42.5)));
    bool bout = false;
    CHECK(if_value_tag(if_value_from_bool(true)) == IF_VALUE_BOOL);
    CHECK(if_value_to_bool(if_value_from_bool(true), &bout) && bout);
    CHECK(if_value_to_bool(if_value_from_bool(false), &bout) && !bout);
    CHECK(!if_value_to_bool(iv, &bout));
    CHECK(if_value_tag(if_value_null()) == IF_VALUE_NULL);
    CHECK(if_value_tag(if_value_undefined()) == IF_VALUE_UNDEFINED);
    CHECK(if_value_null() != if_value_undefined());
    CHECK(if_value_equals(if_value_null(), if_value_null()));
    CHECK(!if_value_equals(if_value_null(), if_value_undefined()));
    uint64_t ov = if_value_from_object_handle(0xdeadbeefu);
    CHECK(if_value_tag(ov) == IF_VALUE_OBJECT);
    CHECK(if_value_object_handle(ov) == 0xdeadbeefu);
    CHECK(if_value_object_handle(iv) == 0);
    uint64_t sv = if_value_from_string_id(777);
    CHECK(if_value_tag(sv) == IF_VALUE_STRING);
    CHECK(if_value_string_id(sv) == 777);
    uint64_t yv = if_value_from_symbol_id(888);
    CHECK(if_value_tag(yv) == IF_VALUE_SYMBOL);
    CHECK(if_value_symbol_id(yv) == 888);
    CHECK(sv != yv);
    CHECK(if_value_is_truthy(if_value_from_double(1.0)));
    CHECK(!if_value_is_truthy(if_value_from_double(0.0)));
    CHECK(!if_value_is_truthy(nanv));
    CHECK(if_value_is_truthy(if_value_from_int32(-1)));
    CHECK(!if_value_is_truthy(if_value_from_int32(0)));
    CHECK(if_value_is_truthy(if_value_from_bool(true)));
    CHECK(!if_value_is_truthy(if_value_from_bool(false)));
    CHECK(!if_value_is_truthy(if_value_null()));
    CHECK(!if_value_is_truthy(if_value_undefined()));
    CHECK(if_value_is_truthy(ov));
    CHECK(if_value_is_truthy(sv));
    double samples[] = {0.0, 1.0, -1.5, 1e300, 1e-300, 123456789.25};
    for (int i = 0; i < 6; i++) {
        CHECK(if_value_to_double(if_value_from_double(samples[i])) == samples[i]);
    }
}

typedef struct { int count; int64_t last; int64_t sum; } FinCtx;
static void fin_cb(void *ud, int64_t payload) {
    FinCtx *ctx = (FinCtx *)ud;
    ctx->count++;
    ctx->last = payload;
    ctx->sum += payload;
}

static void test_gc_basic(void) {
    IllcaGc *gc = if_gc_new(65536);
    CHECK(gc != NULL);
    if_gc_set_promotion_age(gc, 1000);
    IllcaGcObject *root = if_gc_alloc(gc, 1, 2, 100);
    CHECK(root != NULL);
    CHECK(if_gc_root_add(gc, &root) == 0);
    CHECK(if_gc_root_add(gc, &root) == 0);
    CHECK(if_gc_root_count(gc) == 1);
    IllcaGcObject *child = if_gc_alloc(gc, 2, 1, 200);
    IllcaGcObject *grand = if_gc_alloc_leaf(gc, 300);
    CHECK(child != NULL && grand != NULL);
    CHECK(if_gc_set_slot(gc, root, 0, child) == 0);
    CHECK(if_gc_set_slot(gc, child, 0, grand) == 0);
    CHECK(if_gc_set_slot(gc, root, 5, grand) != 0);
    IllcaGcObject *cycle_a = if_gc_alloc(gc, 3, 1, 400);
    IllcaGcObject *cycle_b = if_gc_alloc(gc, 3, 1, 500);
    if_gc_set_slot(gc, cycle_a, 0, cycle_b);
    if_gc_set_slot(gc, cycle_b, 0, cycle_a);
    FinCtx fin = {0, 0, 0};
    CHECK(if_gc_set_finalizer(gc, cycle_a, fin_cb, &fin) == 0);
    IllcaGcWeak *weak_dead = if_gc_weak_new(gc, cycle_b);
    IllcaGcWeak *weak_live = if_gc_weak_new(gc, grand);
    CHECK(weak_dead != NULL && weak_live != NULL);
    CHECK(if_gc_weak_get(weak_dead) == cycle_b);
    cycle_a = NULL;
    cycle_b = NULL;
    child = NULL;
    grand = NULL;
    IllcaGcStats stats;
    CHECK(if_gc_stats(gc, &stats) == 0);
    size_t young_before = stats.young_count;
    CHECK(young_before == 5);
    CHECK(if_gc_collect_minor(gc) == 0);
    CHECK(root != NULL);
    CHECK(if_gc_payload(root) == 100);
    CHECK(if_gc_generation(root) == 0);
    IllcaGcObject *c2 = if_gc_get_slot(gc, root, 0);
    CHECK(c2 != NULL && if_gc_payload(c2) == 200);
    IllcaGcObject *g2 = if_gc_get_slot(gc, c2, 0);
    CHECK(g2 != NULL && if_gc_payload(g2) == 300);
    CHECK(if_gc_get_slot(gc, root, 1) == NULL);
    CHECK(if_gc_weak_get(weak_dead) == NULL);
    CHECK(if_gc_weak_get(weak_live) == g2);
    CHECK(fin.count == 1 && fin.last == 400);
    CHECK(if_gc_stats(gc, &stats) == 0);
    CHECK(stats.young_count == 3);
    CHECK(stats.reclaimed_young_count == 2);
    CHECK(stats.copied_count == 3);
    CHECK(stats.minor_count == 1);
    CHECK(stats.weak_cleared_count == 1);
    CHECK(stats.finalized_count == 1);
    CHECK(if_gc_collect_minor(gc) == 0);
    CHECK(if_gc_payload(root) == 100);
    CHECK(if_gc_age(root) == 2);
    CHECK(if_gc_root_remove(gc, &root));
    CHECK(!if_gc_root_remove(gc, &root));
    root = NULL;
    CHECK(if_gc_collect_minor(gc) == 0);
    CHECK(if_gc_stats(gc, &stats) == 0);
    CHECK(stats.young_count == 0);
    CHECK(if_gc_weak_get(weak_live) == NULL);
    if_gc_weak_free(weak_dead);
    if_gc_weak_free(weak_live);
    if_gc_destroy(gc);
}

static void test_gc_promotion_old(void) {
    IllcaGc *gc = if_gc_new(65536);
    if_gc_set_promotion_age(gc, 2);
    IllcaGcObject *root = if_gc_alloc(gc, 1, 1, 10);
    if_gc_root_add(gc, &root);
    IllcaGcObject *child = if_gc_alloc_leaf(gc, 20);
    if_gc_set_slot(gc, root, 0, child);
    child = NULL;
    CHECK(if_gc_generation(root) == 0);
    if_gc_collect_minor(gc);
    CHECK(if_gc_generation(root) == 0);
    CHECK(if_gc_age(root) == 1);
    if_gc_collect_minor(gc);
    CHECK(if_gc_generation(root) == 1);
    IllcaGcObject *c2 = if_gc_get_slot(gc, root, 0);
    CHECK(c2 != NULL && if_gc_payload(c2) == 20);
    CHECK(if_gc_generation(c2) == 1);
    IllcaGcStats stats;
    if_gc_stats(gc, &stats);
    CHECK(stats.promoted_count == 2);
    CHECK(stats.old_count == 2);
    CHECK(stats.young_count == 0);
    IllcaGcObject *young = if_gc_alloc_leaf(gc, 30);
    CHECK(if_gc_generation(young) == 0);
    CHECK(if_gc_set_slot(gc, root, 0, young) == 0);
    CHECK(if_gc_remembered_count(gc) == 1);
    young = NULL;
    if_gc_collect_minor(gc);
    IllcaGcObject *y2 = if_gc_get_slot(gc, root, 0);
    CHECK(y2 != NULL && if_gc_payload(y2) == 30);
    CHECK(if_gc_remembered_count(gc) == 1);
    if_gc_set_slot(gc, root, 0, NULL);
    if_gc_collect_minor(gc);
    CHECK(if_gc_remembered_count(gc) == 0);
    if_gc_stats(gc, &stats);
    CHECK(stats.young_count == 0);
    IllcaGcObject *old_cycle_a = if_gc_alloc(gc, 5, 1, 40);
    IllcaGcObject *old_cycle_b = if_gc_alloc(gc, 5, 1, 50);
    if_gc_set_slot(gc, old_cycle_a, 0, old_cycle_b);
    if_gc_set_slot(gc, old_cycle_b, 0, old_cycle_a);
    if_gc_set_promotion_age(gc, 1);
    IllcaGcObject *holder = if_gc_alloc(gc, 5, 1, 60);
    if_gc_set_slot(gc, holder, 0, old_cycle_a);
    if_gc_root_add(gc, &holder);
    if_gc_collect_minor(gc);
    CHECK(if_gc_generation(holder) == 1);
    if_gc_root_remove(gc, &holder);
    holder = NULL;
    old_cycle_a = NULL;
    old_cycle_b = NULL;
    FinCtx fin = {0, 0, 0};
    IllcaGcObject *doomed = if_gc_alloc(gc, 6, 0, 70);
    if_gc_set_promotion_age(gc, 1);
    IllcaGcObject *doomed_holder = if_gc_alloc(gc, 6, 1, 71);
    if_gc_set_slot(gc, doomed_holder, 0, doomed);
    if_gc_root_add(gc, &doomed_holder);
    if_gc_set_finalizer(gc, doomed, fin_cb, &fin);
    IllcaGcWeak *weak = if_gc_weak_new(gc, doomed);
    doomed = NULL;
    if_gc_collect_minor(gc);
    CHECK(if_gc_weak_get(weak) != NULL);
    if_gc_root_remove(gc, &doomed_holder);
    doomed_holder = NULL;
    size_t old_before = if_gc_old_count(gc);
    CHECK(old_before >= 5);
    CHECK(if_gc_collect_major(gc) == 0);
    CHECK(fin.count == 1 && fin.last == 70);
    CHECK(if_gc_weak_get(weak) == NULL);
    CHECK(if_gc_payload(root) == 10);
    CHECK(if_gc_old_count(gc) == 1);
    if_gc_stats(gc, &stats);
    CHECK(stats.swept_count >= 6);
    CHECK(stats.major_count >= 1);
    if_gc_weak_free(weak);
    if_gc_destroy(gc);
}

static void test_gc_incremental(void) {
    IllcaGc *gc = if_gc_new(65536);
    if_gc_set_promotion_age(gc, 1);
    IllcaGcObject *root = if_gc_alloc(gc, 1, 1, 1);
    if_gc_root_add(gc, &root);
    IllcaGcObject *prev = root;
    for (int i = 2; i <= 40; i++) {
        IllcaGcObject *node = if_gc_alloc(gc, 1, 1, i);
        if_gc_set_slot(gc, prev, 0, node);
        prev = node;
    }
    prev = NULL;
    if_gc_collect_minor(gc);
    CHECK(if_gc_generation(root) == 1);
    CHECK(if_gc_old_count(gc) == 40);
    for (int i = 0; i < 20; i++) {
        IllcaGcObject *garbage = if_gc_alloc(gc, 2, 10000, 1000 + i);
        if_gc_set_slot(gc, garbage, 0, garbage);
    }
    if_gc_collect_minor(gc);
    CHECK(if_gc_old_count(gc) == 60);
    CHECK(if_gc_major_begin(gc) == 0);
    CHECK(if_gc_is_marking(gc));
    int steps = 0;
    bool done = false;
    while (!done && steps < 1000) {
        done = if_gc_major_step(gc, 3);
        steps++;
    }
    CHECK(done);
    CHECK(steps > 1);
    CHECK(!if_gc_is_marking(gc));
    CHECK(if_gc_old_count(gc) == 40);
    IllcaGcObject *cur = root;
    int seen = 0;
    int64_t expect = 1;
    int chain_ok = 1;
    while (cur != NULL) {
        if (if_gc_payload(cur) != expect) chain_ok = 0;
        expect++;
        seen++;
        cur = if_gc_get_slot(gc, cur, 0);
    }
    CHECK(chain_ok && seen == 40);
    CHECK(if_gc_major_begin(gc) == 0);
    CHECK(!if_gc_major_step(gc, 1));
    IllcaGcObject *fresh = if_gc_alloc_leaf(gc, 4242);
    CHECK(fresh != NULL);
    IllcaGcObject *fresh_holder = if_gc_alloc(gc, 9, 1, 4243);
    if_gc_set_slot(gc, fresh_holder, 0, fresh);
    if_gc_root_add(gc, &fresh_holder);
    fresh = NULL;
    while (!if_gc_major_step(gc, 5)) {
    }
    CHECK(if_gc_payload(fresh_holder) == 4243);
    IllcaGcObject *fresh2 = if_gc_get_slot(gc, fresh_holder, 0);
    CHECK(fresh2 != NULL && if_gc_payload(fresh2) == 4242);
    if_gc_stats(gc, &(IllcaGcStats){0});
    if_gc_destroy(gc);
}

static void test_gc_pressure_alloc(void) {
    IllcaGc *gc = if_gc_new(4096);
    CHECK(gc != NULL);
    CHECK(if_gc_young_capacity(gc) == 4096);
    if_gc_set_promotion_age(gc, 1000);
    IllcaGcObject *root = if_gc_alloc(gc, 1, 1, 999);
    if_gc_root_add(gc, &root);
    int alloc_ok = 0;
    for (int i = 0; i < 5000; i++) {
        IllcaGcObject *garbage = if_gc_alloc(gc, 2, 4, i);
        if (garbage != NULL) alloc_ok++;
        if (i % 997 == 0) {
            CHECK(if_gc_payload(root) == 999);
        }
    }
    CHECK(alloc_ok == 5000);
    CHECK(if_gc_payload(root) == 999);
    IllcaGcStats stats;
    if_gc_stats(gc, &stats);
    CHECK(stats.minor_count > 10);
    CHECK(stats.reclaimed_young_count > 4000);
    CHECK(stats.failed_count == 0);
    IllcaGcObject *big = if_gc_alloc(gc, 3, 2000, 1234);
    CHECK(big != NULL);
    CHECK(if_gc_generation(big) == 1);
    CHECK(if_gc_slot_count(big) == 2000);
    CHECK(if_gc_alloc(gc, 3, 70000, 1) == NULL);
    if_gc_stats(gc, &stats);
    CHECK(stats.failed_count == 1);
    CHECK(if_gc_payload(NULL) == 0);
    CHECK(if_gc_generation(NULL) == -1);
    if_gc_destroy(gc);
    if_gc_destroy(NULL);
    CHECK(if_gc_alloc(NULL, 1, 1, 1) == NULL);
}

static void test_arena_accounting(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    IllcaArena *arena = if_arena_new_ex(256, mem, IF_MEM_CAT_JS, 5, 9);
    CHECK(arena != NULL);
    CHECK(if_arena_is_accounted(arena));
    CHECK(if_arena_mem(arena) == mem);
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    CHECK(if_mem_used(mem) > 0);
    void *a = if_arena_alloc(arena, 100, 16);
    CHECK(a != NULL);
    CHECK(if_arena_bytes_reserved(arena) == 256);
    CHECK(if_arena_block_count(arena) == 1);
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    CHECK(if_mem_category_used(mem, IF_MEM_CAT_JS) == if_mem_used(mem));
    CHECK(if_mem_tab_used(mem, 5) == if_mem_used(mem));
    CHECK(if_mem_origin_used(mem, 9) == if_mem_used(mem));
    size_t accounted1 = if_arena_accounted_bytes(arena);
    void *b = if_arena_alloc(arena, 100, 16);
    CHECK(b != NULL);
    CHECK(if_arena_accounted_bytes(arena) == accounted1);
    char *dup = if_arena_strdup(arena, "hello-arena");
    CHECK(dup != NULL && strcmp(dup, "hello-arena") == 0);
    void *big = if_arena_alloc(arena, 100000, 16);
    CHECK(big != NULL);
    CHECK(if_arena_block_count(arena) == 2);
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    CHECK(if_arena_alloc_count(arena) == 4);
    if_arena_reset(arena);
    CHECK(if_arena_bytes_used(arena) == 0);
    CHECK(if_arena_bytes_reserved(arena) == 0);
    CHECK(if_arena_block_count(arena) == 0);
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    CHECK(if_mem_used(mem) > 0);
    void *c = if_arena_alloc_zero(arena, 32, 8);
    CHECK(c != NULL && ((unsigned char *)c)[0] == 0 && ((unsigned char *)c)[31] == 0);
    if_arena_destroy(arena);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_mem_live_count(mem) == 0);
    if_mem_destroy(mem);

    IllcaMem *mem2 = if_mem_new(0, 0);
    IllcaArena *attached = if_arena_new(128);
    CHECK(attached != NULL);
    CHECK(!if_arena_is_accounted(attached));
    CHECK(if_arena_attach_mem(attached, mem2, IF_MEM_CAT_DOM, 2, 3) == 0);
    CHECK(if_arena_attach_mem(attached, mem2, 0, 0, 0) != 0);
    void *x = if_arena_alloc(attached, 64, 8);
    CHECK(x != NULL);
    CHECK(if_mem_used(mem2) == if_arena_accounted_bytes(attached));
    CHECK(if_mem_used(mem2) > 128);
    CHECK(if_arena_detach_mem(attached) != 0);
    if_arena_reset(attached);
    CHECK(if_mem_used(mem2) == 0);
    CHECK(if_arena_detach_mem(attached) == 0);
    CHECK(!if_arena_is_accounted(attached));
    void *y = if_arena_alloc(attached, 64, 8);
    CHECK(y != NULL);
    CHECK(if_mem_used(mem2) == 0);
    CHECK(if_arena_attach_mem(attached, mem2, 0, 0, 0) != 0);
    if_arena_destroy(attached);
    CHECK(if_mem_destroy(mem2) == 0);
}

static void test_arena_injection(void) {
    IllcaArena *arena = if_arena_new(256);
    void *a = if_arena_alloc(arena, 64, 8);
    CHECK(a != NULL);
    size_t used_before = if_arena_bytes_used(arena);
    if_arena_set_fail_at(arena, 1);
    CHECK(if_arena_alloc(arena, 64, 8) == NULL);
    CHECK(if_arena_bytes_used(arena) == used_before);
    CHECK(if_arena_injected_count(arena) == 1);
    CHECK(if_arena_failed_count(arena) == 1);
    void *b = if_arena_alloc(arena, 64, 8);
    CHECK(b != NULL);
    if_arena_set_fail_every(arena, 2);
    CHECK(if_arena_alloc(arena, 8, 8) != NULL);
    CHECK(if_arena_alloc(arena, 8, 8) == NULL);
    CHECK(if_arena_alloc(arena, 8, 8) != NULL);
    if_arena_set_fail_every(arena, 0);
    if_arena_set_fail_permille(arena, 1000, 42);
    CHECK(if_arena_alloc(arena, 8, 8) == NULL);
    CHECK(if_arena_strdup(arena, "nope") == NULL);
    if_arena_set_fail_permille(arena, 0, 0);
    CHECK(if_arena_alloc(arena, 8, 8) != NULL);
    if_arena_destroy(arena);

    IllcaMem *mem = if_mem_new(0, 0);
    IllcaArena *accounted = if_arena_new_ex(128, mem, IF_MEM_CAT_JS, 0, 0);
    CHECK(if_arena_alloc(accounted, 32, 8) != NULL);
    size_t mem_used_before = if_mem_used(mem);
    if_mem_set_fail_at(mem, 1);
    CHECK(if_arena_alloc(accounted, 32, 8) != NULL);
    CHECK(if_mem_used(mem) == mem_used_before);
    CHECK(if_arena_alloc(accounted, 10000, 8) == NULL);
    CHECK(if_mem_used(mem) == mem_used_before);
    CHECK(if_mem_injected_count(mem) == 1);
    CHECK(if_arena_alloc(accounted, 10000, 8) != NULL);
    CHECK(if_mem_used(mem) > mem_used_before);
    if_arena_destroy(accounted);
    CHECK(if_mem_used(mem) == 0);
    if_mem_destroy(mem);

    IllcaMem *tight = if_mem_new(512, 0);
    IllcaArena *starved = if_arena_new_ex(4096, tight, IF_MEM_CAT_JS, 0, 0);
    CHECK(starved != NULL);
    size_t starved_used = if_mem_used(tight);
    CHECK(if_arena_alloc(starved, 16, 8) == NULL);
    CHECK(if_mem_used(tight) == starved_used);
    CHECK(if_arena_block_count(starved) == 0);
    if_arena_destroy(starved);
    CHECK(if_mem_used(tight) == 0);
    if_mem_destroy(tight);
}

static void test_sso_accounting(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    IllcaSso s;
    if_sso_init(&s);
    CHECK(if_sso_set_cstr_ex(&s, mem, IF_MEM_CAT_JS, 4, 6, "short") == 0);
    CHECK(if_sso_is_small(&s));
    CHECK(!if_sso_is_accounted(&s));
    CHECK(if_sso_accounted_bytes(&s) == 0);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_sso_set_cstr_ex(&s, mem, IF_MEM_CAT_JS, 4, 6, "123456789012345678901234567890") == 0);
    CHECK(!if_sso_is_small(&s));
    CHECK(if_sso_is_accounted(&s));
    CHECK(if_sso_accounted_bytes(&s) == 31);
    CHECK(if_sso_heap_bytes(&s) == 31);
    CHECK(if_mem_used(mem) == 31);
    CHECK(if_mem_category_used(mem, IF_MEM_CAT_JS) == 31);
    CHECK(if_mem_tab_used(mem, 4) == 31);
    CHECK(if_mem_origin_used(mem, 6) == 31);
    CHECK(if_sso_append_ex(&s, mem, IF_MEM_CAT_JS, 4, 6, "-more", 5) == 0);
    CHECK(if_sso_len(&s) == 35);
    CHECK(if_mem_used(mem) == 36);
    IllcaSso t;
    if_sso_init(&t);
    CHECK(if_sso_copy_ex(&t, mem, IF_MEM_CAT_JS, 4, 6, &s) == 0);
    CHECK(if_sso_eq(&s, &t));
    CHECK(if_mem_used(mem) == 72);
    if_mem_set_fail_at(mem, 1);
    CHECK(if_sso_set_cstr_ex(&s, mem, IF_MEM_CAT_JS, 4, 6, "abcdefghijklmnopqrstuvwxyz0123456789") != 0);
    CHECK(if_sso_len(&s) == 35);
    CHECK(if_mem_used(mem) == 72);
    CHECK(if_sso_set_cstr_ex(&s, mem, IF_MEM_CAT_JS, 4, 6, "tiny") == 0);
    CHECK(if_sso_is_small(&s));
    CHECK(if_mem_used(mem) == 36);
    if_sso_free(&t);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_mem_live_count(mem) == 0);
    if_sso_free(&s);
    IllcaSso u;
    if_sso_init(&u);
    CHECK(if_sso_set_cstr(&u, "plain-heap-string-over-22-chars") == 0);
    CHECK(if_sso_heap_bytes(&u) == 32);
    CHECK(if_sso_accounted_bytes(&u) == 0);
    CHECK(if_mem_used(mem) == 0);
    if_sso_free_ex(&u, mem);
    CHECK(if_mem_destroy(mem) == 0);
}

static void test_buf_hash_json_accounting(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    IllcaBuf buf;
    if_buf_init(&buf);
    CHECK(if_buf_append_str_ex(&buf, mem, IF_MEM_CAT_DOM, 1, 2, "hello") == 0);
    CHECK(buf.len == 5 && buf.cap >= 6);
    CHECK(if_mem_used(mem) == buf.cap);
    CHECK(if_mem_tab_used(mem, 1) == buf.cap);
    if_mem_set_fail_at(mem, 1);
    char big[4096];
    memset(big, 'y', sizeof(big) - 1);
    big[sizeof(big) - 1] = '\0';
    CHECK(if_buf_append_str_ex(&buf, mem, IF_MEM_CAT_DOM, 1, 2, big) != 0);
    CHECK(buf.len == 5);
    CHECK(strcmp(if_buf_cstr(&buf), "hello") == 0);
    CHECK(if_buf_append_char_ex(&buf, mem, IF_MEM_CAT_DOM, 1, 2, '!') == 0);
    CHECK(buf.len == 6);
    if_buf_free_ex(&buf, mem);
    CHECK(if_mem_used(mem) == 0);

    IllcaHash *hash = if_hash_new_ex(16, mem, IF_MEM_CAT_CSS, 3, 4);
    CHECK(hash != NULL);
    CHECK(if_hash_is_accounted(hash));
    CHECK(if_mem_used(mem) == if_hash_capacity_bytes(hash));
    CHECK(if_hash_set(hash, "color", (void *)(uintptr_t)1) == 0);
    CHECK(if_hash_set(hash, "display", (void *)(uintptr_t)2) == 0);
    CHECK(if_mem_used(mem) == if_hash_capacity_bytes(hash));
    CHECK(if_mem_category_used(mem, IF_MEM_CAT_CSS) == if_mem_used(mem));
    if_mem_set_fail_permille(mem, 1000, 7);
    int set_rc = if_hash_set(hash, "margin", (void *)(uintptr_t)3);
    CHECK(set_rc != 0);
    CHECK(if_hash_get(hash, "color") == (void *)(uintptr_t)1);
    if_mem_set_fail_permille(mem, 0, 0);
    CHECK(if_hash_set(hash, "margin", (void *)(uintptr_t)3) == 0);
    CHECK(if_hash_remove(hash, "color") == 0);
    CHECK(if_mem_used(mem) == if_hash_capacity_bytes(hash));
    if_hash_destroy(hash);
    CHECK(if_mem_used(mem) == 0);

    IllcaArena *arena = if_arena_new_ex(1024, mem, IF_MEM_CAT_JS, 8, 8);
    const char *json = "{\"name\":\"illca\",\"items\":[1,2,3],\"nested\":{\"ok\":true}}";
    IllcaJson *value = NULL;
    char err[128];
    CHECK(if_json_parse(arena, json, strlen(json), &value, err, sizeof(err)) == 0);
    CHECK(value != NULL);
    CHECK(strcmp(if_json_get_str(value, "name", ""), "illca") == 0);
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    if_arena_destroy(arena);
    CHECK(if_mem_used(mem) == 0);
    IllcaArena *arena2 = if_arena_new_ex(1024, mem, IF_MEM_CAT_JS, 8, 8);
    if_arena_set_fail_at(arena2, 2);
    IllcaJson *failed = NULL;
    CHECK(if_json_parse(arena2, json, strlen(json), &failed, err, sizeof(err)) != 0);
    if_arena_destroy(arena2);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_mem_destroy(mem) == 0);
}

typedef struct { int calls[8]; int stages[32]; int stage_len; IllcaMem *mem; void *chunk; } MultiCtx;
static size_t multi_cb(void *ud, int stage, size_t needed) {
    MultiCtx *ctx = (MultiCtx *)ud;
    (void)needed;
    if (stage >= 0 && stage < 8) ctx->calls[stage]++;
    if (ctx->stage_len < 32) ctx->stages[ctx->stage_len++] = stage;
    if (ctx->chunk) {
        if_mem_free(ctx->mem, ctx->chunk);
        ctx->chunk = NULL;
        return 256;
    }
    return 0;
}

static void test_degrade_multi(void) {
    IllcaMem *mem = if_mem_new(0, 4096);
    CHECK(if_mem_overhead_bytes(mem) >= 4096);
    CHECK(if_mem_set_category_budget(mem, IF_MEM_CAT_CACHE, 1000) == 0);
    CHECK(if_mem_category_budget(mem, IF_MEM_CAT_CACHE) == 1000);
    CHECK(if_mem_set_tab_budget(mem, 11, 2000) == 0);
    CHECK(if_mem_tab_budget(mem, 11) == 2000);
    CHECK(if_mem_set_origin_budget(mem, 12, 3000) == 0);
    CHECK(if_mem_origin_budget(mem, 12) == 3000);
    MultiCtx a; memset(&a, 0, sizeof(a)); a.mem = mem;
    MultiCtx b; memset(&b, 0, sizeof(b)); b.mem = mem;
    MultiCtx code; memset(&code, 0, sizeof(code)); code.mem = mem;
    uint32_t id_a = if_mem_register_cache_evictor(mem, multi_cb, &a);
    uint32_t id_b = if_mem_add_degrade(mem, IF_DEGRADE_DROP_CACHES, multi_cb, &b);
    uint32_t id_code = if_mem_register_code_cache_evictor(mem, multi_cb, &code);
    CHECK(id_a != 0 && id_b != 0 && id_code != 0);
    CHECK(id_a != id_b && id_b != id_code);
    CHECK(if_mem_degrade_handler_count(mem, IF_DEGRADE_DROP_CACHES) == 2);
    CHECK(if_mem_degrade_handler_count(mem, IF_DEGRADE_CODE_CACHE_EVICT) == 1);
    CHECK(if_mem_degrade_handler_count(mem, IF_DEGRADE_EMERGENCY) == 2);
    CHECK(if_mem_add_degrade(mem, 99, multi_cb, &a) == 0);
    CHECK(if_mem_register_cache_evictor(mem, NULL, &a) == 0);
    if_mem_signal_pressure(mem, IF_PRESSURE_CAUTION);
    CHECK(a.calls[0] == 1 && b.calls[0] == 1);
    CHECK(code.calls[4] == 0);
    CHECK(if_mem_remove_degrade(mem, id_b));
    CHECK(!if_mem_remove_degrade(mem, id_b));
    CHECK(if_mem_degrade_handler_count(mem, IF_DEGRADE_DROP_CACHES) == 1);
    if_mem_signal_pressure(mem, IF_PRESSURE_EMERGENCY);
    CHECK(a.calls[0] == 2 && a.calls[5] == 1);
    CHECK(b.calls[0] == 1);
    CHECK(code.calls[4] == 1 && code.calls[5] == 1);
    CHECK(if_mem_remove_degrade(mem, id_a));
    CHECK(if_mem_degrade_handler_count(mem, IF_DEGRADE_EMERGENCY) == 1);
    CHECK(if_mem_clear_degrade(mem, IF_DEGRADE_CODE_CACHE_EVICT) == 1);
    CHECK(if_mem_degrade_handler_count(mem, IF_DEGRADE_CODE_CACHE_EVICT) == 0);
    if_mem_signal_pressure(mem, IF_PRESSURE_NORMAL);
    if_mem_destroy(mem);

    IllcaMem *mem2 = if_mem_new(0, 0);
    IllcaGc *gc = if_gc_new_ex(4096, mem2, IF_MEM_CAT_JS, 1, 1);
    CHECK(gc != NULL);
    CHECK(if_gc_is_accounted(gc));
    CHECK(if_gc_accounted_bytes(gc) == if_gc_heap_bytes(gc));
    CHECK(if_mem_used(mem2) >= if_gc_heap_bytes(gc));
    uint32_t id_gc = if_mem_register_gc(mem2, gc);
    CHECK(id_gc != 0);
    CHECK(if_mem_degrade_handler_count(mem2, IF_DEGRADE_GC) == 1);
    CHECK(if_mem_degrade_handler_count(mem2, IF_DEGRADE_EMERGENCY) == 1);
    IllcaGcObject *root = if_gc_alloc(gc, 1, 1, 777);
    CHECK(root != NULL);
    CHECK(if_gc_root_add(gc, &root) == 0);
    if_gc_set_promotion_age(gc, 1);
    IllcaGcObject *chain = NULL;
    for (int i = 0; i < 30; i++) {
        IllcaGcObject *node = if_gc_alloc(gc, 2, 1, i);
        CHECK(node != NULL);
        if (chain) CHECK(if_gc_set_slot(gc, node, 0, chain) == 0);
        chain = node;
    }
    CHECK(if_gc_set_slot(gc, root, 0, chain) == 0);
    chain = NULL;
    if_gc_collect_minor(gc);
    CHECK(if_gc_old_count(gc) >= 30);
    CHECK(if_gc_set_slot(gc, root, 0, NULL) == 0);
    size_t used_before = if_mem_used(mem2);
    if_mem_signal_pressure(mem2, IF_PRESSURE_EMERGENCY);
    CHECK(if_gc_payload(root) == 777);
    CHECK(if_mem_used(mem2) < used_before);
    CHECK(if_mem_remove_degrade(mem2, id_gc));
    if_gc_destroy(gc);
    CHECK(if_mem_used(mem2) == 0);
    if_mem_destroy(mem2);
}

static void test_evictors_accounting(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    IllcaPool *pool = if_pool_new_ex(sizeof(long), mem, IF_MEM_CAT_CACHE, 1, 1);
    CHECK(pool != NULL);
    uint32_t h = if_pool_alloc(pool);
    CHECK(h != 0);
    CHECK(if_pool_trim(pool) == 0);
    CHECK(if_pool_free(pool, h));
    size_t used_before = if_mem_used(mem);
    CHECK(if_pool_degrade_cb(pool, 0, 0) > 0);
    CHECK(if_mem_used(mem) < used_before);
    CHECK(if_pool_capacity(pool) == 0);
    uint32_t h2 = if_pool_alloc(pool);
    CHECK(h2 != 0);
    CHECK(if_pool_free(pool, h2));
    if_pool_destroy(pool);
    CHECK(if_mem_used(mem) == 0);

    IllcaIntern *intern = if_intern_new_ex(mem, IF_MEM_CAT_CACHE, 1, 1);
    CHECK(intern != NULL);
    CHECK(if_intern(intern, "display") != NULL);
    CHECK(if_intern(intern, "color") != NULL);
    CHECK(if_mem_used(mem) == if_intern_capacity_bytes(intern));
    CHECK(if_intern_degrade_cb(intern, 0, 0) > 0);
    CHECK(if_intern_count(intern) == 0);
    CHECK(if_mem_used(mem) == if_intern_capacity_bytes(intern));
    CHECK(if_intern(intern, "display") != NULL);
    if_intern_destroy(intern);
    CHECK(if_mem_used(mem) == 0);

    IllcaStyleCache *cache = if_style_cache_new_ex(mem, IF_MEM_CAT_CSS, 1, 1);
    CHECK(cache != NULL);
    unsigned char style[48];
    memset(style, 0x44, sizeof(style));
    const void *entry = if_style_intern(cache, style, sizeof(style));
    CHECK(entry != NULL);
    CHECK(if_mem_used(mem) == if_style_cache_capacity_bytes(cache));
    CHECK(if_style_cache_degrade_cb(cache, 0, 0) == 0);
    CHECK(if_style_cache_count(cache) == 0);
    CHECK(if_style_refcount(cache, entry) == 1);
    CHECK(memcmp(entry, style, sizeof(style)) == 0);
    CHECK(if_mem_used(mem) == if_style_cache_capacity_bytes(cache));
    CHECK(if_style_release(cache, entry));
    CHECK(if_style_cache_clear(cache) > 0);
    CHECK(if_mem_used(mem) == if_style_cache_capacity_bytes(cache));
    if_style_cache_destroy(cache);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_mem_destroy(mem) == 0);
}

static void test_gc_injection_graph(void) {
    IllcaGc *gc = if_gc_new(65536);
    if_gc_set_promotion_age(gc, 1000);
    IllcaGcObject *root = if_gc_alloc(gc, 1, 2, 100);
    CHECK(root != NULL);
    CHECK(if_gc_root_add(gc, &root) == 0);
    IllcaGcObject *child = if_gc_alloc_leaf(gc, 200);
    CHECK(child != NULL);
    CHECK(if_gc_set_slot(gc, root, 0, child) == 0);
    child = NULL;
    if_gc_set_fail_at(gc, 1);
    CHECK(if_gc_alloc_leaf(gc, 300) == NULL);
    CHECK(if_gc_injected_count(gc) == 1);
    IllcaGcObject *ok = if_gc_alloc_leaf(gc, 300);
    CHECK(ok != NULL);
    CHECK(if_gc_set_slot(gc, root, 1, ok) == 0);
    ok = NULL;
    if_gc_set_fail_permille(gc, 1000, 99);
    CHECK(if_gc_alloc_leaf(gc, 400) == NULL);
    if_gc_set_fail_permille(gc, 0, 0);
    CHECK(if_gc_collect_minor(gc) == 0);
    CHECK(if_gc_payload(root) == 100);
    IllcaGcObject *c0 = if_gc_get_slot(gc, root, 0);
    IllcaGcObject *c1 = if_gc_get_slot(gc, root, 1);
    CHECK(c0 != NULL && if_gc_payload(c0) == 200);
    CHECK(c1 != NULL && if_gc_payload(c1) == 300);
    IllcaGcStats2 stats2;
    CHECK(if_gc_stats2(gc, &stats2) == 0);
    CHECK(stats2.injected_count >= 2);
    CHECK(stats2.heap_bytes == if_gc_heap_bytes(gc));
    if_gc_set_limit(gc, 123456);
    CHECK(if_gc_limit(gc) == 123456);
    if_gc_set_old_threshold(gc, 8192);
    CHECK(if_gc_weak_count(gc) == 0);
    CHECK(if_gc_finalizer_count(gc) == 0);
    if_gc_destroy(gc);
}

static void test_oom_sweep_rollback(void) {
    for (size_t fail_at = 1; fail_at <= 24; fail_at++) {
        IllcaMem *mem = if_mem_new(0, 8192);
        CHECK(mem != NULL);
        IllcaGc *gc = if_gc_new_ex(4096, mem, IF_MEM_CAT_JS, 1, 1);
        CHECK(gc != NULL);
        IllcaGcObject *root = if_gc_alloc(gc, 1, 1, 555);
        CHECK(root != NULL);
        CHECK(if_gc_root_add(gc, &root) == 0);
        IllcaGcObject *child = if_gc_alloc_leaf(gc, 556);
        CHECK(child != NULL);
        CHECK(if_gc_set_slot(gc, root, 0, child) == 0);
        child = NULL;
        if_mem_set_fail_at(mem, fail_at);
        IllcaArena *arena = if_arena_new_ex(512, mem, IF_MEM_CAT_JS, 1, 1);
        if (arena) {
            (void)if_arena_alloc(arena, 128, 16);
            (void)if_arena_strdup(arena, "sweep-arena-string");
            (void)if_arena_alloc(arena, 4096, 16);
        }
        IllcaIntern *intern = if_intern_new_ex(mem, IF_MEM_CAT_CACHE, 1, 1);
        if (intern) {
            (void)if_intern(intern, "display");
            (void)if_intern(intern, "color");
        }
        IllcaPool *pool = if_pool_new_ex(64, mem, IF_MEM_CAT_CACHE, 1, 1);
        if (pool) {
            uint32_t handle = if_pool_alloc(pool);
            if (handle) CHECK(if_pool_get(pool, handle) != NULL);
        }
        IllcaSso sso;
        if_sso_init(&sso);
        (void)if_sso_set_cstr_ex(&sso, mem, IF_MEM_CAT_JS, 1, 1, "sweep-string-that-is-long-enough");
        void *raw = if_mem_alloc_ex(mem, 256, 16, IF_MEM_CAT_DOM, 1, 1);
        char *dup = if_mem_strdup_ex(mem, "sweep-dup", IF_MEM_CAT_DOM, 1, 1);
        void *zero = if_mem_alloc_zero_ex(mem, 64, 16, IF_MEM_CAT_DOM, 1, 1);
        if (zero) CHECK(((unsigned char *)zero)[0] == 0);
        void *reserve = if_mem_reserve_alloc(mem, 64, 16);
        CHECK(if_gc_payload(root) == 555);
        CHECK(if_gc_collect_minor(gc) == 0);
        CHECK(if_gc_payload(root) == 555);
        IllcaGcObject *kept = if_gc_get_slot(gc, root, 0);
        CHECK(kept != NULL && if_gc_payload(kept) == 556);
        if (reserve) if_mem_free(mem, reserve);
        if (zero) if_mem_free(mem, zero);
        if (dup) if_mem_free(mem, dup);
        if (raw) if_mem_free(mem, raw);
        if_sso_free(&sso);
        if (pool) if_pool_destroy(pool);
        if (intern) if_intern_destroy(intern);
        if (arena) if_arena_destroy(arena);
        if_gc_destroy(gc);
        CHECK(if_mem_used(mem) == 0);
        CHECK(if_mem_live_count(mem) == 0);
        CHECK(if_mem_destroy(mem) == 0);
    }
    IllcaMem *mem = if_mem_new(0, 4096);
    if_mem_set_fail_at(mem, 1);
    CHECK(if_mem_reserve_alloc(mem, 64, 16) == NULL);
    CHECK(if_mem_reserve_live(mem) == 0);
    void *reserve = if_mem_reserve_alloc(mem, 64, 16);
    CHECK(reserve != NULL);
    if_mem_free(mem, reserve);
    CHECK(if_mem_used(mem) == 0);
    if_mem_destroy(mem);
}


static void test_pressure_overhead_boundaries(void) {
    IllcaMem *mem = if_mem_new(1000, 0);
    void *a = if_mem_alloc(mem, 690, 8, 0);
    CHECK(a != NULL);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_NORMAL);
    void *b = if_mem_alloc(mem, 10, 8, 0);
    CHECK(b != NULL && if_mem_used(mem) == 700);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_CAUTION);
    void *c = if_mem_alloc(mem, 140, 8, 0);
    CHECK(c != NULL && if_mem_pressure(mem) == IF_PRESSURE_CAUTION);
    void *d = if_mem_alloc(mem, 10, 8, 0);
    CHECK(d != NULL && if_mem_used(mem) == 850);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_TIGHT);
    void *e = if_mem_alloc(mem, 90, 8, 0);
    CHECK(e != NULL && if_mem_pressure(mem) == IF_PRESSURE_TIGHT);
    void *f = if_mem_alloc(mem, 10, 8, 0);
    CHECK(f != NULL && if_mem_used(mem) == 950);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_EMERGENCY);
    CHECK(if_mem_alloc(mem, 51, 8, 0) == NULL);
    CHECK(if_mem_used(mem) == 950);
    void *g = if_mem_alloc(mem, 50, 8, 0);
    CHECK(g != NULL && if_mem_used(mem) == 1000);
    CHECK(if_mem_alloc(mem, 1, 8, 0) == NULL);
    CHECK(if_mem_used(mem) == 1000);
    if_mem_set_global_budget(mem, 500);
    CHECK(if_mem_pressure(mem) == IF_PRESSURE_EMERGENCY);
    if_mem_free(mem, g);
    CHECK(if_mem_alloc(mem, 1, 8, 0) == NULL);
    CHECK(if_mem_destroy(mem) == 950);

    IllcaMem *mem2 = if_mem_new(0, 4096);
    CHECK(if_mem_set_category_budget(mem2, IF_MEM_CAT_IMAGE, 200) == 0);
    CHECK(if_mem_set_tab_budget(mem2, 7, 200) == 0);
    CHECK(if_mem_set_origin_budget(mem2, 8, 200) == 0);
    void *x = if_mem_alloc_ex(mem2, 140, 8, IF_MEM_CAT_IMAGE, 7, 8);
    CHECK(x != NULL);
    CHECK(if_mem_category_pressure(mem2, IF_MEM_CAT_IMAGE) == IF_PRESSURE_CAUTION);
    CHECK(if_mem_tab_pressure(mem2, 7) == IF_PRESSURE_CAUTION);
    CHECK(if_mem_origin_pressure(mem2, 8) == IF_PRESSURE_CAUTION);
    CHECK(if_mem_category_pressure(mem2, IF_MEM_CAT_DOM) == IF_PRESSURE_NORMAL);
    CHECK(if_mem_tab_pressure(mem2, 999) == IF_PRESSURE_NORMAL);
    void *y = if_mem_alloc_ex(mem2, 60, 8, IF_MEM_CAT_IMAGE, 7, 8);
    CHECK(y != NULL);
    CHECK(if_mem_alloc_ex(mem2, 1, 8, IF_MEM_CAT_IMAGE, 0, 0) == NULL);
    CHECK(if_mem_alloc_ex(mem2, 1, 8, 0, 7, 0) == NULL);
    CHECK(if_mem_alloc_ex(mem2, 1, 8, 0, 0, 8) == NULL);
    CHECK(if_mem_used(mem2) == 200);
    if_mem_free(mem2, x);
    if_mem_free(mem2, y);
    CHECK(if_mem_tab_peak(mem2, 7) == 200);
    CHECK(if_mem_origin_peak(mem2, 8) == 200);
    if_mem_reset_peak(mem2);
    CHECK(if_mem_tab_peak(mem2, 7) == 0);
    CHECK(if_mem_origin_peak(mem2, 8) == 0);
    CHECK(if_mem_peak(mem2) == 0);
    void *warm = if_mem_alloc(mem2, 64, 16, 0);
    CHECK(warm != NULL);
    if_mem_free(mem2, warm);
    size_t overhead0 = if_mem_overhead_bytes(mem2);
    CHECK(overhead0 >= 4096);
    void *z = if_mem_alloc(mem2, 100, 16, 0);
    CHECK(z != NULL);
    CHECK(if_mem_overhead_bytes(mem2) > overhead0);
    if_mem_free(mem2, z);
    CHECK(if_mem_overhead_bytes(mem2) == overhead0);
    for (int i = 0; i < 16; i++) {
        void *t = if_mem_alloc_ex(mem2, 16, 8, 0, 20000 + (uint32_t)i, 0);
        CHECK(t != NULL);
        if_mem_free(mem2, t);
    }
    CHECK(if_mem_overhead_bytes(mem2) > overhead0);
    CHECK(if_mem_destroy(mem2) == 0);
}

static void test_realloc_credit_boundaries(void) {
    IllcaMem *mem = if_mem_new(1000, 0);
    unsigned char *p = (unsigned char *)if_mem_alloc(mem, 600, 64, 0);
    CHECK(p != NULL);
    memset(p, 0x5a, 600);
    unsigned char *p2 = (unsigned char *)if_mem_realloc_ex(mem, p, 700, 64, 0, 0, 0);
    CHECK(p2 != NULL);
    CHECK(if_mem_used(mem) == 700);
    CHECK(p2[0] == 0x5a && p2[599] == 0x5a);
    if_mem_set_fail_at(mem, 1);
    unsigned char *p3 = (unsigned char *)if_mem_realloc_ex(mem, p2, 100, 64, 0, 0, 0);
    CHECK(p3 == p2);
    CHECK(if_mem_used(mem) == 700 - 600);
    CHECK(if_mem_injected_count(mem) == 0);
    CHECK(if_mem_alloc(mem, 32, 8, 0) == NULL);
    CHECK(if_mem_injected_count(mem) == 1);
    CHECK(if_mem_used(mem) == 100);
    size_t invalid_before = if_mem_invalid_free_count(mem);
    int stack_var = 0;
    CHECK(if_mem_realloc_ex(mem, &stack_var, 64, 16, 0, 0, 0) == NULL);
    CHECK(if_mem_invalid_free_count(mem) == invalid_before + 1);
    CHECK(if_mem_used(mem) == 100);
    CHECK(if_mem_realloc_ex(mem, p3, 0, 16, 0, 0, 0) == NULL);
    CHECK(if_mem_used(mem) == 0);
    if_mem_destroy(mem);

    IllcaMem *mem2 = if_mem_new(0, 0);
    void *q = if_mem_alloc_ex(mem2, 100, 16, IF_MEM_CAT_DOM, 3, 4);
    CHECK(q != NULL);
    void *q2 = if_mem_realloc_ex(mem2, q, 200, 16, IF_MEM_CAT_JS, 9, 9);
    CHECK(q2 != NULL);
    CHECK(if_mem_category_used(mem2, IF_MEM_CAT_DOM) == 200);
    CHECK(if_mem_category_used(mem2, IF_MEM_CAT_JS) == 0);
    CHECK(if_mem_tab_used(mem2, 3) == 200);
    CHECK(if_mem_tab_used(mem2, 9) == 0);
    CHECK(if_mem_origin_used(mem2, 4) == 200);
    CHECK(if_mem_origin_used(mem2, 9) == 0);
    if_mem_free(mem2, q2);
    CHECK(if_mem_destroy(mem2) == 0);
}

typedef struct {
    IllcaMem *mem;
    uint32_t remove_id;
    int remover_calls;
    int victim_calls;
    int adder_calls;
    int added_calls;
    int clear_calls;
    int stage1_calls;
    int alloc_before_free_ok;
    int alloc_after_free_ok;
    void *chunk;
} LadderMutCtx;
static size_t ladder_victim_cb(void *ud, int stage, size_t needed) {
    LadderMutCtx *ctx = (LadderMutCtx *)ud; (void)stage; (void)needed;
    ctx->victim_calls++;
    return 0;
}
static size_t ladder_added_cb(void *ud, int stage, size_t needed) {
    LadderMutCtx *ctx = (LadderMutCtx *)ud; (void)stage; (void)needed;
    ctx->added_calls++;
    return 0;
}
static size_t ladder_remover_cb(void *ud, int stage, size_t needed) {
    LadderMutCtx *ctx = (LadderMutCtx *)ud; (void)stage; (void)needed;
    ctx->remover_calls++;
    if (ctx->remove_id) if_mem_remove_degrade(ctx->mem, ctx->remove_id);
    return 0;
}
static size_t ladder_adder_cb(void *ud, int stage, size_t needed) {
    LadderMutCtx *ctx = (LadderMutCtx *)ud; (void)needed;
    ctx->adder_calls++;
    if_mem_add_degrade(ctx->mem, stage, ladder_added_cb, ctx);
    return 0;
}
static size_t ladder_clear_cb(void *ud, int stage, size_t needed) {
    LadderMutCtx *ctx = (LadderMutCtx *)ud; (void)stage; (void)needed;
    ctx->clear_calls++;
    if_mem_clear_degrade(ctx->mem, IF_DEGRADE_IMAGE_DOWNSCALE);
    return 0;
}
static size_t ladder_stage1_cb(void *ud, int stage, size_t needed) {
    LadderMutCtx *ctx = (LadderMutCtx *)ud; (void)stage; (void)needed;
    ctx->stage1_calls++;
    return 0;
}
static size_t ladder_alloc_cb(void *ud, int stage, size_t needed) {
    LadderMutCtx *ctx = (LadderMutCtx *)ud; (void)stage; (void)needed;
    void *p = if_mem_alloc(ctx->mem, 64, 8, 0);
    ctx->alloc_before_free_ok = p != NULL;
    if (p) if_mem_free(ctx->mem, p);
    if (ctx->chunk) {
        if_mem_free(ctx->mem, ctx->chunk);
        ctx->chunk = NULL;
    }
    void *q = if_mem_alloc(ctx->mem, 64, 8, 0);
    ctx->alloc_after_free_ok = q != NULL;
    return 1000;
}

static void test_ladder_mutation_contract(void) {
    IllcaMem *mem = if_mem_new(1000, 0);
    LadderMutCtx ctx; memset(&ctx, 0, sizeof(ctx)); ctx.mem = mem;
    CHECK(if_mem_add_degrade(mem, IF_DEGRADE_DROP_CACHES, ladder_remover_cb, &ctx) != 0);
    ctx.remove_id = if_mem_add_degrade(mem, IF_DEGRADE_DROP_CACHES, ladder_victim_cb, &ctx);
    CHECK(ctx.remove_id != 0);
    CHECK(if_mem_add_degrade(mem, IF_DEGRADE_DROP_CACHES, ladder_adder_cb, &ctx) != 0);
    void *chunk = if_mem_alloc(mem, 900, 8, 0);
    CHECK(chunk != NULL);
    CHECK(if_mem_alloc(mem, 200, 8, 0) == NULL);
    CHECK(if_mem_used(mem) == 900);
    CHECK(ctx.remover_calls == 1);
    CHECK(ctx.victim_calls == 0);
    CHECK(ctx.adder_calls == 1);
    CHECK(ctx.added_calls == 0);
    if_mem_relieve(mem, 1);
    CHECK(ctx.victim_calls == 0);
    CHECK(ctx.added_calls >= 1);
    if_mem_free(mem, chunk);
    if_mem_destroy(mem);

    IllcaMem *mem2 = if_mem_new(0, 0);
    LadderMutCtx ctx2; memset(&ctx2, 0, sizeof(ctx2)); ctx2.mem = mem2;
    CHECK(if_mem_add_degrade(mem2, IF_DEGRADE_DROP_CACHES, ladder_clear_cb, &ctx2) != 0);
    CHECK(if_mem_add_degrade(mem2, IF_DEGRADE_IMAGE_DOWNSCALE, ladder_stage1_cb, &ctx2) != 0);
    if_mem_signal_pressure(mem2, IF_PRESSURE_CAUTION);
    CHECK(ctx2.clear_calls == 1);
    CHECK(ctx2.stage1_calls == 0);
    if_mem_signal_pressure(mem2, IF_PRESSURE_NORMAL);
    if_mem_destroy(mem2);

    IllcaMem *mem3 = if_mem_new(1000, 0);
    LadderMutCtx ctx3; memset(&ctx3, 0, sizeof(ctx3)); ctx3.mem = mem3;
    ctx3.chunk = if_mem_alloc(mem3, 1000, 8, 0);
    CHECK(ctx3.chunk != NULL);
    CHECK(if_mem_add_degrade(mem3, IF_DEGRADE_DROP_CACHES, ladder_alloc_cb, &ctx3) != 0);
    void *big = if_mem_alloc(mem3, 500, 8, 0);
    CHECK(big != NULL);
    CHECK(ctx3.alloc_before_free_ok == 0);
    CHECK(ctx3.alloc_after_free_ok == 1);
    CHECK(if_mem_used(mem3) == 564);
    CHECK(if_mem_degrade_runs(mem3) == 1);
    if_mem_destroy(mem3);

    IllcaMem *mem4 = if_mem_new(0, 0);
    LadderMutCtx ctx4; memset(&ctx4, 0, sizeof(ctx4)); ctx4.mem = mem4;
    for (int i = 0; i < 31; i++) {
        CHECK(if_mem_add_degrade(mem4, IF_DEGRADE_DROP_CACHES, ladder_victim_cb, &ctx4) != 0);
    }
    CHECK(if_mem_register_cache_evictor(mem4, ladder_victim_cb, &ctx4) == 0);
    CHECK(if_mem_degrade_handler_count(mem4, IF_DEGRADE_DROP_CACHES) == 31);
    CHECK(if_mem_degrade_handler_count(mem4, IF_DEGRADE_EMERGENCY) == 0);
    CHECK(if_mem_add_degrade(mem4, IF_DEGRADE_DROP_CACHES, ladder_victim_cb, &ctx4) != 0);
    CHECK(if_mem_add_degrade(mem4, IF_DEGRADE_DROP_CACHES, ladder_victim_cb, &ctx4) == 0);
    CHECK(if_mem_degrade_handler_count(mem4, IF_DEGRADE_DROP_CACHES) == 32);
    if_mem_destroy(mem4);
}

typedef struct { IllcaHash *hash; int visits; } HashMutCtx;
static void hash_mut_iter(const char *key, void *value, void *ud) {
    HashMutCtx *ctx = (HashMutCtx *)ud; (void)value;
    ctx->visits++;
    if (key) if_hash_remove(ctx->hash, key);
}
typedef struct { IllcaPool *pool; uint32_t victim; int visits; } PoolMutCtx;
static void pool_mut_iter(uint32_t handle, void *ptr, void *ud) {
    PoolMutCtx *ctx = (PoolMutCtx *)ud; (void)handle; (void)ptr;
    ctx->visits++;
    if (ctx->victim) {
        if_pool_free(ctx->pool, ctx->victim);
        ctx->victim = 0;
    }
}

static void test_arena_buf_hash_rollback2(void) {
    IllcaArena *arena = if_arena_new(256);
    CHECK(if_arena_alloc(arena, 64, 8) != NULL);
    size_t arena_used = if_arena_bytes_used(arena);
    size_t arena_failed = if_arena_failed_count(arena);
    CHECK(if_arena_alloc(arena, 64, 3) == NULL);
    CHECK(if_arena_alloc(arena, 64, 8192) == NULL);
    CHECK(if_arena_failed_count(arena) == arena_failed + 2);
    CHECK(if_arena_bytes_used(arena) == arena_used);
    if_arena_destroy(arena);

    IllcaMem *mem = if_mem_new(0, 0);
    IllcaArena *accounted = if_arena_new_ex(4096, mem, IF_MEM_CAT_JS, 0, 0);
    CHECK(accounted != NULL);
    size_t impl_used = if_mem_used(mem);
    if_mem_set_global_budget(mem, impl_used + 32);
    CHECK(if_arena_alloc(accounted, 16, 8) == NULL);
    CHECK(if_mem_used(mem) == impl_used);
    CHECK(if_arena_block_count(accounted) == 0);
    if_mem_set_global_budget(mem, 0);
    CHECK(if_arena_alloc(accounted, 16, 8) != NULL);
    if_arena_destroy(accounted);
    CHECK(if_mem_used(mem) == 0);

    IllcaBuf buf;
    if_buf_init(&buf);
    CHECK(strcmp(if_buf_cstr_ex(&buf, mem, IF_MEM_CAT_DOM, 1, 2), "") == 0);
    CHECK(if_mem_used(mem) == buf.cap);
    CHECK(buf.cap == 64);
    CHECK(if_buf_append_str_ex(&buf, mem, IF_MEM_CAT_DOM, 1, 2, "abcd") == 0);
    CHECK(if_buf_append_ex(&buf, mem, IF_MEM_CAT_DOM, 1, 2, buf.data, buf.len) == 0);
    CHECK(buf.len == 8 && strcmp(buf.data, "abcdabcd") == 0);
    for (int i = 0; i < 10; i++) {
        CHECK(if_buf_append_ex(&buf, mem, IF_MEM_CAT_DOM, 1, 2, buf.data, buf.len) == 0);
    }
    CHECK(buf.len == 8192);
    CHECK(memcmp(buf.data, "abcdabcd", 8) == 0);
    CHECK(memcmp(buf.data + buf.len - 8, "abcdabcd", 8) == 0);
    CHECK(if_mem_used(mem) == buf.cap);
    char *buf_ptr = buf.data;
    size_t buf_cap = buf.cap;
    if_mem_set_fail_at(mem, 1);
    char big[20000]; memset(big, 'z', sizeof(big) - 1); big[sizeof(big) - 1] = '\0';
    CHECK(if_buf_append_str_ex(&buf, mem, IF_MEM_CAT_DOM, 1, 2, big) != 0);
    CHECK(buf.data == buf_ptr && buf.cap == buf_cap && buf.len == 8192);
    CHECK(if_mem_used(mem) == buf.cap);
    if_buf_free_ex(&buf, mem);
    CHECK(if_mem_used(mem) == 0);

    IllcaHash *hash = if_hash_new_ex(16, mem, IF_MEM_CAT_CSS, 3, 4);
    CHECK(hash != NULL);
    char key[32];
    for (int i = 0; i < 11; i++) {
        snprintf(key, sizeof(key), "k%d", i);
        CHECK(if_hash_set(hash, key, (void *)(uintptr_t)(i + 1)) == 0);
    }
    CHECK(if_mem_used(mem) == if_hash_capacity_bytes(hash));
    size_t hash_used = if_mem_used(mem);
    if_mem_set_fail_at(mem, 2);
    CHECK(if_hash_set(hash, "k11", (void *)(uintptr_t)12) != 0);
    CHECK(if_mem_used(mem) == hash_used);
    CHECK(if_hash_size(hash) == 11);
    CHECK(if_hash_get(hash, "k0") == (void *)(uintptr_t)1);
    CHECK(if_hash_set(hash, "k11", (void *)(uintptr_t)12) == 0);
    if_mem_set_fail_permille(mem, 1000, 3);
    CHECK(if_hash_set(hash, "k0", (void *)(uintptr_t)99) == 0);
    CHECK(if_hash_get(hash, "k0") == (void *)(uintptr_t)99);
    size_t hash_used2 = if_mem_used(mem);
    CHECK(if_hash_set(hash, "newkey", (void *)(uintptr_t)1) != 0);
    CHECK(if_mem_used(mem) == hash_used2);
    if_mem_set_fail_permille(mem, 0, 0);
    HashMutCtx hctx; hctx.hash = hash; hctx.visits = 0;
    size_t hash_size_before = if_hash_size(hash);
    if_hash_foreach(hash, hash_mut_iter, &hctx);
    CHECK(hctx.visits > 0);
    CHECK(if_hash_size(hash) == hash_size_before - (size_t)hctx.visits);
    CHECK(if_mem_used(mem) == if_hash_capacity_bytes(hash));
    if_hash_destroy(hash);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_mem_destroy(mem) == 0);
}

static void test_pool_intern_style_rollback2(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    IllcaPool *pool = if_pool_new_ex(64, mem, IF_MEM_CAT_CACHE, 1, 1);
    CHECK(pool != NULL);
    uint32_t handles[17];
    for (int i = 0; i < 16; i++) {
        handles[i] = if_pool_alloc(pool);
        CHECK(handles[i] != 0);
        *(long *)if_pool_get(pool, handles[i]) = 1000 + i;
    }
    CHECK(if_mem_used(mem) == if_pool_bytes(pool));
    if_mem_set_fail_at(mem, 2);
    CHECK(if_pool_alloc(pool) == 0);
    CHECK(if_pool_count(pool) == 16);
    CHECK(if_mem_used(mem) == if_pool_bytes(pool));
    CHECK(*(long *)if_pool_get(pool, handles[0]) == 1000);
    CHECK(*(long *)if_pool_get(pool, handles[15]) == 1015);
    handles[16] = if_pool_alloc(pool);
    CHECK(handles[16] != 0);
    CHECK(if_pool_count(pool) == 17);
    CHECK(if_mem_used(mem) == if_pool_bytes(pool));
    PoolMutCtx pctx; pctx.pool = pool; pctx.victim = handles[16]; pctx.visits = 0;
    if_pool_foreach(pool, pool_mut_iter, &pctx);
    CHECK(pctx.visits == 16);
    CHECK(if_pool_count(pool) == 16);
    CHECK(if_pool_get(pool, handles[16]) == NULL);
    if_pool_destroy(pool);
    CHECK(if_mem_used(mem) == 0);

    IllcaIntern *intern = if_intern_new_ex(mem, IF_MEM_CAT_CACHE, 1, 1);
    CHECK(intern != NULL);
    char name[32];
    for (int i = 0; i < 44; i++) {
        snprintf(name, sizeof(name), "prop-%d", i);
        CHECK(if_intern(intern, name) != NULL);
    }
    CHECK(if_mem_used(mem) == if_intern_capacity_bytes(intern));
    size_t intern_used = if_mem_used(mem);
    if_mem_set_fail_at(mem, 1);
    CHECK(if_intern(intern, "prop-44") == NULL);
    CHECK(if_mem_used(mem) == intern_used);
    CHECK(if_intern_count(intern) == 44);
    for (int i = 44; i < 64; i++) {
        snprintf(name, sizeof(name), "prop-%d", i);
        if_mem_set_fail_at(mem, 2);
        CHECK(if_intern(intern, name) != NULL);
    }
    CHECK(if_intern_count(intern) == 64);
    CHECK(if_mem_used(mem) == if_intern_capacity_bytes(intern));
    size_t intern_used2 = if_mem_used(mem);
    if_mem_set_fail_at(mem, 2);
    CHECK(if_intern(intern, "prop-64") == NULL);
    CHECK(if_mem_used(mem) == intern_used2);
    CHECK(if_intern_count(intern) == 64);
    CHECK(if_intern_lookup_n(intern, "prop-64", 7) == NULL);
    CHECK(if_intern(intern, "prop-64") != NULL);
    CHECK(if_intern_count(intern) == 65);
    if_mem_set_fail_permille(mem, 1000, 5);
    const char *hit = if_intern_lookup_n(intern, "prop-0", 6);
    CHECK(hit != NULL);
    CHECK(if_intern(intern, "prop-0") == hit);
    if_mem_set_fail_permille(mem, 0, 0);
    uint32_t id_before_clear = if_intern_id_of_n(intern, "prop-0", 6);
    CHECK(if_intern_clear(intern) > 0);
    CHECK(if_intern_count(intern) == 0);
    CHECK(if_intern_lookup_n(intern, "prop-0", 6) == NULL);
    uint32_t id_after = 0;
    CHECK(if_intern_with_id(intern, "prop-0", 6, &id_after) != NULL);
    CHECK(id_after > id_before_clear);
    if_intern_destroy(intern);
    CHECK(if_mem_used(mem) == 0);

    IllcaStyleCache *cache = if_style_cache_new_ex(mem, IF_MEM_CAT_CSS, 1, 1);
    CHECK(cache != NULL);
    unsigned char style[48]; memset(style, 0x44, sizeof(style));
    const void *entry = if_style_intern(cache, style, sizeof(style));
    CHECK(entry != NULL);
    if_mem_set_fail_permille(mem, 1000, 9);
    CHECK(if_style_intern(cache, style, sizeof(style)) == entry);
    CHECK(if_style_refcount(cache, entry) == 2);
    unsigned char other[48]; memset(other, 0x55, sizeof(other));
    size_t style_used = if_mem_used(mem);
    CHECK(if_style_intern(cache, other, sizeof(other)) == NULL);
    CHECK(if_mem_used(mem) == style_used);
    CHECK(if_style_cache_count(cache) == 1);
    if_mem_set_fail_permille(mem, 0, 0);
    CHECK(if_style_release(cache, entry));
    CHECK(if_style_cache_degrade_cb(cache, 0, 0) == 0);
    CHECK(if_style_cache_count(cache) == 0);
    CHECK(if_style_refcount(cache, entry) == 1);
    CHECK(memcmp(entry, style, sizeof(style)) == 0);
    CHECK(if_mem_used(mem) == if_style_cache_capacity_bytes(cache));
    const void *entry2 = if_style_intern(cache, style, sizeof(style));
    CHECK(entry2 != NULL && entry2 != entry);
    CHECK(if_style_cache_count(cache) == 1);
    CHECK(if_mem_used(mem) == if_style_cache_capacity_bytes(cache));
    CHECK(if_style_release(cache, entry));
    CHECK(if_mem_used(mem) == if_style_cache_capacity_bytes(cache));
    CHECK(if_style_release(cache, entry2));
    CHECK(if_style_cache_clear(cache) > 0);
    CHECK(if_mem_used(mem) == if_style_cache_capacity_bytes(cache));
    if_style_cache_destroy(cache);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_mem_destroy(mem) == 0);
}

static void test_sso_boundaries2(void) {
    IllcaSso s;
    if_sso_init(&s);
    const char embedded[3] = {'a', '\0', 'b'};
    CHECK(if_sso_set(&s, embedded, 3) == 0);
    CHECK(if_sso_is_small(&s));
    CHECK(if_sso_len(&s) == 3);
    CHECK(if_sso_cstr(&s)[0] == 'a');
    CHECK(if_sso_cstr(&s)[2] == 'b');
    IllcaSso t;
    if_sso_init(&t);
    CHECK(if_sso_copy(&t, &s) == 0);
    CHECK(if_sso_eq(&s, &t));
    CHECK(if_sso_hash(&s) == if_sso_hash(&t));
    CHECK(if_sso_set_cstr(&s, "1234567890123456789012") == 0);
    CHECK(if_sso_len(&s) == 22 && if_sso_is_small(&s));
    if_sso_free(&s);
    if_sso_free(&t);

    IllcaMem *mem = if_mem_new(100, 0);
    char sixty[61]; memset(sixty, 'a', 60); sixty[60] = '\0';
    char sixty_b[61]; memset(sixty_b, 'b', 60); sixty_b[60] = '\0';
    if_sso_init(&s);
    CHECK(if_sso_set_cstr_ex(&s, mem, IF_MEM_CAT_JS, 1, 1, sixty) == 0);
    CHECK(if_mem_used(mem) == 61);
    CHECK(if_sso_set_cstr_ex(&s, mem, IF_MEM_CAT_JS, 1, 1, sixty_b) == 0);
    CHECK(if_mem_used(mem) == 61);
    CHECK(if_sso_cstr(&s)[0] == 'b');
    char thirty[31]; memset(thirty, 'c', 30); thirty[30] = '\0';
    CHECK(if_sso_append_ex(&s, mem, IF_MEM_CAT_JS, 1, 1, thirty, 30) == 0);
    CHECK(if_sso_len(&s) == 90);
    CHECK(if_mem_used(mem) == 91);
    char twenty[21]; memset(twenty, 'd', 20); twenty[20] = '\0';
    CHECK(if_sso_append_ex(&s, mem, IF_MEM_CAT_JS, 1, 1, twenty, 20) != 0);
    CHECK(if_sso_len(&s) == 90);
    CHECK(if_mem_used(mem) == 91);
    CHECK(if_sso_set_cstr(&s, sixty) == 0);
    CHECK(if_mem_used(mem) == 0);
    CHECK(!if_sso_is_accounted(&s));
    CHECK(if_sso_heap_bytes(&s) == 61);
    if_sso_free(&s);
    CHECK(if_mem_destroy(mem) == 0);

    IllcaMem *mem2 = if_mem_new(0, 0);
    if_sso_init(&s);
    CHECK(if_sso_set_cstr_ex(&s, mem2, IF_MEM_CAT_JS, 0, 0, thirty) == 0);
    CHECK(if_sso_append_ex(&s, mem2, IF_MEM_CAT_JS, 0, 0, if_sso_cstr(&s), if_sso_len(&s)) == 0);
    CHECK(if_sso_len(&s) == 60);
    CHECK(if_mem_used(mem2) == 61);
    size_t accounted = if_sso_accounted_bytes(&s);
    CHECK(if_mem_destroy(mem2) == accounted);
    if_sso_free(&s);
    CHECK(if_sso_len(&s) == 0);
}

static void test_gc_rollback2(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    IllcaGc *probe = if_gc_new_ex(4096, mem, IF_MEM_CAT_JS, 1, 1);
    CHECK(probe != NULL);
    size_t probe_bytes = if_gc_accounted_bytes(probe);
    CHECK(if_mem_used(mem) == probe_bytes);
    if_gc_destroy(probe);
    CHECK(if_mem_used(mem) == 0);
    size_t heap_struct = probe_bytes - 8192;
    if_mem_set_global_budget(mem, heap_struct + 4096);
    CHECK(if_gc_new_ex(4096, mem, IF_MEM_CAT_JS, 1, 1) == NULL);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_mem_live_count(mem) == 0);
    if_mem_set_global_budget(mem, heap_struct + 8192);
    IllcaGc *gc = if_gc_new_ex(4096, mem, IF_MEM_CAT_JS, 1, 1);
    CHECK(gc != NULL);
    CHECK(if_mem_used(mem) == if_gc_accounted_bytes(gc));
    if_mem_set_global_budget(mem, 0);

    void *roots[20];
    for (int i = 0; i < 20; i++) roots[i] = NULL;
    IllcaGcObject *root = if_gc_alloc(gc, 1, 1, 42);
    CHECK(root != NULL);
    roots[0] = root;
    CHECK(if_gc_root_add(gc, (IllcaGcObject **)&roots[0]) == 0);
    for (int i = 1; i < 16; i++) {
        CHECK(if_gc_root_add(gc, (IllcaGcObject **)&roots[i]) == 0);
    }
    CHECK(if_gc_root_count(gc) == 16);
    if_gc_set_fail_at(gc, 1);
    CHECK(if_gc_root_add(gc, (IllcaGcObject **)&roots[16]) != 0);
    CHECK(if_gc_root_count(gc) == 16);
    CHECK(if_gc_root_add(gc, (IllcaGcObject **)&roots[16]) == 0);
    CHECK(if_gc_root_count(gc) == 17);
    CHECK(if_mem_used(mem) == if_gc_accounted_bytes(gc));

    IllcaGcObject *old_obj = if_gc_alloc(gc, 1, 600, 100);
    CHECK(old_obj != NULL);
    CHECK(if_gc_generation(old_obj) == 1);
    IllcaGcObject *young = if_gc_alloc_leaf(gc, 101);
    CHECK(young != NULL);
    if_gc_set_fail_at(gc, 1);
    CHECK(if_gc_set_slot(gc, old_obj, 0, young) != 0);
    CHECK(if_gc_get_slot(gc, old_obj, 0) == NULL);
    CHECK(if_gc_set_slot(gc, old_obj, 0, young) == 0);
    CHECK(if_gc_get_slot(gc, old_obj, 0) == young);
    young = NULL;
    CHECK(if_gc_collect_minor(gc) == 0);
    IllcaGcObject *kept = if_gc_get_slot(gc, old_obj, 0);
    CHECK(kept != NULL && if_gc_payload(kept) == 101);
    CHECK(if_gc_payload(root) == 42);

    size_t used_before_weak = if_mem_used(mem);
    if_gc_set_fail_at(gc, 1);
    CHECK(if_gc_weak_new(gc, root) == NULL);
    CHECK(if_mem_used(mem) == used_before_weak);
    IllcaGcWeak *weak = if_gc_weak_new(gc, root);
    CHECK(weak != NULL);
    CHECK(if_mem_used(mem) == if_gc_accounted_bytes(gc));
    if_gc_weak_free(weak);

    FinCtx fin; memset(&fin, 0, sizeof(fin));
    if_gc_set_fail_at(gc, 1);
    CHECK(if_gc_set_finalizer(gc, root, fin_cb, &fin) != 0);
    CHECK(if_gc_finalizer_count(gc) == 0);
    CHECK(if_gc_set_finalizer(gc, root, fin_cb, &fin) == 0);
    CHECK(if_gc_finalizer_count(gc) == 1);
    if_gc_set_fail_permille(gc, 1000, 11);
    CHECK(if_gc_set_finalizer(gc, root, fin_cb, &fin) == 0);
    CHECK(if_gc_set_finalizer(gc, root, NULL, NULL) == 0);
    CHECK(if_gc_finalizer_count(gc) == 0);
    if_gc_set_fail_permille(gc, 0, 0);
    if_gc_destroy(gc);
    CHECK(if_mem_used(mem) == 0);
    if_mem_destroy(mem);

    IllcaGc *gc2 = if_gc_new(4096);
    if_gc_set_promotion_age(gc2, 1);
    IllcaGcObject *root2 = if_gc_alloc(gc2, 1, 1, 777);
    CHECK(root2 != NULL);
    CHECK(if_gc_root_add(gc2, &root2) == 0);
    IllcaGcObject *chain = NULL;
    for (int i = 0; i < 50; i++) {
        IllcaGcObject *node = if_gc_alloc(gc2, 2, 1, i);
        CHECK(node != NULL);
        if (chain) CHECK(if_gc_set_slot(gc2, node, 0, chain) == 0);
        chain = node;
    }
    CHECK(if_gc_set_slot(gc2, root2, 0, chain) == 0);
    chain = NULL;
    CHECK(if_gc_collect_minor(gc2) == 0);
    CHECK(if_gc_old_count(gc2) >= 50);
    if_gc_set_fail_permille(gc2, 1000, 13);
    CHECK(if_gc_collect_major(gc2) == 0);
    if_gc_set_fail_permille(gc2, 0, 0);
    CHECK(if_gc_payload(root2) == 777);
    IllcaGcObject *head = if_gc_get_slot(gc2, root2, 0);
    CHECK(head != NULL && if_gc_payload(head) == 49);
    int depth = 0;
    IllcaGcObject *cur = head;
    while (cur) {
        depth++;
        cur = if_gc_get_slot(gc2, cur, 0);
    }
    CHECK(depth == 50);
    if_gc_destroy(gc2);

    IllcaMem *mem3 = if_mem_new(0, 0);
    IllcaGc *gc3 = if_gc_new_ex(4096, mem3, IF_MEM_CAT_JS, 1, 1);
    CHECK(gc3 != NULL);
    if_gc_set_promotion_age(gc3, 1);
    IllcaGcObject *root3 = if_gc_alloc(gc3, 1, 1, 555);
    CHECK(root3 != NULL);
    CHECK(if_gc_root_add(gc3, &root3) == 0);
    IllcaGcObject *chain3 = NULL;
    for (int i = 0; i < 30; i++) {
        IllcaGcObject *node = if_gc_alloc(gc3, 2, 1, i);
        CHECK(node != NULL);
        if (chain3) CHECK(if_gc_set_slot(gc3, node, 0, chain3) == 0);
        chain3 = node;
    }
    CHECK(if_gc_set_slot(gc3, root3, 0, chain3) == 0);
    chain3 = NULL;
    CHECK(if_gc_collect_minor(gc3) == 0);
    CHECK(if_gc_set_slot(gc3, root3, 0, NULL) == 0);
    size_t gc_used_before = if_mem_used(mem3);
    size_t freed = if_gc_relieve(gc3, 3);
    size_t gc_used_after = if_mem_used(mem3);
    CHECK(gc_used_after < gc_used_before);
    CHECK(freed == gc_used_before - gc_used_after);
    CHECK(if_gc_payload(root3) == 555);
    CHECK(if_mem_used(mem3) == if_gc_accounted_bytes(gc3));
    for (int i = 0; i < 40; i++) {
        CHECK(if_gc_alloc_leaf(gc3, i) != NULL);
    }
    size_t minor_before = if_mem_used(mem3);
    size_t minor_freed = if_gc_relieve(gc3, 1);
    size_t minor_after = if_mem_used(mem3);
    CHECK(minor_freed == (minor_before > minor_after ? minor_before - minor_after : 0));
    CHECK(if_gc_payload(root3) == 555);
    if_gc_destroy(gc3);
    CHECK(if_mem_used(mem3) == 0);
    if_mem_destroy(mem3);
}


static void test_buf_appendf_ex(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    IllcaBuf buf;
    if_buf_init(&buf);
    CHECK(if_buf_appendf_ex(&buf, mem, IF_MEM_CAT_DOM, 3, 4, "%s=%d", "answer", 42) == 0);
    CHECK(strcmp(buf.data, "answer=42") == 0);
    CHECK(buf.len == 9);
    CHECK(if_mem_used(mem) == buf.cap);
    CHECK(if_mem_category_used(mem, IF_MEM_CAT_DOM) == buf.cap);
    CHECK(if_mem_tab_used(mem, 3) == buf.cap);
    CHECK(if_mem_origin_used(mem, 4) == buf.cap);
    CHECK(if_buf_append_sv_ex(&buf, mem, IF_MEM_CAT_DOM, 3, 4, if_sv(";sv")) == 0);
    CHECK(strcmp(buf.data, "answer=42;sv") == 0);
    if_mem_set_fail_permille(mem, 1000, 17);
    CHECK(if_buf_appendf_ex(&buf, mem, IF_MEM_CAT_DOM, 3, 4, "-%d", 7) == 0);
    CHECK(strcmp(buf.data, "answer=42;sv-7") == 0);
    size_t used_before = if_mem_used(mem);
    size_t cap_before = buf.cap;
    size_t len_before = buf.len;
    CHECK(if_buf_appendf_ex(&buf, mem, IF_MEM_CAT_DOM, 3, 4, "%4096d", 1) != 0);
    CHECK(buf.len == len_before && buf.cap == cap_before);
    CHECK(strcmp(buf.data, "answer=42;sv-7") == 0);
    CHECK(if_mem_used(mem) == used_before);
    if_mem_set_fail_permille(mem, 0, 0);
    CHECK(if_buf_appendf_ex(&buf, mem, IF_MEM_CAT_DOM, 3, 4, "%4096d", 1) == 0);
    CHECK(buf.len == len_before + 4096);
    CHECK(buf.data[buf.len - 1] == '1');
    CHECK(if_mem_used(mem) == buf.cap);
    if_buf_free_ex(&buf, mem);
    CHECK(if_mem_used(mem) == 0);

    if_buf_init(&buf);
    CHECK(if_buf_append_str_ex(&buf, mem, IF_MEM_CAT_JS, 1, 1, "abc") == 0);
    CHECK(if_buf_appendf_ex(&buf, mem, IF_MEM_CAT_JS, 1, 1, "%s-%s", buf.data, buf.data) == 0);
    CHECK(strcmp(buf.data, "abcabc-abc") == 0);
    CHECK(if_mem_used(mem) == buf.cap);
    if_buf_free_ex(&buf, mem);
    if_buf_init(&buf);
    CHECK(if_buf_append_str_ex(&buf, mem, IF_MEM_CAT_JS, 1, 1, "%d!") == 0);
    CHECK(if_buf_appendf_ex(&buf, mem, IF_MEM_CAT_JS, 1, 1, buf.data, 42) == 0);
    CHECK(strcmp(buf.data, "%d!42!") == 0);
    if_buf_free_ex(&buf, mem);
    CHECK(if_mem_used(mem) == 0);

    if_buf_init(&buf);
    CHECK(if_buf_append_str_ex(&buf, mem, IF_MEM_CAT_DOM, 2, 2, "seed") == 0);
    used_before = if_mem_used(mem);
    cap_before = buf.cap;
    if_mem_set_fail_at(mem, 1);
    CHECK(if_buf_appendf_ex(&buf, mem, IF_MEM_CAT_DOM, 2, 2, "%2000d", 9) != 0);
    CHECK(buf.len == 4 && buf.cap == cap_before && strcmp(buf.data, "seed") == 0);
    CHECK(if_mem_used(mem) == used_before);
    if_mem_set_fail_at(mem, 2);
    CHECK(if_buf_appendf_ex(&buf, mem, IF_MEM_CAT_DOM, 2, 2, "%2000d", 9) != 0);
    CHECK(buf.len == 4 && buf.cap == cap_before && strcmp(buf.data, "seed") == 0);
    CHECK(if_mem_used(mem) == used_before);
    CHECK(if_buf_appendf_ex(&buf, mem, IF_MEM_CAT_DOM, 2, 2, "%2000d", 9) == 0);
    CHECK(buf.len == 2004 && buf.data[buf.len - 1] == '9');
    CHECK(if_mem_used(mem) == buf.cap);
    if_buf_free_ex(&buf, mem);
    CHECK(if_mem_used(mem) == 0);

    if_buf_init(&buf);
    CHECK(if_buf_reserve_ex(&buf, mem, IF_MEM_CAT_CACHE, 5, 6, 1000) == 0);
    CHECK(buf.len == 0 && buf.cap >= 1001);
    CHECK(if_mem_used(mem) == buf.cap);
    used_before = if_mem_used(mem);
    cap_before = buf.cap;
    if_mem_set_fail_at(mem, 1);
    CHECK(if_buf_reserve_ex(&buf, mem, IF_MEM_CAT_CACHE, 5, 6, 100000) != 0);
    CHECK(buf.cap == cap_before && if_mem_used(mem) == used_before);
    if_buf_free_ex(&buf, mem);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_mem_destroy(mem) == 0);

    if_buf_init(&buf);
    CHECK(if_buf_append_str(&buf, "plain") == 0);
    CHECK(if_buf_appendf(&buf, "-%s-%d", buf.data, 3) == 0);
    CHECK(strcmp(buf.data, "plain-plain-3") == 0);
    CHECK(if_buf_appendf_ex(&buf, NULL, 0, 0, 0, "%2000d", 5) == 0);
    CHECK(buf.len == 13 + 2000 && buf.data[buf.len - 1] == '5');
    if_buf_free(&buf);
    if_buf_init(&buf);
    CHECK(if_buf_reserve(&buf, 128) == 0);
    CHECK(buf.cap >= 129 && buf.len == 0);
    if_buf_free(&buf);
}

static void test_output_buf_ex_rollback(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    IllcaArena *arena = if_arena_new_ex(1024, mem, IF_MEM_CAT_JS, 8, 8);
    CHECK(arena != NULL);
    char long_str[201];
    memset(long_str, 'x', 200);
    long_str[200] = '\0';
    char json_text[320];
    snprintf(json_text, sizeof(json_text), "{\"name\":\"%s\",\"n\":42,\"f\":1.5,\"ok\":true,\"esc\":\"a\\nb\\u0001\"}", long_str);
    IllcaJson *value = NULL;
    char err[128];
    CHECK(if_json_parse(arena, json_text, strlen(json_text), &value, err, sizeof(err)) == 0);
    CHECK(value != NULL);
    IllcaBuf out;
    if_buf_init(&out);
    CHECK(if_buf_append_str_ex(&out, mem, IF_MEM_CAT_DOM, 1, 2, "prefix:") == 0);
    size_t used_before = if_mem_used(mem);
    CHECK(used_before == if_arena_accounted_bytes(arena) + out.cap);
    if_mem_set_fail_permille(mem, 1000, 23);
    CHECK(if_json_stringify_ex(value, &out, mem, IF_MEM_CAT_DOM, 1, 2) != 0);
    CHECK(out.len == 7 && strcmp(out.data, "prefix:") == 0);
    CHECK(if_mem_used(mem) == used_before);
    if_mem_set_fail_permille(mem, 0, 0);
    CHECK(if_json_stringify_ex(value, &out, mem, IF_MEM_CAT_DOM, 1, 2) == 0);
    CHECK(strncmp(out.data, "prefix:{\"name\":\"xxx", 20) == 0);
    CHECK(strstr(out.data, "\"n\":42") != NULL);
    CHECK(strstr(out.data, "\"f\":1.5") != NULL);
    CHECK(strstr(out.data, "\"ok\":true") != NULL);
    CHECK(strstr(out.data, "a\\nb\\u0001") != NULL);
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena) + out.cap);
    if_buf_free_ex(&out, mem);

    IllcaJson bad_items[2];
    IllcaJson *bad_ptrs[2];
    memset(bad_items, 0, sizeof(bad_items));
    bad_items[0].type = IF_JSON_NUM;
    bad_items[0].number = 1;
    bad_items[1].type = IF_JSON_NUM;
    bad_items[1].number = INFINITY;
    bad_ptrs[0] = &bad_items[0];
    bad_ptrs[1] = &bad_items[1];
    IllcaJson bad_array;
    memset(&bad_array, 0, sizeof(bad_array));
    bad_array.type = IF_JSON_ARRAY;
    bad_array.items = bad_ptrs;
    bad_array.len = 2;
    if_buf_init(&out);
    CHECK(if_buf_append_str_ex(&out, mem, IF_MEM_CAT_DOM, 1, 2, "keep") == 0);
    used_before = if_mem_used(mem);
    CHECK(if_json_stringify_ex(&bad_array, &out, mem, IF_MEM_CAT_DOM, 1, 2) != 0);
    CHECK(out.len == 4 && strcmp(out.data, "keep") == 0);
    CHECK(if_mem_used(mem) == used_before);
    CHECK(if_json_stringify(&bad_array, &out) != 0);
    CHECK(out.len == 4 && strcmp(out.data, "keep") == 0);
    if_buf_free_ex(&out, mem);

    IllcaUrl url;
    CHECK(if_url_parse(arena, "https://user:pass@[::1]:8443/path?q=1#frag", &url) == 0);
    if_buf_init(&out);
    CHECK(if_buf_append_str_ex(&out, mem, IF_MEM_CAT_DOM, 1, 2, "u=") == 0);
    CHECK(if_url_serialize_ex(&url, &out, mem, IF_MEM_CAT_DOM, 1, 2) == 0);
    CHECK(strcmp(out.data, "u=https://user:pass@[::1]:8443/path?q=1#frag") == 0);
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena) + out.cap);
    if_buf_free_ex(&out, mem);
    char long_path[301];
    memset(long_path, 'p', 300);
    long_path[300] = '\0';
    IllcaUrl long_url;
    memset(&long_url, 0, sizeof(long_url));
    long_url.scheme = "https";
    long_url.host = "example.com";
    long_url.port = 8443;
    long_url.path = long_path;
    long_url.has_authority = true;
    if_buf_init(&out);
    CHECK(if_buf_append_str_ex(&out, mem, IF_MEM_CAT_DOM, 1, 2, "keep") == 0);
    used_before = if_mem_used(mem);
    if_mem_set_fail_permille(mem, 1000, 29);
    CHECK(if_url_serialize_ex(&long_url, &out, mem, IF_MEM_CAT_DOM, 1, 2) != 0);
    CHECK(out.len == 4 && strcmp(out.data, "keep") == 0);
    CHECK(if_mem_used(mem) == used_before);
    if_mem_set_fail_permille(mem, 0, 0);
    CHECK(if_url_serialize_ex(&long_url, &out, mem, IF_MEM_CAT_DOM, 1, 2) == 0);
    CHECK(out.len == 4 + strlen("https://example.com:8443") + 300);
    if_buf_free_ex(&out, mem);

    char *resolved = NULL;
    size_t arena_accounted_before = if_arena_accounted_bytes(arena);
    CHECK(if_url_resolve(arena, "https://example.com/a/b/c", "../d?x=1", &resolved) == 0);
    CHECK(resolved != NULL && strcmp(resolved, "https://example.com/a/d?x=1") == 0);
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    CHECK(if_arena_accounted_bytes(arena) >= arena_accounted_before);
    char *origin = NULL;
    CHECK(if_url_origin(arena, "https://example.com:8443/path", &origin) == 0);
    CHECK(origin != NULL && strcmp(origin, "https://example.com:8443") == 0);
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    if_arena_destroy(arena);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_url_same_origin_ex("https://example.com/a", "https://example.com/b", mem, IF_MEM_CAT_DOM, 1, 2));
    CHECK(!if_url_same_origin_ex("https://example.com/a", "http://example.com/a", mem, IF_MEM_CAT_DOM, 1, 2));
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_url_same_origin("https://example.com/a", "https://example.com:443/b"));

    if_buf_init(&out);
    CHECK(if_percent_encode_ex((const uint8_t *)"a b/c", 5, true, &out, mem, IF_MEM_CAT_DOM, 1, 2) == 0);
    CHECK(strcmp(out.data, "a%20b%2Fc") == 0);
    CHECK(if_mem_used(mem) == out.cap);
    if_buf_free_ex(&out, mem);
    if_buf_init(&out);
    CHECK(if_buf_append_str_ex(&out, mem, IF_MEM_CAT_DOM, 1, 2, "x y") == 0);
    CHECK(if_percent_encode_ex((const uint8_t *)out.data, out.len, true, &out, mem, IF_MEM_CAT_DOM, 1, 2) == 0);
    CHECK(strcmp(out.data, "x yx%20y") == 0);
    CHECK(if_mem_used(mem) == out.cap);
    if_buf_free_ex(&out, mem);
    if_buf_init(&out);
    CHECK(if_percent_decode_ex((const uint8_t *)"a%20b+c", 7, true, &out, mem, IF_MEM_CAT_DOM, 1, 2) == 0);
    CHECK(strcmp(out.data, "a b c") == 0);
    if_buf_free_ex(&out, mem);
    if_buf_init(&out);
    CHECK(if_base64_encode_ex((const uint8_t *)"hello?", 6, false, true, &out, mem, IF_MEM_CAT_DOM, 1, 2) == 0);
    CHECK(strcmp(out.data, "aGVsbG8/") == 0);
    CHECK(if_mem_used(mem) == out.cap);
    if_buf_free_ex(&out, mem);
    if_buf_init(&out);
    CHECK(if_buf_append_str_ex(&out, mem, IF_MEM_CAT_DOM, 1, 2, "keep") == 0);
    used_before = if_mem_used(mem);
    CHECK(if_base64_decode_ex((const uint8_t *)"aGVs!bG8=", 9, &out, mem, IF_MEM_CAT_DOM, 1, 2) != 0);
    CHECK(out.len == 4 && strcmp(out.data, "keep") == 0);
    CHECK(if_mem_used(mem) == used_before);
    CHECK(if_base64_decode_ex((const uint8_t *)"aGVsbG8/", 8, &out, mem, IF_MEM_CAT_DOM, 1, 2) == 0);
    CHECK(strcmp(out.data, "keephello?") == 0);
    if_buf_free_ex(&out, mem);
    CHECK(if_mem_used(mem) == 0);

    if_buf_init(&out);
    CHECK(if_buf_append_str_ex(&out, mem, IF_MEM_CAT_DOM, 1, 2, "keep") == 0);
    used_before = if_mem_used(mem);
    char big_input[401];
    memset(big_input, ' ', 400);
    big_input[400] = '\0';
    if_mem_set_fail_permille(mem, 1000, 31);
    CHECK(if_percent_encode_ex((const uint8_t *)big_input, 400, true, &out, mem, IF_MEM_CAT_DOM, 1, 2) != 0);
    CHECK(out.len == 4 && strcmp(out.data, "keep") == 0);
    CHECK(if_mem_used(mem) == used_before);
    if_mem_set_fail_permille(mem, 0, 0);
    if_buf_free_ex(&out, mem);
    CHECK(if_mem_destroy(mem) == 0);
}

static void test_arena_sso_reporting(void) {
    IllcaMem *mem = if_mem_new(0, 0);
    size_t overhead_before = if_mem_overhead_bytes(mem);
    IllcaArena *arena = if_arena_new_ex(4096, mem, IF_MEM_CAT_JS, 7, 7);
    CHECK(arena != NULL);
    CHECK(if_arena_bytes_unused(arena) == 0);
    CHECK(if_arena_impl_bytes(arena) > 0);
    CHECK(if_arena_block_overhead_bytes(arena) == 0);
    CHECK(if_arena_overhead_bytes(arena) == if_arena_impl_bytes(arena));
    CHECK(if_arena_accounted_bytes(arena) == if_arena_overhead_bytes(arena));
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    void *a = if_arena_alloc(arena, 100, 16);
    CHECK(a != NULL);
    CHECK(if_arena_bytes_reserved(arena) == 4096);
    CHECK(if_arena_bytes_used(arena) == 100);
    CHECK(if_arena_bytes_unused(arena) == 3996);
    CHECK(if_arena_bytes_used(arena) + if_arena_bytes_unused(arena) == if_arena_bytes_reserved(arena));
    CHECK(if_arena_block_overhead_bytes(arena) > 0);
    CHECK(if_arena_overhead_bytes(arena) == if_arena_impl_bytes(arena) + if_arena_block_overhead_bytes(arena));
    CHECK(if_arena_accounted_bytes(arena) == if_arena_bytes_reserved(arena) + if_arena_overhead_bytes(arena));
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    size_t overhead_delta = if_mem_overhead_bytes(mem) - overhead_before;
    CHECK(overhead_delta < if_arena_bytes_unused(arena));
    void *b = if_arena_alloc(arena, 5000, 16);
    CHECK(b != NULL);
    CHECK(if_arena_block_count(arena) == 2);
    CHECK(if_arena_bytes_used(arena) + if_arena_bytes_unused(arena) == if_arena_bytes_reserved(arena));
    CHECK(if_arena_accounted_bytes(arena) == if_arena_bytes_reserved(arena) + if_arena_overhead_bytes(arena));
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    if_arena_reset(arena);
    CHECK(if_arena_bytes_unused(arena) == 0);
    CHECK(if_arena_block_overhead_bytes(arena) == 0);
    CHECK(if_arena_accounted_bytes(arena) == if_arena_impl_bytes(arena));
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(arena));
    if_arena_destroy(arena);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_arena_bytes_unused(NULL) == 0);
    CHECK(if_arena_overhead_bytes(NULL) == 0);

    IllcaArena *attached = if_arena_new(256);
    CHECK(attached != NULL);
    CHECK(if_arena_attach_mem(attached, mem, IF_MEM_CAT_DOM, 1, 1) == 0);
    CHECK(if_arena_alloc(attached, 64, 8) != NULL);
    CHECK(if_arena_accounted_bytes(attached) == if_arena_bytes_reserved(attached) + if_arena_block_overhead_bytes(attached));
    CHECK(if_arena_overhead_bytes(attached) == if_arena_impl_bytes(attached) + if_arena_block_overhead_bytes(attached));
    CHECK(if_mem_used(mem) == if_arena_accounted_bytes(attached));
    if_arena_destroy(attached);
    CHECK(if_mem_used(mem) == 0);

    CHECK(if_sso_inline_bytes() == sizeof(IllcaSso));
    CHECK(if_sso_inline_bytes() == 24);
    CHECK(if_sso_small_capacity() == 22);
    IllcaSso sso;
    if_sso_init(&sso);
    CHECK(if_sso_small_payload_bytes(&sso) == 1);
    CHECK(if_sso_set_cstr_ex(&sso, mem, IF_MEM_CAT_JS, 2, 2, "short") == 0);
    CHECK(if_sso_is_small(&sso));
    CHECK(if_sso_small_payload_bytes(&sso) == 6);
    CHECK(if_sso_small_payload_bytes(&sso) <= if_sso_inline_bytes());
    CHECK(if_sso_accounted_bytes(&sso) == 0);
    CHECK(if_sso_heap_bytes(&sso) == 0);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_sso_set_cstr_ex(&sso, mem, IF_MEM_CAT_JS, 2, 2, "123456789012345678901234567890") == 0);
    CHECK(!if_sso_is_small(&sso));
    CHECK(if_sso_small_payload_bytes(&sso) == 0);
    CHECK(if_sso_accounted_bytes(&sso) == 31);
    CHECK(if_mem_used(mem) == 31);
    CHECK(if_mem_sso_registry_bytes() > 0);
    CHECK(if_mem_sso_registry_bytes() % sizeof(void *) == 0);
    if_sso_free(&sso);
    CHECK(if_mem_used(mem) == 0);
    CHECK(if_sso_small_payload_bytes(NULL) == 0);
    CHECK(if_mem_destroy(mem) == 0);
}

int main(void) {
    test_accounting();
    test_budgets_pressure();
    test_degrade_ladder();
    test_oom_injection();
    test_reserve();
    test_pool();
    test_intern_style();
    test_sso();
    test_value();
    test_gc_basic();
    test_gc_promotion_old();
    test_gc_incremental();
    test_gc_pressure_alloc();
    test_arena_accounting();
    test_arena_injection();
    test_sso_accounting();
    test_buf_hash_json_accounting();
    test_degrade_multi();
    test_evictors_accounting();
    test_gc_injection_graph();
    test_oom_sweep_rollback();
    test_pressure_overhead_boundaries();
    test_realloc_credit_boundaries();
    test_ladder_mutation_contract();
    test_arena_buf_hash_rollback2();
    test_pool_intern_style_rollback2();
    test_sso_boundaries2();
    test_gc_rollback2();
    test_buf_appendf_ex();
    test_output_buf_ex_rollback();
    test_arena_sso_reporting();
    printf("test_memory: %d checks, %d failures\n", checks, failures);
    return failures == 0 ? 0 : 1;
}
