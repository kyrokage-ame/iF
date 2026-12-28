// Elixir NIF glue (entry name "Elixir.IFCore"), all 50 ABI
// functions. Built by `ifcm bindings` together with the core
// (see the matching *_root.zig). The entry layout is the ERTS
// NIF 2.16 ABI (OTP 24+); enif_* symbols are provided by the
// BEAM at load time, so this file must only be loaded as a NIF.
// Strings cross as latin1 lists (enif_make_string/get_string,
// 8192-byte cap, badarg beyond it); PartInfo returns as
// {Size, Name, Version}; void returns the atom ok;
// if_template_eval_into(Script, Size) returns {Code, Binary}.
// ifcm: provides=ifcore_nif_elixir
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
const ErlNifEnv = opaque {};
const ErlNifTerm = usize;
const ErlNifBinary = extern struct {
    size: usize,
    data: ?[*]u8,
    ref_bin: ?*anyopaque,
    spare: [2]?*anyopaque,
};
extern "c" fn enif_make_uint(env: ?*ErlNifEnv, value: c_uint) ErlNifTerm;
extern "c" fn enif_make_int(env: ?*ErlNifEnv, value: c_int) ErlNifTerm;
extern "c" fn enif_make_uint64(env: ?*ErlNifEnv, value: u64) ErlNifTerm;
extern "c" fn enif_make_atom(env: ?*ErlNifEnv, name: [*:0]const u8) ErlNifTerm;
extern "c" fn enif_make_string(env: ?*ErlNifEnv, text: [*:0]const u8, encoding: c_int) ErlNifTerm;
extern "c" fn enif_get_string(env: ?*ErlNifEnv, term: ErlNifTerm, buf: [*]u8, size: c_uint, encoding: c_int) c_int;
extern "c" fn enif_get_uint(env: ?*ErlNifEnv, term: ErlNifTerm, value: *c_uint) c_int;
extern "c" fn enif_get_int(env: ?*ErlNifEnv, term: ErlNifTerm, value: *c_int) c_int;
extern "c" fn enif_make_badarg(env: ?*ErlNifEnv) ErlNifTerm;
extern "c" fn enif_make_tuple(env: ?*ErlNifEnv, count: c_uint, ...) ErlNifTerm;
extern "c" fn enif_make_new_binary(env: ?*ErlNifEnv, size: usize, bin: *ErlNifBinary) ErlNifTerm;
// enif_get_string copies embedded NUL codepoints too; as a C
// string they would silently truncate the script/name. Refuse.
fn nifGetString(env: ?*ErlNifEnv, term: ErlNifTerm, buf: [*]u8, size: c_uint) bool {
    const got = enif_get_string(env, term, buf, size, 1);
    if (got <= 0) return false;
    for (buf[0..@intCast(got - 1)]) |ch| if (ch == 0) return false;
    return true;
}
fn nifString(env: ?*ErlNifEnv, text: ?[*:0]const u8) ErlNifTerm {
    const s = text orelse return enif_make_atom(env, "nil");
    return enif_make_string(env, s, 1); // ERL_NIF_LATIN1
}
fn nifInfo(env: ?*ErlNifEnv, info: PartInfo) ErlNifTerm {
    // A size this glue does not know, or a NULL name, means the
    // library layout is not the one mirrored above; a tuple
    // with nil for the name would pass shifted fields as data.
    if (info.name == null or info.size != if_part_info_size() or
        info.size != @sizeOf(PartInfo))
        return enif_make_badarg(env);
    return enif_make_tuple(env, 3, enif_make_uint(env, info.size), nifString(env, info.name), enif_make_uint(env, info.version));
}
fn nif_illca_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, illca_version());
}
fn nif_illca_info(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return nifInfo(env, illca_info());
}
fn nif_fin_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, fin_version());
}
fn nif_fin_info(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return nifInfo(env, fin_info());
}
fn nif_if_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_version());
}
fn nif_if_version_string(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return nifString(env, if_version_string());
}
fn nif_if_error_string(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_int = 0;
    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    return nifString(env, if_error_string(v0));
}
fn nif_if_init(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_int(env, if_init());
}
fn nif_if_deinit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    if_deinit();
    return enif_make_atom(env, "ok");
}
fn nif_if_is_initialized(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_int(env, if_is_initialized());
}
fn nif_if_part_count(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_part_count());
}
fn nif_if_part_name(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_uint = 0;
    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    return nifString(env, if_part_name(v0));
}
fn nif_if_select_parts(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_uint = 0;
    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_select_parts(v0));
}
fn nif_if_selected_parts(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_selected_parts());
}
fn nif_if_template_register(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var buf0: [8192]u8 = undefined;
    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);
    return enif_make_int(env, if_template_register(@ptrCast(&buf0)));
}
fn nif_if_registered_part_count(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_registered_part_count());
}
fn nif_if_cache_record(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_int = 0;
    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    if_cache_record(v0);
    return enif_make_atom(env, "ok");
}
fn nif_if_cache_hits(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint64(env, if_cache_hits());
}
fn nif_if_cache_misses(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint64(env, if_cache_misses());
}
fn nif_if_set_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_int = 0;
    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    if_set_jit(v0);
    return enif_make_atom(env, "ok");
}
fn nif_if_get_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_int(env, if_get_jit());
}
fn nif_if_set_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_uint = 0;
    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    if_set_memory_limit_mb(v0);
    return enif_make_atom(env, "ok");
}
fn nif_if_get_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_get_memory_limit_mb());
}
fn nif_if_set_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_uint = 0;
    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    if_set_cache_limit_mb(v0);
    return enif_make_atom(env, "ok");
}
fn nif_if_get_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_get_cache_limit_mb());
}
fn nif_if_set_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_int = 0;
    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    if_set_tor(v0);
    return enif_make_atom(env, "ok");
}
fn nif_if_get_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_int(env, if_get_tor());
}
fn nif_if_part_info_size(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_part_info_size());
}
fn nif_template_answer(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_int(env, if_template_answer());
}
fn nif_if_template_name(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return nifString(env, if_template_name());
}
fn nif_if_template_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return nifString(env, if_template_version());
}
fn nif_if_template_version_code(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_template_version_code());
}
fn nif_if_template_info(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return nifInfo(env, if_template_info());
}
fn nif_if_template_capabilities(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_template_capabilities());
}
fn nif_if_template_init(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_int(env, if_template_init());
}
fn nif_if_template_deinit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    if_template_deinit();
    return enif_make_atom(env, "ok");
}
fn nif_if_template_is_initialized(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_int(env, if_template_is_initialized());
}
fn nif_if_template_init_count(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_template_init_count());
}
fn nif_if_template_last_error(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_int(env, if_template_last_error());
}
fn nif_if_template_set_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_int = 0;
    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    if_template_set_jit(v0);
    return enif_make_atom(env, "ok");
}
fn nif_if_template_get_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_int(env, if_template_get_jit());
}
fn nif_if_template_set_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_uint = 0;
    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    if_template_set_memory_limit_mb(v0);
    return enif_make_atom(env, "ok");
}
fn nif_if_template_get_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_template_get_memory_limit_mb());
}
fn nif_if_template_set_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_uint = 0;
    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    if_template_set_cache_limit_mb(v0);
    return enif_make_atom(env, "ok");
}
fn nif_if_template_get_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_uint(env, if_template_get_cache_limit_mb());
}
fn nif_if_template_set_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var v0: c_int = 0;
    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);
    if_template_set_tor(v0);
    return enif_make_atom(env, "ok");
}
fn nif_if_template_get_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    _ = argv;
    if (argc != 0) return enif_make_badarg(env);
    return enif_make_int(env, if_template_get_tor());
}
fn nif_if_template_eval(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 1) return enif_make_badarg(env);
    var buf0: [8192]u8 = undefined;
    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);
    return enif_make_int(env, if_template_eval(@ptrCast(&buf0)));
}
fn nif_if_template_eval_into(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 2) return enif_make_badarg(env);
    var buf0: [8192]u8 = undefined;
    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);
    var out_size: c_uint = 0;
    if (enif_get_uint(env, argv[1], &out_size) == 0 or out_size > 1048576) return enif_make_badarg(env);
    var bin: ErlNifBinary = undefined;
    const term = enif_make_new_binary(env, out_size, &bin);
    const code = if_template_eval_into(@ptrCast(&buf0), bin.data, out_size);
    return enif_make_tuple(env, 2, enif_make_int(env, code), term);
}
fn nif_if_template_render(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {
    if (argc != 3) return enif_make_badarg(env);
    var buf0: [8192]u8 = undefined;
    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);
    var v1: c_uint = 0;
    if (enif_get_uint(env, argv[1], &v1) == 0) return enif_make_badarg(env);
    var v2: c_uint = 0;
    if (enif_get_uint(env, argv[2], &v2) == 0) return enif_make_badarg(env);
    return enif_make_int(env, if_template_render(@ptrCast(&buf0), v1, v2));
}
fn nifLoad(env: ?*ErlNifEnv, priv: *?*anyopaque, load_info: ErlNifTerm) callconv(.c) c_int {
    _ = env;
    _ = load_info;
    priv.* = null;
    return 0;
}
const ErlNifFunc = extern struct {
    name: [*:0]const u8,
    arity: c_uint,
    fptr: *const fn (?*ErlNifEnv, c_int, [*]const ErlNifTerm) callconv(.c) ErlNifTerm,
    flags: c_uint,
};
const ErlNifEntry = extern struct {
    major: c_int,
    minor: c_int,
    name: [*:0]const u8,
    num_of_funcs: c_int,
    funcs: [*]ErlNifFunc,
    load: ?*const fn (?*ErlNifEnv, *?*anyopaque, ErlNifTerm) callconv(.c) c_int,
    reload: ?*const fn (?*ErlNifEnv, *?*anyopaque, ErlNifTerm) callconv(.c) c_int,
    upgrade: ?*const fn (?*ErlNifEnv, *?*anyopaque, *?*anyopaque, ErlNifTerm) callconv(.c) c_int,
    unload: ?*const fn (?*ErlNifEnv, ?*anyopaque) callconv(.c) void,
    vm_variant: [*:0]const u8,
    options: c_uint,
    sizeof_ErlNifResourceTypeInit: usize,
    min_erts: [*:0]const u8,
};
var funcs = [_]ErlNifFunc{
    .{ .name = "illca_version", .arity = 0, .fptr = &nif_illca_version, .flags = 0 },
    .{ .name = "illca_info", .arity = 0, .fptr = &nif_illca_info, .flags = 0 },
    .{ .name = "fin_version", .arity = 0, .fptr = &nif_fin_version, .flags = 0 },
    .{ .name = "fin_info", .arity = 0, .fptr = &nif_fin_info, .flags = 0 },
    .{ .name = "if_version", .arity = 0, .fptr = &nif_if_version, .flags = 0 },
    .{ .name = "if_version_string", .arity = 0, .fptr = &nif_if_version_string, .flags = 0 },
    .{ .name = "if_error_string", .arity = 1, .fptr = &nif_if_error_string, .flags = 0 },
    .{ .name = "if_init", .arity = 0, .fptr = &nif_if_init, .flags = 0 },
    .{ .name = "if_deinit", .arity = 0, .fptr = &nif_if_deinit, .flags = 0 },
    .{ .name = "if_is_initialized", .arity = 0, .fptr = &nif_if_is_initialized, .flags = 0 },
    .{ .name = "if_part_count", .arity = 0, .fptr = &nif_if_part_count, .flags = 0 },
    .{ .name = "if_part_name", .arity = 1, .fptr = &nif_if_part_name, .flags = 0 },
    .{ .name = "if_select_parts", .arity = 1, .fptr = &nif_if_select_parts, .flags = 0 },
    .{ .name = "if_selected_parts", .arity = 0, .fptr = &nif_if_selected_parts, .flags = 0 },
    .{ .name = "if_template_register", .arity = 1, .fptr = &nif_if_template_register, .flags = 0 },
    .{ .name = "if_registered_part_count", .arity = 0, .fptr = &nif_if_registered_part_count, .flags = 0 },
    .{ .name = "if_cache_record", .arity = 1, .fptr = &nif_if_cache_record, .flags = 0 },
    .{ .name = "if_cache_hits", .arity = 0, .fptr = &nif_if_cache_hits, .flags = 0 },
    .{ .name = "if_cache_misses", .arity = 0, .fptr = &nif_if_cache_misses, .flags = 0 },
    .{ .name = "if_set_jit", .arity = 1, .fptr = &nif_if_set_jit, .flags = 0 },
    .{ .name = "if_get_jit", .arity = 0, .fptr = &nif_if_get_jit, .flags = 0 },
    .{ .name = "if_set_memory_limit_mb", .arity = 1, .fptr = &nif_if_set_memory_limit_mb, .flags = 0 },
    .{ .name = "if_get_memory_limit_mb", .arity = 0, .fptr = &nif_if_get_memory_limit_mb, .flags = 0 },
    .{ .name = "if_set_cache_limit_mb", .arity = 1, .fptr = &nif_if_set_cache_limit_mb, .flags = 0 },
    .{ .name = "if_get_cache_limit_mb", .arity = 0, .fptr = &nif_if_get_cache_limit_mb, .flags = 0 },
    .{ .name = "if_set_tor", .arity = 1, .fptr = &nif_if_set_tor, .flags = 0 },
    .{ .name = "if_get_tor", .arity = 0, .fptr = &nif_if_get_tor, .flags = 0 },
    .{ .name = "if_part_info_size", .arity = 0, .fptr = &nif_if_part_info_size, .flags = 0 },
    .{ .name = "template_answer", .arity = 0, .fptr = &nif_template_answer, .flags = 0 },
    .{ .name = "if_template_name", .arity = 0, .fptr = &nif_if_template_name, .flags = 0 },
    .{ .name = "if_template_version", .arity = 0, .fptr = &nif_if_template_version, .flags = 0 },
    .{ .name = "if_template_version_code", .arity = 0, .fptr = &nif_if_template_version_code, .flags = 0 },
    .{ .name = "if_template_info", .arity = 0, .fptr = &nif_if_template_info, .flags = 0 },
    .{ .name = "if_template_capabilities", .arity = 0, .fptr = &nif_if_template_capabilities, .flags = 0 },
    .{ .name = "if_template_init", .arity = 0, .fptr = &nif_if_template_init, .flags = 0 },
    .{ .name = "if_template_deinit", .arity = 0, .fptr = &nif_if_template_deinit, .flags = 0 },
    .{ .name = "if_template_is_initialized", .arity = 0, .fptr = &nif_if_template_is_initialized, .flags = 0 },
    .{ .name = "if_template_init_count", .arity = 0, .fptr = &nif_if_template_init_count, .flags = 0 },
    .{ .name = "if_template_last_error", .arity = 0, .fptr = &nif_if_template_last_error, .flags = 0 },
    .{ .name = "if_template_set_jit", .arity = 1, .fptr = &nif_if_template_set_jit, .flags = 0 },
    .{ .name = "if_template_get_jit", .arity = 0, .fptr = &nif_if_template_get_jit, .flags = 0 },
    .{ .name = "if_template_set_memory_limit_mb", .arity = 1, .fptr = &nif_if_template_set_memory_limit_mb, .flags = 0 },
    .{ .name = "if_template_get_memory_limit_mb", .arity = 0, .fptr = &nif_if_template_get_memory_limit_mb, .flags = 0 },
    .{ .name = "if_template_set_cache_limit_mb", .arity = 1, .fptr = &nif_if_template_set_cache_limit_mb, .flags = 0 },
    .{ .name = "if_template_get_cache_limit_mb", .arity = 0, .fptr = &nif_if_template_get_cache_limit_mb, .flags = 0 },
    .{ .name = "if_template_set_tor", .arity = 1, .fptr = &nif_if_template_set_tor, .flags = 0 },
    .{ .name = "if_template_get_tor", .arity = 0, .fptr = &nif_if_template_get_tor, .flags = 0 },
    .{ .name = "if_template_eval", .arity = 1, .fptr = &nif_if_template_eval, .flags = 0 },
    .{ .name = "if_template_eval_into", .arity = 2, .fptr = &nif_if_template_eval_into, .flags = 0 },
    .{ .name = "if_template_render", .arity = 3, .fptr = &nif_if_template_render, .flags = 0 },
};
var entry = ErlNifEntry{
    .major = 2,
    .minor = 16,
    .name = "Elixir.IFCore",
    .num_of_funcs = funcs.len,
    .funcs = &funcs,
    .load = &nifLoad,
    .reload = null,
    .upgrade = null,
    .unload = null,
    .vm_variant = "beam.vanilla",
    .options = 0,
    .sizeof_ErlNifResourceTypeInit = @sizeOf([3]?*anyopaque),
    .min_erts = "erts-12.0",
};
export fn nif_init() callconv(.c) *ErlNifEntry {
    return &entry;
}
