#ifndef IF_MEMORY_H
#define IF_MEMORY_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct IllcaMem IllcaMem;
typedef enum {
    IF_MEM_CAT_GENERIC = 0,
    IF_MEM_CAT_DOM = 1,
    IF_MEM_CAT_JS = 2,
    IF_MEM_CAT_CSS = 3,
    IF_MEM_CAT_LAYOUT = 4,
    IF_MEM_CAT_IMAGE = 5,
    IF_MEM_CAT_CACHE = 6,
    IF_MEM_CAT_CODE = 7
} IllcaMemCategory;
typedef enum {
    IF_PRESSURE_NORMAL = 0,
    IF_PRESSURE_CAUTION = 1,
    IF_PRESSURE_TIGHT = 2,
    IF_PRESSURE_EMERGENCY = 3
} IllcaPressure;
typedef enum {
    IF_DEGRADE_DROP_CACHES = 0,
    IF_DEGRADE_IMAGE_DOWNSCALE = 1,
    IF_DEGRADE_FREEZE_BACKGROUND = 2,
    IF_DEGRADE_GC = 3,
    IF_DEGRADE_CODE_CACHE_EVICT = 4,
    IF_DEGRADE_EMERGENCY = 5
} IllcaDegradeStage;
typedef size_t (*IllcaDegradeFn)(void *ud, int stage, size_t needed);

IllcaMem *if_mem_new(size_t global_budget, size_t reserve_bytes);
size_t if_mem_destroy(IllcaMem *mem);
void *if_mem_alloc(IllcaMem *mem, size_t size, size_t align, int category);
void *if_mem_alloc_ex(IllcaMem *mem, size_t size, size_t align, int category, uint32_t tab, uint32_t origin);
void *if_mem_alloc_zero(IllcaMem *mem, size_t size, size_t align, int category);
void if_mem_free(IllcaMem *mem, void *ptr);
void *if_mem_realloc(IllcaMem *mem, void *ptr, size_t new_size);
char *if_mem_strdup(IllcaMem *mem, const char *s, int category);
void if_mem_set_global_budget(IllcaMem *mem, size_t budget);
int if_mem_set_category_budget(IllcaMem *mem, int category, size_t budget);
int if_mem_set_tab_budget(IllcaMem *mem, uint32_t tab, size_t budget);
int if_mem_set_origin_budget(IllcaMem *mem, uint32_t origin, size_t budget);
typedef struct {
    size_t used;
    size_t peak;
    size_t budget;
    size_t live_count;
    size_t alloc_count;
    size_t free_count;
    size_t failed_count;
    size_t reserve_used;
    size_t reserve_capacity;
    size_t instance_count;
    size_t category_used[8];
    size_t category_peak[8];
    size_t category_budget[8];
} IllcaMemStats;
size_t if_mem_used(IllcaMem *mem);
size_t if_mem_budget(IllcaMem *mem);
int if_mem_stats(IllcaMem *mem, IllcaMemStats *out);
int if_mem_global_stats(IllcaMemStats *out);
size_t if_mem_global_used(void);
size_t if_mem_global_peak(void);
void if_mem_global_reset_peak(void);
size_t if_mem_peak(IllcaMem *mem);
void if_mem_reset_peak(IllcaMem *mem);
size_t if_mem_live_count(IllcaMem *mem);
size_t if_mem_alloc_count(IllcaMem *mem);
size_t if_mem_free_count(IllcaMem *mem);
size_t if_mem_failed_count(IllcaMem *mem);
size_t if_mem_invalid_free_count(IllcaMem *mem);
size_t if_mem_category_used(IllcaMem *mem, int category);
size_t if_mem_category_peak(IllcaMem *mem, int category);
size_t if_mem_category_count(IllcaMem *mem, int category);
size_t if_mem_tab_used(IllcaMem *mem, uint32_t tab);
size_t if_mem_tab_peak(IllcaMem *mem, uint32_t tab);
size_t if_mem_origin_used(IllcaMem *mem, uint32_t origin);
size_t if_mem_origin_peak(IllcaMem *mem, uint32_t origin);
int if_mem_pressure(IllcaMem *mem);
int if_mem_set_degrade(IllcaMem *mem, int stage, IllcaDegradeFn fn, void *ud);
size_t if_mem_degrade_calls(IllcaMem *mem, int stage);
size_t if_mem_degrade_runs(IllcaMem *mem);
size_t if_mem_relieve(IllcaMem *mem, size_t needed);
size_t if_mem_signal_pressure(IllcaMem *mem, int level);
void if_mem_set_fail_at(IllcaMem *mem, size_t n);
void if_mem_set_fail_every(IllcaMem *mem, size_t n);
void if_mem_set_fail_permille(IllcaMem *mem, uint32_t permille, uint64_t seed);
size_t if_mem_injected_count(IllcaMem *mem);
void *if_mem_reserve_alloc(IllcaMem *mem, size_t size, size_t align);
size_t if_mem_reserve_used(IllcaMem *mem);
size_t if_mem_reserve_capacity(IllcaMem *mem);
size_t if_mem_reserve_live(IllcaMem *mem);
void if_mem_set_reserve_fallback(IllcaMem *mem, bool enabled);
int if_mem_reserve_reset(IllcaMem *mem);

typedef struct IllcaPool IllcaPool;
typedef void (*IllcaPoolIterFn)(uint32_t handle, void *elem, void *ud);
IllcaPool *if_pool_new(size_t elem_size);
void if_pool_destroy(IllcaPool *pool);
uint32_t if_pool_alloc(IllcaPool *pool);
void *if_pool_get(IllcaPool *pool, uint32_t handle);
bool if_pool_free(IllcaPool *pool, uint32_t handle);
size_t if_pool_count(IllcaPool *pool);
size_t if_pool_capacity(IllcaPool *pool);
size_t if_pool_elem_size(IllcaPool *pool);
void if_pool_foreach(IllcaPool *pool, IllcaPoolIterFn fn, void *ud);

typedef struct IllcaIntern IllcaIntern;
IllcaIntern *if_intern_new(void);
void if_intern_destroy(IllcaIntern *intern);
const char *if_intern_n(IllcaIntern *intern, const char *data, size_t len);
const char *if_intern(IllcaIntern *intern, const char *s);
const char *if_intern_with_id(IllcaIntern *intern, const char *data, size_t len, uint32_t *out_id);
const char *if_intern_lookup_n(IllcaIntern *intern, const char *data, size_t len);
uint32_t if_intern_id_of_n(IllcaIntern *intern, const char *data, size_t len);
size_t if_intern_count(IllcaIntern *intern);
size_t if_intern_bytes(IllcaIntern *intern);

typedef struct IllcaStyleCache IllcaStyleCache;
IllcaStyleCache *if_style_cache_new(void);
void if_style_cache_destroy(IllcaStyleCache *cache);
const void *if_style_intern(IllcaStyleCache *cache, const uint8_t *data, size_t len);
const void *if_style_retain(IllcaStyleCache *cache, const void *ptr);
bool if_style_release(IllcaStyleCache *cache, const void *ptr);
uint32_t if_style_refcount(IllcaStyleCache *cache, const void *ptr);
size_t if_style_cache_count(IllcaStyleCache *cache);
size_t if_style_cache_hits(IllcaStyleCache *cache);
size_t if_style_cache_misses(IllcaStyleCache *cache);
size_t if_style_cache_bytes_saved(IllcaStyleCache *cache);

typedef struct {
    uint8_t tag;
    uint8_t data[23];
} IllcaSso;
void if_sso_init(IllcaSso *s);
void if_sso_free(IllcaSso *s);
size_t if_sso_len(const IllcaSso *s);
bool if_sso_is_small(const IllcaSso *s);
const char *if_sso_cstr(const IllcaSso *s);
int if_sso_set(IllcaSso *s, const char *data, size_t len);
int if_sso_set_cstr(IllcaSso *s, const char *data);
int if_sso_append(IllcaSso *s, const char *data, size_t len);
bool if_sso_eq(const IllcaSso *a, const IllcaSso *b);
bool if_sso_eq_cstr(const IllcaSso *a, const char *b);
uint32_t if_sso_hash(const IllcaSso *s);
int if_sso_copy(IllcaSso *dst, const IllcaSso *src);

typedef enum {
    IF_VALUE_DOUBLE = 0,
    IF_VALUE_INT32 = 1,
    IF_VALUE_BOOL = 2,
    IF_VALUE_NULL = 3,
    IF_VALUE_UNDEFINED = 4,
    IF_VALUE_OBJECT = 5,
    IF_VALUE_STRING = 6,
    IF_VALUE_SYMBOL = 7
} IllcaValueTag;
uint64_t if_value_from_double(double d);
double if_value_to_double(uint64_t v);
bool if_value_is_double(uint64_t v);
int if_value_tag(uint64_t v);
uint64_t if_value_from_int32(int32_t n);
bool if_value_to_int32(uint64_t v, int32_t *out);
uint64_t if_value_from_bool(bool b);
bool if_value_to_bool(uint64_t v, bool *out);
uint64_t if_value_null(void);
uint64_t if_value_undefined(void);
uint64_t if_value_from_object_handle(uint32_t handle);
uint32_t if_value_object_handle(uint64_t v);
uint64_t if_value_from_string_id(uint32_t id);
uint32_t if_value_string_id(uint64_t v);
uint64_t if_value_from_symbol_id(uint32_t id);
uint32_t if_value_symbol_id(uint64_t v);
bool if_value_is_truthy(uint64_t v);
bool if_value_equals(uint64_t a, uint64_t b);

typedef struct IllcaGc IllcaGc;
typedef struct IllcaGcObject IllcaGcObject;
typedef struct IllcaGcWeak IllcaGcWeak;
typedef void (*IllcaGcFinalizerFn)(void *ud, int64_t payload);
typedef struct {
    size_t alloc_count;
    size_t failed_count;
    size_t minor_count;
    size_t major_count;
    size_t copied_count;
    size_t promoted_count;
    size_t reclaimed_young_count;
    size_t swept_count;
    size_t finalized_count;
    size_t weak_cleared_count;
    size_t mark_steps;
    size_t young_used;
    size_t young_capacity;
    size_t young_count;
    size_t old_count;
    size_t old_bytes;
    size_t root_count;
    size_t remembered_count;
} IllcaGcStats;

IllcaGc *if_gc_new(size_t young_bytes);
void if_gc_destroy(IllcaGc *gc);
IllcaGcObject *if_gc_alloc(IllcaGc *gc, uint32_t kind, uint32_t slot_count, int64_t payload);
IllcaGcObject *if_gc_alloc_leaf(IllcaGc *gc, int64_t payload);
int if_gc_root_add(IllcaGc *gc, IllcaGcObject **slot);
bool if_gc_root_remove(IllcaGc *gc, IllcaGcObject **slot);
size_t if_gc_root_count(IllcaGc *gc);
int if_gc_set_slot(IllcaGc *gc, IllcaGcObject *obj, uint32_t index, IllcaGcObject *value);
IllcaGcObject *if_gc_get_slot(IllcaGc *gc, IllcaGcObject *obj, uint32_t index);
int64_t if_gc_payload(IllcaGcObject *obj);
void if_gc_set_payload(IllcaGcObject *obj, int64_t payload);
uint32_t if_gc_kind(IllcaGcObject *obj);
uint32_t if_gc_slot_count(IllcaGcObject *obj);
int if_gc_generation(IllcaGcObject *obj);
uint32_t if_gc_age(IllcaGcObject *obj);
void if_gc_set_promotion_age(IllcaGc *gc, uint32_t age);
int if_gc_collect_minor(IllcaGc *gc);
int if_gc_collect_major(IllcaGc *gc);
int if_gc_major_begin(IllcaGc *gc);
bool if_gc_major_step(IllcaGc *gc, size_t budget);
bool if_gc_is_marking(IllcaGc *gc);
IllcaGcWeak *if_gc_weak_new(IllcaGc *gc, IllcaGcObject *target);
IllcaGcObject *if_gc_weak_get(IllcaGcWeak *weak);
void if_gc_weak_set(IllcaGcWeak *weak, IllcaGcObject *target);
void if_gc_weak_free(IllcaGcWeak *weak);
int if_gc_set_finalizer(IllcaGc *gc, IllcaGcObject *obj, IllcaGcFinalizerFn fn, void *ud);
int if_gc_stats(IllcaGc *gc, IllcaGcStats *out);
size_t if_gc_young_used(IllcaGc *gc);
size_t if_gc_young_capacity(IllcaGc *gc);
size_t if_gc_old_count(IllcaGc *gc);
size_t if_gc_old_bytes(IllcaGc *gc);
size_t if_gc_remembered_count(IllcaGc *gc);

typedef struct {
    size_t swept_bytes;
    size_t reclaimed_young_bytes;
    size_t heap_bytes;
    size_t aux_bytes;
    size_t limit;
    size_t injected_count;
    size_t weak_count;
    size_t finalizer_count;
    bool marking;
    bool destroy_pending;
} IllcaGcStats2;
void *if_mem_alloc_zero_ex(IllcaMem *, size_t, size_t, int, uint32_t, uint32_t);
void *if_mem_realloc_ex(IllcaMem *, void *, size_t, size_t, int, uint32_t, uint32_t);
char *if_mem_strdup_ex(IllcaMem *, const char *, int, uint32_t, uint32_t);
char *if_mem_strndup_ex(IllcaMem *, const char *, size_t, int, uint32_t, uint32_t);
int if_mem_category_pressure(IllcaMem *, int);
int if_mem_tab_pressure(IllcaMem *, uint32_t);
int if_mem_origin_pressure(IllcaMem *, uint32_t);
size_t if_mem_overhead_bytes(IllcaMem *);
size_t if_mem_category_budget(IllcaMem *, int);
size_t if_mem_tab_budget(IllcaMem *, uint32_t);
size_t if_mem_origin_budget(IllcaMem *, uint32_t);
uint32_t if_mem_add_degrade(IllcaMem *, int, IllcaDegradeFn, void *);
bool if_mem_remove_degrade(IllcaMem *, uint32_t);
size_t if_mem_degrade_handler_count(IllcaMem *, int);
size_t if_mem_clear_degrade(IllcaMem *, int);
uint32_t if_mem_register_cache_evictor(IllcaMem *, IllcaDegradeFn, void *);
uint32_t if_mem_register_image_downscale(IllcaMem *, IllcaDegradeFn, void *);
uint32_t if_mem_register_background_freeze(IllcaMem *, IllcaDegradeFn, void *);
uint32_t if_mem_register_code_cache_evictor(IllcaMem *, IllcaDegradeFn, void *);
uint32_t if_mem_register_gc(IllcaMem *, IllcaGc *);
IllcaPool *if_pool_new_ex(size_t, IllcaMem *, int, uint32_t, uint32_t);
size_t if_pool_bytes(IllcaPool *);
size_t if_pool_trim(IllcaPool *);
size_t if_pool_degrade_cb(void *, int, size_t);
IllcaIntern *if_intern_new_ex(IllcaMem *, int, uint32_t, uint32_t);
size_t if_intern_capacity_bytes(IllcaIntern *);
size_t if_intern_clear(IllcaIntern *);
size_t if_intern_degrade_cb(void *, int, size_t);
IllcaStyleCache *if_style_cache_new_ex(IllcaMem *, int, uint32_t, uint32_t);
size_t if_style_cache_capacity_bytes(IllcaStyleCache *);
size_t if_style_cache_clear(IllcaStyleCache *);
size_t if_style_cache_degrade_cb(void *, int, size_t);
int if_sso_set_ex(IllcaSso *, IllcaMem *, int, uint32_t, uint32_t, const char *, size_t);
int if_sso_set_cstr_ex(IllcaSso *, IllcaMem *, int, uint32_t, uint32_t, const char *);
int if_sso_append_ex(IllcaSso *, IllcaMem *, int, uint32_t, uint32_t, const char *, size_t);
int if_sso_copy_ex(IllcaSso *, IllcaMem *, int, uint32_t, uint32_t, const IllcaSso *);
void if_sso_free_ex(IllcaSso *, IllcaMem *);
bool if_sso_is_accounted(const IllcaSso *);
size_t if_sso_accounted_bytes(const IllcaSso *);
size_t if_sso_heap_bytes(const IllcaSso *);
IllcaGc *if_gc_new_ex(size_t, IllcaMem *, int, uint32_t, uint32_t);
size_t if_gc_degrade_cb(void *, int, size_t);
size_t if_gc_heap_bytes(IllcaGc *);
size_t if_gc_accounted_bytes(IllcaGc *);
bool if_gc_is_accounted(IllcaGc *);
size_t if_gc_relieve(IllcaGc *, int);
void if_gc_set_limit(IllcaGc *, size_t);
size_t if_gc_limit(IllcaGc *);
void if_gc_set_old_threshold(IllcaGc *, size_t);
void if_gc_set_fail_at(IllcaGc *, size_t);
void if_gc_set_fail_every(IllcaGc *, size_t);
void if_gc_set_fail_permille(IllcaGc *, uint32_t, uint64_t);
size_t if_gc_injected_count(IllcaGc *);
size_t if_gc_weak_count(IllcaGc *);
size_t if_gc_finalizer_count(IllcaGc *);
int if_gc_stats2(IllcaGc *, IllcaGcStats2 *);

#ifdef __cplusplus
}
#endif
#endif
