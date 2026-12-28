// Node N-API glue, all 50 ABI functions. Built by
// `ifcm bindings` into dist/ifcore.node together with the core
// (see ifcore_napi_root.zig). napi_* symbols are provided by
// Node at load time. PartInfo returns {size, name, version};
// templateEvalInto(script, length) returns {code, text};
// void returns undefined; bad arguments throw TypeError.
// ifcm: provides=ifcore_napi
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
const NapiEnv = ?*anyopaque;
const NapiValue = ?*anyopaque;
const NapiCallbackInfo = ?*anyopaque;
const NapiCallback = *const fn (NapiEnv, NapiCallbackInfo) callconv(.c) NapiValue;
extern "c" fn napi_create_uint32(env: NapiEnv, value: u32, result: *NapiValue) c_int;
extern "c" fn napi_create_int32(env: NapiEnv, value: i32, result: *NapiValue) c_int;
extern "c" fn napi_create_int64(env: NapiEnv, value: i64, result: *NapiValue) c_int;
extern "c" fn napi_create_string_utf8(env: NapiEnv, text: [*:0]const u8, length: usize, result: *NapiValue) c_int;
extern "c" fn napi_create_object(env: NapiEnv, result: *NapiValue) c_int;
extern "c" fn napi_get_undefined(env: NapiEnv, result: *NapiValue) c_int;
extern "c" fn napi_get_cb_info(env: NapiEnv, info: NapiCallbackInfo, argc: *usize, argv: [*]NapiValue, this_arg: ?*NapiValue, data: ?*?*anyopaque) c_int;
extern "c" fn napi_get_value_double(env: NapiEnv, value: NapiValue, result: *f64) c_int;
extern "c" fn napi_get_value_string_utf8(env: NapiEnv, value: NapiValue, buf: ?[*]u8, bufsize: usize, result: *usize) c_int;
extern "c" fn napi_create_function(env: NapiEnv, utf8name: [*:0]const u8, length: usize, cb: NapiCallback, data: ?*anyopaque, result: *NapiValue) c_int;
extern "c" fn napi_set_named_property(env: NapiEnv, object: NapiValue, utf8name: [*:0]const u8, value: NapiValue) c_int;
extern "c" fn napi_throw_error(env: NapiEnv, code: ?[*:0]const u8, msg: [*:0]const u8) c_int;
extern "c" fn napi_throw_type_error(env: NapiEnv, code: ?[*:0]const u8, msg: [*:0]const u8) c_int;
extern "c" fn malloc(size: usize) ?[*]u8;
extern "c" fn free(ptr: ?*anyopaque) void;
fn napiFail(env: NapiEnv, msg: [*:0]const u8) NapiValue {
    _ = napi_throw_type_error(env, null, msg);
    return null;
}
// The uint32/int32 N-API getters apply ToUint32/ToInt32: -1
// wraps to 4294967295 (the all-parts mask), 1.9 truncates to 1
// and NaN becomes 0, none of which is the value the caller
// wrote. Read a double and require an exact in-range integer.
fn napiGetExact(env: NapiEnv, value: NapiValue, min: f64, max: f64) ?f64 {
    var d: f64 = 0;
    if (napi_get_value_double(env, value, &d) != 0) return null;
    if (d != d or d < min or d > max or d != @trunc(d)) return null;
    return d;
}
fn napiGetU32(env: NapiEnv, value: NapiValue, result: *u32) bool {
    const d = napiGetExact(env, value, 0, 4294967295) orelse return false;
    result.* = @intFromFloat(d);
    return true;
}
fn napiGetI32(env: NapiEnv, value: NapiValue, result: *i32) bool {
    const d = napiGetExact(env, value, -2147483648, 2147483647) orelse return false;
    result.* = @intFromFloat(d);
    return true;
}
fn napiU32(env: NapiEnv, value: u32) NapiValue {
    var result: NapiValue = null;
    if (napi_create_uint32(env, value, &result) != 0) return napiFail(env, "ifcore: napi_create_uint32 failed");
    return result;
}
fn napiI32(env: NapiEnv, value: i32) NapiValue {
    var result: NapiValue = null;
    if (napi_create_int32(env, value, &result) != 0) return napiFail(env, "ifcore: napi_create_int32 failed");
    return result;
}
fn napiString(env: NapiEnv, text: ?[*:0]const u8) NapiValue {
    const s = text orelse {
        var result: NapiValue = null;
        if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
        return result;
    };
    var result: NapiValue = null;
    if (napi_create_string_utf8(env, s, ~@as(usize, 0), &result) != 0) return napiFail(env, "ifcore: napi_create_string_utf8 failed");
    return result;
}
fn napiInfo(env: NapiEnv, info: PartInfo) NapiValue {
    // A size this glue does not know, or a NULL name, means the
    // library layout is not the one mirrored above; answering
    // {name: undefined} would let shifted fields pass as data.
    if (info.name == null or info.size != if_part_info_size() or
        info.size != @sizeOf(PartInfo))
        return napiFail(env, "ifcore: if_part_info layout mismatch or NULL name");
    var object: NapiValue = null;
    if (napi_create_object(env, &object) != 0) return napiFail(env, "ifcore: napi_create_object failed");
    // A failed conversion already threw; its NULL result must
    // not be passed on as a property value.
    const size = napiU32(env, info.size);
    if (size == null) return null;
    if (napi_set_named_property(env, object, "size", size) != 0) return null;
    const name = napiString(env, info.name);
    if (name == null) return null;
    if (napi_set_named_property(env, object, "name", name) != 0) return null;
    const version = napiU32(env, info.version);
    if (version == null) return null;
    if (napi_set_named_property(env, object, "version", version) != 0) return null;
    return object;
}
fn napiArgs(env: NapiEnv, info: NapiCallbackInfo, argv: []NapiValue) bool {
    var argc: usize = argv.len;
    if (napi_get_cb_info(env, info, &argc, argv.ptr, null, null) != 0) return false;
    // Exact arity: an extra argument is a caller bug, and
    // silently dropping it can hide a shifted argument list.
    return argc == argv.len;
}
fn napiGetString(env: NapiEnv, value: NapiValue) ?[*:0]u8 {
    var len: usize = 0;
    if (napi_get_value_string_utf8(env, value, null, 0, &len) != 0) return null;
    if (len > 1048576) return null;
    const buf = malloc(len + 1) orelse return null;
    var written: usize = 0;
    if (napi_get_value_string_utf8(env, value, buf, len + 1, &written) != 0) {
        free(buf);
        return null;
    }
    // A JS string may contain embedded NUL; as a C string it
    // would silently truncate. A short write is likewise not
    // the string the caller passed.
    if (written != len) {
        free(buf);
        return null;
    }
    for (buf[0..written]) |ch| {
        if (ch == 0) {
            free(buf);
            return null;
        }
    }
    buf[written] = 0;
    return @ptrCast(buf);
}
fn cb_illca_version(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, illca_version());
    return result;
}
fn cb_illca_info(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    return napiInfo(env, illca_info());
}
fn cb_fin_version(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, fin_version());
    return result;
}
fn cb_fin_info(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    return napiInfo(env, fin_info());
}
fn cb_if_version(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_version());
    return result;
}
fn cb_if_version_string(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiString(env, if_version_string());
    return result;
}
fn cb_if_error_string(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: i32 = 0;
    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected int32");
    const result = napiString(env, if_error_string(v0));
    return result;
}
fn cb_if_init(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiI32(env, if_init());
    return result;
}
fn cb_if_deinit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    if_deinit();
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_is_initialized(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiI32(env, if_is_initialized());
    return result;
}
fn cb_if_part_count(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_part_count());
    return result;
}
fn cb_if_part_name(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: u32 = 0;
    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected uint32");
    const result = napiString(env, if_part_name(v0));
    return result;
}
fn cb_if_select_parts(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: u32 = 0;
    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected uint32");
    const result = napiU32(env, if_select_parts(v0));
    return result;
}
fn cb_if_selected_parts(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_selected_parts());
    return result;
}
fn cb_if_template_register(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    const s0 = napiGetString(env, argv[0]) orelse return napiFail(env, "ifcore: expected string");
    const result = napiI32(env, if_template_register(s0));
    free(s0);
    return result;
}
fn cb_if_registered_part_count(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_registered_part_count());
    return result;
}
fn cb_if_cache_record(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: i32 = 0;
    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected int32");
    if_cache_record(v0);
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_cache_hits(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    var result: NapiValue = null;
    if (napi_create_int64(env, @bitCast(if_cache_hits()), &result) != 0) return napiFail(env, "ifcore: napi_create_int64 failed");
    return result;
}
fn cb_if_cache_misses(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    var result: NapiValue = null;
    if (napi_create_int64(env, @bitCast(if_cache_misses()), &result) != 0) return napiFail(env, "ifcore: napi_create_int64 failed");
    return result;
}
fn cb_if_set_jit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: i32 = 0;
    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected int32");
    if_set_jit(v0);
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_get_jit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiI32(env, if_get_jit());
    return result;
}
fn cb_if_set_memory_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: u32 = 0;
    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected uint32");
    if_set_memory_limit_mb(v0);
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_get_memory_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_get_memory_limit_mb());
    return result;
}
fn cb_if_set_cache_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: u32 = 0;
    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected uint32");
    if_set_cache_limit_mb(v0);
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_get_cache_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_get_cache_limit_mb());
    return result;
}
fn cb_if_set_tor(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: i32 = 0;
    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected int32");
    if_set_tor(v0);
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_get_tor(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiI32(env, if_get_tor());
    return result;
}
fn cb_if_part_info_size(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_part_info_size());
    return result;
}
fn cb_template_answer(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiI32(env, if_template_answer());
    return result;
}
fn cb_if_template_name(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiString(env, if_template_name());
    return result;
}
fn cb_if_template_version(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiString(env, if_template_version());
    return result;
}
fn cb_if_template_version_code(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_template_version_code());
    return result;
}
fn cb_if_template_info(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    return napiInfo(env, if_template_info());
}
fn cb_if_template_capabilities(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_template_capabilities());
    return result;
}
fn cb_if_template_init(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiI32(env, if_template_init());
    return result;
}
fn cb_if_template_deinit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    if_template_deinit();
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_template_is_initialized(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiI32(env, if_template_is_initialized());
    return result;
}
fn cb_if_template_init_count(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_template_init_count());
    return result;
}
fn cb_if_template_last_error(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiI32(env, if_template_last_error());
    return result;
}
fn cb_if_template_set_jit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: i32 = 0;
    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected int32");
    if_template_set_jit(v0);
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_template_get_jit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiI32(env, if_template_get_jit());
    return result;
}
fn cb_if_template_set_memory_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: u32 = 0;
    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected uint32");
    if_template_set_memory_limit_mb(v0);
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_template_get_memory_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_template_get_memory_limit_mb());
    return result;
}
fn cb_if_template_set_cache_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: u32 = 0;
    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected uint32");
    if_template_set_cache_limit_mb(v0);
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_template_get_cache_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiU32(env, if_template_get_cache_limit_mb());
    return result;
}
fn cb_if_template_set_tor(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    var v0: i32 = 0;
    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, "ifcore: expected int32");
    if_template_set_tor(v0);
    var result: NapiValue = null;
    if (napi_get_undefined(env, &result) != 0) return napiFail(env, "ifcore: napi_get_undefined failed");
    return result;
}
fn cb_if_template_get_tor(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    _ = info;
    const result = napiI32(env, if_template_get_tor());
    return result;
}
fn cb_if_template_eval(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [1]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    const s0 = napiGetString(env, argv[0]) orelse return napiFail(env, "ifcore: expected string");
    const result = napiI32(env, if_template_eval(s0));
    free(s0);
    return result;
}
fn cb_if_template_eval_into(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [2]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    const s0 = napiGetString(env, argv[0]) orelse return napiFail(env, "ifcore: expected string");
    var out_len: u32 = 0;
    if (!napiGetU32(env, argv[1], &out_len) or out_len > 1048576) {
        free(s0);
        return napiFail(env, "ifcore: bad length");
    }
    const out_buf = malloc(@as(usize, out_len) + 1) orelse {
        free(s0);
        return napiFail(env, "ifcore: out of memory");
    };
    out_buf[0] = 0;
    const code = if_template_eval_into(s0, out_buf, out_len);
    free(s0);
    var object: NapiValue = null;
    if (napi_create_object(env, &object) != 0) {
        free(out_buf);
        return napiFail(env, "ifcore: napi_create_object failed");
    }
    const code_value = napiI32(env, code);
    if (code_value == null or
        napi_set_named_property(env, object, "code", code_value) != 0)
    {
        free(out_buf);
        return null;
    }
    const text: [*:0]const u8 = @ptrCast(out_buf);
    const text_value = napiString(env, text);
    if (text_value == null or
        napi_set_named_property(env, object, "text", text_value) != 0)
    {
        free(out_buf);
        return null;
    }
    free(out_buf);
    return object;
}
fn cb_if_template_render(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {
    var argv: [3]NapiValue = @splat(null);
    if (!napiArgs(env, info, &argv)) return napiFail(env, "ifcore: bad arguments");
    const s0 = napiGetString(env, argv[0]) orelse return napiFail(env, "ifcore: expected string");
    var v1: u32 = 0;
    if (!napiGetU32(env, argv[1], &v1)) {
        free(s0);
        return napiFail(env, "ifcore: expected uint32");
    }
    var v2: u32 = 0;
    if (!napiGetU32(env, argv[2], &v2)) {
        free(s0);
        return napiFail(env, "ifcore: expected uint32");
    }
    const result = napiI32(env, if_template_render(s0, v1, v2));
    free(s0);
    return result;
}
fn register(env: NapiEnv, exports: NapiValue, name: [*:0]const u8, cb: NapiCallback) bool {
    var func: NapiValue = null;
    if (napi_create_function(env, name, ~@as(usize, 0), cb, null, &func) != 0) {
        _ = napi_throw_error(env, null, "ifcore: napi_create_function failed");
        return false;
    }
    if (napi_set_named_property(env, exports, name, func) != 0) {
        _ = napi_throw_error(env, null, "ifcore: napi_set_named_property failed");
        return false;
    }
    return true;
}
export fn napi_register_module_v1(env: NapiEnv, exports: NapiValue) callconv(.c) NapiValue {
    if (!register(env, exports, "illcaVersion", &cb_illca_version)) return null;
    if (!register(env, exports, "illcaInfo", &cb_illca_info)) return null;
    if (!register(env, exports, "finVersion", &cb_fin_version)) return null;
    if (!register(env, exports, "finInfo", &cb_fin_info)) return null;
    if (!register(env, exports, "ifVersion", &cb_if_version)) return null;
    if (!register(env, exports, "versionString", &cb_if_version_string)) return null;
    if (!register(env, exports, "errorString", &cb_if_error_string)) return null;
    if (!register(env, exports, "init", &cb_if_init)) return null;
    if (!register(env, exports, "deinit", &cb_if_deinit)) return null;
    if (!register(env, exports, "isInitialized", &cb_if_is_initialized)) return null;
    if (!register(env, exports, "partCount", &cb_if_part_count)) return null;
    if (!register(env, exports, "partName", &cb_if_part_name)) return null;
    if (!register(env, exports, "selectParts", &cb_if_select_parts)) return null;
    if (!register(env, exports, "selectedParts", &cb_if_selected_parts)) return null;
    if (!register(env, exports, "templateRegister", &cb_if_template_register)) return null;
    if (!register(env, exports, "registeredPartCount", &cb_if_registered_part_count)) return null;
    if (!register(env, exports, "cacheRecord", &cb_if_cache_record)) return null;
    if (!register(env, exports, "cacheHits", &cb_if_cache_hits)) return null;
    if (!register(env, exports, "cacheMisses", &cb_if_cache_misses)) return null;
    if (!register(env, exports, "setJit", &cb_if_set_jit)) return null;
    if (!register(env, exports, "getJit", &cb_if_get_jit)) return null;
    if (!register(env, exports, "setMemoryLimitMb", &cb_if_set_memory_limit_mb)) return null;
    if (!register(env, exports, "getMemoryLimitMb", &cb_if_get_memory_limit_mb)) return null;
    if (!register(env, exports, "setCacheLimitMb", &cb_if_set_cache_limit_mb)) return null;
    if (!register(env, exports, "getCacheLimitMb", &cb_if_get_cache_limit_mb)) return null;
    if (!register(env, exports, "setTor", &cb_if_set_tor)) return null;
    if (!register(env, exports, "getTor", &cb_if_get_tor)) return null;
    if (!register(env, exports, "partInfoSize", &cb_if_part_info_size)) return null;
    if (!register(env, exports, "templateAnswer", &cb_template_answer)) return null;
    if (!register(env, exports, "templateName", &cb_if_template_name)) return null;
    if (!register(env, exports, "templateVersion", &cb_if_template_version)) return null;
    if (!register(env, exports, "templateVersionCode", &cb_if_template_version_code)) return null;
    if (!register(env, exports, "templateInfo", &cb_if_template_info)) return null;
    if (!register(env, exports, "templateCapabilities", &cb_if_template_capabilities)) return null;
    if (!register(env, exports, "templateInit", &cb_if_template_init)) return null;
    if (!register(env, exports, "templateDeinit", &cb_if_template_deinit)) return null;
    if (!register(env, exports, "templateIsInitialized", &cb_if_template_is_initialized)) return null;
    if (!register(env, exports, "templateInitCount", &cb_if_template_init_count)) return null;
    if (!register(env, exports, "templateLastError", &cb_if_template_last_error)) return null;
    if (!register(env, exports, "templateSetJit", &cb_if_template_set_jit)) return null;
    if (!register(env, exports, "templateGetJit", &cb_if_template_get_jit)) return null;
    if (!register(env, exports, "templateSetMemoryLimitMb", &cb_if_template_set_memory_limit_mb)) return null;
    if (!register(env, exports, "templateGetMemoryLimitMb", &cb_if_template_get_memory_limit_mb)) return null;
    if (!register(env, exports, "templateSetCacheLimitMb", &cb_if_template_set_cache_limit_mb)) return null;
    if (!register(env, exports, "templateGetCacheLimitMb", &cb_if_template_get_cache_limit_mb)) return null;
    if (!register(env, exports, "templateSetTor", &cb_if_template_set_tor)) return null;
    if (!register(env, exports, "templateGetTor", &cb_if_template_get_tor)) return null;
    if (!register(env, exports, "templateEval", &cb_if_template_eval)) return null;
    if (!register(env, exports, "templateEvalInto", &cb_if_template_eval_into)) return null;
    if (!register(env, exports, "templateRender", &cb_if_template_render)) return null;
    return exports;
}
