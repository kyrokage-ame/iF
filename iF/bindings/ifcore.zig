// Full iF C ABI (v0.1a1), mirroring ifcore.h. Link libifcore.
pub const OK: c_int = 0;
pub const ERR_INVALID: c_int = -1;
pub const ERR_NOT_INITIALIZED: c_int = -2;
pub const ERR_NOT_IMPLEMENTED: c_int = -3;
pub const ERR_OUT_OF_MEMORY: c_int = -4;
pub const ERR_NETWORK: c_int = -5;
pub const ERR_TIMEOUT: c_int = -6;
pub const ERR_CANCELLED: c_int = -7;
pub const ERR_UNSUPPORTED: c_int = -8;
pub const CAP_EVAL: u32 = 1 << 0;
pub const CAP_RENDER: u32 = 1 << 1;
pub const CAP_TOR: u32 = 1 << 2;
pub const CAP_JIT: u32 = 1 << 3;
pub const PartInfo = extern struct {
    size: u32,
    name: [*:0]const u8,
    version: u32,
};
comptime {
    // Mirror of abi.PartInfo: fail the build if this copy drifts
    // from the library layout instead of reading shifted fields.
    if (@offsetOf(PartInfo, "size") != 0 or
        @offsetOf(PartInfo, "name") != @alignOf([*:0]const u8) or
        @offsetOf(PartInfo, "version") !=
            @offsetOf(PartInfo, "name") + @sizeOf([*:0]const u8))
        @compileError("PartInfo layout drift from abi.PartInfo");
}
pub extern fn illca_version() u32;
pub extern fn illca_info() PartInfo;
pub extern fn fin_version() u32;
pub extern fn fin_info() PartInfo;
pub extern fn if_version() u32;
pub extern fn if_version_string() [*:0]const u8;
pub extern fn if_error_string(code: c_int) [*:0]const u8;
pub extern fn if_init() c_int;
pub extern fn if_deinit() void;
pub extern fn if_is_initialized() c_int;
pub extern fn if_part_count() u32;
pub extern fn if_part_name(index: u32) ?[*:0]const u8;
pub extern fn if_select_parts(mask: u32) u32;
pub extern fn if_selected_parts() u32;
pub extern fn if_template_register(name: ?[*:0]const u8) c_int;
pub extern fn if_registered_part_count() u32;
pub extern fn if_cache_record(hit: c_int) void;
pub extern fn if_cache_hits() u64;
pub extern fn if_cache_misses() u64;
pub extern fn if_set_jit(on: c_int) void;
pub extern fn if_get_jit() c_int;
pub extern fn if_set_memory_limit_mb(mb: u32) void;
pub extern fn if_get_memory_limit_mb() u32;
pub extern fn if_set_cache_limit_mb(mb: u32) void;
pub extern fn if_get_cache_limit_mb() u32;
pub extern fn if_set_tor(on: c_int) void;
pub extern fn if_get_tor() c_int;
pub extern fn if_part_info_size() u32;
pub extern fn if_template_answer() c_int;
pub extern fn if_template_name() [*:0]const u8;
pub extern fn if_template_version() [*:0]const u8;
pub extern fn if_template_version_code() u32;
pub extern fn if_template_info() PartInfo;
pub extern fn if_template_capabilities() u32;
pub extern fn if_template_init() c_int;
pub extern fn if_template_deinit() void;
pub extern fn if_template_is_initialized() c_int;
pub extern fn if_template_init_count() u32;
pub extern fn if_template_last_error() c_int;
pub extern fn if_template_set_jit(on: c_int) void;
pub extern fn if_template_get_jit() c_int;
pub extern fn if_template_set_memory_limit_mb(mb: u32) void;
pub extern fn if_template_get_memory_limit_mb() u32;
pub extern fn if_template_set_cache_limit_mb(mb: u32) void;
pub extern fn if_template_get_cache_limit_mb() u32;
pub extern fn if_template_set_tor(on: c_int) void;
pub extern fn if_template_get_tor() c_int;
pub extern fn if_template_eval(script: ?[*:0]const u8) c_int;
pub extern fn if_template_eval_into(script: ?[*:0]const u8, out: ?[*]u8, out_len: usize) c_int;
pub extern fn if_template_render(url: ?[*:0]const u8, width: u32, height: u32) c_int;
// PartInfo out-parameter wrappers, mirroring ifcore.h.
pub extern fn if_illca_info_into(out: ?*PartInfo) c_int;
pub extern fn if_fin_info_into(out: ?*PartInfo) c_int;
pub extern fn if_template_info_into(out: ?*PartInfo) c_int;
