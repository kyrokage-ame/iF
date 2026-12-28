#include "illca.h"
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <time.h>

static int checks = 0;
static int failures = 0;

#define CHECK(cond) do { \
    checks++; \
    if (!(cond)) { \
        failures++; \
        printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); \
    } \
} while (0)

static double run_interp(const IllcaBcProgram *prog, const double *args, size_t nargs, int *rc) {
    double out = -12345.0;
    *rc = if_bc_interp(prog, args, nargs, &out);
    return out;
}

static double run_jit(const IllcaBcProgram *prog, const double *args, int *rc) {
    IllcaJitCode *code = NULL;
    char err[256];
    double out = -12345.0;
    err[0] = '\0';
    *rc = if_jit_compile(prog, &code, err, sizeof(err));
    if (*rc != IF_OK) {
        printf("jit compile error: %s\n", err);
        return out;
    }
    out = if_jit_fn(code)(args);
    if_jit_destroy(code);
    return out;
}

static void check_both(const IllcaBcProgram *prog, const double *args, size_t nargs, double expected) {
    int rc_i = 0;
    int rc_j = 0;
    double vi = run_interp(prog, args, nargs, &rc_i);
    double vj = run_jit(prog, args, &rc_j);
    CHECK(rc_i == IF_OK);
    CHECK(rc_j == IF_OK);
    if (vi != expected || vj != expected) {
        printf("mismatch: interp=%g jit=%g expected=%g\n", vi, vj, expected);
    }
    CHECK(vi == expected);
    CHECK(vj == expected);
    CHECK(vi == vj);
}

int main(void) {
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
    static const IllcaBcInstr fib_instrs[] = {
        { IF_BC_LOAD_ARG, 0, 0.0 },
        { IF_BC_CONST, 0, 2.0 },
        { IF_BC_LT, 0, 0.0 },
        { IF_BC_JZ, 6, 0.0 },
        { IF_BC_LOAD_ARG, 0, 0.0 },
        { IF_BC_RET, 0, 0.0 },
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
    static const IllcaBcInstr arith_instrs[] = {
        { IF_BC_LOAD_ARG, 0, 0.0 },
        { IF_BC_LOAD_ARG, 1, 0.0 },
        { IF_BC_ADD, 0, 0.0 },
        { IF_BC_LOAD_ARG, 0, 0.0 },
        { IF_BC_LOAD_ARG, 1, 0.0 },
        { IF_BC_SUB, 0, 0.0 },
        { IF_BC_MUL, 0, 0.0 },
        { IF_BC_CONST, 0, 8.0 },
        { IF_BC_DIV, 0, 0.0 },
        { IF_BC_NEG, 0, 0.0 },
        { IF_BC_RET, 0, 0.0 }
    };
    static const IllcaBcInstr mod_instrs[] = {
        { IF_BC_LOAD_ARG, 0, 0.0 },
        { IF_BC_LOAD_ARG, 1, 0.0 },
        { IF_BC_MOD, 0, 0.0 },
        { IF_BC_RET, 0, 0.0 }
    };
    static const IllcaBcInstr dup_pop_instrs[] = {
        { IF_BC_CONST, 0, 9.0 },
        { IF_BC_DUP, 0, 0.0 },
        { IF_BC_MUL, 0, 0.0 },
        { IF_BC_CONST, 0, 100.0 },
        { IF_BC_POP, 0, 0.0 },
        { IF_BC_STORE_LOCAL, 0, 0.0 },
        { IF_BC_LOAD_LOCAL, 0, 0.0 },
        { IF_BC_CONST, 0, 1.0 },
        { IF_BC_ADD, 0, 0.0 },
        { IF_BC_RET, 0, 0.0 }
    };
    IllcaBcProgram loop_prog = { loop_instrs, 20, 1, 2, 4 };
    IllcaBcProgram fib_prog = { fib_instrs, 16, 1, 0, 4 };
    IllcaBcProgram arith_prog = { arith_instrs, 11, 2, 0, 4 };
    IllcaBcProgram mod_prog = { mod_instrs, 4, 2, 0, 2 };
    IllcaBcProgram dup_pop_prog = { dup_pop_instrs, 10, 0, 1, 3 };
    double arg_loop[1];
    double arg_fib[1];
    double arg_arith[2];
    double arg_mod[2];
    double arg_none[1];
    IllcaBcOp cmp_ops[6];
    double cmp_expected[6];
    int ci;
    IllcaJitProbe probe;
    IllcaBuf code;
    size_t wi;
    int found_ret = 0;
    int found_bl = 0;
    uint32_t first_word = 0;
    IllcaBcInstr bad_instrs[2];
    IllcaBcProgram bad_prog;
    double dummy_out = 0.0;
    arg_loop[0] = 1000000.0;
    arg_fib[0] = 20.0;
    arg_arith[0] = 7.0;
    arg_arith[1] = 3.0;
    arg_none[0] = 0.0;
    check_both(&loop_prog, arg_loop, 1, 500000500000.0);
    check_both(&fib_prog, arg_fib, 1, 6765.0);
    check_both(&arith_prog, arg_arith, 2, -5.0);
    arg_mod[0] = -17.0;
    arg_mod[1] = 5.0;
    check_both(&mod_prog, arg_mod, 2, -2.0);
    arg_mod[0] = 17.5;
    arg_mod[1] = 3.0;
    check_both(&mod_prog, arg_mod, 2, 2.5);
    arg_mod[0] = 1000000007.0;
    arg_mod[1] = 97.0;
    check_both(&mod_prog, arg_mod, 2, fmod(1000000007.0, 97.0));
    check_both(&dup_pop_prog, arg_none, 0, 82.0);
    cmp_ops[0] = IF_BC_LT;
    cmp_ops[1] = IF_BC_LE;
    cmp_ops[2] = IF_BC_GT;
    cmp_ops[3] = IF_BC_GE;
    cmp_ops[4] = IF_BC_EQ;
    cmp_ops[5] = IF_BC_NE;
    cmp_expected[0] = 1.0;
    cmp_expected[1] = 1.0;
    cmp_expected[2] = 0.0;
    cmp_expected[3] = 0.0;
    cmp_expected[4] = 0.0;
    cmp_expected[5] = 1.0;
    for (ci = 0; ci < 6; ci++) {
        IllcaBcInstr cmp_instrs[4];
        IllcaBcProgram cmp_prog;
        double cmp_args[2];
        cmp_instrs[0].op = IF_BC_LOAD_ARG;
        cmp_instrs[0].arg = 0;
        cmp_instrs[0].imm = 0.0;
        cmp_instrs[1].op = IF_BC_LOAD_ARG;
        cmp_instrs[1].arg = 1;
        cmp_instrs[1].imm = 0.0;
        cmp_instrs[2].op = cmp_ops[ci];
        cmp_instrs[2].arg = 0;
        cmp_instrs[2].imm = 0.0;
        cmp_instrs[3].op = IF_BC_RET;
        cmp_instrs[3].arg = 0;
        cmp_instrs[3].imm = 0.0;
        cmp_prog.instrs = cmp_instrs;
        cmp_prog.len = 4;
        cmp_prog.nargs = 2;
        cmp_prog.nlocals = 0;
        cmp_prog.max_stack = 2;
        cmp_args[0] = 1.5;
        cmp_args[1] = 2.5;
        check_both(&cmp_prog, cmp_args, 2, cmp_expected[ci]);
    }
    {
        IllcaBcInstr nan_instrs[4];
        IllcaBcProgram nan_prog;
        double nan_args[2];
        nan_instrs[0].op = IF_BC_LOAD_ARG;
        nan_instrs[0].arg = 0;
        nan_instrs[0].imm = 0.0;
        nan_instrs[1].op = IF_BC_LOAD_ARG;
        nan_instrs[1].arg = 1;
        nan_instrs[1].imm = 0.0;
        nan_instrs[3].op = IF_BC_RET;
        nan_instrs[3].arg = 0;
        nan_instrs[3].imm = 0.0;
        nan_prog.instrs = nan_instrs;
        nan_prog.len = 4;
        nan_prog.nargs = 2;
        nan_prog.nlocals = 0;
        nan_prog.max_stack = 2;
        nan_args[0] = NAN;
        nan_args[1] = 1.0;
        nan_instrs[2].op = IF_BC_LT;
        nan_instrs[2].arg = 0;
        nan_instrs[2].imm = 0.0;
        check_both(&nan_prog, nan_args, 2, 0.0);
        nan_instrs[2].op = IF_BC_EQ;
        check_both(&nan_prog, nan_args, 2, 0.0);
        nan_instrs[2].op = IF_BC_NE;
        check_both(&nan_prog, nan_args, 2, 1.0);
    }
    {
        static const IllcaBcInstr jz_nan_instrs[] = {
            { IF_BC_LOAD_ARG, 0, 0.0 },
            { IF_BC_JZ, 4, 0.0 },
            { IF_BC_CONST, 0, 1.0 },
            { IF_BC_RET, 0, 0.0 },
            { IF_BC_CONST, 0, 0.0 },
            { IF_BC_RET, 0, 0.0 }
        };
        IllcaBcProgram jz_prog = { jz_nan_instrs, 6, 1, 0, 2 };
        double jz_arg[1];
        jz_arg[0] = NAN;
        check_both(&jz_prog, jz_arg, 1, 1.0);
        jz_arg[0] = 0.0;
        check_both(&jz_prog, jz_arg, 1, 0.0);
        jz_arg[0] = -0.0;
        check_both(&jz_prog, jz_arg, 1, 0.0);
    }
    if_buf_init(&code);
    CHECK(if_jit_emit_arm64(&fib_prog, &code) == IF_OK);
    CHECK(code.len > 0 && code.len % 4 == 0);
    if (code.len >= 4) memcpy(&first_word, code.data, 4);
    CHECK(first_word == 0xa9bf7bfdu);
    for (wi = 0; wi + 4 <= code.len; wi += 4) {
        uint32_t w = 0;
        memcpy(&w, code.data + wi, 4);
        if (w == 0xd65f03c0u) found_ret = 1;
        if ((w >> 26) == 0x25u) found_bl = 1;
    }
    CHECK(found_ret);
    CHECK(found_bl);
    printf("arm64 emit: %zu bytes for fib program (byte-level check only, not executed on arm64 hardware)\n", code.len);
    if_buf_free(&code);
    if_buf_init(&code);
    CHECK(if_jit_emit_x86_64(&fib_prog, &code) == IF_OK);
    CHECK(code.len > 16);
    CHECK(code.len > 0 && (uint8_t)code.data[0] == 0x55);
    printf("x86_64 emit: %zu bytes for fib program\n", code.len);
    if_buf_free(&code);
    CHECK(if_jit_probe(&probe) == IF_OK);
    printf("probe: arch=%s method=%s exec_memory_ok=%d wrote_and_executed=%d result=%d detail=%s\n",
           probe.arch, probe.method, (int)probe.exec_memory_ok,
           (int)probe.wrote_and_executed, probe.result, probe.detail);
    CHECK(probe.exec_memory_ok);
    CHECK(probe.wrote_and_executed);
    CHECK(probe.result == 42);
    CHECK(probe.arch != NULL && probe.arch[0] != '\0');
    CHECK(if_host_arch() != NULL);
    CHECK(if_host_os() != NULL);
    printf("host: arch=%s os=%s\n", if_host_arch(), if_host_os());
    bad_instrs[0].op = IF_BC_JMP;
    bad_instrs[0].arg = 99;
    bad_instrs[0].imm = 0.0;
    bad_instrs[1].op = IF_BC_RET;
    bad_instrs[1].arg = 0;
    bad_instrs[1].imm = 0.0;
    bad_prog.instrs = bad_instrs;
    bad_prog.len = 2;
    bad_prog.nargs = 0;
    bad_prog.nlocals = 0;
    bad_prog.max_stack = 1;
    CHECK(if_bc_interp(&bad_prog, arg_none, 0, &dummy_out) == IF_ERR_INVALID);
    if_buf_init(&code);
    CHECK(if_jit_emit_x86_64(&bad_prog, &code) == IF_ERR_INVALID);
    CHECK(if_jit_emit_arm64(&bad_prog, &code) == IF_ERR_INVALID);
    if_buf_free(&code);
    {
        IllcaJitCode *bad_code = NULL;
        char err[128];
        CHECK(if_jit_compile(&bad_prog, &bad_code, err, sizeof(err)) == IF_ERR_INVALID);
        CHECK(bad_code == NULL);
        if_jit_destroy(NULL);
        CHECK(if_jit_fn(NULL) == NULL);
    }
    {
        IllcaJitCode *jit_code = NULL;
        char err[256];
        int reps = 20;
        int r;
        double sum_i = 0.0;
        double sum_j = 0.0;
        clock_t t0;
        clock_t t1;
        clock_t t2;
        double ms_i;
        double ms_j;
        CHECK(if_jit_compile(&loop_prog, &jit_code, err, sizeof(err)) == IF_OK);
        t0 = clock();
        for (r = 0; r < reps; r++) {
            double out = 0.0;
            int rc = if_bc_interp(&loop_prog, arg_loop, 1, &out);
            if (rc != IF_OK) failures++;
            sum_i += out;
        }
        t1 = clock();
        for (r = 0; r < reps; r++) {
            sum_j += if_jit_fn(jit_code)(arg_loop);
        }
        t2 = clock();
        ms_i = 1000.0 * (double)(t1 - t0) / (double)CLOCKS_PER_SEC;
        ms_j = 1000.0 * (double)(t2 - t1) / (double)CLOCKS_PER_SEC;
        printf("bench loop-sum 1..1000000 x%d: interp %.1f ms, jit %.1f ms, speedup %.2fx\n",
               reps, ms_i, ms_j, ms_j > 0.0 ? ms_i / ms_j : 0.0);
        CHECK(sum_i == sum_j);
        CHECK(sum_j == 20.0 * 500000500000.0);
        if_jit_destroy(jit_code);
    }
    printf("test_jit: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
