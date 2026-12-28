<?php
// Full 50-export ABI declarations; full ABI in ifcore.h.
// Requires ext-ffi enabled. Every declared function is callable
// as $ifcore_ffi-><name>(...).
$ifcore_lib = getenv('IFCORE_LIB');
if ($ifcore_lib === '') {
    throw new RuntimeException('IFCORE_LIB is set but empty');
}
$ifcore_ffi = FFI::cdef(
    'typedef struct { unsigned int size; const char* name; unsigned int version; } if_part_info;' .
    'unsigned int illca_version(void);' .
    'if_part_info illca_info(void);' .
    'unsigned int fin_version(void);' .
    'if_part_info fin_info(void);' .
    'unsigned int if_version(void);' .
    'const char* if_version_string(void);' .
    'const char* if_error_string(int);' .
    'int if_init(void);' .
    'void if_deinit(void);' .
    'int if_is_initialized(void);' .
    'unsigned int if_part_count(void);' .
    'const char* if_part_name(unsigned int);' .
    'unsigned int if_select_parts(unsigned int);' .
    'unsigned int if_selected_parts(void);' .
    'int if_template_register(const char*);' .
    'unsigned int if_registered_part_count(void);' .
    'void if_cache_record(int);' .
    'unsigned long long if_cache_hits(void);' .
    'unsigned long long if_cache_misses(void);' .
    'void if_set_jit(int);' .
    'int if_get_jit(void);' .
    'void if_set_memory_limit_mb(unsigned int);' .
    'unsigned int if_get_memory_limit_mb(void);' .
    'void if_set_cache_limit_mb(unsigned int);' .
    'unsigned int if_get_cache_limit_mb(void);' .
    'void if_set_tor(int);' .
    'int if_get_tor(void);' .
    'unsigned int if_part_info_size(void);' .
    'int if_template_answer(void);' .
    'const char* if_template_name(void);' .
    'const char* if_template_version(void);' .
    'unsigned int if_template_version_code(void);' .
    'if_part_info if_template_info(void);' .
    'unsigned int if_template_capabilities(void);' .
    'int if_template_init(void);' .
    'void if_template_deinit(void);' .
    'int if_template_is_initialized(void);' .
    'unsigned int if_template_init_count(void);' .
    'int if_template_last_error(void);' .
    'void if_template_set_jit(int);' .
    'int if_template_get_jit(void);' .
    'void if_template_set_memory_limit_mb(unsigned int);' .
    'unsigned int if_template_get_memory_limit_mb(void);' .
    'void if_template_set_cache_limit_mb(unsigned int);' .
    'unsigned int if_template_get_cache_limit_mb(void);' .
    'void if_template_set_tor(int);' .
    'int if_template_get_tor(void);' .
    'int if_template_eval(const char*);' .
    'int if_template_eval_into(const char*, char*, size_t);' .
    'int if_template_render(const char*, unsigned int, unsigned int);',
    $ifcore_lib === false ? 'libifcore.so' : $ifcore_lib);
// A stale library with a different PartInfo layout must fail at
// load, not hand shifted fields to the first info caller.
if (FFI::sizeof($ifcore_ffi->type('if_part_info'))
        !== $ifcore_ffi->if_part_info_size()) {
    throw new RuntimeException('if_part_info layout mismatch');
}
function ifcore_illca_version(): int {
    global $ifcore_ffi;
    return $ifcore_ffi->illca_version();
}
function ifcore_fin_version(): int {
    global $ifcore_ffi;
    return $ifcore_ffi->fin_version();
}
function ifcore_template_answer(): int {
    global $ifcore_ffi;
    return $ifcore_ffi->if_template_answer();
}
