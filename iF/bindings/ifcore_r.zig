// R .Call glue, all 50 ABI functions. Built by
// `ifcm bindings` into dist/libifcore_r.so together with the
// core (see ifcore_r_root.zig). R provides the Rf_* symbols at
// load time; this file must only be loaded by R (dyn.load).
// SEXP is opaque: values are created only through Rf_* calls.
// u64 returns a double (exact below 2^53); void returns 0;
// PartInfo returns list(size, name, version) with names.
// The DLL name R derives from libifcore_r.so is "ifcore_r",
// hence R_init_ifcore_r and PACKAGE="ifcore_r" in ifcore.R.
// ifcm: provides=ifcore_r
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
const SEXP = ?*anyopaque;
extern "c" fn Rf_ScalarInteger(value: c_int) SEXP;
extern "c" fn Rf_ScalarReal(value: f64) SEXP;
extern "c" fn Rf_mkChar(text: [*:0]const u8) SEXP;
extern "c" fn Rf_ScalarString(value: SEXP) SEXP;
extern "c" fn Rf_asInteger(value: SEXP) c_int;
extern "c" fn Rf_asReal(value: SEXP) f64;
extern "c" fn Rf_asChar(value: SEXP) SEXP;
extern "c" fn Rf_isInteger(value: SEXP) c_int;
extern "c" fn Rf_isReal(value: SEXP) c_int;
extern "c" fn Rf_isString(value: SEXP) c_int;
extern "c" fn Rf_xlength(value: SEXP) isize;
extern "c" fn SET_STRING_ELT(x: SEXP, i: isize, v: SEXP) void;
extern "c" var R_NaString: SEXP;
extern "c" fn R_CHAR(value: SEXP) [*:0]const u8;
extern "c" fn Rf_allocVector(kind: c_int, length: isize) SEXP;
extern "c" fn SET_VECTOR_ELT(x: SEXP, i: isize, v: SEXP) SEXP;
extern "c" fn Rf_install(name: [*:0]const u8) SEXP;
extern "c" fn Rf_setAttrib(x: SEXP, name: SEXP, value: SEXP) SEXP;
extern "c" fn R_registerRoutines(info: ?*anyopaque, c_routines: ?*const anyopaque, call_routines: ?*const CallMethodDef, fortran_routines: ?*const anyopaque, external_routines: ?*const anyopaque) void;
extern "c" fn R_useDynamicSymbols(info: ?*anyopaque, value: c_int) c_int;
fn rString(text: ?[*:0]const u8) SEXP {
    // NULL is NA_character_, not the empty string: part_name
    // out of range must not answer "" as if a part were so named.
    const s = text orelse return Rf_ScalarString(R_NaString);
    return Rf_ScalarString(Rf_mkChar(s));
}
fn rInfo(info: PartInfo) SEXP {
    const list = Rf_allocVector(19, 3); // VECSXP
    _ = SET_VECTOR_ELT(list, 0, Rf_ScalarInteger(@bitCast(info.size)));
    _ = SET_VECTOR_ELT(list, 1, rString(info.name));
    _ = SET_VECTOR_ELT(list, 2, Rf_ScalarInteger(@bitCast(info.version)));
    const names = Rf_allocVector(16, 3); // STRSXP
    // names is a STRSXP: SET_VECTOR_ELT is for lists and R
    // rejects it here; SET_STRING_ELT is the string setter.
    SET_STRING_ELT(names, 0, Rf_mkChar("size"));
    SET_STRING_ELT(names, 1, Rf_mkChar("name"));
    SET_STRING_ELT(names, 2, Rf_mkChar("version"));
    _ = Rf_setAttrib(list, Rf_install("names"), names);
    return list;
}
fn rGetString(value: SEXP) ?[*:0]const u8 {
    // Rf_asChar stringifies numbers and takes a vector's first
    // element without a word; require one actual string.
    if (Rf_isString(value) == 0 or Rf_xlength(value) != 1)
        return null;
    // NA_character_ coerces to the CHARSXP whose text is "NA";
    // without this check eval/register would run on the literal
    // string "NA" the caller never wrote.
    const chars = Rf_asChar(value);
    if (chars == R_NaString) return null;
    return R_CHAR(chars);
}
// Rf_asInteger reports NA (and un-coercible input) as INT_MIN;
// bit-casting that into a u32 limit/mask silently applied the
// largest value. Refuse NA, and refuse negatives for u32 slots.
fn rGetInt(value: SEXP) ?c_int {
    // Rf_asInteger parses "5", maps TRUE to 1 and takes a
    // vector's first element; require one actual number.
    if ((Rf_isInteger(value) == 0 and Rf_isReal(value) == 0) or
        Rf_xlength(value) != 1) return null;
    const v = Rf_asInteger(value);
    if (v == -2147483647 - 1) return null;
    // Rf_asInteger truncates doubles (1.9 -> 1): a fractional
    // value is not the integer the caller wrote, so refuse when
    // the real view disagrees with the integer view.
    if (Rf_asReal(value) != @as(f64, @floatFromInt(v))) return null;
    return v;
}
fn rGetU32(value: SEXP) ?u32 {
    const v = rGetInt(value) orelse return null;
    if (v < 0) return null;
    return @intCast(v);
}
fn r_illca_version() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(illca_version()));
}
fn r_illca_info() callconv(.c) SEXP {
    return rInfo(illca_info());
}
fn r_fin_version() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(fin_version()));
}
fn r_fin_info() callconv(.c) SEXP {
    return rInfo(fin_info());
}
fn r_if_version() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_version()));
}
fn r_if_version_string() callconv(.c) SEXP {
    return rString(if_version_string());
}
fn r_if_error_string(a0: SEXP) callconv(.c) SEXP {
    const v = rGetInt(a0) orelse return rString(null);
    return rString(if_error_string(v));
}
fn r_if_init() callconv(.c) SEXP {
    return Rf_ScalarInteger(if_init());
}
fn r_if_deinit() callconv(.c) SEXP {
    if_deinit();
    return Rf_ScalarInteger(0);
}
fn r_if_is_initialized() callconv(.c) SEXP {
    return Rf_ScalarInteger(if_is_initialized());
}
fn r_if_part_count() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_part_count()));
}
fn r_if_part_name(a0: SEXP) callconv(.c) SEXP {
    const v = rGetU32(a0) orelse return rString(null);
    return rString(if_part_name(v));
}
fn r_if_select_parts(a0: SEXP) callconv(.c) SEXP {
    const v = rGetU32(a0) orelse return Rf_ScalarInteger(-1);
    return Rf_ScalarInteger(@bitCast(if_select_parts(v)));
}
fn r_if_selected_parts() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_selected_parts()));
}
fn r_if_template_register(a0: SEXP) callconv(.c) SEXP {
    const s = rGetString(a0) orelse return Rf_ScalarInteger(-1);
    return Rf_ScalarInteger(if_template_register(s));
}
fn r_if_registered_part_count() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_registered_part_count()));
}
fn r_if_cache_record(a0: SEXP) callconv(.c) SEXP {
    const v = rGetInt(a0) orelse return Rf_ScalarInteger(-1);
    if_cache_record(v);
    return Rf_ScalarInteger(0);
}
fn r_if_cache_hits() callconv(.c) SEXP {
    return Rf_ScalarReal(@floatFromInt(if_cache_hits()));
}
fn r_if_cache_misses() callconv(.c) SEXP {
    return Rf_ScalarReal(@floatFromInt(if_cache_misses()));
}
fn r_if_set_jit(a0: SEXP) callconv(.c) SEXP {
    const v = rGetInt(a0) orelse return Rf_ScalarInteger(-1);
    if_set_jit(v);
    return Rf_ScalarInteger(0);
}
fn r_if_get_jit() callconv(.c) SEXP {
    return Rf_ScalarInteger(if_get_jit());
}
fn r_if_set_memory_limit_mb(a0: SEXP) callconv(.c) SEXP {
    const v = rGetU32(a0) orelse return Rf_ScalarInteger(-1);
    if_set_memory_limit_mb(v);
    return Rf_ScalarInteger(0);
}
fn r_if_get_memory_limit_mb() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_get_memory_limit_mb()));
}
fn r_if_set_cache_limit_mb(a0: SEXP) callconv(.c) SEXP {
    const v = rGetU32(a0) orelse return Rf_ScalarInteger(-1);
    if_set_cache_limit_mb(v);
    return Rf_ScalarInteger(0);
}
fn r_if_get_cache_limit_mb() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_get_cache_limit_mb()));
}
fn r_if_set_tor(a0: SEXP) callconv(.c) SEXP {
    const v = rGetInt(a0) orelse return Rf_ScalarInteger(-1);
    if_set_tor(v);
    return Rf_ScalarInteger(0);
}
fn r_if_get_tor() callconv(.c) SEXP {
    return Rf_ScalarInteger(if_get_tor());
}
fn r_if_part_info_size() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_part_info_size()));
}
fn r_template_answer() callconv(.c) SEXP {
    return Rf_ScalarInteger(if_template_answer());
}
fn r_if_template_name() callconv(.c) SEXP {
    return rString(if_template_name());
}
fn r_if_template_version() callconv(.c) SEXP {
    return rString(if_template_version());
}
fn r_if_template_version_code() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_template_version_code()));
}
fn r_if_template_info() callconv(.c) SEXP {
    return rInfo(if_template_info());
}
fn r_if_template_capabilities() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_template_capabilities()));
}
fn r_if_template_init() callconv(.c) SEXP {
    return Rf_ScalarInteger(if_template_init());
}
fn r_if_template_deinit() callconv(.c) SEXP {
    if_template_deinit();
    return Rf_ScalarInteger(0);
}
fn r_if_template_is_initialized() callconv(.c) SEXP {
    return Rf_ScalarInteger(if_template_is_initialized());
}
fn r_if_template_init_count() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_template_init_count()));
}
fn r_if_template_last_error() callconv(.c) SEXP {
    return Rf_ScalarInteger(if_template_last_error());
}
fn r_if_template_set_jit(a0: SEXP) callconv(.c) SEXP {
    const v = rGetInt(a0) orelse return Rf_ScalarInteger(-1);
    if_template_set_jit(v);
    return Rf_ScalarInteger(0);
}
fn r_if_template_get_jit() callconv(.c) SEXP {
    return Rf_ScalarInteger(if_template_get_jit());
}
fn r_if_template_set_memory_limit_mb(a0: SEXP) callconv(.c) SEXP {
    const v = rGetU32(a0) orelse return Rf_ScalarInteger(-1);
    if_template_set_memory_limit_mb(v);
    return Rf_ScalarInteger(0);
}
fn r_if_template_get_memory_limit_mb() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_template_get_memory_limit_mb()));
}
fn r_if_template_set_cache_limit_mb(a0: SEXP) callconv(.c) SEXP {
    const v = rGetU32(a0) orelse return Rf_ScalarInteger(-1);
    if_template_set_cache_limit_mb(v);
    return Rf_ScalarInteger(0);
}
fn r_if_template_get_cache_limit_mb() callconv(.c) SEXP {
    return Rf_ScalarInteger(@bitCast(if_template_get_cache_limit_mb()));
}
fn r_if_template_set_tor(a0: SEXP) callconv(.c) SEXP {
    const v = rGetInt(a0) orelse return Rf_ScalarInteger(-1);
    if_template_set_tor(v);
    return Rf_ScalarInteger(0);
}
fn r_if_template_get_tor() callconv(.c) SEXP {
    return Rf_ScalarInteger(if_template_get_tor());
}
fn r_if_template_eval(a0: SEXP) callconv(.c) SEXP {
    const s = rGetString(a0) orelse return Rf_ScalarInteger(-1);
    return Rf_ScalarInteger(if_template_eval(s));
}
fn r_if_template_eval_into(a0: SEXP, a1: SEXP) callconv(.c) SEXP {
    const s = rGetString(a0) orelse return Rf_ScalarInteger(-1);
    const want = rGetU32(a1) orelse return Rf_ScalarInteger(-1);
    const out_len: usize = want;
    var buf: [1048576]u8 = undefined;
    if (out_len > buf.len) return Rf_ScalarInteger(-1);
    buf[0] = 0;
    const code = if_template_eval_into(s, &buf, out_len);
    const list = Rf_allocVector(19, 2);
    _ = SET_VECTOR_ELT(list, 0, Rf_ScalarInteger(code));
    _ = SET_VECTOR_ELT(list, 1, rString(@ptrCast(&buf)));
    return list;
}
fn r_if_template_render(a0: SEXP, a1: SEXP, a2: SEXP) callconv(.c) SEXP {
    const s = rGetString(a0) orelse return Rf_ScalarInteger(-1);
    const w = rGetU32(a1) orelse return Rf_ScalarInteger(-1);
    const h = rGetU32(a2) orelse return Rf_ScalarInteger(-1);
    return Rf_ScalarInteger(if_template_render(s, w, h));
}
const CallMethodDef = extern struct {
    name: ?[*:0]const u8,
    fun: ?*const fn () callconv(.c) SEXP,
    num_args: c_int,
};
var call_methods = [_]CallMethodDef{
    .{ .name = "ifcore_illca_version", .fun = @ptrCast(&r_illca_version), .num_args = 0 },
    .{ .name = "ifcore_illca_info", .fun = @ptrCast(&r_illca_info), .num_args = 0 },
    .{ .name = "ifcore_fin_version", .fun = @ptrCast(&r_fin_version), .num_args = 0 },
    .{ .name = "ifcore_fin_info", .fun = @ptrCast(&r_fin_info), .num_args = 0 },
    .{ .name = "ifcore_if_version", .fun = @ptrCast(&r_if_version), .num_args = 0 },
    .{ .name = "ifcore_if_version_string", .fun = @ptrCast(&r_if_version_string), .num_args = 0 },
    .{ .name = "ifcore_if_error_string", .fun = @ptrCast(&r_if_error_string), .num_args = 1 },
    .{ .name = "ifcore_if_init", .fun = @ptrCast(&r_if_init), .num_args = 0 },
    .{ .name = "ifcore_if_deinit", .fun = @ptrCast(&r_if_deinit), .num_args = 0 },
    .{ .name = "ifcore_if_is_initialized", .fun = @ptrCast(&r_if_is_initialized), .num_args = 0 },
    .{ .name = "ifcore_if_part_count", .fun = @ptrCast(&r_if_part_count), .num_args = 0 },
    .{ .name = "ifcore_if_part_name", .fun = @ptrCast(&r_if_part_name), .num_args = 1 },
    .{ .name = "ifcore_if_select_parts", .fun = @ptrCast(&r_if_select_parts), .num_args = 1 },
    .{ .name = "ifcore_if_selected_parts", .fun = @ptrCast(&r_if_selected_parts), .num_args = 0 },
    .{ .name = "ifcore_if_template_register", .fun = @ptrCast(&r_if_template_register), .num_args = 1 },
    .{ .name = "ifcore_if_registered_part_count", .fun = @ptrCast(&r_if_registered_part_count), .num_args = 0 },
    .{ .name = "ifcore_if_cache_record", .fun = @ptrCast(&r_if_cache_record), .num_args = 1 },
    .{ .name = "ifcore_if_cache_hits", .fun = @ptrCast(&r_if_cache_hits), .num_args = 0 },
    .{ .name = "ifcore_if_cache_misses", .fun = @ptrCast(&r_if_cache_misses), .num_args = 0 },
    .{ .name = "ifcore_if_set_jit", .fun = @ptrCast(&r_if_set_jit), .num_args = 1 },
    .{ .name = "ifcore_if_get_jit", .fun = @ptrCast(&r_if_get_jit), .num_args = 0 },
    .{ .name = "ifcore_if_set_memory_limit_mb", .fun = @ptrCast(&r_if_set_memory_limit_mb), .num_args = 1 },
    .{ .name = "ifcore_if_get_memory_limit_mb", .fun = @ptrCast(&r_if_get_memory_limit_mb), .num_args = 0 },
    .{ .name = "ifcore_if_set_cache_limit_mb", .fun = @ptrCast(&r_if_set_cache_limit_mb), .num_args = 1 },
    .{ .name = "ifcore_if_get_cache_limit_mb", .fun = @ptrCast(&r_if_get_cache_limit_mb), .num_args = 0 },
    .{ .name = "ifcore_if_set_tor", .fun = @ptrCast(&r_if_set_tor), .num_args = 1 },
    .{ .name = "ifcore_if_get_tor", .fun = @ptrCast(&r_if_get_tor), .num_args = 0 },
    .{ .name = "ifcore_if_part_info_size", .fun = @ptrCast(&r_if_part_info_size), .num_args = 0 },
    .{ .name = "ifcore_template_answer", .fun = @ptrCast(&r_template_answer), .num_args = 0 },
    .{ .name = "ifcore_if_template_name", .fun = @ptrCast(&r_if_template_name), .num_args = 0 },
    .{ .name = "ifcore_if_template_version", .fun = @ptrCast(&r_if_template_version), .num_args = 0 },
    .{ .name = "ifcore_if_template_version_code", .fun = @ptrCast(&r_if_template_version_code), .num_args = 0 },
    .{ .name = "ifcore_if_template_info", .fun = @ptrCast(&r_if_template_info), .num_args = 0 },
    .{ .name = "ifcore_if_template_capabilities", .fun = @ptrCast(&r_if_template_capabilities), .num_args = 0 },
    .{ .name = "ifcore_if_template_init", .fun = @ptrCast(&r_if_template_init), .num_args = 0 },
    .{ .name = "ifcore_if_template_deinit", .fun = @ptrCast(&r_if_template_deinit), .num_args = 0 },
    .{ .name = "ifcore_if_template_is_initialized", .fun = @ptrCast(&r_if_template_is_initialized), .num_args = 0 },
    .{ .name = "ifcore_if_template_init_count", .fun = @ptrCast(&r_if_template_init_count), .num_args = 0 },
    .{ .name = "ifcore_if_template_last_error", .fun = @ptrCast(&r_if_template_last_error), .num_args = 0 },
    .{ .name = "ifcore_if_template_set_jit", .fun = @ptrCast(&r_if_template_set_jit), .num_args = 1 },
    .{ .name = "ifcore_if_template_get_jit", .fun = @ptrCast(&r_if_template_get_jit), .num_args = 0 },
    .{ .name = "ifcore_if_template_set_memory_limit_mb", .fun = @ptrCast(&r_if_template_set_memory_limit_mb), .num_args = 1 },
    .{ .name = "ifcore_if_template_get_memory_limit_mb", .fun = @ptrCast(&r_if_template_get_memory_limit_mb), .num_args = 0 },
    .{ .name = "ifcore_if_template_set_cache_limit_mb", .fun = @ptrCast(&r_if_template_set_cache_limit_mb), .num_args = 1 },
    .{ .name = "ifcore_if_template_get_cache_limit_mb", .fun = @ptrCast(&r_if_template_get_cache_limit_mb), .num_args = 0 },
    .{ .name = "ifcore_if_template_set_tor", .fun = @ptrCast(&r_if_template_set_tor), .num_args = 1 },
    .{ .name = "ifcore_if_template_get_tor", .fun = @ptrCast(&r_if_template_get_tor), .num_args = 0 },
    .{ .name = "ifcore_if_template_eval", .fun = @ptrCast(&r_if_template_eval), .num_args = 1 },
    .{ .name = "ifcore_if_template_eval_into", .fun = @ptrCast(&r_if_template_eval_into), .num_args = 2 },
    .{ .name = "ifcore_if_template_render", .fun = @ptrCast(&r_if_template_render), .num_args = 3 },
    .{ .name = null, .fun = null, .num_args = 0 },
};
export fn R_init_ifcore_r(info: ?*anyopaque) callconv(.c) void {
    R_registerRoutines(info, null, &call_methods[0], null, null);
    _ = R_useDynamicSymbols(info, 0);
}
