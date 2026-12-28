#ifndef IF_JS_VM_H
#define IF_JS_VM_H

#include "illca.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    IF_JS_MODE_AUTO = 0,
    IF_JS_MODE_AST = 1,
    IF_JS_MODE_VM = 2,
    IF_JS_MODE_JIT_EAGER = 3
} IllcaJsMode;

typedef struct {
    uint64_t vm_compiled;
    uint64_t vm_fallback;
    uint64_t vm_calls;
    uint64_t vm_instrs;
    uint64_t jit_compiled;
    uint64_t jit_calls;
    uint64_t jit_deopts;
    uint64_t jit_failed;
    uint64_t async_suspends;
    uint64_t gen_suspends;
    uint64_t modules_loaded;
} IllcaJsVmStats;

void if_js_set_mode(IllcaJsRuntime *rt, IllcaJsMode mode);
IllcaJsMode if_js_get_mode(IllcaJsRuntime *rt);
void if_js_set_tier_threshold(IllcaJsRuntime *rt, uint64_t calls);
void if_js_vm_stats(IllcaJsRuntime *rt, IllcaJsVmStats *out);
void if_js_vm_stats_reset(IllcaJsRuntime *rt);
void if_js_set_max_depth(IllcaJsRuntime *rt, int depth);
int if_js_get_max_depth(IllcaJsRuntime *rt);
int if_js_vm_disassemble(IllcaJsRuntime *rt, IllcaJsValue *fn, IllcaBuf *out);

typedef int (*IllcaJsModuleResolveFn)(const char *specifier, const char *referrer, char **out_source, void *ud);
void if_js_set_module_resolver(IllcaJsRuntime *rt, IllcaJsModuleResolveFn fn, void *ud);
typedef int (*IllcaJsModuleResolveUrlFn)(const char *specifier, const char *referrer, char **out_resolved, void *ud);
typedef int (*IllcaJsModuleFetchFn)(const char *resolved, char **out_source, char **out_final, void *ud);
void if_js_set_module_loader(IllcaJsRuntime *rt, IllcaJsModuleResolveUrlFn resolve_fn, IllcaJsModuleFetchFn fetch_fn, void *ud);
int if_js_eval_module(IllcaJsRuntime *rt, const char *specifier, const char *source, IllcaJsValue *out_namespace, char *err, size_t errcap);

#ifdef __cplusplus
}
#endif
#endif
