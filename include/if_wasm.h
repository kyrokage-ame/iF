#ifndef IF_WASM_H
#define IF_WASM_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
#define AM_WASM_OK 0
#define AM_WASM_ERR_OOM (-1)
#define AM_WASM_ERR_INVALID (-2)
#define AM_WASM_ERR_PARSE (-3)
#define AM_WASM_ERR_UNSUPPORTED (-6)
#define AM_WASM_ERR_NOT_FOUND (-8)
#define AM_WASM_ERR_TRAP (-20)
#define AM_WASM_ERR_VALIDATION (-21)
#define AM_WASM_ERR_LINK (-22)
#define AM_WASM_I32 0
#define AM_WASM_I64 1
#define AM_WASM_F32 2
#define AM_WASM_F64 3
#define AM_WASM_V128 4
#define AM_WASM_FUNCREF 5
#define AM_WASM_EXTERNREF 6
#define AM_WASM_KIND_FUNC 0
#define AM_WASM_KIND_TABLE 1
#define AM_WASM_KIND_MEMORY 2
#define AM_WASM_KIND_GLOBAL 3
typedef struct AmWasmModule AmWasmModule;
typedef struct AmWasmInstance AmWasmInstance;
typedef struct AmWasmJitCache AmWasmJitCache;
typedef struct {
    int32_t type;
    int32_t reserved;
    union {
        int32_t i32;
        int64_t i64;
        float f32;
        double f64;
        uint64_t bits;
        uint64_t v128[2];
    } v;
} AmWasmValue;
typedef int (*AmWasmHostFn)(void *userdata, const AmWasmValue *args, size_t nargs, AmWasmValue *results, size_t nresults_cap, size_t *nresults_out);
typedef struct {
    const char *module;
    const char *name;
    int32_t kind;
    AmWasmHostFn fn;
    void *userdata;
    AmWasmValue value;
    int64_t size;
    int64_t max_size;
} AmWasmImport;
typedef struct {
    size_t entries;
    size_t bytes;
    size_t budget;
    uint64_t hits;
    uint64_t misses;
    uint64_t evictions;
} AmWasmJitCacheStats;
AmWasmValue if_wasm_i32(int32_t x);
AmWasmValue if_wasm_i64(int64_t x);
AmWasmValue if_wasm_f32(float x);
AmWasmValue if_wasm_f64(double x);
int if_wasm_module_parse(const uint8_t *bytes, size_t len, AmWasmModule **out, char *err, size_t errcap);
void if_wasm_module_destroy(AmWasmModule *m);
uint64_t if_wasm_module_hash(const AmWasmModule *m);
size_t if_wasm_module_func_count(const AmWasmModule *m);
size_t if_wasm_module_export_count(const AmWasmModule *m);
const char *if_wasm_module_export_name(const AmWasmModule *m, size_t i);
int if_wasm_module_export_kind(const AmWasmModule *m, size_t i);
int if_wasm_module_export_index(const AmWasmModule *m, size_t i);
int if_wasm_instantiate(AmWasmModule *m, const AmWasmImport *imports, size_t nimports, AmWasmInstance **out, char *err, size_t errcap);
void if_wasm_instance_destroy(AmWasmInstance *inst);
void if_wasm_instance_set_fuel(AmWasmInstance *inst, uint64_t fuel);
int if_wasm_call(AmWasmInstance *inst, uint32_t func_index, const AmWasmValue *args, size_t nargs, AmWasmValue *results, size_t nresults_cap, size_t *nresults_out, char *err, size_t errcap);
int if_wasm_call_export(AmWasmInstance *inst, const char *name, const AmWasmValue *args, size_t nargs, AmWasmValue *results, size_t nresults_cap, size_t *nresults_out, char *err, size_t errcap);
int if_wasm_instance_memory_size(const AmWasmInstance *inst, uint32_t mem_index, uint64_t *bytes_out);
uint8_t *if_wasm_instance_memory_data(AmWasmInstance *inst, uint32_t mem_index, uint64_t *bytes_out);
int if_wasm_instance_global_get(const AmWasmInstance *inst, uint32_t global_index, AmWasmValue *out);
int if_wasm_instance_global_set(AmWasmInstance *inst, uint32_t global_index, AmWasmValue value);
int if_wasm_jit_probe(void);
const char *if_wasm_jit_arch(void);
int if_wasm_instance_enable_jit(AmWasmInstance *inst, AmWasmJitCache *cache, size_t *compiled_out, char *err, size_t errcap);
size_t if_wasm_instance_jit_compiled_count(const AmWasmInstance *inst);
size_t if_wasm_instance_jit_memory_bytes(const AmWasmInstance *inst);
void if_wasm_instance_disable_jit(AmWasmInstance *inst);
int if_wasm_instance_enable_jit_budget(AmWasmInstance *inst, AmWasmJitCache *cache, size_t budget_bytes, size_t *compiled_out, char *err, size_t errcap);
int if_wasm_instance_enable_jit_tiered(AmWasmInstance *inst, AmWasmJitCache *cache, uint32_t threshold, size_t budget_bytes, char *err, size_t errcap);
int if_wasm_instance_jit_compile_function(AmWasmInstance *inst, AmWasmJitCache *cache, uint32_t func_index, char *err, size_t errcap);
void if_wasm_instance_jit_set_budget(AmWasmInstance *inst, size_t budget_bytes);
size_t if_wasm_instance_jit_budget(const AmWasmInstance *inst);
uint32_t if_wasm_instance_jit_call_count(const AmWasmInstance *inst, uint32_t func_index);
AmWasmJitCache *if_wasm_jit_cache_create(size_t budget_bytes);
void if_wasm_jit_cache_destroy(AmWasmJitCache *cache);
void if_wasm_jit_cache_stats(const AmWasmJitCache *cache, AmWasmJitCacheStats *out);
int if_wasm_jit_cache_serialize(const AmWasmJitCache *cache, uint8_t **out, size_t *len_out);
int if_wasm_jit_cache_deserialize(const uint8_t *bytes, size_t len, size_t budget_bytes, AmWasmJitCache **out, char *err, size_t errcap);
void if_wasm_free(void *p);
#ifdef __cplusplus
}
#endif
#endif
