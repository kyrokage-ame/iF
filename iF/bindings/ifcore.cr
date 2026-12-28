# Full 50-export ABI declarations (ifcore.h).
@[Link("ifcore")]
lib IFCore
  struct PartInfo
    size : UInt32
    name : UInt8*
    version : UInt32
  end
  fun illca_version() : UInt32
  fun illca_info() : PartInfo
  fun fin_version() : UInt32
  fun fin_info() : PartInfo
  fun if_version() : UInt32
  fun if_version_string() : UInt8*
  fun if_error_string(Int32) : UInt8*
  fun if_init() : Int32
  fun if_deinit() : Void
  fun if_is_initialized() : Int32
  fun if_part_count() : UInt32
  fun if_part_name(UInt32) : UInt8*
  fun if_select_parts(UInt32) : UInt32
  fun if_selected_parts() : UInt32
  fun if_template_register(UInt8*) : Int32
  fun if_registered_part_count() : UInt32
  fun if_cache_record(Int32) : Void
  fun if_cache_hits() : UInt64
  fun if_cache_misses() : UInt64
  fun if_set_jit(Int32) : Void
  fun if_get_jit() : Int32
  fun if_set_memory_limit_mb(UInt32) : Void
  fun if_get_memory_limit_mb() : UInt32
  fun if_set_cache_limit_mb(UInt32) : Void
  fun if_get_cache_limit_mb() : UInt32
  fun if_set_tor(Int32) : Void
  fun if_get_tor() : Int32
  fun if_part_info_size() : UInt32
  fun if_template_answer() : Int32
  fun if_template_name() : UInt8*
  fun if_template_version() : UInt8*
  fun if_template_version_code() : UInt32
  fun if_template_info() : PartInfo
  fun if_template_capabilities() : UInt32
  fun if_template_init() : Int32
  fun if_template_deinit() : Void
  fun if_template_is_initialized() : Int32
  fun if_template_init_count() : UInt32
  fun if_template_last_error() : Int32
  fun if_template_set_jit(Int32) : Void
  fun if_template_get_jit() : Int32
  fun if_template_set_memory_limit_mb(UInt32) : Void
  fun if_template_get_memory_limit_mb() : UInt32
  fun if_template_set_cache_limit_mb(UInt32) : Void
  fun if_template_get_cache_limit_mb() : UInt32
  fun if_template_set_tor(Int32) : Void
  fun if_template_get_tor() : Int32
  fun if_template_eval(UInt8*) : Int32
  fun if_template_eval_into(UInt8*, UInt8*, LibC::SizeT) : Int32
  fun if_template_render(UInt8*, UInt32, UInt32) : Int32
end

# A stale library with a different PartInfo layout must fail at
# load, not hand shifted fields to the first info caller.
if sizeof(IFCore::PartInfo) != IFCore.if_part_info_size.to_i64
  raise "if_part_info layout mismatch: lib size " \
        "#{IFCore.if_part_info_size}, binding size " \
        "#{sizeof(IFCore::PartInfo)}"
end
