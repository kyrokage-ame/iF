// JNI glue for IFCore.java / IFCore.kt / IFCore.scala (default
// package), all 50 ABI functions. Built by `ifcm bindings` into
// dist/libifcore_jni.so together with the core (see
// ifcore_jni_root.zig). Java/Kotlin @JvmStatic natives are static
// methods of class IFCore; a Scala object's natives are instance
// methods of class IFCore$, whose JNI name escapes '$' as _00024.
// PartInfo returns as long[]{size, version} plus a separate
// <name>InfoName() String, since JNI has no struct return.
// String/array access goes through the JNINativeInterface vtable
// at its standard indices (NewStringUTF 166, GetStringUTFChars
// 168, ReleaseStringUTFChars 169, GetArrayLength 170,
// NewLongArray 179, GetByteArrayElements 183,
// ReleaseByteArrayElements 191, SetLongArrayRegion 211).
// GetStringUTFChars yields modified UTF-8; jniGetString decodes
// it to plain UTF-8 (CESU-8 surrogate pairs become the real
// supplementary character) into a malloc-owned buffer that
// jniReleaseString frees. Embedded NUL, unpaired surrogates
// and malformed sequences are refused, never garbled.
// ifcm: provides=ifcore_jni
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
const JniEnv = ?*anyopaque;
const JObject = ?*anyopaque;
fn jniFn(env: JniEnv, index: usize) ?*const anyopaque {
    const table_ptr: *const [*]const ?*const anyopaque = @ptrCast(@alignCast(env orelse return null));
    return table_ptr.*[index];
}
extern "c" fn malloc(size: usize) ?[*]u8;
extern "c" fn free(ptr: ?*anyopaque) void;
fn jniReleaseUtfChars(env: JniEnv, value: JObject, chars: [*:0]const u8) void {
    const Fn = *const fn (JniEnv, JObject, [*:0]const u8) callconv(.c) void;
    const f: Fn = @ptrCast(@alignCast(jniFn(env, 169) orelse return));
    f(env, value, chars);
}
fn jniNewString(env: JniEnv, text: ?[*:0]const u8) JObject {
    const s = text orelse return null;
    // NewStringUTF takes modified UTF-8: a supplementary
    // character in plain UTF-8 (4-byte sequence) or any malformed
    // sequence would come back garbled, so refuse with null
    // instead of handing Java a different string than the core
    // produced. BMP text is byte-identical in both encodings.
    const bytes = @import("std").mem.span(s);
    var i: usize = 0;
    while (i < bytes.len) {
        const b = bytes[i];
        if (b < 0x80) {
            i += 1;
        } else if (b >= 0xC2 and b <= 0xDF) {
            if (i + 1 >= bytes.len or bytes[i + 1] & 0xC0 != 0x80)
                return null;
            i += 2;
        } else if (b >= 0xE0 and b <= 0xEF) {
            if (i + 2 >= bytes.len or bytes[i + 1] & 0xC0 != 0x80 or
                bytes[i + 2] & 0xC0 != 0x80) return null;
            if (b == 0xE0 and bytes[i + 1] < 0xA0) return null;
            if (b == 0xED and bytes[i + 1] >= 0xA0) return null;
            i += 3;
        } else return null;
    }
    const Fn = *const fn (JniEnv, [*:0]const u8) callconv(.c) JObject;
    const f: Fn = @ptrCast(@alignCast(jniFn(env, 166) orelse return null));
    return f(env, s);
}
// Decode modified UTF-8 into out (at least text.len + 1 bytes):
// CESU-8 surrogate pairs become one 4-byte UTF-8 sequence, every
// other valid sequence copies through. Embedded NUL (C0 80),
// unpaired surrogates, overlong forms, stray continuations and
// 4-byte sequences (not modified UTF-8) are refused.
fn jniDecodeModifiedUtf8(text: []const u8, out: [*]u8) bool {
    var i: usize = 0;
    var o: usize = 0;
    while (i < text.len) {
        const b = text[i];
        if (b < 0x80) {
            if (b == 0) return false;
            out[o] = b;
            o += 1;
            i += 1;
        } else if (b >= 0xC2 and b <= 0xDF) {
            if (i + 1 >= text.len or text[i + 1] & 0xC0 != 0x80)
                return false;
            out[o] = b;
            out[o + 1] = text[i + 1];
            o += 2;
            i += 2;
        } else if (b >= 0xE0 and b <= 0xEF) {
            if (i + 2 >= text.len or text[i + 1] & 0xC0 != 0x80 or
                text[i + 2] & 0xC0 != 0x80) return false;
            if (b == 0xE0 and text[i + 1] < 0xA0) return false;
            if (b == 0xED and text[i + 1] >= 0xA0) {
                // Surrogate half: only a high+low pair is a
                // character; a lone half is refused.
                if (text[i + 1] > 0xAF) return false;
                if (i + 5 >= text.len or text[i + 3] != 0xED or
                    text[i + 4] < 0xB0 or text[i + 4] > 0xBF or
                    text[i + 5] & 0xC0 != 0x80) return false;
                const hi: u32 = (@as(u32, b & 0x0F) << 12) |
                    (@as(u32, text[i + 1] & 0x3F) << 6) |
                    (text[i + 2] & 0x3F);
                const lo: u32 = (@as(u32, text[i + 3] & 0x0F) << 12) |
                    (@as(u32, text[i + 4] & 0x3F) << 6) |
                    (text[i + 5] & 0x3F);
                const cp: u32 = 0x10000 + ((hi - 0xD800) << 10) +
                    (lo - 0xDC00);
                out[o] = @intCast(0xF0 | (cp >> 18));
                out[o + 1] = @intCast(0x80 | ((cp >> 12) & 0x3F));
                out[o + 2] = @intCast(0x80 | ((cp >> 6) & 0x3F));
                out[o + 3] = @intCast(0x80 | (cp & 0x3F));
                o += 4;
                i += 6;
            } else {
                out[o] = b;
                out[o + 1] = text[i + 1];
                out[o + 2] = text[i + 2];
                o += 3;
                i += 3;
            }
        } else return false;
    }
    out[o] = 0;
    return true;
}
fn jniGetString(env: JniEnv, value: JObject) ?[*:0]const u8 {
    if (value == null) return null;
    const Fn = *const fn (JniEnv, JObject, ?*u8) callconv(.c) ?[*:0]const u8;
    const f: Fn = @ptrCast(@alignCast(jniFn(env, 168) orelse return null));
    const chars = f(env, value, null) orelse return null;
    const text = @import("std").mem.span(chars);
    const out = malloc(text.len + 1) orelse {
        jniReleaseUtfChars(env, value, chars);
        return null;
    };
    const ok = jniDecodeModifiedUtf8(text, out);
    jniReleaseUtfChars(env, value, chars);
    if (!ok) {
        free(out);
        return null;
    }
    return @ptrCast(out);
}
fn jniReleaseString(env: JniEnv, value: JObject, chars: ?[*:0]const u8) void {
    _ = env;
    _ = value;
    // jniGetString buffers are malloc-owned (see above); the
    // Java string itself was already released there.
    if (chars) |owned| free(@ptrCast(@constCast(owned)));
}
// Java int cannot express u32 values above 2^31-1, and every
// such slot here (part mask, limits, dimensions) is meaningless
// there; bit-casting a negative would select all parts or clamp
// a limit to the maximum instead of refusing.
fn jniU32(value: i32) ?u32 {
    if (value < 0) return null;
    return @intCast(value);
}
fn jniInfoArray(env: JniEnv, info: PartInfo) JObject {
    const NewFn = *const fn (JniEnv, i32) callconv(.c) JObject;
    const new_array: NewFn = @ptrCast(@alignCast(jniFn(env, 179) orelse return null));
    const array = new_array(env, 2) orelse return null;
    const values = [2]i64{ info.size, info.version };
    const SetFn = *const fn (JniEnv, JObject, i32, i32, [*]const i64) callconv(.c) void;
    const set_region: SetFn = @ptrCast(@alignCast(jniFn(env, 211) orelse return null));
    set_region(env, array, 0, 2, &values);
    return array;
}
export fn JNI_OnLoad(vm: ?*anyopaque, reserved: ?*anyopaque) callconv(.c) i32 {
    _ = vm;
    _ = reserved;
    return 0x00010006; // JNI_VERSION_1_6
}
export fn Java_IFCore_illcaVersion(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(illca_version());
    return result;
}
export fn @"Java_IFCore_00024_illcaVersion"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_illcaVersion(env, self);
}
export fn Java_IFCore_illcaInfo(env: JniEnv, self: JObject) callconv(.c) JObject {
    _ = self;
    return jniInfoArray(env, illca_info());
}
export fn @"Java_IFCore_00024_illcaInfo"(env: JniEnv, self: JObject) callconv(.c) JObject {
    return Java_IFCore_illcaInfo(env, self);
}
export fn Java_IFCore_illcaInfoName(env: JniEnv, self: JObject) callconv(.c) JObject {
    _ = self;
    return jniNewString(env, illca_info().name);
}
export fn @"Java_IFCore_00024_illcaInfoName"(env: JniEnv, self: JObject) callconv(.c) JObject {
    return Java_IFCore_illcaInfoName(env, self);
}
export fn Java_IFCore_finVersion(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(fin_version());
    return result;
}
export fn @"Java_IFCore_00024_finVersion"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_finVersion(env, self);
}
export fn Java_IFCore_finInfo(env: JniEnv, self: JObject) callconv(.c) JObject {
    _ = self;
    return jniInfoArray(env, fin_info());
}
export fn @"Java_IFCore_00024_finInfo"(env: JniEnv, self: JObject) callconv(.c) JObject {
    return Java_IFCore_finInfo(env, self);
}
export fn Java_IFCore_finInfoName(env: JniEnv, self: JObject) callconv(.c) JObject {
    _ = self;
    return jniNewString(env, fin_info().name);
}
export fn @"Java_IFCore_00024_finInfoName"(env: JniEnv, self: JObject) callconv(.c) JObject {
    return Java_IFCore_finInfoName(env, self);
}
export fn Java_IFCore_ifVersion(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_version());
    return result;
}
export fn @"Java_IFCore_00024_ifVersion"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_ifVersion(env, self);
}
export fn Java_IFCore_versionString(env: JniEnv, self: JObject) callconv(.c) JObject {
    _ = self;
    const result = if_version_string();
    return jniNewString(env, result);
}
export fn @"Java_IFCore_00024_versionString"(env: JniEnv, self: JObject) callconv(.c) JObject {
    return Java_IFCore_versionString(env, self);
}
export fn Java_IFCore_errorString(env: JniEnv, self: JObject, a0: i32) callconv(.c) JObject {
    _ = self;
    const result = if_error_string(a0);
    return jniNewString(env, result);
}
export fn @"Java_IFCore_00024_errorString"(env: JniEnv, self: JObject, a0: i32) callconv(.c) JObject {
    return Java_IFCore_errorString(env, self, a0);
}
export fn Java_IFCore_init(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result = if_init();
    return result;
}
export fn @"Java_IFCore_00024_init"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_init(env, self);
}
export fn Java_IFCore_deinit(env: JniEnv, self: JObject) callconv(.c) void {
    _ = env;
    _ = self;
    if_deinit();
}
export fn @"Java_IFCore_00024_deinit"(env: JniEnv, self: JObject) callconv(.c) void {
    return Java_IFCore_deinit(env, self);
}
export fn Java_IFCore_isInitialized(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result = if_is_initialized();
    return result;
}
export fn @"Java_IFCore_00024_isInitialized"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_isInitialized(env, self);
}
export fn Java_IFCore_partCount(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_part_count());
    return result;
}
export fn @"Java_IFCore_00024_partCount"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_partCount(env, self);
}
export fn Java_IFCore_partName(env: JniEnv, self: JObject, a0: i32) callconv(.c) JObject {
    _ = self;
    const result = if_part_name(jniU32(a0) orelse return null);
    return jniNewString(env, result);
}
export fn @"Java_IFCore_00024_partName"(env: JniEnv, self: JObject, a0: i32) callconv(.c) JObject {
    return Java_IFCore_partName(env, self, a0);
}
export fn Java_IFCore_selectParts(env: JniEnv, self: JObject, a0: i32) callconv(.c) i32 {
    _ = env;
    _ = self;
    const v = jniU32(a0) orelse return -1;
    const result: i32 = @bitCast(if_select_parts(v));
    return result;
}
export fn @"Java_IFCore_00024_selectParts"(env: JniEnv, self: JObject, a0: i32) callconv(.c) i32 {
    return Java_IFCore_selectParts(env, self, a0);
}
export fn Java_IFCore_selectedParts(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_selected_parts());
    return result;
}
export fn @"Java_IFCore_00024_selectedParts"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_selectedParts(env, self);
}
export fn Java_IFCore_templateRegister(env: JniEnv, self: JObject, a0: JObject) callconv(.c) i32 {
    _ = self;
    const s0 = jniGetString(env, a0);
    if (a0 != null and s0 == null) return -4;
    const result = if_template_register(s0);
    jniReleaseString(env, a0, s0);
    return result;
}
export fn @"Java_IFCore_00024_templateRegister"(env: JniEnv, self: JObject, a0: JObject) callconv(.c) i32 {
    return Java_IFCore_templateRegister(env, self, a0);
}
export fn Java_IFCore_registeredPartCount(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_registered_part_count());
    return result;
}
export fn @"Java_IFCore_00024_registeredPartCount"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_registeredPartCount(env, self);
}
export fn Java_IFCore_cacheRecord(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    _ = env;
    _ = self;
    if_cache_record(a0);
}
export fn @"Java_IFCore_00024_cacheRecord"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    return Java_IFCore_cacheRecord(env, self, a0);
}
export fn Java_IFCore_cacheHits(env: JniEnv, self: JObject) callconv(.c) i64 {
    _ = env;
    _ = self;
    return @bitCast(if_cache_hits());
}
export fn @"Java_IFCore_00024_cacheHits"(env: JniEnv, self: JObject) callconv(.c) i64 {
    return Java_IFCore_cacheHits(env, self);
}
export fn Java_IFCore_cacheMisses(env: JniEnv, self: JObject) callconv(.c) i64 {
    _ = env;
    _ = self;
    return @bitCast(if_cache_misses());
}
export fn @"Java_IFCore_00024_cacheMisses"(env: JniEnv, self: JObject) callconv(.c) i64 {
    return Java_IFCore_cacheMisses(env, self);
}
export fn Java_IFCore_setJit(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    _ = env;
    _ = self;
    if_set_jit(a0);
}
export fn @"Java_IFCore_00024_setJit"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    return Java_IFCore_setJit(env, self, a0);
}
export fn Java_IFCore_getJit(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result = if_get_jit();
    return result;
}
export fn @"Java_IFCore_00024_getJit"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_getJit(env, self);
}
export fn Java_IFCore_setMemoryLimitMb(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    _ = env;
    _ = self;
    if (jniU32(a0)) |v| if_set_memory_limit_mb(v);
}
export fn @"Java_IFCore_00024_setMemoryLimitMb"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    return Java_IFCore_setMemoryLimitMb(env, self, a0);
}
export fn Java_IFCore_getMemoryLimitMb(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_get_memory_limit_mb());
    return result;
}
export fn @"Java_IFCore_00024_getMemoryLimitMb"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_getMemoryLimitMb(env, self);
}
export fn Java_IFCore_setCacheLimitMb(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    _ = env;
    _ = self;
    if (jniU32(a0)) |v| if_set_cache_limit_mb(v);
}
export fn @"Java_IFCore_00024_setCacheLimitMb"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    return Java_IFCore_setCacheLimitMb(env, self, a0);
}
export fn Java_IFCore_getCacheLimitMb(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_get_cache_limit_mb());
    return result;
}
export fn @"Java_IFCore_00024_getCacheLimitMb"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_getCacheLimitMb(env, self);
}
export fn Java_IFCore_setTor(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    _ = env;
    _ = self;
    if_set_tor(a0);
}
export fn @"Java_IFCore_00024_setTor"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    return Java_IFCore_setTor(env, self, a0);
}
export fn Java_IFCore_getTor(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result = if_get_tor();
    return result;
}
export fn @"Java_IFCore_00024_getTor"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_getTor(env, self);
}
export fn Java_IFCore_partInfoSize(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_part_info_size());
    return result;
}
export fn @"Java_IFCore_00024_partInfoSize"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_partInfoSize(env, self);
}
export fn Java_IFCore_templateAnswer(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result = if_template_answer();
    return result;
}
export fn @"Java_IFCore_00024_templateAnswer"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateAnswer(env, self);
}
export fn Java_IFCore_templateName(env: JniEnv, self: JObject) callconv(.c) JObject {
    _ = self;
    const result = if_template_name();
    return jniNewString(env, result);
}
export fn @"Java_IFCore_00024_templateName"(env: JniEnv, self: JObject) callconv(.c) JObject {
    return Java_IFCore_templateName(env, self);
}
export fn Java_IFCore_templateVersion(env: JniEnv, self: JObject) callconv(.c) JObject {
    _ = self;
    const result = if_template_version();
    return jniNewString(env, result);
}
export fn @"Java_IFCore_00024_templateVersion"(env: JniEnv, self: JObject) callconv(.c) JObject {
    return Java_IFCore_templateVersion(env, self);
}
export fn Java_IFCore_templateVersionCode(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_template_version_code());
    return result;
}
export fn @"Java_IFCore_00024_templateVersionCode"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateVersionCode(env, self);
}
export fn Java_IFCore_templateInfo(env: JniEnv, self: JObject) callconv(.c) JObject {
    _ = self;
    return jniInfoArray(env, if_template_info());
}
export fn @"Java_IFCore_00024_templateInfo"(env: JniEnv, self: JObject) callconv(.c) JObject {
    return Java_IFCore_templateInfo(env, self);
}
export fn Java_IFCore_templateInfoName(env: JniEnv, self: JObject) callconv(.c) JObject {
    _ = self;
    return jniNewString(env, if_template_info().name);
}
export fn @"Java_IFCore_00024_templateInfoName"(env: JniEnv, self: JObject) callconv(.c) JObject {
    return Java_IFCore_templateInfoName(env, self);
}
export fn Java_IFCore_templateCapabilities(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_template_capabilities());
    return result;
}
export fn @"Java_IFCore_00024_templateCapabilities"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateCapabilities(env, self);
}
export fn Java_IFCore_templateInit(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result = if_template_init();
    return result;
}
export fn @"Java_IFCore_00024_templateInit"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateInit(env, self);
}
export fn Java_IFCore_templateDeinit(env: JniEnv, self: JObject) callconv(.c) void {
    _ = env;
    _ = self;
    if_template_deinit();
}
export fn @"Java_IFCore_00024_templateDeinit"(env: JniEnv, self: JObject) callconv(.c) void {
    return Java_IFCore_templateDeinit(env, self);
}
export fn Java_IFCore_templateIsInitialized(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result = if_template_is_initialized();
    return result;
}
export fn @"Java_IFCore_00024_templateIsInitialized"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateIsInitialized(env, self);
}
export fn Java_IFCore_templateInitCount(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_template_init_count());
    return result;
}
export fn @"Java_IFCore_00024_templateInitCount"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateInitCount(env, self);
}
export fn Java_IFCore_templateLastError(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result = if_template_last_error();
    return result;
}
export fn @"Java_IFCore_00024_templateLastError"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateLastError(env, self);
}
export fn Java_IFCore_templateSetJit(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    _ = env;
    _ = self;
    if_template_set_jit(a0);
}
export fn @"Java_IFCore_00024_templateSetJit"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    return Java_IFCore_templateSetJit(env, self, a0);
}
export fn Java_IFCore_templateGetJit(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result = if_template_get_jit();
    return result;
}
export fn @"Java_IFCore_00024_templateGetJit"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateGetJit(env, self);
}
export fn Java_IFCore_templateSetMemoryLimitMb(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    _ = env;
    _ = self;
    if (jniU32(a0)) |v| if_template_set_memory_limit_mb(v);
}
export fn @"Java_IFCore_00024_templateSetMemoryLimitMb"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    return Java_IFCore_templateSetMemoryLimitMb(env, self, a0);
}
export fn Java_IFCore_templateGetMemoryLimitMb(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_template_get_memory_limit_mb());
    return result;
}
export fn @"Java_IFCore_00024_templateGetMemoryLimitMb"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateGetMemoryLimitMb(env, self);
}
export fn Java_IFCore_templateSetCacheLimitMb(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    _ = env;
    _ = self;
    if (jniU32(a0)) |v| if_template_set_cache_limit_mb(v);
}
export fn @"Java_IFCore_00024_templateSetCacheLimitMb"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    return Java_IFCore_templateSetCacheLimitMb(env, self, a0);
}
export fn Java_IFCore_templateGetCacheLimitMb(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result: i32 = @bitCast(if_template_get_cache_limit_mb());
    return result;
}
export fn @"Java_IFCore_00024_templateGetCacheLimitMb"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateGetCacheLimitMb(env, self);
}
export fn Java_IFCore_templateSetTor(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    _ = env;
    _ = self;
    if_template_set_tor(a0);
}
export fn @"Java_IFCore_00024_templateSetTor"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {
    return Java_IFCore_templateSetTor(env, self, a0);
}
export fn Java_IFCore_templateGetTor(env: JniEnv, self: JObject) callconv(.c) i32 {
    _ = env;
    _ = self;
    const result = if_template_get_tor();
    return result;
}
export fn @"Java_IFCore_00024_templateGetTor"(env: JniEnv, self: JObject) callconv(.c) i32 {
    return Java_IFCore_templateGetTor(env, self);
}
export fn Java_IFCore_templateEval(env: JniEnv, self: JObject, a0: JObject) callconv(.c) i32 {
    _ = self;
    const s0 = jniGetString(env, a0);
    if (a0 != null and s0 == null) return -4;
    const result = if_template_eval(s0);
    jniReleaseString(env, a0, s0);
    return result;
}
export fn @"Java_IFCore_00024_templateEval"(env: JniEnv, self: JObject, a0: JObject) callconv(.c) i32 {
    return Java_IFCore_templateEval(env, self, a0);
}
export fn Java_IFCore_templateEvalInto(env: JniEnv, self: JObject, a0: JObject, a1: JObject) callconv(.c) i32 {
    _ = self;
    const s0 = jniGetString(env, a0);
    if (a0 != null and s0 == null) return -4;
    var buf_len: usize = 0;
    var buf_ptr: ?[*]u8 = null;
    if (a1 != null) {
        const LenFn = *const fn (JniEnv, JObject) callconv(.c) i32;
        const len_fn: LenFn = @ptrCast(@alignCast(jniFn(env, 170) orelse {
            jniReleaseString(env, a0, s0);
            return -4;
        }));
        const n = len_fn(env, a1);
        if (n < 0) {
            jniReleaseString(env, a0, s0);
            return -1;
        }
        buf_len = @intCast(n);
        const GetFn = *const fn (JniEnv, JObject, ?*u8) callconv(.c) ?[*]u8;
        const get_fn: GetFn = @ptrCast(@alignCast(jniFn(env, 183) orelse {
            jniReleaseString(env, a0, s0);
            return -4;
        }));
        buf_ptr = get_fn(env, a1, null);
        if (buf_ptr == null and buf_len > 0) {
            jniReleaseString(env, a0, s0);
            return -4;
        }
    }
    const result = if_template_eval_into(s0, buf_ptr, buf_len);
    jniReleaseString(env, a0, s0);
    if (a1 != null and buf_ptr != null) {
        const RelFn = *const fn (JniEnv, JObject, [*]u8, i32) callconv(.c) void;
        const rel_fn: RelFn = @ptrCast(@alignCast(jniFn(env, 191) orelse return -4));
        rel_fn(env, a1, buf_ptr.?, 0);
    }
    return result;
}
export fn @"Java_IFCore_00024_templateEvalInto"(env: JniEnv, self: JObject, a0: JObject, a1: JObject) callconv(.c) i32 {
    return Java_IFCore_templateEvalInto(env, self, a0, a1);
}
export fn Java_IFCore_templateRender(env: JniEnv, self: JObject, a0: JObject, a1: i32, a2: i32) callconv(.c) i32 {
    _ = self;
    const s0 = jniGetString(env, a0);
    if (a0 != null and s0 == null) return -4;
    const w = jniU32(a1) orelse {
        jniReleaseString(env, a0, s0);
        return -1;
    };
    const h = jniU32(a2) orelse {
        jniReleaseString(env, a0, s0);
        return -1;
    };
    const result = if_template_render(s0, w, h);
    jniReleaseString(env, a0, s0);
    return result;
}
export fn @"Java_IFCore_00024_templateRender"(env: JniEnv, self: JObject, a0: JObject, a1: i32, a2: i32) callconv(.c) i32 {
    return Java_IFCore_templateRender(env, self, a0, a1, a2);
}
