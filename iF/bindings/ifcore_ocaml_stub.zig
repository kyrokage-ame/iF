// OCaml C-stub glue for ifcore.ml, all 50 ABI functions.
// Built by `ifcm bindings` into dist/ifcore_ocaml_stub.o; link
// it with dist/libifcore.a. OCaml ints are tagged (value<<1)|1;
// u32 values out of OCaml int range return the tagged sentinel
// -1 instead of wrapping. Strings are copied with
// caml_copy_string; PartInfo returns (size, name, version) as a
// tuple built under a registered GC root; u64 returns int64.
// ifcm: provides=ifcore_ocaml_stub
const PartInfo = extern struct { size: u32, name: ?[*:0]const u8, version: u32 };
comptime {
    // Mirror of abi.PartInfo: fail the build if this copy drifts
    // from the library layout instead of reading shifted fields.
    if (@offsetOf(PartInfo, "size") != 0 or
        @offsetOf(PartInfo, "name") != @alignOf(?[*:0]const u8) or
        @offsetOf(PartInfo, "version") !=
            @offsetOf(PartInfo, "name") + @sizeOf(?[*:0]const u8))
        @compileError("PartInfo layout drift from abi.PartInfo");
}
extern fn illca_version() u32;
extern fn illca_info() PartInfo;
extern fn fin_version() u32;
extern fn fin_info() PartInfo;
extern fn if_version() u32;
extern fn if_version_string() ?[*:0]const u8;
extern fn if_error_string(c_int) ?[*:0]const u8;
extern fn if_init() c_int;
extern fn if_deinit() void;
extern fn if_is_initialized() c_int;
extern fn if_part_count() u32;
extern fn if_part_name(u32) ?[*:0]const u8;
extern fn if_select_parts(u32) u32;
extern fn if_selected_parts() u32;
extern fn if_template_register(?[*:0]const u8) c_int;
extern fn if_registered_part_count() u32;
extern fn if_cache_record(c_int) void;
extern fn if_cache_hits() u64;
extern fn if_cache_misses() u64;
extern fn if_set_jit(c_int) void;
extern fn if_get_jit() c_int;
extern fn if_set_memory_limit_mb(u32) void;
extern fn if_get_memory_limit_mb() u32;
extern fn if_set_cache_limit_mb(u32) void;
extern fn if_get_cache_limit_mb() u32;
extern fn if_set_tor(c_int) void;
extern fn if_get_tor() c_int;
extern fn if_part_info_size() u32;
extern fn if_template_answer() c_int;
extern fn if_template_name() ?[*:0]const u8;
extern fn if_template_version() ?[*:0]const u8;
extern fn if_template_version_code() u32;
extern fn if_template_info() PartInfo;
extern fn if_template_capabilities() u32;
extern fn if_template_init() c_int;
extern fn if_template_deinit() void;
extern fn if_template_is_initialized() c_int;
extern fn if_template_init_count() u32;
extern fn if_template_last_error() c_int;
extern fn if_template_set_jit(c_int) void;
extern fn if_template_get_jit() c_int;
extern fn if_template_set_memory_limit_mb(u32) void;
extern fn if_template_get_memory_limit_mb() u32;
extern fn if_template_set_cache_limit_mb(u32) void;
extern fn if_template_get_cache_limit_mb() u32;
extern fn if_template_set_tor(c_int) void;
extern fn if_template_get_tor() c_int;
extern fn if_template_eval(?[*:0]const u8) c_int;
extern fn if_template_eval_into(?[*:0]const u8, ?[*]u8, usize) c_int;
extern fn if_template_render(?[*:0]const u8, u32, u32) c_int;
const Value = isize;
extern "c" fn caml_copy_string(text: [*:0]const u8) Value;
extern "c" fn caml_copy_int64(value: i64) Value;
extern "c" fn caml_alloc_tuple(size: usize) Value;
extern "c" fn caml_modify(field: *Value, value: Value) void;
extern "c" fn caml_register_global_root(root: *Value) void;
extern "c" fn caml_remove_global_root(root: *Value) void;
extern "c" fn caml_string_length(value: Value) usize;
fn valInt(value: isize) Value {
    return (value << 1) | 1;
}
fn intVal(value: Value) isize {
    return value >> 1;
}
// OCaml ints are 63-bit: clamping negatives to 0 made
// part_name(-1) answer part 0, and @intCast of a value above
// u32 range truncated (or panicked) instead of refusing.
fn u32Val(value: Value) ?u32 {
    const v = intVal(value);
    if (v < 0 or v > 4294967295) return null;
    return @intCast(v);
}
fn i32Val(value: Value) ?c_int {
    const v = intVal(value);
    if (v < -2147483648 or v > 2147483647) return null;
    return @intCast(v);
}
fn valU32(value: u32) Value {
    const max: i64 = (@as(i64, 1) << (@bitSizeOf(isize) - 2)) - 1;
    if (@as(i64, value) > max) return valInt(-1);
    return valInt(@intCast(value));
}
fn valString(text: ?[*:0]const u8) Value {
    return caml_copy_string(text orelse "");
}
fn valInfo(info: PartInfo) Value {
    var name = valString(info.name);
    caml_register_global_root(&name);
    const tuple = caml_alloc_tuple(3);
    const fields: [*]Value = @ptrFromInt(@as(usize, @bitCast(tuple)));
    caml_modify(&fields[0], valU32(info.size));
    caml_modify(&fields[1], name);
    caml_modify(&fields[2], valU32(info.version));
    caml_remove_global_root(&name);
    return tuple;
}
fn stringVal(value: Value) [*:0]const u8 {
    return @ptrFromInt(@as(usize, @bitCast(value)));
}
// An OCaml string may contain embedded NUL bytes; passing it as a
// C string would silently truncate the script/name at the NUL.
// Refuse instead of evaluating a prefix the caller never wrote.
fn stringValChecked(value: Value) ?[*:0]const u8 {
    const len = caml_string_length(value);
    const ptr: [*]const u8 = @ptrFromInt(@as(usize, @bitCast(value)));
    for (ptr[0..len]) |ch| if (ch == 0) return null;
    return @ptrCast(ptr);
}
export fn caml_ifcore_illca_version(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(illca_version());
}
export fn caml_ifcore_illca_info(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInfo(illca_info());
}
export fn caml_ifcore_fin_version(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(fin_version());
}
export fn caml_ifcore_fin_info(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInfo(fin_info());
}
export fn caml_ifcore_if_version(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_version());
}
export fn caml_ifcore_if_version_string(unit: Value) callconv(.c) Value {
    _ = unit;
    return valString(if_version_string());
}
export fn caml_ifcore_if_error_string(a0: Value) callconv(.c) Value {
    const v = i32Val(a0) orelse return valString(null);
    return valString(if_error_string(v));
}
export fn caml_ifcore_if_init(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInt(if_init());
}
export fn caml_ifcore_if_deinit(unit: Value) callconv(.c) Value {
    _ = unit;
    if_deinit();
    return valInt(0);
}
export fn caml_ifcore_if_is_initialized(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInt(if_is_initialized());
}
export fn caml_ifcore_if_part_count(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_part_count());
}
export fn caml_ifcore_if_part_name(a0: Value) callconv(.c) Value {
    const v = u32Val(a0) orelse return valString(null);
    return valString(if_part_name(v));
}
export fn caml_ifcore_if_select_parts(a0: Value) callconv(.c) Value {
    const v = u32Val(a0) orelse return valInt(-1);
    return valU32(if_select_parts(v));
}
export fn caml_ifcore_if_selected_parts(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_selected_parts());
}
export fn caml_ifcore_if_template_register(a0: Value) callconv(.c) Value {
    const s = stringValChecked(a0) orelse return valInt(-1);
    return valInt(if_template_register(s));
}
export fn caml_ifcore_if_registered_part_count(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_registered_part_count());
}
export fn caml_ifcore_if_cache_record(a0: Value) callconv(.c) Value {
    const v = i32Val(a0) orelse return valInt(-1);
    if_cache_record(v);
    return valInt(0);
}
export fn caml_ifcore_if_cache_hits(unit: Value) callconv(.c) Value {
    _ = unit;
    return caml_copy_int64(@bitCast(if_cache_hits()));
}
export fn caml_ifcore_if_cache_misses(unit: Value) callconv(.c) Value {
    _ = unit;
    return caml_copy_int64(@bitCast(if_cache_misses()));
}
export fn caml_ifcore_if_set_jit(a0: Value) callconv(.c) Value {
    const v = i32Val(a0) orelse return valInt(-1);
    if_set_jit(v);
    return valInt(0);
}
export fn caml_ifcore_if_get_jit(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInt(if_get_jit());
}
export fn caml_ifcore_if_set_memory_limit_mb(a0: Value) callconv(.c) Value {
    const v = u32Val(a0) orelse return valInt(-1);
    if_set_memory_limit_mb(v);
    return valInt(0);
}
export fn caml_ifcore_if_get_memory_limit_mb(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_get_memory_limit_mb());
}
export fn caml_ifcore_if_set_cache_limit_mb(a0: Value) callconv(.c) Value {
    const v = u32Val(a0) orelse return valInt(-1);
    if_set_cache_limit_mb(v);
    return valInt(0);
}
export fn caml_ifcore_if_get_cache_limit_mb(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_get_cache_limit_mb());
}
export fn caml_ifcore_if_set_tor(a0: Value) callconv(.c) Value {
    const v = i32Val(a0) orelse return valInt(-1);
    if_set_tor(v);
    return valInt(0);
}
export fn caml_ifcore_if_get_tor(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInt(if_get_tor());
}
export fn caml_ifcore_if_part_info_size(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_part_info_size());
}
export fn caml_ifcore_template_answer(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInt(if_template_answer());
}
export fn caml_ifcore_if_template_name(unit: Value) callconv(.c) Value {
    _ = unit;
    return valString(if_template_name());
}
export fn caml_ifcore_if_template_version(unit: Value) callconv(.c) Value {
    _ = unit;
    return valString(if_template_version());
}
export fn caml_ifcore_if_template_version_code(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_template_version_code());
}
export fn caml_ifcore_if_template_info(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInfo(if_template_info());
}
export fn caml_ifcore_if_template_capabilities(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_template_capabilities());
}
export fn caml_ifcore_if_template_init(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInt(if_template_init());
}
export fn caml_ifcore_if_template_deinit(unit: Value) callconv(.c) Value {
    _ = unit;
    if_template_deinit();
    return valInt(0);
}
export fn caml_ifcore_if_template_is_initialized(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInt(if_template_is_initialized());
}
export fn caml_ifcore_if_template_init_count(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_template_init_count());
}
export fn caml_ifcore_if_template_last_error(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInt(if_template_last_error());
}
export fn caml_ifcore_if_template_set_jit(a0: Value) callconv(.c) Value {
    const v = i32Val(a0) orelse return valInt(-1);
    if_template_set_jit(v);
    return valInt(0);
}
export fn caml_ifcore_if_template_get_jit(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInt(if_template_get_jit());
}
export fn caml_ifcore_if_template_set_memory_limit_mb(a0: Value) callconv(.c) Value {
    const v = u32Val(a0) orelse return valInt(-1);
    if_template_set_memory_limit_mb(v);
    return valInt(0);
}
export fn caml_ifcore_if_template_get_memory_limit_mb(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_template_get_memory_limit_mb());
}
export fn caml_ifcore_if_template_set_cache_limit_mb(a0: Value) callconv(.c) Value {
    const v = u32Val(a0) orelse return valInt(-1);
    if_template_set_cache_limit_mb(v);
    return valInt(0);
}
export fn caml_ifcore_if_template_get_cache_limit_mb(unit: Value) callconv(.c) Value {
    _ = unit;
    return valU32(if_template_get_cache_limit_mb());
}
export fn caml_ifcore_if_template_set_tor(a0: Value) callconv(.c) Value {
    const v = i32Val(a0) orelse return valInt(-1);
    if_template_set_tor(v);
    return valInt(0);
}
export fn caml_ifcore_if_template_get_tor(unit: Value) callconv(.c) Value {
    _ = unit;
    return valInt(if_template_get_tor());
}
export fn caml_ifcore_if_template_eval(a0: Value) callconv(.c) Value {
    const s = stringValChecked(a0) orelse return valInt(-1);
    return valInt(if_template_eval(s));
}
export fn caml_ifcore_if_template_eval_into(a0: Value, a1: Value) callconv(.c) Value {
    const s = stringValChecked(a0) orelse return valInt(-1);
    return valInt(if_template_eval_into(s, @ptrCast(@as([*]u8, @ptrFromInt(@as(usize, @bitCast(a1))))), caml_string_length(a1)));
}
export fn caml_ifcore_if_template_render(a0: Value, a1: Value, a2: Value) callconv(.c) Value {
    const s = stringValChecked(a0) orelse return valInt(-1);
    const w = u32Val(a1) orelse return valInt(-1);
    const h = u32Val(a2) orelse return valInt(-1);
    return valInt(if_template_render(s, w, h));
}
