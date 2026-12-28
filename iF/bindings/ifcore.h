#ifndef IFCORE_H
#define IFCORE_H
#include <stdint.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
/* iF v0.1a1 C ABI. Result codes: 0 = success, negative = failure. */
#define IF_OK 0
#define IF_ERR_INVALID (-1)
#define IF_ERR_NOT_INITIALIZED (-2)
#define IF_ERR_NOT_IMPLEMENTED (-3)
#define IF_ERR_OUT_OF_MEMORY (-4)
#define IF_ERR_NETWORK (-5)
#define IF_ERR_TIMEOUT (-6)
#define IF_ERR_CANCELLED (-7)
#define IF_ERR_UNSUPPORTED (-8)
#define IF_CAP_EVAL (1u << 0)
#define IF_CAP_RENDER (1u << 1)
#define IF_CAP_TOR (1u << 2)
#define IF_CAP_JIT (1u << 3)
/* size is sizeof(if_part_info) as built into the library; callers must
   check it (and if_part_info_size()) before trusting later fields, so a
   future layout change fails loudly instead of reading shifted fields. */
typedef struct {
    uint32_t size;
    const char* name;
    uint32_t version;
} if_part_info;
/* The mirror layout every binding assumes, checked at compile
   time where the language allows it. */
#if defined(__cplusplus)
#define IF_LAYOUT_ASSERT(cond, msg) static_assert(cond, msg)
#elif defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
#define IF_LAYOUT_ASSERT(cond, msg) _Static_assert(cond, msg)
#endif
#ifdef IF_LAYOUT_ASSERT
IF_LAYOUT_ASSERT(offsetof(if_part_info, size) == 0,
                 "if_part_info.size must be first");
IF_LAYOUT_ASSERT(offsetof(if_part_info, name) == sizeof(void*),
                 "if_part_info.name must follow size");
IF_LAYOUT_ASSERT(offsetof(if_part_info, version) ==
                     offsetof(if_part_info, name) + sizeof(void*),
                 "if_part_info.version must follow name");
#undef IF_LAYOUT_ASSERT
#endif
uint32_t illca_version(void);
if_part_info illca_info(void);
uint32_t fin_version(void);
if_part_info fin_info(void);
uint32_t if_version(void);
const char* if_version_string(void);
const char* if_error_string(int code);
int if_init(void);
void if_deinit(void);
int if_is_initialized(void);
uint32_t if_part_count(void);
/* NULL when index >= if_part_count(). */
const char* if_part_name(uint32_t index);
/* Bits at or above if_part_count() are masked off; the return
   value is the effective mask actually stored. */
uint32_t if_select_parts(uint32_t mask);
uint32_t if_selected_parts(void);
/* name: 1..126 chars, no control characters. Built-in part
   names (see if_part_name) and duplicates are refused with
   IF_ERR_INVALID; at most 64 registrations are retained,
   beyond that IF_ERR_OUT_OF_MEMORY. */
int if_template_register(const char* name);
uint32_t if_registered_part_count(void);
void if_cache_record(int hit);
uint64_t if_cache_hits(void);
uint64_t if_cache_misses(void);
void if_set_jit(int on);
int if_get_jit(void);
void if_set_memory_limit_mb(uint32_t mb);
uint32_t if_get_memory_limit_mb(void);
void if_set_cache_limit_mb(uint32_t mb);
uint32_t if_get_cache_limit_mb(void);
void if_set_tor(int on);
int if_get_tor(void);
uint32_t if_part_info_size(void);
int if_template_answer(void);
const char* if_template_name(void);
const char* if_template_version(void);
uint32_t if_template_version_code(void);
if_part_info if_template_info(void);
uint32_t if_template_capabilities(void);
int if_template_init(void);
void if_template_deinit(void);
int if_template_is_initialized(void);
uint32_t if_template_init_count(void);
int if_template_last_error(void);
void if_template_set_jit(int on);
int if_template_get_jit(void);
void if_template_set_memory_limit_mb(uint32_t mb);
uint32_t if_template_get_memory_limit_mb(void);
void if_template_set_cache_limit_mb(uint32_t mb);
uint32_t if_template_get_cache_limit_mb(void);
void if_template_set_tor(int on);
int if_template_get_tor(void);
/* NULL script/url is IF_ERR_INVALID, never a dereference; an
   unimplemented hook is IF_ERR_NOT_IMPLEMENTED, never a fake
   success. eval_into writes at most out_len bytes including
   the NUL and returns the byte count needed excluding the
   NUL, so a return >= out_len means truncated and retryable;
   NULL out with out_len 0 is a pure size query, and every
   error path leaves a valid buffer as the empty string. */
int if_template_eval(const char* script);
int if_template_eval_into(const char* script, char* out, size_t out_len);
int if_template_render(const char* url, uint32_t width, uint32_t height);
/* PartInfo out-parameter wrappers (not part of the 50-export
   core ABI): for FFI layers that cannot return structs by
   value. out must point at writable if_part_info storage;
   returns IF_OK or IF_ERR_INVALID for NULL. */
int if_illca_info_into(if_part_info* out);
int if_fin_info_into(if_part_info* out);
int if_template_info_into(if_part_info* out);
/* DOM/CSS/JS/Wasm/media/network/Tor/FTP/PDF/extension hosts: declared in the full core, not in libifcore yet. */
#ifdef __cplusplus
}
#endif
#endif
