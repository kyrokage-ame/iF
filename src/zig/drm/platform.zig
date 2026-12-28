const abi = @import("../abi.zig");
const builtin = @import("builtin");
const core_mod = @import("core.zig");
const c = abi.c;

pub const PlatformCaps = extern struct {
    present: c_int,
    schemes: u32,
    session_types: u32,
    max_robustness: c_int,
    security_level: c_int,
    security_level_name: [32]u8,
    hdcp_max: c_int,
    persistent: c_int,
    distinctive_id: c_int,
    decrypt_mode: c_int,
};

pub const PlatformHost = extern struct {
    ctx: ?*anyopaque,
    name: ?[*:0]const u8,
    probe: ?*const fn (?*anyopaque, [*:0]const u8, *PlatformCaps) callconv(.c) c_int,
    open_session: ?*const fn (?*anyopaque, [*:0]const u8, u32, c_int, [*]const u8, usize, *?*anyopaque, [*]u8, usize, *usize, *c_int) callconv(.c) c_int,
    update_session: ?*const fn (?*anyopaque, ?*anyopaque, [*]const u8, usize) callconv(.c) c_int,
    close_session: ?*const fn (?*anyopaque, ?*anyopaque) callconv(.c) c_int,
    remove_session: ?*const fn (?*anyopaque, ?*anyopaque) callconv(.c) c_int,
    decrypt: ?*const fn (?*anyopaque, ?*anyopaque, [*]const u8, usize, [*]const u8, usize, u32, u32, u32, [*]const u8, [*]u8, usize, ?[*]const core_mod.Subsample, usize) callconv(.c) c_int,
    key_status: ?*const fn (?*anyopaque, ?*anyopaque, [*]const u8, usize, ?*c_int, ?*u64) callconv(.c) c_int,
    load_session: ?*const fn (?*anyopaque, [*:0]const u8, [*:0]const u8, *?*anyopaque, [*]u8, usize, *usize, *c_int) callconv(.c) c_int,
    poll_message: ?*const fn (?*anyopaque, ?*anyopaque, [*]u8, usize, *usize, *c_int) callconv(.c) c_int,
    session_id: ?*const fn (?*anyopaque, ?*anyopaque, [*]u8, usize, *usize) callconv(.c) c_int = null,
    distinctive_id: ?*const fn (?*anyopaque, [*]u8) callconv(.c) c_int = null,
};

pub const Route = extern struct {
    route: c_int,
    advertise: c_int,
    max_robustness: c_int,
    schemes: u32,
    session_types: u32,
    security_level: c_int,
    decrypt_mode: c_int,
    reason: [96]u8,
    init_data_types: u32,
    persistent: c_int,
    distinctive_id: c_int,
    can_load_session: c_int,
    fallback_route: c_int = core_mod.ROUTE_NONE,
    hdcp_max: c_int = 0,
};

pub const DecryptPlan = extern struct {
    plan: c_int,
    can_read_plaintext: c_int,
    requires_secure_decoder: c_int,
};

pub export fn if_drm_decrypt_plan(route: ?*const Route, scheme: u32, out: ?*DecryptPlan) callconv(.c) c_int {
    const r = route orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .plan = 0, .can_read_plaintext = 0, .requires_secure_decoder = 0 };
    if (r.advertise == 0 or r.route == core_mod.ROUTE_NONE) return abi.OK;
    if (scheme != core_mod.SCHEME_CENC and scheme != core_mod.SCHEME_CBCS) return abi.OK;
    if ((r.schemes & scheme) != scheme) return abi.OK;
    if (r.route == core_mod.ROUTE_CORE) {
        o.plan = 1;
        o.can_read_plaintext = 1;
    } else if (r.route == core_mod.ROUTE_PLATFORM and r.decrypt_mode == 1) {
        o.plan = 2;
        o.can_read_plaintext = 1;
    } else if (r.route == core_mod.ROUTE_PLATFORM) {
        o.plan = 3;
        o.requires_secure_decoder = 1;
    }
    return abi.OK;
}

fn setReason(route: *Route, text: [*:0]const u8) void {
    _ = c.snprintf(@ptrCast(&route.reason), 96, "%s", text);
}

fn probeHost(host: ?*PlatformHost, key_system: [*:0]const u8, caps: *PlatformCaps) bool {
    const h = host orelse return false;
    const probe = h.probe orelse return false;
    _ = c.memset(caps, 0, @sizeOf(PlatformCaps));
    if (probe(h.ctx, key_system, caps) != abi.OK) return false;
    if (caps.present == 0) return false;
    caps.present = 1;
    caps.schemes &= core_mod.SCHEME_CENC | core_mod.SCHEME_CBCS;
    caps.session_types &= core_mod.SESSION_TEMPORARY | core_mod.SESSION_PERSISTENT_LICENSE | core_mod.SESSION_PERSISTENT_USAGE_RECORD;
    if (caps.max_robustness < 0) caps.max_robustness = 0;
    if (caps.max_robustness > 4) caps.max_robustness = 4;
    if (caps.security_level < 0) caps.security_level = 0;
    if (caps.security_level > 16) caps.security_level = 16;
    if (caps.hdcp_max < 0) caps.hdcp_max = 0;
    if (caps.hdcp_max > 16) caps.hdcp_max = 16;
    caps.persistent = if (caps.persistent != 0) 1 else 0;
    caps.distinctive_id = if (caps.distinctive_id != 0) 1 else 0;
    caps.decrypt_mode = if (caps.decrypt_mode == 1) 1 else 0;
    caps.security_level_name[31] = 0;
    return true;
}

fn applyCoreRoute(route: *Route, ks: *const core_mod.KeySystem, reason: [*:0]const u8) void {
    const persistent_mask = core_mod.SESSION_PERSISTENT_LICENSE | core_mod.SESSION_PERSISTENT_USAGE_RECORD;
    route.route = core_mod.ROUTE_CORE;
    route.advertise = 1;
    route.max_robustness = ks.max_robustness;
    route.schemes = ks.schemes;
    route.session_types = ks.session_types;
    route.security_level = 0;
    route.decrypt_mode = 1;
    route.init_data_types = ks.init_data_types;
    route.persistent = if ((ks.session_types & persistent_mask) != 0) 1 else 0;
    route.distinctive_id = if ((ks.caps & core_mod.CAP_DISTINCTIVE_ID) != 0) 1 else 0;
    route.can_load_session = route.persistent;
    route.fallback_route = core_mod.ROUTE_NONE;
    route.hdcp_max = 0;
    setReason(route, reason);
}

fn platformSessionTypes(host: ?*PlatformHost, ks: *const core_mod.KeySystem, caps: *const PlatformCaps) u32 {
    var types = caps.session_types & ks.session_types;
    const can_remove = if (host) |h| h.remove_session != null else false;
    if (caps.persistent == 0 or !can_remove) {
        types &= ~(core_mod.SESSION_PERSISTENT_LICENSE | core_mod.SESSION_PERSISTENT_USAGE_RECORD);
    }
    return types;
}

fn platformUsable(host: ?*PlatformHost, ks: *const core_mod.KeySystem, caps: *const PlatformCaps) bool {
    const h = host orelse return false;
    if (h.open_session == null or h.update_session == null or h.close_session == null) return false;
    if ((caps.schemes & ks.schemes) == 0) return false;
    return platformSessionTypes(host, ks, caps) != 0;
}

fn applyPlatformRoute(route: *Route, ks: *const core_mod.KeySystem, host: *PlatformHost, caps: *const PlatformCaps, allow_core_fallback: bool, reason: [*:0]const u8) void {
    const persistent_mask = core_mod.SESSION_PERSISTENT_LICENSE | core_mod.SESSION_PERSISTENT_USAGE_RECORD;
    route.route = core_mod.ROUTE_PLATFORM;
    route.advertise = 1;
    route.max_robustness = @min(@max(caps.max_robustness, 0), ks.max_robustness);
    route.schemes = caps.schemes & ks.schemes;
    route.session_types = platformSessionTypes(host, ks, caps);
    route.security_level = @max(caps.security_level, 0);
    route.decrypt_mode = if (caps.decrypt_mode == 1 and host.decrypt != null) 1 else 0;
    route.init_data_types = ks.init_data_types;
    route.persistent = if ((route.session_types & persistent_mask) != 0 and caps.persistent != 0) 1 else 0;
    route.distinctive_id = if (caps.distinctive_id != 0 and host.distinctive_id != null) 1 else 0;
    route.can_load_session = if (host.load_session != null and route.persistent != 0) 1 else 0;
    route.fallback_route = if (allow_core_fallback) core_mod.ROUTE_CORE else core_mod.ROUTE_NONE;
    route.hdcp_max = @max(caps.hdcp_max, 0);
    setReason(route, reason);
}

pub export fn if_drm_route(key_system: ?[*:0]const u8, platform: ?*PlatformHost, allow_wrapped_chinadrm: c_int, out: ?*Route) callconv(.c) c_int {
    const name = key_system orelse return abi.ERR_INVALID;
    const route = out orelse return abi.ERR_INVALID;
    _ = c.memset(route, 0, @sizeOf(Route));
    const ks = core_mod.if_drm_key_system_find(name) orelse {
        setReason(route, "unknown key system");
        return abi.ERR_NOT_FOUND;
    };
    var caps: PlatformCaps = undefined;
    _ = c.memset(&caps, 0, @sizeOf(PlatformCaps));
    const host_present = ks.route_kind != core_mod.ROUTE_CORE and probeHost(platform, ks.key_system.?, &caps);
    const host_usable = host_present and platformUsable(platform, ks, &caps);
    switch (ks.route_kind) {
        core_mod.ROUTE_CORE => applyCoreRoute(route, ks, "Illca-DRM core implementation"),
        core_mod.ROUTE_PLATFORM => {
            if (host_usable) {
                applyPlatformRoute(route, ks, platform.?, &caps, false, "platform CDM host present");
            } else if (host_present) {
                route.route = core_mod.ROUTE_NONE;
                route.advertise = 0;
                route.init_data_types = ks.init_data_types;
                setReason(route, "platform CDM host missing required session functions or declared no usable scheme or session type; do not advertise");
            } else {
                route.route = core_mod.ROUTE_NONE;
                route.advertise = 0;
                route.init_data_types = ks.init_data_types;
                setReason(route, "platform CDM host not present; do not advertise");
            }
        },
        core_mod.ROUTE_CORE_OR_PLATFORM => {
            if (host_usable) {
                applyPlatformRoute(route, ks, platform.?, &caps, allow_wrapped_chinadrm != 0, "platform CDM host present (proprietary license)");
            } else if (allow_wrapped_chinadrm != 0) {
                applyCoreRoute(route, ks, if (host_present) "platform CDM host unusable; wrapped-license format in Illca-DRM core only" else "wrapped-license format in Illca-DRM core only");
            } else {
                route.route = core_mod.ROUTE_NONE;
                route.advertise = 0;
                route.init_data_types = ks.init_data_types;
                setReason(route, "no usable platform CDM host and wrapped format not enabled; do not advertise");
            }
        },
        else => return abi.ERR_UNSUPPORTED,
    }
    return abi.OK;
}

pub const PlatformDescriptor = extern struct {
    os_name: ?[*:0]const u8,
    mechanism: ?[*:0]const u8,
    keystore: ?[*:0]const u8,
    widevine_uuid: ?[*:0]const u8,
    widevine_via_host: c_int,
    playready_via_host: c_int,
    fairplay_via_host: c_int,
    chinadrm_via_host: c_int,
    keystore_alias: ?[*:0]const u8 = "illca-drm-kek-v1",
    keystore_wrap: ?[*:0]const u8 = null,
    keystore_sign: ?[*:0]const u8 = null,
    keystore_via_host: c_int = 0,
};

const widevine_uuid: [*:0]const u8 = "edef8ba9-79d6-4ace-a3c8-27dcd51d21ed";

const descriptor: PlatformDescriptor = blk: {
    if (builtin.abi.isAndroid()) {
        break :blk .{
            .os_name = "android",
            .mechanism = "Android MediaDrm via host (Widevine UUID, ChinaDRM/PlayReady plugins where present); MediaCodec secure decode",
            .keystore = "Android KeyStore (StrongBox/TEE where present)",
            .widevine_uuid = widevine_uuid,
            .widevine_via_host = 1,
            .playready_via_host = 1,
            .fairplay_via_host = 0,
            .chinadrm_via_host = 1,
            .keystore_wrap = "AES-128 key in Android KeyStore under the alias; host runs RFC 3394 wrap/unwrap with that key (PURPOSE_WRAP_KEY where available, otherwise a KEK wrapped by a KeyStore key and wrap_in_hardware=0)",
            .keystore_sign = "HmacSHA256 key in Android KeyStore under the alias with a sign suffix; host produces and verifies the 32-byte tag",
            .keystore_via_host = 1,
        };
    }
    break :blk switch (builtin.os.tag) {
        .windows => .{
            .os_name = "windows",
            .mechanism = "PlayReady via Media Foundation IMFContentDecryptionModule / Windows.Media.Protection.PlayReady host",
            .keystore = "CNG/BCrypt key storage provider, DPAPI at rest",
            .widevine_uuid = widevine_uuid,
            .widevine_via_host = 0,
            .playready_via_host = 1,
            .fairplay_via_host = 0,
            .chinadrm_via_host = 0,
            .keystore_wrap = "AES-128 key in a CNG key storage provider (TPM platform crypto provider where present); host runs RFC 3394 wrap/unwrap with that key",
            .keystore_sign = "HMAC-SHA256 key in CNG under the alias; host produces and verifies the 32-byte tag",
            .keystore_via_host = 1,
        },
        .macos => .{
            .os_name = "macos",
            .mechanism = "FairPlay Streaming via AVContentKeySession host; Widevine only via licensed CDM host",
            .keystore = "Keychain + Secure Enclave where available",
            .widevine_uuid = widevine_uuid,
            .widevine_via_host = 1,
            .playready_via_host = 0,
            .fairplay_via_host = 1,
            .chinadrm_via_host = 0,
            .keystore_wrap = "KEK in the Keychain (Secure Enclave keys are EC P-256 and cannot AES-KW, so wrap_in_hardware=0 unless the host wraps the KEK with an enclave-backed key)",
            .keystore_sign = "HMAC-SHA256 tag computed by the host with a Keychain-held key (sign_in_hardware=0); the 32-byte tag format has no asymmetric variant",
            .keystore_via_host = 1,
        },
        .ios, .tvos, .visionos => .{
            .os_name = "ios",
            .mechanism = "FairPlay Streaming via AVContentKeySession host where the embedding allows it; not a general web EME route on iOS",
            .keystore = "Keychain + Secure Enclave where available",
            .widevine_uuid = widevine_uuid,
            .widevine_via_host = 0,
            .playready_via_host = 0,
            .fairplay_via_host = 1,
            .chinadrm_via_host = 0,
            .keystore_wrap = "KEK in the Keychain (Secure Enclave keys are EC P-256 and cannot AES-KW, so wrap_in_hardware=0 unless the host wraps the KEK with an enclave-backed key)",
            .keystore_sign = "HMAC-SHA256 tag computed by the host with a Keychain-held key (sign_in_hardware=0); the 32-byte tag format has no asymmetric variant",
            .keystore_via_host = 1,
        },
        .linux => .{
            .os_name = "linux",
            .mechanism = "licensed Widevine CDM binary via host only (x86_64/aarch64); no OS CDM",
            .keystore = "kernel keyring or Secret Service where present, else app-private 0600 file feeding software device",
            .widevine_uuid = widevine_uuid,
            .widevine_via_host = 1,
            .playready_via_host = 0,
            .fairplay_via_host = 0,
            .chinadrm_via_host = 0,
            .keystore_wrap = "kernel keyring or Secret Service where present, otherwise an app-private 0600 file feeding the software device (wrap_in_hardware=0)",
            .keystore_sign = "HMAC-SHA256 tag computed by the host with the stored key (sign_in_hardware=0)",
            .keystore_via_host = 1,
        },
        else => .{
            .os_name = "other",
            .mechanism = "no OS CDM known; host-registered CDM only",
            .keystore = "app-private storage feeding software device",
            .widevine_uuid = widevine_uuid,
            .widevine_via_host = 0,
            .playready_via_host = 0,
            .fairplay_via_host = 0,
            .chinadrm_via_host = 0,
            .keystore_wrap = "app-private storage feeding the software device (wrap_in_hardware=0)",
            .keystore_sign = "HMAC-SHA256 tag computed by the host with the stored key (sign_in_hardware=0)",
            .keystore_via_host = 1,
        },
    };
};

pub export fn if_drm_platform_descriptor() callconv(.c) *const PlatformDescriptor {
    return &descriptor;
}

pub const KeystoreCaps = extern struct {
    present: c_int,
    hardware_backed: c_int,
    secure_element: c_int,
    attested: c_int,
    user_auth_required: c_int,
    wrap_in_hardware: c_int,
    sign_in_hardware: c_int,
    can_wrap: c_int,
    can_sign: c_int,
    name: [32]u8,
    mechanism: [96]u8,
};

pub const KeystoreHost = extern struct {
    ctx: ?*anyopaque,
    name: ?[*:0]const u8,
    probe: ?*const fn (?*anyopaque, [*:0]const u8, *KeystoreCaps) callconv(.c) c_int,
    unwrap_key: ?*const fn (?*anyopaque, [*:0]const u8, [*]const u8, [*]u8) callconv(.c) c_int,
    wrap_key: ?*const fn (?*anyopaque, [*:0]const u8, [*]const u8, [*]u8) callconv(.c) c_int,
    sign: ?*const fn (?*anyopaque, [*:0]const u8, [*]const u8, usize, [*]u8) callconv(.c) c_int,
    verify_signature: ?*const fn (?*anyopaque, [*:0]const u8, [*]const u8, usize, [*]const u8) callconv(.c) c_int,
    device_id: ?*const fn (?*anyopaque, [*]u8) callconv(.c) c_int,
};

pub const KeystoreDevice = extern struct {
    host: KeystoreHost,
    alias: [64]u8,
    caps: KeystoreCaps,
};

fn ksUnwrap(ctx: ?*anyopaque, wrapped: [*]const u8, key: [*]u8) callconv(.c) c_int {
    const state: *KeystoreDevice = @ptrCast(@alignCast(ctx orelse return core_mod.ERR_DEVICE));
    const f = state.host.unwrap_key orelse return core_mod.ERR_DEVICE;
    return f(state.host.ctx, @ptrCast(&state.alias), wrapped, key);
}

fn ksWrap(ctx: ?*anyopaque, key: [*]const u8, wrapped: [*]u8) callconv(.c) c_int {
    const state: *KeystoreDevice = @ptrCast(@alignCast(ctx orelse return core_mod.ERR_DEVICE));
    const f = state.host.wrap_key orelse return core_mod.ERR_DEVICE;
    return f(state.host.ctx, @ptrCast(&state.alias), key, wrapped);
}

fn ksSign(ctx: ?*anyopaque, data: [*]const u8, data_len: usize, signature: [*]u8) callconv(.c) c_int {
    const state: *KeystoreDevice = @ptrCast(@alignCast(ctx orelse return core_mod.ERR_DEVICE));
    const f = state.host.sign orelse return core_mod.ERR_DEVICE;
    return f(state.host.ctx, @ptrCast(&state.alias), data, data_len, signature);
}

fn ksVerify(ctx: ?*anyopaque, data: [*]const u8, data_len: usize, signature: [*]const u8) callconv(.c) c_int {
    const state: *KeystoreDevice = @ptrCast(@alignCast(ctx orelse return core_mod.ERR_DEVICE));
    const f = state.host.verify_signature orelse return core_mod.ERR_DEVICE;
    return f(state.host.ctx, @ptrCast(&state.alias), data, data_len, signature);
}

fn ksDeviceId(ctx: ?*anyopaque, out: [*]u8) callconv(.c) c_int {
    const state: *KeystoreDevice = @ptrCast(@alignCast(ctx orelse return core_mod.ERR_DEVICE));
    const f = state.host.device_id orelse return core_mod.ERR_DEVICE;
    return f(state.host.ctx, out);
}

pub export fn if_drm_keystore_device_init(host: ?*KeystoreHost, alias: ?[*:0]const u8, state: ?*KeystoreDevice, out: ?*core_mod.Device, caps_out: ?*KeystoreCaps) callconv(.c) c_int {
    const h = host orelse return abi.ERR_INVALID;
    const st = state orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(out, 0, @sizeOf(core_mod.Device));
    const probe = h.probe orelse return core_mod.ERR_DEVICE;
    if (h.unwrap_key == null or h.verify_signature == null or h.device_id == null) return core_mod.ERR_DEVICE;
    const alias_z: [*:0]const u8 = alias orelse "illca-drm-kek-v1";
    const alias_len = c.strlen(alias_z);
    if (alias_len == 0 or alias_len >= 64) return abi.ERR_INVALID;
    _ = c.memset(st, 0, @sizeOf(KeystoreDevice));
    st.host = h.*;
    _ = c.memcpy(&st.alias, alias_z, alias_len + 1);
    const rc = probe(h.ctx, @ptrCast(&st.alias), &st.caps);
    if (rc != abi.OK) {
        _ = c.memset(st, 0, @sizeOf(KeystoreDevice));
        return rc;
    }
    if (st.caps.present == 0) {
        _ = c.memset(st, 0, @sizeOf(KeystoreDevice));
        return core_mod.ERR_DEVICE;
    }
    st.caps.present = 1;
    st.caps.hardware_backed = if (st.caps.hardware_backed != 0) 1 else 0;
    st.caps.secure_element = if (st.caps.secure_element != 0) 1 else 0;
    st.caps.attested = if (st.caps.attested != 0) 1 else 0;
    st.caps.user_auth_required = if (st.caps.user_auth_required != 0) 1 else 0;
    st.caps.wrap_in_hardware = if (st.caps.wrap_in_hardware != 0) 1 else 0;
    st.caps.sign_in_hardware = if (st.caps.sign_in_hardware != 0) 1 else 0;
    st.caps.can_wrap = if (h.wrap_key != null) 1 else 0;
    st.caps.can_sign = if (h.sign != null) 1 else 0;
    if (st.caps.can_wrap == 0) st.caps.wrap_in_hardware = 0;
    if (st.caps.can_sign == 0) st.caps.sign_in_hardware = 0;
    st.caps.name[31] = 0;
    st.caps.mechanism[95] = 0;
    if (caps_out) |p| p.* = st.caps;
    o.* = .{
        .ctx = st,
        .unwrap_key = ksUnwrap,
        .wrap_key = if (h.wrap_key != null) ksWrap else null,
        .verify_signature = ksVerify,
        .sign = if (h.sign != null) ksSign else null,
        .device_id = ksDeviceId,
    };
    return abi.OK;
}

pub const EmeOptions = extern struct {
    create: ?*const core_mod.CreateOptions,
    storage: ?*const core_mod.Storage,
    issuers: ?[*]const core_mod.IssuerKey,
    issuer_count: usize,
    min_key_epoch: u32,
    issuers_v3: ?[*]const core_mod.IssuerKeyV3 = null,
    issuer_v3_count: usize = 0,
};

fn applyEmeIssuers(core: *core_mod.Core, options: ?*const EmeOptions) c_int {
    const opts = options orelse return abi.OK;
    if (opts.issuer_count == 0 and opts.issuer_v3_count == 0 and opts.min_key_epoch == 0) return abi.OK;
    if (opts.issuer_count > 0 or opts.min_key_epoch != 0) {
        const rc = core_mod.if_drm_core_set_issuers(core, opts.issuers, opts.issuer_count, opts.min_key_epoch);
        if (rc != abi.OK) return rc;
    }
    if (opts.issuer_v3_count > 0) {
        return core_mod.if_drm_core_set_issuers_v3(core, opts.issuers_v3, opts.issuer_v3_count, opts.min_key_epoch);
    }
    return abi.OK;
}

pub const Eme = struct {
    route: c_int,
    schemes: u32,
    ks: *const core_mod.KeySystem,
    platform: ?*PlatformHost,
    platform_session: ?*anyopaque,
    core: ?*core_mod.Core,
    session_id: [128]u8,
    closed: bool,
    removed: bool,
    session_type: u32,
    host: core_mod.Host,
    has_host: bool,
    pending_msg: ?[*]u8,
    pending_len: usize,
    pending_type: c_int,
    remove_drained: bool,
    platform_copy: PlatformHost = undefined,
    has_platform_copy: bool = false,
    ctx_retain: ?*const fn (?*anyopaque) callconv(.c) void = null,
    ctx_release: ?*const fn (?*anyopaque) callconv(.c) void = null,
    ctx_retained: bool = false,
    ctx_lifecycle_set: bool = false,
    last_time: u64 = 0,
    close_attempted: u32 = 0,
    close_rc: c_int = 0,
    remove_in_progress: u32 = 0,
    active_ops: u32 = 0,
    destroy_claimed: u32 = 0,
};

const OrphanSession = struct {
    host: PlatformHost,
    session: ?*anyopaque,
    used: bool,
    ctx_release: ?*const fn (?*anyopaque) callconv(.c) void = null,
    attempts: u8 = 0,
    next_retry_ms: i64 = 0,
    closing: bool = false,
    closing_since_ms: i64 = 0,
    gen: u64 = 0,
    registered_ms: i64 = 0,
};
var orphan_gen_counter: u64 = 0;
var orphan_sessions: [1024]OrphanSession = @splat(.{ .host = undefined, .session = null, .used = false });
var orphan_lock: u32 = 0;
var orphan_dropped: u32 = 0;
extern "c" fn sched_yield() c_int;
const OrphanTimespec = extern struct { sec: i64, nsec: i64 };
extern "c" fn clock_gettime(clk: c_int, ts: *OrphanTimespec) c_int;
var orphan_last_retry_ms: i64 = 0;
var orphan_retry_calls: u32 = 0;
var orphan_retry_active: bool = false;
var orphan_retry_started_ms: i64 = 0;
var orphan_force_window_ms: i64 = 0;
var orphan_force_count: u32 = 0;
fn orphanNowMs() i64 {
    var ts: OrphanTimespec = .{ .sec = 0, .nsec = 0 };
    const clk: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 6 else 1;
    if (clock_gettime(clk, &ts) != 0) return 0;
    return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
}
fn orphanLock() bool {
    var spins: usize = 0;
    var start_ms: i64 = 0;
    while (@cmpxchgWeak(u32, &orphan_lock, 0, 1, .acquire, .monotonic) != null) {
        spins += 1;
        if (spins % 1024 == 0) _ = sched_yield();
        if (spins >= 8192 and spins % 8192 == 0) {
            const now_ms = orphanNowMs();
            if (now_ms != 0) {
                if (start_ms == 0) start_ms = now_ms;
                if (now_ms - start_ms > 2000) return false;
            }
        }
        if (spins > 40000000) return false;
    }
    return true;
}
fn orphanDroppedInc() void {
    var cur = @atomicLoad(u32, &orphan_dropped, .monotonic);
    while (cur < 2000000000) {
        if (@cmpxchgWeak(u32, &orphan_dropped, cur, cur + 1, .monotonic, .monotonic)) |actual| {
            cur = actual;
        } else return;
    }
}
fn orphanUnlock() void {
    @atomicStore(u32, &orphan_lock, 0, .release);
}
fn emeCloseAttempted(e: *const Eme) bool {
    return @atomicLoad(u32, &e.close_attempted, .acquire) != 0;
}
fn emeClaimClose(e: *Eme) bool {
    return @cmpxchgStrong(u32, &e.close_attempted, 0, 1, .acq_rel, .acquire) == null;
}
fn emeSetCloseRc(e: *Eme, rc: c_int) void {
    @atomicStore(c_int, &e.close_rc, rc, .release);
}
fn emeGetCloseRc(e: *const Eme) c_int {
    return @atomicLoad(c_int, &e.close_rc, .acquire);
}
fn emeEnter(e: *Eme) bool {
    _ = @atomicRmw(u32, &e.active_ops, .Add, 1, .acq_rel);
    if (@atomicLoad(u32, &e.destroy_claimed, .acquire) != 0) {
        _ = @atomicRmw(u32, &e.active_ops, .Sub, 1, .acq_rel);
        return false;
    }
    return true;
}
fn emeLeave(e: *Eme) void {
    _ = @atomicRmw(u32, &e.active_ops, .Sub, 1, .acq_rel);
}
fn registerOrphan(host: *const PlatformHost, session: ?*anyopaque) void {
    registerOrphanEx(host, session, null, true, 0);
}
fn registerOrphanEx(host: *const PlatformHost, session: ?*anyopaque, ctx_release: ?*const fn (?*anyopaque) callconv(.c) void, allow_retry: bool, attempts: u8) void {
    const now_ms = orphanNowMs();
    registerOrphanDue(host, session, ctx_release, allow_retry, attempts, if (now_ms == 0) 1 else now_ms + 5000);
}
fn registerOrphanDue(host: *const PlatformHost, session: ?*anyopaque, ctx_release: ?*const fn (?*anyopaque) callconv(.c) void, allow_retry: bool, attempts: u8, next_retry_ms: i64) void {
    if (session == null) {
        if (ctx_release) |release_fn| release_fn(host.ctx);
        return;
    }
    var attempt: usize = 0;
    while (attempt < 5) : (attempt += 1) {
        if (!orphanLock()) {
            orphanDroppedInc();
            if (ctx_release) |release_fn| release_fn(host.ctx);
            return;
        }
        for (&orphan_sessions) |*slot| {
            if (slot.used and slot.session == session and slot.host.close_session == host.close_session) {
                const same_ctx = slot.host.ctx == host.ctx;
                if (same_ctx and slot.ctx_release == null and ctx_release != null) {
                    slot.ctx_release = ctx_release;
                    orphanUnlock();
                    return;
                }
                orphanUnlock();
                if (ctx_release) |release_fn| release_fn(host.ctx);
                return;
            }
        }
        for (&orphan_sessions) |*slot| {
            if (!slot.used) {
                slot.host = host.*;
                slot.session = session;
                slot.used = true;
                slot.ctx_release = ctx_release;
                slot.attempts = @min(attempts, 15);
                slot.next_retry_ms = next_retry_ms;
                slot.closing = false;
                slot.closing_since_ms = 0;
                slot.gen = 0;
                slot.registered_ms = orphanNowMs();
                orphanUnlock();
                return;
            }
        }
        var reclaim_release: ?*const fn (?*anyopaque) callconv(.c) void = null;
        var reclaim_ctx: ?*anyopaque = null;
        var reclaimed = false;
        const reclaim_now = orphanNowMs();
        var evict_idx: ?usize = null;
        var evict_attempts: u8 = 7;
        for (&orphan_sessions, 0..) |*slot, si| {
            if (slot.used and !slot.closing and slot.attempts > evict_attempts) {
                evict_attempts = slot.attempts;
                evict_idx = si;
            }
        }
        if (evict_idx == null and reclaim_now != 0) {
            var oldest_ms: i64 = 0;
            for (&orphan_sessions, 0..) |*slot, si| {
                if (slot.used and !slot.closing and slot.registered_ms > 1 and reclaim_now - slot.registered_ms > 600000) {
                    if (evict_idx == null or slot.registered_ms < oldest_ms) {
                        oldest_ms = slot.registered_ms;
                        evict_idx = si;
                    }
                }
            }
        }
        for (&orphan_sessions, 0..) |*slot, si| {
            const stale_closing = slot.used and slot.closing and reclaim_now != 0 and slot.closing_since_ms > 1 and reclaim_now - slot.closing_since_ms > 600000;
            if ((slot.used and !slot.closing and slot.attempts >= 15) or stale_closing or (evict_idx != null and evict_idx.? == si)) {
                if (!stale_closing) {
                    reclaim_release = slot.ctx_release;
                    reclaim_ctx = slot.host.ctx;
                }
                slot.used = false;
                slot.session = null;
                slot.ctx_release = null;
                slot.attempts = 0;
                slot.next_retry_ms = 0;
                slot.closing = false;
                slot.closing_since_ms = 0;
                slot.gen = 0;
                slot.registered_ms = 0;
                reclaimed = true;
                break;
            }
        }
        orphanUnlock();
        if (reclaimed) {
            orphanDroppedInc();
            if (reclaim_release) |release_fn| release_fn(reclaim_ctx);
            continue;
        }
        if (!allow_retry or attempt >= 4) break;
        const now_ms = orphanNowMs();
        if (now_ms == 0 and attempt >= 1) break;
        if (!orphanLock()) break;
        if (orphan_retry_active and (now_ms == 0 or orphan_retry_started_ms == 0 or now_ms - orphan_retry_started_ms < 120000)) {
            orphanUnlock();
            break;
        }
        if (now_ms != 0) {
            if (orphan_force_window_ms == 0 or now_ms - orphan_force_window_ms >= 1000) {
                orphan_force_window_ms = now_ms;
                orphan_force_count = 0;
            }
            if (orphan_force_count >= 8) {
                orphanUnlock();
                break;
            }
            orphan_force_count += 1;
            orphan_last_retry_ms = now_ms;
        }
        orphanUnlock();
        _ = retryOrphansNow(true);
    }
    orphanDroppedInc();
    if (ctx_release) |release_fn| release_fn(host.ctx);
}
fn closeOrOrphan(host: *const PlatformHost, session: ?*anyopaque) void {
    if (session == null) return;
    if (host.close_session) |close_fn| {
        if (close_fn(host.ctx, session) == abi.OK) return;
    }
    registerOrphan(host, session);
}
pub export fn if_drm_eme_retry_orphans() callconv(.c) c_int {
    const now_ms = orphanNowMs();
    if (!orphanLock()) return -1;
    const last = orphan_last_retry_ms;
    if (now_ms == 0) {
        orphan_retry_calls +%= 1;
        if (orphan_retry_calls % 64 != 0) {
            var pending: c_int = 0;
            for (&orphan_sessions) |*slot| {
                if (slot.used) pending += 1;
            }
            orphanUnlock();
            return pending;
        }
    }
    if (now_ms != 0 and last != 0 and now_ms - last < 5000) {
        var pending: c_int = 0;
        for (&orphan_sessions) |*slot| {
            if (slot.used) pending += 1;
        }
        orphanUnlock();
        return pending;
    }
    orphan_last_retry_ms = now_ms;
    orphanUnlock();
    return retryOrphansNow(false);
}
fn retryOrphansNow(force_one: bool) c_int {
    const start_ms = orphanNowMs();
    if (!orphanLock()) return -1;
    if (orphan_retry_active and (start_ms == 0 or orphan_retry_started_ms == 0 or start_ms - orphan_retry_started_ms < 120000)) {
        var pending: c_int = 0;
        for (&orphan_sessions) |*slot| {
            if (slot.used) pending += 1;
        }
        orphanUnlock();
        return pending;
    }
    orphan_retry_active = true;
    orphan_retry_started_ms = if (start_ms == 0) 1 else start_ms;
    const my_started_ms = orphan_retry_started_ms;
    orphanUnlock();
    defer {
        if (orphanLock()) {
            if (orphan_retry_started_ms == my_started_ms) orphan_retry_active = false;
            orphanUnlock();
        }
    }
    var now_ms = orphanNowMs();
    var force_idx: ?usize = null;
    if (force_one and orphanLock()) {
        var best_due: i64 = 0;
        for (&orphan_sessions, 0..) |*slot, si| {
            if (!slot.used or slot.closing) continue;
            if (force_idx == null or slot.next_retry_ms < best_due) {
                force_idx = si;
                best_due = slot.next_retry_ms;
            }
        }
        orphanUnlock();
    }
    var remaining: c_int = 0;
    var i: usize = 0;
    while (i < orphan_sessions.len) : (i += 1) {
        now_ms = orphanNowMs();
        if (!orphanLock()) return -1;
        if (!orphan_sessions[i].used) {
            orphanUnlock();
            continue;
        }
        if (orphan_sessions[i].closing) {
            if (now_ms != 0 and orphan_sessions[i].closing_since_ms > 1 and now_ms - orphan_sessions[i].closing_since_ms > 600000) {
                orphan_sessions[i].used = false;
                orphan_sessions[i].session = null;
                orphan_sessions[i].ctx_release = null;
                orphan_sessions[i].attempts = 0;
                orphan_sessions[i].next_retry_ms = 0;
                orphan_sessions[i].closing = false;
                orphan_sessions[i].closing_since_ms = 0;
                orphan_sessions[i].gen = 0;
                orphanUnlock();
                orphanDroppedInc();
                continue;
            }
            remaining += 1;
            orphanUnlock();
            continue;
        }
        if (start_ms != 0 and now_ms != 0 and now_ms - start_ms > 10000 and !(force_idx != null and force_idx.? == i)) {
            remaining += 1;
            orphanUnlock();
            continue;
        }
        const forced = force_idx != null and force_idx.? == i;
        if (!forced and ((now_ms != 0 and orphan_sessions[i].next_retry_ms > now_ms) or (now_ms == 0 and orphan_sessions[i].next_retry_ms != 0))) {
            remaining += 1;
            orphanUnlock();
            continue;
        }
        const host = orphan_sessions[i].host;
        const session = orphan_sessions[i].session;
        const ctx_release = orphan_sessions[i].ctx_release;
        const attempts = orphan_sessions[i].attempts;
        orphan_gen_counter +%= 1;
        if (orphan_gen_counter == 0) orphan_gen_counter = 1;
        const my_gen = orphan_gen_counter;
        orphan_sessions[i].gen = my_gen;
        orphan_sessions[i].closing = true;
        orphan_sessions[i].closing_since_ms = if (now_ms == 0) 1 else now_ms;
        orphanUnlock();
        var closed = false;
        if (host.close_session) |close_fn| closed = close_fn(host.ctx, session) == abi.OK;
        if (!closed and attempts < 15) {
            const shift: u6 = @intCast(@min(attempts, 4));
            const backoff_ms: i64 = @min(@as(i64, 5000) << shift, 60000);
            const after_ms = orphanNowMs();
            const due: i64 = if (after_ms == 0) 1 else after_ms + backoff_ms;
            var still_mine = false;
            if (orphanLock()) {
                if (orphan_sessions[i].used and orphan_sessions[i].session == session and orphan_sessions[i].gen == my_gen) {
                    still_mine = true;
                    orphan_sessions[i].closing = false;
                    orphan_sessions[i].closing_since_ms = 0;
                    orphan_sessions[i].attempts = attempts + 1;
                    orphan_sessions[i].next_retry_ms = due;
                }
                orphanUnlock();
            }
            if (still_mine) remaining += 1;
            continue;
        }
        var still_mine = false;
        if (orphanLock()) {
            if (orphan_sessions[i].used and orphan_sessions[i].session == session and orphan_sessions[i].gen == my_gen) {
                still_mine = true;
                orphan_sessions[i].used = false;
                orphan_sessions[i].session = null;
                orphan_sessions[i].ctx_release = null;
                orphan_sessions[i].attempts = 0;
                orphan_sessions[i].next_retry_ms = 0;
                orphan_sessions[i].closing = false;
                orphan_sessions[i].closing_since_ms = 0;
                orphan_sessions[i].gen = 0;
            }
            orphanUnlock();
        }
        if (still_mine) {
            if (!closed) orphanDroppedInc();
            if (ctx_release) |release_fn| release_fn(host.ctx);
        }
    }
    return remaining;
}
fn bindPlatformCopy(eme: *Eme, platform: ?*PlatformHost) void {
    if (platform) |h| {
        eme.platform_copy = h.*;
        eme.has_platform_copy = true;
        eme.platform = &eme.platform_copy;
    } else {
        eme.has_platform_copy = false;
        eme.platform = null;
    }
}

var platform_session_counter: u32 = 0;

fn assignPlatformSessionId(eme: *Eme) void {
    if (eme.platform) |h| {
        if (h.session_id) |f| {
            var len: usize = 0;
            if (f(h.ctx, eme.platform_session, &eme.session_id, eme.session_id.len, &len) == abi.OK and len > 0 and len < eme.session_id.len) {
                eme.session_id[len] = 0;
                return;
            }
        }
    }
    const n = @atomicRmw(u32, &platform_session_counter, .Add, 1, .monotonic) +% 1;
    _ = c.snprintf(@ptrCast(&eme.session_id), eme.session_id.len, "platform-%u", n);
}

fn validEmeRequest(route: *const Route, session_type: u32, init_data_type: c_int) bool {
    if (session_type == 0 or (session_type & (session_type - 1)) != 0) return false;
    if ((route.session_types & session_type) != session_type) return false;
    const mask: u32 = switch (init_data_type) {
        0 => core_mod.INIT_MASK_CENC,
        1 => core_mod.INIT_MASK_KEYIDS,
        2 => core_mod.INIT_MASK_WEBM,
        else => 0,
    };
    return mask != 0 and (route.init_data_types & mask) == mask;
}

fn coreDeviceUsable(ks: *const core_mod.KeySystem, device: ?*core_mod.Device, session_type: u32) bool {
    if ((ks.caps & core_mod.CAP_WRAPPED_LICENSE) == 0) return true;
    const dev = device orelse return false;
    if (dev.unwrap_key == null or dev.verify_signature == null) return false;
    if ((session_type & (core_mod.SESSION_PERSISTENT_LICENSE | core_mod.SESSION_PERSISTENT_USAGE_RECORD)) != 0 and dev.sign == null) return false;
    return true;
}

fn coreFallbackEligible(ks: *const core_mod.KeySystem, allow_wrapped_chinadrm: c_int, device: ?*core_mod.Device, session_type: u32, init_data_type: c_int) bool {
    if (ks.route_kind != core_mod.ROUTE_CORE_OR_PLATFORM or allow_wrapped_chinadrm == 0) return false;
    if ((ks.session_types & session_type) != session_type) return false;
    const mask: u32 = switch (init_data_type) {
        0 => core_mod.INIT_MASK_CENC,
        1 => core_mod.INIT_MASK_KEYIDS,
        2 => core_mod.INIT_MASK_WEBM,
        else => 0,
    };
    if (mask == 0 or (ks.init_data_types & mask) != mask) return false;
    return coreDeviceUsable(ks, device, session_type);
}

fn normalizeMessageType(message_type: c_int) c_int {
    return if (message_type >= 0 and message_type <= 3) message_type else -1;
}

fn fireHostMessage(e: *Eme, message_type: c_int, message: [*]const u8, message_len: usize) void {
    if (message_len == 0 or !e.has_host or message_type < 0) return;
    if (e.host.on_session_message) |cb| cb(e.host.ctx, @ptrCast(&e.session_id), message_type, message, message_len);
}

pub export fn if_drm_eme_open(key_system: ?[*:0]const u8, platform: ?*PlatformHost, device: ?*core_mod.Device, host: ?*const core_mod.Host, allow_wrapped_chinadrm: c_int, now: u64, session_type: u32, init_data_type: c_int, init_data: ?[*]const u8, init_data_len: usize, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int, route_out: ?*Route, error_out: ?*c_int) callconv(.c) ?*Eme {
    return if_drm_eme_open_ex(key_system, platform, device, host, null, allow_wrapped_chinadrm, now, session_type, init_data_type, init_data, init_data_len, message_out, message_cap, message_len, message_type, route_out, error_out);
}

pub export fn if_drm_eme_open_ex(key_system: ?[*:0]const u8, platform: ?*PlatformHost, device: ?*core_mod.Device, host: ?*const core_mod.Host, options: ?*const EmeOptions, allow_wrapped_chinadrm: c_int, now: u64, session_type: u32, init_data_type: c_int, init_data: ?[*]const u8, init_data_len: usize, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int, route_out: ?*Route, error_out: ?*c_int) callconv(.c) ?*Eme {
    _ = if_drm_eme_retry_orphans();
    if (message_len) |p| p.* = 0;
    if (message_type) |p| p.* = 0;
    if (route_out) |p| _ = c.memset(p, 0, @sizeOf(Route));
    if (error_out) |p| p.* = abi.OK;
    const name = key_system orelse {
        if (error_out) |p| p.* = abi.ERR_INVALID;
        return null;
    };
    const init = init_data orelse {
        if (error_out) |p| p.* = abi.ERR_INVALID;
        return null;
    };
    const msg = message_out orelse {
        if (error_out) |p| p.* = core_mod.ERR_BUFFER;
        return null;
    };
    if (init_data_len == 0 or init_data_len > 1048576 or message_cap == 0 or message_cap > 1048576) {
        if (error_out) |p| p.* = abi.ERR_INVALID;
        return null;
    }
    var route: Route = undefined;
    const rrc = if_drm_route(name, platform, allow_wrapped_chinadrm, &route);
    if (route_out) |p| p.* = route;
    if (rrc != abi.OK) {
        if (error_out) |p| p.* = rrc;
        return null;
    }
    if (route.route == core_mod.ROUTE_NONE) {
        if (error_out) |p| p.* = core_mod.ERR_NO_ROUTE;
        return null;
    }
    if (!validEmeRequest(&route, session_type, init_data_type)) {
        if (error_out) |p| p.* = abi.ERR_UNSUPPORTED;
        return null;
    }
    const ks = core_mod.if_drm_key_system_find(name).?;
    const eme = abi.create(Eme) orelse {
        if (error_out) |p| p.* = abi.ERR_OOM;
        return null;
    };
    eme.ks = ks;
    eme.last_time = now;
    eme.close_attempted = 0;
    eme.close_rc = abi.OK;
    bindPlatformCopy(eme, platform);
    eme.has_host = host != null;
    if (host) |h| eme.host = h.*;
    eme.route = route.route;
    eme.schemes = route.schemes;
    eme.session_type = session_type;
    var msg_len: usize = 0;
    var msg_type: c_int = 0;
    if (route.route == core_mod.ROUTE_PLATFORM) {
        const h = eme.platform.?;
        const open_fn = h.open_session orelse {
            abi.destroy(eme);
            if (error_out) |p| p.* = core_mod.ERR_NO_ROUTE;
            return null;
        };
        var session: ?*anyopaque = null;
        const rc = open_fn(h.ctx, ks.key_system.?, session_type, init_data_type, init, init_data_len, &session, msg, message_cap, &msg_len, &msg_type);
        if (rc == abi.OK and msg_len > message_cap) {
            closeOrOrphan(h, session);
            abi.destroy(eme);
            if (message_len) |p| p.* = msg_len;
            if (error_out) |p| p.* = core_mod.ERR_BUFFER;
            return null;
        }
        if (rc == abi.OK and session == null) {
            abi.destroy(eme);
            if (error_out) |p| p.* = core_mod.ERR_DEVICE;
            return null;
        }
        if (rc == abi.OK) {
            eme.platform_session = session;
            assignPlatformSessionId(eme);
            if (message_len) |p| p.* = msg_len;
            msg_type = normalizeMessageType(msg_type);
            if (message_type) |p| p.* = msg_type;
            if (error_out) |p| p.* = abi.OK;
            fireHostMessage(eme, msg_type, msg, msg_len);
            return eme;
        }
        closeOrOrphan(h, session);
        const fallback_rc = rc == core_mod.ERR_NO_ROUTE or rc == abi.ERR_UNSUPPORTED or rc == core_mod.ERR_DEVICE;
        if (!fallback_rc or !coreFallbackEligible(ks, allow_wrapped_chinadrm, device, session_type, init_data_type)) {
            abi.destroy(eme);
            if (message_len) |p| p.* = msg_len;
            if (error_out) |p| p.* = rc;
            return null;
        }
        eme.route = core_mod.ROUTE_CORE;
        eme.schemes = ks.schemes;
        if (route_out) |p| applyCoreRoute(p, ks, "platform session failed; wrapped-license core fallback");
    }
    if (!coreDeviceUsable(ks, device, session_type)) {
        abi.destroy(eme);
        if (error_out) |p| p.* = core_mod.ERR_DEVICE;
        return null;
    }
    const core = core_mod.if_drm_core_new(name, host, device, now) orelse {
        abi.destroy(eme);
        if (error_out) |p| p.* = abi.ERR_UNSUPPORTED;
        return null;
    };
    eme.core = core;
    var create_options: ?*const core_mod.CreateOptions = null;
    {
        const irc = applyEmeIssuers(core, options);
        if (irc != abi.OK) {
            core_mod.if_drm_core_destroy(core);
            abi.destroy(eme);
            if (error_out) |p| p.* = irc;
            return null;
        }
    }
    if (options) |opts| {
        create_options = opts.create;
        if (opts.storage) |storage| {
            const src2 = core_mod.if_drm_core_set_storage(core, storage);
            if (src2 != abi.OK) {
                core_mod.if_drm_core_destroy(core);
                abi.destroy(eme);
                if (error_out) |p| p.* = src2;
                return null;
            }
        }
    }
    var sid: [24]u8 = @splat(0);
    const rc = core_mod.if_drm_core_create_session_ex(core, session_type, init_data_type, init, init_data_len, create_options, &sid, 24, msg, message_cap, &msg_len, &msg_type);
    if (rc != abi.OK) {
        core_mod.if_drm_core_destroy(core);
        abi.destroy(eme);
        if (message_len) |p| p.* = msg_len;
        if (error_out) |p| p.* = rc;
        return null;
    }
    _ = c.memcpy(&eme.session_id, &sid, c.strlen(@ptrCast(&sid)) + 1);
    if (message_len) |p| p.* = msg_len;
    if (message_type) |p| p.* = msg_type;
    if (error_out) |p| p.* = abi.OK;
    return eme;
}

pub export fn if_drm_eme_route(eme: ?*const Eme) callconv(.c) c_int {
    const e = eme orelse return core_mod.ROUTE_NONE;
    return e.route;
}

pub export fn if_drm_eme_session_id(eme: ?*const Eme) callconv(.c) ?[*:0]const u8 {
    const e = eme orelse return null;
    return @ptrCast(&e.session_id);
}

pub export fn if_drm_eme_session_type(eme: ?*const Eme) callconv(.c) u32 {
    const e = eme orelse return 0;
    return e.session_type;
}

pub export fn if_drm_eme_set_time(eme: ?*Eme, now: u64) callconv(.c) void {
    const e = eme orelse return;
    if (now > e.last_time) e.last_time = now;
    if (e.core) |core| core_mod.if_drm_core_set_time(core, e.last_time);
}

pub export fn if_drm_eme_set_verify_options(eme: ?*Eme, options: ?*const core_mod.VerifyOptions) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    const core = e.core orelse return abi.ERR_UNSUPPORTED;
    return core_mod.if_drm_core_set_verify_options(core, options);
}

fn pollPlatformMessage(e: *Eme) void {
    const h = e.platform orelse return;
    const poll = h.poll_message orelse return;
    var delivered: usize = 0;
    while (delivered < 16) : (delivered += 1) {
        var buf: [8192]u8 = undefined;
        var len: usize = 0;
        var msg_type: c_int = 0;
        var rc = poll(h.ctx, e.platform_session, &buf, buf.len, &len, &msg_type);
        if (rc == core_mod.ERR_BUFFER and len > buf.len and len <= 1024 * 1024) {
            const heap: [*]u8 = @ptrCast(c.malloc(len) orelse return);
            defer c.free(heap);
            var len2: usize = 0;
            rc = poll(h.ctx, e.platform_session, heap, len, &len2, &msg_type);
            if (rc != abi.OK or len2 == 0 or len2 > len) return;
            if (e.has_host) {
                if (e.host.on_session_message) |cb| cb(e.host.ctx, @ptrCast(&e.session_id), normalizeMessageType(msg_type), heap, len2);
            }
            continue;
        }
        if (rc != abi.OK or len == 0 or len > buf.len) return;
        if (e.has_host) {
            if (e.host.on_session_message) |cb| cb(e.host.ctx, @ptrCast(&e.session_id), normalizeMessageType(msg_type), &buf, len);
        }
    }
}

pub export fn if_drm_eme_update(eme: ?*Eme, response: ?[*]const u8, response_len: usize) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    if (!emeEnter(e)) return abi.ERR_INVALID;
    defer emeLeave(e);
    const resp = response orelse return abi.ERR_INVALID;
    if (response_len == 0 or response_len > 1048576) return abi.ERR_INVALID;
    if (e.closed or e.removed or emeCloseAttempted(e)) return abi.ERR_INVALID;
    if (e.route == core_mod.ROUTE_PLATFORM) {
        const h = e.platform orelse return core_mod.ERR_NO_ROUTE;
        const f = h.update_session orelse return abi.ERR_UNSUPPORTED;
        const rc = f(h.ctx, e.platform_session, resp, response_len);
        if (rc == abi.OK) pollPlatformMessage(e);
        return rc;
    }
    const core = e.core orelse return abi.ERR_INVALID;
    return core_mod.if_drm_core_update_session(core, @ptrCast(&e.session_id), resp, response_len);
}

pub export fn if_drm_eme_close(eme: ?*Eme) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    if (!emeEnter(e)) return abi.ERR_INVALID;
    defer emeLeave(e);
    return emeCloseInner(e);
}
fn emeCloseInner(e: *Eme) c_int {
    if (e.closed or e.removed) return abi.OK;
    if (e.route == core_mod.ROUTE_PLATFORM) {
        const h = e.platform orelse return core_mod.ERR_NO_ROUTE;
        const f = h.close_session orelse return abi.ERR_UNSUPPORTED;
        if (!emeClaimClose(e)) return emeGetCloseRc(e);
        emeSetCloseRc(e, abi.ERR_IO);
        const rc = f(h.ctx, e.platform_session);
        emeSetCloseRc(e, rc);
        if (rc == abi.OK) e.closed = true;
        return rc;
    }
    const core = e.core orelse return abi.ERR_INVALID;
    if (!emeClaimClose(e)) return emeGetCloseRc(e);
    emeSetCloseRc(e, abi.ERR_IO);
    if ((e.session_type & (core_mod.SESSION_PERSISTENT_LICENSE | core_mod.SESSION_PERSISTENT_USAGE_RECORD)) != 0) {
        const rc = core_mod.if_drm_core_flush_session(core, @ptrCast(&e.session_id));
        if (rc != abi.OK and rc != core_mod.ERR_NO_KEY) {
            emeSetCloseRc(e, rc);
            return rc;
        }
        if (e.has_host) {
            if (e.host.on_keys_change) |cb| {
                var entries: [16]core_mod.KeyStatusEntry = undefined;
                var count: usize = 0;
                if (core_mod.if_drm_core_session_keys(core, @ptrCast(&e.session_id), &entries, 16, &count) == abi.OK) {
                    var i: usize = 0;
                    while (i < count) : (i += 1) cb(e.host.ctx, @ptrCast(&e.session_id), &entries[i].kid, entries[i].kid_len, 6);
                }
            }
        }
        _ = core_mod.if_drm_core_wipe_session_keys(core, @ptrCast(&e.session_id));
        e.closed = true;
        emeSetCloseRc(e, abi.OK);
        return abi.OK;
    }
    const rc = core_mod.if_drm_core_close_session(core, @ptrCast(&e.session_id));
    emeSetCloseRc(e, rc);
    if (rc == abi.OK) e.closed = true;
    return rc;
}

pub export fn if_drm_eme_remove(eme: ?*Eme) callconv(.c) c_int {
    return if_drm_eme_remove_ex(eme, null, 0, null, null);
}

fn deliverPending(e: *Eme, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int) c_int {
    if (message_len) |p| p.* = e.pending_len;
    if (message_type) |p| p.* = e.pending_type;
    if (e.pending_len == 0) return abi.OK;
    if (message_out) |o| {
        if (message_cap < e.pending_len) return core_mod.ERR_BUFFER;
        _ = c.memcpy(o, e.pending_msg.?, e.pending_len);
    } else if (e.has_host and e.host.on_session_message != null) {
        e.host.on_session_message.?(e.host.ctx, @ptrCast(&e.session_id), e.pending_type, e.pending_msg.?, e.pending_len);
    } else {
        return abi.OK;
    }
    c.free(e.pending_msg);
    e.pending_msg = null;
    e.pending_len = 0;
    return abi.OK;
}

fn pollRemoveMessage(e: *Eme) c_int {
    if (e.remove_drained or e.pending_msg != null) return abi.OK;
    const h = e.platform orelse {
        e.remove_drained = true;
        return abi.OK;
    };
    const poll = h.poll_message orelse {
        e.remove_drained = true;
        return abi.OK;
    };
    var buf: [8192]u8 = undefined;
    var len: usize = 0;
    var msg_type: c_int = 2;
    var prc = poll(h.ctx, e.platform_session, &buf, buf.len, &len, &msg_type);
    if (prc == core_mod.ERR_BUFFER and len > buf.len and len <= 1024 * 1024) {
        const heap: [*]u8 = @ptrCast(c.malloc(len) orelse return abi.ERR_OOM);
        var len2: usize = 0;
        prc = poll(h.ctx, e.platform_session, heap, len, &len2, &msg_type);
        if (prc == abi.ERR_NOT_FOUND or (prc == abi.OK and len2 == 0)) {
            c.free(heap);
            e.remove_drained = true;
            return abi.OK;
        }
        if (prc != abi.OK or len2 > len) {
            c.free(heap);
            return if (prc != abi.OK) prc else core_mod.ERR_BUFFER;
        }
        e.pending_msg = heap;
        e.pending_len = len2;
        e.pending_type = normalizeMessageType(msg_type);
        return abi.OK;
    }
    if (prc == abi.OK and len > 0 and len <= buf.len) {
        const heap: [*]u8 = @ptrCast(c.malloc(len) orelse return abi.ERR_OOM);
        _ = c.memcpy(heap, &buf, len);
        e.pending_msg = heap;
        e.pending_len = len;
        e.pending_type = normalizeMessageType(msg_type);
        return abi.OK;
    }
    if (prc == abi.OK or prc == abi.ERR_NOT_FOUND) {
        e.remove_drained = true;
        return abi.OK;
    }
    return prc;
}

pub export fn if_drm_eme_remove_ex(eme: ?*Eme, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    if (message_len) |p| p.* = 0;
    if (message_type) |p| p.* = 2;
    if (!emeEnter(e)) return abi.ERR_INVALID;
    defer emeLeave(e);
    if (@cmpxchgStrong(u32, &e.remove_in_progress, 0, 1, .acq_rel, .acquire) != null) return abi.ERR_IO;
    defer @atomicStore(u32, &e.remove_in_progress, 0, .release);
    if (e.route == core_mod.ROUTE_PLATFORM) {
        if (!e.removed) {
            const h = e.platform orelse return core_mod.ERR_NO_ROUTE;
            const f = h.remove_session orelse return abi.ERR_UNSUPPORTED;
            const rc = f(h.ctx, e.platform_session);
            if (rc != abi.OK) return rc;
            e.removed = true;
            e.closed = true;
        }
        const prc = pollRemoveMessage(e);
        if (prc != abi.OK) return prc;
        return deliverPending(e, message_out, message_cap, message_len, message_type);
    }
    if (e.pending_msg != null or e.removed) return deliverPending(e, message_out, message_cap, message_len, message_type);
    const core = e.core orelse return abi.ERR_INVALID;
    if (e.closed and (e.session_type & (core_mod.SESSION_PERSISTENT_LICENSE | core_mod.SESSION_PERSISTENT_USAGE_RECORD)) == 0) {
        e.removed = true;
        return abi.OK;
    }
    const rc = core_mod.if_drm_core_remove_session_ex(core, @ptrCast(&e.session_id), message_out, message_cap, message_len, message_type);
    if (rc == abi.OK) {
        e.removed = true;
        e.closed = true;
    }
    return rc;
}

pub export fn if_drm_eme_set_issuers(eme: ?*Eme, issuers: ?[*]const core_mod.IssuerKey, issuer_count: usize, min_key_epoch: u32) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    const core = e.core orelse return abi.ERR_UNSUPPORTED;
    return core_mod.if_drm_core_set_issuers(core, issuers, issuer_count, min_key_epoch);
}

pub export fn if_drm_eme_set_issuers_v3(eme: ?*Eme, issuers: ?[*]const core_mod.IssuerKeyV3, issuer_count: usize, min_key_epoch: u32) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    const core = e.core orelse return abi.ERR_UNSUPPORTED;
    return core_mod.if_drm_core_set_issuers_v3(core, issuers, issuer_count, min_key_epoch);
}

pub export fn if_drm_eme_apply_trust_list(eme: ?*Eme, root_sig_alg: c_int, root_public_key: ?[*]const u8, root_public_key_len: usize, blob: ?[*]const u8, blob_len: usize, now: u64, min_generation: u64, info_out: ?*core_mod.TrustListInfo) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    const core = e.core orelse return abi.ERR_UNSUPPORTED;
    return core_mod.if_drm_core_apply_trust_list(core, root_sig_alg, root_public_key, root_public_key_len, blob, blob_len, now, min_generation, info_out);
}








pub export fn if_drm_eme_set_storage(eme: ?*Eme, storage: ?*const core_mod.Storage) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    const core = e.core orelse return abi.ERR_UNSUPPORTED;
    return core_mod.if_drm_core_set_storage(core, storage);
}

pub export fn if_drm_eme_load(key_system: ?[*:0]const u8, platform: ?*PlatformHost, device: ?*core_mod.Device, host: ?*const core_mod.Host, storage: ?*const core_mod.Storage, allow_wrapped_chinadrm: c_int, now: u64, session_id: ?[*:0]const u8, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int, route_out: ?*Route, error_out: ?*c_int) callconv(.c) ?*Eme {
    return if_drm_eme_load_ex(key_system, platform, device, host, storage, null, allow_wrapped_chinadrm, now, session_id, message_out, message_cap, message_len, message_type, route_out, error_out);
}

pub export fn if_drm_eme_load_ex(key_system: ?[*:0]const u8, platform: ?*PlatformHost, device: ?*core_mod.Device, host: ?*const core_mod.Host, storage_in: ?*const core_mod.Storage, options: ?*const EmeOptions, allow_wrapped_chinadrm: c_int, now: u64, session_id: ?[*:0]const u8, message_out: ?[*]u8, message_cap: usize, message_len: ?*usize, message_type: ?*c_int, route_out: ?*Route, error_out: ?*c_int) callconv(.c) ?*Eme {
    const storage = storage_in orelse if (options) |o| o.storage else null;
    if (message_len) |p| p.* = 0;
    if (message_type) |p| p.* = 0;
    if (route_out) |p| _ = c.memset(p, 0, @sizeOf(Route));
    if (error_out) |p| p.* = abi.OK;
    const name = key_system orelse {
        if (error_out) |p| p.* = abi.ERR_INVALID;
        return null;
    };
    const sid = session_id orelse {
        if (error_out) |p| p.* = abi.ERR_INVALID;
        return null;
    };
    if (c.strlen(sid) == 0 or c.strlen(sid) >= 128) {
        if (error_out) |p| p.* = abi.ERR_INVALID;
        return null;
    }
    var route: Route = undefined;
    const rrc = if_drm_route(name, platform, allow_wrapped_chinadrm, &route);
    if (route_out) |p| p.* = route;
    if (rrc != abi.OK) {
        if (error_out) |p| p.* = rrc;
        return null;
    }
    if (route.route == core_mod.ROUTE_NONE) {
        if (error_out) |p| p.* = core_mod.ERR_NO_ROUTE;
        return null;
    }
    const ks = core_mod.if_drm_key_system_find(name).?;
    const core_load_eligible = storage != null and c.strlen(sid) < 24 and
        coreDeviceUsable(ks, device, core_mod.SESSION_PERSISTENT_LICENSE);
    const fallback_eligible = ks.route_kind == core_mod.ROUTE_CORE_OR_PLATFORM and
        allow_wrapped_chinadrm != 0 and core_load_eligible;
    if (route.route == core_mod.ROUTE_CORE and route.persistent == 0) {
        if (error_out) |p| p.* = abi.ERR_UNSUPPORTED;
        return null;
    }
    const eme = abi.create(Eme) orelse {
        if (error_out) |p| p.* = abi.ERR_OOM;
        return null;
    };
    eme.ks = ks;
    eme.last_time = now;
    eme.close_attempted = 0;
    eme.close_rc = abi.OK;
    bindPlatformCopy(eme, platform);
    eme.has_host = host != null;
    if (host) |h| eme.host = h.*;
    eme.route = route.route;
    eme.schemes = route.schemes;
    eme.session_type = core_mod.SESSION_PERSISTENT_LICENSE;
    _ = c.memcpy(&eme.session_id, sid, c.strlen(sid) + 1);
    var dummy: [1]u8 = .{0};
    const msg: [*]u8 = message_out orelse &dummy;
    const msg_cap: usize = if (message_out != null) message_cap else 0;
    var msg_len: usize = 0;
    var msg_type: c_int = 0;
    if (route.route == core_mod.ROUTE_PLATFORM) {
        const h = eme.platform.?;
        if (route.persistent != 0 and h.load_session != null) {
            const load_fn = h.load_session.?;
            var session: ?*anyopaque = null;
            const rc = load_fn(h.ctx, ks.key_system.?, sid, &session, msg, msg_cap, &msg_len, &msg_type);
            if (rc == abi.OK and msg_len > msg_cap) {
                closeOrOrphan(h, session);
                abi.destroy(eme);
                if (message_len) |p| p.* = msg_len;
                if (error_out) |p| p.* = core_mod.ERR_BUFFER;
                return null;
            }
            if (rc == abi.OK and session == null) {
                abi.destroy(eme);
                if (error_out) |p| p.* = core_mod.ERR_DEVICE;
                return null;
            }
            if (rc == abi.OK) {
                eme.platform_session = session;
                msg_type = normalizeMessageType(msg_type);
                if (message_len) |p| p.* = msg_len;
                if (message_type) |p| p.* = msg_type;
                if (error_out) |p| p.* = abi.OK;
                fireHostMessage(eme, msg_type, msg, msg_len);
                return eme;
            }
            closeOrOrphan(h, session);
            const fallback_rc = rc == core_mod.ERR_NO_ROUTE or rc == abi.ERR_UNSUPPORTED or rc == core_mod.ERR_DEVICE;
            if (!fallback_rc or !fallback_eligible) {
                abi.destroy(eme);
                if (message_len) |p| p.* = msg_len;
                if (error_out) |p| p.* = rc;
                return null;
            }
            eme.route = core_mod.ROUTE_CORE;
            eme.schemes = ks.schemes;
            if (route_out) |p| applyCoreRoute(p, ks, "platform load failed; wrapped-license core load");
        } else if (!fallback_eligible) {
            abi.destroy(eme);
            if (error_out) |p| p.* = abi.ERR_UNSUPPORTED;
            return null;
        } else {
            eme.route = core_mod.ROUTE_CORE;
            eme.schemes = ks.schemes;
            if (route_out) |p| applyCoreRoute(p, ks, "wrapped-license core load");
        }
    }
    if (c.strlen(sid) >= 24) {
        abi.destroy(eme);
        if (error_out) |p| p.* = abi.ERR_INVALID;
        return null;
    }
    const st = storage orelse {
        abi.destroy(eme);
        if (error_out) |p| p.* = core_mod.ERR_STORAGE;
        return null;
    };
    if (!coreDeviceUsable(ks, device, core_mod.SESSION_PERSISTENT_LICENSE)) {
        abi.destroy(eme);
        if (error_out) |p| p.* = core_mod.ERR_DEVICE;
        return null;
    }
    const core = core_mod.if_drm_core_new(name, host, device, now) orelse {
        abi.destroy(eme);
        if (error_out) |p| p.* = abi.ERR_UNSUPPORTED;
        return null;
    };
    eme.core = core;
    var rc = core_mod.if_drm_core_set_storage(core, st);
    if (rc == abi.OK) rc = applyEmeIssuers(core, options);
    if (rc == abi.OK) rc = core_mod.if_drm_core_load_session(core, sid);
    if (rc != abi.OK) {
        core_mod.if_drm_core_destroy(core);
        abi.destroy(eme);
        if (error_out) |p| p.* = rc;
        return null;
    }
    _ = core_mod.if_drm_core_session_type(core, sid, &eme.session_type);
    if (message_len) |p| p.* = 0;
    if (message_type) |p| p.* = 0;
    if (error_out) |p| p.* = abi.OK;
    return eme;
}

pub export fn if_drm_eme_decrypt(eme: ?*Eme, kid: ?[*]const u8, kid_len: usize, iv: ?[*]const u8, iv_len: usize, scheme: u32, crypt_byte_block: u32, skip_byte_block: u32, input: ?[*]const u8, out: ?[*]u8, len: usize, subsamples: ?[*]const core_mod.Subsample, subsample_count: usize) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    if (!emeEnter(e)) return abi.ERR_INVALID;
    defer emeLeave(e);
    if (e.closed or e.removed or emeCloseAttempted(e)) return abi.ERR_INVALID;
    if (len == 0 and subsample_count == 0) return abi.OK;
    if (scheme != core_mod.SCHEME_CENC and scheme != core_mod.SCHEME_CBCS) return abi.ERR_INVALID;
    if ((e.schemes & scheme) != scheme) return abi.ERR_UNSUPPORTED;
    if (subsample_count > 1000000) return abi.ERR_INVALID;
    if (kid_len == 0 or kid_len > 64) return abi.ERR_INVALID;
    if (iv_len != 8 and iv_len != 16) return abi.ERR_INVALID;
    if (scheme == core_mod.SCHEME_CENC and (crypt_byte_block != 0 or skip_byte_block != 0)) return abi.ERR_INVALID;
    if (scheme == core_mod.SCHEME_CBCS and (crypt_byte_block == 0 or crypt_byte_block > 255 or skip_byte_block > 255)) return abi.ERR_INVALID;
    if (subsample_count > 0) {
        const subs = subsamples orelse return abi.ERR_INVALID;
        var total: usize = 0;
        var si: usize = 0;
        while (si < subsample_count) : (si += 1) {
            if (subs[si].clear_bytes > len - total) return abi.ERR_INVALID;
            total += subs[si].clear_bytes;
            if (subs[si].protected_bytes > len - total) return abi.ERR_INVALID;
            total += subs[si].protected_bytes;
        }
        if (total != len) return abi.ERR_INVALID;
    }
    if (e.route == core_mod.ROUTE_PLATFORM) {
        const kp = kid orelse return abi.ERR_INVALID;
        const vp = iv orelse return abi.ERR_INVALID;
        const inp = input orelse return abi.ERR_INVALID;
        const o = out orelse return abi.ERR_INVALID;
        const h = e.platform orelse return core_mod.ERR_NO_ROUTE;
        const f = h.decrypt orelse return abi.ERR_UNSUPPORTED;
        return f(h.ctx, e.platform_session, kp, kid_len, vp, iv_len, scheme, crypt_byte_block, skip_byte_block, inp, o, len, subsamples, subsample_count);
    }
    const core = e.core orelse return abi.ERR_INVALID;
    return core_mod.if_drm_core_decrypt(core, @ptrCast(&e.session_id), kid, kid_len, iv, iv_len, scheme, crypt_byte_block, skip_byte_block, input, out, len, subsamples, subsample_count);
}

pub export fn if_drm_eme_key_status(eme: ?*Eme, kid: ?[*]const u8, kid_len: usize, status_out: ?*c_int, expires_out: ?*u64) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    if (!emeEnter(e)) return core_mod.ERR_NO_KEY;
    defer emeLeave(e);
    if (kid == null or kid_len == 0 or kid_len > 64 or status_out == null) return abi.ERR_INVALID;
    if (e.closed or e.removed or emeCloseAttempted(e)) return core_mod.ERR_NO_KEY;
    if (e.route == core_mod.ROUTE_PLATFORM) {
        const kp = kid orelse return abi.ERR_INVALID;
        const h = e.platform orelse return core_mod.ERR_NO_ROUTE;
        const f = h.key_status orelse return abi.ERR_UNSUPPORTED;
        return f(h.ctx, e.platform_session, kp, kid_len, status_out, expires_out);
    }
    const core = e.core orelse return abi.ERR_INVALID;
    return core_mod.if_drm_core_key_status(core, @ptrCast(&e.session_id), kid, kid_len, status_out, expires_out);
}

pub export fn if_drm_eme_session_keys(eme: ?*Eme, entries: ?[*]core_mod.KeyStatusEntry, entry_cap: usize, entry_count: ?*usize) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    if (!emeEnter(e)) {
        if (entry_count) |p| p.* = 0;
        return abi.OK;
    }
    defer emeLeave(e);
    if (e.closed or e.removed or emeCloseAttempted(e)) {
        if (entry_count) |p| p.* = 0;
        return abi.OK;
    }
    if (e.route == core_mod.ROUTE_PLATFORM) return abi.ERR_UNSUPPORTED;
    const core = e.core orelse return abi.ERR_INVALID;
    return core_mod.if_drm_core_session_keys(core, @ptrCast(&e.session_id), entries, entry_cap, entry_count);
}

pub export fn if_drm_eme_flush(eme: ?*Eme) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    if (!emeEnter(e)) return abi.ERR_INVALID;
    defer emeLeave(e);
    if (e.removed or e.closed or emeCloseAttempted(e)) return abi.ERR_INVALID;
    if (e.route == core_mod.ROUTE_PLATFORM) return abi.ERR_UNSUPPORTED;
    const core = e.core orelse return abi.ERR_INVALID;
    return core_mod.if_drm_core_flush_session(core, @ptrCast(&e.session_id));
}

pub export fn if_drm_eme_distinctive_id(eme: ?*Eme, out: ?[*]u8) callconv(.c) c_int {
    const e = eme orelse return abi.ERR_INVALID;
    if (!emeEnter(e)) return abi.ERR_INVALID;
    defer emeLeave(e);
    const o = out orelse return abi.ERR_INVALID;
    if (e.closed or e.removed or emeCloseAttempted(e)) return abi.ERR_INVALID;
    if ((e.ks.caps & core_mod.CAP_DISTINCTIVE_ID) == 0) return abi.ERR_UNSUPPORTED;
    if (e.route == core_mod.ROUTE_PLATFORM) {
        const h = e.platform orelse return core_mod.ERR_NO_ROUTE;
        const f = h.distinctive_id orelse return abi.ERR_UNSUPPORTED;
        if (f(h.ctx, o) != abi.OK) return core_mod.ERR_DEVICE;
        var i: usize = 0;
        var all_zero = true;
        while (i < 16) : (i += 1) {
            if (o[i] != 0) all_zero = false;
        }
        if (all_zero) return core_mod.ERR_DEVICE;
        return abi.OK;
    }
    const core = e.core orelse return abi.ERR_INVALID;
    return core_mod.if_drm_core_distinctive_id(core, o);
}

pub export fn if_drm_eme_destroy(eme: ?*Eme) callconv(.c) void {
    const e = eme orelse return;
    if (@cmpxchgStrong(u32, &e.destroy_claimed, 0, 1, .acq_rel, .acquire) != null) return;
    _ = if_drm_eme_retry_orphans();
    {
        const wait_start_ms = orphanNowMs();
        while (@atomicLoad(u32, &e.active_ops, .acquire) != 0) {
            const now_ms = orphanNowMs();
            if (now_ms == 0 or wait_start_ms == 0 or now_ms - wait_start_ms > 2000) break;
            _ = sched_yield();
        }
        if (@atomicLoad(u32, &e.active_ops, .acquire) != 0) {
            if (e.route == core_mod.ROUTE_PLATFORM) {
                if (e.platform) |h| registerOrphanEx(h, e.platform_session, if (e.ctx_retained) e.ctx_release else null, true, 0);
            }
            return;
        }
    }
    if (!e.closed and !e.removed) _ = emeCloseInner(e);
    var ctx_transferred = false;
    if (!e.closed and !e.removed and e.route == core_mod.ROUTE_PLATFORM) {
        if (e.platform) |h| {
            registerOrphanEx(h, e.platform_session, if (e.ctx_retained) e.ctx_release else null, true, 0);
            ctx_transferred = e.ctx_retained;
        }
        e.platform_session = null;
    }
    if (e.ctx_retained and !ctx_transferred) {
        if (e.platform) |h| {
            if (e.ctx_release) |release_fn| release_fn(h.ctx);
        }
    }
    if (e.pending_msg) |pending| c.free(pending);
    if (e.core) |core| core_mod.if_drm_core_destroy(core);
    abi.destroy(e);
}
