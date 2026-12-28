#include "if_wasm.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static int checks = 0;
static int failures = 0;
#define CHECK(cond) do { checks++; if (!(cond)) { failures++; printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } } while (0)
typedef struct { uint8_t *data; size_t len; size_t cap; } Buf;
static void b_put(Buf *b, uint8_t x) {
    if (b->len == b->cap) {
        b->cap = b->cap ? b->cap * 2 : 128;
        b->data = realloc(b->data, b->cap);
    }
    b->data[b->len++] = x;
}
static void b_bytes(Buf *b, const uint8_t *p, size_t n) { for (size_t i = 0; i < n; i++) b_put(b, p[i]); }
static void b_uleb(Buf *b, uint64_t v) {
    do { uint8_t x = v & 0x7f; v >>= 7; if (v) x |= 0x80; b_put(b, x); } while (v);
}
static void b_sleb(Buf *b, int64_t v) {
    for (;;) {
        uint8_t x = v & 0x7f;
        v >>= 7;
        if ((v == 0 && !(x & 0x40)) || (v == -1 && (x & 0x40))) { b_put(b, x); break; }
        b_put(b, x | 0x80);
    }
}
static void b_name(Buf *b, const char *s) { b_uleb(b, strlen(s)); b_bytes(b, (const uint8_t *)s, strlen(s)); }
static void b_section(Buf *dst, uint8_t id, Buf *payload) {
    b_put(dst, id);
    b_uleb(dst, payload->len);
    b_bytes(dst, payload->data, payload->len);
}
static void b_f64(Buf *b, double x) { uint64_t bits; memcpy(&bits, &x, 8); for (int i = 0; i < 8; i++) b_put(b, (bits >> (i * 8)) & 0xff); }
static void b_f32(Buf *b, float x) { uint32_t bits; memcpy(&bits, &x, 4); for (int i = 0; i < 4; i++) b_put(b, (bits >> (i * 8)) & 0xff); }
static void op_local_get(Buf *b, uint32_t i) { b_put(b, 0x20); b_uleb(b, i); }
static void op_local_set(Buf *b, uint32_t i) { b_put(b, 0x21); b_uleb(b, i); }
static void op_i32_const(Buf *b, int32_t v) { b_put(b, 0x41); b_sleb(b, v); }
static void op_call(Buf *b, uint32_t i) { b_put(b, 0x10); b_uleb(b, i); }
enum { F_HOST = 0, F_ADD = 1, F_FIB = 2, F_INC = 33, F_DEC = 34, F_START = 38 };
typedef struct { const char *name; int type; Buf code; int nlocals; } FnDef;
static FnDef fns[64];
static int nfns = 0;
static Buf *new_fn(const char *name, int type, int nlocals) {
    FnDef *f = &fns[nfns++];
    f->name = name;
    f->type = type;
    f->nlocals = nlocals;
    memset(&f->code, 0, sizeof(Buf));
    return &f->code;
}
static void build_fns(void) {
    Buf *c;
    c = new_fn("add", 0, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0x6a);
    c = new_fn("fib", 1, 0);
    op_local_get(c, 0); op_i32_const(c, 2); b_put(c, 0x48); b_put(c, 0x04); b_put(c, 0x7f);
    op_local_get(c, 0); b_put(c, 0x05);
    op_local_get(c, 0); op_i32_const(c, 1); b_put(c, 0x6b); op_call(c, F_FIB);
    op_local_get(c, 0); op_i32_const(c, 2); b_put(c, 0x6b); op_call(c, F_FIB);
    b_put(c, 0x6a); b_put(c, 0x0b);
    c = new_fn("sum", 1, 2);
    op_i32_const(c, 1); op_local_set(c, 2);
    b_put(c, 0x02); b_put(c, 0x40); b_put(c, 0x03); b_put(c, 0x40);
    op_local_get(c, 2); op_local_get(c, 0); b_put(c, 0x4a); b_put(c, 0x0d); b_uleb(c, 1);
    op_local_get(c, 1); op_local_get(c, 2); b_put(c, 0x6a); op_local_set(c, 1);
    op_local_get(c, 2); op_i32_const(c, 1); b_put(c, 0x6a); op_local_set(c, 2);
    b_put(c, 0x0c); b_uleb(c, 0); b_put(c, 0x0b); b_put(c, 0x0b);
    op_local_get(c, 1);
    c = new_fn("switch", 1, 1);
    op_i32_const(c, 99); op_local_set(c, 1);
    b_put(c, 0x02); b_put(c, 0x40); b_put(c, 0x02); b_put(c, 0x40);
    b_put(c, 0x02); b_put(c, 0x40); b_put(c, 0x02); b_put(c, 0x40);
    op_local_get(c, 0); b_put(c, 0x0e); b_uleb(c, 3); b_uleb(c, 0); b_uleb(c, 1); b_uleb(c, 2); b_uleb(c, 3);
    b_put(c, 0x0b); op_i32_const(c, 10); op_local_set(c, 1); b_put(c, 0x0c); b_uleb(c, 2);
    b_put(c, 0x0b); op_i32_const(c, 20); op_local_set(c, 1); b_put(c, 0x0c); b_uleb(c, 1);
    b_put(c, 0x0b); op_i32_const(c, 30); op_local_set(c, 1); b_put(c, 0x0c); b_uleb(c, 0);
    b_put(c, 0x0b); op_local_get(c, 1);
    c = new_fn("div", 0, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0x6d);
    c = new_fn("rem", 0, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0x6f);
    c = new_fn("shl", 0, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0x74);
    c = new_fn("rotl", 0, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0x77);
    c = new_fn("clz", 1, 0); op_local_get(c, 0); b_put(c, 0x67);
    c = new_fn("popcnt", 1, 0); op_local_get(c, 0); b_put(c, 0x69);
    c = new_fn("select3", 13, 0); op_local_get(c, 0); op_local_get(c, 1); op_local_get(c, 2); b_put(c, 0x1b);
    c = new_fn("i64add", 3, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0x7c);
    c = new_fn("i64mul", 3, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0x7e);
    c = new_fn("i64div", 3, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0x7f);
    c = new_fn("f64add", 4, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0xa0);
    c = new_fn("f64div", 4, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0xa3);
    c = new_fn("f64sqrt", 12, 0); op_local_get(c, 0); b_put(c, 0x9f);
    c = new_fn("f64min", 4, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0xa4);
    c = new_fn("f32mul", 5, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0x94);
    c = new_fn("conv", 8, 0); op_local_get(c, 0); b_put(c, 0xaa);
    c = new_fn("trunc_sat", 8, 0); op_local_get(c, 0); b_put(c, 0xfc); b_uleb(c, 2);
    c = new_fn("extend", 14, 0); op_local_get(c, 0); b_put(c, 0xac);
    c = new_fn("wrap", 15, 0); op_local_get(c, 0); b_put(c, 0xa7);
    c = new_fn("mem_store", 0, 0);
    op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0x36); b_uleb(c, 2); b_uleb(c, 0);
    op_local_get(c, 0); b_put(c, 0x28); b_uleb(c, 2); b_uleb(c, 0);
    c = new_fn("mem_load8s", 1, 0); op_local_get(c, 0); b_put(c, 0x2c); b_uleb(c, 0); b_uleb(c, 0);
    c = new_fn("mem_oob", 2, 0); op_i32_const(c, 10000000); b_put(c, 0x28); b_uleb(c, 2); b_uleb(c, 0);
    c = new_fn("mem_grow", 1, 0); op_local_get(c, 0); b_put(c, 0x40); b_uleb(c, 0);
    c = new_fn("mem_size", 2, 0); b_put(c, 0x3f); b_uleb(c, 0);
    c = new_fn("global_inc", 2, 0);
    b_put(c, 0x23); b_uleb(c, 1); op_i32_const(c, 1); b_put(c, 0x6a);
    b_put(c, 0x24); b_uleb(c, 1); b_put(c, 0x23); b_uleb(c, 1);
    c = new_fn("get_start_global", 2, 0); b_put(c, 0x23); b_uleb(c, 2);
    c = new_fn("get_imported_global", 2, 0); b_put(c, 0x23); b_uleb(c, 0);
    c = new_fn("call_host", 0, 0); op_local_get(c, 0); op_local_get(c, 1); op_call(c, F_HOST);
    c = new_fn("inc", 1, 0); op_local_get(c, 0); op_i32_const(c, 1); b_put(c, 0x6a);
    c = new_fn("dec", 1, 0); op_local_get(c, 0); op_i32_const(c, 1); b_put(c, 0x6b);
    c = new_fn("call_indirect", 1, 0);
    op_i32_const(c, 41); op_local_get(c, 0); b_put(c, 0x11); b_uleb(c, 1); b_uleb(c, 0);
    c = new_fn("multi", 6, 0);
    op_local_get(c, 0); op_i32_const(c, 1); b_put(c, 0x6a);
    op_local_get(c, 0); op_i32_const(c, 2); b_put(c, 0x6a);
    c = new_fn("unreachable_fn", 2, 0); b_put(c, 0x00); op_i32_const(c, 0);
    c = new_fn("start_fn", 7, 0); op_i32_const(c, 123); b_put(c, 0x24); b_uleb(c, 2);
    c = new_fn("data_load", 1, 0); op_local_get(c, 0); b_put(c, 0x2d); b_uleb(c, 0); b_uleb(c, 0);
    c = new_fn("mem_fill_copy", 2, 0);
    op_i32_const(c, 200); op_i32_const(c, 65); op_i32_const(c, 4); b_put(c, 0xfc); b_uleb(c, 11); b_uleb(c, 0);
    op_i32_const(c, 300); op_i32_const(c, 200); op_i32_const(c, 4); b_put(c, 0xfc); b_uleb(c, 10); b_uleb(c, 0); b_uleb(c, 0);
    op_i32_const(c, 300); b_put(c, 0x28); b_uleb(c, 2); b_uleb(c, 0);
    c = new_fn("memory_init", 2, 0);
    op_i32_const(c, 400); op_i32_const(c, 0); op_i32_const(c, 5); b_put(c, 0xfc); b_uleb(c, 8); b_uleb(c, 1); b_uleb(c, 0);
    op_i32_const(c, 400); b_put(c, 0x2d); b_uleb(c, 0); b_uleb(c, 0);
    c = new_fn("table_size", 2, 0); b_put(c, 0xfc); b_uleb(c, 16); b_uleb(c, 0);
    c = new_fn("table_grow", 1, 0);
    b_put(c, 0xd0); b_put(c, 0x70); op_local_get(c, 0); b_put(c, 0xfc); b_uleb(c, 15); b_uleb(c, 0);
    c = new_fn("simd_add", 2, 0);
    b_put(c, 0xfd); b_uleb(c, 12);
    { uint32_t lanes[4] = {1, 2, 3, 4}; for (int i = 0; i < 4; i++) for (int j = 0; j < 4; j++) b_put(c, (lanes[i] >> (j * 8)) & 0xff); }
    b_put(c, 0xfd); b_uleb(c, 12);
    { uint32_t lanes[4] = {10, 20, 30, 40}; for (int i = 0; i < 4; i++) for (int j = 0; j < 4; j++) b_put(c, (lanes[i] >> (j * 8)) & 0xff); }
    b_put(c, 0xfd); b_uleb(c, 174);
    b_put(c, 0xfd); b_uleb(c, 27); b_put(c, 2);
    c = new_fn("simd_splat", 1, 0);
    op_local_get(c, 0); b_put(c, 0xfd); b_uleb(c, 17);
    b_put(c, 0xfd); b_uleb(c, 27); b_put(c, 3);
    c = new_fn("copysign", 4, 0); op_local_get(c, 0); op_local_get(c, 1); b_put(c, 0xa6);
    c = new_fn("extend8", 1, 0); op_local_get(c, 0); b_put(c, 0xc0);
    c = new_fn("reinterpret", 16, 0); op_local_get(c, 0); b_put(c, 0xbf);
    c = new_fn("f32ceil", 11, 0); op_local_get(c, 0); b_put(c, 0x8d);
    c = new_fn("block_param", 1, 0);
    op_local_get(c, 0); b_put(c, 0x02); b_sleb(c, 1); op_i32_const(c, 1); b_put(c, 0x6a); b_put(c, 0x0b);
    c = new_fn("eqz", 1, 0); op_local_get(c, 0); b_put(c, 0x45);
}
static const int8_t type_params[][3] = {
    {0x7f, 0x7f, -1}, {0x7f, -1, -1}, {-1, -1, -1}, {0x7e, 0x7e, -1}, {0x7c, 0x7c, -1},
    {0x7d, 0x7d, -1}, {0x7f, -1, -1}, {-1, -1, -1}, {0x7c, -1, -1}, {0x7f, -1, -1},
    {0x7e, -1, -1}, {0x7d, -1, -1}, {0x7c, -1, -1}, {0x7f, 0x7f, 0x7f}, {0x7f, -1, -1},
    {0x7e, -1, -1}, {0x7e, -1, -1}
};
static const int8_t type_results[][2] = {
    {0x7f, -1}, {0x7f, -1}, {0x7f, -1}, {0x7e, -1}, {0x7c, -1}, {0x7d, -1}, {0x7f, 0x7f},
    {-1, -1}, {0x7f, -1}, {0x7c, -1}, {0x7e, -1}, {0x7d, -1}, {0x7c, -1}, {0x7f, -1},
    {0x7e, -1}, {0x7f, -1}, {0x7c, -1}
};
static Buf build_module(void) {
    build_fns();
    Buf m = {0};
    b_bytes(&m, (const uint8_t *)"\0asm\x01\0\0\0", 8);
    Buf s = {0};
    b_uleb(&s, 17);
    for (int i = 0; i < 17; i++) {
        b_put(&s, 0x60);
        int np = 0; while (np < 3 && type_params[i][np] != -1) np++;
        b_uleb(&s, np);
        for (int j = 0; j < np; j++) b_put(&s, (uint8_t)type_params[i][j]);
        int nr = 0; while (nr < 2 && type_results[i][nr] != -1) nr++;
        b_uleb(&s, nr);
        for (int j = 0; j < nr; j++) b_put(&s, (uint8_t)type_results[i][j]);
    }
    b_section(&m, 1, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, 2);
    b_name(&s, "env"); b_name(&s, "host_add"); b_put(&s, 0); b_uleb(&s, 0);
    b_name(&s, "env"); b_name(&s, "g0"); b_put(&s, 3); b_put(&s, 0x7f); b_put(&s, 0);
    b_section(&m, 2, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, nfns);
    for (int i = 0; i < nfns; i++) b_uleb(&s, fns[i].type);
    b_section(&m, 3, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, 1); b_put(&s, 0x70); b_put(&s, 1); b_uleb(&s, 4); b_uleb(&s, 10);
    b_section(&m, 4, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, 1); b_put(&s, 1); b_uleb(&s, 1); b_uleb(&s, 4);
    b_section(&m, 5, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, 2);
    b_put(&s, 0x7f); b_put(&s, 1); op_i32_const(&s, 41); b_put(&s, 0x0b);
    b_put(&s, 0x7f); b_put(&s, 1); op_i32_const(&s, 0); b_put(&s, 0x0b);
    b_section(&m, 6, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, nfns + 2);
    for (int i = 0; i < nfns; i++) { b_name(&s, fns[i].name); b_put(&s, 0); b_uleb(&s, i + 1); }
    b_name(&s, "memory"); b_put(&s, 2); b_uleb(&s, 0);
    b_name(&s, "counter"); b_put(&s, 3); b_uleb(&s, 1);
    b_section(&m, 7, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, F_START);
    b_section(&m, 8, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, 1); b_uleb(&s, 0); op_i32_const(&s, 0); b_put(&s, 0x0b);
    b_uleb(&s, 2); b_uleb(&s, F_INC); b_uleb(&s, F_DEC);
    b_section(&m, 9, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, 2);
    b_section(&m, 12, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, nfns);
    for (int i = 0; i < nfns; i++) {
        Buf body = {0};
        if (fns[i].nlocals > 0) {
            b_uleb(&body, 1); b_uleb(&body, fns[i].nlocals); b_put(&body, 0x7f);
        } else {
            b_uleb(&body, 0);
        }
        b_bytes(&body, fns[i].code.data, fns[i].code.len);
        b_put(&body, 0x0b);
        b_uleb(&s, body.len);
        b_bytes(&s, body.data, body.len);
        free(body.data);
    }
    b_section(&m, 10, &s); free(s.data); memset(&s, 0, sizeof(s));
    b_uleb(&s, 2);
    b_uleb(&s, 0); op_i32_const(&s, 100); b_put(&s, 0x0b); b_uleb(&s, 5); b_bytes(&s, (const uint8_t *)"hello", 5);
    b_uleb(&s, 1); b_uleb(&s, 5); b_bytes(&s, (const uint8_t *)"world", 5);
    b_section(&m, 11, &s); free(s.data);
    return m;
}
static int host_add(void *ud, const AmWasmValue *args, size_t nargs, AmWasmValue *results, size_t ncap, size_t *nout) {
    int *counter = ud;
    (*counter)++;
    if (nargs != 2 || ncap < 1) return 1;
    results[0] = if_wasm_i32(args[0].v.i32 + args[1].v.i32 + 100);
    *nout = 1;
    return 0;
}
static AmWasmInstance *make_instance(AmWasmModule *mod, int *counter) {
    AmWasmImport imports[2];
    memset(imports, 0, sizeof(imports));
    imports[0].module = "env"; imports[0].name = "host_add"; imports[0].kind = AM_WASM_KIND_FUNC;
    imports[0].fn = host_add; imports[0].userdata = counter;
    imports[1].module = "env"; imports[1].name = "g0"; imports[1].kind = AM_WASM_KIND_GLOBAL;
    imports[1].value = if_wasm_i32(7);
    AmWasmInstance *inst = NULL;
    char err[256] = {0};
    int rc = if_wasm_instantiate(mod, imports, 2, &inst, err, sizeof(err));
    if (rc != AM_WASM_OK) printf("instantiate failed: %s\n", err);
    CHECK(rc == AM_WASM_OK);
    CHECK(inst != NULL);
    return inst;
}
static int call_vals(AmWasmInstance *inst, const char *name, AmWasmValue *args, size_t nargs, AmWasmValue *results, size_t ncap, size_t *nout) {
    char err[256] = {0};
    int rc = if_wasm_call_export(inst, name, args, nargs, results, ncap, nout, err, sizeof(err));
    if (rc != AM_WASM_OK && rc != AM_WASM_ERR_TRAP) printf("call %s rc=%d err=%s\n", name, rc, err);
    return rc;
}
static int32_t call_i32_0(AmWasmInstance *inst, const char *name, int *rc_out) {
    AmWasmValue r[2]; size_t n = 0;
    int rc = call_vals(inst, name, NULL, 0, r, 2, &n);
    if (rc_out) *rc_out = rc;
    return rc == AM_WASM_OK ? r[0].v.i32 : 0;
}
static int32_t call_i32_1(AmWasmInstance *inst, const char *name, int32_t a, int *rc_out) {
    AmWasmValue args[1] = { if_wasm_i32(a) };
    AmWasmValue r[2]; size_t n = 0;
    int rc = call_vals(inst, name, args, 1, r, 2, &n);
    if (rc_out) *rc_out = rc;
    return rc == AM_WASM_OK ? r[0].v.i32 : 0;
}
static int32_t call_i32_2(AmWasmInstance *inst, const char *name, int32_t a, int32_t b, int *rc_out) {
    AmWasmValue args[2] = { if_wasm_i32(a), if_wasm_i32(b) };
    AmWasmValue r[2]; size_t n = 0;
    int rc = call_vals(inst, name, args, 2, r, 2, &n);
    if (rc_out) *rc_out = rc;
    return rc == AM_WASM_OK ? r[0].v.i32 : 0;
}
int main(void) {
    Buf mod_bytes = build_module();
    printf("module bytes: %zu funcs: %d\n", mod_bytes.len, nfns + 1); fflush(stdout);
    if (getenv("AM_WASM_DUMP")) { FILE *f = fopen(getenv("AM_WASM_DUMP"), "wb"); if (f) { fwrite(mod_bytes.data, 1, mod_bytes.len, f); fclose(f); } }
    char err[256] = {0};
    AmWasmModule *mod = NULL;
    int rc = if_wasm_module_parse(mod_bytes.data, mod_bytes.len, &mod, err, sizeof(err));
    if (rc != AM_WASM_OK) printf("parse failed: %s\n", err);
    CHECK(rc == AM_WASM_OK);
    CHECK(mod != NULL);
    CHECK(if_wasm_module_hash(mod) != 0);
    CHECK(if_wasm_module_func_count(mod) == (size_t)(nfns + 1));
    CHECK(if_wasm_module_export_count(mod) == (size_t)(nfns + 2));
    CHECK(strcmp(if_wasm_module_export_name(mod, 0), "add") == 0);
    CHECK(if_wasm_module_export_kind(mod, nfns) == AM_WASM_KIND_MEMORY);
    int counter = 0;
    AmWasmInstance *inst = make_instance(mod, &counter);
    CHECK(call_i32_2(inst, "add", 20, 22, NULL) == 42);
    CHECK(call_i32_2(inst, "add", -5, 5, NULL) == 0);
    CHECK(call_i32_1(inst, "fib", 15, NULL) == 610);
    CHECK(call_i32_1(inst, "fib", 0, NULL) == 0);
    CHECK(call_i32_1(inst, "sum", 100, NULL) == 5050);
    CHECK(call_i32_1(inst, "sum", 0, NULL) == 0);
    CHECK(call_i32_1(inst, "switch", 0, NULL) == 10);
    CHECK(call_i32_1(inst, "switch", 1, NULL) == 20);
    CHECK(call_i32_1(inst, "switch", 2, NULL) == 30);
    CHECK(call_i32_1(inst, "switch", 7, NULL) == 99);
    CHECK(call_i32_2(inst, "div", -17, 5, NULL) == -3);
    CHECK(call_i32_2(inst, "rem", -17, 5, NULL) == -2);
    CHECK(call_i32_2(inst, "shl", 1, 33, NULL) == 2);
    CHECK(call_i32_2(inst, "rotl", (int32_t)0x80000001, 1, NULL) == 3);
    CHECK(call_i32_1(inst, "clz", 0, NULL) == 32);
    CHECK(call_i32_1(inst, "clz", 16, NULL) == 27);
    CHECK(call_i32_1(inst, "popcnt", 0xff, NULL) == 8);
    CHECK(call_i32_1(inst, "eqz", 0, NULL) == 1);
    CHECK(call_i32_1(inst, "eqz", 9, NULL) == 0);
    CHECK(call_i32_1(inst, "block_param", 41, NULL) == 42);
    CHECK(call_i32_1(inst, "extend8", 0xff, NULL) == -1);
    {
        AmWasmValue args[3] = { if_wasm_i32(11), if_wasm_i32(22), if_wasm_i32(1) };
        AmWasmValue r[1]; size_t n = 0;
        CHECK(call_vals(inst, "select3", args, 3, r, 1, &n) == AM_WASM_OK && r[0].v.i32 == 11);
        args[2] = if_wasm_i32(0);
        CHECK(call_vals(inst, "select3", args, 3, r, 1, &n) == AM_WASM_OK && r[0].v.i32 == 22);
    }
    {
        AmWasmValue args[2] = { if_wasm_i64(10000000000LL), if_wasm_i64(7) };
        AmWasmValue r[1]; size_t n = 0;
        CHECK(call_vals(inst, "i64add", args, 2, r, 1, &n) == AM_WASM_OK && r[0].v.i64 == 10000000007LL);
        CHECK(call_vals(inst, "i64mul", args, 2, r, 1, &n) == AM_WASM_OK && r[0].v.i64 == 70000000000LL);
        args[0] = if_wasm_i64(-100); args[1] = if_wasm_i64(7);
        CHECK(call_vals(inst, "i64div", args, 2, r, 1, &n) == AM_WASM_OK && r[0].v.i64 == -14);
    }
    {
        AmWasmValue args[2] = { if_wasm_f64(1.5), if_wasm_f64(2.25) };
        AmWasmValue r[1]; size_t n = 0;
        CHECK(call_vals(inst, "f64add", args, 2, r, 1, &n) == AM_WASM_OK && r[0].v.f64 == 3.75);
        args[0] = if_wasm_f64(7.0); args[1] = if_wasm_f64(2.0);
        CHECK(call_vals(inst, "f64div", args, 2, r, 1, &n) == AM_WASM_OK && r[0].v.f64 == 3.5);
        args[0] = if_wasm_f64(3.0); args[1] = if_wasm_f64(-0.0);
        CHECK(call_vals(inst, "copysign", args, 2, r, 1, &n) == AM_WASM_OK && r[0].v.f64 == -3.0);
        args[0] = if_wasm_f64(NAN); args[1] = if_wasm_f64(1.0);
        CHECK(call_vals(inst, "f64min", args, 2, r, 1, &n) == AM_WASM_OK && isnan(r[0].v.f64));
        AmWasmValue a1[1] = { if_wasm_f64(144.0) };
        CHECK(call_vals(inst, "f64sqrt", a1, 1, r, 1, &n) == AM_WASM_OK && r[0].v.f64 == 12.0);
        a1[0] = if_wasm_f64(-3.7);
        CHECK(call_vals(inst, "conv", a1, 1, r, 1, &n) == AM_WASM_OK && r[0].v.i32 == -3);
        a1[0] = if_wasm_f64(1e30);
        CHECK(call_vals(inst, "conv", a1, 1, r, 1, &n) == AM_WASM_ERR_TRAP);
        CHECK(call_vals(inst, "trunc_sat", a1, 1, r, 1, &n) == AM_WASM_OK && r[0].v.i32 == 2147483647);
        a1[0] = if_wasm_f64(NAN);
        CHECK(call_vals(inst, "trunc_sat", a1, 1, r, 1, &n) == AM_WASM_OK && r[0].v.i32 == 0);
        CHECK(call_vals(inst, "conv", a1, 1, r, 1, &n) == AM_WASM_ERR_TRAP);
    }
    {
        AmWasmValue args[2] = { if_wasm_f32(2.5f), if_wasm_f32(4.0f) };
        AmWasmValue r[1]; size_t n = 0;
        CHECK(call_vals(inst, "f32mul", args, 2, r, 1, &n) == AM_WASM_OK && r[0].v.f32 == 10.0f);
        AmWasmValue a1[1] = { if_wasm_f32(1.1f) };
        CHECK(call_vals(inst, "f32ceil", a1, 1, r, 1, &n) == AM_WASM_OK && r[0].v.f32 == 2.0f);
    }
    {
        AmWasmValue args[1] = { if_wasm_i32(-3) };
        AmWasmValue r[1]; size_t n = 0;
        CHECK(call_vals(inst, "extend", args, 1, r, 1, &n) == AM_WASM_OK && r[0].v.i64 == -3);
        args[0] = if_wasm_i64(0x100000005LL);
        CHECK(call_vals(inst, "wrap", args, 1, r, 1, &n) == AM_WASM_OK && r[0].v.i32 == 5);
        double expect = 2.5;
        int64_t bits; memcpy(&bits, &expect, 8);
        args[0] = if_wasm_i64(bits);
        CHECK(call_vals(inst, "reinterpret", args, 1, r, 1, &n) == AM_WASM_OK && r[0].v.f64 == 2.5);
    }
    CHECK(call_i32_0(inst, "get_start_global", NULL) == 123);
    CHECK(call_i32_0(inst, "get_imported_global", NULL) == 7);
    CHECK(call_i32_0(inst, "global_inc", NULL) == 42);
    CHECK(call_i32_0(inst, "global_inc", NULL) == 43);
    {
        AmWasmValue g;
        CHECK(if_wasm_instance_global_get(inst, 1, &g) == AM_WASM_OK && g.v.i32 == 43);
        CHECK(if_wasm_instance_global_set(inst, 1, if_wasm_i32(100)) == AM_WASM_OK);
        CHECK(call_i32_0(inst, "global_inc", NULL) == 101);
        CHECK(if_wasm_instance_global_set(inst, 0, if_wasm_i32(1)) == AM_WASM_ERR_INVALID);
    }
    CHECK(call_i32_2(inst, "call_host", 1, 2, NULL) == 103);
    CHECK(counter == 1);
    CHECK(call_i32_1(inst, "call_indirect", 0, NULL) == 42);
    CHECK(call_i32_1(inst, "call_indirect", 1, NULL) == 40);
    {
        int trc = 0;
        call_i32_1(inst, "call_indirect", 2, &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
        call_i32_1(inst, "call_indirect", 99, &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
        call_i32_2(inst, "div", 1, 0, &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
        call_i32_2(inst, "div", INT32_MIN, -1, &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
        call_i32_0(inst, "mem_oob", &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
        call_i32_0(inst, "unreachable_fn", &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
    }
    {
        AmWasmValue args[1] = { if_wasm_i32(10) };
        AmWasmValue r[2]; size_t n = 0;
        CHECK(call_vals(inst, "multi", args, 1, r, 2, &n) == AM_WASM_OK && n == 2 && r[0].v.i32 == 11 && r[1].v.i32 == 12);
    }
    CHECK(call_i32_2(inst, "mem_store", 16, 0x12345678, NULL) == 0x12345678);
    CHECK(call_i32_1(inst, "mem_load8s", 16, NULL) == 0x78);
    CHECK(call_i32_1(inst, "mem_load8s", 19, NULL) == 0x12);
    {
        uint64_t bytes = 0;
        uint8_t *data = if_wasm_instance_memory_data(inst, 0, &bytes);
        CHECK(data != NULL && bytes == 65536);
        CHECK(data[16] == 0x78 && data[19] == 0x12);
        CHECK(data[100] == 'h' && data[104] == 'o');
    }
    CHECK(call_i32_1(inst, "data_load", 101, NULL) == 'e');
    CHECK(call_i32_0(inst, "mem_size", NULL) == 1);
    CHECK(call_i32_1(inst, "mem_grow", 1, NULL) == 1);
    CHECK(call_i32_0(inst, "mem_size", NULL) == 2);
    CHECK(call_i32_1(inst, "mem_grow", 10, NULL) == -1);
    CHECK(call_i32_0(inst, "mem_fill_copy", NULL) == 0x41414141);
    CHECK(call_i32_0(inst, "memory_init", NULL) == 'w');
    CHECK(call_i32_0(inst, "table_size", NULL) == 4);
    CHECK(call_i32_1(inst, "table_grow", 3, NULL) == 4);
    CHECK(call_i32_0(inst, "table_size", NULL) == 7);
    CHECK(call_i32_0(inst, "simd_add", NULL) == 33);
    CHECK(call_i32_1(inst, "simd_splat", 77, NULL) == 77);
    {
        AmWasmValue r[1]; size_t n = 0;
        CHECK(if_wasm_call_export(inst, "no_such", NULL, 0, r, 1, &n, err, sizeof(err)) == AM_WASM_ERR_NOT_FOUND);
        AmWasmValue args[1] = { if_wasm_i32(1) };
        CHECK(if_wasm_call_export(inst, "add", args, 1, r, 1, &n, err, sizeof(err)) == AM_WASM_ERR_INVALID);
    }
    {
        uint8_t bad[16];
        memcpy(bad, mod_bytes.data, 16);
        bad[1] = 'x';
        AmWasmModule *bm = NULL;
        CHECK(if_wasm_module_parse(bad, 16, &bm, err, sizeof(err)) != AM_WASM_OK && bm == NULL);
        CHECK(if_wasm_module_parse(mod_bytes.data, 20, &bm, err, sizeof(err)) != AM_WASM_OK && bm == NULL);
        CHECK(if_wasm_module_parse(NULL, 0, &bm, err, sizeof(err)) != AM_WASM_OK);
    }
    {
        Buf tiny = {0};
        b_bytes(&tiny, (const uint8_t *)"\0asm\x01\0\0\0", 8);
        Buf s = {0};
        b_uleb(&s, 1); b_put(&s, 0x60); b_uleb(&s, 1); b_put(&s, 0x7c); b_uleb(&s, 1); b_put(&s, 0x7f);
        b_section(&tiny, 1, &s); free(s.data); memset(&s, 0, sizeof(s));
        b_uleb(&s, 1); b_uleb(&s, 0);
        b_section(&tiny, 3, &s); free(s.data); memset(&s, 0, sizeof(s));
        b_uleb(&s, 1);
        Buf body = {0};
        b_uleb(&body, 0); op_local_get(&body, 0); op_i32_const(&body, 1); b_put(&body, 0x6a); b_put(&body, 0x0b);
        b_uleb(&s, body.len); b_bytes(&s, body.data, body.len); free(body.data);
        b_section(&tiny, 10, &s); free(s.data);
        AmWasmModule *bm = NULL;
        CHECK(if_wasm_module_parse(tiny.data, tiny.len, &bm, err, sizeof(err)) != AM_WASM_OK && bm == NULL);
        free(tiny.data);
    }
    {
        AmWasmInstance *noimp = NULL;
        CHECK(if_wasm_instantiate(mod, NULL, 0, &noimp, err, sizeof(err)) != AM_WASM_OK && noimp == NULL);
    }
    {
        int c2 = 0;
        AmWasmInstance *fuel_inst = make_instance(mod, &c2);
        if_wasm_instance_set_fuel(fuel_inst, 20);
        int trc = 0;
        call_i32_1(fuel_inst, "sum", 100, &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
        if_wasm_instance_destroy(fuel_inst);
    }
    printf("jit arch: %s probe: %d\n", if_wasm_jit_arch(), if_wasm_jit_probe()); fflush(stdout);
    CHECK(if_wasm_jit_probe() == 1);
    int counter2 = 0;
    AmWasmInstance *jinst = make_instance(mod, &counter2);
    AmWasmJitCache *cache = if_wasm_jit_cache_create(1 << 20);
    CHECK(cache != NULL);
    size_t compiled = 0;
    rc = if_wasm_instance_enable_jit(jinst, cache, &compiled, err, sizeof(err));
    if (rc != AM_WASM_OK) printf("enable jit failed: %s\n", err);
    CHECK(rc == AM_WASM_OK);
    printf("jit compiled: %zu of %d defined\n", compiled, nfns); fflush(stdout);
    CHECK(compiled >= 35);
    CHECK(if_wasm_instance_jit_compiled_count(jinst) == compiled);
    CHECK(call_i32_2(jinst, "add", 20, 22, NULL) == 42);
    CHECK(call_i32_1(jinst, "fib", 15, NULL) == 610);
    CHECK(call_i32_1(jinst, "sum", 100, NULL) == 5050);
    CHECK(call_i32_1(jinst, "switch", 2, NULL) == 30);
    CHECK(call_i32_1(jinst, "switch", 9, NULL) == 99);
    CHECK(call_i32_2(jinst, "div", -17, 5, NULL) == -3);
    CHECK(call_i32_2(jinst, "rem", 17, -5, NULL) == 2);
    CHECK(call_i32_2(jinst, "shl", 3, 4, NULL) == 48);
    CHECK(call_i32_2(jinst, "rotl", (int32_t)0x80000001, 1, NULL) == 3);
    CHECK(call_i32_1(jinst, "clz", 0, NULL) == 32);
    CHECK(call_i32_1(jinst, "popcnt", 0x1234, NULL) == 5);
    CHECK(call_i32_1(jinst, "block_param", 41, NULL) == 42);
    CHECK(call_i32_1(jinst, "extend8", 0x80, NULL) == -128);
    CHECK(call_i32_1(jinst, "call_indirect", 0, NULL) == 42);
    CHECK(call_i32_1(jinst, "call_indirect", 1, NULL) == 40);
    CHECK(call_i32_2(jinst, "call_host", 1, 2, NULL) == 103);
    CHECK(counter2 == 1);
    CHECK(call_i32_0(jinst, "global_inc", NULL) == 42);
    CHECK(call_i32_2(jinst, "mem_store", 32, -12345, NULL) == -12345);
    CHECK(call_i32_1(jinst, "mem_load8s", 32, NULL) == (int8_t)(-12345 & 0xff));
    CHECK(call_i32_0(jinst, "mem_size", NULL) == 1);
    CHECK(call_i32_1(jinst, "mem_grow", 1, NULL) == 1);
    CHECK(call_i32_0(jinst, "mem_size", NULL) == 2);
    CHECK(call_i32_0(jinst, "simd_add", NULL) == 33);
    {
        AmWasmValue args[2] = { if_wasm_f64(3.0), if_wasm_f64(-0.0) };
        AmWasmValue r[1]; size_t n = 0;
        CHECK(call_vals(jinst, "copysign", args, 2, r, 1, &n) == AM_WASM_OK && r[0].v.f64 == -3.0);
        args[0] = if_wasm_f64(1.5); args[1] = if_wasm_f64(2.25);
        CHECK(call_vals(jinst, "f64add", args, 2, r, 1, &n) == AM_WASM_OK && r[0].v.f64 == 3.75);
        args[0] = if_wasm_f64(7.0); args[1] = if_wasm_f64(2.0);
        CHECK(call_vals(jinst, "f64div", args, 2, r, 1, &n) == AM_WASM_OK && r[0].v.f64 == 3.5);
        { AmWasmValue fa[2] = { if_wasm_f32(2.5f), if_wasm_f32(4.0f) };
          CHECK(call_vals(jinst, "f32mul", fa, 2, r, 1, &n) == AM_WASM_OK && r[0].v.f32 == 10.0f); }
        AmWasmValue a1[1] = { if_wasm_f64(1e30) };
        CHECK(call_vals(jinst, "trunc_sat", a1, 1, r, 1, &n) == AM_WASM_OK && r[0].v.i32 == 2147483647);
        CHECK(call_vals(jinst, "conv", a1, 1, r, 1, &n) == AM_WASM_ERR_TRAP);
        AmWasmValue ia[2] = { if_wasm_i64(-100), if_wasm_i64(7) };
        CHECK(call_vals(jinst, "i64div", ia, 2, r, 1, &n) == AM_WASM_OK && r[0].v.i64 == -14);
    }
    {
        int trc = 0;
        call_i32_2(jinst, "div", 1, 0, &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
        call_i32_0(jinst, "mem_oob", &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
        call_i32_0(jinst, "unreachable_fn", &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
        call_i32_1(jinst, "call_indirect", 2, &trc);
        CHECK(trc == AM_WASM_ERR_TRAP);
    }
    for (int i = 0; i <= 12; i++) {
        CHECK(call_i32_1(inst, "fib", i, NULL) == call_i32_1(jinst, "fib", i, NULL));
        CHECK(call_i32_1(inst, "sum", i * 7, NULL) == call_i32_1(jinst, "sum", i * 7, NULL));
    }
    AmWasmJitCacheStats stats;
    if_wasm_jit_cache_stats(cache, &stats);
    printf("cache entries=%zu bytes=%zu hits=%llu misses=%llu evictions=%llu\n",
        stats.entries, stats.bytes, (unsigned long long)stats.hits,
        (unsigned long long)stats.misses, (unsigned long long)stats.evictions);
    CHECK(stats.entries >= 35);
    CHECK(stats.misses >= 35);
    CHECK(stats.bytes <= stats.budget);
    uint8_t *ser = NULL;
    size_t ser_len = 0;
    CHECK(if_wasm_jit_cache_serialize(cache, &ser, &ser_len) == AM_WASM_OK);
    CHECK(ser != NULL && ser_len > 16);
    AmWasmJitCache *cache2 = NULL;
    CHECK(if_wasm_jit_cache_deserialize(ser, ser_len, 1 << 20, &cache2, err, sizeof(err)) == AM_WASM_OK);
    CHECK(cache2 != NULL);
    int counter3 = 0;
    AmWasmInstance *jinst2 = make_instance(mod, &counter3);
    size_t compiled2 = 0;
    CHECK(if_wasm_instance_enable_jit(jinst2, cache2, &compiled2, err, sizeof(err)) == AM_WASM_OK);
    CHECK(compiled2 == compiled);
    AmWasmJitCacheStats stats2;
    if_wasm_jit_cache_stats(cache2, &stats2);
    printf("restored cache hits=%llu misses=%llu entries=%zu\n",
        (unsigned long long)stats2.hits, (unsigned long long)stats2.misses, stats2.entries);
    CHECK(stats2.hits >= 35);
    CHECK(stats2.misses == 0);
    CHECK(call_i32_1(jinst2, "fib", 12, NULL) == 144);
    {
        ser[ser_len - 1] ^= 0xff;
        AmWasmJitCache *bad_cache = NULL;
        CHECK(if_wasm_jit_cache_deserialize(ser, ser_len, 1 << 20, &bad_cache, err, sizeof(err)) != AM_WASM_OK);
        CHECK(bad_cache == NULL);
        ser[ser_len - 1] ^= 0xff;
    }
    if_wasm_free(ser);
    {
        AmWasmJitCache *small = if_wasm_jit_cache_create(400);
        int counter4 = 0;
        AmWasmInstance *jinst3 = make_instance(mod, &counter4);
        size_t compiled3 = 0;
        CHECK(if_wasm_instance_enable_jit(jinst3, small, &compiled3, err, sizeof(err)) == AM_WASM_OK);
        AmWasmJitCacheStats sstats;
        if_wasm_jit_cache_stats(small, &sstats);
        printf("small cache entries=%zu bytes=%zu evictions=%llu\n", sstats.entries, sstats.bytes, (unsigned long long)sstats.evictions);
        CHECK(sstats.bytes <= 400);
        CHECK(sstats.evictions > 0);
        CHECK(call_i32_2(jinst3, "add", 1, 2, NULL) == 3);
        if_wasm_instance_destroy(jinst3);
        if_wasm_jit_cache_destroy(small);
    }
    if_wasm_instance_destroy(jinst2);
    if_wasm_jit_cache_destroy(cache2);
    if_wasm_instance_destroy(jinst);
    if_wasm_jit_cache_destroy(cache);
    if_wasm_instance_destroy(inst);
    if_wasm_module_destroy(mod);
    free(mod_bytes.data);
    printf("%d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
