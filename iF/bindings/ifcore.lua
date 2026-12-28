-- Full 50-export ABI declarations (LuaJIT FFI); full ABI in
-- ifcore.h. The returned table exposes lib, so every declared
-- function is callable as lib.<name>(...).
local ffi = require('ffi')
ffi.cdef[[
typedef struct { unsigned int size; const char* name; unsigned int version; } if_part_info;
unsigned int illca_version(void);
if_part_info illca_info(void);
unsigned int fin_version(void);
if_part_info fin_info(void);
unsigned int if_version(void);
const char* if_version_string(void);
const char* if_error_string(int);
int if_init(void);
void if_deinit(void);
int if_is_initialized(void);
unsigned int if_part_count(void);
const char* if_part_name(unsigned int);
unsigned int if_select_parts(unsigned int);
unsigned int if_selected_parts(void);
int if_template_register(const char*);
unsigned int if_registered_part_count(void);
void if_cache_record(int);
unsigned long long if_cache_hits(void);
unsigned long long if_cache_misses(void);
void if_set_jit(int);
int if_get_jit(void);
void if_set_memory_limit_mb(unsigned int);
unsigned int if_get_memory_limit_mb(void);
void if_set_cache_limit_mb(unsigned int);
unsigned int if_get_cache_limit_mb(void);
void if_set_tor(int);
int if_get_tor(void);
unsigned int if_part_info_size(void);
int if_template_answer(void);
const char* if_template_name(void);
const char* if_template_version(void);
unsigned int if_template_version_code(void);
if_part_info if_template_info(void);
unsigned int if_template_capabilities(void);
int if_template_init(void);
void if_template_deinit(void);
int if_template_is_initialized(void);
unsigned int if_template_init_count(void);
int if_template_last_error(void);
void if_template_set_jit(int);
int if_template_get_jit(void);
void if_template_set_memory_limit_mb(unsigned int);
unsigned int if_template_get_memory_limit_mb(void);
void if_template_set_cache_limit_mb(unsigned int);
unsigned int if_template_get_cache_limit_mb(void);
void if_template_set_tor(int);
int if_template_get_tor(void);
int if_template_eval(const char*);
int if_template_eval_into(const char*, char*, size_t);
int if_template_render(const char*, unsigned int, unsigned int);
]]
local lib_path = os.getenv('IFCORE_LIB')
if lib_path == '' then error('IFCORE_LIB is set but empty') end
local lib = ffi.load(lib_path or 'ifcore')
if lib.if_part_info_size() ~= ffi.sizeof('if_part_info') then
  error('if_part_info layout mismatch with libifcore')
end
return {
  lib = lib,
  illca_version = function() return lib.illca_version() end,
  fin_version = function() return lib.fin_version() end,
  if_version = function() return lib.if_version() end,
  template_answer = function() return lib.if_template_answer() end,
}
