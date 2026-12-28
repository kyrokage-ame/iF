const abi = @import("../abi.zig");
pub const core = @import("core.zig");
pub const platform = @import("platform.zig");

comptime {
    _ = core;
    _ = platform;
}



pub export fn if_drm_entry_supports(key_system: ?[*:0]const u8, host: ?*platform.PlatformHost, allow_wrapped_chinadrm: c_int, scheme: u32, session_type: u32, robustness: c_int, init_data_type: c_int) callconv(.c) c_int {
    var route: platform.Route = undefined;
    const rc = platform.if_drm_route(key_system, host, allow_wrapped_chinadrm, &route);
    if (rc != abi.OK) return rc;
    if (route.advertise == 0 or route.route == core.ROUTE_NONE) return core.ERR_NO_ROUTE;
    if (scheme != 0 and ((scheme & (scheme - 1)) != 0 or (scheme & ~(core.SCHEME_CENC | core.SCHEME_CBCS)) != 0)) return abi.ERR_INVALID;
    if (scheme != 0 and (route.schemes & scheme) != scheme) return abi.ERR_UNSUPPORTED;
    if (session_type != 0 and ((session_type & (session_type - 1)) != 0 or (session_type & ~(core.SESSION_TEMPORARY | core.SESSION_PERSISTENT_LICENSE | core.SESSION_PERSISTENT_USAGE_RECORD)) != 0)) return abi.ERR_INVALID;
    if (session_type != 0 and (route.session_types & session_type) != session_type) return abi.ERR_UNSUPPORTED;
    if (robustness < 0 or robustness > route.max_robustness) return abi.ERR_UNSUPPORTED;
    if (init_data_type < -1) return abi.ERR_INVALID;
    if (init_data_type >= 0) {
        const mask: u32 = switch (init_data_type) {
            0 => core.INIT_MASK_CENC,
            1 => core.INIT_MASK_KEYIDS,
            2 => core.INIT_MASK_WEBM,
            else => 0,
        };
        if (mask == 0 or (route.init_data_types & mask) != mask) return abi.ERR_UNSUPPORTED;
    }
    return abi.OK;
}

pub const EntryRequirements = extern struct {
    scheme: u32,
    session_type: u32,
    robustness: c_int,
    init_data_type: c_int,
    require_persistent: c_int,
    require_distinctive_id: c_int,
    require_load_session: c_int,
    min_hdcp: c_int,
};


extern fn if_buf_append_str(b: *abi.Buf, s: ?[*:0]const u8) c_int;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_appendf(b: *abi.Buf, fmt: [*:0]const u8, ...) callconv(.c) c_int;

pub export fn if_drm_entry_capabilities_json(host: ?*platform.PlatformHost, allow_wrapped_chinadrm: c_int, out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    const start_len = out.len;
    var rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) {
        out.len = start_len;
        return rc;
    }
    const count = core.if_drm_key_system_count();
    var i: c_int = 0;
    var first = true;
    while (i < count) : (i += 1) {
        const ks = core.if_drm_key_system_at(i) orelse continue;
        var route: platform.Route = undefined;
        const rrc = platform.if_drm_route(ks.key_system, host, allow_wrapped_chinadrm, &route);
        if (!first) rc = if_buf_append_char(out, ',');
        first = false;
        if (rc != abi.OK) {
            out.len = start_len;
            return rc;
        }
        if (rrc != abi.OK) {
            rc = if_buf_appendf(out, "{{\"keySystem\":\"%s\",\"advertise\":false,\"route\":0}}", ks.key_system.?);
        } else {
            route.reason[95] = 0;
            rc = if_buf_appendf(out, "{{\"keySystem\":\"%s\",\"advertise\":%s,\"route\":%d,\"schemes\":%u,\"sessionTypes\":%u,\"initDataTypes\":%u,\"maxRobustness\":%d,\"persistent\":%s,\"distinctiveId\":%s,\"canLoadSession\":%s,\"hdcpMax\":%d,\"decryptMode\":%d,\"reason\":\"%s\"}}", ks.key_system.?, @as([*:0]const u8, if (route.advertise != 0) "true" else "false"), route.route, route.schemes, route.session_types, route.init_data_types, route.max_robustness, @as([*:0]const u8, if (route.persistent != 0) "true" else "false"), @as([*:0]const u8, if (route.distinctive_id != 0) "true" else "false"), @as([*:0]const u8, if (route.can_load_session != 0) "true" else "false"), route.hdcp_max, route.decrypt_mode, @as([*:0]const u8, @ptrCast(&route.reason)));
        }
        if (rc != abi.OK) {
            out.len = start_len;
            return rc;
        }
    }
    rc = if_buf_append_char(out, ']');
    if (rc != abi.OK) out.len = start_len;
    return rc;
}
