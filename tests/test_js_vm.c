#define _POSIX_C_SOURCE 200809L
#include "illca.h"
#include "if_js_vm.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static int checks = 0;
static int failures = 0;
static IllcaJsRuntime *rt = NULL;

#define CHECK(cond) do { \
    checks++; \
    if (!(cond)) { failures++; printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } \
} while (0)

static int eval_ok(const char *src, IllcaJsValue *out) {
    char err[512] = "";
    int r = if_js_eval(rt, src, out, err, sizeof(err));
    if (r != IF_OK) printf("eval failed: %s -> %s\n", src, err);
    return r;
}
static double eval_num(const char *src) {
    IllcaJsValue out;
    if (eval_ok(src, &out) != IF_OK) return NAN;
    if (out.type != IF_JS_NUMBER) { printf("not number: %s type=%d\n", src, (int)out.type); return NAN; }
    return out.number;
}
static bool eval_bool(const char *src) {
    IllcaJsValue out;
    if (eval_ok(src, &out) != IF_OK) return false;
    return out.type == IF_JS_BOOL && out.boolean;
}
static bool eval_str_eq(const char *src, const char *expected) {
    IllcaJsValue out;
    if (eval_ok(src, &out) != IF_OK) return false;
    IllcaBuf b;
    if_buf_init(&b);
    if_js_value_to_string(rt, &out, &b);
    bool ok = strcmp(if_buf_cstr(&b), expected) == 0;
    if (!ok) printf("str mismatch: %s -> '%s' expected '%s'\n", src, if_buf_cstr(&b), expected);
    if_buf_free(&b);
    return ok;
}
static double now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec * 1000.0 + (double)ts.tv_nsec / 1000000.0;
}

static const struct { const char *spec; const char *source; } modules[] = {
    { "./math.js", "export const pi2 = 6; export function add(a, b) { return a + b; } export default 40;" },
    { "./a.js", "import { bval, bfn } from './b.js'; export const aval = 1; export function afn() { return 'a' + bfn(); } export function getB() { return bval; }" },
    { "./b.js", "import { afn } from './a.js'; export const bval = 2; export function bfn() { return 'b'; } export function callA() { return afn(); }" },
    { "./re.js", "export { add as plus, pi2 } from './math.js'; export * from './extra.js';" },
    { "./extra.js", "export const extra = 100; export default 7;" },
    { "./counter.js", "let n = 0; export function inc() { return ++n; } export { n as count };" },
};
static int resolve_module(const char *spec, const char *referrer, char **out_source, void *ud) {
    (void)referrer; (void)ud;
    for (size_t i = 0; i < sizeof(modules) / sizeof(modules[0]); i++) {
        if (strcmp(spec, modules[i].spec) == 0) {
            size_t len = strlen(modules[i].source);
            char *copy = (char *)malloc(len + 1);
            if (!copy) return IF_ERR_OOM;
            memcpy(copy, modules[i].source, len + 1);
            *out_source = copy;
            return IF_OK;
        }
    }
    return IF_ERR_NOT_FOUND;
}

int main(void) {
    rt = if_js_new();
    CHECK(rt != NULL);
    IllcaJsValue dummy;
    IllcaJsVmStats stats;

    CHECK(eval_num("function f(a, b) { let s = a + b; if (s > 10) s *= 2; else s += 1; return s; } f(3, 4)") == 8);
    CHECK(eval_num("function f(a, b) { let s = a + b; if (s > 10) s *= 2; else s += 1; return s; } f(8, 4)") == 24);
    CHECK(eval_num("function sumTo(n) { let s = 0; for (let i = 1; i <= n; i++) s += i; return s; } sumTo(100)") == 5050);
    CHECK(eval_num("function f(n) { let s = 0; let i = 0; while (i < n) { s += i; i++; } return s; } f(10)") == 45);
    CHECK(eval_num("function fib(n) { return n < 2 ? n : fib(n - 1) + fib(n - 2); } fib(20)") == 6765);
    CHECK(eval_str_eq("function greet(name) { return 'hi ' + name + '!'; } greet('vm')", "hi vm!"));
    CHECK(eval_bool("function f(x) { return x > 2 && x < 5 || x === 100; } f(3) && f(100) && !f(9)"));
    CHECK(eval_num("function f() { const a = [1, 2, 3]; const o = { x: 10, y: 20 }; a.push(4); return a[3] + o.x + o['y'] + a.length; } f()") == 38);
    CHECK(eval_num("function makeCounter() { let n = 0; return function() { return ++n; }; } const c = makeCounter(); c(); c(); c()") == 3);
    CHECK(eval_str_eq("function f() { let fns = []; for (let i = 0; i < 3; i++) fns.push(() => i); return fns.map(g => g()).join(','); } f()", "0,1,2"));
    CHECK(eval_num("function outer(x) { function inner(y) { return x + y; } return inner(5); } outer(37)") == 42);
    CHECK(eval_num("const sq = (x) => { return x * x; }; sq(12)") == 144);
    CHECK(eval_num("function f() { let s = 0; for (const v of [5, 6, 7]) s += v; return s; } f()") == 18);
    CHECK(eval_str_eq("function f() { let r = ''; for (const k in {a: 1, b: 2}) r += k; return r; } f()", "ab"));
    CHECK(eval_num("function f(x) { try { if (x < 0) throw new Error('neg'); return x; } catch (e) { return -1; } finally { } } f(-5) + f(10)") == 9);
    CHECK(eval_num("function f() { let r = 0; try { r = 1; } finally { r += 10; } return r; } f()") == 11);
    CHECK(eval_num("function f() { try { return 5; } finally { } } f()") == 5);
    CHECK(eval_num("function f(x) { switch (x) { case 1: return 10; case 2: return 20; default: return 30; } } f(2) + f(9)") == 50);
    CHECK(eval_num("function f() { const o = { v: 7, m() { return this.v * 3; } }; return o.m(); } f()") == 21);
    CHECK(eval_num("function f() { return [3, 1, 2].map(x => x * 10).reduce((a, b) => a + b, 0); } f()") == 60);
    CHECK(eval_str_eq("function f(n) { return `n=${n + 1}`; } f(41)", "n=42"));
    CHECK(eval_num("function f() { let a = 5; a += 3; a *= 2; return a; } f()") == 16);
    CHECK(eval_num("function f() { const o = { x: 1 }; o.x += 4; o['x']++; return o.x; } f()") == 6);
    CHECK(eval_bool("function f() { return typeof missingVar === 'undefined' && (null ?? 7) === 7 && (0 || 8) === 8; } f()"));
    CHECK(eval_num("function f() { let s = 0; outer: for (let i = 0; i < 3; i++) { s += i; } return s; } f()") == 3);

    if_js_vm_stats(rt, &stats);
    printf("stats after vm basics: compiled=%llu fallback=%llu vm_calls=%llu instrs=%llu\n",
        (unsigned long long)stats.vm_compiled, (unsigned long long)stats.vm_fallback,
        (unsigned long long)stats.vm_calls, (unsigned long long)stats.vm_instrs);
    CHECK(stats.vm_compiled > 0);
    CHECK(stats.vm_calls > 0);
    CHECK(stats.vm_instrs > 0);

    IllcaJsValue fn_val;
    CHECK(eval_ok("(function dis(n) { let s = 0; for (let i = 0; i < n; i++) s += i; return s; })", &fn_val) == IF_OK);
    IllcaBuf dis;
    if_buf_init(&dis);
    CHECK(if_js_vm_disassemble(rt, &fn_val, &dis) == IF_OK);
    CHECK(strstr(if_buf_cstr(&dis), "LOAD_SLOT") != NULL);
    CHECK(strstr(if_buf_cstr(&dis), "JMP_IF_FALSE") != NULL || strstr(if_buf_cstr(&dis), "FUSED_SLOT_BINARY_JMP") != NULL);
    CHECK(strstr(if_buf_cstr(&dis), "RETURN") != NULL);
    printf("disassembly sample:\n%.400s", if_buf_cstr(&dis));
    if_buf_free(&dis);

    if_js_vm_stats_reset(rt);
    CHECK(eval_num("class Point { constructor(x, y) { this.x = x; this.y = y; } sum() { return this.x + this.y; } } new Point(3, 4).sum()") == 7);
    CHECK(eval_num("function f([a, b]) { return a + b; } f([20, 22])") == 42);
    CHECK(eval_num("function f(...args) { return args.length; } f(1, 2, 3)") == 3);
    CHECK(eval_str_eq("function f() { return [...[1, 2], 3].join(','); } f()", "1,2,3"));
    CHECK(eval_num("function f(o) { with (o) { return x; } } f({x: 42})") == 42);
    if_js_vm_stats(rt, &stats);
    printf("stats after fallback cases: fallback=%llu compiled=%llu\n",
        (unsigned long long)stats.vm_fallback, (unsigned long long)stats.vm_compiled);
    CHECK(stats.vm_fallback > 0);

    if_js_set_tier_threshold(rt, 16);
    if_js_vm_stats_reset(rt);
    eval_ok("function hot(x) { return x * x + 1; }", &dummy);
    double acc = 0;
    for (int i = 0; i < 40; i++) acc += eval_num("hot(3)");
    CHECK(acc == 400);
    if_js_vm_stats(rt, &stats);
    printf("tier-up: jit_compiled=%llu jit_calls=%llu deopts=%llu\n",
        (unsigned long long)stats.jit_compiled, (unsigned long long)stats.jit_calls,
        (unsigned long long)stats.jit_deopts);
    CHECK(stats.jit_compiled >= 1);
    CHECK(stats.jit_calls > 0);
    CHECK(eval_str_eq("hot('a')", "NaN"));
    CHECK(eval_num("hot()") != eval_num("hot()"));
    if_js_vm_stats(rt, &stats);
    printf("deopt: deopts=%llu\n", (unsigned long long)stats.jit_deopts);
    CHECK(stats.jit_deopts >= 2);
    CHECK(eval_num("hot(5)") == 26);

    eval_ok("function poly(a, b) { return a + b; }", &dummy);
    for (int i = 0; i < 40; i++) eval_num("poly(1, 2)");
    CHECK(eval_str_eq("poly('x', 'y')", "xy"));
    CHECK(eval_num("poly(20, 22)") == 42);

    if_js_set_mode(rt, IF_JS_MODE_VM);
    CHECK(eval_num("function countdown(n) { if (n <= 0) return 0; return countdown(n - 1) + 1; } countdown(5000)") == 5000);
    if_js_set_max_depth(rt, 1000);
    CHECK(eval_str_eq("function inf(n) { return inf(n + 1); } try { inf(0); 'no' } catch (e) { e.name }", "RangeError"));
    if_js_set_max_depth(rt, 8192);
    CHECK(if_js_get_max_depth(rt) == 8192);
    if_js_set_mode(rt, IF_JS_MODE_AUTO);
    CHECK(eval_num("function deepAst([n]) { return n === 0 ? 0 : deepAst([n - 1]) + 1; } deepAst([500])") == 500);
    CHECK(eval_str_eq("function infAst([n]) { return infAst([n + 1]); } try { infAst([0]); 'no' } catch (e) { e.name }", "RangeError"));

    eval_ok("let order = []; async function af() { order.push('a1'); const v = await Promise.resolve(41); order.push('a2'); return v + 1; } const ap = af(); order.push('sync'); let aout = 0; ap.then(v => { aout = v; });", &dummy);
    CHECK(eval_str_eq("order.join(',')", "a1,sync,a2"));
    CHECK(eval_num("aout") == 42);
    eval_ok("let resolveFn = null; const pending = new Promise(r => { resolveFn = r; }); let pout = 0; async function pf() { const v = await pending; return v * 2; } pf().then(v => { pout = v; }); resolveFn(21);", &dummy);
    CHECK(eval_num("pout") == 42);
    eval_ok("let eout = ''; async function ef() { try { await Promise.reject(new Error('boom')); return 'no'; } catch (e) { return 'caught:' + e.message; } } ef().then(v => { eout = v; });", &dummy);
    CHECK(eval_str_eq("eout", "caught:boom"));
    eval_ok("let tout = ''; async function tf() { throw new Error('tfail'); } tf().catch(e => { tout = e.message; });", &dummy);
    CHECK(eval_str_eq("tout", "tfail"));
    eval_ok("let sout = 0; async function sf() { let s = 0; for (let i = 1; i <= 4; i++) { s += await Promise.resolve(i); } return s; } sf().then(v => { sout = v; });", &dummy);
    CHECK(eval_num("sout") == 10);
    eval_ok("let fout = ''; async function ff() { try { await Promise.resolve(1); fout += 'try'; } finally { fout += '-fin'; } return 9; } let fret = 0; ff().then(v => { fret = v; });", &dummy);
    CHECK(eval_str_eq("fout", "try-fin"));
    CHECK(eval_num("fret") == 9);
    eval_ok("let nout = 0; async function inner() { return await 20; } async function outer2() { return (await inner()) + 22; } outer2().then(v => { nout = v; });", &dummy);
    CHECK(eval_num("nout") == 42);
    if_js_vm_stats(rt, &stats);
    printf("async suspends=%llu\n", (unsigned long long)stats.async_suspends);
    CHECK(stats.async_suspends > 0);

    eval_ok("let glog = []; function* gen() { glog.push('start'); const a = yield 1; glog.push('got' + a); const b = yield 2; return a + b; } const it = gen();", &dummy);
    CHECK(eval_num("glog.length") == 0);
    CHECK(eval_num("it.next().value") == 1);
    CHECK(eval_num("glog.length") == 1);
    CHECK(eval_num("it.next(10).value") == 2);
    CHECK(eval_str_eq("glog.join(',')", "start,got10"));
    eval_ok("const lastStep = it.next(32);", &dummy);
    CHECK(eval_bool("lastStep.done === true"));
    CHECK(eval_num("lastStep.value") == 42);
    CHECK(eval_bool("it.next().done === true"));
    eval_ok("function* gen2() { try { yield 1; yield 2; } finally { glog.push('fin'); } } const it2 = gen2(); it2.next();", &dummy);
    eval_ok("const retStep = it2.return(99);", &dummy);
    CHECK(eval_bool("retStep.done === true && retStep.value === 99"));
    CHECK(eval_str_eq("glog[glog.length - 1]", "fin"));
    eval_ok("function* gen3() { try { yield 1; } catch (e) { yield 'caught:' + e.message; } yield 3; } const it3 = gen3(); it3.next();", &dummy);
    CHECK(eval_str_eq("it3.throw(new Error('x')).value", "caught:x"));
    CHECK(eval_num("it3.next().value") == 3);
    eval_ok("function* innerGen() { yield 1; yield 2; return 3; } function* outerGen() { const r = yield* innerGen(); yield r + 10; } const og = outerGen();", &dummy);
    CHECK(eval_num("og.next().value") == 1);
    CHECK(eval_num("og.next().value") == 2);
    CHECK(eval_num("og.next().value") == 13);
    CHECK(eval_num("function sumGen() { function* g() { yield 5; yield 6; yield 7; } let s = 0; for (const v of g()) s += v; return s; } sumGen()") == 18);
    CHECK(eval_bool("function* gg() { yield 1; } const gi = gg(); gi[Symbol.iterator]() === gi"));
    if_js_vm_stats(rt, &stats);
    printf("gen suspends=%llu\n", (unsigned long long)stats.gen_suspends);
    CHECK(stats.gen_suspends > 0);

    if_js_set_module_resolver(rt, resolve_module, NULL);
    IllcaJsValue ns;
    char merr[512] = "";
    int mrc = if_js_eval_module(rt, "./main.js",
        "import def, { add, pi2 } from './math.js'; import * as mathNs from './math.js';"
        "export const total = add(def, pi2); export const nsAdd = mathNs.add(1, 2); export default total + 1;",
        &ns, merr, sizeof(merr));
    if (mrc != IF_OK) printf("module eval failed: %s\n", merr);
    CHECK(mrc == IF_OK);
    IllcaJsValue got;
    CHECK(if_js_object_get(rt, &ns, "total", &got) == IF_OK && got.number == 46);
    CHECK(if_js_object_get(rt, &ns, "nsAdd", &got) == IF_OK && got.number == 3);
    CHECK(if_js_object_get(rt, &ns, "default", &got) == IF_OK && got.number == 47);
    mrc = if_js_eval_module(rt, "./circ.js",
        "import { afn, getB } from './a.js'; import { callA } from './b.js';"
        "export const r1 = afn(); export const r2 = callA(); export const r3 = getB();",
        &ns, merr, sizeof(merr));
    if (mrc != IF_OK) printf("circular module failed: %s\n", merr);
    CHECK(mrc == IF_OK);
    CHECK(if_js_object_get(rt, &ns, "r1", &got) == IF_OK && strcmp(got.string, "ab") == 0);
    CHECK(if_js_object_get(rt, &ns, "r2", &got) == IF_OK && strcmp(got.string, "ab") == 0);
    CHECK(if_js_object_get(rt, &ns, "r3", &got) == IF_OK && got.number == 2);
    mrc = if_js_eval_module(rt, "./re-main.js",
        "import { plus, pi2, extra } from './re.js'; export const sum = plus(pi2, extra);",
        &ns, merr, sizeof(merr));
    if (mrc != IF_OK) printf("reexport module failed: %s\n", merr);
    CHECK(mrc == IF_OK);
    CHECK(if_js_object_get(rt, &ns, "sum", &got) == IF_OK && got.number == 106);
    mrc = if_js_eval_module(rt, "./live.js",
        "import { inc, count } from './counter.js'; export const first = inc(); export const second = inc(); export function readCount() { return count; }",
        &ns, merr, sizeof(merr));
    CHECK(mrc == IF_OK);
    CHECK(if_js_object_get(rt, &ns, "first", &got) == IF_OK && got.number == 1);
    CHECK(if_js_object_get(rt, &ns, "second", &got) == IF_OK && got.number == 2);
    eval_ok("let dynOut = 0; import('./math.js').then(m => { dynOut = m.add(20, 22); });", &dummy);
    CHECK(eval_num("dynOut") == 42);
    eval_ok("let dynErr = ''; import('./missing.js').catch(e => { dynErr = e.name; });", &dummy);
    CHECK(eval_str_eq("dynErr", "TypeError"));
    mrc = if_js_eval_module(rt, "./bad.js", "import { x } from './missing.js';", &ns, merr, sizeof(merr));
    CHECK(mrc != IF_OK);
    if_js_vm_stats(rt, &stats);
    printf("modules_loaded=%llu\n", (unsigned long long)stats.modules_loaded);
    CHECK(stats.modules_loaded >= 8);

    const char *loop_src = "function loopSum(n) { let s = 0; for (let i = 1; i <= n; i++) s += i; return s; }";
    const char *fib_src = "function fibBench(n) { return n < 2 ? n : fibBench(n - 1) + fibBench(n - 2); }";
    const int modes[3] = { IF_JS_MODE_AST, IF_JS_MODE_VM, IF_JS_MODE_JIT_EAGER };
    const char *mode_names[3] = { "AST", "VM", "JIT" };
    for (int m = 0; m < 3; m++) {
        IllcaJsRuntime *saved_rt = rt;
        rt = if_js_new();
        CHECK(rt != NULL);
        if_js_set_mode(rt, (IllcaJsMode)modes[m]);
        eval_ok(loop_src, &dummy);
        double t0 = now_ms();
        double loop_result = 0;
        for (int r = 0; r < 3; r++) loop_result = eval_num("loopSum(500000)");
        double loop_ms = now_ms() - t0;
        CHECK(loop_result == 125000250000.0);
        eval_ok(fib_src, &dummy);
        t0 = now_ms();
        double fib_result = 0;
        for (int r = 0; r < 3; r++) fib_result = eval_num("fibBench(24)");
        double fib_ms = now_ms() - t0;
        CHECK(fib_result == 46368);
        printf("bench %s: loopSum(500000)x3 %.2f ms, fib(24)x3 %.2f ms\n", mode_names[m], loop_ms, fib_ms);
        fflush(stdout);
        if_js_destroy(rt);
        rt = saved_rt;
    }
    if_js_set_mode(rt, IF_JS_MODE_AUTO);

    if_js_destroy(rt);
    printf("test_js_vm: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
