# Full 50-export ABI declarations (Fiddle); full ABI in ifcore.h.
# PartInfo is returned by value; check info.size against
# if_part_info_size() before trusting name/version.
require 'fiddle'
require 'fiddle/import'
module IFCore
  extend Fiddle::Importer
  if ENV.key?('IFCORE_LIB') && ENV['IFCORE_LIB'].empty?
    raise 'IFCORE_LIB is set but empty'
  end
  dlload ENV.fetch('IFCORE_LIB', 'libifcore.so')
  PartInfo = struct(['unsigned int size', 'char* name',
                     'unsigned int version'])
  extern 'unsigned int illca_version()'
  extern 'PartInfo illca_info()'
  extern 'unsigned int fin_version()'
  extern 'PartInfo fin_info()'
  extern 'unsigned int if_version()'
  extern 'char* if_version_string()'
  extern 'char* if_error_string(int)'
  extern 'int if_init()'
  extern 'void if_deinit()'
  extern 'int if_is_initialized()'
  extern 'unsigned int if_part_count()'
  extern 'char* if_part_name(unsigned int)'
  extern 'unsigned int if_select_parts(unsigned int)'
  extern 'unsigned int if_selected_parts()'
  extern 'int if_template_register(char*)'
  extern 'unsigned int if_registered_part_count()'
  extern 'void if_cache_record(int)'
  extern 'unsigned long long if_cache_hits()'
  extern 'unsigned long long if_cache_misses()'
  extern 'void if_set_jit(int)'
  extern 'int if_get_jit()'
  extern 'void if_set_memory_limit_mb(unsigned int)'
  extern 'unsigned int if_get_memory_limit_mb()'
  extern 'void if_set_cache_limit_mb(unsigned int)'
  extern 'unsigned int if_get_cache_limit_mb()'
  extern 'void if_set_tor(int)'
  extern 'int if_get_tor()'
  extern 'unsigned int if_part_info_size()'
  extern 'int if_template_answer()'
  extern 'char* if_template_name()'
  extern 'char* if_template_version()'
  extern 'unsigned int if_template_version_code()'
  extern 'PartInfo if_template_info()'
  extern 'unsigned int if_template_capabilities()'
  extern 'int if_template_init()'
  extern 'void if_template_deinit()'
  extern 'int if_template_is_initialized()'
  extern 'unsigned int if_template_init_count()'
  extern 'int if_template_last_error()'
  extern 'void if_template_set_jit(int)'
  extern 'int if_template_get_jit()'
  extern 'void if_template_set_memory_limit_mb(unsigned int)'
  extern 'unsigned int if_template_get_memory_limit_mb()'
  extern 'void if_template_set_cache_limit_mb(unsigned int)'
  extern 'unsigned int if_template_get_cache_limit_mb()'
  extern 'void if_template_set_tor(int)'
  extern 'int if_template_get_tor()'
  extern 'int if_template_eval(char*)'
  extern 'int if_template_eval_into(char*, char*, unsigned long)'
  extern 'int if_template_render(char*, unsigned int, unsigned int)'
  def self.version_string
    ptr = if_version_string
    raise 'if_version_string returned NULL' if ptr.nil? || ptr.null?
    ptr.to_s
  end
  # The raw char* externs truncate at an embedded NUL; these
  # wrappers refuse instead of evaluating a shorter string
  # than the caller wrote.
  def self.checked_string(value)
    unless value.is_a?(String) && !value.include?("\0")
      raise ArgumentError, 'argument must be a String without NUL'
    end
    value
  end
  def self.template_register_checked(name)
    if_template_register(checked_string(name))
  end
  def self.template_eval_checked(script)
    if_template_eval(checked_string(script))
  end
  def self.template_render_checked(url, width, height)
    if_template_render(checked_string(url), width, height)
  end
end
