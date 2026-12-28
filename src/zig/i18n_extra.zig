const abi = @import("abi.zig");
const c = abi.c;

extern fn if_enc_decode_append_utf8(enc: c_int, data: ?[*]const u8, len: usize, out: ?*abi.Buf, errors: ?*usize) callconv(.c) c_int;
extern fn if_enc_decode_iso2022_append_utf8(state_in: u8, data: ?[*]const u8, len: usize, out: ?*abi.Buf, errors: ?*usize, state_out: ?*u8) callconv(.c) c_int;
extern fn if_enc_encode_append_utf8(enc: c_int, utf8: ?[*]const u8, len: usize, out: ?*abi.Buf, errors: ?*usize) callconv(.c) c_int;
extern fn if_idna_label_to_ascii(utf8: ?[*]const u8, len: usize, out: ?*abi.Buf) callconv(.c) c_int;
extern fn if_idna_label_to_unicode(ascii: ?[*]const u8, len: usize, out: ?*abi.Buf) callconv(.c) c_int;
extern fn if_idna_label_to_ascii_ex(utf8: ?[*]const u8, len: usize, check_hyphens: bool, check_std3: bool, verify_dns_length: bool, out: ?*abi.Buf) callconv(.c) c_int;
extern fn if_idna_label_to_unicode_ex(ascii: ?[*]const u8, len: usize, verify_dns_length: bool, out: ?*abi.Buf) callconv(.c) c_int;
extern fn if_idna_process_label_ex2(utf8: ?[*]const u8, len: usize, transitional: bool, check_std3: bool, check_hyphens: bool, out: ?*abi.Buf) callconv(.c) c_int;
extern fn if_idna_to_ascii(host: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int;

pub const ENC_X_USER_DEFINED: c_int = 100;
pub const ENC_REPLACEMENT: c_int = 101;

const ENC_UTF8: c_int = 1;
const ENC_UTF16LE: c_int = 2;
const ENC_UTF16BE: c_int = 3;
const ENC_UTF32LE: c_int = 4;
const ENC_UTF32BE: c_int = 5;
const ENC_SHIFT_JIS: c_int = 6;
const ENC_EUC_JP: c_int = 7;
const ENC_ISO2022JP: c_int = 8;
const ENC_WINDOWS1252: c_int = 9;
const ENC_ISO8859_2: c_int = 11;
const ENC_ISO8859_15: c_int = 12;
const ENC_WINDOWS1250: c_int = 13;
const ENC_WINDOWS1251: c_int = 14;
const ENC_GBK: c_int = 16;
const ENC_GB18030: c_int = 17;
const ENC_BIG5: c_int = 18;
const ENC_EUC_KR: c_int = 19;
const ENC_WINDOWS874: c_int = 20;
const ENC_WINDOWS1253: c_int = 21;
const ENC_WINDOWS1254: c_int = 22;
const ENC_WINDOWS1255: c_int = 23;
const ENC_WINDOWS1256: c_int = 24;
const ENC_WINDOWS1257: c_int = 25;
const ENC_WINDOWS1258: c_int = 26;
const ENC_ISO8859_3: c_int = 27;
const ENC_ISO8859_4: c_int = 28;
const ENC_ISO8859_5: c_int = 29;
const ENC_ISO8859_6: c_int = 30;
const ENC_ISO8859_7: c_int = 31;
const ENC_ISO8859_8: c_int = 32;
const ENC_ISO8859_10: c_int = 33;
const ENC_ISO8859_13: c_int = 34;
const ENC_ISO8859_14: c_int = 35;
const ENC_ISO8859_16: c_int = 36;
const ENC_KOI8_R: c_int = 37;
const ENC_KOI8_U: c_int = 38;
const ENC_MACINTOSH: c_int = 39;
const ENC_X_MAC_CYRILLIC: c_int = 40;
const ENC_ISO8859_8_I: c_int = 42;
const ENC_IBM866: c_int = 41;

fn bufAppend(out: *abi.Buf, data: [*]const u8, n: usize) bool {
    if (n == 0) return true;
    if (n > ~@as(usize, 0) - 1 or out.len > ~@as(usize, 0) - 1 - n) return false;
    if (out.len + n + 1 > out.cap) {
        var cap: usize = if (out.cap == 0) 64 else out.cap;
        while (cap < out.len + n + 1) {
            if (cap > ~@as(usize, 0) / 2) {
                cap = out.len + n + 1;
                break;
            }
            cap *= 2;
        }
        const raw = c.realloc(out.data, cap) orelse return false;
        out.data = @ptrCast(raw);
        out.cap = cap;
    }
    const dst = out.data orelse return false;
    _ = c.memcpy(dst + out.len, data, n);
    out.len += n;
    dst[out.len] = 0;
    return true;
}
fn bufSlice(out: *abi.Buf, s: []const u8) bool {
    if (s.len == 0) return true;
    return bufAppend(out, s.ptr, s.len);
}
fn bufRollback(out: *abi.Buf, before: usize) void {
    out.len = before;
    if (out.data) |d| {
        if (before < out.cap) d[before] = 0;
    }
}
fn bufByte(out: *abi.Buf, b: u8) bool {
    return bufAppend(out, @ptrCast(&b), 1);
}
fn bufCp(out: *abi.Buf, cp_in: u32) bool {
    var cp = cp_in;
    if (cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) cp = 0xFFFD;
    var tmp: [4]u8 = undefined;
    var n: usize = 0;
    if (cp < 0x80) {
        tmp[0] = @intCast(cp);
        n = 1;
    } else if (cp < 0x800) {
        tmp[0] = @intCast(0xC0 | (cp >> 6));
        tmp[1] = @intCast(0x80 | (cp & 0x3F));
        n = 2;
    } else if (cp < 0x10000) {
        tmp[0] = @intCast(0xE0 | (cp >> 12));
        tmp[1] = @intCast(0x80 | ((cp >> 6) & 0x3F));
        tmp[2] = @intCast(0x80 | (cp & 0x3F));
        n = 3;
    } else {
        tmp[0] = @intCast(0xF0 | (cp >> 18));
        tmp[1] = @intCast(0x80 | ((cp >> 12) & 0x3F));
        tmp[2] = @intCast(0x80 | ((cp >> 6) & 0x3F));
        tmp[3] = @intCast(0x80 | (cp & 0x3F));
        n = 4;
    }
    return bufAppend(out, &tmp, n);
}
fn utf8Next(s: [*]const u8, len: usize, out_cp: *u32) usize {
    if (len == 0) {
        out_cp.* = 0xFFFD;
        return 0;
    }
    const b0 = s[0];
    if (b0 < 0x80) {
        out_cp.* = b0;
        return 1;
    }
    var need: usize = 0;
    var cp: u32 = 0;
    var lo: u8 = 0x80;
    var hi: u8 = 0xBF;
    if (b0 >= 0xC2 and b0 <= 0xDF) {
        need = 2;
        cp = b0 & 0x1F;
    } else if (b0 >= 0xE0 and b0 <= 0xEF) {
        need = 3;
        cp = b0 & 0x0F;
        if (b0 == 0xE0) lo = 0xA0;
        if (b0 == 0xED) hi = 0x9F;
    } else if (b0 >= 0xF0 and b0 <= 0xF4) {
        need = 4;
        cp = b0 & 0x07;
        if (b0 == 0xF0) lo = 0x90;
        if (b0 == 0xF4) hi = 0x8F;
    } else {
        out_cp.* = 0xFFFD;
        return 1;
    }
    var i: usize = 1;
    while (i < need) : (i += 1) {
        if (i >= len) {
            out_cp.* = 0xFFFD;
            return len;
        }
        const b = s[i];
        if (b < 0x80 or b > 0xBF) {
            out_cp.* = 0xFFFD;
            return i;
        }
        const l: u8 = if (i == 1) lo else 0x80;
        const h: u8 = if (i == 1) hi else 0xBF;
        if (b < l or b > h) {
            out_cp.* = 0xFFFD;
            return 1;
        }
        cp = (cp << 6) | (b & 0x3F);
    }
    out_cp.* = cp;
    return need;
}
fn lowerByte(b: u8) u8 {
    return if (b >= 'A' and b <= 'Z') b + 32 else b;
}
fn isWs(b: u8) bool {
    return b == ' ' or b == '\t' or b == '\n' or b == '\r' or b == 0x0C;
}

const LabelEntry = struct { label: []const u8, enc: c_int, name: [*:0]const u8 };
const whatwg_labels = [_]LabelEntry{
    .{ .label = "unicode-1-1-utf-8", .enc = ENC_UTF8, .name = "UTF-8" },
    .{ .label = "unicode11utf8", .enc = ENC_UTF8, .name = "UTF-8" },
    .{ .label = "unicode20utf8", .enc = ENC_UTF8, .name = "UTF-8" },
    .{ .label = "utf-8", .enc = ENC_UTF8, .name = "UTF-8" },
    .{ .label = "utf8", .enc = ENC_UTF8, .name = "UTF-8" },
    .{ .label = "x-unicode20utf8", .enc = ENC_UTF8, .name = "UTF-8" },
    .{ .label = "866", .enc = ENC_IBM866, .name = "IBM866" },
    .{ .label = "cp866", .enc = ENC_IBM866, .name = "IBM866" },
    .{ .label = "csibm866", .enc = ENC_IBM866, .name = "IBM866" },
    .{ .label = "ibm866", .enc = ENC_IBM866, .name = "IBM866" },
    .{ .label = "csisolatin2", .enc = ENC_ISO8859_2, .name = "ISO-8859-2" },
    .{ .label = "iso-8859-2", .enc = ENC_ISO8859_2, .name = "ISO-8859-2" },
    .{ .label = "iso8859-2", .enc = ENC_ISO8859_2, .name = "ISO-8859-2" },
    .{ .label = "iso88592", .enc = ENC_ISO8859_2, .name = "ISO-8859-2" },
    .{ .label = "iso_8859-2", .enc = ENC_ISO8859_2, .name = "ISO-8859-2" },
    .{ .label = "iso_8859-2:1987", .enc = ENC_ISO8859_2, .name = "ISO-8859-2" },
    .{ .label = "l2", .enc = ENC_ISO8859_2, .name = "ISO-8859-2" },
    .{ .label = "latin2", .enc = ENC_ISO8859_2, .name = "ISO-8859-2" },
    .{ .label = "iso-ir-101", .enc = ENC_ISO8859_2, .name = "ISO-8859-2" },
    .{ .label = "csisolatin3", .enc = ENC_ISO8859_3, .name = "ISO-8859-3" },
    .{ .label = "iso-8859-3", .enc = ENC_ISO8859_3, .name = "ISO-8859-3" },
    .{ .label = "iso8859-3", .enc = ENC_ISO8859_3, .name = "ISO-8859-3" },
    .{ .label = "iso88593", .enc = ENC_ISO8859_3, .name = "ISO-8859-3" },
    .{ .label = "iso_8859-3", .enc = ENC_ISO8859_3, .name = "ISO-8859-3" },
    .{ .label = "iso_8859-3:1988", .enc = ENC_ISO8859_3, .name = "ISO-8859-3" },
    .{ .label = "l3", .enc = ENC_ISO8859_3, .name = "ISO-8859-3" },
    .{ .label = "latin3", .enc = ENC_ISO8859_3, .name = "ISO-8859-3" },
    .{ .label = "iso-ir-109", .enc = ENC_ISO8859_3, .name = "ISO-8859-3" },
    .{ .label = "csisolatin4", .enc = ENC_ISO8859_4, .name = "ISO-8859-4" },
    .{ .label = "iso-8859-4", .enc = ENC_ISO8859_4, .name = "ISO-8859-4" },
    .{ .label = "iso8859-4", .enc = ENC_ISO8859_4, .name = "ISO-8859-4" },
    .{ .label = "iso88594", .enc = ENC_ISO8859_4, .name = "ISO-8859-4" },
    .{ .label = "iso_8859-4", .enc = ENC_ISO8859_4, .name = "ISO-8859-4" },
    .{ .label = "iso_8859-4:1988", .enc = ENC_ISO8859_4, .name = "ISO-8859-4" },
    .{ .label = "l4", .enc = ENC_ISO8859_4, .name = "ISO-8859-4" },
    .{ .label = "latin4", .enc = ENC_ISO8859_4, .name = "ISO-8859-4" },
    .{ .label = "iso-ir-110", .enc = ENC_ISO8859_4, .name = "ISO-8859-4" },
    .{ .label = "csisolatincyrillic", .enc = ENC_ISO8859_5, .name = "ISO-8859-5" },
    .{ .label = "cyrillic", .enc = ENC_ISO8859_5, .name = "ISO-8859-5" },
    .{ .label = "iso-8859-5", .enc = ENC_ISO8859_5, .name = "ISO-8859-5" },
    .{ .label = "iso8859-5", .enc = ENC_ISO8859_5, .name = "ISO-8859-5" },
    .{ .label = "iso88595", .enc = ENC_ISO8859_5, .name = "ISO-8859-5" },
    .{ .label = "iso_8859-5", .enc = ENC_ISO8859_5, .name = "ISO-8859-5" },
    .{ .label = "iso_8859-5:1988", .enc = ENC_ISO8859_5, .name = "ISO-8859-5" },
    .{ .label = "iso-ir-144", .enc = ENC_ISO8859_5, .name = "ISO-8859-5" },
    .{ .label = "arabic", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "asmo-708", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "csiso88596e", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "csiso88596i", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "csisolatinarabic", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "ecma-114", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "iso-8859-6", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "iso-8859-6-e", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "iso-8859-6-i", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "iso8859-6", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "iso88596", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "iso_8859-6", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "iso_8859-6:1987", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "iso-ir-127", .enc = ENC_ISO8859_6, .name = "ISO-8859-6" },
    .{ .label = "csisolatingreek", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "ecma-118", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "elot_928", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "greek", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "greek8", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "iso-8859-7", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "iso8859-7", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "iso88597", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "iso_8859-7", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "iso_8859-7:1987", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "sun_eu_greek", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "iso-ir-126", .enc = ENC_ISO8859_7, .name = "ISO-8859-7" },
    .{ .label = "csiso88598e", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "hebrew", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "iso-8859-8", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "iso-8859-8-e", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "iso8859-8", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "iso88598", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "iso_8859-8", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "iso_8859-8:1988", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "visual", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "csisolatinhebrew", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "iso-ir-138", .enc = ENC_ISO8859_8, .name = "ISO-8859-8" },
    .{ .label = "csiso88598i", .enc = ENC_ISO8859_8_I, .name = "ISO-8859-8-I" },
    .{ .label = "iso-8859-8-i", .enc = ENC_ISO8859_8_I, .name = "ISO-8859-8-I" },
    .{ .label = "logical", .enc = ENC_ISO8859_8_I, .name = "ISO-8859-8-I" },
    .{ .label = "csisolatin6", .enc = ENC_ISO8859_10, .name = "ISO-8859-10" },
    .{ .label = "iso-8859-10", .enc = ENC_ISO8859_10, .name = "ISO-8859-10" },
    .{ .label = "iso8859-10", .enc = ENC_ISO8859_10, .name = "ISO-8859-10" },
    .{ .label = "iso885910", .enc = ENC_ISO8859_10, .name = "ISO-8859-10" },
    .{ .label = "l6", .enc = ENC_ISO8859_10, .name = "ISO-8859-10" },
    .{ .label = "latin6", .enc = ENC_ISO8859_10, .name = "ISO-8859-10" },
    .{ .label = "iso-ir-157", .enc = ENC_ISO8859_10, .name = "ISO-8859-10" },
    .{ .label = "iso-8859-13", .enc = ENC_ISO8859_13, .name = "ISO-8859-13" },
    .{ .label = "iso8859-13", .enc = ENC_ISO8859_13, .name = "ISO-8859-13" },
    .{ .label = "iso885913", .enc = ENC_ISO8859_13, .name = "ISO-8859-13" },
    .{ .label = "iso-8859-14", .enc = ENC_ISO8859_14, .name = "ISO-8859-14" },
    .{ .label = "iso8859-14", .enc = ENC_ISO8859_14, .name = "ISO-8859-14" },
    .{ .label = "iso885914", .enc = ENC_ISO8859_14, .name = "ISO-8859-14" },
    .{ .label = "csisolatin9", .enc = ENC_ISO8859_15, .name = "ISO-8859-15" },
    .{ .label = "iso-8859-15", .enc = ENC_ISO8859_15, .name = "ISO-8859-15" },
    .{ .label = "iso8859-15", .enc = ENC_ISO8859_15, .name = "ISO-8859-15" },
    .{ .label = "iso885915", .enc = ENC_ISO8859_15, .name = "ISO-8859-15" },
    .{ .label = "iso_8859-15", .enc = ENC_ISO8859_15, .name = "ISO-8859-15" },
    .{ .label = "l9", .enc = ENC_ISO8859_15, .name = "ISO-8859-15" },
    .{ .label = "iso-8859-16", .enc = ENC_ISO8859_16, .name = "ISO-8859-16" },
    .{ .label = "cskoi8r", .enc = ENC_KOI8_R, .name = "KOI8-R" },
    .{ .label = "koi", .enc = ENC_KOI8_R, .name = "KOI8-R" },
    .{ .label = "koi8", .enc = ENC_KOI8_R, .name = "KOI8-R" },
    .{ .label = "koi8-r", .enc = ENC_KOI8_R, .name = "KOI8-R" },
    .{ .label = "koi8_r", .enc = ENC_KOI8_R, .name = "KOI8-R" },
    .{ .label = "koi8-ru", .enc = ENC_KOI8_U, .name = "KOI8-U" },
    .{ .label = "koi8-u", .enc = ENC_KOI8_U, .name = "KOI8-U" },
    .{ .label = "csmacintosh", .enc = ENC_MACINTOSH, .name = "macintosh" },
    .{ .label = "mac", .enc = ENC_MACINTOSH, .name = "macintosh" },
    .{ .label = "macintosh", .enc = ENC_MACINTOSH, .name = "macintosh" },
    .{ .label = "x-mac-roman", .enc = ENC_MACINTOSH, .name = "macintosh" },
    .{ .label = "x-mac-cyrillic", .enc = ENC_X_MAC_CYRILLIC, .name = "x-mac-cyrillic" },
    .{ .label = "x-mac-ukrainian", .enc = ENC_X_MAC_CYRILLIC, .name = "x-mac-cyrillic" },
    .{ .label = "dos-874", .enc = ENC_WINDOWS874, .name = "windows-874" },
    .{ .label = "iso-8859-11", .enc = ENC_WINDOWS874, .name = "windows-874" },
    .{ .label = "iso8859-11", .enc = ENC_WINDOWS874, .name = "windows-874" },
    .{ .label = "iso885911", .enc = ENC_WINDOWS874, .name = "windows-874" },
    .{ .label = "tis-620", .enc = ENC_WINDOWS874, .name = "windows-874" },
    .{ .label = "windows-874", .enc = ENC_WINDOWS874, .name = "windows-874" },
    .{ .label = "cp1250", .enc = ENC_WINDOWS1250, .name = "windows-1250" },
    .{ .label = "windows-1250", .enc = ENC_WINDOWS1250, .name = "windows-1250" },
    .{ .label = "x-cp1250", .enc = ENC_WINDOWS1250, .name = "windows-1250" },
    .{ .label = "cp1251", .enc = ENC_WINDOWS1251, .name = "windows-1251" },
    .{ .label = "windows-1251", .enc = ENC_WINDOWS1251, .name = "windows-1251" },
    .{ .label = "x-cp1251", .enc = ENC_WINDOWS1251, .name = "windows-1251" },
    .{ .label = "ansi_x3.4-1968", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "ascii", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "cp1252", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "cp819", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "ibm819", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "iso-8859-1", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "iso-ir-100", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "iso8859-1", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "iso88591", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "iso_8859-1", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "iso_8859-1:1987", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "l1", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "latin1", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "us-ascii", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "windows-1252", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "x-cp1252", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "csisolatin1", .enc = ENC_WINDOWS1252, .name = "windows-1252" },
    .{ .label = "cp1253", .enc = ENC_WINDOWS1253, .name = "windows-1253" },
    .{ .label = "windows-1253", .enc = ENC_WINDOWS1253, .name = "windows-1253" },
    .{ .label = "x-cp1253", .enc = ENC_WINDOWS1253, .name = "windows-1253" },
    .{ .label = "cp1254", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "csisolatin5", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "iso-8859-9", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "iso8859-9", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "iso88599", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "iso_8859-9", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "iso_8859-9:1989", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "l5", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "latin5", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "windows-1254", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "x-cp1254", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "iso-ir-148", .enc = ENC_WINDOWS1254, .name = "windows-1254" },
    .{ .label = "cp1255", .enc = ENC_WINDOWS1255, .name = "windows-1255" },
    .{ .label = "windows-1255", .enc = ENC_WINDOWS1255, .name = "windows-1255" },
    .{ .label = "x-cp1255", .enc = ENC_WINDOWS1255, .name = "windows-1255" },
    .{ .label = "cp1256", .enc = ENC_WINDOWS1256, .name = "windows-1256" },
    .{ .label = "windows-1256", .enc = ENC_WINDOWS1256, .name = "windows-1256" },
    .{ .label = "x-cp1256", .enc = ENC_WINDOWS1256, .name = "windows-1256" },
    .{ .label = "cp1257", .enc = ENC_WINDOWS1257, .name = "windows-1257" },
    .{ .label = "windows-1257", .enc = ENC_WINDOWS1257, .name = "windows-1257" },
    .{ .label = "x-cp1257", .enc = ENC_WINDOWS1257, .name = "windows-1257" },
    .{ .label = "cp1258", .enc = ENC_WINDOWS1258, .name = "windows-1258" },
    .{ .label = "windows-1258", .enc = ENC_WINDOWS1258, .name = "windows-1258" },
    .{ .label = "x-cp1258", .enc = ENC_WINDOWS1258, .name = "windows-1258" },
    .{ .label = "chinese", .enc = ENC_GBK, .name = "GBK" },
    .{ .label = "csgb2312", .enc = ENC_GBK, .name = "GBK" },
    .{ .label = "csiso58gb231280", .enc = ENC_GBK, .name = "GBK" },
    .{ .label = "gb2312", .enc = ENC_GBK, .name = "GBK" },
    .{ .label = "gb_2312", .enc = ENC_GBK, .name = "GBK" },
    .{ .label = "gb_2312-80", .enc = ENC_GBK, .name = "GBK" },
    .{ .label = "gbk", .enc = ENC_GBK, .name = "GBK" },
    .{ .label = "iso-ir-58", .enc = ENC_GBK, .name = "GBK" },
    .{ .label = "x-gbk", .enc = ENC_GBK, .name = "GBK" },
    .{ .label = "gb18030", .enc = ENC_GB18030, .name = "GB18030" },
    .{ .label = "big5", .enc = ENC_BIG5, .name = "Big5" },
    .{ .label = "big5-hkscs", .enc = ENC_BIG5, .name = "Big5" },
    .{ .label = "cn-big5", .enc = ENC_BIG5, .name = "Big5" },
    .{ .label = "csbig5", .enc = ENC_BIG5, .name = "Big5" },
    .{ .label = "x-x-big5", .enc = ENC_BIG5, .name = "Big5" },
    .{ .label = "cseucpkdfmtjapanese", .enc = ENC_EUC_JP, .name = "EUC-JP" },
    .{ .label = "euc-jp", .enc = ENC_EUC_JP, .name = "EUC-JP" },
    .{ .label = "x-euc-jp", .enc = ENC_EUC_JP, .name = "EUC-JP" },
    .{ .label = "csiso2022jp", .enc = ENC_ISO2022JP, .name = "ISO-2022-JP" },
    .{ .label = "iso-2022-jp", .enc = ENC_ISO2022JP, .name = "ISO-2022-JP" },
    .{ .label = "csshiftjis", .enc = ENC_SHIFT_JIS, .name = "Shift_JIS" },
    .{ .label = "ms932", .enc = ENC_SHIFT_JIS, .name = "Shift_JIS" },
    .{ .label = "ms_kanji", .enc = ENC_SHIFT_JIS, .name = "Shift_JIS" },
    .{ .label = "shift-jis", .enc = ENC_SHIFT_JIS, .name = "Shift_JIS" },
    .{ .label = "shift_jis", .enc = ENC_SHIFT_JIS, .name = "Shift_JIS" },
    .{ .label = "sjis", .enc = ENC_SHIFT_JIS, .name = "Shift_JIS" },
    .{ .label = "windows-31j", .enc = ENC_SHIFT_JIS, .name = "Shift_JIS" },
    .{ .label = "x-sjis", .enc = ENC_SHIFT_JIS, .name = "Shift_JIS" },
    .{ .label = "cseuckr", .enc = ENC_EUC_KR, .name = "EUC-KR" },
    .{ .label = "csksc56011987", .enc = ENC_EUC_KR, .name = "EUC-KR" },
    .{ .label = "euc-kr", .enc = ENC_EUC_KR, .name = "EUC-KR" },
    .{ .label = "iso-ir-149", .enc = ENC_EUC_KR, .name = "EUC-KR" },
    .{ .label = "korean", .enc = ENC_EUC_KR, .name = "EUC-KR" },
    .{ .label = "ks_c_5601-1987", .enc = ENC_EUC_KR, .name = "EUC-KR" },
    .{ .label = "ks_c_5601-1989", .enc = ENC_EUC_KR, .name = "EUC-KR" },
    .{ .label = "ksc5601", .enc = ENC_EUC_KR, .name = "EUC-KR" },
    .{ .label = "ksc_5601", .enc = ENC_EUC_KR, .name = "EUC-KR" },
    .{ .label = "windows-949", .enc = ENC_EUC_KR, .name = "EUC-KR" },
    .{ .label = "unicodefffe", .enc = ENC_UTF16BE, .name = "UTF-16BE" },
    .{ .label = "utf-16be", .enc = ENC_UTF16BE, .name = "UTF-16BE" },
    .{ .label = "csunicode", .enc = ENC_UTF16LE, .name = "UTF-16LE" },
    .{ .label = "iso-10646-ucs-2", .enc = ENC_UTF16LE, .name = "UTF-16LE" },
    .{ .label = "ucs-2", .enc = ENC_UTF16LE, .name = "UTF-16LE" },
    .{ .label = "unicode", .enc = ENC_UTF16LE, .name = "UTF-16LE" },
    .{ .label = "unicodefeff", .enc = ENC_UTF16LE, .name = "UTF-16LE" },
    .{ .label = "utf-16", .enc = ENC_UTF16LE, .name = "UTF-16LE" },
    .{ .label = "utf-16le", .enc = ENC_UTF16LE, .name = "UTF-16LE" },
    .{ .label = "x-user-defined", .enc = ENC_X_USER_DEFINED, .name = "x-user-defined" },
    .{ .label = "csiso2022kr", .enc = ENC_REPLACEMENT, .name = "replacement" },
    .{ .label = "hz-gb-2312", .enc = ENC_REPLACEMENT, .name = "replacement" },
    .{ .label = "iso-2022-cn", .enc = ENC_REPLACEMENT, .name = "replacement" },
    .{ .label = "iso-2022-cn-ext", .enc = ENC_REPLACEMENT, .name = "replacement" },
    .{ .label = "iso-2022-kr", .enc = ENC_REPLACEMENT, .name = "replacement" },
    .{ .label = "replacement", .enc = ENC_REPLACEMENT, .name = "replacement" },
};

export fn if_enc_whatwg_from_label(label: ?[*:0]const u8, out_enc: ?*c_int, out_name: ?*?[*:0]const u8) callconv(.c) c_int {
    const p = label orelse return abi.ERR_INVALID;
    const total = c.strlen(p);
    var start: usize = 0;
    var end: usize = total;
    while (start < end and isWs(p[start])) start += 1;
    while (end > start and isWs(p[end - 1])) end -= 1;
    const len = end - start;
    if (len == 0 or len > 64) return abi.ERR_NOT_FOUND;
    for (whatwg_labels) |entry| {
        if (entry.label.len != len) continue;
        var ok = true;
        for (0..len) |i| {
            if (lowerByte(p[start + i]) != entry.label[i]) {
                ok = false;
                break;
            }
        }
        if (ok) {
            if (out_enc) |o| o.* = entry.enc;
            if (out_name) |o| o.* = entry.name;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_enc_canonical_name(enc: c_int) callconv(.c) [*:0]const u8 {
    return switch (enc) {
        ENC_UTF8 => "UTF-8",
        ENC_UTF16LE => "UTF-16LE",
        ENC_UTF16BE => "UTF-16BE",
        ENC_UTF32LE => "UTF-32LE",
        ENC_UTF32BE => "UTF-32BE",
        ENC_SHIFT_JIS => "Shift_JIS",
        ENC_EUC_JP => "EUC-JP",
        ENC_ISO2022JP => "ISO-2022-JP",
        ENC_WINDOWS1252 => "windows-1252",
        ENC_ISO8859_2 => "ISO-8859-2",
        ENC_ISO8859_15 => "ISO-8859-15",
        ENC_WINDOWS1250 => "windows-1250",
        ENC_WINDOWS1251 => "windows-1251",
        ENC_GBK => "GBK",
        ENC_GB18030 => "GB18030",
        ENC_BIG5 => "Big5",
        ENC_EUC_KR => "EUC-KR",
        ENC_WINDOWS874 => "windows-874",
        ENC_WINDOWS1253 => "windows-1253",
        ENC_WINDOWS1254 => "windows-1254",
        ENC_WINDOWS1255 => "windows-1255",
        ENC_WINDOWS1256 => "windows-1256",
        ENC_WINDOWS1257 => "windows-1257",
        ENC_WINDOWS1258 => "windows-1258",
        ENC_ISO8859_3 => "ISO-8859-3",
        ENC_ISO8859_4 => "ISO-8859-4",
        ENC_ISO8859_5 => "ISO-8859-5",
        ENC_ISO8859_6 => "ISO-8859-6",
        ENC_ISO8859_7 => "ISO-8859-7",
        ENC_ISO8859_8 => "ISO-8859-8",
        ENC_ISO8859_10 => "ISO-8859-10",
        ENC_ISO8859_13 => "ISO-8859-13",
        ENC_ISO8859_14 => "ISO-8859-14",
        ENC_ISO8859_16 => "ISO-8859-16",
        ENC_KOI8_R => "KOI8-R",
        ENC_KOI8_U => "KOI8-U",
        ENC_X_MAC_CYRILLIC => "x-mac-cyrillic",
        ENC_IBM866 => "IBM866",
        ENC_X_USER_DEFINED => "x-user-defined",
        ENC_REPLACEMENT => "replacement",
        10 => "ISO-8859-1",
        15 => "US-ASCII",
        ENC_MACINTOSH => "macintosh",
        ENC_ISO8859_8_I => "ISO-8859-8-I",
        else => "unknown",
    };
}
export fn if_enc_extra_is_supported(enc: c_int) callconv(.c) bool {
    return (enc >= 1 and enc <= ENC_ISO8859_8_I) or enc == ENC_X_USER_DEFINED or enc == ENC_REPLACEMENT;
}
export fn if_enc_extra_decode_append_utf8(enc: c_int, data: ?[*]const u8, len: usize, out: ?*abi.Buf, errors: ?*usize) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    const p: [*]const u8 = data orelse @ptrCast("");
    if (errors) |e| e.* = 0;
    if (enc == ENC_X_USER_DEFINED) {
        const before = o.len;
        for (0..len) |i| {
            const b = p[i];
            const cp: u32 = if (b < 0x80) b else 0xF780 + @as(u32, b - 0x80);
            if (!bufCp(o, cp)) {
                bufRollback(o, before);
                return abi.ERR_OOM;
            }
        }
        return abi.OK;
    }
    if (enc == ENC_REPLACEMENT) {
        if (len == 0) return abi.OK;
        if (!bufCp(o, 0xFFFD)) return abi.ERR_OOM;
        if (errors) |e| e.* = 1;
        return abi.OK;
    }
    return if_enc_decode_append_utf8(enc, data, len, out, errors);
}
export fn if_enc_extra_encode_append_utf8(enc: c_int, utf8: ?[*]const u8, len: usize, out: ?*abi.Buf, errors: ?*usize) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (len > 0 and utf8 == null) return abi.ERR_INVALID;
    const p: [*]const u8 = utf8 orelse @ptrCast("");
    if (errors) |e| e.* = 0;
    if (enc == ENC_REPLACEMENT) return abi.ERR_UNSUPPORTED;
    if (enc == ENC_X_USER_DEFINED) {
        const before = o.len;
        var i: usize = 0;
        var errs: usize = 0;
        while (i < len) {
            var cp: u32 = 0;
            const n = utf8Next(p + i, len - i, &cp);
            if (n == 0) break;
            const real_fffd = n == 3 and p[i] == 0xEF and p[i + 1] == 0xBF and p[i + 2] == 0xBD;
            if (cp == 0xFFFD and !real_fffd) {
                errs += 1;
                if (!bufByte(o, '?')) {
                    bufRollback(o, before);
                    return abi.ERR_OOM;
                }
            } else if (cp < 0x80) {
                if (!bufByte(o, @intCast(cp))) {
                    bufRollback(o, before);
                    return abi.ERR_OOM;
                }
            } else if (cp >= 0xF780 and cp <= 0xF7FF) {
                if (!bufByte(o, @intCast(0x80 + (cp - 0xF780)))) {
                    bufRollback(o, before);
                    return abi.ERR_OOM;
                }
            } else {
                errs += 1;
                var tmp: [24]u8 = undefined;
                const written = c.snprintf(&tmp, tmp.len, "&#%u;", cp);
                if (written <= 0 or !bufAppend(o, &tmp, @intCast(written))) {
                    bufRollback(o, before);
                    return abi.ERR_OOM;
                }
            }
            i += n;
        }
        if (errors) |e| e.* = errs;
        return abi.OK;
    }
    return if_enc_encode_append_utf8(enc, utf8, len, out, errors);
}

const StreamState = struct {
    enc: c_int,
    pending: [16]u8 = undefined,
    pending_len: usize = 0,
    started: bool = false,
    replacement_done: bool = false,
    iso_state: u8 = 0,
    total_errors: usize = 0,
    finished: bool = false,
};

fn bomPattern(enc: c_int, out: *[4]u8) usize {
    switch (enc) {
        ENC_UTF8 => {
            out.* = .{ 0xEF, 0xBB, 0xBF, 0 };
            return 3;
        },
        ENC_UTF16LE => {
            out.* = .{ 0xFF, 0xFE, 0, 0 };
            return 2;
        },
        ENC_UTF16BE => {
            out.* = .{ 0xFE, 0xFF, 0, 0 };
            return 2;
        },
        ENC_UTF32LE => {
            out.* = .{ 0xFF, 0xFE, 0, 0 };
            return 4;
        },
        ENC_UTF32BE => {
            out.* = .{ 0, 0, 0xFE, 0xFF };
            return 4;
        },
        else => return 0,
    }
}
fn cutUtf8(data: [*]const u8, len: usize) usize {
    var i: usize = 0;
    while (i < len) {
        const b0 = data[i];
        if (b0 < 0x80) {
            i += 1;
            continue;
        }
        var need: usize = 0;
        var lo: u8 = 0x80;
        var hi: u8 = 0xBF;
        if (b0 >= 0xC2 and b0 <= 0xDF) {
            need = 2;
        } else if (b0 >= 0xE0 and b0 <= 0xEF) {
            need = 3;
            if (b0 == 0xE0) lo = 0xA0;
            if (b0 == 0xED) hi = 0x9F;
        } else if (b0 >= 0xF0 and b0 <= 0xF4) {
            need = 4;
            if (b0 == 0xF0) lo = 0x90;
            if (b0 == 0xF4) hi = 0x8F;
        } else {
            i += 1;
            continue;
        }
        const avail = len - i;
        if (avail >= need) {
            var ok = true;
            for (1..need) |k| {
                const b = data[i + k];
                const l: u8 = if (k == 1) lo else 0x80;
                const h: u8 = if (k == 1) hi else 0xBF;
                if (b < l or b > h) ok = false;
            }
            i += if (ok) need else 1;
            continue;
        }
        var prefix_ok = true;
        for (1..avail) |k| {
            const b = data[i + k];
            const l: u8 = if (k == 1) lo else 0x80;
            const h: u8 = if (k == 1) hi else 0xBF;
            if (b < l or b > h) prefix_ok = false;
        }
        if (prefix_ok) return i;
        i += 1;
    }
    return len;
}
fn cutUtf16(data: [*]const u8, len: usize, be: bool) usize {
    var cut = len - (len % 2);
    if (cut >= 2) {
        const u: u32 = if (be) (@as(u32, data[cut - 2]) << 8) | data[cut - 1] else (@as(u32, data[cut - 1]) << 8) | data[cut - 2];
        if (u >= 0xD800 and u <= 0xDBFF) cut -= 2;
    }
    return cut;
}
fn sjisTrailOk(t: u8) bool {
    return (t >= 0x40 and t <= 0x7E) or (t >= 0x80 and t <= 0xFC);
}
fn cutSjis(data: [*]const u8, len: usize) usize {
    var i: usize = 0;
    while (i < len) {
        const b = data[i];
        if (b < 0x80 or b == 0x80 or (b >= 0xA1 and b <= 0xDF)) {
            i += 1;
        } else if ((b >= 0x81 and b <= 0x9F) or (b >= 0xE0 and b <= 0xFC)) {
            if (i + 1 >= len) return i;
            i += if (sjisTrailOk(data[i + 1])) 2 else 1;
        } else {
            i += 1;
        }
    }
    return len;
}
fn cutEucJp(data: [*]const u8, len: usize) usize {
    var i: usize = 0;
    while (i < len) {
        const b = data[i];
        if (b < 0x80) {
            i += 1;
        } else if (b == 0x8E) {
            if (i + 1 >= len) return i;
            i += if (data[i + 1] >= 0xA1 and data[i + 1] <= 0xDF) 2 else 1;
        } else if (b == 0x8F) {
            if (i + 1 >= len) return i;
            if (data[i + 1] < 0xA1 or data[i + 1] > 0xFE) {
                i += 1;
            } else if (i + 2 >= len) {
                return i;
            } else {
                i += if (data[i + 2] >= 0xA1 and data[i + 2] <= 0xFE) 3 else 1;
            }
        } else if (b >= 0xA1 and b <= 0xFE) {
            if (i + 1 >= len) return i;
            i += if (data[i + 1] >= 0xA1 and data[i + 1] <= 0xFE) 2 else 1;
        } else {
            i += 1;
        }
    }
    return len;
}
fn cjkTrailOk(enc: c_int, t: u8) bool {
    if (enc == ENC_BIG5) return (t >= 0x40 and t <= 0x7E) or (t >= 0xA1 and t <= 0xFE);
    if (enc == ENC_EUC_KR) return t >= 0x41 and t <= 0xFE;
    return (t >= 0x40 and t <= 0x7E) or (t >= 0x80 and t <= 0xFE);
}
fn cutCjk(enc: c_int, data: [*]const u8, len: usize) usize {
    var i: usize = 0;
    while (i < len) {
        const b = data[i];
        if (b < 0x81 or b > 0xFE) {
            i += 1;
            continue;
        }
        if (i + 1 >= len) return i;
        const t = data[i + 1];
        if (enc == ENC_GB18030 and t >= 0x30 and t <= 0x39) {
            if (i + 2 >= len) return i;
            if (data[i + 2] < 0x81 or data[i + 2] > 0xFE) {
                i += 1;
                continue;
            }
            if (i + 3 >= len) return i;
            i += if (data[i + 3] >= 0x30 and data[i + 3] <= 0x39) 4 else 1;
            continue;
        }
        i += if (cjkTrailOk(enc, t)) 2 else 1;
    }
    return len;
}
fn isoEscapeLen(data: [*]const u8, len: usize, i: usize, state: *u8) ?usize {
    const avail = len - i;
    if (avail < 2) return null;
    const b1 = data[i + 1];
    if (b1 == '(') {
        if (avail < 3) return null;
        state.* = switch (data[i + 2]) {
            'B' => 0,
            'J' => 1,
            'I' => 4,
            else => return 1,
        };
        return 3;
    }
    if (b1 == '$') {
        if (avail < 3) return null;
        const b2 = data[i + 2];
        if (b2 == '@' or b2 == 'B') {
            state.* = 2;
            return 3;
        }
        if (b2 == '(') {
            if (avail < 4) return null;
            state.* = switch (data[i + 3]) {
                'D' => 3,
                'B', '@' => 2,
                else => return 1,
            };
            return 4;
        }
        return 1;
    }
    return 1;
}
fn cutIso2022(data: [*]const u8, len: usize, state_in: u8, state_out: *u8) usize {
    var state = state_in;
    var i: usize = 0;
    while (i < len) {
        const b = data[i];
        if (b == 0x1B) {
            var next_state = state;
            const n = isoEscapeLen(data, len, i, &next_state) orelse {
                state_out.* = state;
                return i;
            };
            state = next_state;
            i += n;
            continue;
        }
        if (b == 0x0E) {
            state = 4;
            i += 1;
            continue;
        }
        if (b == 0x0F) {
            state = 0;
            i += 1;
            continue;
        }
        if ((state == 2 or state == 3) and b >= 0x21 and b <= 0x7E) {
            if (i + 1 >= len) {
                state_out.* = state;
                return i;
            }
            const t = data[i + 1];
            i += if (t >= 0x21 and t <= 0x7E) 2 else 1;
            continue;
        }
        i += 1;
    }
    state_out.* = state;
    return len;
}
export fn if_enc_stream_new(enc: c_int) callconv(.c) ?*anyopaque {
    if (!if_enc_extra_is_supported(enc)) return null;
    const raw = c.calloc(1, @sizeOf(StreamState)) orelse return null;
    const st: *StreamState = @ptrCast(@alignCast(raw));
    st.enc = enc;
    return raw;
}
export fn if_enc_stream_free(state: ?*anyopaque) callconv(.c) void {
    c.free(state);
}
export fn if_enc_stream_reset(state: ?*anyopaque) callconv(.c) void {
    const raw = state orelse return;
    const st: *StreamState = @ptrCast(@alignCast(raw));
    const enc = st.enc;
    st.* = .{ .enc = enc };
}
export fn if_enc_stream_total_errors(state: ?*anyopaque) callconv(.c) usize {
    const raw = state orelse return 0;
    const st: *StreamState = @ptrCast(@alignCast(raw));
    return st.total_errors;
}
export fn if_enc_stream_feed(state: ?*anyopaque, data: ?[*]const u8, len: usize, final: bool, out: ?*abi.Buf, errors: ?*usize) callconv(.c) c_int {
    const raw = state orelse return abi.ERR_INVALID;
    const st: *StreamState = @ptrCast(@alignCast(raw));
    const o = out orelse return abi.ERR_INVALID;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    if (errors) |e| e.* = 0;
    if (st.finished) {
        st.pending_len = 0;
        st.started = false;
        st.replacement_done = false;
        st.iso_state = 0;
        st.total_errors = 0;
        st.finished = false;
    }
    if (st.enc == ENC_REPLACEMENT) {
        if (len > 0 and !st.replacement_done) {
            if (!bufCp(o, 0xFFFD)) return abi.ERR_OOM;
            st.replacement_done = true;
            st.total_errors += 1;
            if (errors) |e| e.* = 1;
        }
        st.finished = final;
        return abi.OK;
    }
    if (len > ~@as(usize, 0) - st.pending_len) return abi.ERR_OOM;
    const total = st.pending_len + len;
    const combined_raw: ?*anyopaque = if (st.pending_len > 0) (c.malloc(@max(total, 1)) orelse return abi.ERR_OOM) else null;
    defer c.free(combined_raw);
    const combined: [*]const u8 = if (combined_raw) |combined_ptr| @ptrCast(combined_ptr) else if (data) |d| d else "";
    if (st.pending_len > 0) {
        const dst: [*]u8 = @ptrCast(combined_raw.?);
        _ = c.memcpy(dst, &st.pending, st.pending_len);
        if (len > 0) _ = c.memcpy(dst + st.pending_len, data.?, len);
    }
    var cut = total;
    var iso_next = st.iso_state;
    if (!final) {
        var bom: [4]u8 = undefined;
        const bom_len = bomPattern(st.enc, &bom);
        if (!st.started and bom_len > 0 and total < bom_len) {
            var prefix = true;
            for (0..total) |i| {
                if (combined[i] != bom[i]) prefix = false;
            }
            if (prefix) cut = 0;
        }
        if (cut != 0) {
            cut = switch (st.enc) {
                ENC_UTF8 => cutUtf8(combined, total),
                ENC_UTF16LE => cutUtf16(combined, total, false),
                ENC_UTF16BE => cutUtf16(combined, total, true),
                ENC_UTF32LE, ENC_UTF32BE => total - (total % 4),
                ENC_SHIFT_JIS => cutSjis(combined, total),
                ENC_EUC_JP => cutEucJp(combined, total),
                ENC_ISO2022JP => cutIso2022(combined, total, st.iso_state, &iso_next),
                ENC_GBK, ENC_GB18030, ENC_BIG5, ENC_EUC_KR => cutCjk(st.enc, combined, total),
                else => total,
            };
        }
    } else if (st.enc == ENC_ISO2022JP) {
        _ = cutIso2022(combined, total, st.iso_state, &iso_next);
    }
    const rest = total - cut;
    if (rest > st.pending.len) return abi.ERR_INVALID;
    var new_pending: [16]u8 = undefined;
    if (rest > 0) _ = c.memcpy(&new_pending, combined + cut, rest);
    var feed_errors: usize = 0;
    var pos: usize = 0;
    var started = st.started;
    var tmp = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(tmp.data);
    var bom: [4]u8 = undefined;
    const bom_len = bomPattern(st.enc, &bom);
    while (bom_len > 0 and cut - pos >= bom_len) {
        var match = true;
        for (0..bom_len) |i| {
            if (combined[pos + i] != bom[i]) match = false;
        }
        if (!match) break;
        if (started) {
            if (!bufCp(&tmp, 0xFEFF)) return abi.ERR_OOM;
        }
        started = true;
        pos += bom_len;
    }
    if (cut > pos) started = true;
    if (cut > pos) {
        var segment_errors: usize = 0;
        var rc: c_int = abi.OK;
        if (st.enc == ENC_ISO2022JP) {
            var decoded_state: u8 = st.iso_state;
            rc = if_enc_decode_iso2022_append_utf8(st.iso_state, combined + pos, cut - pos, &tmp, &segment_errors, &decoded_state);
            if (rc == abi.OK) iso_next = decoded_state;
        } else {
            rc = if_enc_extra_decode_append_utf8(st.enc, combined + pos, cut - pos, &tmp, &segment_errors);
        }
        if (rc != abi.OK) return rc;
        feed_errors += segment_errors;
    }
    if (tmp.len > 0) {
        const data_ptr = tmp.data orelse return abi.ERR_OOM;
        if (!bufAppend(o, data_ptr, tmp.len)) return abi.ERR_OOM;
    }
    st.started = started;
    if (st.enc == ENC_ISO2022JP) st.iso_state = iso_next;
    if (rest > 0) _ = c.memcpy(&st.pending, &new_pending, rest);
    st.pending_len = rest;
    st.finished = final;
    st.total_errors += feed_errors;
    if (errors) |e| e.* = feed_errors;
    return abi.OK;
}

pub const IDNA_FLAG_TRANSITIONAL: u32 = 1;
pub const IDNA_FLAG_CHECK_HYPHENS: u32 = 2;
pub const IDNA_FLAG_CHECK_STD3: u32 = 4;
pub const IDNA_FLAG_VERIFY_DNS_LENGTH: u32 = 8;
pub const IDNA_FLAG_ALLOW_EMPTY: u32 = 16;

pub const IDNA_ERR_EMPTY_LABEL: u32 = 1;
pub const IDNA_ERR_LABEL_TOO_LONG: u32 = 2;
pub const IDNA_ERR_TOTAL_TOO_LONG: u32 = 4;
pub const IDNA_ERR_HYPHEN: u32 = 8;
pub const IDNA_ERR_STD3: u32 = 16;
pub const IDNA_ERR_INVALID_LABEL: u32 = 32;
pub const IDNA_ERR_BAD_XN: u32 = 64;

fn isLabelSepCp(cp: u32) bool {
    return cp == '.' or cp == 0x3002 or cp == 0xFF0E or cp == 0xFF61;
}
fn startsWithCiBytes(s: [*]const u8, len: usize, prefix: []const u8) bool {
    if (len < prefix.len) return false;
    for (0..prefix.len) |i| {
        if (lowerByte(s[i]) != prefix[i]) return false;
    }
    return true;
}
fn labelStd3Ok(s: [*]const u8, len: usize) bool {
    if (len == 0) return false;
    for (0..len) |i| {
        const ch = s[i];
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-';
        if (!ok) return false;
    }
    return true;
}
fn asciiStd3Ok(s: [*]const u8, len: usize) bool {
    for (0..len) |i| {
        const ch = s[i];
        if (ch >= 0x80) continue;
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-';
        if (!ok) return false;
    }
    return true;
}
fn hyphenRuleBad(s: [*]const u8, len: usize) bool {
    if (len == 0) return false;
    if (s[0] == '-' or s[len - 1] == '-') return true;
    if (len >= 4 and s[2] == '-' and s[3] == '-' and !startsWithCiBytes(s, len, "xn--")) return true;
    return false;
}
fn classifyLabelError(label: [*]const u8, len: usize, flags: u32, err_mask: *u32) void {
    var classified = false;
    if (flags & IDNA_FLAG_CHECK_HYPHENS != 0 and hyphenRuleBad(label, len)) {
        err_mask.* |= IDNA_ERR_HYPHEN;
        classified = true;
    }
    if (flags & IDNA_FLAG_CHECK_STD3 != 0 and !asciiStd3Ok(label, len)) {
        err_mask.* |= IDNA_ERR_STD3;
        classified = true;
    }
    if (flags & IDNA_FLAG_VERIFY_DNS_LENGTH != 0 and len > 63) {
        var all_ascii = true;
        for (0..len) |i| if (label[i] >= 0x80) {
            all_ascii = false;
        };
        if (all_ascii) {
            err_mask.* |= IDNA_ERR_LABEL_TOO_LONG;
            classified = true;
        }
    }
    if (!classified) err_mask.* |= IDNA_ERR_INVALID_LABEL;
}
fn convertLabelEx(label: [*]const u8, len: usize, flags: u32, to_ascii: bool, out: *abi.Buf, err_mask: *u32) c_int {
    if (!to_ascii) {
        if (flags & IDNA_FLAG_VERIFY_DNS_LENGTH != 0 and len > 63) {
            var all_ascii = true;
            for (0..len) |i| if (label[i] >= 0x80) {
                all_ascii = false;
            };
            if (all_ascii) {
                err_mask.* |= IDNA_ERR_LABEL_TOO_LONG;
                return abi.ERR_INVALID;
            }
        }
        var decoded = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(decoded.data);
        const rc = if_idna_label_to_unicode_ex(label, len, flags & IDNA_FLAG_VERIFY_DNS_LENGTH != 0, &decoded);
        if (rc != abi.OK) {
            if (startsWithCiBytes(label, len, "xn--")) err_mask.* |= IDNA_ERR_BAD_XN;
            err_mask.* |= IDNA_ERR_INVALID_LABEL;
            return rc;
        }
        if (decoded.len == 0) {
            err_mask.* |= IDNA_ERR_INVALID_LABEL;
            return abi.ERR_INVALID;
        }
        const dd = decoded.data orelse return abi.ERR_OOM;
        if (flags & IDNA_FLAG_CHECK_HYPHENS != 0 and hyphenRuleBad(dd, decoded.len)) {
            err_mask.* |= IDNA_ERR_HYPHEN;
            return abi.ERR_INVALID;
        }
        if (flags & IDNA_FLAG_CHECK_STD3 != 0 and !asciiStd3Ok(dd, decoded.len)) {
            err_mask.* |= IDNA_ERR_STD3;
            return abi.ERR_INVALID;
        }
        if (!bufAppend(out, dd, decoded.len)) return abi.ERR_OOM;
        return abi.OK;
    }
    if (startsWithCiBytes(label, len, "xn--")) {
        var decoded = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(decoded.data);
        if (if_idna_label_to_unicode_ex(label, len, flags & IDNA_FLAG_VERIFY_DNS_LENGTH != 0, &decoded) != abi.OK) {
            err_mask.* |= IDNA_ERR_BAD_XN | IDNA_ERR_INVALID_LABEL;
            return abi.ERR_INVALID;
        }
        if (flags & IDNA_FLAG_CHECK_HYPHENS != 0) {
            const dd = decoded.data orelse return abi.ERR_OOM;
            if (hyphenRuleBad(dd, decoded.len)) {
                err_mask.* |= IDNA_ERR_HYPHEN;
                return abi.ERR_INVALID;
            }
        }
        if (flags & IDNA_FLAG_CHECK_STD3 != 0 and !labelStd3Ok(label, len)) {
            err_mask.* |= IDNA_ERR_STD3;
            return abi.ERR_INVALID;
        }
        if (flags & IDNA_FLAG_CHECK_STD3 != 0) {
            const dd = decoded.data orelse return abi.ERR_OOM;
            if (!asciiStd3Ok(dd, decoded.len)) {
                err_mask.* |= IDNA_ERR_STD3;
                return abi.ERR_INVALID;
            }
        }
        if (flags & IDNA_FLAG_VERIFY_DNS_LENGTH != 0 and (len == 0 or len > 63)) {
            err_mask.* |= IDNA_ERR_LABEL_TOO_LONG;
            return abi.ERR_INVALID;
        }
        var has_upper = false;
        for (0..len) |i| {
            if (label[i] >= 'A' and label[i] <= 'Z') has_upper = true;
        }
        if (!has_upper) {
            if (!bufAppend(out, label, len)) return abi.ERR_OOM;
        } else {
            for (0..len) |i| {
                if (!bufByte(out, lowerByte(label[i]))) return abi.ERR_OOM;
            }
        }
        return abi.OK;
    }
    if (flags & IDNA_FLAG_CHECK_HYPHENS != 0 and hyphenRuleBad(label, len)) {
        err_mask.* |= IDNA_ERR_HYPHEN;
        return abi.ERR_INVALID;
    }
    if (flags & IDNA_FLAG_CHECK_STD3 != 0 and !asciiStd3Ok(label, len)) {
        err_mask.* |= IDNA_ERR_STD3;
        return abi.ERR_INVALID;
    }
    var input = label;
    var input_len = len;
    var processed = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(processed.data);
    if (flags & IDNA_FLAG_TRANSITIONAL != 0) {
        if (if_idna_process_label_ex2(label, len, true, flags & IDNA_FLAG_CHECK_STD3 != 0, flags & IDNA_FLAG_CHECK_HYPHENS != 0, &processed) != abi.OK) {
            classifyLabelError(label, len, flags, err_mask);
            return abi.ERR_INVALID;
        }
        input = processed.data orelse return abi.ERR_OOM;
        input_len = processed.len;
    }
    const before = out.len;
    const rc = if_idna_label_to_ascii_ex(input, input_len, flags & IDNA_FLAG_CHECK_HYPHENS != 0, flags & IDNA_FLAG_CHECK_STD3 != 0, flags & IDNA_FLAG_VERIFY_DNS_LENGTH != 0, out);
    if (rc != abi.OK) {
        if (rc != abi.ERR_OOM) classifyLabelError(input, input_len, flags, err_mask);
        return rc;
    }
    const produced = (out.data orelse return abi.ERR_OOM) + before;
    const produced_len = out.len - before;
    if (flags & IDNA_FLAG_CHECK_HYPHENS != 0) {
        if (produced_len > 0 and (produced[0] == '-' or produced[produced_len - 1] == '-')) {
            err_mask.* |= IDNA_ERR_HYPHEN;
            bufRollback(out, before);
            return abi.ERR_INVALID;
        }
        if (produced_len >= 4 and produced[2] == '-' and produced[3] == '-' and !startsWithCiBytes(produced, produced_len, "xn--")) {
            err_mask.* |= IDNA_ERR_HYPHEN;
            bufRollback(out, before);
            return abi.ERR_INVALID;
        }
    }
    if (flags & IDNA_FLAG_CHECK_STD3 != 0 and !labelStd3Ok(produced, produced_len)) {
        err_mask.* |= IDNA_ERR_STD3;
        bufRollback(out, before);
        return abi.ERR_INVALID;
    }
    if (flags & IDNA_FLAG_VERIFY_DNS_LENGTH != 0 and (produced_len == 0 or produced_len > 63)) {
        err_mask.* |= IDNA_ERR_LABEL_TOO_LONG;
        bufRollback(out, before);
        return abi.ERR_INVALID;
    }
    return abi.OK;
}
fn hostConvertEx(host: [*:0]const u8, flags: u32, to_ascii: bool, out: *abi.Buf, err_mask: *u32) c_int {
    const total = c.strlen(host);
    if (total == 0) {
        if (flags & IDNA_FLAG_ALLOW_EMPTY != 0) return abi.OK;
        err_mask.* |= IDNA_ERR_EMPTY_LABEL;
        return abi.ERR_INVALID;
    }
    var end = total;
    var trailing_dot = false;
    {
        const sep_len: usize = if (host[total - 1] == '.')
            1
        else if (total >= 3 and host[total - 3] == 0xE3 and host[total - 2] == 0x80 and host[total - 1] == 0x82)
            3
        else if (total >= 3 and host[total - 3] == 0xEF and host[total - 2] == 0xBC and host[total - 1] == 0x8E)
            3
        else if (total >= 3 and host[total - 3] == 0xEF and host[total - 2] == 0xBD and host[total - 1] == 0xA1)
            3
        else
            0;
        if (sep_len > 0 and total > sep_len) {
            trailing_dot = true;
            end = total - sep_len;
        } else if (sep_len > 0 and total == sep_len) {
            if (total == 1 and flags & IDNA_FLAG_ALLOW_EMPTY != 0) {
                if (!bufByte(out, '.')) return abi.ERR_OOM;
                return abi.OK;
            }
            err_mask.* |= IDNA_ERR_EMPTY_LABEL;
            return abi.ERR_INVALID;
        }
    }
    const before = out.len;
    var label_start: usize = 0;
    var i: usize = 0;
    var labels: usize = 0;
    while (i <= end) {
        var at_sep = i == end;
        var sep_len: usize = 0;
        if (i < end) {
            var cp: u32 = 0;
            const n = utf8Next(host + i, end - i, &cp);
            if (n == 0) break;
            if (isLabelSepCp(cp)) {
                at_sep = true;
                sep_len = n;
            } else {
                i += n;
                continue;
            }
        }
        if (at_sep) {
            const llen = i - label_start;
            if (llen == 0) {
                err_mask.* |= IDNA_ERR_EMPTY_LABEL;
                bufRollback(out, before);
                return abi.ERR_INVALID;
            }
            if (to_ascii and flags & IDNA_FLAG_VERIFY_DNS_LENGTH != 0 and labels >= 127) {
                err_mask.* |= IDNA_ERR_TOTAL_TOO_LONG;
                bufRollback(out, before);
                return abi.ERR_INVALID;
            }
            if (labels > 0 and !bufByte(out, '.')) {
                bufRollback(out, before);
                return abi.ERR_OOM;
            }
            const rc = convertLabelEx(host + label_start, llen, flags, to_ascii, out, err_mask);
            if (rc != abi.OK) {
                bufRollback(out, before);
                return rc;
            }
            labels += 1;
            i += sep_len;
            label_start = i;
            if (sep_len == 0) break;
        }
    }
    if (trailing_dot and !bufByte(out, '.')) {
        bufRollback(out, before);
        return abi.ERR_OOM;
    }
    if (to_ascii and flags & IDNA_FLAG_VERIFY_DNS_LENGTH != 0) {
        const produced_len = out.len - before;
        const limit: usize = if (trailing_dot) 254 else 253;
        if (produced_len > limit) {
            err_mask.* |= IDNA_ERR_TOTAL_TOO_LONG;
            bufRollback(out, before);
            return abi.ERR_INVALID;
        }
    }
    return abi.OK;
}
export fn if_idna_to_ascii_ex(host: ?[*:0]const u8, flags: u32, out: ?*abi.Buf, err_mask: ?*u32) callconv(.c) c_int {
    const h = host orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var mask: u32 = 0;
    const rc = hostConvertEx(h, flags, true, o, &mask);
    if (err_mask) |e| e.* = mask;
    return rc;
}
export fn if_idna_to_unicode_ex(host: ?[*:0]const u8, flags: u32, out: ?*abi.Buf, err_mask: ?*u32) callconv(.c) c_int {
    const h = host orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var mask: u32 = 0;
    const rc = hostConvertEx(h, flags, false, o, &mask);
    if (err_mask) |e| e.* = mask;
    return rc;
}
export fn if_idna_hosts_equal(a: ?[*:0]const u8, b: ?[*:0]const u8) callconv(.c) bool {
    const ap = a orelse return false;
    const bp = b orelse return false;
    var ba = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    var bb = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(ba.data);
    defer c.free(bb.data);
    if (if_idna_to_ascii(ap, &ba) != abi.OK) return false;
    if (if_idna_to_ascii(bp, &bb) != abi.OK) return false;
    var la = ba.len;
    var lb = bb.len;
    const da = ba.data orelse return false;
    const db = bb.data orelse return false;
    if (la > 0 and da[la - 1] == '.') la -= 1;
    if (lb > 0 and db[lb - 1] == '.') lb -= 1;
    if (la != lb) return false;
    for (0..la) |i| {
        if (lowerByte(da[i]) != lowerByte(db[i])) return false;
    }
    return true;
}
export fn if_idna_is_canonical_ascii(host: ?[*:0]const u8) callconv(.c) bool {
    const h = host orelse return false;
    const total = c.strlen(h);
    if (total == 0 or total > 254) return false;
    var buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(buf.data);
    if (if_idna_to_ascii(h, &buf) != abi.OK) return false;
    if (buf.len != total) return false;
    const d = buf.data orelse return false;
    for (0..total) |i| {
        if (d[i] != h[i]) return false;
    }
    return true;
}

const ScriptRange = struct { lo: u32, hi: u32, bit: u32 };
const script_ranges = [_]ScriptRange{
    .{ .lo = 0x0041, .hi = 0x005A, .bit = 0 },
    .{ .lo = 0x0061, .hi = 0x007A, .bit = 0 },
    .{ .lo = 0x00C0, .hi = 0x024F, .bit = 0 },
    .{ .lo = 0x1E00, .hi = 0x1EFF, .bit = 0 },
    .{ .lo = 0x2C60, .hi = 0x2C7F, .bit = 0 },
    .{ .lo = 0xA720, .hi = 0xA7FF, .bit = 0 },
    .{ .lo = 0xAB30, .hi = 0xAB6F, .bit = 0 },
    .{ .lo = 0xFF21, .hi = 0xFF3A, .bit = 0 },
    .{ .lo = 0xFF41, .hi = 0xFF5A, .bit = 0 },
    .{ .lo = 0x0370, .hi = 0x03FF, .bit = 1 },
    .{ .lo = 0x1F00, .hi = 0x1FFF, .bit = 1 },
    .{ .lo = 0x0400, .hi = 0x04FF, .bit = 2 },
    .{ .lo = 0x0500, .hi = 0x052F, .bit = 2 },
    .{ .lo = 0x2DE0, .hi = 0x2DFF, .bit = 2 },
    .{ .lo = 0xA640, .hi = 0xA69F, .bit = 2 },
    .{ .lo = 0x1C80, .hi = 0x1C8F, .bit = 2 },
    .{ .lo = 0x0530, .hi = 0x058F, .bit = 3 },
    .{ .lo = 0xFB13, .hi = 0xFB17, .bit = 3 },
    .{ .lo = 0x0590, .hi = 0x05FF, .bit = 4 },
    .{ .lo = 0xFB1D, .hi = 0xFB4F, .bit = 4 },
    .{ .lo = 0x0600, .hi = 0x06FF, .bit = 5 },
    .{ .lo = 0x0750, .hi = 0x077F, .bit = 5 },
    .{ .lo = 0x08A0, .hi = 0x08FF, .bit = 5 },
    .{ .lo = 0xFB50, .hi = 0xFDFF, .bit = 5 },
    .{ .lo = 0xFE70, .hi = 0xFEFF, .bit = 5 },
    .{ .lo = 0x0700, .hi = 0x074F, .bit = 6 },
    .{ .lo = 0x0780, .hi = 0x07BF, .bit = 7 },
    .{ .lo = 0x0900, .hi = 0x097F, .bit = 8 },
    .{ .lo = 0x0980, .hi = 0x09FF, .bit = 9 },
    .{ .lo = 0x0A00, .hi = 0x0A7F, .bit = 10 },
    .{ .lo = 0x0A80, .hi = 0x0AFF, .bit = 11 },
    .{ .lo = 0x0B00, .hi = 0x0B7F, .bit = 12 },
    .{ .lo = 0x0B80, .hi = 0x0BFF, .bit = 13 },
    .{ .lo = 0x0C00, .hi = 0x0C7F, .bit = 14 },
    .{ .lo = 0x0C80, .hi = 0x0CFF, .bit = 15 },
    .{ .lo = 0x0D00, .hi = 0x0D7F, .bit = 16 },
    .{ .lo = 0x0E00, .hi = 0x0E7F, .bit = 17 },
    .{ .lo = 0x0E80, .hi = 0x0EFF, .bit = 18 },
    .{ .lo = 0x0F00, .hi = 0x0FFF, .bit = 19 },
    .{ .lo = 0x1000, .hi = 0x109F, .bit = 20 },
    .{ .lo = 0x10A0, .hi = 0x10FF, .bit = 21 },
    .{ .lo = 0x2D00, .hi = 0x2D2F, .bit = 21 },
    .{ .lo = 0x1100, .hi = 0x11FF, .bit = 22 },
    .{ .lo = 0x3130, .hi = 0x318F, .bit = 22 },
    .{ .lo = 0xAC00, .hi = 0xD7AF, .bit = 22 },
    .{ .lo = 0xA960, .hi = 0xA97F, .bit = 22 },
    .{ .lo = 0xD7B0, .hi = 0xD7FF, .bit = 22 },
    .{ .lo = 0x1200, .hi = 0x137F, .bit = 23 },
    .{ .lo = 0x13A0, .hi = 0x13FF, .bit = 24 },
    .{ .lo = 0x1400, .hi = 0x167F, .bit = 25 },
    .{ .lo = 0x1680, .hi = 0x169F, .bit = 26 },
    .{ .lo = 0x16A0, .hi = 0x16FF, .bit = 27 },
    .{ .lo = 0x1700, .hi = 0x171F, .bit = 28 },
    .{ .lo = 0x1720, .hi = 0x173F, .bit = 28 },
    .{ .lo = 0x1740, .hi = 0x175F, .bit = 28 },
    .{ .lo = 0x1760, .hi = 0x177F, .bit = 28 },
    .{ .lo = 0x1780, .hi = 0x17FF, .bit = 29 },
    .{ .lo = 0x1800, .hi = 0x18AF, .bit = 30 },
    .{ .lo = 0x3040, .hi = 0x309F, .bit = 31 },
    .{ .lo = 0x30A0, .hi = 0x30FF, .bit = 32 },
    .{ .lo = 0x31F0, .hi = 0x31FF, .bit = 32 },
    .{ .lo = 0xFF66, .hi = 0xFF9D, .bit = 32 },
    .{ .lo = 0x4E00, .hi = 0x9FFF, .bit = 33 },
    .{ .lo = 0x3400, .hi = 0x4DBF, .bit = 33 },
    .{ .lo = 0xF900, .hi = 0xFAFF, .bit = 33 },
    .{ .lo = 0x20000, .hi = 0x2FA1F, .bit = 33 },
};
fn scriptBit(cp: u32) u64 {
    for (script_ranges) |r| {
        if (cp >= r.lo and cp <= r.hi) {
            if (r.bit >= 32) return @as(u64, 1) << @intCast(r.bit);
            return @as(u64, 1) << @intCast(r.bit);
        }
    }
    return 0;
}
export fn if_idna_label_script_mask(utf8: ?[*]const u8, len: usize) callconv(.c) u64 {
    const p = utf8 orelse return 0;
    var mask: u64 = 0;
    var i: usize = 0;
    while (i < len) {
        var cp: u32 = 0;
        const n = utf8Next(p + i, len - i, &cp);
        if (n == 0) break;
        mask |= scriptBit(cp);
        i += n;
    }
    return mask;
}
export fn if_idna_label_mixed_script(utf8: ?[*]const u8, len: usize) callconv(.c) bool {
    const mask = if_idna_label_script_mask(utf8, len);
    const japanese: u64 = (@as(u64, 1) << 31) | (@as(u64, 1) << 32) | (@as(u64, 1) << 33);
    if (mask & ~japanese == 0) return false;
    var m = mask;
    if (m & japanese != 0) m = (m & ~japanese) | (@as(u64, 1) << 31);
    return (m & (m - 1)) != 0;
}
fn skeletonCp(cp: u32) u32 {
    return switch (cp) {
        0x0430, 0x03B1, 0x0251 => 'a',
        0x0435, 0x03B5 => 'e',
        0x043E, 0x03BF, 0x0585 => 'o',
        0x0440, 0x03C1 => 'p',
        0x0441, 0x03F2 => 'c',
        0x0443, 0x03B3 => 'y',
        0x0445, 0x03C7 => 'x',
        0x0455 => 's',
        0x0456, 0x0457, 0x03B9, 0x0131 => 'i',
        0x0458, 0x03F3 => 'j',
        0x04BB, 0x03B7 => 'h',
        0x043A, 0x03BA => 'k',
        0x043C, 0x03BC => 'm',
        0x043D => 'h',
        0x0442, 0x03C4 => 't',
        0x0432, 0x03B2 => 'b',
        0x0410, 0x0391 => 'a',
        0x0412, 0x0392 => 'b',
        0x0415, 0x0395 => 'e',
        0x0417 => '3',
        0x041A, 0x039A => 'k',
        0x041C, 0x039C => 'm',
        0x041D, 0x0397 => 'h',
        0x041E, 0x039F => 'o',
        0x0420, 0x03A1 => 'p',
        0x0421, 0x03F9 => 'c',
        0x0422, 0x03A4 => 't',
        0x0425, 0x03A7 => 'x',
        0x0405 => 's',
        0x0406, 0x0407, 0x0399 => 'i',
        0x0408 => 'j',
        0x03BD => 'v',
        0x03C9 => 'w',
        0x2010, 0x2011, 0x2012, 0x2013, 0x2014, 0x2212, 0xFF0D => '-',
        0x3002, 0xFF0E, 0xFF61 => '.',
        else => {
            if (cp >= 0xFF21 and cp <= 0xFF3A) return cp - 0xFF21 + 'a';
            if (cp >= 0xFF41 and cp <= 0xFF5A) return cp - 0xFF41 + 'a';
            if (cp >= 0xFF10 and cp <= 0xFF19) return cp - 0xFF10 + '0';
            if (cp >= 'A' and cp <= 'Z') return cp + 32;
            return cp;
        },
    };
}
export fn if_idna_confusable_skeleton(utf8: ?[*]const u8, len: usize, out: ?*abi.Buf) callconv(.c) c_int {
    const p = utf8 orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const before = o.len;
    var i: usize = 0;
    while (i < len) {
        var cp: u32 = 0;
        const n = utf8Next(p + i, len - i, &cp);
        if (n == 0) break;
        const real_fffd = n == 3 and p[i] == 0xEF and p[i + 1] == 0xBF and p[i + 2] == 0xBD;
        if (cp == 0xFFFD and !real_fffd) {
            bufRollback(o, before);
            return abi.ERR_INVALID;
        }
        if (!bufCp(o, skeletonCp(cp))) {
            bufRollback(o, before);
            return abi.ERR_OOM;
        }
        i += n;
    }
    return abi.OK;
}
export fn if_idna_looks_like_ascii(utf8: ?[*]const u8, len: usize) callconv(.c) bool {
    const p = utf8 orelse return false;
    var has_non_ascii = false;
    var i: usize = 0;
    while (i < len) {
        var cp: u32 = 0;
        const n = utf8Next(p + i, len - i, &cp);
        if (n == 0) break;
        if (cp >= 0x80) {
            has_non_ascii = true;
            if (skeletonCp(cp) >= 0x80) return false;
        }
        i += n;
    }
    return has_non_ascii;
}
