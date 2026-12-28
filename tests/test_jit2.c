#include "illca.h"
#include "if_jit2.h"
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

static int checks = 0;
static int failures = 0;

#define CHECK(cond) do { \
    checks++; \
    if (!(cond)) { \
        failures++; \
        printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); \
    } \
} while (0)

static const IllcaBcInstr const_instrs[] = {
    { IF_BC_CONST, 0, 42.0 },
    { IF_BC_RET, 0, 0.0 }
};
static const IllcaBcProgram const_prog = { const_instrs, 2, 0, 0, 1 };

static const IllcaBcInstr arith_instrs[] = {
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_LOAD_ARG, 1, 0.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_LOAD_ARG, 1, 0.0 },
    { IF_BC_SUB, 0, 0.0 },
    { IF_BC_MUL, 0, 0.0 },
    { IF_BC_RET, 0, 0.0 }
};
static const IllcaBcProgram arith_prog = { arith_instrs, 8, 2, 0, 3 };

static const IllcaBcInstr fib_instrs[] = {
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_CONST, 0, 2.0 },
    { IF_BC_LT, 0, 0.0 },
    { IF_BC_JZ, 7, 0.0 },
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_RET, 0, 0.0 },
    { IF_BC_CONST, 0, -1.0 },
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_CONST, 0, 1.0 },
    { IF_BC_SUB, 0, 0.0 },
    { IF_BC_CALL_SELF, 1, 0.0 },
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_CONST, 0, 2.0 },
    { IF_BC_SUB, 0, 0.0 },
    { IF_BC_CALL_SELF, 1, 0.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_RET, 0, 0.0 }
};
static const IllcaBcProgram fib_prog = { fib_instrs, 17, 1, 0, 3 };

static const IllcaBcInstr loop_instrs[] = {
    { IF_BC_CONST, 0, 1.0 },
    { IF_BC_STORE_LOCAL, 0, 0.0 },
    { IF_BC_CONST, 0, 0.0 },
    { IF_BC_STORE_LOCAL, 1, 0.0 },
    { IF_BC_LOAD_LOCAL, 0, 0.0 },
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_LE, 0, 0.0 },
    { IF_BC_JZ, 18, 0.0 },
    { IF_BC_LOAD_LOCAL, 1, 0.0 },
    { IF_BC_LOAD_LOCAL, 0, 0.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_STORE_LOCAL, 1, 0.0 },
    { IF_BC_LOAD_LOCAL, 0, 0.0 },
    { IF_BC_CONST, 0, 1.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_STORE_LOCAL, 0, 0.0 },
    { IF_BC_JMP, 4, 0.0 },
    { IF_BC_CONST, 0, -1.0 },
    { IF_BC_LOAD_LOCAL, 1, 0.0 },
    { IF_BC_RET, 0, 0.0 }
};
static const IllcaBcProgram loop_prog = { loop_instrs, 20, 1, 2, 3 };

static const IllcaBcInstr misc_instrs[] = {
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_LOAD_ARG, 1, 0.0 },
    { IF_BC_MOD, 0, 0.0 },
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_LOAD_ARG, 1, 0.0 },
    { IF_BC_LT, 0, 0.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_NEG, 0, 0.0 },
    { IF_BC_RET, 0, 0.0 }
};
static const IllcaBcProgram misc_prog = { misc_instrs, 9, 2, 0, 3 };

static const IllcaBcInstr lt_instrs[] = {
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_CONST, 0, 1.0 },
    { IF_BC_LT, 0, 0.0 },
    { IF_BC_RET, 0, 0.0 }
};
static const IllcaBcProgram lt_prog = { lt_instrs, 4, 1, 0, 2 };

static const IllcaBcInstr ne_instrs[] = {
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_CONST, 0, 1.0 },
    { IF_BC_NE, 0, 0.0 },
    { IF_BC_RET, 0, 0.0 }
};
static const IllcaBcProgram ne_prog = { ne_instrs, 4, 1, 0, 2 };

typedef double (*ExecFn)(const double *args);

static double exec_code(const unsigned char *code, size_t len, const double *args, int thumb) {
    size_t page = (size_t)sysconf(_SC_PAGESIZE);
    size_t size = ((len + page - 1) / page) * page;
    unsigned char *mem = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (mem == MAP_FAILED) return -99999.0;
    memcpy(mem, code, len);
    __builtin___clear_cache((char *)mem, (char *)mem + len);
    if (mprotect(mem, size, PROT_READ | PROT_EXEC) != 0) {
        munmap(mem, size);
        return -99999.0;
    }
    ExecFn fn = (ExecFn)(void *)(mem + (thumb ? 1 : 0));
    double result = fn(args);
    munmap(mem, size);
    return result;
}

static int contains_u32le(const unsigned char *code, size_t len, unsigned int want) {
    size_t i;
    for (i = 0; i + 4 <= len; i += 4) {
        unsigned int v = (unsigned int)code[i] | ((unsigned int)code[i + 1] << 8) |
                         ((unsigned int)code[i + 2] << 16) | ((unsigned int)code[i + 3] << 24);
        if (v == want) return 1;
    }
    return 0;
}

static void test_arch_emit(void) {
    int archs[5] = { IF_ARCH_X86, IF_ARCH_ARMV7, IF_ARCH_THUMB2,
                     IF_ARCH_RISCV64, IF_ARCH_LOONGARCH64 };
    int i;
    for (i = 0; i < 5; i++) {
        IllcaBuf buf;
        if_buf_init(&buf);
        CHECK(if_jit_emit_arch(archs[i], &fib_prog, &buf) == IF_OK);
        CHECK(buf.len > 40);
        if (archs[i] != IF_ARCH_X86) CHECK(buf.len % 4 == 0);
        CHECK(if_jit_arch_name(archs[i])[0] != '\0');
        if_buf_free(&buf);
    }
    IllcaBuf buf;
    if_buf_init(&buf);
    CHECK(if_jit_emit_x86(&const_prog, &buf) == IF_OK);
    CHECK(buf.len > 10 && (unsigned char)buf.data[0] == 0x55);
    CHECK((unsigned char)buf.data[1] == 0x89 && (unsigned char)buf.data[2] == 0xe5);
    CHECK(buf.data[buf.len - 1] != 0 || buf.len > 0);
    if_buf_free(&buf);
    if_buf_init(&buf);
    CHECK(if_jit_emit_armv7(&const_prog, &buf) == IF_OK);
    CHECK(contains_u32le((unsigned char *)buf.data, buf.len, 0xe92d47f0u));
    CHECK(contains_u32le((unsigned char *)buf.data, buf.len, 0xe8bd87f0u));
    if_buf_free(&buf);
    if_buf_init(&buf);
    CHECK(if_jit_emit_thumb2(&const_prog, &buf) == IF_OK);
    CHECK((unsigned char)buf.data[0] == 0x2d && (unsigned char)buf.data[1] == 0xe9);
    CHECK((unsigned char)buf.data[2] == 0xf0 && (unsigned char)buf.data[3] == 0x47);
    if_buf_free(&buf);
    if_buf_init(&buf);
    CHECK(if_jit_emit_riscv64(&const_prog, &buf) == IF_OK);
    CHECK(contains_u32le((unsigned char *)buf.data, buf.len, 0x00008067u));
    if_buf_free(&buf);
    if_buf_init(&buf);
    CHECK(if_jit_emit_loongarch64(&const_prog, &buf) == IF_OK);
    CHECK(contains_u32le((unsigned char *)buf.data, buf.len, 0x4c000020u));
    if_buf_free(&buf);
    static const IllcaBcInstr bad_instrs[] = { { IF_BC_JMP, 99, 0.0 } };
    static const IllcaBcProgram bad_prog = { bad_instrs, 1, 0, 0, 1 };
    for (i = 0; i < 5; i++) {
        if_buf_init(&buf);
        CHECK(if_jit_emit_arch(archs[i], &bad_prog, &buf) == IF_ERR_INVALID);
        if_buf_free(&buf);
    }
    CHECK(if_jit_emit_arch(99, &const_prog, &buf) == IF_ERR_INVALID);
}

static void check_exec_arch(int arch, int thumb) {
    struct Case { const IllcaBcProgram *prog; double a0; double a1; double want; };
    struct Case cases[7];
    cases[0].prog = &const_prog; cases[0].a0 = 0; cases[0].a1 = 0; cases[0].want = 42.0;
    cases[1].prog = &arith_prog; cases[1].a0 = 7; cases[1].a1 = 3; cases[1].want = 40.0;
    cases[2].prog = &fib_prog; cases[2].a0 = 15; cases[2].a1 = 0; cases[2].want = 610.0;
    cases[3].prog = &loop_prog; cases[3].a0 = 100; cases[3].a1 = 0; cases[3].want = 5050.0;
    cases[4].prog = &misc_prog; cases[4].a0 = 17; cases[4].a1 = 5; cases[4].want = -2.0;
    cases[5].prog = &lt_prog; cases[5].a0 = NAN; cases[5].a1 = 0; cases[5].want = 0.0;
    cases[6].prog = &ne_prog; cases[6].a0 = NAN; cases[6].a1 = 0; cases[6].want = 1.0;
    int i;
    for (i = 0; i < 7; i++) {
        IllcaBuf buf;
        if_buf_init(&buf);
        CHECK(if_jit_emit_arch(arch, cases[i].prog, &buf) == IF_OK);
        double args[2] = { cases[i].a0, cases[i].a1 };
        double got = exec_code((unsigned char *)buf.data, buf.len, args, thumb);
        if (got != cases[i].want) printf("arch %d case %d got %g want %g\n", arch, i, got, cases[i].want);
        CHECK(got == cases[i].want);
        if_buf_free(&buf);
    }
}

static void test_native_exec(void) {
#if defined(__i386__)
    check_exec_arch(IF_ARCH_X86, 0);
#elif defined(__arm__)
    check_exec_arch(IF_ARCH_ARMV7, 0);
    check_exec_arch(IF_ARCH_THUMB2, 1);
#elif defined(__riscv) && __riscv_xlen == 64
    check_exec_arch(IF_ARCH_RISCV64, 0);
#elif defined(__loongarch64)
    check_exec_arch(IF_ARCH_LOONGARCH64, 0);
#else
    CHECK(1);
#endif
}

static const IllcaBcInstr opt_instrs[] = {
    { IF_BC_CONST, 0, 2.0 },
    { IF_BC_CONST, 0, 3.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_MUL, 0, 0.0 },
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_CONST, 0, 1.0 },
    { IF_BC_MUL, 0, 0.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_LOAD_ARG, 1, 0.0 },
    { IF_BC_LOAD_ARG, 1, 0.0 },
    { IF_BC_MUL, 0, 0.0 },
    { IF_BC_LOAD_ARG, 1, 0.0 },
    { IF_BC_LOAD_ARG, 1, 0.0 },
    { IF_BC_MUL, 0, 0.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_LOAD_ARG, 1, 0.0 },
    { IF_BC_MUL, 0, 0.0 },
    { IF_BC_POP, 0, 0.0 },
    { IF_BC_RET, 0, 0.0 }
};
static const IllcaBcProgram opt_prog = { opt_instrs, 22, 2, 0, 4 };

static const IllcaBcInstr licm_instrs[] = {
    { IF_BC_CONST, 0, 0.0 },
    { IF_BC_STORE_LOCAL, 0, 0.0 },
    { IF_BC_CONST, 0, 0.0 },
    { IF_BC_STORE_LOCAL, 1, 0.0 },
    { IF_BC_LOAD_LOCAL, 0, 0.0 },
    { IF_BC_LOAD_ARG, 2, 0.0 },
    { IF_BC_LT, 0, 0.0 },
    { IF_BC_JZ, 19, 0.0 },
    { IF_BC_LOAD_LOCAL, 1, 0.0 },
    { IF_BC_LOAD_ARG, 0, 0.0 },
    { IF_BC_LOAD_ARG, 1, 0.0 },
    { IF_BC_MUL, 0, 0.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_STORE_LOCAL, 1, 0.0 },
    { IF_BC_LOAD_LOCAL, 0, 0.0 },
    { IF_BC_CONST, 0, 1.0 },
    { IF_BC_ADD, 0, 0.0 },
    { IF_BC_STORE_LOCAL, 0, 0.0 },
    { IF_BC_JMP, 4, 0.0 },
    { IF_BC_LOAD_LOCAL, 1, 0.0 },
    { IF_BC_RET, 0, 0.0 }
};
static const IllcaBcProgram licm_prog = { licm_instrs, 21, 3, 2, 4 };

static void test_opt(void) {
    IllcaOptStats stats;
    IllcaOptCode *code = NULL;
    CHECK(if_opt_compile(&opt_prog, IF_OPT_X86_64, &code, &stats) == IF_OK);
    CHECK(code != NULL);
    CHECK(stats.folded >= 1);
    CHECK(stats.algebraic >= 1);
    CHECK(stats.cse_merged >= 1);
    CHECK(stats.dce_removed >= 1);
    CHECK(stats.nodes_after < stats.ssa_nodes);
    CHECK(stats.code_bytes > 0);
    CHECK(stats.deopt_entries > 0);
    const unsigned char *bytes = NULL;
    size_t blen = 0;
    CHECK(if_opt_code_bytes(code, &bytes, &blen) == IF_OK);
    CHECK(bytes != NULL && blen == stats.code_bytes);
    CHECK(if_opt_deopt_count(code) == stats.deopt_entries);
    int ir_pc = -1;
    size_t code_off = 0;
    size_t depth = 999;
    int locals_loc[4];
    int stack_loc[8];
    CHECK(if_opt_deopt_entry(code, 0, &ir_pc, &code_off, locals_loc, 4, stack_loc, 8, &depth) == IF_OK);
    CHECK(ir_pc == 0);
    CHECK(if_opt_frame_slots(code) > 0);
    if_opt_destroy(code);
    code = NULL;
    CHECK(if_opt_compile(&opt_prog, IF_OPT_ARM64, &code, &stats) == IF_OK);
    CHECK(stats.code_bytes % 4 == 0);
    if_opt_destroy(code);
    code = NULL;
    CHECK(if_opt_compile(&licm_prog, IF_OPT_X86_64, &code, &stats) == IF_OK);
    CHECK(stats.licm_hoisted >= 1);
    if_opt_destroy(code);
    code = NULL;
#if defined(__x86_64__) || defined(__aarch64__)
    struct Case { const IllcaBcProgram *prog; double args[3]; size_t nargs; };
    struct Case cases[6];
    cases[0].prog = &opt_prog; cases[0].args[0] = 4; cases[0].args[1] = 3; cases[0].args[2] = 0; cases[0].nargs = 2;
    cases[1].prog = &fib_prog; cases[1].args[0] = 18; cases[1].args[1] = 0; cases[1].args[2] = 0; cases[1].nargs = 1;
    cases[2].prog = &loop_prog; cases[2].args[0] = 100; cases[2].args[1] = 0; cases[2].args[2] = 0; cases[2].nargs = 1;
    cases[3].prog = &licm_prog; cases[3].args[0] = 6; cases[3].args[1] = 7; cases[3].args[2] = 10; cases[3].nargs = 3;
    cases[4].prog = &misc_prog; cases[4].args[0] = -17; cases[4].args[1] = 5; cases[4].args[2] = 0; cases[4].nargs = 2;
    cases[5].prog = &arith_prog; cases[5].args[0] = 9; cases[5].args[1] = 4; cases[5].args[2] = 0; cases[5].nargs = 2;
    int i;
    for (i = 0; i < 6; i++) {
        double want = 0;
        CHECK(if_bc_interp(cases[i].prog, cases[i].args, cases[i].nargs, &want) == IF_OK);
        CHECK(if_opt_compile(cases[i].prog, IF_OPT_HOST, &code, &stats) == IF_OK);
        IllcaOptFn fn = if_opt_fn(code);
        CHECK(fn != NULL);
        double got = fn ? fn(cases[i].args) : -1;
        if (got != want) printf("opt case %d got %g want %g\n", i, got, want);
        CHECK(got == want);
        if_opt_destroy(code);
        code = NULL;
    }
    CHECK(if_opt_compile(&loop_prog, IF_OPT_HOST, &code, &stats) == IF_OK);
    size_t osr_off = 0;
    CHECK(if_opt_osr_offset(code, 4, &osr_off) == IF_OK);
    CHECK(osr_off > 0 && osr_off < stats.code_bytes);
    IllcaOsrFn osr = if_opt_osr_fn(code, 4);
    CHECK(osr != NULL);
    double osr_args[1] = { 10.0 };
    double osr_state[2] = { 5.0, 10.0 };
    double osr_result = osr ? osr(osr_args, osr_state) : -1;
    CHECK(osr_result == 55.0);
    CHECK(if_opt_osr_offset(code, 999, &osr_off) == IF_ERR_NOT_FOUND);
    if_opt_destroy(code);
    code = NULL;
#endif
}

static void test_ic_cache(void) {
    IllcaIc *ic = if_ic_new(2);
    CHECK(ic != NULL);
    size_t handler = 0;
    CHECK(!if_ic_lookup(ic, 111, &handler));
    CHECK(if_ic_insert(ic, 111, 1001) == IF_OK);
    CHECK(if_ic_lookup(ic, 111, &handler) && handler == 1001);
    CHECK(if_ic_insert(ic, 222, 1002) == IF_OK);
    CHECK(if_ic_lookup(ic, 222, &handler) && handler == 1002);
    CHECK(if_ic_insert(ic, 333, 1003) == IF_OK);
    IllcaIcStats ist;
    CHECK(if_ic_stats(ic, &ist) == IF_OK);
    CHECK(ist.hits >= 2 && ist.misses >= 1);
    CHECK(ist.entries == 2 && ist.capacity == 2);
    CHECK(ist.evictions >= 1 && ist.megamorphic);
    if_ic_invalidate(ic, 333);
    CHECK(!if_ic_lookup(ic, 333, &handler));
    if_ic_clear(ic);
    CHECK(if_ic_stats(ic, &ist) == IF_OK && ist.entries == 0);
    if_ic_destroy(ic);

    IllcaCodeCache *cache = if_code_cache_new(100);
    CHECK(cache != NULL);
    unsigned char blob[60];
    memset(blob, 0xab, sizeof(blob));
    CHECK(if_code_cache_put(cache, 1, blob, 60) == IF_OK);
    CHECK(if_code_cache_put(cache, 2, blob, 60) == IF_OK);
    const unsigned char *ptr = NULL;
    size_t len = 0;
    CHECK(!if_code_cache_get(cache, 1, &ptr, &len));
    CHECK(if_code_cache_get(cache, 2, &ptr, &len) && len == 60 && ptr[0] == 0xab);
    IllcaCodeCacheStats cst;
    CHECK(if_code_cache_stats(cache, &cst) == IF_OK);
    CHECK(cst.bytes <= 100 && cst.evictions >= 1 && cst.hits >= 1 && cst.misses >= 1);
    CHECK(if_code_cache_put(cache, 3, blob, 60) == IF_OK);
    CHECK(if_code_cache_pin(cache, 3, true) == IF_OK);
    CHECK(if_code_cache_put(cache, 4, blob, 40) == IF_OK);
    CHECK(if_code_cache_get(cache, 3, &ptr, &len));
    CHECK(if_code_cache_remove(cache, 3) == IF_ERR_INVALID);
    CHECK(if_code_cache_pin(cache, 3, false) == IF_OK);
    CHECK(if_code_cache_remove(cache, 3) == IF_OK);
    unsigned char big[101];
    memset(big, 1, sizeof(big));
    CHECK(if_code_cache_put(cache, 9, big, 101) == IF_ERR_INVALID);
    if_code_cache_destroy(cache);
}

struct RegexCase {
    const char *pattern;
    const char *input;
    int matched;
    long cap0;
    long cap1;
};

static void test_regex(void) {
    static const struct RegexCase cases[] = {
        { "abc", "xxabcxx", 1, 2, 5 },
        { "^a+b$", "aaab", 1, 0, 4 },
        { "^a+b$", "aaac", 0, -1, -1 },
        { "a*?b", "aab", 1, 0, 3 },
        { "(a+)(b*)", "aabb", 1, 0, 4 },
        { "[0-9]{2,4}", "x12345", 1, 1, 5 },
        { "[^0-9]+", "123abc456", 1, 3, 6 },
        { "(foo|foobar|fo)", "foobar", 1, 0, 3 },
        { "a.c", "axc", 1, 0, 3 },
        { "a.c", "a\nc", 0, -1, -1 },
        { "\\d+\\.\\d+", "pi=3.14", 1, 3, 7 },
        { "(a*)*b", "aab", 1, 0, 3 },
        { "(a*)*b", "b", 1, 0, 1 },
        { "(a*)*b", "aa", 0, -1, -1 },
        { "(a|aa)+$", "aaaa", 1, 0, 4 },
        { "colou?r", "color", 1, 0, 5 },
        { "colou?r", "colour", 1, 0, 6 },
        { "^$", "", 1, 0, 0 },
        { "^$", "x", 0, -1, -1 },
        { "a{3}", "aaaa", 1, 0, 3 },
        { "\\w+@\\w+\\.com", "mail a@b.com end", 1, 5, 12 },
        { "(?:ab)+c", "ababc", 1, 0, 5 },
        { "[[:alpha:]]+", "123abc", 1, 3, 6 },
        { "a+?", "aaa", 1, 0, 1 },
        { "(a+)+b", "aaab", 1, 0, 4 },
        { "(a+)+b", "aaa", 0, -1, -1 },
        { "x*yz", "xyz", 1, 0, 3 },
        { "[a-c-]+", "9ab-c9", 1, 1, 5 }
    };
    size_t i;
    for (i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
        IllcaRegex *re = NULL;
        char err[128];
        err[0] = '\0';
        int rc = if_regex_compile(cases[i].pattern, &re, err, sizeof(err));
        if (rc != IF_OK) printf("regex compile %s failed: %s\n", cases[i].pattern, err);
        CHECK(rc == IF_OK);
        if (rc != IF_OK) continue;
        CHECK(if_regex_nfa_size(re) > 0);
        size_t caps_i[40];
        size_t caps_j[40];
        int mi = if_regex_match_interp(re, cases[i].input, strlen(cases[i].input), caps_i, 40);
        CHECK(mi == cases[i].matched);
        if (cases[i].matched) {
            CHECK((long)caps_i[0] == cases[i].cap0);
            CHECK((long)caps_i[1] == cases[i].cap1);
        }
#if defined(__x86_64__) || defined(__aarch64__)
        int mj = if_regex_match_jit(re, cases[i].input, strlen(cases[i].input), caps_j, 40);
        CHECK(mj == mi);
        size_t ncaps = 2 * (if_regex_ngroups(re) + 1);
        size_t t;
        int same = 1;
        for (t = 0; t < ncaps; t++) {
            if (caps_i[t] != caps_j[t]) same = 0;
        }
        if (!same) printf("regex caps differ %s on %s\n", cases[i].pattern, cases[i].input);
        CHECK(same);
#endif
        if_regex_destroy(re);
    }
    IllcaRegex *re = NULL;
    char err[128];
    CHECK(if_regex_compile("(a+)(b*)", &re, err, sizeof(err)) == IF_OK);
    CHECK(if_regex_ngroups(re) == 2);
    size_t caps[6];
    CHECK(if_regex_match_interp(re, "aabb", 4, caps, 6) == 1);
    CHECK(caps[2] == 0 && caps[3] == 2 && caps[4] == 2 && caps[5] == 4);
    IllcaBuf buf;
    if_buf_init(&buf);
    CHECK(if_regex_jit_emit(re, IF_OPT_X86_64, &buf) == IF_OK);
    CHECK(buf.len > 50 && (unsigned char)buf.data[0] == 0x53);
    if_buf_free(&buf);
    if_buf_init(&buf);
    CHECK(if_regex_jit_emit(re, IF_OPT_ARM64, &buf) == IF_OK);
    CHECK(buf.len > 50 && buf.len % 4 == 0);
    CHECK(contains_u32le((unsigned char *)buf.data, buf.len, 0xa9bf7bfdu));
    if_buf_free(&buf);
    if_regex_destroy(re);
    re = NULL;
    CHECK(if_regex_compile("(", &re, err, sizeof(err)) != IF_OK);
    CHECK(if_regex_compile("[z-a]", &re, err, sizeof(err)) != IF_OK);
    CHECK(if_regex_compile("\\1", &re, err, sizeof(err)) == IF_ERR_UNSUPPORTED);
}

int main(void) {
    test_arch_emit();
    test_native_exec();
    test_opt();
    test_ic_cache();
    test_regex();
    printf("test_jit2: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
