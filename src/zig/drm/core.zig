const abi = @import("../abi.zig");
const builtin = @import("builtin");
const crypto = @import("../crypto.zig");
const c = abi.c;

pub const ERR_FORMAT: c_int = -30;
pub const ERR_SIGNATURE: c_int = -31;
pub const ERR_EXPIRED: c_int = -32;
pub const ERR_NOT_YET_VALID: c_int = -33;
pub const ERR_REVOKED: c_int = -34;
pub const ERR_POLICY: c_int = -35;
pub const ERR_UNWRAP: c_int = -36;
pub const ERR_DEVICE: c_int = -37;
pub const ERR_NO_KEY: c_int = -38;
pub const ERR_BUFFER: c_int = -39;
pub const ERR_NO_ROUTE: c_int = -40;
pub const ERR_STORAGE: c_int = -41;
pub const INIT_MASK_CENC: u32 = 1;
pub const INIT_MASK_KEYIDS: u32 = 2;
pub const INIT_MASK_WEBM: u32 = 4;
pub const MAX_PERSISTED_BLOB: usize = 32768;

pub const SCHEME_CENC: u32 = 1;
pub const SCHEME_CBCS: u32 = 2;
pub const SESSION_TEMPORARY: u32 = 1;
pub const SESSION_PERSISTENT_LICENSE: u32 = 2;
pub const SESSION_PERSISTENT_USAGE_RECORD: u32 = 4;
pub const CAP_DECRYPT_IN_CORE: u32 = 1;
pub const CAP_BRIDGE_ONLY: u32 = 2;
pub const CAP_CLEARKEY_JSON: u32 = 4;
pub const CAP_WRAPPED_LICENSE: u32 = 8;
pub const CAP_PERSISTENT: u32 = 16;
pub const CAP_DISTINCTIVE_ID: u32 = 32;
pub const POLICY_PERSISTENT: u32 = 1;
pub const POLICY_OFFLINE: u32 = 2;
pub const POLICY_HDCP_REQUIRED: u32 = 4;
pub const POLICY_OUTPUT_PROTECTION: u32 = 8;
pub const ROUTE_NONE: c_int = 0;
pub const ROUTE_CORE: c_int = 1;
pub const ROUTE_PLATFORM: c_int = 2;
pub const ROUTE_CORE_OR_PLATFORM: c_int = 3;
pub const LICENSE_LEN: usize = 156;
pub const LICENSE_V2_LEN: usize = 232;
pub const SIG_ED25519: u8 = 1;
pub const MAX_ISSUERS: usize = 8;
pub const MAX_KEYS: usize = 16;
pub const MAX_SESSIONS: usize = 8;

pub const KeySystem = extern struct {
    key_system: ?[*:0]const u8,
    alias: ?[*:0]const u8,
    name: ?[*:0]const u8,
    system_id: [16]u8,
    schemes: u32,
    session_types: u32,
    caps: u32,
    max_robustness: c_int,
    license_format: ?[*:0]const u8,
    route_kind: c_int,
    init_data_types: u32 = INIT_MASK_CENC,
};

pub const key_systems = [_]KeySystem{
    .{
        .key_system = "org.w3.clearkey",
        .alias = null,
        .name = "ClearKey",
        .system_id = .{ 0x10, 0x77, 0xef, 0xec, 0xc0, 0xb2, 0x4d, 0x02, 0xac, 0xe3, 0x3c, 0x1e, 0x52, 0xe2, 0xfb, 0x4b },
        .schemes = SCHEME_CENC | SCHEME_CBCS,
        .session_types = SESSION_TEMPORARY,
        .caps = CAP_DECRYPT_IN_CORE | CAP_CLEARKEY_JSON,
        .max_robustness = 1,
        .license_format = "JWK JSON, oct keys",
        .route_kind = ROUTE_CORE,
        .init_data_types = INIT_MASK_CENC | INIT_MASK_KEYIDS | INIT_MASK_WEBM,
    },
    .{
        .key_system = "app.kyrokageame.illca.drm",
        .alias = null,
        .name = "Illca DRM",
        .system_id = .{ 0xad, 0x1e, 0x74, 0x68, 0x79, 0x73, 0x74, 0x44, 0x52, 0x4d, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01 },
        .schemes = SCHEME_CENC | SCHEME_CBCS,
        .session_types = SESSION_TEMPORARY | SESSION_PERSISTENT_LICENSE | SESSION_PERSISTENT_USAGE_RECORD,
        .caps = CAP_DECRYPT_IN_CORE | CAP_WRAPPED_LICENSE | CAP_PERSISTENT | CAP_DISTINCTIVE_ID,
        .max_robustness = 1,
        .license_format = "Illca wrapped license (ADL1, ADL2 Ed25519, ADL3 TLV Ed25519/ECDSA P-256/RSA; BDL1 accepted)",
        .route_kind = ROUTE_CORE,
        .init_data_types = INIT_MASK_CENC | INIT_MASK_KEYIDS | INIT_MASK_WEBM,
    },
    .{
        .key_system = "app.kyrokageame.baccus.drm",
        .alias = null,
        .name = "Baccus DRM",
        .system_id = .{ 0xba, 0xcc, 0x05, 0x10, 0x1e, 0x7a, 0x4b, 0x00, 0x9d, 0x72, 0x6d, 0x01, 0x00, 0x00, 0x00, 0x01 },
        .schemes = SCHEME_CENC | SCHEME_CBCS,
        .session_types = SESSION_TEMPORARY | SESSION_PERSISTENT_LICENSE | SESSION_PERSISTENT_USAGE_RECORD,
        .caps = CAP_DECRYPT_IN_CORE | CAP_WRAPPED_LICENSE | CAP_PERSISTENT | CAP_DISTINCTIVE_ID,
        .max_robustness = 1,
        .license_format = "Baccus wrapped license (BDL1; ADL1/ADL2/ADL3 accepted)",
        .route_kind = ROUTE_CORE,
        .init_data_types = INIT_MASK_CENC | INIT_MASK_KEYIDS | INIT_MASK_WEBM,
    },
    .{
        .key_system = "com.huawei.wiseplay",
        .alias = "com.wiseplay.drm",
        .name = "ChinaDRM (WisePlay)",
        .system_id = .{ 0x3d, 0x5e, 0x6d, 0x35, 0x9b, 0x9a, 0x41, 0xe8, 0xb8, 0x43, 0xdd, 0x3c, 0x6e, 0x72, 0xc4, 0x2c },
        .schemes = SCHEME_CENC | SCHEME_CBCS,
        .session_types = SESSION_TEMPORARY | SESSION_PERSISTENT_LICENSE,
        .caps = CAP_DECRYPT_IN_CORE | CAP_WRAPPED_LICENSE | CAP_PERSISTENT,
        .max_robustness = 1,
        .license_format = "wrapped license (ADL1/ADL2/ADL3/BDL1) in core; proprietary license via platform CDM bridge",
        .route_kind = ROUTE_CORE_OR_PLATFORM,
    },
    .{
        .key_system = "com.widevine.alpha",
        .alias = null,
        .name = "Widevine",
        .system_id = .{ 0xed, 0xef, 0x8b, 0xa9, 0x79, 0xd6, 0x4a, 0xce, 0xa3, 0xc8, 0x27, 0xdc, 0xd5, 0x1d, 0x21, 0xed },
        .schemes = SCHEME_CENC | SCHEME_CBCS,
        .session_types = SESSION_TEMPORARY | SESSION_PERSISTENT_LICENSE | SESSION_PERSISTENT_USAGE_RECORD,
        .caps = CAP_BRIDGE_ONLY | CAP_PERSISTENT | CAP_DISTINCTIVE_ID,
        .max_robustness = 4,
        .license_format = "platform CDM",
        .route_kind = ROUTE_PLATFORM,
        .init_data_types = INIT_MASK_CENC | INIT_MASK_WEBM,
    },
    .{
        .key_system = "com.microsoft.playready",
        .alias = "com.microsoft.playready.recommendation",
        .name = "PlayReady",
        .system_id = .{ 0x9a, 0x04, 0xf0, 0x79, 0x98, 0x40, 0x42, 0x86, 0xab, 0x92, 0xe6, 0x5b, 0xe0, 0x88, 0x5f, 0x95 },
        .schemes = SCHEME_CENC | SCHEME_CBCS,
        .session_types = SESSION_TEMPORARY | SESSION_PERSISTENT_LICENSE | SESSION_PERSISTENT_USAGE_RECORD,
        .caps = CAP_BRIDGE_ONLY | CAP_PERSISTENT | CAP_DISTINCTIVE_ID,
        .max_robustness = 4,
        .license_format = "platform CDM",
        .route_kind = ROUTE_PLATFORM,
    },
    .{
        .key_system = "com.apple.fps",
        .alias = "com.apple.fps.1_0",
        .name = "FairPlay",
        .system_id = .{ 0x94, 0xce, 0x86, 0xfb, 0x07, 0xff, 0x4f, 0x43, 0xad, 0xb8, 0x93, 0xd2, 0xfa, 0x96, 0x8c, 0xa2 },
        .schemes = SCHEME_CBCS,
        .session_types = SESSION_TEMPORARY | SESSION_PERSISTENT_LICENSE,
        .caps = CAP_BRIDGE_ONLY | CAP_PERSISTENT | CAP_DISTINCTIVE_ID,
        .max_robustness = 4,
        .license_format = "platform CDM",
        .route_kind = ROUTE_PLATFORM,
    },
};

pub fn findKeySystem(name: []const u8) ?*const KeySystem {
    for (&key_systems) |*ks| {
        if (eqSliceZ(name, ks.key_system)) return ks;
        if (ks.alias) |a| {
            if (eqSliceZ(name, a)) return ks;
        }
    }
    return null;
}

fn eqSliceZ(a: []const u8, b: ?[*:0]const u8) bool {
    const p = b orelse return false;
    const n = c.strlen(p);
    if (a.len != n) return false;
    return c.memcmp(a.ptr, p, n) == 0;
}

pub export fn if_drm_key_system_count() callconv(.c) c_int {
    return @intCast(key_systems.len);
}

pub export fn if_drm_key_system_at(index: c_int) callconv(.c) ?*const KeySystem {
    if (index < 0 or index >= @as(c_int, @intCast(key_systems.len))) return null;
    return &key_systems[@intCast(index)];
}

pub export fn if_drm_key_system_find(key_system: ?[*:0]const u8) callconv(.c) ?*const KeySystem {
    const p = key_system orelse return null;
    return findKeySystem(p[0..c.strlen(p)]);
}

pub export fn if_drm_key_system_find_by_system_id(system_id: ?[*]const u8) callconv(.c) ?*const KeySystem {
    const p = system_id orelse return null;
    for (&key_systems) |*ks| {
        if (c.memcmp(p, &ks.system_id, 16) == 0) return ks;
    }
    return null;
}

fn isSingleBit(v: u32) bool {
    return v != 0 and (v & (v - 1)) == 0;
}

fn validSessionType(ks: *const KeySystem, session_type: u32) bool {
    return isSingleBit(session_type) and (ks.session_types & session_type) == session_type;
}

fn initDataMask(init_data_type: c_int) u32 {
    return switch (init_data_type) {
        0 => INIT_MASK_CENC,
        1 => INIT_MASK_KEYIDS,
        2 => INIT_MASK_WEBM,
        else => 0,
    };
}

pub export fn if_drm_key_system_supports(key_system: ?[*:0]const u8, scheme: u32, session_type: u32, robustness: c_int) callconv(.c) c_int {
    const ks = if_drm_key_system_find(key_system) orelse return abi.ERR_NOT_FOUND;
    if (scheme != 0 and (!isSingleBit(scheme) or (ks.schemes & scheme) != scheme)) return abi.ERR_UNSUPPORTED;
    if (session_type != 0 and !validSessionType(ks, session_type)) return abi.ERR_UNSUPPORTED;
    if (robustness < 0 or robustness > ks.max_robustness) return abi.ERR_UNSUPPORTED;
    return abi.OK;
}

pub const Subsample = extern struct {
    clear_bytes: usize,
    protected_bytes: usize,
};

fn rangesValid(len: usize, subsamples: ?[*]const Subsample, count: usize) bool {
    if (count > 1000000) return false;
    if (count == 0) return true;
    const subs = subsamples orelse return false;
    var total: usize = 0;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        if (subs[i].clear_bytes > len - total) return false;
        total += subs[i].clear_bytes;
        if (subs[i].protected_bytes > len - total) return false;
        total += subs[i].protected_bytes;
    }
    return total == len;
}

const CtrState = struct {
    key: [16]u8,
    counter: [16]u8,
    stream: [16]u8,
    used: usize,
};

fn ctrInit(key: [*]const u8, iv: [*]const u8, iv_len: usize) CtrState {
    var st: CtrState = .{ .key = undefined, .counter = @splat(0), .stream = @splat(0), .used = 16 };
    _ = c.memcpy(&st.key, key, 16);
    if (iv_len == 8) {
        _ = c.memcpy(&st.counter, iv, 8);
    } else {
        _ = c.memcpy(&st.counter, iv, 16);
    }
    return st;
}

fn ctrByte(st: *CtrState) u8 {
    if (st.used >= 16) {
        _ = crypto.aesEncryptBlock(&st.key, 16, &st.counter, &st.stream);
        var i: usize = 16;
        while (i > 0) {
            i -= 1;
            st.counter[i] +%= 1;
            if (st.counter[i] != 0) break;
        }
        st.used = 0;
    }
    const b = st.stream[st.used];
    st.used += 1;
    return b;
}

pub export fn if_drm_cenc_crypt(key: ?[*]const u8, iv: ?[*]const u8, iv_len: usize, input: ?[*]const u8, out: ?[*]u8, len: usize, subsamples: ?[*]const Subsample, subsample_count: usize) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const v = iv orelse return abi.ERR_INVALID;
    if (iv_len != 8 and iv_len != 16) return abi.ERR_INVALID;
    if (len > 0 and (input == null or out == null)) return abi.ERR_INVALID;
    if (!rangesValid(len, subsamples, subsample_count)) return abi.ERR_INVALID;
    const inp = input orelse return abi.OK;
    const o = out orelse return abi.OK;
    var st = ctrInit(k, v, iv_len);
    defer crypto.secureZero(&st.key, 16);
    if (subsample_count == 0) {
        var i: usize = 0;
        while (i < len) : (i += 1) o[i] = inp[i] ^ ctrByte(&st);
        return abi.OK;
    }
    const subs = subsamples.?;
    var pos: usize = 0;
    var s: usize = 0;
    while (s < subsample_count) : (s += 1) {
        var i: usize = 0;
        while (i < subs[s].clear_bytes) : (i += 1) {
            o[pos] = inp[pos];
            pos += 1;
        }
        i = 0;
        while (i < subs[s].protected_bytes) : (i += 1) {
            o[pos] = inp[pos] ^ ctrByte(&st);
            pos += 1;
        }
    }
    return abi.OK;
}

const CbcsState = struct {
    key: [16]u8,
    chain: [16]u8,
    crypt_blocks: u32,
    skip_blocks: u32,
    block_index: u64,
    pending: [16]u8,
    pending_len: usize,
    encrypt: bool,
};

fn cbcsBlockProtected(st: *const CbcsState) bool {
    if (st.crypt_blocks == 0 and st.skip_blocks == 0) return true;
    const cycle: u64 = @as(u64, st.crypt_blocks) + @as(u64, st.skip_blocks);
    if (cycle == 0) return true;
    return (st.block_index % cycle) < st.crypt_blocks;
}

fn cbcsFlushBlock(st: *CbcsState, out: [*]u8) void {
    if (st.pending_len < 16) {
        _ = c.memcpy(out, &st.pending, st.pending_len);
        return;
    }
    if (!cbcsBlockProtected(st)) {
        _ = c.memcpy(out, &st.pending, 16);
        st.block_index += 1;
        return;
    }
    var block: [16]u8 = undefined;
    if (st.encrypt) {
        var i: usize = 0;
        while (i < 16) : (i += 1) block[i] = st.pending[i] ^ st.chain[i];
        _ = crypto.aesEncryptBlock(&st.key, 16, &block, out);
        _ = c.memcpy(&st.chain, out, 16);
    } else {
        _ = crypto.aesDecryptBlock(&st.key, 16, &st.pending, &block);
        var i: usize = 0;
        while (i < 16) : (i += 1) out[i] = block[i] ^ st.chain[i];
        _ = c.memcpy(&st.chain, &st.pending, 16);
    }
    crypto.secureZero(&block, 16);
    st.block_index += 1;
}

fn cbcsCrypt(key: ?[*]const u8, iv: ?[*]const u8, iv_len: usize, crypt_blocks: u32, skip_blocks: u32, input: ?[*]const u8, out: ?[*]u8, len: usize, subsamples: ?[*]const Subsample, subsample_count: usize, encrypt: bool) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const v = iv orelse return abi.ERR_INVALID;
    if (iv_len != 16) return abi.ERR_INVALID;
    if (crypt_blocks == 0 or crypt_blocks > 255 or skip_blocks > 255) return abi.ERR_INVALID;
    if (len > 0 and (input == null or out == null)) return abi.ERR_INVALID;
    if (!rangesValid(len, subsamples, subsample_count)) return abi.ERR_INVALID;
    const inp = input orelse return abi.OK;
    const o = out orelse return abi.OK;
    var st: CbcsState = .{
        .key = undefined,
        .chain = undefined,
        .crypt_blocks = crypt_blocks,
        .skip_blocks = skip_blocks,
        .block_index = 0,
        .pending = @splat(0),
        .pending_len = 0,
        .encrypt = encrypt,
    };
    _ = c.memcpy(&st.key, k, 16);
    _ = c.memcpy(&st.chain, v, 16);
    defer crypto.secureZero(&st.key, 16);
    var pos: usize = 0;
    var out_pos: usize = 0;
    const feed = struct {
        fn protectedByte(s: *CbcsState, inp2: [*]const u8, o2: [*]u8, pos2: *usize, out_pos2: *usize) void {
            s.pending[s.pending_len] = inp2[pos2.*];
            s.pending_len += 1;
            pos2.* += 1;
            if (s.pending_len == 16) {
                cbcsFlushBlock(s, o2 + out_pos2.*);
                out_pos2.* += 16;
                s.pending_len = 0;
            }
        }
    };
    if (subsample_count == 0) {
        while (pos < len) feed.protectedByte(&st, inp, o, &pos, &out_pos);
    } else {
        const subs = subsamples.?;
        var s: usize = 0;
        while (s < subsample_count) : (s += 1) {
            var i: usize = 0;
            while (i < subs[s].clear_bytes) : (i += 1) {
                if (st.pending_len > 0) {
                    cbcsFlushBlock(&st, o + out_pos);
                    out_pos += st.pending_len;
                    st.pending_len = 0;
                }
                o[out_pos] = inp[pos];
                out_pos += 1;
                pos += 1;
            }
            i = 0;
            while (i < subs[s].protected_bytes) : (i += 1) feed.protectedByte(&st, inp, o, &pos, &out_pos);
        }
    }
    if (st.pending_len > 0) {
        cbcsFlushBlock(&st, o + out_pos);
        out_pos += st.pending_len;
        st.pending_len = 0;
    }
    return abi.OK;
}

pub export fn if_drm_cbcs_decrypt(key: ?[*]const u8, iv: ?[*]const u8, iv_len: usize, crypt_byte_block: u32, skip_byte_block: u32, input: ?[*]const u8, out: ?[*]u8, len: usize, subsamples: ?[*]const Subsample, subsample_count: usize) callconv(.c) c_int {
    return cbcsCrypt(key, iv, iv_len, crypt_byte_block, skip_byte_block, input, out, len, subsamples, subsample_count, false);
}

pub export fn if_drm_cbcs_encrypt(key: ?[*]const u8, iv: ?[*]const u8, iv_len: usize, crypt_byte_block: u32, skip_byte_block: u32, input: ?[*]const u8, out: ?[*]u8, len: usize, subsamples: ?[*]const Subsample, subsample_count: usize) callconv(.c) c_int {
    return cbcsCrypt(key, iv, iv_len, crypt_byte_block, skip_byte_block, input, out, len, subsamples, subsample_count, true);
}

pub export fn if_drm_decrypt_with_key(key: ?[*]const u8, scheme: u32, iv: ?[*]const u8, iv_len: usize, crypt_byte_block: u32, skip_byte_block: u32, input: ?[*]const u8, out: ?[*]u8, len: usize, subsamples: ?[*]const Subsample, subsample_count: usize) callconv(.c) c_int {
    if (scheme == SCHEME_CENC and (crypt_byte_block != 0 or skip_byte_block != 0)) return abi.ERR_INVALID;
    return switch (scheme) {
        SCHEME_CENC => if_drm_cenc_crypt(key, iv, iv_len, input, out, len, subsamples, subsample_count),
        SCHEME_CBCS => if_drm_cbcs_decrypt(key, iv, iv_len, crypt_byte_block, skip_byte_block, input, out, len, subsamples, subsample_count),
        else => abi.ERR_UNSUPPORTED,
    };
}

pub export fn if_drm_key_wrap(kek: ?[*]const u8, key: ?[*]const u8, wrapped: ?[*]u8) callconv(.c) c_int {
    const kekp = kek orelse return abi.ERR_INVALID;
    const kp = key orelse return abi.ERR_INVALID;
    const wp = wrapped orelse return abi.ERR_INVALID;
    var r: [24]u8 = undefined;
    var a: [8]u8 = .{ 0xa6, 0xa6, 0xa6, 0xa6, 0xa6, 0xa6, 0xa6, 0xa6 };
    _ = c.memcpy(r[8..24].ptr, kp, 16);
    var j: u64 = 0;
    while (j < 6) : (j += 1) {
        var i: usize = 1;
        while (i <= 2) : (i += 1) {
            var block: [16]u8 = undefined;
            _ = c.memcpy(block[0..8].ptr, &a, 8);
            _ = c.memcpy(block[8..16].ptr, r[i * 8 .. i * 8 + 8].ptr, 8);
            var enc: [16]u8 = undefined;
            _ = crypto.aesEncryptBlock(kekp, 16, &block, &enc);
            const t: u64 = 2 * j + @as(u64, @intCast(i));
            var k: usize = 0;
            while (k < 8) : (k += 1) {
                a[k] = enc[k] ^ @as(u8, @truncate(t >> @intCast(56 - 8 * k)));
            }
            _ = c.memcpy(r[i * 8 .. i * 8 + 8].ptr, enc[8..16].ptr, 8);
        }
    }
    _ = c.memcpy(wp, &a, 8);
    _ = c.memcpy(wp + 8, r[8..24].ptr, 16);
    crypto.secureZero(&r, 24);
    return abi.OK;
}

pub export fn if_drm_key_unwrap(kek: ?[*]const u8, wrapped: ?[*]const u8, key: ?[*]u8) callconv(.c) c_int {
    const kekp = kek orelse return abi.ERR_INVALID;
    const wp = wrapped orelse return abi.ERR_INVALID;
    const kp = key orelse return abi.ERR_INVALID;
    var r: [24]u8 = undefined;
    var a: [8]u8 = undefined;
    _ = c.memcpy(&a, wp, 8);
    _ = c.memcpy(r[8..24].ptr, wp + 8, 16);
    var j: i64 = 5;
    while (j >= 0) : (j -= 1) {
        var i: usize = 2;
        while (i >= 1) : (i -= 1) {
            const t: u64 = 2 * @as(u64, @intCast(j)) + @as(u64, @intCast(i));
            var block: [16]u8 = undefined;
            var k: usize = 0;
            while (k < 8) : (k += 1) {
                block[k] = a[k] ^ @as(u8, @truncate(t >> @intCast(56 - 8 * k)));
            }
            _ = c.memcpy(block[8..16].ptr, r[i * 8 .. i * 8 + 8].ptr, 8);
            var dec: [16]u8 = undefined;
            _ = crypto.aesDecryptBlock(kekp, 16, &block, &dec);
            _ = c.memcpy(&a, dec[0..8].ptr, 8);
            _ = c.memcpy(r[i * 8 .. i * 8 + 8].ptr, dec[8..16].ptr, 8);
            if (i == 1) break;
        }
    }
    const expect: [8]u8 = .{ 0xa6, 0xa6, 0xa6, 0xa6, 0xa6, 0xa6, 0xa6, 0xa6 };
    if (!crypto.ctEqual(&a, &expect, 8)) {
        crypto.secureZero(&r, 24);
        return ERR_UNWRAP;
    }
    _ = c.memcpy(kp, r[8..24].ptr, 16);
    crypto.secureZero(&r, 24);
    return abi.OK;
}

pub const Device = extern struct {
    ctx: ?*anyopaque,
    unwrap_key: ?*const fn (?*anyopaque, [*]const u8, [*]u8) callconv(.c) c_int,
    wrap_key: ?*const fn (?*anyopaque, [*]const u8, [*]u8) callconv(.c) c_int,
    verify_signature: ?*const fn (?*anyopaque, [*]const u8, usize, [*]const u8) callconv(.c) c_int,
    sign: ?*const fn (?*anyopaque, [*]const u8, usize, [*]u8) callconv(.c) c_int,
    device_id: ?*const fn (?*anyopaque, [*]u8) callconv(.c) c_int,
};

pub const SoftwareDevice = extern struct {
    kek: [16]u8,
    issuer_key: [32]u8,
    id: [16]u8,
    has_issuer_key: c_int,
    has_kek: c_int = 0,
    has_device_id: c_int = 0,
};

fn swUnwrap(ctx: ?*anyopaque, wrapped: [*]const u8, key: [*]u8) callconv(.c) c_int {
    const dev: *SoftwareDevice = @ptrCast(@alignCast(ctx orelse return ERR_DEVICE));
    if (dev.has_kek == 0) return ERR_DEVICE;
    return if_drm_key_unwrap(&dev.kek, wrapped, key);
}

fn swWrap(ctx: ?*anyopaque, key: [*]const u8, wrapped: [*]u8) callconv(.c) c_int {
    const dev: *SoftwareDevice = @ptrCast(@alignCast(ctx orelse return ERR_DEVICE));
    if (dev.has_kek == 0) return ERR_DEVICE;
    return if_drm_key_wrap(&dev.kek, key, wrapped);
}

fn swSign(ctx: ?*anyopaque, data: [*]const u8, data_len: usize, signature: [*]u8) callconv(.c) c_int {
    const dev: *SoftwareDevice = @ptrCast(@alignCast(ctx orelse return ERR_DEVICE));
    if (dev.has_issuer_key == 0) return ERR_DEVICE;
    crypto.hmacOnce(crypto.HASH_SHA256, &dev.issuer_key, 32, data, data_len, signature);
    return abi.OK;
}

fn swVerify(ctx: ?*anyopaque, data: [*]const u8, data_len: usize, signature: [*]const u8) callconv(.c) c_int {
    const dev: *SoftwareDevice = @ptrCast(@alignCast(ctx orelse return ERR_DEVICE));
    if (dev.has_issuer_key == 0) return ERR_DEVICE;
    var mac: [32]u8 = undefined;
    crypto.hmacOnce(crypto.HASH_SHA256, &dev.issuer_key, 32, data, data_len, &mac);
    if (!crypto.ctEqual(&mac, signature, 32)) return ERR_SIGNATURE;
    return abi.OK;
}

fn swDeviceId(ctx: ?*anyopaque, out: [*]u8) callconv(.c) c_int {
    const dev: *SoftwareDevice = @ptrCast(@alignCast(ctx orelse return ERR_DEVICE));
    if (dev.has_device_id == 0) return ERR_DEVICE;
    _ = c.memcpy(out, &dev.id, 16);
    return abi.OK;
}

pub export fn if_drm_software_device_init(dev: ?*SoftwareDevice, kek: ?[*]const u8, issuer_key: ?[*]const u8, device_id: ?[*]const u8, out: ?*Device) callconv(.c) void {
    const d = dev orelse return;
    const o = out orelse return;
    _ = c.memset(d, 0, @sizeOf(SoftwareDevice));
    if (kek) |k| {
        _ = c.memcpy(&d.kek, k, 16);
        d.has_kek = 1;
    }
    if (issuer_key) |k| {
        _ = c.memcpy(&d.issuer_key, k, 32);
        d.has_issuer_key = 1;
    }
    if (device_id) |id| {
        _ = c.memcpy(&d.id, id, 16);
        d.has_device_id = 1;
    }
    o.* = .{
        .ctx = d,
        .unwrap_key = swUnwrap,
        .wrap_key = swWrap,
        .verify_signature = swVerify,
        .sign = swSign,
        .device_id = swDeviceId,
    };
}

pub export fn if_drm_software_device_wipe(dev: ?*SoftwareDevice) callconv(.c) void {
    const d = dev orelse return;
    crypto.secureZero(@ptrCast(d), @sizeOf(SoftwareDevice));
}

pub const Storage = extern struct {
    ctx: ?*anyopaque,
    load: ?*const fn (?*anyopaque, [*:0]const u8, [*]u8, usize, *usize) callconv(.c) c_int,
    store: ?*const fn (?*anyopaque, [*:0]const u8, [*]const u8, usize) callconv(.c) c_int,
    erase: ?*const fn (?*anyopaque, [*:0]const u8) callconv(.c) c_int,
};

pub const FileStorage = extern struct {
    dir: [512]u8,
};

extern "c" fn mkdir(path: [*:0]const u8, mode: c_uint) c_int;
extern "c" fn chmod(path: [*:0]const u8, mode: c_uint) c_int;
extern "c" fn open(path: [*:0]const u8, flags: c_int, mode: c_uint) c_int;
extern "c" fn fdopen(fd: c_int, mode: [*:0]const u8) ?*anyopaque;
extern "c" fn fileno(f: ?*anyopaque) c_int;
extern "c" fn fsync(fd: c_int) c_int;
extern "c" fn fflush(f: ?*anyopaque) c_int;
extern "c" fn getpid() c_int;
extern "c" fn opendir(path: [*:0]const u8) ?*anyopaque;
extern "c" fn closedir(dir: ?*anyopaque) c_int;
extern "c" fn close(fd: c_int) c_int;

var file_storage_counter: u32 = 0;

fn fileStoragePath(fs: *FileStorage, session_id: [*:0]const u8, suffix: [*:0]const u8, out: [*]u8, cap: usize) bool {
    const dir_len = c.strlen(@ptrCast(&fs.dir));
    const id_len = c.strlen(session_id);
    if (dir_len == 0 or id_len == 0 or id_len > 64) return false;
    var i: usize = 0;
    while (i < id_len) : (i += 1) {
        const ch = session_id[i];
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or
            (ch >= '0' and ch <= '9') or ch == '-' or ch == '_';
        if (!ok) return false;
    }
    const suffix_len = c.strlen(suffix);
    if (dir_len + 1 + id_len + suffix_len + 1 > cap) return false;
    _ = c.memcpy(out, &fs.dir, dir_len);
    var pos = dir_len;
    if (fs.dir[dir_len - 1] != '/' and fs.dir[dir_len - 1] != '\\') {
        out[pos] = '/';
        pos += 1;
    }
    _ = c.memcpy(out + pos, session_id, id_len);
    pos += id_len;
    _ = c.memcpy(out + pos, suffix, suffix_len + 1);
    return true;
}

fn fileStorageLoad(ctx: ?*anyopaque, session_id: [*:0]const u8, out: [*]u8, out_cap: usize, out_len: *usize) callconv(.c) c_int {
    const fs: *FileStorage = @ptrCast(@alignCast(ctx orelse return ERR_STORAGE));
    var path: [640]u8 = undefined;
    if (!fileStoragePath(fs, session_id, ".ads", &path, path.len)) return abi.ERR_INVALID;
    const f = c.fopen(@ptrCast(&path), "rb") orelse return abi.ERR_NOT_FOUND;
    defer _ = c.fclose(f);
    if (c.fseek(f, 0, 2) != 0) return ERR_STORAGE;
    const size = c.ftell(f);
    if (size < 0) return ERR_STORAGE;
    out_len.* = @intCast(size);
    if (@as(usize, @intCast(size)) > out_cap) return ERR_BUFFER;
    if (c.fseek(f, 0, 0) != 0) return ERR_STORAGE;
    if (size > 0 and c.fread(out, 1, @intCast(size), f) != @as(usize, @intCast(size))) return ERR_STORAGE;
    return abi.OK;
}

fn fileStorageStore(ctx: ?*anyopaque, session_id: [*:0]const u8, data: [*]const u8, data_len: usize) callconv(.c) c_int {
    const fs: *FileStorage = @ptrCast(@alignCast(ctx orelse return ERR_STORAGE));
    var tmp_suffix: [64]u8 = undefined;
    const seq = @atomicRmw(u32, &file_storage_counter, .Add, 1, .monotonic) +% 1;
    var rand_bytes: [8]u8 = @splat(0);
    if (!crypto.randomBytes(&rand_bytes, rand_bytes.len)) return ERR_STORAGE;
    var rand_hex: [17]u8 = @splat(0);
    const hexd = "0123456789abcdef";
    for (rand_bytes, 0..) |rb, ri| {
        rand_hex[ri * 2] = hexd[rb >> 4];
        rand_hex[ri * 2 + 1] = hexd[rb & 15];
    }
    _ = c.snprintf(@ptrCast(&tmp_suffix), tmp_suffix.len, ".tmp-%d-%u-%s", getpid(), seq, @as([*:0]const u8, @ptrCast(&rand_hex)));
    var tmp_path: [640]u8 = undefined;
    var path: [640]u8 = undefined;
    if (!fileStoragePath(fs, session_id, @ptrCast(&tmp_suffix), &tmp_path, tmp_path.len)) return abi.ERR_INVALID;
    if (!fileStoragePath(fs, session_id, ".ads", &path, path.len)) return abi.ERR_INVALID;
    var f: ?*anyopaque = null;
    if (builtin.os.tag == .windows) {
        f = c.fopen(@ptrCast(&tmp_path), "wbx");
    } else {
        const o_creat: c_int = if (builtin.os.tag == .linux) 0o100 else 0o1000;
        const o_excl: c_int = if (builtin.os.tag == .linux) 0o200 else 0o4000;
        const fd = open(@ptrCast(&tmp_path), 1 | o_creat | o_excl, 0o600);
        if (fd >= 0) {
            f = fdopen(fd, "wb");
            if (f == null) _ = close(fd);
        }
    }
    const file = f orelse return ERR_STORAGE;
    var ok = true;
    if (data_len > 0 and c.fwrite(data, 1, data_len, file) != data_len) ok = false;
    if (ok and fflush(file) != 0) ok = false;
    if (ok and builtin.os.tag != .windows and fsync(fileno(file)) != 0) ok = false;
    if (c.fclose(file) != 0) ok = false;
    if (!ok) {
        _ = c.remove(@ptrCast(&tmp_path));
        return ERR_STORAGE;
    }
    if (builtin.os.tag == .windows) _ = c.remove(@ptrCast(&path));
    if (c.rename(@ptrCast(&tmp_path), @ptrCast(&path)) != 0) {
        _ = c.remove(@ptrCast(&tmp_path));
        return ERR_STORAGE;
    }
    if (builtin.os.tag != .windows) {
        const dir_fd = open(@ptrCast(&fs.dir), 0, 0);
        if (dir_fd >= 0) {
            _ = fsync(dir_fd);
            _ = close(dir_fd);
        }
    }
    return abi.OK;
}

fn fileStorageErase(ctx: ?*anyopaque, session_id: [*:0]const u8) callconv(.c) c_int {
    const fs: *FileStorage = @ptrCast(@alignCast(ctx orelse return ERR_STORAGE));
    var path: [640]u8 = undefined;
    if (!fileStoragePath(fs, session_id, ".ads", &path, path.len)) return abi.ERR_INVALID;
    const f = c.fopen(@ptrCast(&path), "rb") orelse return abi.ERR_NOT_FOUND;
    _ = c.fclose(f);
    if (c.remove(@ptrCast(&path)) != 0) return ERR_STORAGE;
    return abi.OK;
}

pub export fn if_drm_file_storage_init(fs: ?*FileStorage, dir: ?[*:0]const u8, out: ?*Storage) callconv(.c) c_int {
    const f = fs orelse return abi.ERR_INVALID;
    const d = dir orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const dir_len = c.strlen(d);
    if (dir_len == 0 or dir_len >= 512) return abi.ERR_INVALID;
    _ = c.memset(f, 0, @sizeOf(FileStorage));
    _ = c.memcpy(&f.dir, d, dir_len + 1);
    _ = mkdir(d, 0o700);
    if (builtin.os.tag != .windows) {
        const dir_handle = opendir(d) orelse return ERR_STORAGE;
        _ = closedir(dir_handle);
        _ = chmod(d, 0o700);
    }
    o.* = .{
        .ctx = f,
        .load = fileStorageLoad,
        .store = fileStorageStore,
        .erase = fileStorageErase,
    };
    return abi.OK;
}

pub export fn if_drm_wipe(ptr: ?*anyopaque, len: usize) callconv(.c) void {
    const p = ptr orelse return;
    crypto.secureZero(@ptrCast(p), len);
}

pub const LicenseInfo = extern struct {
    kid: [16]u8,
    license_id: [16]u8,
    issuer_id: [16]u8,
    device_id: [16]u8,
    not_before: u64,
    expires: u64,
    policy_flags: u32,
    max_width: u32,
    max_height: u32,
    scheme: u32,
};

pub const VerifyOptions = extern struct {
    now: u64,
    require_policy_flags: u32,
    width: u32,
    height: u32,
    hdcp_active: c_int,
    output_protected: c_int,
    revoked_license_ids: ?[*]const [16]u8,
    revoked_license_count: usize,
    revoked_kids: ?[*]const [16]u8,
    revoked_kid_count: usize,
};

pub const IssuerKey = extern struct {
    issuer_id: [16]u8,
    public_key: [32]u8,
    key_epoch: u32,
    not_before: u64,
    expires: u64,
    revoked: c_int,
};

pub const VerifyOptionsV2 = extern struct {
    base: VerifyOptions,
    issuers: ?[*]const IssuerKey,
    issuer_count: usize,
    min_key_epoch: u32,
};

pub const LicenseInfoV2 = extern struct {
    info: LicenseInfo,
    key_epoch: u32,
    issued_at: u64,
    issuer_public_key: [32]u8,
    sig_alg: c_int,
};

fn put16be(out: [*]u8, v: u16) void {
    out[0] = @truncate(v >> 8);
    out[1] = @truncate(v);
}

fn put32be(out: [*]u8, v: u32) void {
    out[0] = @truncate(v >> 24);
    out[1] = @truncate(v >> 16);
    out[2] = @truncate(v >> 8);
    out[3] = @truncate(v);
}

fn put64be(out: [*]u8, v: u64) void {
    var i: usize = 0;
    while (i < 8) : (i += 1) out[i] = @truncate(v >> @intCast(56 - 8 * i));
}

fn get32be(p: [*]const u8) u32 {
    return (@as(u32, p[0]) << 24) | (@as(u32, p[1]) << 16) | (@as(u32, p[2]) << 8) | @as(u32, p[3]);
}

fn get64be(p: [*]const u8) u64 {
    var v: u64 = 0;
    var i: usize = 0;
    while (i < 8) : (i += 1) v = (v << 8) | @as(u64, p[i]);
    return v;
}

pub export fn if_drm_license_issue(issuer: ?*Device, info: ?*const LicenseInfo, content_key: ?[*]const u8, out: ?[*]u8) callconv(.c) c_int {
    const dev = issuer orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    const key = content_key orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (inf.scheme != SCHEME_CENC and inf.scheme != SCHEME_CBCS) return abi.ERR_INVALID;
    if (inf.not_before != 0 and inf.expires != 0 and inf.not_before >= inf.expires) return abi.ERR_INVALID;
    if ((inf.policy_flags & ~(POLICY_PERSISTENT | POLICY_OFFLINE | POLICY_HDCP_REQUIRED | POLICY_OUTPUT_PROTECTION)) != 0) return abi.ERR_INVALID;
    const wrap = dev.wrap_key orelse return ERR_DEVICE;
    const sign = dev.sign orelse return ERR_DEVICE;
    _ = c.memset(o, 0, LICENSE_LEN);
    _ = c.memcpy(o, "ADL1", 4);
    o[4] = 1;
    o[5] = @truncate(inf.scheme);
    put16be(o + 6, 0);
    _ = c.memcpy(o + 8, &inf.kid, 16);
    _ = c.memcpy(o + 24, &inf.license_id, 16);
    _ = c.memcpy(o + 40, &inf.issuer_id, 16);
    _ = c.memcpy(o + 56, &inf.device_id, 16);
    put64be(o + 72, inf.not_before);
    put64be(o + 80, inf.expires);
    put32be(o + 88, inf.policy_flags);
    put32be(o + 92, inf.max_width);
    put32be(o + 96, inf.max_height);
    const wrc = wrap(dev.ctx, key, o + 100);
    if (wrc != abi.OK) return wrc;
    const src = sign(dev.ctx, o, 124, o + 124);
    if (src != abi.OK) return src;
    return abi.OK;
}

fn idInList(id: [*]const u8, list: ?[*]const [16]u8, count: usize) bool {
    const l = list orelse return false;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        if (c.memcmp(id, &l[i], 16) == 0) return true;
    }
    return false;
}

fn isZeroId(id: [*]const u8) bool {
    var i: usize = 0;
    while (i < 16) : (i += 1) {
        if (id[i] != 0) return false;
    }
    return true;
}

pub export fn if_drm_license_verify(device: ?*Device, license: ?[*]const u8, license_len: usize, options: ?*const VerifyOptions, info_out: ?*LicenseInfo, content_key_out: ?[*]u8) callconv(.c) c_int {
    const dev = device orelse return ERR_DEVICE;
    const lic = license orelse return abi.ERR_INVALID;
    if (license_len != LICENSE_LEN) return ERR_FORMAT;
    const is_adl = c.memcmp(lic, "ADL1", 4) == 0;
    const is_bdl = c.memcmp(lic, "BDL1", 4) == 0;
    if (!is_adl and !is_bdl) return ERR_FORMAT;
    if (lic[4] != 1) return ERR_FORMAT;
    if (lic[6] != 0 or lic[7] != 0) return ERR_FORMAT;
    const scheme: u32 = lic[5];
    if (scheme != SCHEME_CENC and scheme != SCHEME_CBCS) return ERR_FORMAT;
    const verify = dev.verify_signature orelse return ERR_DEVICE;
    const vrc = verify(dev.ctx, lic, 124, lic + 124);
    if (vrc != abi.OK) return if (vrc == ERR_SIGNATURE) ERR_SIGNATURE else vrc;
    var info: LicenseInfo = undefined;
    _ = c.memcpy(&info.kid, lic + 8, 16);
    _ = c.memcpy(&info.license_id, lic + 24, 16);
    _ = c.memcpy(&info.issuer_id, lic + 40, 16);
    _ = c.memcpy(&info.device_id, lic + 56, 16);
    info.not_before = get64be(lic + 72);
    info.expires = get64be(lic + 80);
    info.policy_flags = get32be(lic + 88);
    info.max_width = get32be(lic + 92);
    info.max_height = get32be(lic + 96);
    info.scheme = scheme;
    return verifyLicenseCommon(dev, &info, options, lic + 100, info_out, content_key_out);
}

fn verifyLicenseCommon(dev: *Device, info: *const LicenseInfo, options: ?*const VerifyOptions, wrapped: [*]const u8, info_out: ?*LicenseInfo, content_key_out: ?[*]u8) c_int {
    const empty_opts: VerifyOptions = .{
        .now = 0,
        .require_policy_flags = 0,
        .width = 0,
        .height = 0,
        .hdcp_active = 0,
        .output_protected = 0,
        .revoked_license_ids = null,
        .revoked_license_count = 0,
        .revoked_kids = null,
        .revoked_kid_count = 0,
    };
    const opts = options orelse &empty_opts;
    if (opts.revoked_license_count > 0 and opts.revoked_license_ids == null) return abi.ERR_INVALID;
    if (opts.revoked_kid_count > 0 and opts.revoked_kids == null) return abi.ERR_INVALID;
    if (info_out) |io| io.* = info.*;
    if ((info.policy_flags & ~(POLICY_PERSISTENT | POLICY_OFFLINE | POLICY_HDCP_REQUIRED | POLICY_OUTPUT_PROTECTION)) != 0) return ERR_POLICY;
    if (opts.now == 0 and (info.not_before != 0 or info.expires != 0)) {
        return if (info.expires != 0 and info.not_before == 0) ERR_EXPIRED else ERR_NOT_YET_VALID;
    }
    if (info.not_before != 0 and opts.now < info.not_before) return ERR_NOT_YET_VALID;
    if (info.expires != 0 and opts.now >= info.expires) return ERR_EXPIRED;
    if (idInList(&info.license_id, opts.revoked_license_ids, opts.revoked_license_count)) return ERR_REVOKED;
    if (idInList(&info.kid, opts.revoked_kids, opts.revoked_kid_count)) return ERR_REVOKED;
    if (!isZeroId(&info.device_id)) {
        const get_id = dev.device_id orelse return ERR_DEVICE;
        var my_id: [16]u8 = undefined;
        if (get_id(dev.ctx, &my_id) != abi.OK) return ERR_DEVICE;
        if (!crypto.ctEqual(&my_id, &info.device_id, 16)) return ERR_DEVICE;
    }
    if ((info.policy_flags & opts.require_policy_flags) != opts.require_policy_flags) return ERR_POLICY;
    if ((info.policy_flags & POLICY_HDCP_REQUIRED) != 0 and opts.hdcp_active == 0) return ERR_POLICY;
    if ((info.policy_flags & POLICY_OUTPUT_PROTECTION) != 0 and opts.output_protected == 0) return ERR_POLICY;
    if (info.max_width != 0 and opts.width > info.max_width) return ERR_POLICY;
    if (info.max_height != 0 and opts.height > info.max_height) return ERR_POLICY;
    if (content_key_out) |key_out| {
        const unwrap = dev.unwrap_key orelse return ERR_DEVICE;
        const urc = unwrap(dev.ctx, wrapped, key_out);
        if (urc != abi.OK) {
            crypto.secureZero(key_out, 16);
            return if (urc == ERR_UNWRAP) ERR_UNWRAP else urc;
        }
    }
    return abi.OK;
}

fn parseLicenseInfo(lic: [*]const u8) LicenseInfo {
    var info: LicenseInfo = undefined;
    _ = c.memcpy(&info.kid, lic + 8, 16);
    _ = c.memcpy(&info.license_id, lic + 24, 16);
    _ = c.memcpy(&info.issuer_id, lic + 40, 16);
    _ = c.memcpy(&info.device_id, lic + 56, 16);
    info.not_before = get64be(lic + 72);
    info.expires = get64be(lic + 80);
    info.policy_flags = get32be(lic + 88);
    info.max_width = get32be(lic + 92);
    info.max_height = get32be(lic + 96);
    info.scheme = lic[5];
    return info;
}

pub export fn if_drm_issuer_public_key(seed: ?[*]const u8, public_key_out: ?[*]u8) callconv(.c) c_int {
    const sd = seed orelse return abi.ERR_INVALID;
    const o = public_key_out orelse return abi.ERR_INVALID;
    crypto.ed25519PublicFromSeed(sd, o);
    return abi.OK;
}

pub export fn if_drm_license_issue_v2(device: ?*Device, issuer_seed: ?[*]const u8, info: ?*const LicenseInfo, key_epoch: u32, issued_at: u64, content_key: ?[*]const u8, out: ?[*]u8, issuer_public_key_out: ?[*]u8) callconv(.c) c_int {
    const dev = device orelse return abi.ERR_INVALID;
    const seed = issuer_seed orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    const key = content_key orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (inf.scheme != SCHEME_CENC and inf.scheme != SCHEME_CBCS) return abi.ERR_INVALID;
    if (inf.not_before != 0 and inf.expires != 0 and inf.not_before >= inf.expires) return abi.ERR_INVALID;
    if ((inf.policy_flags & ~(POLICY_PERSISTENT | POLICY_OFFLINE | POLICY_HDCP_REQUIRED | POLICY_OUTPUT_PROTECTION)) != 0) return abi.ERR_INVALID;
    if (issued_at == 0) return abi.ERR_INVALID;
    const wrap = dev.wrap_key orelse return ERR_DEVICE;
    _ = c.memset(o, 0, LICENSE_V2_LEN);
    _ = c.memcpy(o, "ADL2", 4);
    o[4] = 2;
    o[5] = @truncate(inf.scheme);
    o[6] = SIG_ED25519;
    o[7] = 0;
    _ = c.memcpy(o + 8, &inf.kid, 16);
    _ = c.memcpy(o + 24, &inf.license_id, 16);
    _ = c.memcpy(o + 40, &inf.issuer_id, 16);
    _ = c.memcpy(o + 56, &inf.device_id, 16);
    put64be(o + 72, inf.not_before);
    put64be(o + 80, inf.expires);
    put32be(o + 88, inf.policy_flags);
    put32be(o + 92, inf.max_width);
    put32be(o + 96, inf.max_height);
    const wrc = wrap(dev.ctx, key, o + 100);
    if (wrc != abi.OK) return wrc;
    put32be(o + 124, key_epoch);
    put64be(o + 128, issued_at);
    crypto.ed25519PublicFromSeed(seed, o + 136);
    crypto.ed25519Sign(seed, o, 168, o + 168, null);
    if (issuer_public_key_out) |p| _ = c.memcpy(p, o + 136, 32);
    return abi.OK;
}

pub export fn if_drm_license_verify_v2(device: ?*Device, license: ?[*]const u8, license_len: usize, options: ?*const VerifyOptionsV2, info_out: ?*LicenseInfoV2, content_key_out: ?[*]u8) callconv(.c) c_int {
    const dev = device orelse return ERR_DEVICE;
    const lic = license orelse return abi.ERR_INVALID;
    if (license_len != LICENSE_V2_LEN) return ERR_FORMAT;
    if (c.memcmp(lic, "ADL2", 4) != 0) return ERR_FORMAT;
    if (lic[4] != 2) return ERR_FORMAT;
    if (lic[6] != SIG_ED25519) return ERR_FORMAT;
    if (lic[7] != 0) return ERR_FORMAT;
    const scheme: u32 = lic[5];
    if (scheme != SCHEME_CENC and scheme != SCHEME_CBCS) return ERR_FORMAT;
    const opts = options orelse return ERR_SIGNATURE;
    if (opts.issuer_count > 0 and opts.issuers == null) return abi.ERR_INVALID;
    const info = parseLicenseInfo(lic);
    const key_epoch = get32be(lic + 124);
    const issued_at = get64be(lic + 128);
    if (issued_at == 0) return ERR_FORMAT;
    var trusted: ?*const IssuerKey = null;
    if (opts.issuers) |list| {
        var i: usize = 0;
        while (i < opts.issuer_count) : (i += 1) {
            const entry = &list[i];
            if (entry.key_epoch != key_epoch) continue;
            if (c.memcmp(&entry.issuer_id, &info.issuer_id, 16) != 0) continue;
            if (!crypto.ctEqual(&entry.public_key, lic + 136, 32)) continue;
            trusted = entry;
            break;
        }
    }
    const entry = trusted orelse return ERR_SIGNATURE;
    if (entry.revoked != 0) return ERR_REVOKED;
    if (key_epoch < opts.min_key_epoch) return ERR_REVOKED;
    if (entry.not_before != 0 and issued_at < entry.not_before) return ERR_SIGNATURE;
    if (entry.expires != 0 and issued_at >= entry.expires) return ERR_SIGNATURE;
    if (!crypto.ed25519Verify(lic + 136, lic, 168, lic + 168)) return ERR_SIGNATURE;
    if (info_out) |io| {
        io.info = info;
        io.key_epoch = key_epoch;
        io.issued_at = issued_at;
        _ = c.memcpy(&io.issuer_public_key, lic + 136, 32);
        io.sig_alg = SIG_ED25519;
    }
    return verifyLicenseCommon(dev, &info, &opts.base, lic + 100, null, content_key_out);
}

pub export fn if_drm_license_verify_any(device: ?*Device, license: ?[*]const u8, license_len: usize, options: ?*const VerifyOptionsV2, info_out: ?*LicenseInfo, content_key_out: ?[*]u8) callconv(.c) c_int {
    const lic = license orelse return abi.ERR_INVALID;
    if (license_len == LICENSE_V2_LEN and c.memcmp(lic, "ADL2", 4) == 0) {
        var info2: LicenseInfoV2 = undefined;
        _ = c.memset(&info2, 0, @sizeOf(LicenseInfoV2));
        const rc = if_drm_license_verify_v2(device, lic, license_len, options, &info2, content_key_out);
        if (info_out) |io| {
            if (info2.sig_alg == SIG_ED25519) io.* = info2.info;
        }
        return rc;
    }
    const base: ?*const VerifyOptions = if (options) |o| &o.base else null;
    return if_drm_license_verify(device, lic, license_len, base, info_out, content_key_out);
}


pub const SIG_ECDSA_P256_SHA256: u8 = 2;
pub const SIG_RSA_PKCS1_SHA256: u8 = 3;
pub const SIG_RSA_PSS_SHA256: u8 = 4;
pub const MAX_LICENSE_LEN: usize = 1536;
pub const MAX_ISSUER_PUBKEY_LEN: usize = 544;
pub const MAX_ISSUERS_V3: usize = 16;
pub const MAX_REVOKED_IDS: usize = 32;
pub const MAX_TRUST_LIST_LEN: usize = 16384;

pub const IssuerKeyV3 = extern struct {
    issuer_id: [16]u8,
    sig_alg: c_int,
    key_epoch: u32,
    not_before: u64,
    expires: u64,
    revoked: c_int,
    public_key_len: usize,
    public_key: [MAX_ISSUER_PUBKEY_LEN]u8,
};

pub const VerifyOptionsV3 = extern struct {
    base: VerifyOptions,
    issuers: ?[*]const IssuerKey,
    issuer_count: usize,
    issuers_v3: ?[*]const IssuerKeyV3,
    issuer_v3_count: usize,
    min_key_epoch: u32,
};

pub const LicenseInfoV3 = extern struct {
    info: LicenseInfo,
    key_epoch: u32,
    issued_at: u64,
    sig_alg: c_int,
    issuer_public_key_len: usize,
    issuer_public_key: [MAX_ISSUER_PUBKEY_LEN]u8,
};

pub const IssuerSigningKey = extern struct {
    sig_alg: c_int,
    private_key: ?[*]const u8,
    private_key_len: usize,
    public_key: ?[*]const u8,
    public_key_len: usize,
};

pub const TrustListInfo = extern struct {
    generation: u64,
    issued_at: u64,
    expires: u64,
    min_key_epoch: u32,
    root_sig_alg: c_int,
    issuer_count: usize,
    revoked_license_count: usize,
    revoked_kid_count: usize,
};

fn get16be(p: [*]const u8) u16 {
    return (@as(u16, p[0]) << 8) | @as(u16, p[1]);
}

fn rsaParsePublic(pubkey: [*]const u8, pubkey_len: usize, n_out: *[*]const u8, n_len_out: *usize, e_out: *[*]const u8, e_len_out: *usize) bool {
    if (pubkey_len < 2) return false;
    const n_len: usize = get16be(pubkey);
    if (n_len < 256 or n_len > 512) return false;
    if (pubkey_len < 2 + n_len + 2) return false;
    const e_len: usize = get16be(pubkey + 2 + n_len);
    if (e_len < 1 or e_len > 8) return false;
    if (pubkey_len != 2 + n_len + 2 + e_len) return false;
    const n = pubkey + 2;
    const e = pubkey + 2 + n_len + 2;
    if ((n[0] & 0x80) == 0) return false;
    if ((n[n_len - 1] & 1) == 0) return false;
    if (e[0] == 0) return false;
    if ((e[e_len - 1] & 1) == 0) return false;
    if (e_len == 1 and e[0] < 3) return false;
    n_out.* = n;
    n_len_out.* = n_len;
    e_out.* = e;
    e_len_out.* = e_len;
    return true;
}

fn validIssuerPublicKey(sig_alg: c_int, pubkey: [*]const u8, pubkey_len: usize) bool {
    switch (sig_alg) {
        SIG_ED25519 => return pubkey_len == 32,
        SIG_ECDSA_P256_SHA256 => return pubkey_len == 65 and pubkey[0] == 4,
        SIG_RSA_PKCS1_SHA256, SIG_RSA_PSS_SHA256 => {
            var n: [*]const u8 = undefined;
            var n_len: usize = 0;
            var e: [*]const u8 = undefined;
            var e_len: usize = 0;
            return rsaParsePublic(pubkey, pubkey_len, &n, &n_len, &e, &e_len);
        },
        else => return false,
    }
}

pub export fn if_drm_ecdsa_p256_public_key(private_key: ?[*]const u8, public_key_out: ?[*]u8) callconv(.c) c_int {
    const priv = private_key orelse return abi.ERR_INVALID;
    const o = public_key_out orelse return abi.ERR_INVALID;
    const curve = crypto.getCurve(crypto.CURVE_P256) orelse return abi.ERR_UNSUPPORTED;
    const d = crypto.Big.fromBytes(priv, 32) orelse return abi.ERR_INVALID;
    if (d.isZero() or crypto.Big.cmp(&d, &curve.n) >= 0) return abi.ERR_INVALID;
    var rx: crypto.Big = undefined;
    var ry: crypto.Big = undefined;
    if (!crypto.ecScalarMulAffine(&curve, &d, &curve.gx, &curve.gy, &rx, &ry)) return abi.ERR_INVALID;
    o[0] = 4;
    if (!rx.toBytes(o + 1, 32)) return abi.ERR_INVALID;
    if (!ry.toBytes(o + 33, 32)) return abi.ERR_INVALID;
    return abi.OK;
}

fn rsaPrivateOp(n_bytes: [*]const u8, n_len: usize, d_bytes: [*]const u8, d_len: usize, em: [*]const u8, out: [*]u8) bool {
    const n = crypto.Big.fromBytes(n_bytes, n_len) orelse return false;
    const d = crypto.Big.fromBytes(d_bytes, d_len) orelse return false;
    const m = crypto.Big.fromBytes(em, n_len) orelse return false;
    if (d.isZero() or crypto.Big.cmp(&m, &n) >= 0) return false;
    const ctx = crypto.MontCtx.init(n) orelse return false;
    const r = ctx.powPlain(&m, &d);
    return r.toBytes(out, n_len);
}

fn signWithKey(sig_alg: c_int, priv: [*]const u8, priv_len: usize, pubkey: [*]const u8, pubkey_len: usize, msg: [*]const u8, msg_len: usize, out: [*]u8, out_cap: usize, out_len: *usize) c_int {
    if (!validIssuerPublicKey(sig_alg, pubkey, pubkey_len)) return abi.ERR_INVALID;
    switch (sig_alg) {
        SIG_ED25519 => {
            if (priv_len != 32) return abi.ERR_INVALID;
            var derived: [32]u8 = undefined;
            crypto.ed25519PublicFromSeed(priv, &derived);
            if (!crypto.ctEqual(&derived, pubkey, 32)) return abi.ERR_INVALID;
            if (out_cap < 64) return ERR_BUFFER;
            crypto.ed25519Sign(priv, msg, msg_len, out, null);
            out_len.* = 64;
            return abi.OK;
        },
        SIG_ECDSA_P256_SHA256 => {
            if (priv_len != 32) return abi.ERR_INVALID;
            var derived: [65]u8 = undefined;
            if (if_drm_ecdsa_p256_public_key(priv, &derived) != abi.OK) return abi.ERR_INVALID;
            if (!crypto.ctEqual(&derived, pubkey, 65)) return abi.ERR_INVALID;
            var digest: [32]u8 = undefined;
            crypto.hashOnce(crypto.HASH_SHA256, msg, msg_len, &digest);
            var sig_len: usize = 0;
            if (!crypto.ecdsaSignDer(crypto.CURVE_P256, priv, 32, &digest, 32, out, out_cap, &sig_len)) return abi.ERR_INVALID;
            out_len.* = sig_len;
            return abi.OK;
        },
        SIG_RSA_PKCS1_SHA256, SIG_RSA_PSS_SHA256 => {
            var n: [*]const u8 = undefined;
            var n_len: usize = 0;
            var e: [*]const u8 = undefined;
            var e_len: usize = 0;
            if (!rsaParsePublic(pubkey, pubkey_len, &n, &n_len, &e, &e_len)) return abi.ERR_INVALID;
            if (priv_len < 2) return abi.ERR_INVALID;
            const pn_len: usize = get16be(priv);
            if (pn_len != n_len or priv_len < 2 + pn_len + 2) return abi.ERR_INVALID;
            if (c.memcmp(priv + 2, n, n_len) != 0) return abi.ERR_INVALID;
            const d_len: usize = get16be(priv + 2 + pn_len);
            if (d_len < 128 or d_len > n_len) return abi.ERR_INVALID;
            if (priv_len != 2 + pn_len + 2 + d_len) return abi.ERR_INVALID;
            const d = priv + 2 + pn_len + 2;
            if (d[0] == 0) return abi.ERR_INVALID;
            if (out_cap < n_len) return ERR_BUFFER;
            var digest: [32]u8 = undefined;
            crypto.hashOnce(crypto.HASH_SHA256, msg, msg_len, &digest);
            var em: [512]u8 = undefined;
            defer crypto.secureZero(&em, em.len);
            if (sig_alg == SIG_RSA_PKCS1_SHA256) {
                const prefix = "\x30\x31\x30\x0d\x06\x09\x60\x86\x48\x01\x65\x03\x04\x02\x01\x05\x00\x04\x20";
                const tlen = prefix.len + 32;
                if (n_len < tlen + 11) return abi.ERR_INVALID;
                em[0] = 0;
                em[1] = 1;
                const pslen = n_len - tlen - 3;
                var i: usize = 0;
                while (i < pslen) : (i += 1) em[2 + i] = 0xff;
                em[2 + pslen] = 0;
                _ = c.memcpy(em[3 + pslen ..].ptr, prefix.ptr, prefix.len);
                _ = c.memcpy(em[3 + pslen + prefix.len ..].ptr, &digest, 32);
            } else {
                const salt_len: usize = 32;
                if (n_len < 32 + salt_len + 2) return abi.ERR_INVALID;
                var salt: [32]u8 = undefined;
                if (!crypto.randomBytes(&salt, salt_len)) return ERR_DEVICE;
                var hctx = crypto.HashCtx.init(crypto.HASH_SHA256);
                const zeros: [8]u8 = @splat(0);
                hctx.update(&zeros, 8);
                hctx.update(&digest, 32);
                hctx.update(&salt, salt_len);
                var h: [32]u8 = undefined;
                hctx.final(&h);
                const db_len = n_len - 32 - 1;
                var db: [512]u8 = undefined;
                defer crypto.secureZero(&db, db.len);
                _ = c.memset(&db, 0, db_len);
                db[db_len - salt_len - 1] = 1;
                _ = c.memcpy(db[db_len - salt_len ..].ptr, &salt, salt_len);
                crypto.secureZero(&salt, salt_len);
                var mask: [512]u8 = undefined;
                crypto.mgf1(crypto.HASH_SHA256, &h, 32, &mask, db_len);
                var i: usize = 0;
                while (i < db_len) : (i += 1) em[i] = db[i] ^ mask[i];
                em[0] &= 0x7f;
                _ = c.memcpy(em[db_len..].ptr, &h, 32);
                em[n_len - 1] = 0xbc;
            }
            if (!rsaPrivateOp(n, n_len, d, d_len, &em, out)) return abi.ERR_INVALID;
            out_len.* = n_len;
            return abi.OK;
        },
        else => return abi.ERR_INVALID,
    }
}

fn verifyWithKey(sig_alg: c_int, pubkey: [*]const u8, pubkey_len: usize, msg: [*]const u8, msg_len: usize, sig: [*]const u8, sig_len: usize) bool {
    if (!validIssuerPublicKey(sig_alg, pubkey, pubkey_len)) return false;
    switch (sig_alg) {
        SIG_ED25519 => {
            if (sig_len != 64) return false;
            return crypto.ed25519Verify(pubkey, msg, msg_len, sig);
        },
        SIG_ECDSA_P256_SHA256 => {
            if (sig_len < 8 or sig_len > 72) return false;
            var digest: [32]u8 = undefined;
            crypto.hashOnce(crypto.HASH_SHA256, msg, msg_len, &digest);
            return crypto.ecdsaVerifyDer(crypto.CURVE_P256, pubkey, pubkey_len, &digest, 32, sig, sig_len);
        },
        SIG_RSA_PKCS1_SHA256, SIG_RSA_PSS_SHA256 => {
            var n: [*]const u8 = undefined;
            var n_len: usize = 0;
            var e: [*]const u8 = undefined;
            var e_len: usize = 0;
            if (!rsaParsePublic(pubkey, pubkey_len, &n, &n_len, &e, &e_len)) return false;
            if (sig_len != n_len) return false;
            var digest: [32]u8 = undefined;
            crypto.hashOnce(crypto.HASH_SHA256, msg, msg_len, &digest);
            if (sig_alg == SIG_RSA_PKCS1_SHA256) {
                return crypto.rsaPkcs1Verify(crypto.HASH_SHA256, n, n_len, e, e_len, &digest, 32, sig, sig_len);
            }
            return crypto.rsaPssVerify(crypto.HASH_SHA256, crypto.HASH_SHA256, 32, n, n_len, e, e_len, &digest, 32, sig, sig_len);
        },
        else => return false,
    }
}

fn putTlv(out: [*]u8, pos: usize, tlv_type: u8, value: [*]const u8, value_len: usize) usize {
    out[pos] = tlv_type;
    put16be(out + pos + 1, @truncate(value_len));
    if (value_len > 0) _ = c.memcpy(out + pos + 3, value, value_len);
    return pos + 3 + value_len;
}

const ParsedV3 = struct {
    info: LicenseInfo,
    key_epoch: u32,
    issued_at: u64,
    sig_alg: c_int,
    wrapped: [*]const u8,
    pubkey: [*]const u8,
    pubkey_len: usize,
    sig: [*]const u8,
    sig_len: usize,
    signed_len: usize,
};

fn parseLicenseV3(lic: [*]const u8, license_len: usize, parsed: *ParsedV3) c_int {
    if (license_len < 12 or license_len > MAX_LICENSE_LEN) return ERR_FORMAT;
    if (c.memcmp(lic, "ADL3", 4) != 0) return ERR_FORMAT;
    if (lic[4] != 3) return ERR_FORMAT;
    const scheme: u32 = lic[5];
    if (scheme != SCHEME_CENC and scheme != SCHEME_CBCS) return ERR_FORMAT;
    const sig_alg: c_int = lic[6];
    if (sig_alg < SIG_ED25519 or sig_alg > SIG_RSA_PSS_SHA256) return ERR_FORMAT;
    if (lic[7] != 0) return ERR_FORMAT;
    if (get32be(lic + 8) != license_len) return ERR_FORMAT;
    _ = c.memset(&parsed.info, 0, @sizeOf(LicenseInfo));
    parsed.info.scheme = scheme;
    parsed.sig_alg = sig_alg;
    parsed.key_epoch = 0;
    parsed.issued_at = 0;
    parsed.wrapped = lic;
    parsed.pubkey = lic;
    parsed.pubkey_len = 0;
    parsed.sig = lic;
    parsed.sig_len = 0;
    parsed.signed_len = 0;
    var seen: u16 = 0;
    var last_type: u8 = 0;
    var pos: usize = 12;
    while (pos < license_len) {
        if (license_len - pos < 3) return ERR_FORMAT;
        const tlv_type = lic[pos];
        const value_len: usize = get16be(lic + pos + 1);
        if (tlv_type < 1 or tlv_type > 14) return ERR_FORMAT;
        if (tlv_type <= last_type) return ERR_FORMAT;
        last_type = tlv_type;
        if (license_len - pos - 3 < value_len) return ERR_FORMAT;
        const value = lic + pos + 3;
        seen |= @as(u16, 1) << @intCast(tlv_type);
        switch (tlv_type) {
            1 => {
                if (value_len != 16) return ERR_FORMAT;
                _ = c.memcpy(&parsed.info.kid, value, 16);
            },
            2 => {
                if (value_len != 16) return ERR_FORMAT;
                _ = c.memcpy(&parsed.info.license_id, value, 16);
            },
            3 => {
                if (value_len != 16) return ERR_FORMAT;
                _ = c.memcpy(&parsed.info.issuer_id, value, 16);
            },
            4 => {
                if (value_len != 16) return ERR_FORMAT;
                _ = c.memcpy(&parsed.info.device_id, value, 16);
            },
            5 => {
                if (value_len != 8) return ERR_FORMAT;
                parsed.info.not_before = get64be(value);
            },
            6 => {
                if (value_len != 8) return ERR_FORMAT;
                parsed.info.expires = get64be(value);
            },
            7 => {
                if (value_len != 4) return ERR_FORMAT;
                parsed.info.policy_flags = get32be(value);
            },
            8 => {
                if (value_len != 4) return ERR_FORMAT;
                parsed.info.max_width = get32be(value);
            },
            9 => {
                if (value_len != 4) return ERR_FORMAT;
                parsed.info.max_height = get32be(value);
            },
            10 => {
                if (value_len != 24) return ERR_FORMAT;
                parsed.wrapped = value;
            },
            11 => {
                if (value_len != 4) return ERR_FORMAT;
                parsed.key_epoch = get32be(value);
            },
            12 => {
                if (value_len != 8) return ERR_FORMAT;
                parsed.issued_at = get64be(value);
            },
            13 => {
                if (value_len == 0 or value_len > MAX_ISSUER_PUBKEY_LEN) return ERR_FORMAT;
                if (!validIssuerPublicKey(sig_alg, value, value_len)) return ERR_FORMAT;
                parsed.pubkey = value;
                parsed.pubkey_len = value_len;
            },
            14 => {
                if (value_len == 0 or value_len > 512) return ERR_FORMAT;
                parsed.sig = value;
                parsed.sig_len = value_len;
                parsed.signed_len = pos;
                if (pos + 3 + value_len != license_len) return ERR_FORMAT;
            },
            else => return ERR_FORMAT,
        }
        pos += 3 + value_len;
    }
    if (pos != license_len) return ERR_FORMAT;
    const required: u16 = 0x7ffe;
    if (seen != required) return ERR_FORMAT;
    if (parsed.issued_at == 0) return ERR_FORMAT;
    if (parsed.info.not_before != 0 and parsed.info.expires != 0 and parsed.info.not_before >= parsed.info.expires) return ERR_FORMAT;
    return abi.OK;
}

pub export fn if_drm_license_issue_v3(device: ?*Device, signing_key: ?*const IssuerSigningKey, info: ?*const LicenseInfo, key_epoch: u32, issued_at: u64, content_key: ?[*]const u8, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const dev = device orelse return abi.ERR_INVALID;
    const sk = signing_key orelse return abi.ERR_INVALID;
    const inf = info orelse return abi.ERR_INVALID;
    const key = content_key orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const priv = sk.private_key orelse return abi.ERR_INVALID;
    const pubkey = sk.public_key orelse return abi.ERR_INVALID;
    if (inf.scheme != SCHEME_CENC and inf.scheme != SCHEME_CBCS) return abi.ERR_INVALID;
    if (inf.not_before != 0 and inf.expires != 0 and inf.not_before >= inf.expires) return abi.ERR_INVALID;
    if ((inf.policy_flags & ~(POLICY_PERSISTENT | POLICY_OFFLINE | POLICY_HDCP_REQUIRED | POLICY_OUTPUT_PROTECTION)) != 0) return abi.ERR_INVALID;
    if (issued_at == 0) return abi.ERR_INVALID;
    if (!validIssuerPublicKey(sk.sig_alg, pubkey, sk.public_key_len)) return abi.ERR_INVALID;
    const wrap = dev.wrap_key orelse return ERR_DEVICE;
    var wrapped: [24]u8 = undefined;
    const wrc = wrap(dev.ctx, key, &wrapped);
    if (wrc != abi.OK) return wrc;
    var buf: [MAX_LICENSE_LEN]u8 = undefined;
    _ = c.memset(&buf, 0, buf.len);
    _ = c.memcpy(&buf, "ADL3", 4);
    buf[4] = 3;
    buf[5] = @truncate(inf.scheme);
    buf[6] = @truncate(@as(u32, @bitCast(sk.sig_alg)));
    buf[7] = 0;
    var pos: usize = 12;
    pos = putTlv(&buf, pos, 1, &inf.kid, 16);
    pos = putTlv(&buf, pos, 2, &inf.license_id, 16);
    pos = putTlv(&buf, pos, 3, &inf.issuer_id, 16);
    pos = putTlv(&buf, pos, 4, &inf.device_id, 16);
    var tmp8: [8]u8 = undefined;
    put64be(&tmp8, inf.not_before);
    pos = putTlv(&buf, pos, 5, &tmp8, 8);
    put64be(&tmp8, inf.expires);
    pos = putTlv(&buf, pos, 6, &tmp8, 8);
    var tmp4: [4]u8 = undefined;
    put32be(&tmp4, inf.policy_flags);
    pos = putTlv(&buf, pos, 7, &tmp4, 4);
    put32be(&tmp4, inf.max_width);
    pos = putTlv(&buf, pos, 8, &tmp4, 4);
    put32be(&tmp4, inf.max_height);
    pos = putTlv(&buf, pos, 9, &tmp4, 4);
    pos = putTlv(&buf, pos, 10, &wrapped, 24);
    put32be(&tmp4, key_epoch);
    pos = putTlv(&buf, pos, 11, &tmp4, 4);
    put64be(&tmp8, issued_at);
    pos = putTlv(&buf, pos, 12, &tmp8, 8);
    pos = putTlv(&buf, pos, 13, pubkey, sk.public_key_len);
    const signed_len = pos;
    var sig: [512]u8 = undefined;
    var sig_len: usize = 0;
    var guess: usize = 72;
    var total: usize = 0;
    var attempt: usize = 0;
    while (attempt < 16) : (attempt += 1) {
        total = signed_len + 3 + guess;
        put32be(buf[8..].ptr, @truncate(total));
        const src = signWithKey(sk.sig_alg, priv, sk.private_key_len, pubkey, sk.public_key_len, &buf, signed_len, &sig, sig.len, &sig_len);
        if (src != abi.OK) return src;
        if (sig_len == guess) break;
        guess = sig_len;
    }
    if (sig_len != guess) return ERR_DEVICE;
    if (total > MAX_LICENSE_LEN) return ERR_BUFFER;
    if (out_len) |p| p.* = total;
    if (out_cap < total) return ERR_BUFFER;
    pos = putTlv(&buf, pos, 14, &sig, sig_len);
    _ = c.memcpy(o, &buf, pos);
    return abi.OK;
}

pub export fn if_drm_license_verify_v3(device: ?*Device, license: ?[*]const u8, license_len: usize, options: ?*const VerifyOptionsV3, info_out: ?*LicenseInfoV3, content_key_out: ?[*]u8) callconv(.c) c_int {
    const dev = device orelse return ERR_DEVICE;
    const lic = license orelse return abi.ERR_INVALID;
    var parsed: ParsedV3 = undefined;
    const prc = parseLicenseV3(lic, license_len, &parsed);
    if (prc != abi.OK) return prc;
    const opts = options orelse return ERR_SIGNATURE;
    if (opts.issuer_v3_count > 0 and opts.issuers_v3 == null) return abi.ERR_INVALID;
    var trusted: ?*const IssuerKeyV3 = null;
    if (opts.issuers_v3) |list| {
        var i: usize = 0;
        while (i < opts.issuer_v3_count) : (i += 1) {
            const entry = &list[i];
            if (entry.sig_alg != parsed.sig_alg) continue;
            if (entry.key_epoch != parsed.key_epoch) continue;
            if (c.memcmp(&entry.issuer_id, &parsed.info.issuer_id, 16) != 0) continue;
            if (entry.public_key_len != parsed.pubkey_len) continue;
            if (!crypto.ctEqual(&entry.public_key, parsed.pubkey, parsed.pubkey_len)) continue;
            trusted = entry;
            break;
        }
    }
    const entry = trusted orelse return ERR_SIGNATURE;
    if (entry.revoked != 0) return ERR_REVOKED;
    if (parsed.key_epoch < opts.min_key_epoch) return ERR_REVOKED;
    if (entry.not_before != 0 and parsed.issued_at < entry.not_before) return ERR_SIGNATURE;
    if (entry.expires != 0 and parsed.issued_at >= entry.expires) return ERR_SIGNATURE;
    if (!verifyWithKey(parsed.sig_alg, parsed.pubkey, parsed.pubkey_len, lic, parsed.signed_len, parsed.sig, parsed.sig_len)) return ERR_SIGNATURE;
    if (info_out) |io| {
        _ = c.memset(io, 0, @sizeOf(LicenseInfoV3));
        io.info = parsed.info;
        io.key_epoch = parsed.key_epoch;
        io.issued_at = parsed.issued_at;
        io.sig_alg = parsed.sig_alg;
        io.issuer_public_key_len = parsed.pubkey_len;
        _ = c.memcpy(&io.issuer_public_key, parsed.pubkey, parsed.pubkey_len);
    }
    return verifyLicenseCommon(dev, &parsed.info, &opts.base, parsed.wrapped, null, content_key_out);
}

pub export fn if_drm_license_verify_any_v3(device: ?*Device, license: ?[*]const u8, license_len: usize, options: ?*const VerifyOptionsV3, info_out: ?*LicenseInfo, content_key_out: ?[*]u8) callconv(.c) c_int {
    const lic = license orelse return abi.ERR_INVALID;
    if (license_len >= 4 and c.memcmp(lic, "ADL3", 4) == 0) {
        var info3: LicenseInfoV3 = undefined;
        _ = c.memset(&info3, 0, @sizeOf(LicenseInfoV3));
        const rc = if_drm_license_verify_v3(device, lic, license_len, options, &info3, content_key_out);
        if (info_out) |io| {
            if (info3.sig_alg != 0) io.* = info3.info;
        }
        return rc;
    }
    if (license_len == LICENSE_V2_LEN and c.memcmp(lic, "ADL2", 4) == 0) {
        var opts_v2: VerifyOptionsV2 = undefined;
        _ = c.memset(&opts_v2, 0, @sizeOf(VerifyOptionsV2));
        if (options) |o| {
            opts_v2.base = o.base;
            opts_v2.issuers = o.issuers;
            opts_v2.issuer_count = o.issuer_count;
            opts_v2.min_key_epoch = o.min_key_epoch;
        }
        var info2: LicenseInfoV2 = undefined;
        _ = c.memset(&info2, 0, @sizeOf(LicenseInfoV2));
        const rc = if_drm_license_verify_v2(device, lic, license_len, if (options != null) &opts_v2 else null, &info2, content_key_out);
        if (info_out) |io| {
            if (info2.sig_alg == SIG_ED25519) io.* = info2.info;
        }
        return rc;
    }
    const base: ?*const VerifyOptions = if (options) |o| &o.base else null;
    return if_drm_license_verify(device, lic, license_len, base, info_out, content_key_out);
}

pub export fn if_drm_license_length(license: ?[*]const u8, available: usize, length_out: ?*usize) callconv(.c) c_int {
    const lic = license orelse return abi.ERR_INVALID;
    const o = length_out orelse return abi.ERR_INVALID;
    if (available < 4) return ERR_FORMAT;
    if (c.memcmp(lic, "ADL1", 4) == 0 or c.memcmp(lic, "BDL1", 4) == 0) {
        if (available < LICENSE_LEN) return ERR_FORMAT;
        o.* = LICENSE_LEN;
        return abi.OK;
    }
    if (c.memcmp(lic, "ADL2", 4) == 0) {
        if (available < LICENSE_V2_LEN) return ERR_FORMAT;
        o.* = LICENSE_V2_LEN;
        return abi.OK;
    }
    if (c.memcmp(lic, "ADL3", 4) == 0) {
        if (available < 12) return ERR_FORMAT;
        const total: usize = get32be(lic + 8);
        if (total < 12 or total > MAX_LICENSE_LEN or total > available) return ERR_FORMAT;
        o.* = total;
        return abi.OK;
    }
    return ERR_FORMAT;
}

fn licenseFieldId(lic: [*]const u8, license_len: usize, want_type: u8, out: [*]u8) bool {
    if (license_len >= 4 and (c.memcmp(lic, "ADL1", 4) == 0 or c.memcmp(lic, "BDL1", 4) == 0 or c.memcmp(lic, "ADL2", 4) == 0)) {
        const offset: usize = if (want_type == 1) 8 else 24;
        if (license_len < offset + 16) return false;
        _ = c.memcpy(out, lic + offset, 16);
        return true;
    }
    if (license_len >= 12 and c.memcmp(lic, "ADL3", 4) == 0) {
        var pos: usize = 12;
        while (pos + 3 <= license_len) {
            const tlv_type = lic[pos];
            const value_len: usize = get16be(lic + pos + 1);
            if (pos + 3 + value_len > license_len) return false;
            if (tlv_type == want_type) {
                if (value_len != 16) return false;
                _ = c.memcpy(out, lic + pos + 3, 16);
                return true;
            }
            pos += 3 + value_len;
        }
    }
    return false;
}

pub export fn if_drm_license_kid(license: ?[*]const u8, license_len: usize, kid_out: ?[*]u8) callconv(.c) c_int {
    const lic = license orelse return abi.ERR_INVALID;
    const o = kid_out orelse return abi.ERR_INVALID;
    if (!licenseFieldId(lic, license_len, 1, o)) return ERR_FORMAT;
    return abi.OK;
}

pub export fn if_drm_issuer_key_v3_from_ed25519(legacy: ?*const IssuerKey, out: ?*IssuerKeyV3) callconv(.c) c_int {
    const src = legacy orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(o, 0, @sizeOf(IssuerKeyV3));
    o.issuer_id = src.issuer_id;
    o.sig_alg = SIG_ED25519;
    o.key_epoch = src.key_epoch;
    o.not_before = src.not_before;
    o.expires = src.expires;
    o.revoked = src.revoked;
    o.public_key_len = 32;
    _ = c.memcpy(&o.public_key, &src.public_key, 32);
    return abi.OK;
}

fn validIssuerEntryV3(entry: *const IssuerKeyV3) bool {
    if (entry.public_key_len > MAX_ISSUER_PUBKEY_LEN) return false;
    if (entry.not_before != 0 and entry.expires != 0 and entry.not_before >= entry.expires) return false;
    return validIssuerPublicKey(entry.sig_alg, &entry.public_key, entry.public_key_len);
}

pub export fn if_drm_trust_list_build(root_key: ?*const IssuerSigningKey, generation: u64, issued_at: u64, expires: u64, min_key_epoch: u32, issuers: ?[*]const IssuerKeyV3, issuer_count: usize, revoked_license_ids: ?[*]const [16]u8, revoked_license_count: usize, revoked_kids: ?[*]const [16]u8, revoked_kid_count: usize, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const rk = root_key orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const priv = rk.private_key orelse return abi.ERR_INVALID;
    const pubkey = rk.public_key orelse return abi.ERR_INVALID;
    if (generation == 0 or issued_at == 0) return abi.ERR_INVALID;
    if (expires != 0 and expires <= issued_at) return abi.ERR_INVALID;
    if (!validIssuerPublicKey(rk.sig_alg, pubkey, rk.public_key_len)) return abi.ERR_INVALID;
    if (issuer_count > MAX_ISSUERS_V3 or revoked_license_count > MAX_REVOKED_IDS or revoked_kid_count > MAX_REVOKED_IDS) return ERR_BUFFER;
    if (issuer_count > 0 and issuers == null) return abi.ERR_INVALID;
    if (revoked_license_count > 0 and revoked_license_ids == null) return abi.ERR_INVALID;
    if (revoked_kid_count > 0 and revoked_kids == null) return abi.ERR_INVALID;
    if (issuers) |list| {
        var i: usize = 0;
        while (i < issuer_count) : (i += 1) {
            if (!validIssuerEntryV3(&list[i])) return abi.ERR_INVALID;
            var j: usize = i + 1;
            while (j < issuer_count) : (j += 1) {
                if (list[j].sig_alg == list[i].sig_alg and list[j].key_epoch == list[i].key_epoch and c.memcmp(&list[j].issuer_id, &list[i].issuer_id, 16) == 0) return abi.ERR_INVALID;
            }
        }
    }
    if (revoked_license_ids) |list| {
        var i: usize = 0;
        while (i < revoked_license_count) : (i += 1) {
            var j: usize = i + 1;
            while (j < revoked_license_count) : (j += 1) {
                if (c.memcmp(&list[i], &list[j], 16) == 0) return abi.ERR_INVALID;
            }
        }
    }
    if (revoked_kids) |list| {
        var i: usize = 0;
        while (i < revoked_kid_count) : (i += 1) {
            var j: usize = i + 1;
            while (j < revoked_kid_count) : (j += 1) {
                if (c.memcmp(&list[i], &list[j], 16) == 0) return abi.ERR_INVALID;
            }
        }
    }
    var buf: [MAX_TRUST_LIST_LEN]u8 = undefined;
    _ = c.memset(&buf, 0, buf.len);
    _ = c.memcpy(&buf, "ADT1", 4);
    buf[4] = 1;
    buf[5] = @truncate(@as(u32, @bitCast(rk.sig_alg)));
    buf[6] = 0;
    buf[7] = 0;
    var pos: usize = 12;
    var tmp8: [8]u8 = undefined;
    put64be(&tmp8, generation);
    pos = putTlv(&buf, pos, 1, &tmp8, 8);
    put64be(&tmp8, issued_at);
    pos = putTlv(&buf, pos, 2, &tmp8, 8);
    put64be(&tmp8, expires);
    pos = putTlv(&buf, pos, 3, &tmp8, 8);
    var tmp4: [4]u8 = undefined;
    put32be(&tmp4, min_key_epoch);
    pos = putTlv(&buf, pos, 4, &tmp4, 4);
    if (issuers) |list| {
        var i: usize = 0;
        while (i < issuer_count) : (i += 1) {
            const entry = &list[i];
            var value: [16 + 1 + 1 + 2 + 4 + 8 + 8 + 2 + MAX_ISSUER_PUBKEY_LEN]u8 = undefined;
            _ = c.memset(&value, 0, value.len);
            _ = c.memcpy(&value, &entry.issuer_id, 16);
            value[16] = @truncate(@as(u32, @bitCast(entry.sig_alg)));
            value[17] = if (entry.revoked != 0) 1 else 0;
            put16be(value[18..].ptr, 0);
            put32be(value[20..].ptr, entry.key_epoch);
            put64be(value[24..].ptr, entry.not_before);
            put64be(value[32..].ptr, entry.expires);
            put16be(value[40..].ptr, @truncate(entry.public_key_len));
            _ = c.memcpy(value[42..].ptr, &entry.public_key, entry.public_key_len);
            pos = putTlv(&buf, pos, 5, &value, 42 + entry.public_key_len);
        }
    }
    if (revoked_license_ids) |list| {
        var i: usize = 0;
        while (i < revoked_license_count) : (i += 1) pos = putTlv(&buf, pos, 6, &list[i], 16);
    }
    if (revoked_kids) |list| {
        var i: usize = 0;
        while (i < revoked_kid_count) : (i += 1) pos = putTlv(&buf, pos, 7, &list[i], 16);
    }
    pos = putTlv(&buf, pos, 8, pubkey, rk.public_key_len);
    const signed_len = pos;
    var sig: [512]u8 = undefined;
    var sig_len: usize = 0;
    var guess: usize = 72;
    var total: usize = 0;
    var attempt: usize = 0;
    while (attempt < 16) : (attempt += 1) {
        total = signed_len + 3 + guess;
        put32be(buf[8..].ptr, @truncate(total));
        const src = signWithKey(rk.sig_alg, priv, rk.private_key_len, pubkey, rk.public_key_len, &buf, signed_len, &sig, sig.len, &sig_len);
        if (src != abi.OK) return src;
        if (sig_len == guess) break;
        guess = sig_len;
    }
    if (sig_len != guess) return ERR_DEVICE;
    if (total > MAX_TRUST_LIST_LEN) return ERR_BUFFER;
    if (out_len) |p| p.* = total;
    if (out_cap < total) return ERR_BUFFER;
    pos = putTlv(&buf, pos, 9, &sig, sig_len);
    _ = c.memcpy(o, &buf, pos);
    return abi.OK;
}

pub export fn if_drm_trust_list_verify(root_sig_alg: c_int, root_public_key: ?[*]const u8, root_public_key_len: usize, blob: ?[*]const u8, blob_len: usize, now: u64, min_generation: u64, info_out: ?*TrustListInfo, issuers_out: ?[*]IssuerKeyV3, issuer_cap: usize, issuer_count_out: ?*usize, revoked_license_ids_out: ?[*][16]u8, revoked_license_cap: usize, revoked_license_count_out: ?*usize, revoked_kids_out: ?[*][16]u8, revoked_kid_cap: usize, revoked_kid_count_out: ?*usize) callconv(.c) c_int {
    if (issuer_count_out) |p| p.* = 0;
    if (revoked_license_count_out) |p| p.* = 0;
    if (revoked_kid_count_out) |p| p.* = 0;
    if (now == 0) return abi.ERR_INVALID;
    const root_pub = root_public_key orelse return abi.ERR_INVALID;
    const data = blob orelse return abi.ERR_INVALID;
    if (!validIssuerPublicKey(root_sig_alg, root_pub, root_public_key_len)) return abi.ERR_INVALID;
    if (blob_len < 12 or blob_len > MAX_TRUST_LIST_LEN) return ERR_FORMAT;
    if (c.memcmp(data, "ADT1", 4) != 0) return ERR_FORMAT;
    if (data[4] != 1) return ERR_FORMAT;
    if (data[5] != @as(u8, @truncate(@as(u32, @bitCast(root_sig_alg))))) return ERR_SIGNATURE;
    if (data[6] != 0 or data[7] != 0) return ERR_FORMAT;
    if (get32be(data + 8) != blob_len) return ERR_FORMAT;
    var info: TrustListInfo = undefined;
    _ = c.memset(&info, 0, @sizeOf(TrustListInfo));
    info.root_sig_alg = root_sig_alg;
    var seen: u16 = 0;
    var last_type: u8 = 0;
    var pos: usize = 12;
    var root_pub_in_blob: [*]const u8 = data;
    var root_pub_in_blob_len: usize = 0;
    var sig: [*]const u8 = data;
    var sig_len: usize = 0;
    var signed_len: usize = 0;
    var issuer_offsets: [MAX_ISSUERS_V3]usize = @splat(0);
    var issuer_lens: [MAX_ISSUERS_V3]usize = @splat(0);
    var revoked_license_offsets: [MAX_REVOKED_IDS]usize = @splat(0);
    var revoked_kid_offsets: [MAX_REVOKED_IDS]usize = @splat(0);
    while (pos < blob_len) {
        if (blob_len - pos < 3) return ERR_FORMAT;
        const tlv_type = data[pos];
        const value_len: usize = get16be(data + pos + 1);
        if (tlv_type < 1 or tlv_type > 9) return ERR_FORMAT;
        if (tlv_type < last_type) return ERR_FORMAT;
        if (tlv_type == last_type and tlv_type != 5 and tlv_type != 6 and tlv_type != 7) return ERR_FORMAT;
        last_type = tlv_type;
        if (blob_len - pos - 3 < value_len) return ERR_FORMAT;
        const value = data + pos + 3;
        seen |= @as(u16, 1) << @intCast(tlv_type);
        switch (tlv_type) {
            1 => {
                if (value_len != 8) return ERR_FORMAT;
                info.generation = get64be(value);
            },
            2 => {
                if (value_len != 8) return ERR_FORMAT;
                info.issued_at = get64be(value);
            },
            3 => {
                if (value_len != 8) return ERR_FORMAT;
                info.expires = get64be(value);
            },
            4 => {
                if (value_len != 4) return ERR_FORMAT;
                info.min_key_epoch = get32be(value);
            },
            5 => {
                if (value_len < 42) return ERR_FORMAT;
                if (info.issuer_count >= MAX_ISSUERS_V3) return ERR_FORMAT;
                issuer_offsets[info.issuer_count] = pos + 3;
                issuer_lens[info.issuer_count] = value_len;
                info.issuer_count += 1;
            },
            6 => {
                if (value_len != 16) return ERR_FORMAT;
                if (info.revoked_license_count >= MAX_REVOKED_IDS) return ERR_FORMAT;
                revoked_license_offsets[info.revoked_license_count] = pos + 3;
                info.revoked_license_count += 1;
            },
            7 => {
                if (value_len != 16) return ERR_FORMAT;
                if (info.revoked_kid_count >= MAX_REVOKED_IDS) return ERR_FORMAT;
                revoked_kid_offsets[info.revoked_kid_count] = pos + 3;
                info.revoked_kid_count += 1;
            },
            8 => {
                if (value_len == 0 or value_len > MAX_ISSUER_PUBKEY_LEN) return ERR_FORMAT;
                root_pub_in_blob = value;
                root_pub_in_blob_len = value_len;
            },
            9 => {
                if (value_len == 0 or value_len > 512) return ERR_FORMAT;
                sig = value;
                sig_len = value_len;
                signed_len = pos;
                if (pos + 3 + value_len != blob_len) return ERR_FORMAT;
            },
            else => return ERR_FORMAT,
        }
        pos += 3 + value_len;
    }
    if (pos != blob_len) return ERR_FORMAT;
    const required: u16 = (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 8) | (1 << 9);
    if ((seen & required) != required) return ERR_FORMAT;
    if (info.generation == 0 or info.issued_at == 0) return ERR_FORMAT;
    if (info.expires != 0 and info.expires <= info.issued_at) return ERR_FORMAT;
    var entries: [MAX_ISSUERS_V3]IssuerKeyV3 = undefined;
    _ = c.memset(&entries, 0, @sizeOf(@TypeOf(entries)));
    var i: usize = 0;
    while (i < info.issuer_count) : (i += 1) {
        const value = data + issuer_offsets[i];
        const value_len = issuer_lens[i];
        const pubkey_len: usize = get16be(value + 40);
        if (value_len != 42 + pubkey_len) return ERR_FORMAT;
        if (value[17] > 1) return ERR_FORMAT;
        if (get16be(value + 18) != 0) return ERR_FORMAT;
        _ = c.memcpy(&entries[i].issuer_id, value, 16);
        entries[i].sig_alg = value[16];
        entries[i].revoked = value[17];
        entries[i].key_epoch = get32be(value + 20);
        entries[i].not_before = get64be(value + 24);
        entries[i].expires = get64be(value + 32);
        entries[i].public_key_len = pubkey_len;
        if (pubkey_len > MAX_ISSUER_PUBKEY_LEN) return ERR_FORMAT;
        _ = c.memcpy(&entries[i].public_key, value + 42, pubkey_len);
        if (!validIssuerEntryV3(&entries[i])) return ERR_FORMAT;
        var j: usize = 0;
        while (j < i) : (j += 1) {
            if (entries[j].sig_alg == entries[i].sig_alg and entries[j].key_epoch == entries[i].key_epoch and c.memcmp(&entries[j].issuer_id, &entries[i].issuer_id, 16) == 0) return ERR_FORMAT;
        }
    }
    var a: usize = 0;
    while (a < info.revoked_license_count) : (a += 1) {
        var b: usize = a + 1;
        while (b < info.revoked_license_count) : (b += 1) {
            if (c.memcmp(data + revoked_license_offsets[a], data + revoked_license_offsets[b], 16) == 0) return ERR_FORMAT;
        }
    }
    a = 0;
    while (a < info.revoked_kid_count) : (a += 1) {
        var b: usize = a + 1;
        while (b < info.revoked_kid_count) : (b += 1) {
            if (c.memcmp(data + revoked_kid_offsets[a], data + revoked_kid_offsets[b], 16) == 0) return ERR_FORMAT;
        }
    }
    if (root_pub_in_blob_len != root_public_key_len) return ERR_SIGNATURE;
    if (!crypto.ctEqual(root_pub_in_blob, root_pub, root_public_key_len)) return ERR_SIGNATURE;
    if (!verifyWithKey(root_sig_alg, root_pub, root_public_key_len, data, signed_len, sig, sig_len)) return ERR_SIGNATURE;
    if (info.generation <= min_generation) return ERR_REVOKED;
    if (info.issued_at > now) return ERR_NOT_YET_VALID;
    if (info.expires != 0 and now >= info.expires) return ERR_EXPIRED;
    if (info_out) |p| p.* = info;
    if (issuer_count_out) |p| p.* = info.issuer_count;
    if (revoked_license_count_out) |p| p.* = info.revoked_license_count;
    if (revoked_kid_count_out) |p| p.* = info.revoked_kid_count;
    if (info.issuer_count > issuer_cap) return ERR_BUFFER;
    if (info.issuer_count > 0 and issuers_out == null) return ERR_BUFFER;
    if (info.revoked_license_count > revoked_license_cap) return ERR_BUFFER;
    if (info.revoked_license_count > 0 and revoked_license_ids_out == null) return ERR_BUFFER;
    if (info.revoked_kid_count > revoked_kid_cap) return ERR_BUFFER;
    if (info.revoked_kid_count > 0 and revoked_kids_out == null) return ERR_BUFFER;
    if (issuers_out) |list| {
        i = 0;
        while (i < info.issuer_count) : (i += 1) list[i] = entries[i];
    }
    if (revoked_license_ids_out) |list| {
        i = 0;
        while (i < info.revoked_license_count) : (i += 1) _ = c.memcpy(&list[i], data + revoked_license_offsets[i], 16);
    }
    if (revoked_kids_out) |list| {
        i = 0;
        while (i < info.revoked_kid_count) : (i += 1) _ = c.memcpy(&list[i], data + revoked_kid_offsets[i], 16);
    }
    return abi.OK;
}


pub const MAX_ROOT_ROTATION_LEN: usize = 2048;
pub const MAX_TRUST_STATE_LEN: usize = 16384;
pub const TRUST_STATE_MAC_LEN: usize = 32;

pub const RootRotationInfo = extern struct {
    generation: u64,
    issued_at: u64,
    transition_not_before: u64,
    transition_expires: u64,
    old_root_expires: u64,
    new_root_not_before: u64,
    new_root_expires: u64,
    old_sig_alg: c_int,
    new_sig_alg: c_int,
    old_public_key_len: usize,
    old_public_key: [MAX_ISSUER_PUBKEY_LEN]u8,
    new_public_key_len: usize,
    new_public_key: [MAX_ISSUER_PUBKEY_LEN]u8,
};

pub const RootPinInfo = extern struct {
    present: c_int,
    sig_alg: c_int,
    generation: u64,
    not_before: u64,
    expires: u64,
    public_key_len: usize,
    public_key: [MAX_ISSUER_PUBKEY_LEN]u8,
    prev_present: c_int,
    prev_sig_alg: c_int,
    prev_expires: u64,
    prev_public_key_len: usize,
    prev_public_key: [MAX_ISSUER_PUBKEY_LEN]u8,
};

pub const TrustState = extern struct {
    trust_generation: u64,
    trust_issued_at: u64,
    trust_expires: u64,
    min_key_epoch: u32,
    root_generation: u64,
    root_sig_alg: c_int,
    root_not_before: u64,
    root_expires: u64,
    root_public_key_len: usize,
    root_public_key: [MAX_ISSUER_PUBKEY_LEN]u8,
    prev_root_sig_alg: c_int,
    prev_root_expires: u64,
    prev_root_public_key_len: usize,
    prev_root_public_key: [MAX_ISSUER_PUBKEY_LEN]u8,
    issuer_count: usize,
    issuers: [MAX_ISSUERS_V3]IssuerKeyV3,
    revoked_license_count: usize,
    revoked_license_ids: [MAX_REVOKED_IDS][16]u8,
    revoked_kid_count: usize,
    revoked_kids: [MAX_REVOKED_IDS][16]u8,
};

pub const TrustStateInfo = extern struct {
    trust_generation: u64,
    trust_issued_at: u64,
    trust_expires: u64,
    root_generation: u64,
    issuer_count: usize,
    revoked_license_count: usize,
    revoked_kid_count: usize,
};

fn sameRootKey(alg_a: c_int, key_a: [*]const u8, len_a: usize, alg_b: c_int, key_b: [*]const u8, len_b: usize) bool {
    if (alg_a != alg_b or len_a != len_b) return false;
    return crypto.ctEqual(key_a, key_b, len_a);
}

fn validRotationFields(info: *const RootRotationInfo) bool {
    if (info.generation == 0 or info.issued_at == 0) return false;
    if (info.transition_expires == 0) return false;
    if (info.transition_not_before >= info.transition_expires) return false;
    if (info.issued_at >= info.transition_expires) return false;
    if (info.old_root_expires < info.transition_expires) return false;
    if (info.new_root_not_before >= info.transition_expires) return false;
    if (info.new_root_expires != 0 and info.new_root_expires <= info.transition_not_before) return false;
    if (info.new_root_expires != 0 and info.new_root_expires <= info.new_root_not_before) return false;
    if (!validIssuerPublicKey(info.old_sig_alg, &info.old_public_key, info.old_public_key_len)) return false;
    if (!validIssuerPublicKey(info.new_sig_alg, &info.new_public_key, info.new_public_key_len)) return false;
    if (sameRootKey(info.old_sig_alg, &info.old_public_key, info.old_public_key_len, info.new_sig_alg, &info.new_public_key, info.new_public_key_len)) return false;
    return true;
}


pub export fn if_drm_root_rotation_verify(old_sig_alg: c_int, old_public_key: ?[*]const u8, old_public_key_len: usize, blob: ?[*]const u8, blob_len: usize, now: u64, min_generation: u64, info_out: ?*RootRotationInfo) callconv(.c) c_int {
    const old_pub = old_public_key orelse return abi.ERR_INVALID;
    const data = blob orelse return abi.ERR_INVALID;
    if (now == 0) return abi.ERR_INVALID;
    if (!validIssuerPublicKey(old_sig_alg, old_pub, old_public_key_len)) return abi.ERR_INVALID;
    if (blob_len < 12 or blob_len > MAX_ROOT_ROTATION_LEN) return ERR_FORMAT;
    if (c.memcmp(data, "ARK1", 4) != 0) return ERR_FORMAT;
    if (data[4] != 1) return ERR_FORMAT;
    if (data[5] != @as(u8, @truncate(@as(u32, @bitCast(old_sig_alg))))) return ERR_SIGNATURE;
    if (data[7] != 0) return ERR_FORMAT;
    if (get32be(data + 8) != blob_len) return ERR_FORMAT;
    var info: RootRotationInfo = undefined;
    _ = c.memset(&info, 0, @sizeOf(RootRotationInfo));
    info.old_sig_alg = old_sig_alg;
    info.new_sig_alg = data[6];
    var seen: u16 = 0;
    var last_type: u8 = 0;
    var pos: usize = 12;
    var sig: [*]const u8 = data;
    var sig_len: usize = 0;
    var signed_len: usize = 0;
    while (pos < blob_len) {
        if (blob_len - pos < 3) return ERR_FORMAT;
        const tlv_type = data[pos];
        const value_len: usize = get16be(data + pos + 1);
        if (tlv_type < 1 or tlv_type > 10) return ERR_FORMAT;
        if (tlv_type <= last_type) return ERR_FORMAT;
        last_type = tlv_type;
        if (blob_len - pos - 3 < value_len) return ERR_FORMAT;
        const value = data + pos + 3;
        seen |= @as(u16, 1) << @intCast(tlv_type);
        switch (tlv_type) {
            1 => {
                if (value_len != 8) return ERR_FORMAT;
                info.generation = get64be(value);
            },
            2 => {
                if (value_len != 8) return ERR_FORMAT;
                info.issued_at = get64be(value);
            },
            3 => {
                if (value_len != 8) return ERR_FORMAT;
                info.transition_not_before = get64be(value);
            },
            4 => {
                if (value_len != 8) return ERR_FORMAT;
                info.transition_expires = get64be(value);
            },
            5 => {
                if (value_len != 8) return ERR_FORMAT;
                info.old_root_expires = get64be(value);
            },
            6 => {
                if (value_len != 8) return ERR_FORMAT;
                info.new_root_not_before = get64be(value);
            },
            7 => {
                if (value_len != 8) return ERR_FORMAT;
                info.new_root_expires = get64be(value);
            },
            8 => {
                if (value_len == 0 or value_len > MAX_ISSUER_PUBKEY_LEN) return ERR_FORMAT;
                info.old_public_key_len = value_len;
                _ = c.memcpy(&info.old_public_key, value, value_len);
            },
            9 => {
                if (value_len == 0 or value_len > MAX_ISSUER_PUBKEY_LEN) return ERR_FORMAT;
                info.new_public_key_len = value_len;
                _ = c.memcpy(&info.new_public_key, value, value_len);
            },
            10 => {
                if (value_len == 0 or value_len > 512) return ERR_FORMAT;
                sig = value;
                sig_len = value_len;
                signed_len = pos;
                if (pos + 3 + value_len != blob_len) return ERR_FORMAT;
            },
            else => return ERR_FORMAT,
        }
        pos += 3 + value_len;
    }
    if (pos != blob_len) return ERR_FORMAT;
    const required: u16 = 0x7fe;
    if (seen != required) return ERR_FORMAT;
    if (!validRotationFields(&info)) return ERR_FORMAT;
    if (!sameRootKey(old_sig_alg, old_pub, old_public_key_len, info.old_sig_alg, &info.old_public_key, info.old_public_key_len)) return ERR_SIGNATURE;
    if (!verifyWithKey(old_sig_alg, old_pub, old_public_key_len, data, signed_len, sig, sig_len)) return ERR_SIGNATURE;
    if (info.generation <= min_generation) return ERR_REVOKED;
    if (info.issued_at > now) return ERR_NOT_YET_VALID;
    if (now < info.transition_not_before) return ERR_NOT_YET_VALID;
    if (now >= info.transition_expires) return ERR_EXPIRED;
    if (now >= info.old_root_expires) return ERR_EXPIRED;
    if (info.new_root_not_before > now) return ERR_NOT_YET_VALID;
    if (info.new_root_expires != 0 and now >= info.new_root_expires) return ERR_EXPIRED;
    if (info_out) |p| p.* = info;
    return abi.OK;
}

fn validTrustStateFields(state: *const TrustState) bool {
    if (state.issuer_count > MAX_ISSUERS_V3) return false;
    if (state.revoked_license_count > MAX_REVOKED_IDS) return false;
    if (state.revoked_kid_count > MAX_REVOKED_IDS) return false;
    if (state.trust_generation > 0 and state.trust_issued_at == 0) return false;
    if (state.trust_generation == 0 and (state.trust_issued_at != 0 or state.trust_expires != 0)) return false;
    if (state.trust_expires != 0 and state.trust_expires <= state.trust_issued_at) return false;
    if (state.root_sig_alg == 0) {
        if (state.root_public_key_len != 0) return false;
        if (state.root_generation != 0 or state.root_not_before != 0 or state.root_expires != 0) return false;
        if (state.prev_root_sig_alg != 0 or state.prev_root_public_key_len != 0 or state.prev_root_expires != 0) return false;
    } else {
        if (!validIssuerPublicKey(state.root_sig_alg, &state.root_public_key, state.root_public_key_len)) return false;
        if (state.root_expires != 0 and state.root_expires <= state.root_not_before) return false;
        if (state.prev_root_sig_alg != 0) {
            if (state.prev_root_expires == 0) return false;
            if (!validIssuerPublicKey(state.prev_root_sig_alg, &state.prev_root_public_key, state.prev_root_public_key_len)) return false;
            if (sameRootKey(state.root_sig_alg, &state.root_public_key, state.root_public_key_len, state.prev_root_sig_alg, &state.prev_root_public_key, state.prev_root_public_key_len)) return false;
        } else {
            if (state.prev_root_public_key_len != 0 or state.prev_root_expires != 0) return false;
        }
    }
    var i: usize = 0;
    while (i < state.issuer_count) : (i += 1) {
        if (!validIssuerEntryV3(&state.issuers[i])) return false;
        var j: usize = i + 1;
        while (j < state.issuer_count) : (j += 1) {
            if (state.issuers[j].sig_alg == state.issuers[i].sig_alg and state.issuers[j].key_epoch == state.issuers[i].key_epoch and c.memcmp(&state.issuers[j].issuer_id, &state.issuers[i].issuer_id, 16) == 0) return false;
        }
    }
    i = 0;
    while (i < state.revoked_license_count) : (i += 1) {
        var j: usize = i + 1;
        while (j < state.revoked_license_count) : (j += 1) {
            if (c.memcmp(&state.revoked_license_ids[i], &state.revoked_license_ids[j], 16) == 0) return false;
        }
    }
    i = 0;
    while (i < state.revoked_kid_count) : (i += 1) {
        var j: usize = i + 1;
        while (j < state.revoked_kid_count) : (j += 1) {
            if (c.memcmp(&state.revoked_kids[i], &state.revoked_kids[j], 16) == 0) return false;
        }
    }
    return true;
}

fn putIssuerEntryTlv(buf: [*]u8, pos: usize, tlv_type: u8, entry: *const IssuerKeyV3) usize {
    var value: [16 + 1 + 1 + 2 + 4 + 8 + 8 + 2 + MAX_ISSUER_PUBKEY_LEN]u8 = undefined;
    _ = c.memset(&value, 0, value.len);
    _ = c.memcpy(&value, &entry.issuer_id, 16);
    value[16] = @truncate(@as(u32, @bitCast(entry.sig_alg)));
    value[17] = if (entry.revoked != 0) 1 else 0;
    put16be(value[18..].ptr, 0);
    put32be(value[20..].ptr, entry.key_epoch);
    put64be(value[24..].ptr, entry.not_before);
    put64be(value[32..].ptr, entry.expires);
    put16be(value[40..].ptr, @truncate(entry.public_key_len));
    _ = c.memcpy(value[42..].ptr, &entry.public_key, entry.public_key_len);
    return putTlv(buf, pos, tlv_type, &value, 42 + entry.public_key_len);
}

fn parseIssuerEntryValue(value: [*]const u8, value_len: usize, entry: *IssuerKeyV3) bool {
    if (value_len < 42) return false;
    const pubkey_len: usize = get16be(value + 40);
    if (value_len != 42 + pubkey_len) return false;
    if (pubkey_len > MAX_ISSUER_PUBKEY_LEN) return false;
    if (value[17] > 1) return false;
    if (get16be(value + 18) != 0) return false;
    _ = c.memset(entry, 0, @sizeOf(IssuerKeyV3));
    _ = c.memcpy(&entry.issuer_id, value, 16);
    entry.sig_alg = value[16];
    entry.revoked = value[17];
    entry.key_epoch = get32be(value + 20);
    entry.not_before = get64be(value + 24);
    entry.expires = get64be(value + 32);
    entry.public_key_len = pubkey_len;
    _ = c.memcpy(&entry.public_key, value + 42, pubkey_len);
    return validIssuerEntryV3(entry);
}

fn buildTrustStateBlob(state: *const TrustState, mac_key: ?[*]const u8, device: ?*Device, out: [*]u8, out_cap: usize, out_len: ?*usize) c_int {
    if (!validTrustStateFields(state)) return abi.ERR_INVALID;
    var buf: [MAX_TRUST_STATE_LEN]u8 = undefined;
    _ = c.memset(&buf, 0, buf.len);
    _ = c.memcpy(&buf, "ATS1", 4);
    buf[4] = 1;
    buf[5] = 0;
    buf[6] = 0;
    buf[7] = 0;
    var pos: usize = 12;
    var tmp8: [8]u8 = undefined;
    put64be(&tmp8, state.trust_generation);
    pos = putTlv(&buf, pos, 1, &tmp8, 8);
    put64be(&tmp8, state.trust_issued_at);
    pos = putTlv(&buf, pos, 2, &tmp8, 8);
    put64be(&tmp8, state.trust_expires);
    pos = putTlv(&buf, pos, 3, &tmp8, 8);
    var tmp4: [4]u8 = undefined;
    put32be(&tmp4, state.min_key_epoch);
    pos = putTlv(&buf, pos, 4, &tmp4, 4);
    put64be(&tmp8, state.root_generation);
    pos = putTlv(&buf, pos, 5, &tmp8, 8);
    put64be(&tmp8, state.root_not_before);
    pos = putTlv(&buf, pos, 6, &tmp8, 8);
    put64be(&tmp8, state.root_expires);
    pos = putTlv(&buf, pos, 7, &tmp8, 8);
    put64be(&tmp8, state.prev_root_expires);
    pos = putTlv(&buf, pos, 8, &tmp8, 8);
    {
        var root_value: [1 + MAX_ISSUER_PUBKEY_LEN]u8 = undefined;
        _ = c.memset(&root_value, 0, root_value.len);
        root_value[0] = @truncate(@as(u32, @bitCast(state.root_sig_alg)));
        if (state.root_public_key_len > 0) _ = c.memcpy(root_value[1..].ptr, &state.root_public_key, state.root_public_key_len);
        pos = putTlv(&buf, pos, 9, &root_value, 1 + state.root_public_key_len);
    }
    {
        var prev_value: [1 + MAX_ISSUER_PUBKEY_LEN]u8 = undefined;
        _ = c.memset(&prev_value, 0, prev_value.len);
        prev_value[0] = @truncate(@as(u32, @bitCast(state.prev_root_sig_alg)));
        if (state.prev_root_public_key_len > 0) _ = c.memcpy(prev_value[1..].ptr, &state.prev_root_public_key, state.prev_root_public_key_len);
        pos = putTlv(&buf, pos, 10, &prev_value, 1 + state.prev_root_public_key_len);
    }
    var i: usize = 0;
    while (i < state.issuer_count) : (i += 1) pos = putIssuerEntryTlv(&buf, pos, 11, &state.issuers[i]);
    i = 0;
    while (i < state.revoked_license_count) : (i += 1) pos = putTlv(&buf, pos, 12, &state.revoked_license_ids[i], 16);
    i = 0;
    while (i < state.revoked_kid_count) : (i += 1) pos = putTlv(&buf, pos, 13, &state.revoked_kids[i], 16);
    const signed_len = pos;
    const total = signed_len + 3 + TRUST_STATE_MAC_LEN;
    if (total > MAX_TRUST_STATE_LEN) return ERR_BUFFER;
    put32be(buf[8..].ptr, @truncate(total));
    var mac: [TRUST_STATE_MAC_LEN]u8 = undefined;
    if (mac_key) |key| {
        crypto.hmacOnce(crypto.HASH_SHA256, key, 32, &buf, signed_len, &mac);
    } else if (device) |dev| {
        const sign = dev.sign orelse return ERR_DEVICE;
        const src = sign(dev.ctx, &buf, signed_len, &mac);
        if (src != abi.OK) return src;
    } else {
        return abi.ERR_INVALID;
    }
    if (out_len) |p| p.* = total;
    if (out_cap < total) return ERR_BUFFER;
    pos = putTlv(&buf, pos, 14, &mac, TRUST_STATE_MAC_LEN);
    _ = c.memcpy(out, &buf, pos);
    return abi.OK;
}

fn parseTrustStateBlob(blob: [*]const u8, blob_len: usize, mac_key: ?[*]const u8, device: ?*Device, min_trust_generation: u64, min_root_generation: u64, state_out: *TrustState) c_int {
    if (blob_len < 12 or blob_len > MAX_TRUST_STATE_LEN) return ERR_FORMAT;
    if (c.memcmp(blob, "ATS1", 4) != 0) return ERR_FORMAT;
    if (blob[4] != 1 or blob[5] != 0 or blob[6] != 0 or blob[7] != 0) return ERR_FORMAT;
    if (get32be(blob + 8) != blob_len) return ERR_FORMAT;
    var state: TrustState = undefined;
    _ = c.memset(&state, 0, @sizeOf(TrustState));
    var seen: u16 = 0;
    var last_type: u8 = 0;
    var pos: usize = 12;
    var mac: [*]const u8 = blob;
    var signed_len: usize = 0;
    while (pos < blob_len) {
        if (blob_len - pos < 3) return ERR_FORMAT;
        const tlv_type = blob[pos];
        const value_len: usize = get16be(blob + pos + 1);
        if (tlv_type < 1 or tlv_type > 14) return ERR_FORMAT;
        if (tlv_type < last_type) return ERR_FORMAT;
        if (tlv_type == last_type and tlv_type != 11 and tlv_type != 12 and tlv_type != 13) return ERR_FORMAT;
        last_type = tlv_type;
        if (blob_len - pos - 3 < value_len) return ERR_FORMAT;
        const value = blob + pos + 3;
        seen |= @as(u16, 1) << @intCast(tlv_type);
        switch (tlv_type) {
            1 => {
                if (value_len != 8) return ERR_FORMAT;
                state.trust_generation = get64be(value);
            },
            2 => {
                if (value_len != 8) return ERR_FORMAT;
                state.trust_issued_at = get64be(value);
            },
            3 => {
                if (value_len != 8) return ERR_FORMAT;
                state.trust_expires = get64be(value);
            },
            4 => {
                if (value_len != 4) return ERR_FORMAT;
                state.min_key_epoch = get32be(value);
            },
            5 => {
                if (value_len != 8) return ERR_FORMAT;
                state.root_generation = get64be(value);
            },
            6 => {
                if (value_len != 8) return ERR_FORMAT;
                state.root_not_before = get64be(value);
            },
            7 => {
                if (value_len != 8) return ERR_FORMAT;
                state.root_expires = get64be(value);
            },
            8 => {
                if (value_len != 8) return ERR_FORMAT;
                state.prev_root_expires = get64be(value);
            },
            9 => {
                if (value_len < 1 or value_len > 1 + MAX_ISSUER_PUBKEY_LEN) return ERR_FORMAT;
                state.root_sig_alg = value[0];
                state.root_public_key_len = value_len - 1;
                if (state.root_public_key_len > 0) _ = c.memcpy(&state.root_public_key, value + 1, state.root_public_key_len);
            },
            10 => {
                if (value_len < 1 or value_len > 1 + MAX_ISSUER_PUBKEY_LEN) return ERR_FORMAT;
                state.prev_root_sig_alg = value[0];
                state.prev_root_public_key_len = value_len - 1;
                if (state.prev_root_public_key_len > 0) _ = c.memcpy(&state.prev_root_public_key, value + 1, state.prev_root_public_key_len);
            },
            11 => {
                if (state.issuer_count >= MAX_ISSUERS_V3) return ERR_FORMAT;
                if (!parseIssuerEntryValue(value, value_len, &state.issuers[state.issuer_count])) return ERR_FORMAT;
                state.issuer_count += 1;
            },
            12 => {
                if (value_len != 16) return ERR_FORMAT;
                if (state.revoked_license_count >= MAX_REVOKED_IDS) return ERR_FORMAT;
                _ = c.memcpy(&state.revoked_license_ids[state.revoked_license_count], value, 16);
                state.revoked_license_count += 1;
            },
            13 => {
                if (value_len != 16) return ERR_FORMAT;
                if (state.revoked_kid_count >= MAX_REVOKED_IDS) return ERR_FORMAT;
                _ = c.memcpy(&state.revoked_kids[state.revoked_kid_count], value, 16);
                state.revoked_kid_count += 1;
            },
            14 => {
                if (value_len != TRUST_STATE_MAC_LEN) return ERR_FORMAT;
                mac = value;
                signed_len = pos;
                if (pos + 3 + value_len != blob_len) return ERR_FORMAT;
            },
            else => return ERR_FORMAT,
        }
        pos += 3 + value_len;
    }
    if (pos != blob_len) return ERR_FORMAT;
    const required: u16 = 0x7fe | (1 << 14);
    if ((seen & required) != required) return ERR_FORMAT;
    if (mac_key) |key| {
        var expect: [TRUST_STATE_MAC_LEN]u8 = undefined;
        crypto.hmacOnce(crypto.HASH_SHA256, key, 32, blob, signed_len, &expect);
        if (!crypto.ctEqual(&expect, mac, TRUST_STATE_MAC_LEN)) return ERR_SIGNATURE;
    } else if (device) |dev| {
        const verify = dev.verify_signature orelse return ERR_DEVICE;
        const vrc = verify(dev.ctx, blob, signed_len, mac);
        if (vrc != abi.OK) return vrc;
    } else {
        return abi.ERR_INVALID;
    }
    if (!validTrustStateFields(&state)) return ERR_FORMAT;
    if (state.trust_generation < min_trust_generation) return ERR_REVOKED;
    if (state.root_generation < min_root_generation) return ERR_REVOKED;
    state_out.* = state;
    return abi.OK;
}

fn macKeyUsable(mac_key: [*]const u8) bool {
    var i: usize = 0;
    var any: u8 = 0;
    while (i < 32) : (i += 1) any |= mac_key[i];
    return any != 0;
}




const b64_alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";

fn b64Value(ch: u8) ?u8 {
    if (ch >= 'A' and ch <= 'Z') return ch - 'A';
    if (ch >= 'a' and ch <= 'z') return ch - 'a' + 26;
    if (ch >= '0' and ch <= '9') return ch - '0' + 52;
    if (ch == '-' or ch == '+') return 62;
    if (ch == '_' or ch == '/') return 63;
    return null;
}

pub export fn if_drm_base64url_decode(input: ?[*]const u8, in_len: usize, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const inp = input orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var data_len: usize = in_len;
    var pad: usize = 0;
    while (data_len > 0 and inp[data_len - 1] == '=') {
        data_len -= 1;
        pad += 1;
    }
    if (pad > 2) return ERR_FORMAT;
    if (pad > 0 and in_len % 4 != 0) return ERR_FORMAT;
    if (data_len % 4 == 1) return ERR_FORMAT;
    var acc: u32 = 0;
    var acc_bits: u32 = 0;
    var produced: usize = 0;
    var i: usize = 0;
    while (i < data_len) : (i += 1) {
        const ch = inp[i];
        if (ch == '=') return ERR_FORMAT;
        const v = b64Value(ch) orelse return ERR_FORMAT;
        acc = (acc << 6) | @as(u32, v);
        acc_bits += 6;
        if (acc_bits >= 8) {
            acc_bits -= 8;
            if (produced >= out_cap) return ERR_BUFFER;
            o[produced] = @truncate(acc >> @intCast(acc_bits));
            produced += 1;
        }
    }
    if (acc_bits > 0 and (acc & ((@as(u32, 1) << @intCast(acc_bits)) - 1)) != 0) return ERR_FORMAT;
    if (out_len) |p| p.* = produced;
    return abi.OK;
}

pub export fn if_drm_base64url_encode(input: ?[*]const u8, in_len: usize, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const inp = input orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (in_len > ~@as(usize, 0) / 8) return abi.ERR_INVALID;
    const needed = (in_len * 8 + 5) / 6;
    if (out_len) |p| p.* = needed;
    if (out_cap < needed) return ERR_BUFFER;
    var acc: u32 = 0;
    var acc_bits: u32 = 0;
    var produced: usize = 0;
    var i: usize = 0;
    while (i < in_len) : (i += 1) {
        acc = (acc << 8) | @as(u32, inp[i]);
        acc_bits += 8;
        while (acc_bits >= 6) {
            acc_bits -= 6;
            o[produced] = b64_alphabet[@intCast((acc >> @intCast(acc_bits)) & 63)];
            produced += 1;
        }
    }
    if (acc_bits > 0) {
        o[produced] = b64_alphabet[@intCast((acc << @intCast(6 - acc_bits)) & 63)];
        produced += 1;
    }
    return abi.OK;
}

pub const ClearKey = extern struct {
    kid: [16]u8,
    kid_len: usize,
    key: [16]u8,
};

fn findSub(hay: []const u8, needle: []const u8, start: usize) ?usize {
    if (needle.len == 0 or hay.len < needle.len or start > hay.len - needle.len) return null;
    var i: usize = start;
    while (i <= hay.len - needle.len) : (i += 1) {
        if (c.memcmp(hay.ptr + i, needle.ptr, needle.len) == 0) return i;
    }
    return null;
}

fn jsonStringValue(json: []const u8, key_pos: usize, out: [*]u8, out_cap: usize, out_len: *usize) bool {
    var i = key_pos;
    while (i < json.len and (json[i] == ' ' or json[i] == '\t' or json[i] == '\n' or json[i] == '\r')) : (i += 1) {}
    if (i >= json.len or json[i] != ':') return false;
    i += 1;
    while (i < json.len and (json[i] == ' ' or json[i] == '\t' or json[i] == '\n' or json[i] == '\r')) : (i += 1) {}
    if (i >= json.len or json[i] != '"') return false;
    i += 1;
    var n: usize = 0;
    while (i < json.len and json[i] != '"') : (i += 1) {
        const ch = json[i];
        if (ch == '\\' or ch < 0x20) return false;
        if (n >= out_cap) return false;
        out[n] = ch;
        n += 1;
    }
    if (i >= json.len) return false;
    out_len.* = n;
    return true;
}

fn ckWs(json: []const u8, pos: *usize) void {
    while (pos.* < json.len and (json[pos.*] == ' ' or json[pos.*] == '\t' or json[pos.*] == '\n' or json[pos.*] == '\r')) pos.* += 1;
}
fn ckString(json: []const u8, pos: *usize) bool {
    if (pos.* >= json.len or json[pos.*] != '"') return false;
    pos.* += 1;
    while (pos.* < json.len) {
        const ch = json[pos.*];
        if (ch == '"') {
            pos.* += 1;
            return true;
        }
        if (ch < 0x20) return false;
        if (ch >= 0x80) {
            var adv: usize = 0;
            var cp: u32 = 0;
            if (ch >= 0xC2 and ch <= 0xDF) {
                adv = 2;
                cp = ch & 0x1F;
            } else if (ch >= 0xE0 and ch <= 0xEF) {
                adv = 3;
                cp = ch & 0x0F;
            } else if (ch >= 0xF0 and ch <= 0xF4) {
                adv = 4;
                cp = ch & 0x07;
            } else return false;
            if (pos.* + adv > json.len) return false;
            var j: usize = 1;
            while (j < adv) : (j += 1) {
                const cb = json[pos.* + j];
                if (cb & 0xC0 != 0x80) return false;
                cp = (cp << 6) | (cb & 0x3F);
            }
            if (adv == 3 and cp < 0x800) return false;
            if (adv == 4 and (cp < 0x10000 or cp > 0x10FFFF)) return false;
            if (cp >= 0xD800 and cp <= 0xDFFF) return false;
            pos.* += adv;
            continue;
        }
        if (ch == '\\') {
            pos.* += 1;
            if (pos.* >= json.len) return false;
            const esc = json[pos.*];
            if (esc == 'u') {
                if (pos.* + 4 >= json.len) return false;
                var cp: u32 = 0;
                var hi: usize = 1;
                while (hi <= 4) : (hi += 1) {
                    const hc = json[pos.* + hi];
                    const hv: u32 = if (hc >= '0' and hc <= '9') hc - '0' else if (hc >= 'a' and hc <= 'f') hc - 'a' + 10 else if (hc >= 'A' and hc <= 'F') hc - 'A' + 10 else return false;
                    cp = cp * 16 + hv;
                }
                pos.* += 5;
                if (cp >= 0xD800 and cp <= 0xDBFF) {
                    if (pos.* + 5 >= json.len or json[pos.*] != '\\' or json[pos.* + 1] != 'u') return false;
                    var lo_cp: u32 = 0;
                    var li: usize = 2;
                    while (li <= 5) : (li += 1) {
                        const hc = json[pos.* + li];
                        const hv: u32 = if (hc >= '0' and hc <= '9') hc - '0' else if (hc >= 'a' and hc <= 'f') hc - 'a' + 10 else if (hc >= 'A' and hc <= 'F') hc - 'A' + 10 else return false;
                        lo_cp = lo_cp * 16 + hv;
                    }
                    if (lo_cp < 0xDC00 or lo_cp > 0xDFFF) return false;
                    pos.* += 6;
                } else if (cp >= 0xDC00 and cp <= 0xDFFF) return false;
                continue;
            }
            if (esc != '"' and esc != '\\' and esc != '/' and esc != 'b' and esc != 'f' and esc != 'n' and esc != 'r' and esc != 't') return false;
            pos.* += 1;
            continue;
        }
        pos.* += 1;
    }
    return false;
}
fn ckNumber(json: []const u8, pos: *usize) bool {
    var i = pos.*;
    if (i < json.len and json[i] == '-') i += 1;
    if (i >= json.len) return false;
    if (json[i] == '0') {
        i += 1;
    } else if (json[i] >= '1' and json[i] <= '9') {
        while (i < json.len and json[i] >= '0' and json[i] <= '9') i += 1;
    } else return false;
    if (i < json.len and json[i] == '.') {
        i += 1;
        if (i >= json.len or json[i] < '0' or json[i] > '9') return false;
        while (i < json.len and json[i] >= '0' and json[i] <= '9') i += 1;
    }
    if (i < json.len and (json[i] == 'e' or json[i] == 'E')) {
        i += 1;
        if (i < json.len and (json[i] == '+' or json[i] == '-')) i += 1;
        if (i >= json.len or json[i] < '0' or json[i] > '9') return false;
        while (i < json.len and json[i] >= '0' and json[i] <= '9') i += 1;
    }
    pos.* = i;
    return true;
}
fn ckValue(json: []const u8, pos: *usize, depth: usize) bool {
    if (depth > 32) return false;
    ckWs(json, pos);
    if (pos.* >= json.len) return false;
    const ch = json[pos.*];
    if (ch == '"') return ckString(json, pos);
    if (ch == '{') {
        pos.* += 1;
        ckWs(json, pos);
        if (pos.* < json.len and json[pos.*] == '}') {
            pos.* += 1;
            return true;
        }
        var member_keys: [64][]const u8 = undefined;
        var member_count: usize = 0;
        while (true) {
            ckWs(json, pos);
            const key_start = pos.*;
            if (!ckString(json, pos)) return false;
            const raw_key = json[key_start + 1 .. pos.* - 1];
            for (raw_key) |kc| if (kc == '\\') return false;
            if (member_count >= member_keys.len) return false;
            for (member_keys[0..member_count]) |prev| {
                if (prev.len == raw_key.len and c.memcmp(prev.ptr, raw_key.ptr, raw_key.len) == 0) return false;
            }
            member_keys[member_count] = raw_key;
            member_count += 1;
            ckWs(json, pos);
            if (pos.* >= json.len or json[pos.*] != ':') return false;
            pos.* += 1;
            if (!ckValue(json, pos, depth + 1)) return false;
            ckWs(json, pos);
            if (pos.* >= json.len) return false;
            if (json[pos.*] == ',') {
                pos.* += 1;
                continue;
            }
            if (json[pos.*] == '}') {
                pos.* += 1;
                return true;
            }
            return false;
        }
    }
    if (ch == '[') {
        pos.* += 1;
        ckWs(json, pos);
        if (pos.* < json.len and json[pos.*] == ']') {
            pos.* += 1;
            return true;
        }
        while (true) {
            if (!ckValue(json, pos, depth + 1)) return false;
            ckWs(json, pos);
            if (pos.* >= json.len) return false;
            if (json[pos.*] == ',') {
                pos.* += 1;
                continue;
            }
            if (json[pos.*] == ']') {
                pos.* += 1;
                return true;
            }
            return false;
        }
    }
    if (ch == 't') {
        if (pos.* + 4 > json.len or c.memcmp(json.ptr + pos.*, "true", 4) != 0) return false;
        pos.* += 4;
        return true;
    }
    if (ch == 'f') {
        if (pos.* + 5 > json.len or c.memcmp(json.ptr + pos.*, "false", 5) != 0) return false;
        pos.* += 5;
        return true;
    }
    if (ch == 'n') {
        if (pos.* + 4 > json.len or c.memcmp(json.ptr + pos.*, "null", 4) != 0) return false;
        pos.* += 4;
        return true;
    }
    return ckNumber(json, pos);
}
fn clearkeyJsonStrict(json: []const u8, keys_start_out: *usize, keys_end_out: *usize) bool {
    var pos: usize = 0;
    ckWs(json, &pos);
    if (pos >= json.len or json[pos] != '{') return false;
    pos += 1;
    ckWs(json, &pos);
    if (pos < json.len and json[pos] == '}') return false;
    var keys_seen: usize = 0;
    var top_keys: [64][]const u8 = undefined;
    var top_count: usize = 0;
    while (true) {
        ckWs(json, &pos);
        const key_start = pos;
        if (!ckString(json, &pos)) return false;
        const raw_key = json[key_start + 1 .. pos - 1];
        for (raw_key) |kc| if (kc == '\\') return false;
        if (top_count >= top_keys.len) return false;
        for (top_keys[0..top_count]) |prev| {
            if (prev.len == raw_key.len and c.memcmp(prev.ptr, raw_key.ptr, raw_key.len) == 0) return false;
        }
        top_keys[top_count] = raw_key;
        top_count += 1;
        ckWs(json, &pos);
        if (pos >= json.len or json[pos] != ':') return false;
        pos += 1;
        ckWs(json, &pos);
        if (raw_key.len == 4 and c.memcmp(raw_key.ptr, "keys", 4) == 0) {
            keys_seen += 1;
            if (keys_seen > 1) return false;
            if (pos >= json.len or json[pos] != '[') return false;
            keys_start_out.* = pos;
            pos += 1;
            ckWs(json, &pos);
            if (pos < json.len and json[pos] == ']') return false;
            while (true) {
                ckWs(json, &pos);
                if (pos >= json.len or json[pos] != '{') return false;
                if (!ckValue(json, &pos, 1)) return false;
                ckWs(json, &pos);
                if (pos >= json.len) return false;
                if (json[pos] == ',') {
                    pos += 1;
                    continue;
                }
                if (json[pos] == ']') {
                    keys_end_out.* = pos;
                    pos += 1;
                    break;
                }
                return false;
            }
        } else {
            if (!ckValue(json, &pos, 1)) return false;
        }
        ckWs(json, &pos);
        if (pos >= json.len) return false;
        if (json[pos] == ',') {
            pos += 1;
            continue;
        }
        if (json[pos] == '}') {
            pos += 1;
            break;
        }
        return false;
    }
    ckWs(json, &pos);
    return pos == json.len and keys_seen == 1;
}
pub export fn if_drm_clearkey_parse(json_ptr: ?[*]const u8, json_len: usize, keys: ?[*]ClearKey, key_cap: usize, key_count: ?*usize) callconv(.c) c_int {
    if (key_count) |p| p.* = 0;
    if (json_len > 1048576) return abi.ERR_INVALID;
    const jp = json_ptr orelse return abi.ERR_INVALID;
    if (keys == null and key_cap > 0) return abi.ERR_INVALID;
    const json = jp[0..json_len];
    var keys_start: usize = 0;
    var keys_end: usize = 0;
    if (!clearkeyJsonStrict(json, &keys_start, &keys_end)) return ERR_FORMAT;
    var count: usize = 0;
    var needed: usize = 0;
    var seen_kids: [128][16]u8 = @splat(@splat(0));
    var seen_lens: [128]usize = @splat(0);
    var pos: usize = keys_start + 1;
    while (true) {
        ckWs(json, &pos);
        if (pos >= keys_end) break;
        if (json[pos] != '{') return ERR_FORMAT;
        pos += 1;
        var kid_b64: [64]u8 = undefined;
        var kid_b64_len: usize = 0;
        var k_b64: [64]u8 = undefined;
        var k_b64_len: usize = 0;
        var seen_kid = false;
        var seen_k = false;
        var seen_kty = false;
        var seen_alg = false;
        ckWs(json, &pos);
        if (pos < json.len and json[pos] == '}') {
            pos += 1;
        } else {
            while (true) {
                ckWs(json, &pos);
                const member_start = pos;
                if (!ckString(json, &pos)) return ERR_FORMAT;
                const member = json[member_start + 1 .. pos - 1];
                ckWs(json, &pos);
                if (pos >= json.len or json[pos] != ':') return ERR_FORMAT;
                pos += 1;
                ckWs(json, &pos);
                const is_kid = member.len == 3 and c.memcmp(member.ptr, "kid", 3) == 0;
                const is_k = member.len == 1 and member[0] == 'k';
                const is_kty = member.len == 3 and c.memcmp(member.ptr, "kty", 3) == 0;
                const is_alg = member.len == 3 and c.memcmp(member.ptr, "alg", 3) == 0;
                if (is_kid or is_k or is_kty or is_alg) {
                    if (pos >= json.len or json[pos] != '"') return ERR_FORMAT;
                    const value_start = pos;
                    if (!ckString(json, &pos)) return ERR_FORMAT;
                    const value = json[value_start + 1 .. pos - 1];
                    for (value) |vc| if (vc == '\\') return ERR_FORMAT;
                    if (is_kid) {
                        if (seen_kid or value.len > kid_b64.len) return ERR_FORMAT;
                        seen_kid = true;
                        _ = c.memcpy(&kid_b64, value.ptr, value.len);
                        kid_b64_len = value.len;
                    } else if (is_k) {
                        if (seen_k or value.len > k_b64.len) return ERR_FORMAT;
                        seen_k = true;
                        _ = c.memcpy(&k_b64, value.ptr, value.len);
                        k_b64_len = value.len;
                    } else if (is_kty) {
                        if (seen_kty) return ERR_FORMAT;
                        seen_kty = true;
                        if (value.len != 3 or c.memcmp(value.ptr, "oct", 3) != 0) return ERR_FORMAT;
                    } else {
                        if (seen_alg) return ERR_FORMAT;
                        seen_alg = true;
                        if (value.len != 6 or c.memcmp(value.ptr, "A128KW", 6) != 0) return ERR_FORMAT;
                    }
                } else {
                    if (!ckValue(json, &pos, 2)) return ERR_FORMAT;
                }
                ckWs(json, &pos);
                if (pos >= json.len) return ERR_FORMAT;
                if (json[pos] == ',') {
                    pos += 1;
                    continue;
                }
                if (json[pos] == '}') {
                    pos += 1;
                    break;
                }
                return ERR_FORMAT;
            }
        }
        if (!seen_kid or !seen_k or !seen_kty) return ERR_FORMAT;
        needed += 1;
        if (needed > 128) return ERR_FORMAT;
        var entry: ClearKey = .{ .kid = @splat(0), .kid_len = 0, .key = @splat(0) };
        var kid_len: usize = 0;
        if (if_drm_base64url_decode(&kid_b64, kid_b64_len, &entry.kid, 16, &kid_len) != abi.OK) return ERR_FORMAT;
        if (kid_len == 0 or kid_len > 16) return ERR_FORMAT;
        entry.kid_len = kid_len;
        var key_len: usize = 0;
        if (if_drm_base64url_decode(&k_b64, k_b64_len, &entry.key, 16, &key_len) != abi.OK) return ERR_FORMAT;
        if (key_len != 16) return ERR_FORMAT;
        var dup_i: usize = 0;
        while (dup_i + 1 < needed and dup_i < seen_kids.len) : (dup_i += 1) {
            if (seen_lens[dup_i] == entry.kid_len and c.memcmp(&seen_kids[dup_i], &entry.kid, entry.kid_len) == 0) return ERR_FORMAT;
        }
        seen_kids[needed - 1] = entry.kid;
        seen_lens[needed - 1] = entry.kid_len;
        if (count < key_cap and count < MAX_KEYS) {
            if (keys) |out_keys| out_keys[count] = entry;
            count += 1;
        }
        ckWs(json, &pos);
        if (pos >= json.len) return ERR_FORMAT;
        if (json[pos] == ',') {
            pos += 1;
            continue;
        }
        if (pos == keys_end and json[pos] == ']') break;
        return ERR_FORMAT;
    }
    if (needed == 0) return ERR_FORMAT;
    if (key_count) |p| p.* = needed;
    if (needed > key_cap or needed > MAX_KEYS) return ERR_BUFFER;
    return abi.OK;
}

pub const Pssh = extern struct {
    system_id: [16]u8,
    kids: [MAX_KEYS][16]u8,
    kid_count: usize,
    data_offset: usize,
    data_len: usize,
    version: u32,
};

pub export fn if_drm_pssh_parse(box_ptr: ?[*]const u8, box_len: usize, out: ?*Pssh) callconv(.c) c_int {
    const box = box_ptr orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (box_len < 32) return ERR_FORMAT;
    var size: u64 = get32be(box);
    var header: usize = 8;
    if (size == 1) {
        if (box_len < 40) return ERR_FORMAT;
        size = get64be(box + 8);
        header = 16;
    } else if (size == 0) {
        size = box_len;
    }
    if (size > box_len or size < header + 24) return ERR_FORMAT;
    if (c.memcmp(box + 4, "pssh", 4) != 0) return ERR_FORMAT;
    const version: u32 = box[header];
    _ = c.memset(o, 0, @sizeOf(Pssh));
    o.version = version;
    _ = c.memcpy(&o.system_id, box + header + 4, 16);
    var pos: usize = header + 20;
    if (version == 1) {
        if (pos + 4 > size) return ERR_FORMAT;
        const kid_count = get32be(box + pos);
        pos += 4;
        if (kid_count > MAX_KEYS) return ERR_FORMAT;
        if (pos + @as(usize, kid_count) * 16 > size) return ERR_FORMAT;
        var i: usize = 0;
        while (i < kid_count) : (i += 1) {
            _ = c.memcpy(&o.kids[i], box + pos + i * 16, 16);
        }
        o.kid_count = kid_count;
        pos += @as(usize, kid_count) * 16;
    } else if (version != 0) {
        return ERR_FORMAT;
    }
    if (pos + 4 > size) return ERR_FORMAT;
    const data_len = get32be(box + pos);
    pos += 4;
    if (data_len != size - pos) return ERR_FORMAT;
    o.data_offset = pos;
    o.data_len = data_len;
    return abi.OK;
}

fn addKidUnique(kids: [*][16]u8, kid_lens: ?[*]usize, cap: usize, count: *usize, kid: [*]const u8, kid_len: usize) c_int {
    var i: usize = 0;
    while (i < count.*) : (i += 1) {
        const existing_len: usize = if (kid_lens) |lens| lens[i] else 16;
        if (existing_len == kid_len and c.memcmp(&kids[i], kid, kid_len) == 0) return abi.OK;
    }
    if (count.* >= cap) return ERR_BUFFER;
    _ = c.memset(&kids[count.*], 0, 16);
    _ = c.memcpy(&kids[count.*], kid, kid_len);
    if (kid_lens) |lens| lens[count.*] = kid_len;
    count.* += 1;
    return abi.OK;
}

fn scanKeyIdsJson(json: []const u8, kids: [*][16]u8, kid_lens: ?[*]usize, cap: usize, count: *usize) c_int {
    var pos: usize = 0;
    ckWs(json, &pos);
    if (pos >= json.len or json[pos] != '{') return ERR_FORMAT;
    pos += 1;
    var seen_kids = false;
    var member_keys: [64][]const u8 = undefined;
    var member_count: usize = 0;
    ckWs(json, &pos);
    if (pos < json.len and json[pos] == '}') {
        pos += 1;
        ckWs(json, &pos);
        return if (pos == json.len) abi.OK else ERR_FORMAT;
    }
    while (true) {
        ckWs(json, &pos);
        const member_start = pos;
        if (!ckString(json, &pos)) return ERR_FORMAT;
        const member = json[member_start + 1 .. pos - 1];
        for (member) |mc| if (mc == '\\') return ERR_FORMAT;
        if (member_count >= member_keys.len) return ERR_FORMAT;
        for (member_keys[0..member_count]) |prev| {
            if (prev.len == member.len and c.memcmp(prev.ptr, member.ptr, member.len) == 0) return ERR_FORMAT;
        }
        member_keys[member_count] = member;
        member_count += 1;
        ckWs(json, &pos);
        if (pos >= json.len or json[pos] != ':') return ERR_FORMAT;
        pos += 1;
        ckWs(json, &pos);
        if (member.len == 4 and c.memcmp(member.ptr, "kids", 4) == 0) {
            if (seen_kids) return ERR_FORMAT;
            seen_kids = true;
            if (pos >= json.len or json[pos] != '[') return ERR_FORMAT;
            pos += 1;
            ckWs(json, &pos);
            if (pos < json.len and json[pos] == ']') {
                pos += 1;
            } else {
                while (true) {
                    ckWs(json, &pos);
                    if (pos >= json.len or json[pos] != '"') return ERR_FORMAT;
                    const value_start = pos;
                    if (!ckString(json, &pos)) return ERR_FORMAT;
                    const value = json[value_start + 1 .. pos - 1];
                    if (value.len == 0 or value.len > 64) return ERR_FORMAT;
                    for (value) |vc| if (vc == '\\') return ERR_FORMAT;
                    var kid: [16]u8 = @splat(0);
                    var kid_len: usize = 0;
                    if (if_drm_base64url_decode(value.ptr, value.len, &kid, 16, &kid_len) != abi.OK) return ERR_FORMAT;
                    if (kid_len == 0) return ERR_FORMAT;
                    const rc = addKidUnique(kids, kid_lens, cap, count, &kid, kid_len);
                    if (rc != abi.OK) return rc;
                    ckWs(json, &pos);
                    if (pos >= json.len) return ERR_FORMAT;
                    if (json[pos] == ',') {
                        pos += 1;
                        continue;
                    }
                    if (json[pos] == ']') {
                        pos += 1;
                        break;
                    }
                    return ERR_FORMAT;
                }
            }
        } else {
            if (!ckValue(json, &pos, 1)) return ERR_FORMAT;
        }
        ckWs(json, &pos);
        if (pos >= json.len) return ERR_FORMAT;
        if (json[pos] == ',') {
            pos += 1;
            continue;
        }
        if (json[pos] == '}') {
            pos += 1;
            break;
        }
        return ERR_FORMAT;
    }
    ckWs(json, &pos);
    return if (pos == json.len) abi.OK else ERR_FORMAT;
}

fn readVarint(data: []const u8, pos: *usize) ?u64 {
    var value: u64 = 0;
    var shift: u6 = 0;
    var bytes: usize = 0;
    while (pos.* < data.len) {
        const byte = data[pos.*];
        pos.* += 1;
        bytes += 1;
        if (bytes == 10 and (byte & 0x7e) != 0) return null;
        value |= @as(u64, byte & 0x7f) << shift;
        if ((byte & 0x80) == 0) {
            if (bytes > 1 and byte == 0) return null;
            return value;
        }
        if (bytes >= 10) return null;
        shift += 7;
    }
    return null;
}

fn extractWidevineKids(data: []const u8, kids: [*][16]u8, cap: usize, count: *usize) c_int {
    var pos: usize = 0;
    while (pos < data.len) {
        const tag = readVarint(data, &pos) orelse return ERR_FORMAT;
        const field = tag >> 3;
        if (field == 0) return ERR_FORMAT;
        const wire = tag & 7;
        switch (wire) {
            0 => {
                _ = readVarint(data, &pos) orelse return ERR_FORMAT;
            },
            1 => {
                if (pos + 8 > data.len) return ERR_FORMAT;
                pos += 8;
            },
            2 => {
                const len64 = readVarint(data, &pos) orelse return ERR_FORMAT;
                if (len64 > data.len - pos) return ERR_FORMAT;
                const len: usize = @intCast(len64);
                if (field == 2 and len == 16) {
                    const rc = addKidUnique(kids, null, cap, count, data.ptr + pos, 16);
                    if (rc != abi.OK) return rc;
                }
                pos += len;
            },
            5 => {
                if (pos + 4 > data.len) return ERR_FORMAT;
                pos += 4;
            },
            else => return ERR_FORMAT,
        }
    }
    return abi.OK;
}

fn guidSwapKid(in: *const [16]u8, out: *[16]u8) void {
    out[0] = in[3];
    out[1] = in[2];
    out[2] = in[1];
    out[3] = in[0];
    out[4] = in[5];
    out[5] = in[4];
    out[6] = in[7];
    out[7] = in[6];
    _ = c.memcpy(out[8..16].ptr, in[8..16].ptr, 8);
}

fn extractPlayReadyXmlKids(xml: []const u8, kids: [*][16]u8, cap: usize, count: *usize) c_int {
    var pos: usize = 0;
    while (findSub(xml, "<KID", pos)) |kid_pos| {
        if (kid_pos + 4 < xml.len) {
            const next = xml[kid_pos + 4];
            if (next != '>' and next != ' ' and next != '\t' and next != '\r' and next != '\n' and next != '/') {
                pos = kid_pos + 4;
                continue;
            }
        }
        var tag_end = kid_pos;
        while (tag_end < xml.len and xml[tag_end] != '>') : (tag_end += 1) {}
        if (tag_end >= xml.len) return ERR_FORMAT;
        var value: []const u8 = "";
        const value_rel = findSub(xml[kid_pos..tag_end], "VALUE=\"", 0) orelse findSub(xml[kid_pos..tag_end], "VALUE='", 0);
        if (value_rel) |rel| {
            const quote = xml[kid_pos + rel + 6];
            const start = kid_pos + rel + 7;
            var end = start;
            while (end < tag_end and xml[end] != quote) : (end += 1) {}
            if (end >= tag_end) return ERR_FORMAT;
            value = xml[start..end];
        } else {
            const start = tag_end + 1;
            var end = start;
            while (end < xml.len and xml[end] != '<') : (end += 1) {}
            if (end >= xml.len) return ERR_FORMAT;
            value = xml[start..end];
        }
        var trimmed = value;
        while (trimmed.len > 0 and (trimmed[0] == ' ' or trimmed[0] == '\t' or trimmed[0] == '\r' or trimmed[0] == '\n')) trimmed = trimmed[1..];
        while (trimmed.len > 0 and (trimmed[trimmed.len - 1] == ' ' or trimmed[trimmed.len - 1] == '\t' or trimmed[trimmed.len - 1] == '\r' or trimmed[trimmed.len - 1] == '\n')) trimmed = trimmed[0 .. trimmed.len - 1];
        if (trimmed.len > 0) {
            var raw: [16]u8 = undefined;
            var raw_len: usize = 0;
            if (if_drm_base64url_decode(trimmed.ptr, trimmed.len, &raw, 16, &raw_len) != abi.OK) return ERR_FORMAT;
            if (raw_len != 16) return ERR_FORMAT;
            var kid: [16]u8 = undefined;
            guidSwapKid(&raw, &kid);
            const rc = addKidUnique(kids, null, cap, count, &kid, 16);
            if (rc != abi.OK) return rc;
        }
        pos = tag_end + 1;
    }
    return abi.OK;
}

fn extractPlayReadyKids(data: []const u8, kids: [*][16]u8, cap: usize, count: *usize) c_int {
    if (data.len >= 6) {
        const total = (@as(usize, data[0])) | (@as(usize, data[1]) << 8) | (@as(usize, data[2]) << 16) | (@as(usize, data[3]) << 24);
        const records = (@as(usize, data[4])) | (@as(usize, data[5]) << 8);
        if (total == data.len and records > 0 and records <= 64) {
            var pos: usize = 6;
            var r: usize = 0;
            while (r < records) : (r += 1) {
                if (pos + 4 > data.len) return ERR_FORMAT;
                const record_type = (@as(usize, data[pos])) | (@as(usize, data[pos + 1]) << 8);
                const record_len = (@as(usize, data[pos + 2])) | (@as(usize, data[pos + 3]) << 8);
                pos += 4;
                if (pos + record_len > data.len) return ERR_FORMAT;
                if (record_type == 1) {
                    const xml16 = data[pos .. pos + record_len];
                    var xml_buf: [8192]u8 = undefined;
                    if (xml16.len / 2 > xml_buf.len) return ERR_BUFFER;
                    var i: usize = 0;
                    var n: usize = 0;
                    while (i + 1 < xml16.len) : (i += 2) {
                        xml_buf[n] = if (xml16[i + 1] == 0) xml16[i] else '?';
                        n += 1;
                    }
                    const rc = extractPlayReadyXmlKids(xml_buf[0..n], kids, cap, count);
                    if (rc != abi.OK) return rc;
                }
                pos += record_len;
            }
            return abi.OK;
        }
    }
    if (data.len >= 2 and data[0] == '<' and data[1] == 0) {
        var xml_buf: [8192]u8 = undefined;
        if (data.len / 2 > xml_buf.len) return ERR_BUFFER;
        var i: usize = 0;
        var n: usize = 0;
        while (i + 1 < data.len) : (i += 2) {
            xml_buf[n] = if (data[i + 1] == 0) data[i] else '?';
            n += 1;
        }
        return extractPlayReadyXmlKids(xml_buf[0..n], kids, cap, count);
    }
    if (data.len > 0 and data[0] == '<') return extractPlayReadyXmlKids(data, kids, cap, count);
    return abi.OK;
}

pub export fn if_drm_pssh_extract_kids(box_ptr: ?[*]const u8, box_len: usize, kids: ?[*][16]u8, kid_cap: usize, kid_count: ?*usize) callconv(.c) c_int {
    const box = box_ptr orelse return abi.ERR_INVALID;
    const out_kids = kids orelse return abi.ERR_INVALID;
    var pssh: Pssh = undefined;
    const rc = if_drm_pssh_parse(box, box_len, &pssh);
    if (rc != abi.OK) return rc;
    var count: usize = 0;
    if (pssh.version == 1) {
        var i: usize = 0;
        while (i < pssh.kid_count) : (i += 1) {
            const arc = addKidUnique(out_kids, null, kid_cap, &count, &pssh.kids[i], 16);
            if (arc != abi.OK) return arc;
        }
    } else {
        const data = box[pssh.data_offset .. pssh.data_offset + pssh.data_len];
        const ks = if_drm_key_system_find_by_system_id(&pssh.system_id);
        if (ks) |found| {
            const name = found.key_system.?;
            if (eqSliceZ("com.widevine.alpha", name)) {
                const erc = extractWidevineKids(data, out_kids, kid_cap, &count);
                if (erc != abi.OK) return erc;
            } else if (eqSliceZ("com.microsoft.playready", name)) {
                const erc = extractPlayReadyKids(data, out_kids, kid_cap, &count);
                if (erc != abi.OK) return erc;
            } else if (eqSliceZ("org.w3.clearkey", name)) {
                const erc = scanKeyIdsJson(data, out_kids, null, kid_cap, &count);
                if (erc != abi.OK) return erc;
            } else if (eqSliceZ("app.kyrokageame.illca.drm", name) or eqSliceZ("app.kyrokageame.baccus.drm", name)) {
                if (data.len > 0 and data.len % 16 == 0) {
                    var i: usize = 0;
                    while (i < data.len / 16) : (i += 1) {
                        const arc = addKidUnique(out_kids, null, kid_cap, &count, data.ptr + i * 16, 16);
                        if (arc != abi.OK) return arc;
                    }
                }
            }
        }
    }
    if (kid_count) |p| p.* = count;
    return abi.OK;
}

fn initDataKidsInternal(ks: ?*const KeySystem, init_data_type: c_int, init_data: [*]const u8, init_len: usize, kids: [*][16]u8, kid_lens: ?[*]usize, cap: usize, count: *usize, matched: *bool) c_int {
    count.* = 0;
    matched.* = false;
    switch (init_data_type) {
        0 => {
            var pos: usize = 0;
            var boxes: usize = 0;
            while (pos + 8 <= init_len) {
                var size: u64 = get32be(init_data + pos);
                if (size == 1) {
                    if (pos + 16 > init_len) return ERR_FORMAT;
                    size = get64be(init_data + pos + 8);
                } else if (size == 0) {
                    size = init_len - pos;
                }
                if (size < 8 or size > init_len - pos) return ERR_FORMAT;
                if (c.memcmp(init_data + pos + 4, "pssh", 4) == 0) {
                    boxes += 1;
                    var pssh: Pssh = undefined;
                    if (if_drm_pssh_parse(init_data + pos, @intCast(size), &pssh) != abi.OK) return ERR_FORMAT;
                    const is_match = if (ks) |found| c.memcmp(&pssh.system_id, &found.system_id, 16) == 0 else true;
                    if (is_match) {
                        matched.* = true;
                        var box_kids: [MAX_KEYS][16]u8 = undefined;
                        var box_count: usize = 0;
                        const erc = if_drm_pssh_extract_kids(init_data + pos, @intCast(size), &box_kids, MAX_KEYS, &box_count);
                        if (erc != abi.OK) return erc;
                        var i: usize = 0;
                        while (i < box_count) : (i += 1) {
                            const arc = addKidUnique(kids, kid_lens, cap, count, &box_kids[i], 16);
                            if (arc != abi.OK) return arc;
                        }
                    }
                }
                pos += @intCast(size);
            }
            if (boxes == 0) return ERR_FORMAT;
            if (pos != init_len) return ERR_FORMAT;
        },
        1 => {
            matched.* = true;
            const rc = scanKeyIdsJson(init_data[0..init_len], kids, kid_lens, cap, count);
            if (rc != abi.OK) return rc;
            if (count.* == 0) return ERR_FORMAT;
        },
        2 => {
            if (init_len == 0 or init_len > 16) return ERR_FORMAT;
            matched.* = true;
            return addKidUnique(kids, kid_lens, cap, count, init_data, init_len);
        },
        else => return abi.ERR_UNSUPPORTED,
    }
    return abi.OK;
}

pub export fn if_drm_init_data_kids(key_system: ?[*:0]const u8, init_data_type: c_int, init_data: ?[*]const u8, init_data_len: usize, kids: ?[*][16]u8, kid_lens: ?[*]usize, kid_cap: usize, kid_count: ?*usize) callconv(.c) c_int {
    const init = init_data orelse return abi.ERR_INVALID;
    const out_kids = kids orelse return abi.ERR_INVALID;
    var ks: ?*const KeySystem = null;
    if (key_system) |name| {
        ks = if_drm_key_system_find(name) orelse return abi.ERR_NOT_FOUND;
    }
    var count: usize = 0;
    var matched = false;
    const rc = initDataKidsInternal(ks, init_data_type, init, init_data_len, out_kids, kid_lens, kid_cap, &count, &matched);
    if (kid_count) |p| p.* = count;
    return rc;
}

pub const Host = extern struct {
    ctx: ?*anyopaque,
    on_session_message: ?*const fn (?*anyopaque, [*:0]const u8, c_int, [*]const u8, usize) callconv(.c) void,
    on_keys_change: ?*const fn (?*anyopaque, [*:0]const u8, [*]const u8, usize, c_int) callconv(.c) void,
    on_expiration_change: ?*const fn (?*anyopaque, [*:0]const u8, u64) callconv(.c) void,
};

const KeyEntry = struct {
    kid: [16]u8 = @splat(0),
    kid_len: usize = 0,
    key: [16]u8 = @splat(0),
    expires: u64 = 0,
    not_before: u64 = 0,
    status: c_int = 5,
    scheme: u32 = 0,
    policy_flags: u32 = 0,
    max_width: u32 = 0,
    max_height: u32 = 0,
    has_key: bool = false,
};

fn effectiveKeyStatus(core: *const Core, entry: *const KeyEntry) c_int {
    if (entry.status == 6) return 6;
    if (!entry.has_key) return 5;
    if (core.now == 0 and (entry.not_before != 0 or entry.expires != 0)) return if (entry.expires != 0 and entry.not_before == 0) 2 else 5;
    if (entry.not_before != 0 and core.now < entry.not_before) return 5;
    if (entry.expires != 0 and core.now >= entry.expires) return 2;
    if ((entry.policy_flags & POLICY_HDCP_REQUIRED) != 0 and core.verify.hdcp_active == 0) return 3;
    if ((entry.policy_flags & POLICY_OUTPUT_PROTECTION) != 0 and core.verify.output_protected == 0) return 3;
    if (entry.max_width != 0 and core.verify.width > entry.max_width) return 4;
    if (entry.max_height != 0 and core.verify.height > entry.max_height) return 4;
    return 0;
}

fn earliestExpiry(session: *const Session) u64 {
    var earliest: u64 = 0;
    var k: usize = 0;
    while (k < session.key_count) : (k += 1) {
        if (!session.keys[k].has_key) continue;
        const e = session.keys[k].expires;
        if (e != 0 and (earliest == 0 or e < earliest)) earliest = e;
    }
    return earliest;
}

const Session = struct {
    active: bool = false,
    id: [24]u8 = @splat(0),
    session_type: u32 = 0,
    keys: [MAX_KEYS]KeyEntry = @splat(KeyEntry{}),
    key_count: usize = 0,
    licenses: [MAX_KEYS][MAX_LICENSE_LEN]u8 = @splat(@splat(0)),
    license_lens: [MAX_KEYS]usize = @splat(0),
    license_count: usize = 0,
    created: u64 = 0,
    first_use: u64 = 0,
    last_use: u64 = 0,
    decrypt_count: u64 = 0,
    decrypt_bytes: u64 = 0,
};

pub const Core = struct {
    ks: *const KeySystem,
    host: Host,
    has_host: bool,
    device: ?*Device,
    now: u64,
    verify: VerifyOptions,
    sessions: [MAX_SESSIONS]Session,
    next_id: u32,
    storage: Storage,
    has_storage: bool,
    issuers: [MAX_ISSUERS]IssuerKey,
    issuer_count: usize,
    min_key_epoch: u32,
    issuers_v3: [MAX_ISSUERS_V3]IssuerKeyV3,
    issuer_v3_count: usize,
    trust_generation: u64,
    trust_issued_at: u64,
    trust_expires: u64,
    root_sig_alg: c_int,
    root_generation: u64,
    root_not_before: u64,
    root_expires: u64,
    root_public_key_len: usize,
    root_public_key: [MAX_ISSUER_PUBKEY_LEN]u8,
    prev_root_sig_alg: c_int,
    prev_root_expires: u64,
    prev_root_public_key_len: usize,
    prev_root_public_key: [MAX_ISSUER_PUBKEY_LEN]u8,
    trust_revoked_license_ids: [MAX_REVOKED_IDS][16]u8,
    trust_revoked_license_count: usize,
    trust_revoked_kids: [MAX_REVOKED_IDS][16]u8,
    trust_revoked_kid_count: usize,
};

pub const CreateOptions = extern struct {
    extra_kids: ?[*]const [16]u8,
    extra_kid_lens: ?[*]const usize,
    extra_kid_count: usize,
};

pub const KeyStatusEntry = extern struct {
    kid: [16]u8,
    kid_len: usize,
    status: c_int,
    expires: u64,
};

pub const SessionUsage = extern struct {
    created: u64,
    first_use: u64,
    last_use: u64,
    decrypt_count: u64,
    decrypt_bytes: u64,
};

fn isPersistentType(session_type: u32) bool {
    return (session_type & (SESSION_PERSISTENT_LICENSE | SESSION_PERSISTENT_USAGE_RECORD)) != 0;
}

pub export fn if_drm_core_new(key_system: ?[*:0]const u8, host: ?*const Host, device: ?*Device, now: u64) callconv(.c) ?*Core {
    const ks = if_drm_key_system_find(key_system) orelse return null;
    if ((ks.caps & CAP_DECRYPT_IN_CORE) == 0) return null;
    const core = abi.create(Core) orelse return null;
    core.ks = ks;
    core.has_host = host != null;
    if (host) |h| core.host = h.*;
    core.device = device;
    core.now = now;
    core.next_id = 1;
    return core;
}

pub export fn if_drm_core_destroy(core: ?*Core) callconv(.c) void {
    const co = core orelse return;
    crypto.secureZero(@ptrCast(co), @sizeOf(Core));
    abi.destroy(co);
}

pub export fn if_drm_core_set_time(core: ?*Core, now: u64) callconv(.c) void {
    const co = core orelse return;
    if (now > co.now) co.now = now;
}

pub export fn if_drm_core_set_verify_options(core: ?*Core, options: ?*const VerifyOptions) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const opts = options orelse return abi.ERR_INVALID;
    if (opts.revoked_license_count > 0 and opts.revoked_license_ids == null) return abi.ERR_INVALID;
    if (opts.revoked_kid_count > 0 and opts.revoked_kids == null) return abi.ERR_INVALID;
    co.verify = opts.*;
    return abi.OK;
}

pub export fn if_drm_core_set_issuers(core: ?*Core, issuers: ?[*]const IssuerKey, issuer_count: usize, min_key_epoch: u32) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    if (issuer_count > MAX_ISSUERS) return ERR_BUFFER;
    if (issuer_count > 0 and issuers == null) return abi.ERR_INVALID;
    _ = c.memset(&co.issuers, 0, @sizeOf(@TypeOf(co.issuers)));
    if (issuers) |list| {
        var i: usize = 0;
        while (i < issuer_count) : (i += 1) co.issuers[i] = list[i];
    }
    co.issuer_count = issuer_count;
    co.min_key_epoch = min_key_epoch;
    return abi.OK;
}

pub export fn if_drm_core_set_issuers_v3(core: ?*Core, issuers: ?[*]const IssuerKeyV3, issuer_count: usize, min_key_epoch: u32) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    if (issuer_count > MAX_ISSUERS_V3) return ERR_BUFFER;
    if (issuer_count > 0 and issuers == null) return abi.ERR_INVALID;
    if (issuers) |list| {
        var i: usize = 0;
        while (i < issuer_count) : (i += 1) {
            if (!validIssuerEntryV3(&list[i])) return abi.ERR_INVALID;
        }
    }
    _ = c.memset(&co.issuers_v3, 0, @sizeOf(@TypeOf(co.issuers_v3)));
    if (issuers) |list| {
        var i: usize = 0;
        while (i < issuer_count) : (i += 1) co.issuers_v3[i] = list[i];
    }
    co.issuer_v3_count = issuer_count;
    co.min_key_epoch = min_key_epoch;
    return abi.OK;
}

pub export fn if_drm_core_trust_generation(core: ?*const Core) callconv(.c) u64 {
    const co = core orelse return 0;
    return co.trust_generation;
}

pub export fn if_drm_core_apply_trust_list(core: ?*Core, root_sig_alg: c_int, root_public_key: ?[*]const u8, root_public_key_len: usize, blob: ?[*]const u8, blob_len: usize, now: u64, min_generation: u64, info_out: ?*TrustListInfo) callconv(.c) c_int {
    if (now == 0) return abi.ERR_INVALID;
    const co = core orelse return abi.ERR_INVALID;
    const effective_min = @max(min_generation, co.trust_generation);
    var info: TrustListInfo = undefined;
    var issuers: [MAX_ISSUERS_V3]IssuerKeyV3 = undefined;
    var issuer_count: usize = 0;
    var revoked_licenses: [MAX_REVOKED_IDS][16]u8 = undefined;
    var revoked_license_count: usize = 0;
    var revoked_kids: [MAX_REVOKED_IDS][16]u8 = undefined;
    var revoked_kid_count: usize = 0;
    const rc = if_drm_trust_list_verify(root_sig_alg, root_public_key, root_public_key_len, blob, blob_len, now, effective_min, &info, &issuers, MAX_ISSUERS_V3, &issuer_count, &revoked_licenses, MAX_REVOKED_IDS, &revoked_license_count, &revoked_kids, MAX_REVOKED_IDS, &revoked_kid_count);
    if (rc != abi.OK) return rc;
    _ = c.memset(&co.issuers_v3, 0, @sizeOf(@TypeOf(co.issuers_v3)));
    var i: usize = 0;
    while (i < issuer_count) : (i += 1) co.issuers_v3[i] = issuers[i];
    co.issuer_v3_count = issuer_count;
    co.min_key_epoch = info.min_key_epoch;
    _ = c.memset(&co.trust_revoked_license_ids, 0, @sizeOf(@TypeOf(co.trust_revoked_license_ids)));
    i = 0;
    while (i < revoked_license_count) : (i += 1) co.trust_revoked_license_ids[i] = revoked_licenses[i];
    co.trust_revoked_license_count = revoked_license_count;
    _ = c.memset(&co.trust_revoked_kids, 0, @sizeOf(@TypeOf(co.trust_revoked_kids)));
    i = 0;
    while (i < revoked_kid_count) : (i += 1) co.trust_revoked_kids[i] = revoked_kids[i];
    co.trust_revoked_kid_count = revoked_kid_count;
    co.trust_generation = info.generation;
    co.trust_issued_at = info.issued_at;
    co.trust_expires = info.expires;
    if (info_out) |p| p.* = info;
    return abi.OK;
}

pub export fn if_drm_core_pin_root(core: ?*Core, root_sig_alg: c_int, root_public_key: ?[*]const u8, root_public_key_len: usize, root_generation: u64, root_not_before: u64, root_expires: u64) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const pubkey = root_public_key orelse return abi.ERR_INVALID;
    if (!validIssuerPublicKey(root_sig_alg, pubkey, root_public_key_len)) return abi.ERR_INVALID;
    if (root_expires != 0 and root_expires <= root_not_before) return abi.ERR_INVALID;
    if (co.root_sig_alg != 0) {
        if (!sameRootKey(co.root_sig_alg, &co.root_public_key, co.root_public_key_len, root_sig_alg, pubkey, root_public_key_len)) return ERR_SIGNATURE;
        if (root_generation < co.root_generation) return ERR_REVOKED;
    }
    co.root_sig_alg = root_sig_alg;
    co.root_generation = root_generation;
    co.root_not_before = root_not_before;
    co.root_expires = root_expires;
    co.root_public_key_len = root_public_key_len;
    _ = c.memset(&co.root_public_key, 0, co.root_public_key.len);
    _ = c.memcpy(&co.root_public_key, pubkey, root_public_key_len);
    return abi.OK;
}

pub export fn if_drm_core_root_info(core: ?*const Core, info_out: ?*RootPinInfo) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const o = info_out orelse return abi.ERR_INVALID;
    _ = c.memset(o, 0, @sizeOf(RootPinInfo));
    if (co.root_sig_alg != 0) {
        o.present = 1;
        o.sig_alg = co.root_sig_alg;
        o.generation = co.root_generation;
        o.not_before = co.root_not_before;
        o.expires = co.root_expires;
        o.public_key_len = co.root_public_key_len;
        _ = c.memcpy(&o.public_key, &co.root_public_key, co.root_public_key_len);
    }
    if (co.prev_root_sig_alg != 0) {
        o.prev_present = 1;
        o.prev_sig_alg = co.prev_root_sig_alg;
        o.prev_expires = co.prev_root_expires;
        o.prev_public_key_len = co.prev_root_public_key_len;
        _ = c.memcpy(&o.prev_public_key, &co.prev_root_public_key, co.prev_root_public_key_len);
    }
    return abi.OK;
}

pub export fn if_drm_core_apply_root_rotation(core: ?*Core, blob: ?[*]const u8, blob_len: usize, now: u64, info_out: ?*RootRotationInfo) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    if (co.root_sig_alg == 0) return abi.ERR_INVALID;
    var info: RootRotationInfo = undefined;
    const rc = if_drm_root_rotation_verify(co.root_sig_alg, &co.root_public_key, co.root_public_key_len, blob, blob_len, now, co.root_generation, &info);
    if (rc != abi.OK) return rc;
    co.prev_root_sig_alg = co.root_sig_alg;
    co.prev_root_expires = info.old_root_expires;
    co.prev_root_public_key_len = co.root_public_key_len;
    _ = c.memset(&co.prev_root_public_key, 0, co.prev_root_public_key.len);
    _ = c.memcpy(&co.prev_root_public_key, &co.root_public_key, co.root_public_key_len);
    co.root_sig_alg = info.new_sig_alg;
    co.root_generation = info.generation;
    co.root_not_before = info.new_root_not_before;
    co.root_expires = info.new_root_expires;
    co.root_public_key_len = info.new_public_key_len;
    _ = c.memset(&co.root_public_key, 0, co.root_public_key.len);
    _ = c.memcpy(&co.root_public_key, &info.new_public_key, info.new_public_key_len);
    if (info_out) |p| p.* = info;
    return abi.OK;
}

pub export fn if_drm_core_apply_trust_list_pinned(core: ?*Core, blob: ?[*]const u8, blob_len: usize, now: u64, min_generation: u64, info_out: ?*TrustListInfo) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    if (co.root_sig_alg == 0) return abi.ERR_INVALID;
    if (now == 0) return abi.ERR_INVALID;
    const current_usable = now >= co.root_not_before and (co.root_expires == 0 or now < co.root_expires);
    const prev_usable = co.prev_root_sig_alg != 0 and now < co.prev_root_expires;
    if (current_usable) {
        const rc = if_drm_core_apply_trust_list(co, co.root_sig_alg, &co.root_public_key, co.root_public_key_len, blob, blob_len, now, min_generation, info_out);
        if (rc == abi.OK or rc != ERR_SIGNATURE) return rc;
        if (!prev_usable) return rc;
    } else if (!prev_usable) {
        if (now < co.root_not_before) return ERR_NOT_YET_VALID;
        return ERR_EXPIRED;
    }
    return if_drm_core_apply_trust_list(co, co.prev_root_sig_alg, &co.prev_root_public_key, co.prev_root_public_key_len, blob, blob_len, now, min_generation, info_out);
}

fn trustStateFromCore(co: *const Core, state: *TrustState) void {
    _ = c.memset(state, 0, @sizeOf(TrustState));
    state.trust_generation = co.trust_generation;
    state.trust_issued_at = co.trust_issued_at;
    state.trust_expires = co.trust_expires;
    state.min_key_epoch = co.min_key_epoch;
    state.root_generation = co.root_generation;
    state.root_sig_alg = co.root_sig_alg;
    state.root_not_before = co.root_not_before;
    state.root_expires = co.root_expires;
    state.root_public_key_len = co.root_public_key_len;
    if (co.root_public_key_len > 0) _ = c.memcpy(&state.root_public_key, &co.root_public_key, co.root_public_key_len);
    state.prev_root_sig_alg = co.prev_root_sig_alg;
    state.prev_root_expires = co.prev_root_expires;
    state.prev_root_public_key_len = co.prev_root_public_key_len;
    if (co.prev_root_public_key_len > 0) _ = c.memcpy(&state.prev_root_public_key, &co.prev_root_public_key, co.prev_root_public_key_len);
    state.issuer_count = co.issuer_v3_count;
    var i: usize = 0;
    while (i < co.issuer_v3_count) : (i += 1) state.issuers[i] = co.issuers_v3[i];
    state.revoked_license_count = co.trust_revoked_license_count;
    i = 0;
    while (i < co.trust_revoked_license_count) : (i += 1) state.revoked_license_ids[i] = co.trust_revoked_license_ids[i];
    state.revoked_kid_count = co.trust_revoked_kid_count;
    i = 0;
    while (i < co.trust_revoked_kid_count) : (i += 1) state.revoked_kids[i] = co.trust_revoked_kids[i];
}

pub export fn if_drm_core_export_trust_state(core: ?*Core, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const device = co.device orelse return ERR_DEVICE;
    if (device.sign == null) return ERR_DEVICE;
    var state: TrustState = undefined;
    trustStateFromCore(co, &state);
    return buildTrustStateBlob(&state, null, device, o, out_cap, out_len);
}

pub export fn if_drm_core_import_trust_state(core: ?*Core, blob: ?[*]const u8, blob_len: usize, now: u64, info_out: ?*TrustStateInfo) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const data = blob orelse return abi.ERR_INVALID;
    const device = co.device orelse return ERR_DEVICE;
    if (device.verify_signature == null) return ERR_DEVICE;
    var state: TrustState = undefined;
    const rc = parseTrustStateBlob(data, blob_len, null, device, co.trust_generation, co.root_generation, &state);
    if (rc != abi.OK) return rc;
    if (state.root_sig_alg != 0 and co.root_sig_alg != 0 and state.root_generation == co.root_generation) {
        if (!sameRootKey(co.root_sig_alg, &co.root_public_key, co.root_public_key_len, state.root_sig_alg, &state.root_public_key, state.root_public_key_len)) return ERR_SIGNATURE;
    }
    _ = c.memset(&co.issuers_v3, 0, @sizeOf(@TypeOf(co.issuers_v3)));
    var i: usize = 0;
    while (i < state.issuer_count) : (i += 1) co.issuers_v3[i] = state.issuers[i];
    co.issuer_v3_count = state.issuer_count;
    co.min_key_epoch = state.min_key_epoch;
    _ = c.memset(&co.trust_revoked_license_ids, 0, @sizeOf(@TypeOf(co.trust_revoked_license_ids)));
    i = 0;
    while (i < state.revoked_license_count) : (i += 1) co.trust_revoked_license_ids[i] = state.revoked_license_ids[i];
    co.trust_revoked_license_count = state.revoked_license_count;
    _ = c.memset(&co.trust_revoked_kids, 0, @sizeOf(@TypeOf(co.trust_revoked_kids)));
    i = 0;
    while (i < state.revoked_kid_count) : (i += 1) co.trust_revoked_kids[i] = state.revoked_kids[i];
    co.trust_revoked_kid_count = state.revoked_kid_count;
    co.trust_generation = state.trust_generation;
    co.trust_issued_at = state.trust_issued_at;
    co.trust_expires = state.trust_expires;
    if (state.root_sig_alg != 0) {
        co.root_sig_alg = state.root_sig_alg;
        co.root_generation = state.root_generation;
        co.root_not_before = state.root_not_before;
        co.root_expires = state.root_expires;
        co.root_public_key_len = state.root_public_key_len;
        _ = c.memset(&co.root_public_key, 0, co.root_public_key.len);
        _ = c.memcpy(&co.root_public_key, &state.root_public_key, state.root_public_key_len);
        if (state.prev_root_sig_alg != 0 and (now == 0 or now < state.prev_root_expires)) {
            co.prev_root_sig_alg = state.prev_root_sig_alg;
            co.prev_root_expires = state.prev_root_expires;
            co.prev_root_public_key_len = state.prev_root_public_key_len;
            _ = c.memset(&co.prev_root_public_key, 0, co.prev_root_public_key.len);
            _ = c.memcpy(&co.prev_root_public_key, &state.prev_root_public_key, state.prev_root_public_key_len);
        } else {
            co.prev_root_sig_alg = 0;
            co.prev_root_expires = 0;
            co.prev_root_public_key_len = 0;
            _ = c.memset(&co.prev_root_public_key, 0, co.prev_root_public_key.len);
        }
    } else {
        co.prev_root_sig_alg = 0;
        co.prev_root_expires = 0;
        co.prev_root_public_key_len = 0;
        _ = c.memset(&co.prev_root_public_key, 0, co.prev_root_public_key.len);
    }
    if (info_out) |p| {
        _ = c.memset(p, 0, @sizeOf(TrustStateInfo));
        p.trust_generation = state.trust_generation;
        p.trust_issued_at = state.trust_issued_at;
        p.trust_expires = state.trust_expires;
        p.root_generation = co.root_generation;
        p.issuer_count = state.issuer_count;
        p.revoked_license_count = state.revoked_license_count;
        p.revoked_kid_count = state.revoked_kid_count;
    }
    return abi.OK;
}

const MAX_COMBINED_REVOKED: usize = MAX_REVOKED_IDS + 64;

fn buildVerifyOptionsV3(co: *Core, base_in: VerifyOptions, revoked_licenses: *[MAX_COMBINED_REVOKED][16]u8, revoked_kids: *[MAX_COMBINED_REVOKED][16]u8) ?VerifyOptionsV3 {
    var base = base_in;
    var license_count: usize = 0;
    var kid_count: usize = 0;
    if (base.revoked_license_count > 64 or base.revoked_kid_count > 64) return null;
    if (base.revoked_license_count > 0 and base.revoked_license_ids == null) return null;
    if (base.revoked_kid_count > 0 and base.revoked_kids == null) return null;
    if (base.revoked_license_ids) |list| {
        var i: usize = 0;
        while (i < base.revoked_license_count) : (i += 1) {
            revoked_licenses[license_count] = list[i];
            license_count += 1;
        }
    }
    {
        var i: usize = 0;
        while (i < co.trust_revoked_license_count) : (i += 1) {
            revoked_licenses[license_count] = co.trust_revoked_license_ids[i];
            license_count += 1;
        }
    }
    if (base.revoked_kids) |list| {
        var i: usize = 0;
        while (i < base.revoked_kid_count) : (i += 1) {
            revoked_kids[kid_count] = list[i];
            kid_count += 1;
        }
    }
    {
        var i: usize = 0;
        while (i < co.trust_revoked_kid_count) : (i += 1) {
            revoked_kids[kid_count] = co.trust_revoked_kids[i];
            kid_count += 1;
        }
    }
    base.revoked_license_ids = if (license_count > 0) revoked_licenses else null;
    base.revoked_license_count = license_count;
    base.revoked_kids = if (kid_count > 0) revoked_kids else null;
    base.revoked_kid_count = kid_count;
    return .{
        .base = base,
        .issuers = if (co.issuer_count > 0) &co.issuers else null,
        .issuer_count = co.issuer_count,
        .issuers_v3 = if (co.issuer_v3_count > 0) &co.issuers_v3 else null,
        .issuer_v3_count = co.issuer_v3_count,
        .min_key_epoch = co.min_key_epoch,
    };
}

pub export fn if_drm_core_distinctive_id(core: ?*Core, out: ?[*]u8) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if ((co.ks.caps & CAP_DISTINCTIVE_ID) == 0) return abi.ERR_UNSUPPORTED;
    const device = co.device orelse return ERR_DEVICE;
    const get_id = device.device_id orelse return ERR_DEVICE;
    if (get_id(device.ctx, o) != abi.OK) return ERR_DEVICE;
    if (isZeroId(o)) return ERR_DEVICE;
    return abi.OK;
}

pub export fn if_drm_core_session_count(core: ?*const Core) callconv(.c) usize {
    const co = core orelse return 0;
    var n: usize = 0;
    for (&co.sessions) |*s| {
        if (s.active) n += 1;
    }
    return n;
}

fn findSession(core: *Core, session_id: [*:0]const u8) ?*Session {
    for (&core.sessions) |*s| {
        if (s.active and c.strcmp(@ptrCast(&s.id), session_id) == 0) return s;
    }
    return null;
}

fn parseInitKids(core: *Core, init_data_type: c_int, init_data: [*]const u8, init_len: usize, options: ?*const CreateOptions, kids: *[MAX_KEYS][16]u8, kid_lens: *[MAX_KEYS]usize) c_int {
    var count: usize = 0;
    var matched = false;
    const rc = initDataKidsInternal(core.ks, init_data_type, init_data, init_len, kids, kid_lens, MAX_KEYS, &count, &matched);
    if (rc != abi.OK) return rc;
    var extra_count: usize = 0;
    if (options) |opts| {
        extra_count = opts.extra_kid_count;
        if (extra_count > 0) {
            const extra = opts.extra_kids orelse return abi.ERR_INVALID;
            var i: usize = 0;
            while (i < extra_count) : (i += 1) {
                const kid_len: usize = if (opts.extra_kid_lens) |lens| lens[i] else 16;
                if (kid_len == 0 or kid_len > 16) return abi.ERR_INVALID;
                const arc = addKidUnique(kids, kid_lens, MAX_KEYS, &count, &extra[i], kid_len);
                if (arc != abi.OK) return arc;
            }
        }
    }
    if (!matched and extra_count == 0) return ERR_FORMAT;
    return @intCast(count);
}

fn buildRequest(core: *Core, kids: *const [MAX_KEYS][16]u8, kid_lens: *const [MAX_KEYS]usize, kid_count: usize, init_data: [*]const u8, init_len: usize, out: ?[*]u8, cap: usize, needed: *usize) c_int {
    if ((core.ks.caps & CAP_CLEARKEY_JSON) != 0) {
        var total: usize = 0;
        const head = "{\"kids\":[";
        const tail = "],\"type\":\"temporary\"}";
        total += head.len + tail.len;
        var i: usize = 0;
        while (i < kid_count) : (i += 1) {
            var enc_len: usize = 0;
            var dummy: [1]u8 = .{0};
            _ = if_drm_base64url_encode(&kids[i], kid_lens[i], &dummy, 0, &enc_len);
            total += enc_len + 2;
            if (i + 1 < kid_count) total += 1;
        }
        needed.* = total;
        const o = out orelse return ERR_BUFFER;
        if (cap < total) return ERR_BUFFER;
        var pos: usize = 0;
        _ = c.memcpy(o + pos, head.ptr, head.len);
        pos += head.len;
        i = 0;
        while (i < kid_count) : (i += 1) {
            if (i > 0) {
                o[pos] = ',';
                pos += 1;
            }
            o[pos] = '"';
            pos += 1;
            var enc_len: usize = 0;
            _ = if_drm_base64url_encode(&kids[i], kid_lens[i], o + pos, cap - pos, &enc_len);
            pos += enc_len;
            o[pos] = '"';
            pos += 1;
        }
        _ = c.memcpy(o + pos, tail.ptr, tail.len);
        return abi.OK;
    }
    var total: usize = 4 + 1 + 4 + init_len;
    var i: usize = 0;
    while (i < kid_count) : (i += 1) total += 1 + kid_lens[i];
    needed.* = total;
    const o = out orelse return ERR_BUFFER;
    if (cap < total) return ERR_BUFFER;
    var pos: usize = 0;
    _ = c.memcpy(o, "ADR1", 4);
    pos += 4;
    o[pos] = @truncate(kid_count);
    pos += 1;
    i = 0;
    while (i < kid_count) : (i += 1) {
        o[pos] = @truncate(kid_lens[i]);
        pos += 1;
        _ = c.memcpy(o + pos, &kids[i], kid_lens[i]);
        pos += kid_lens[i];
    }
    put32be(o + pos, @truncate(init_len));
    pos += 4;
    if (init_len > 0) _ = c.memcpy(o + pos, init_data, init_len);
    return abi.OK;
}

pub export fn if_drm_core_create_session(core: ?*Core, session_type: u32, init_data_type: c_int, init_data: ?[*]const u8, init_data_len: usize, session_id_out: ?[*]u8, session_id_cap: usize, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int) callconv(.c) c_int {
    return if_drm_core_create_session_ex(core, session_type, init_data_type, init_data, init_data_len, null, session_id_out, session_id_cap, message_out, message_cap, message_len, message_type);
}

pub export fn if_drm_core_create_session_ex(core: ?*Core, session_type: u32, init_data_type: c_int, init_data: ?[*]const u8, init_data_len: usize, options: ?*const CreateOptions, session_id_out: ?[*]u8, session_id_cap: usize, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const init = init_data orelse return abi.ERR_INVALID;
    if (init_data_len == 0 or init_data_len > 1048576 or message_cap > 1048576) return abi.ERR_INVALID;
    if (!validSessionType(co.ks, session_type)) return abi.ERR_UNSUPPORTED;
    const mask = initDataMask(init_data_type);
    if (mask == 0 or (co.ks.init_data_types & mask) != mask) return abi.ERR_UNSUPPORTED;
    var slot: ?*Session = null;
    for (&co.sessions) |*s| {
        if (!s.active) {
            slot = s;
            break;
        }
    }
    const session = slot orelse return ERR_BUFFER;
    var kids: [MAX_KEYS][16]u8 = @splat(@splat(0));
    var kid_lens: [MAX_KEYS]usize = @splat(0);
    const kid_count_rc = parseInitKids(co, init_data_type, init, init_data_len, options, &kids, &kid_lens);
    if (kid_count_rc < 0) return kid_count_rc;
    const kid_count: usize = @intCast(kid_count_rc);
    var candidate: [24]u8 = @splat(0);
    var candidate_id = co.next_id;
    while (true) {
        _ = c.snprintf(@ptrCast(&candidate), 24, "illca-%u", candidate_id);
        if (findSession(co, @ptrCast(&candidate)) == null) break;
        candidate_id +%= 1;
        if (candidate_id == co.next_id) return ERR_BUFFER;
    }
    if (session_id_out != null and session_id_cap <= c.strlen(@ptrCast(&candidate))) return ERR_BUFFER;
    var needed: usize = 0;
    const brc = buildRequest(co, &kids, &kid_lens, kid_count, init, init_data_len, message_out, message_cap, &needed);
    if (message_len) |p| p.* = needed;
    if (brc != abi.OK) return brc;
    if (message_type) |p| p.* = 0;
    _ = c.memset(session, 0, @sizeOf(Session));
    session.active = true;
    session.session_type = session_type;
    session.created = co.now;
    _ = c.memcpy(&session.id, &candidate, 24);
    co.next_id = candidate_id +% 1;
    var i: usize = 0;
    while (i < kid_count) : (i += 1) {
        session.keys[i].kid = kids[i];
        session.keys[i].kid_len = kid_lens[i];
        session.keys[i].status = 5;
    }
    session.key_count = kid_count;
    if (session_id_out) |o| {
        _ = c.memcpy(o, &session.id, c.strlen(@ptrCast(&session.id)) + 1);
    }
    if (co.has_host) {
        if (co.host.on_session_message) |cb| {
            if (message_out) |m| cb(co.host.ctx, @ptrCast(&session.id), 0, m, needed);
        }
    }
    return abi.OK;
}

fn addKey(session: *Session, added: *const KeyEntry) c_int {
    var i: usize = 0;
    while (i < session.key_count) : (i += 1) {
        if (session.keys[i].kid_len == added.kid_len and c.memcmp(&session.keys[i].kid, &added.kid, added.kid_len) == 0) {
            session.keys[i] = added.*;
            return abi.OK;
        }
    }
    if (session.key_count >= MAX_KEYS) return ERR_BUFFER;
    session.keys[session.key_count] = added.*;
    session.key_count += 1;
    return abi.OK;
}

pub export fn if_drm_core_update_session(core: ?*Core, session_id: ?[*:0]const u8, response: ?[*]const u8, response_len: usize) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const sid = session_id orelse return abi.ERR_INVALID;
    const resp = response orelse return abi.ERR_INVALID;
    if (response_len == 0 or response_len > 1048576) return abi.ERR_INVALID;
    const session = findSession(co, sid) orelse return abi.ERR_NOT_FOUND;
    if (isPersistentType(session.session_type)) {
        if (!co.has_storage) return ERR_STORAGE;
        const device = co.device orelse return ERR_DEVICE;
        if (device.sign == null or device.verify_signature == null) return ERR_DEVICE;
    }
    var added: [MAX_KEYS]KeyEntry = @splat(KeyEntry{});
    var added_licenses: [MAX_KEYS][MAX_LICENSE_LEN]u8 = @splat(@splat(0));
    var added_license_lens: [MAX_KEYS]usize = @splat(0);
    var added_count: usize = 0;
    if ((co.ks.caps & CAP_CLEARKEY_JSON) != 0) {
        var keys: [MAX_KEYS]ClearKey = undefined;
        var count: usize = 0;
        const rc = if_drm_clearkey_parse(resp, response_len, &keys, MAX_KEYS, &count);
        if (rc != abi.OK) return rc;
        if (count == 0) return ERR_FORMAT;
        var i: usize = 0;
        while (i < count) : (i += 1) {
            added[added_count].kid = keys[i].kid;
            added[added_count].kid_len = keys[i].kid_len;
            added[added_count].key = keys[i].key;
            added[added_count].status = 0;
            added[added_count].has_key = true;
            added_count += 1;
        }
        crypto.secureZero(@ptrCast(&keys), @sizeOf(@TypeOf(keys)));
    } else {
        if (response_len == 0) return ERR_FORMAT;
        const device = co.device orelse return ERR_DEVICE;
        var opts = co.verify;
        opts.now = co.now;
        if (isPersistentType(session.session_type)) opts.require_policy_flags |= POLICY_PERSISTENT;
        var combined_revoked_licenses: [MAX_COMBINED_REVOKED][16]u8 = undefined;
        var combined_revoked_kids: [MAX_COMBINED_REVOKED][16]u8 = undefined;
        const opts_v3 = buildVerifyOptionsV3(co, opts, &combined_revoked_licenses, &combined_revoked_kids) orelse return ERR_BUFFER;
        var pos: usize = 0;
        while (pos < response_len) {
            if (added_count >= MAX_KEYS) {
                crypto.secureZero(@ptrCast(&added), @sizeOf(@TypeOf(added)));
                return ERR_BUFFER;
            }
            var lic_len: usize = 0;
            if (if_drm_license_length(resp + pos, response_len - pos, &lic_len) != abi.OK) return ERR_FORMAT;
            var info: LicenseInfo = undefined;
            _ = c.memset(&info, 0, @sizeOf(LicenseInfo));
            var content_key: [16]u8 = undefined;
            const rc = if_drm_license_verify_any_v3(device, resp + pos, lic_len, &opts_v3, &info, &content_key);
            if (rc != abi.OK) {
                crypto.secureZero(@ptrCast(&added), @sizeOf(@TypeOf(added)));
                return rc;
            }
            added[added_count].kid = info.kid;
            added[added_count].kid_len = 16;
            added[added_count].key = content_key;
            added[added_count].expires = info.expires;
            added[added_count].not_before = info.not_before;
            added[added_count].status = 0;
            added[added_count].scheme = info.scheme;
            added[added_count].policy_flags = info.policy_flags;
            added[added_count].max_width = info.max_width;
            added[added_count].max_height = info.max_height;
            added[added_count].has_key = true;
            _ = c.memcpy(&added_licenses[added_count], resp + pos, lic_len);
            added_license_lens[added_count] = lic_len;
            added_count += 1;
            pos += lic_len;
            crypto.secureZero(&content_key, 16);
        }
    }
    var deduped: usize = 0;
    var di: usize = 0;
    while (di < added_count) : (di += 1) {
        var later_duplicate = false;
        var dj: usize = di + 1;
        while (dj < added_count) : (dj += 1) {
            if (added[dj].kid_len == added[di].kid_len and c.memcmp(&added[dj].kid, &added[di].kid, added[di].kid_len) == 0) later_duplicate = true;
        }
        if (!later_duplicate) {
            added[deduped] = added[di];
            added_licenses[deduped] = added_licenses[di];
            added_license_lens[deduped] = added_license_lens[di];
            deduped += 1;
        }
    }
    added_count = deduped;
    const expiry_before = earliestExpiry(session);
    var snapshot = session.*;
    defer crypto.secureZero(@ptrCast(&snapshot), @sizeOf(Session));
    var i: usize = 0;
    while (i < added_count) : (i += 1) {
        const rc = addKey(session, &added[i]);
        if (rc != abi.OK) {
            session.* = snapshot;
            crypto.secureZero(@ptrCast(&added), @sizeOf(@TypeOf(added)));
            return rc;
        }
    }
    if (isPersistentType(session.session_type)) {
        var li: usize = 0;
        while (li < added_count) : (li += 1) {
            const lic = &added_licenses[li];
            if (added_license_lens[li] == 0) continue;
            var new_kid: [16]u8 = undefined;
            if (!licenseFieldId(lic, added_license_lens[li], 1, &new_kid)) continue;
            var replaced = false;
            var si: usize = 0;
            while (si < session.license_count) : (si += 1) {
                var old_kid: [16]u8 = undefined;
                if (licenseFieldId(&session.licenses[si], session.license_lens[si], 1, &old_kid) and c.memcmp(&old_kid, &new_kid, 16) == 0) {
                    session.licenses[si] = lic.*;
                    session.license_lens[si] = added_license_lens[li];
                    replaced = true;
                    break;
                }
            }
            if (!replaced) {
                if (session.license_count >= MAX_KEYS) {
                    session.* = snapshot;
                    crypto.secureZero(@ptrCast(&added), @sizeOf(@TypeOf(added)));
                    return ERR_BUFFER;
                }
                session.licenses[session.license_count] = lic.*;
                session.license_lens[session.license_count] = added_license_lens[li];
                session.license_count += 1;
            }
        }
        const prc = persistSession(co, session);
        if (prc != abi.OK) {
            session.* = snapshot;
            crypto.secureZero(@ptrCast(&added), @sizeOf(@TypeOf(added)));
            return prc;
        }
    }
    if (co.has_host) {
        if (co.host.on_keys_change) |cb| {
            var k: usize = 0;
            while (k < added_count) : (k += 1) {
                cb(co.host.ctx, @ptrCast(&session.id), &added[k].kid, added[k].kid_len, effectiveKeyStatus(co, &added[k]));
            }
        }
        if (co.host.on_expiration_change) |cb| {
            const earliest = earliestExpiry(session);
            if (earliest != expiry_before) cb(co.host.ctx, @ptrCast(&session.id), earliest);
        }
    }
    crypto.secureZero(@ptrCast(&added), @sizeOf(@TypeOf(added)));
    return abi.OK;
}

fn persistSession(core: *Core, session: *Session) c_int {
    if (!isPersistentType(session.session_type)) return abi.ERR_UNSUPPORTED;
    if (!core.has_storage) return ERR_STORAGE;
    if (session.license_count == 0) return ERR_NO_KEY;
    const device = core.device orelse return ERR_DEVICE;
    const sign = device.sign orelse return ERR_DEVICE;
    const store = core.storage.store orelse return ERR_STORAGE;
    const sid_len = c.strlen(@ptrCast(&session.id));
    const ks_name = core.ks.key_system.?;
    const ks_len = c.strlen(ks_name);
    var licenses_total: usize = 0;
    var ti: usize = 0;
    while (ti < session.license_count) : (ti += 1) licenses_total += 2 + session.license_lens[ti];
    const total = 50 + sid_len + ks_len + licenses_total + 32;
    if (total > MAX_PERSISTED_BLOB) return ERR_BUFFER;
    var blob: [MAX_PERSISTED_BLOB]u8 = undefined;
    defer crypto.secureZero(&blob, blob.len);
    _ = c.memset(&blob, 0, total);
    _ = c.memcpy(&blob, "ADS1", 4);
    blob[4] = 2;
    blob[5] = @truncate(session.session_type);
    blob[6] = @truncate(session.license_count);
    blob[7] = 1;
    put64be(blob[8..].ptr, session.created);
    put64be(blob[16..].ptr, session.first_use);
    put64be(blob[24..].ptr, session.last_use);
    put64be(blob[32..].ptr, session.decrypt_count);
    put64be(blob[40..].ptr, session.decrypt_bytes);
    blob[48] = @truncate(sid_len);
    blob[49] = @truncate(ks_len);
    var pos: usize = 50;
    _ = c.memcpy(blob[pos..].ptr, &session.id, sid_len);
    pos += sid_len;
    _ = c.memcpy(blob[pos..].ptr, ks_name, ks_len);
    pos += ks_len;
    var i: usize = 0;
    while (i < session.license_count) : (i += 1) {
        put16be(blob[pos..].ptr, @truncate(session.license_lens[i]));
        pos += 2;
        _ = c.memcpy(blob[pos..].ptr, &session.licenses[i], session.license_lens[i]);
        pos += session.license_lens[i];
    }
    const src = sign(device.ctx, &blob, pos, blob[pos..].ptr);
    if (src != abi.OK) return src;
    pos += 32;
    const wrc = store(core.storage.ctx, @ptrCast(&session.id), &blob, pos);
    if (wrc != abi.OK) return ERR_STORAGE;
    return abi.OK;
}

pub export fn if_drm_core_set_storage(core: ?*Core, storage: ?*const Storage) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    if (storage) |st| {
        if (st.load == null or st.store == null or st.erase == null) return abi.ERR_INVALID;
        co.storage = st.*;
        co.has_storage = true;
    } else {
        co.has_storage = false;
        _ = c.memset(&co.storage, 0, @sizeOf(Storage));
    }
    return abi.OK;
}

pub export fn if_drm_core_flush_session(core: ?*Core, session_id: ?[*:0]const u8) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const sid = session_id orelse return abi.ERR_INVALID;
    const session = findSession(co, sid) orelse return abi.ERR_NOT_FOUND;
    return persistSession(co, session);
}

pub export fn if_drm_core_load_session(core: ?*Core, session_id: ?[*:0]const u8) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const sid = session_id orelse return abi.ERR_INVALID;
    if (c.strlen(sid) == 0 or c.strlen(sid) >= 24) return abi.ERR_INVALID;
    if (findSession(co, sid) != null) return abi.ERR_INVALID;
    if (!co.has_storage) return ERR_STORAGE;
    const device = co.device orelse return ERR_DEVICE;
    const verify = device.verify_signature orelse return ERR_DEVICE;
    const load = co.storage.load orelse return ERR_STORAGE;
    var blob: [MAX_PERSISTED_BLOB]u8 = undefined;
    defer crypto.secureZero(&blob, blob.len);
    var blob_len: usize = 0;
    const lrc = load(co.storage.ctx, sid, &blob, blob.len, &blob_len);
    if (lrc != abi.OK) return if (lrc == abi.ERR_NOT_FOUND or lrc == ERR_BUFFER) lrc else ERR_STORAGE;
    if (blob_len > MAX_PERSISTED_BLOB) return ERR_BUFFER;
    if (blob_len < 50 + 32) return ERR_FORMAT;
    if (c.memcmp(&blob, "ADS1", 4) != 0 or (blob[4] != 1 and blob[4] != 2)) return ERR_FORMAT;
    const blob_version: u8 = blob[4];
    const session_type: u32 = blob[5];
    const license_count: usize = blob[6];
    if (session_type != SESSION_PERSISTENT_LICENSE and session_type != SESSION_PERSISTENT_USAGE_RECORD) return ERR_FORMAT;
    if (!validSessionType(co.ks, session_type)) return abi.ERR_UNSUPPORTED;
    if (license_count == 0 or license_count > MAX_KEYS) return ERR_FORMAT;
    if (blob[7] != 1) return ERR_FORMAT;
    const sid_len: usize = blob[48];
    const ks_len: usize = blob[49];
    if (blob_version == 1) {
        const expected = 50 + sid_len + ks_len + license_count * LICENSE_LEN + 32;
        if (expected != blob_len) return ERR_FORMAT;
    } else if (blob_len < 50 + sid_len + ks_len + 32) return ERR_FORMAT;
    if (sid_len != c.strlen(sid) or c.memcmp(blob[50..].ptr, sid, sid_len) != 0) return ERR_FORMAT;
    const ks_name = co.ks.key_system.?;
    if (ks_len != c.strlen(ks_name) or c.memcmp(blob[50 + sid_len ..].ptr, ks_name, ks_len) != 0) return ERR_FORMAT;
    const vrc = verify(device.ctx, &blob, blob_len - 32, blob[blob_len - 32 ..].ptr);
    if (vrc != abi.OK) return if (vrc == ERR_SIGNATURE) ERR_SIGNATURE else vrc;
    var slot: ?*Session = null;
    for (&co.sessions) |*sess| {
        if (!sess.active) {
            slot = sess;
            break;
        }
    }
    const session = slot orelse return ERR_BUFFER;
    _ = c.memset(session, 0, @sizeOf(Session));
    session.active = true;
    session.session_type = session_type;
    _ = c.memcpy(&session.id, sid, sid_len + 1);
    session.created = get64be(blob[8..].ptr);
    session.first_use = get64be(blob[16..].ptr);
    session.last_use = get64be(blob[24..].ptr);
    session.decrypt_count = get64be(blob[32..].ptr);
    session.decrypt_bytes = get64be(blob[40..].ptr);
    var opts = co.verify;
    opts.now = co.now;
    opts.require_policy_flags |= POLICY_PERSISTENT;
    const lic_base = 50 + sid_len + ks_len;
    var lic_offsets: [MAX_KEYS]usize = @splat(0);
    var lic_lens: [MAX_KEYS]usize = @splat(0);
    {
        var cursor = lic_base;
        var ci: usize = 0;
        while (ci < license_count) : (ci += 1) {
            if (blob_version == 1) {
                lic_offsets[ci] = cursor;
                lic_lens[ci] = LICENSE_LEN;
                cursor += LICENSE_LEN;
            } else {
                if (cursor + 2 > blob_len - 32) return ERR_FORMAT;
                const llen: usize = (@as(usize, blob[cursor]) << 8) | @as(usize, blob[cursor + 1]);
                if (llen == 0 or llen > MAX_LICENSE_LEN) return ERR_FORMAT;
                if (cursor + 2 + llen > blob_len - 32) return ERR_FORMAT;
                var declared: usize = 0;
                if (if_drm_license_length(blob[cursor + 2 ..].ptr, llen, &declared) != abi.OK or declared != llen) return ERR_FORMAT;
                lic_offsets[ci] = cursor + 2;
                lic_lens[ci] = llen;
                cursor += 2 + llen;
            }
        }
        if (cursor != blob_len - 32) return ERR_FORMAT;
    }
    var combined_revoked_licenses: [MAX_COMBINED_REVOKED][16]u8 = undefined;
    var combined_revoked_kids: [MAX_COMBINED_REVOKED][16]u8 = undefined;
    const opts_v3 = buildVerifyOptionsV3(co, opts, &combined_revoked_licenses, &combined_revoked_kids) orelse return ERR_BUFFER;
    var i: usize = 0;
    while (i < license_count) : (i += 1) {
        const lic = blob[lic_offsets[i]..].ptr;
        const lic_len = lic_lens[i];
        var info: LicenseInfo = undefined;
        _ = c.memset(&info, 0, @sizeOf(LicenseInfo));
        var content_key: [16]u8 = undefined;
        var status: c_int = 0;
        var rc = if_drm_license_verify_any_v3(device, lic, lic_len, &opts_v3, &info, &content_key);
        if (rc == ERR_EXPIRED or rc == ERR_NOT_YET_VALID) {
            const not_before = info.not_before;
            const expires = info.expires;
            var adjusted = opts;
            if (rc == ERR_EXPIRED and expires > 0 and (not_before == 0 or not_before < expires)) {
                adjusted.now = expires - 1;
                status = 2;
            } else if (rc == ERR_NOT_YET_VALID and (expires == 0 or not_before < expires)) {
                adjusted.now = not_before;
                status = 5;
            } else {
                crypto.secureZero(@ptrCast(session), @sizeOf(Session));
                return rc;
            }
            var adjusted_v3 = opts_v3;
            adjusted_v3.base.now = adjusted.now;
            rc = if_drm_license_verify_any_v3(device, lic, lic_len, &adjusted_v3, &info, &content_key);
        }
        if (rc != abi.OK) {
            crypto.secureZero(@ptrCast(session), @sizeOf(Session));
            return rc;
        }
        var entry: KeyEntry = .{};
        entry.kid = info.kid;
        entry.kid_len = 16;
        entry.key = content_key;
        entry.expires = info.expires;
        entry.not_before = info.not_before;
        entry.status = status;
        entry.scheme = info.scheme;
        entry.policy_flags = info.policy_flags;
        entry.max_width = info.max_width;
        entry.max_height = info.max_height;
        entry.has_key = true;
        const arc = addKey(session, &entry);
        crypto.secureZero(&content_key, 16);
        crypto.secureZero(@ptrCast(&entry), @sizeOf(KeyEntry));
        if (arc != abi.OK) {
            crypto.secureZero(@ptrCast(session), @sizeOf(Session));
            return arc;
        }
        var replaced = false;
        var si: usize = 0;
        while (si < session.license_count) : (si += 1) {
            var old_kid: [16]u8 = undefined;
            if (licenseFieldId(&session.licenses[si], session.license_lens[si], 1, &old_kid) and c.memcmp(&old_kid, &info.kid, 16) == 0) {
                _ = c.memcpy(&session.licenses[si], lic, lic_len);
                session.license_lens[si] = lic_len;
                replaced = true;
                break;
            }
        }
        if (!replaced) {
            _ = c.memcpy(&session.licenses[session.license_count], lic, lic_len);
            session.license_lens[session.license_count] = lic_len;
            session.license_count += 1;
        }
    }
    if (c.strncmp(sid, "illca-", 9) == 0) {
        var n: u32 = 0;
        var p: usize = 9;
        while (sid[p] >= '0' and sid[p] <= '9') : (p += 1) {
            if (n > 400_000_000) break;
            n = n * 10 + @as(u32, sid[p] - '0');
        }
        if (n >= co.next_id) co.next_id = n + 1;
    }
    if (co.has_host) {
        if (co.host.on_keys_change) |cb| {
            var k: usize = 0;
            while (k < session.key_count) : (k += 1) {
                cb(co.host.ctx, @ptrCast(&session.id), &session.keys[k].kid, session.keys[k].kid_len, effectiveKeyStatus(co, &session.keys[k]));
            }
        }
        if (co.host.on_expiration_change) |cb| {
            cb(co.host.ctx, @ptrCast(&session.id), earliestExpiry(session));
        }
    }
    return abi.OK;
}

fn closeSessionInternal(core: *Core, session: *Session, persist: bool) c_int {
    if (persist and isPersistentType(session.session_type) and session.license_count > 0) {
        const result = persistSession(core, session);
        if (result != abi.OK) return result;
    }
    if (core.has_host) {
        if (core.host.on_keys_change) |cb| {
            var i: usize = 0;
            while (i < session.key_count) : (i += 1) {
                cb(core.host.ctx, @ptrCast(&session.id), &session.keys[i].kid, session.keys[i].kid_len, 6);
            }
        }
    }
    crypto.secureZero(@ptrCast(session), @sizeOf(Session));
    return abi.OK;
}

pub export fn if_drm_core_close_session(core: ?*Core, session_id: ?[*:0]const u8) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const sid = session_id orelse return abi.ERR_INVALID;
    const session = findSession(co, sid) orelse return abi.ERR_NOT_FOUND;
    return closeSessionInternal(co, session, true);
}

pub export fn if_drm_core_remove_session(core: ?*Core, session_id: ?[*:0]const u8) callconv(.c) c_int {
    return if_drm_core_remove_session_ex(core, session_id, null, 0, null, null);
}

pub export fn if_drm_core_remove_session_ex(core: ?*Core, session_id: ?[*:0]const u8, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const sid = session_id orelse return abi.ERR_INVALID;
    const session = findSession(co, sid) orelse return abi.ERR_NOT_FOUND;
    if (isPersistentType(session.session_type) and session.license_count > 0 and !co.has_storage) return ERR_STORAGE;
    var message: [512]u8 = undefined;
    var needed: usize = 0;
    if ((session.session_type & SESSION_PERSISTENT_USAGE_RECORD) != 0) {
        const sid_len = c.strlen(@ptrCast(&session.id));
        const ks_name = co.ks.key_system.?;
        const ks_len = c.strlen(ks_name);
        needed = 4 + 1 + sid_len + 1 + ks_len + 40 + 1 + session.license_count * 16;
        if (needed > message.len) return ERR_BUFFER;
        var pos: usize = 0;
        _ = c.memcpy(&message, "ADU1", 4);
        pos += 4;
        message[pos] = @truncate(sid_len);
        pos += 1;
        _ = c.memcpy(message[pos..].ptr, &session.id, sid_len);
        pos += sid_len;
        message[pos] = @truncate(ks_len);
        pos += 1;
        _ = c.memcpy(message[pos..].ptr, ks_name, ks_len);
        pos += ks_len;
        put64be(message[pos..].ptr, session.created);
        pos += 8;
        put64be(message[pos..].ptr, session.first_use);
        pos += 8;
        put64be(message[pos..].ptr, session.last_use);
        pos += 8;
        put64be(message[pos..].ptr, session.decrypt_count);
        pos += 8;
        put64be(message[pos..].ptr, session.decrypt_bytes);
        pos += 8;
        message[pos] = @truncate(session.license_count);
        pos += 1;
        var i: usize = 0;
        while (i < session.license_count) : (i += 1) {
            var license_id: [16]u8 = @splat(0);
            _ = licenseFieldId(&session.licenses[i], session.license_lens[i], 2, &license_id);
            _ = c.memcpy(message[pos..].ptr, &license_id, 16);
            pos += 16;
        }
    }
    if (message_len) |p| p.* = needed;
    if (message_type) |p| p.* = 2;
    if (message_out) |o| {
        if (message_cap < needed) return ERR_BUFFER;
        if (needed > 0) _ = c.memcpy(o, &message, needed);
    }
    if (isPersistentType(session.session_type) and co.has_storage) {
        if (co.storage.erase) |erase| {
            const erc = erase(co.storage.ctx, @ptrCast(&session.id));
            if (erc != abi.OK and erc != abi.ERR_NOT_FOUND) return ERR_STORAGE;
        }
    }
    if (needed > 0 and message_out == null and co.has_host) {
        if (co.host.on_session_message) |cb| {
            cb(co.host.ctx, @ptrCast(&session.id), 2, &message, needed);
        }
    }
    return closeSessionInternal(co, session, false);
}

pub export fn if_drm_core_session_keys(core: ?*Core, session_id: ?[*:0]const u8, entries: ?[*]KeyStatusEntry, entry_cap: usize, entry_count: ?*usize) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const sid = session_id orelse return abi.ERR_INVALID;
    const session = findSession(co, sid) orelse return abi.ERR_NOT_FOUND;
    if (entry_count) |p| p.* = session.key_count;
    const out = entries orelse return ERR_BUFFER;
    if (entry_cap < session.key_count) return ERR_BUFFER;
    var i: usize = 0;
    while (i < session.key_count) : (i += 1) {
        out[i] = .{
            .kid = session.keys[i].kid,
            .kid_len = session.keys[i].kid_len,
            .status = effectiveKeyStatus(co, &session.keys[i]),
            .expires = session.keys[i].expires,
        };
    }
    return abi.OK;
}

pub export fn if_drm_core_session_usage(core: ?*Core, session_id: ?[*:0]const u8, out: ?*SessionUsage) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const sid = session_id orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const session = findSession(co, sid) orelse return abi.ERR_NOT_FOUND;
    o.* = .{
        .created = session.created,
        .first_use = session.first_use,
        .last_use = session.last_use,
        .decrypt_count = session.decrypt_count,
        .decrypt_bytes = session.decrypt_bytes,
    };
    return abi.OK;
}

pub export fn if_drm_core_session_type(core: ?*Core, session_id: ?[*:0]const u8, session_type_out: ?*u32) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const sid = session_id orelse return abi.ERR_INVALID;
    const session = findSession(co, sid) orelse return abi.ERR_NOT_FOUND;
    if (session_type_out) |p| p.* = session.session_type;
    return abi.OK;
}

pub export fn if_drm_core_wipe_session_keys(core: ?*Core, session_id: ?[*:0]const u8) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const sid = session_id orelse return abi.ERR_INVALID;
    const session = findSession(co, sid) orelse return abi.ERR_NOT_FOUND;
    var i: usize = 0;
    while (i < session.key_count) : (i += 1) {
        crypto.secureZero(&session.keys[i].key, 16);
        session.keys[i].has_key = false;
        session.keys[i].status = 6;
    }
    return abi.OK;
}

fn findKey(core: *Core, session_id: ?[*:0]const u8, kid: [*]const u8, kid_len: usize, scheme: u32) ?*KeyEntry {
    var fallback: ?*KeyEntry = null;
    for (&core.sessions) |*s| {
        if (!s.active) continue;
        if (session_id) |sid| {
            if (c.strcmp(@ptrCast(&s.id), sid) != 0) continue;
        }
        var i: usize = 0;
        while (i < s.key_count) : (i += 1) {
            if (s.keys[i].kid_len != kid_len or c.memcmp(&s.keys[i].kid, kid, kid_len) != 0) continue;
            if (fallback == null) fallback = &s.keys[i];
            if (effectiveKeyStatus(core, &s.keys[i]) != 0) continue;
            if (scheme != 0 and s.keys[i].scheme != 0 and s.keys[i].scheme != scheme) continue;
            return &s.keys[i];
        }
    }
    return fallback;
}

pub export fn if_drm_core_decrypt(core: ?*Core, session_id: ?[*:0]const u8, kid: ?[*]const u8, kid_len: usize, iv: ?[*]const u8, iv_len: usize, scheme: u32, crypt_byte_block: u32, skip_byte_block: u32, input: ?[*]const u8, out: ?[*]u8, len: usize, subsamples: ?[*]const Subsample, subsample_count: usize) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const kp = kid orelse return abi.ERR_INVALID;
    if (kid_len == 0 or kid_len > 16) return abi.ERR_INVALID;
    const entry = findKey(co, session_id, kp, kid_len, scheme) orelse return ERR_NO_KEY;
    if (!entry.has_key) return ERR_NO_KEY;
    if (co.now == 0 and (entry.not_before != 0 or entry.expires != 0)) return if (entry.expires != 0 and entry.not_before == 0) ERR_EXPIRED else ERR_NOT_YET_VALID;
    if (entry.not_before != 0 and co.now < entry.not_before) return ERR_NOT_YET_VALID;
    if (entry.expires != 0 and co.now >= entry.expires) {
        entry.status = 2;
        return ERR_EXPIRED;
    }
    if (entry.scheme != 0 and entry.scheme != scheme) return abi.ERR_UNSUPPORTED;
    const eff = effectiveKeyStatus(co, entry);
    if (eff == 3 or eff == 4) return ERR_POLICY;
    if (eff != 0) return ERR_NO_KEY;
    if (len == 0 and subsample_count == 0) return abi.OK;
    const rc = if_drm_decrypt_with_key(&entry.key, scheme, iv, iv_len, crypt_byte_block, skip_byte_block, input, out, len, subsamples, subsample_count);
    if (rc == abi.OK) {
        for (&co.sessions) |*sess| {
            if (!sess.active) continue;
            var owns = false;
            var i: usize = 0;
            while (i < sess.key_count) : (i += 1) {
                if (&sess.keys[i] == entry) owns = true;
            }
            if (owns) {
                if (sess.first_use == 0) sess.first_use = co.now;
                sess.last_use = co.now;
                sess.decrypt_count +|= 1;
                sess.decrypt_bytes +|= @intCast(len);
            }
        }
    }
    return rc;
}

pub export fn if_drm_core_key_status(core: ?*Core, session_id: ?[*:0]const u8, kid: ?[*]const u8, kid_len: usize, status_out: ?*c_int, expires_out: ?*u64) callconv(.c) c_int {
    const co = core orelse return abi.ERR_INVALID;
    const sid = session_id orelse return abi.ERR_INVALID;
    const kp = kid orelse return abi.ERR_INVALID;
    if (kid_len == 0 or kid_len > 16) return abi.ERR_INVALID;
    const entry = findKey(co, sid, kp, kid_len, 0) orelse return ERR_NO_KEY;
    if (status_out) |p| p.* = effectiveKeyStatus(co, entry);
    if (expires_out) |p| p.* = entry.expires;
    return abi.OK;
}
