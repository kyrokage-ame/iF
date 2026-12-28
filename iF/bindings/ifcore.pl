# Full 50-export ABI declarations (FFI::Platypus); full ABI
# in ifcore.h. PartInfo returns by value as a record.
use strict;
use warnings;
use FFI::Platypus;
package IFCore::PartInfo {
  use FFI::Platypus::Record;
  record_layout_1(uint32 => 'size', string => 'name',
                  uint32 => 'version');
}
package IFCore;
die "IFCORE_LIB is set but empty\n"
  if defined $ENV{IFCORE_LIB} && $ENV{IFCORE_LIB} eq '';
my $ffi = FFI::Platypus->new(api => 2,
                             lib => $ENV{IFCORE_LIB} // 'libifcore.so');
$ffi->type('record(IFCore::PartInfo)' => 'part_info');
$ffi->attach(illca_version => [] => 'uint32');
$ffi->attach(illca_info => [] => 'part_info');
$ffi->attach(fin_version => [] => 'uint32');
$ffi->attach(fin_info => [] => 'part_info');
$ffi->attach(if_version => [] => 'uint32');
$ffi->attach(if_version_string => [] => 'string');
$ffi->attach(if_error_string => ['int'] => 'string');
$ffi->attach(if_init => [] => 'int');
$ffi->attach(if_deinit => [] => 'void');
$ffi->attach(if_is_initialized => [] => 'int');
$ffi->attach(if_part_count => [] => 'uint32');
$ffi->attach(if_part_name => ['uint32'] => 'string');
$ffi->attach(if_select_parts => ['uint32'] => 'uint32');
$ffi->attach(if_selected_parts => [] => 'uint32');
$ffi->attach(if_template_register => ['string'] => 'int');
$ffi->attach(if_registered_part_count => [] => 'uint32');
$ffi->attach(if_cache_record => ['int'] => 'void');
$ffi->attach(if_cache_hits => [] => 'uint64');
$ffi->attach(if_cache_misses => [] => 'uint64');
$ffi->attach(if_set_jit => ['int'] => 'void');
$ffi->attach(if_get_jit => [] => 'int');
$ffi->attach(if_set_memory_limit_mb => ['uint32'] => 'void');
$ffi->attach(if_get_memory_limit_mb => [] => 'uint32');
$ffi->attach(if_set_cache_limit_mb => ['uint32'] => 'void');
$ffi->attach(if_get_cache_limit_mb => [] => 'uint32');
$ffi->attach(if_set_tor => ['int'] => 'void');
$ffi->attach(if_get_tor => [] => 'int');
$ffi->attach(if_part_info_size => [] => 'uint32');
$ffi->attach(if_template_answer => [] => 'int');
$ffi->attach(if_template_name => [] => 'string');
$ffi->attach(if_template_version => [] => 'string');
$ffi->attach(if_template_version_code => [] => 'uint32');
$ffi->attach(if_template_info => [] => 'part_info');
$ffi->attach(if_template_capabilities => [] => 'uint32');
$ffi->attach(if_template_init => [] => 'int');
$ffi->attach(if_template_deinit => [] => 'void');
$ffi->attach(if_template_is_initialized => [] => 'int');
$ffi->attach(if_template_init_count => [] => 'uint32');
$ffi->attach(if_template_last_error => [] => 'int');
$ffi->attach(if_template_set_jit => ['int'] => 'void');
$ffi->attach(if_template_get_jit => [] => 'int');
$ffi->attach(if_template_set_memory_limit_mb => ['uint32'] => 'void');
$ffi->attach(if_template_get_memory_limit_mb => [] => 'uint32');
$ffi->attach(if_template_set_cache_limit_mb => ['uint32'] => 'void');
$ffi->attach(if_template_get_cache_limit_mb => [] => 'uint32');
$ffi->attach(if_template_set_tor => ['int'] => 'void');
$ffi->attach(if_template_get_tor => [] => 'int');
$ffi->attach(if_template_eval => ['string'] => 'int');
$ffi->attach(if_template_eval_into => ['string', 'opaque', 'size_t'] => 'int');
$ffi->attach(if_template_render => ['string', 'uint32', 'uint32'] => 'int');
1;
