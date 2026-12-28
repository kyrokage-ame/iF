#ifndef IF_JIT2_H
#define IF_JIT2_H

#include "illca.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    IF_ARCH_X86 = 1,
    IF_ARCH_ARMV7 = 2,
    IF_ARCH_THUMB2 = 3,
    IF_ARCH_RISCV64 = 4,
    IF_ARCH_LOONGARCH64 = 5
} IllcaArch;

int if_jit_emit_x86(const IllcaBcProgram *prog, IllcaBuf *out_code);
int if_jit_emit_armv7(const IllcaBcProgram *prog, IllcaBuf *out_code);
int if_jit_emit_thumb2(const IllcaBcProgram *prog, IllcaBuf *out_code);
int if_jit_emit_riscv64(const IllcaBcProgram *prog, IllcaBuf *out_code);
int if_jit_emit_loongarch64(const IllcaBcProgram *prog, IllcaBuf *out_code);
int if_jit_emit_arch(int arch, const IllcaBcProgram *prog, IllcaBuf *out_code);
const char *if_jit_arch_name(int arch);

typedef enum {
    IF_OPT_HOST = 0,
    IF_OPT_X86_64 = 1,
    IF_OPT_ARM64 = 2
} IllcaOptArch;

typedef struct {
    size_t ir_instrs;
    size_t ssa_nodes;
    size_t nodes_after;
    size_t folded;
    size_t algebraic;
    size_t cse_merged;
    size_t dce_removed;
    size_t licm_hoisted;
    size_t spills;
    size_t regs_used;
    size_t code_bytes;
    size_t deopt_entries;
    size_t blocks;
} IllcaOptStats;

typedef struct IllcaOptCode IllcaOptCode;
typedef double (*IllcaOptFn)(const double *args);
typedef double (*IllcaOsrFn)(const double *args, const double *state);
int if_opt_compile(const IllcaBcProgram *prog, int arch, IllcaOptCode **out, IllcaOptStats *stats);
IllcaOptFn if_opt_fn(const IllcaOptCode *code);
int if_opt_code_bytes(const IllcaOptCode *code, const unsigned char **out_ptr, size_t *out_len);
int if_opt_stats(const IllcaOptCode *code, IllcaOptStats *out);
size_t if_opt_deopt_count(const IllcaOptCode *code);
int if_opt_deopt_entry(const IllcaOptCode *code, size_t idx, int *ir_pc, size_t *code_off, int *locals_loc, size_t locals_cap, int *stack_loc, size_t stack_cap, size_t *depth_out);
int if_opt_osr_offset(const IllcaOptCode *code, int ir_pc, size_t *out_off);
IllcaOsrFn if_opt_osr_fn(const IllcaOptCode *code, int ir_pc);
size_t if_opt_frame_slots(const IllcaOptCode *code);
void if_opt_destroy(IllcaOptCode *code);

typedef struct {
    uint64_t hits;
    uint64_t misses;
    uint64_t inserts;
    uint64_t evictions;
    size_t entries;
    size_t capacity;
    bool megamorphic;
} IllcaIcStats;

typedef struct IllcaIc IllcaIc;
IllcaIc *if_ic_new(size_t capacity);
bool if_ic_lookup(IllcaIc *ic, uint64_t shape, size_t *handler_out);
int if_ic_insert(IllcaIc *ic, uint64_t shape, size_t handler);
void if_ic_invalidate(IllcaIc *ic, uint64_t shape);
void if_ic_clear(IllcaIc *ic);
int if_ic_stats(const IllcaIc *ic, IllcaIcStats *out);
void if_ic_destroy(IllcaIc *ic);

typedef struct {
    uint64_t hits;
    uint64_t misses;
    uint64_t puts;
    uint64_t evictions;
    size_t entries;
    size_t bytes;
    size_t budget;
} IllcaCodeCacheStats;

typedef struct IllcaCodeCache IllcaCodeCache;
IllcaCodeCache *if_code_cache_new(size_t budget);
int if_code_cache_put(IllcaCodeCache *cache, uint64_t key, const unsigned char *code, size_t len);
bool if_code_cache_get(IllcaCodeCache *cache, uint64_t key, const unsigned char **out_ptr, size_t *out_len);
int if_code_cache_pin(IllcaCodeCache *cache, uint64_t key, bool pin);
int if_code_cache_remove(IllcaCodeCache *cache, uint64_t key);
int if_code_cache_stats(const IllcaCodeCache *cache, IllcaCodeCacheStats *out);
void if_code_cache_destroy(IllcaCodeCache *cache);

typedef struct IllcaRegex IllcaRegex;
int if_regex_compile(const char *pattern, IllcaRegex **out, char *err, size_t errcap);
void if_regex_destroy(IllcaRegex *re);
size_t if_regex_ngroups(const IllcaRegex *re);
size_t if_regex_nfa_size(const IllcaRegex *re);
int if_regex_match_interp(IllcaRegex *re, const char *s, size_t len, size_t *caps, size_t caps_cap);
int if_regex_jit_emit(IllcaRegex *re, int arch, IllcaBuf *out_code);
int if_regex_jit_compile(IllcaRegex *re);
int if_regex_match_jit(IllcaRegex *re, const char *s, size_t len, size_t *caps, size_t caps_cap);

#ifdef __cplusplus
}
#endif
#endif
