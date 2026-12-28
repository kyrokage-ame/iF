const builtin = @import("builtin");

pub const c = struct {
    pub extern "c" fn malloc(size: usize) ?*anyopaque;
    pub extern "c" fn calloc(n: usize, size: usize) ?*anyopaque;
    pub extern "c" fn realloc(ptr: ?*anyopaque, size: usize) ?*anyopaque;
    pub extern "c" fn free(ptr: ?*anyopaque) void;
    pub extern "c" fn memcpy(dst: ?*anyopaque, src: ?*const anyopaque, n: usize) ?*anyopaque;
    pub extern "c" fn memmove(dst: ?*anyopaque, src: ?*const anyopaque, n: usize) ?*anyopaque;
    pub extern "c" fn memset(dst: ?*anyopaque, v: c_int, n: usize) ?*anyopaque;
    pub extern "c" fn memcmp(a: ?*const anyopaque, b: ?*const anyopaque, n: usize) c_int;
    pub extern "c" fn memchr(s: ?*const anyopaque, ch: c_int, n: usize) ?*anyopaque;
    pub extern "c" fn strlen(s: [*:0]const u8) usize;
    pub extern "c" fn strcmp(a: [*:0]const u8, b: [*:0]const u8) c_int;
    pub extern "c" fn strncmp(a: [*:0]const u8, b: [*:0]const u8, n: usize) c_int;
    pub extern "c" fn strcasecmp(a: [*:0]const u8, b: [*:0]const u8) c_int;
    pub extern "c" fn strncasecmp(a: [*:0]const u8, b: [*:0]const u8, n: usize) c_int;
    pub extern "c" fn snprintf(buf: [*]u8, cap: usize, fmt: [*:0]const u8, ...) c_int;
    pub extern "c" fn strtod(s: [*:0]const u8, end: ?*[*]u8) f64;
    pub extern "c" fn strtol(s: [*:0]const u8, end: ?*[*]u8, base: c_int) c_long;
    pub extern "c" fn fopen(path: [*:0]const u8, mode: [*:0]const u8) ?*anyopaque;
    pub extern "c" fn fclose(f: ?*anyopaque) c_int;
    pub extern "c" fn fflush(f: ?*anyopaque) c_int;
    pub extern "c" fn fread(ptr: ?*anyopaque, size: usize, n: usize, f: ?*anyopaque) usize;
    pub extern "c" fn fwrite(ptr: ?*const anyopaque, size: usize, n: usize, f: ?*anyopaque) usize;
    pub extern "c" fn fseek(f: ?*anyopaque, off: c_long, whence: c_int) c_int;
    pub extern "c" fn ftell(f: ?*anyopaque) c_long;
    pub extern "c" fn fprintf(f: ?*anyopaque, fmt: [*:0]const u8, ...) c_int;
    pub extern "c" fn remove(path: [*:0]const u8) c_int;
    pub extern "c" fn rename(a: [*:0]const u8, b: [*:0]const u8) c_int;
    pub extern "c" fn getenv(name: [*:0]const u8) ?[*:0]u8;
    pub const Timespec = extern struct { sec: i64, nsec: i64 };
    const clock_gettime_raw = @extern(*const fn (c_int, *anyopaque) callconv(.c) c_int, .{ .name = "clock_gettime" });
    pub fn clock_gettime(clk: c_int, ts: *Timespec) c_int {
        if (comptime builtin.os.tag == .windows or builtin.os.tag == .uefi or builtin.os.tag == .wasi) return -1;
        if (comptime builtin.os.tag == .linux and @sizeOf(usize) == 4 and builtin.abi != .musl and builtin.abi != .musleabihf) {
            var raw: extern struct { sec: i32, nsec: i32 } = .{ .sec = 0, .nsec = 0 };
            const rc = clock_gettime_raw(clk, &raw);
            ts.sec = raw.sec;
            ts.nsec = raw.nsec;
            return rc;
        }
        return clock_gettime_raw(clk, ts);
    }
};

pub const OK: c_int = 0;
pub const ERR_OOM: c_int = -1;
pub const ERR_INVALID: c_int = -2;
pub const ERR_PARSE: c_int = -3;
pub const ERR_IO: c_int = -4;
pub const ERR_NETWORK: c_int = -5;
pub const ERR_UNSUPPORTED: c_int = -6;
pub const ERR_UNSUPPORTED_TLS: c_int = -7;
pub const ERR_NOT_FOUND: c_int = -8;

pub const Arena = opaque {};
pub const Hash = opaque {};
pub const Stylesheet = opaque {};
pub const JsRuntime = opaque {};
pub const JitCode = opaque {};
pub const ExtStorage = opaque {};
pub const WebRequestRegistry = opaque {};
pub const Csp = opaque {};

pub const StrView = extern struct { data: ?[*]const u8, len: usize };
pub const Buf = extern struct { data: ?[*]u8, len: usize, cap: usize, limit: usize = 0 };

pub const Json = extern struct {
    type: c_int,
    boolean: bool,
    number: f64,
    string: ?[*:0]const u8,
    items: ?[*]*Json,
    keys: ?[*]?[*:0]const u8,
    len: usize,
};

pub const Url = extern struct {
    scheme: ?[*:0]const u8,
    username: ?[*:0]const u8,
    password: ?[*:0]const u8,
    host: ?[*:0]const u8,
    port: c_int,
    path: ?[*:0]const u8,
    query: ?[*:0]const u8,
    fragment: ?[*:0]const u8,
    has_authority: bool,
};

pub const Attr = extern struct { name: ?[*:0]u8, value: ?[*:0]u8 };
pub const Node = extern struct {
    type: c_int,
    tag: ?[*:0]u8,
    text: ?[*:0]u8,
    attrs: ?[*]Attr,
    attr_len: usize,
    attr_cap: usize,
    parent: ?*Node,
    first_child: ?*Node,
    last_child: ?*Node,
    next_sibling: ?*Node,
    prev_sibling: ?*Node,
    computed: ?*anyopaque,
    js_wrapper: ?*anyopaque,
    layout_box: ?*anyopaque,
    node_id: u32,
};
pub const Document = extern struct {
    arena: ?*Arena,
    root: ?*Node,
    url: ?[*:0]u8,
    title: ?[*:0]u8,
    next_node_id: u32,
};
pub const NodeList = extern struct { items: ?[*]*Node, len: usize, cap: usize };

pub const Length = extern struct { value: f32, unit: c_int, percent: f32 = 0 };
pub const ComputedStyle = extern struct {
    display: c_int,
    position: c_int,
    width: Length,
    height: Length,
    margin: [4]Length,
    padding: [4]Length,
    border_width: [4]f32,
    color: u32,
    background_color: u32,
    has_background: bool,
    border_color: u32,
    font_size: f32,
    font_weight: c_int,
    text_align: c_int,
    flex_direction: c_int,
    justify_content: c_int,
    align_items: c_int,
    gap: f32,
    top: Length,
    left: Length,
    right: Length,
    bottom: Length,
    opacity: f32,
    visibility_hidden: bool,
    custom_props: ?*Hash,
    min_width: Length,
    max_width: Length,
    min_height: Length,
    max_height: Length,
    box_sizing: c_int,
    flex_grow: f32,
    flex_shrink: f32,
    flex_basis: Length,
    flex_wrap: c_int,
    order: c_int,
    align_self: c_int,
    align_content: c_int,
    line_height: f32,
    white_space: c_int,
    overflow_hidden: bool,
    float_side: c_int,
    clear_side: c_int,
    aspect_ratio: f32,
    bg_image: ?[*:0]u8,
    bg_size: c_int,
    grid_cols: ?[*:0]u8,
    grid_rows: ?[*:0]u8,
    grid_areas: ?[*:0]u8,
    grid_column: ?[*:0]u8,
    grid_row: ?[*:0]u8,
    grid_area: ?[*:0]u8,
    gap_row: f32,
    justify_items: c_int,
    justify_self: c_int,
    border_radius: f32,
    transform_dx: f32,
    transform_dy: f32,
    transform_scale: f32,
    z_index: c_int,
};

pub const DrawItem = extern struct {
    kind: c_int,
    x: f32,
    y: f32,
    w: f32,
    h: f32,
    color: u32,
    text: ?[*:0]u8,
    font_size: f32,
    font_weight: c_int,
    image_url: ?[*:0]u8,
    radius: f32,
};
pub const DisplayList = extern struct {
    arena: ?*Arena,
    items: ?[*]DrawItem,
    len: usize,
    cap: usize,
    content_height: f32,
};
pub const Framebuffer = extern struct { width: c_int, height: c_int, pixels: ?[*]u32 };

pub const JsValue = extern struct {
    type: c_int,
    boolean: bool,
    number: f64,
    string: ?[*:0]const u8,
    object: ?*anyopaque,
};
pub const JsNativeFn = *const fn (?*JsRuntime, ?*JsValue, ?[*]JsValue, usize, ?*JsValue, ?*anyopaque) callconv(.c) c_int;

pub const BcInstr = extern struct { op: c_int, arg: c_int, imm: f64 };
pub const BcProgram = extern struct {
    instrs: ?[*]const BcInstr,
    len: usize,
    nargs: c_int,
    nlocals: c_int,
    max_stack: c_int,
};
pub const JitProbe = extern struct {
    exec_memory_ok: bool,
    wrote_and_executed: bool,
    result: c_int,
    arch: ?[*:0]const u8,
    method: ?[*:0]const u8,
    detail: [256]u8,
};

pub const HttpHeader = extern struct { name: ?[*:0]u8, value: ?[*:0]u8 };
pub const HttpResponse = extern struct {
    status: c_int,
    headers: ?[*]HttpHeader,
    header_len: usize,
    body: Buf,
    final_url: ?[*:0]u8,
    arena: ?*Arena,
};

pub const ExtContentScript = extern struct {
    matches: ?[*]?[*:0]u8,
    match_len: usize,
    js: ?[*]?[*:0]u8,
    js_len: usize,
    css: ?[*]?[*:0]u8,
    css_len: usize,
    run_at: ?[*:0]u8,
    all_frames: bool,
    exclude_matches: ?[*]?[*:0]u8 = null,
    exclude_match_len: usize = 0,
    match_about_blank: bool = false,
    world: ?[*:0]u8 = null,
};
pub const ExtManifest = extern struct {
    arena: ?*Arena,
    format: c_int,
    name: ?[*:0]u8,
    version: ?[*:0]u8,
    manifest_version: c_int,
    description: ?[*:0]u8,
    permissions: ?[*]?[*:0]u8,
    permission_len: usize,
    host_permissions: ?[*]?[*:0]u8,
    host_permission_len: usize,
    background_kind: ?[*:0]u8,
    background_service_worker: ?[*:0]u8,
    background_page: ?[*:0]u8,
    background_scripts: ?[*]?[*:0]u8,
    background_script_len: usize,
    content_scripts: ?[*]ExtContentScript,
    content_script_len: usize,
    action_popup: ?[*:0]u8,
    action_title: ?[*:0]u8,
    options_page: ?[*:0]u8,
    sidebar_panel: ?[*:0]u8,
    devtools_page: ?[*:0]u8,
    default_locale: ?[*:0]u8,
    has_declarative_net_request: bool,
    raw_json: ?[*:0]u8,
    optional_permissions: ?[*]?[*:0]u8 = null,
    optional_permission_len: usize = 0,
    optional_host_permissions: ?[*]?[*:0]u8 = null,
    optional_host_permission_len: usize = 0,
    web_accessible_resources: ?[*]?[*:0]u8 = null,
    web_accessible_resource_len: usize = 0,
    background_persistent: bool = false,
    background_type: ?[*:0]u8 = null,
    homepage_url: ?[*:0]u8 = null,
    update_url: ?[*:0]u8 = null,
    minimum_chrome_version: ?[*:0]u8 = null,
};
pub const ExtTab = extern struct { url: ?[*:0]const u8, title: ?[*:0]const u8, id: c_int, active: bool };
pub const ExtTabsFn = *const fn (?*anyopaque, ?[*]ExtTab, usize, ?*usize) callconv(.c) c_int;
pub const ExtMessageFn = *const fn (?*anyopaque, ?[*:0]const u8, ?*?[*:0]u8) callconv(.c) c_int;
pub const ExtHost = extern struct {
    document: ?*Document,
    storage: ?*ExtStorage,
    tabs_fn: ?ExtTabsFn,
    tabs_ud: ?*anyopaque,
    message_fn: ?ExtMessageFn,
    message_ud: ?*anyopaque,
    console: Buf,
};
pub const DnrDecision = extern struct { action: c_int, rule_id: c_int, redirect_url: [1024]u8 };
pub const WebRequestFn = *const fn (?*anyopaque, ?[*:0]const u8, ?[*]u8, usize) callconv(.c) c_int;

pub const zig_version = builtin.zig_version;
pub const zig_major: u32 = builtin.zig_version.major;
pub const zig_minor: u32 = builtin.zig_version.minor;
pub const zig_patch: u32 = builtin.zig_version.patch;
pub const ptr_bits: usize = @sizeOf(usize) * 8;
pub const max_alloc: usize = if (@sizeOf(usize) >= 8) 2 * 1024 * 1024 * 1024 else 512 * 1024 * 1024;
pub const max_cstr_scan: usize = 256 * 1024 * 1024;

comptime {
    if (builtin.zig_version.major == 0 and builtin.zig_version.minor < 14) @compileError("iF requires Zig 0.14 or newer");
}

pub fn satAdd(a: usize, b: usize) usize {
    const r = @addWithOverflow(a, b);
    return if (r[1] != 0) ~@as(usize, 0) else r[0];
}
pub fn satSub(a: usize, b: usize) usize {
    return if (a >= b) a - b else 0;
}
pub fn checkedMul(a: usize, b: usize) ?usize {
    const r = @mulWithOverflow(a, b);
    return if (r[1] != 0) null else r[0];
}
pub fn alignUp(v: usize, alignment: usize) ?usize {
    if (alignment == 0 or (alignment & (alignment - 1)) != 0) return null;
    const mask = alignment - 1;
    if (v > ~@as(usize, 0) - mask) return null;
    return (v + mask) & ~mask;
}
pub fn boundedLen(s: ?[*:0]const u8, cap: usize) ?usize {
    const p = s orelse return null;
    if (cap == 0) return null;
    const hit = c.memchr(p, 0, cap) orelse return null;
    return @intFromPtr(hit) - @intFromPtr(p);
}
pub fn bufValid(b: *const Buf) bool {
    if (b.len > b.cap) return false;
    if (b.cap != 0 and b.data == null) return false;
    if (b.cap > max_alloc) return false;
    if (b.limit > max_alloc) return false;
    if (b.limit != 0 and b.len >= b.limit) return false;
    return true;
}
pub fn bufLimitForContent(content_max: usize) usize {
    if (content_max >= max_alloc) return max_alloc;
    return content_max + 1;
}
pub fn bufContentMax(limit: usize) usize {
    if (limit == 0) return 0;
    return limit - 1;
}
pub fn bufEffectiveContentMax(global_limit: usize, buf_limit: usize) usize {
    const eff = if (buf_limit == 0) global_limit else if (global_limit == 0) buf_limit else @min(global_limit, buf_limit);
    return bufContentMax(@min(eff, max_alloc));
}
pub fn bufReserveFits(b: *const Buf, extra: usize, effective_limit: usize) bool {
    if (b.len > b.cap) return false;
    if (extra > max_alloc or b.len > max_alloc - extra) return false;
    const need = b.len + extra + 1;
    if (need > max_alloc) return false;
    if (effective_limit != 0 and need > effective_limit) return false;
    return true;
}
pub fn svSliceChecked(v: StrView) ?[]const u8 {
    if (v.len > max_alloc) return null;
    const d = v.data orelse return if (v.len == 0) "" else null;
    return d[0..v.len];
}
var invalid_slice_total: usize = 0;
pub fn invalidSliceTotal() usize {
    return atomicLoadUsize(&invalid_slice_total);
}
pub fn svSlice(v: StrView) []const u8 {
    return svSliceChecked(v) orelse {
        _ = atomicAddUsize(&invalid_slice_total, 1);
        return "";
    };
}

pub fn allocBytes(n: usize) ?[*]u8 {
    if (n > max_alloc) return null;
    const p = c.malloc(if (n == 0) 1 else n) orelse return null;
    return @ptrCast(p);
}
pub fn allocZero(n: usize) ?[*]u8 {
    const p = allocBytes(n) orelse return null;
    _ = c.memset(p, 0, n);
    return p;
}
pub fn create(comptime T: type) ?*T {
    const p = allocAligned(@sizeOf(T), @alignOf(T)) orelse return null;
    _ = c.memset(p, 0, @sizeOf(T));
    const out: *T = @ptrCast(@alignCast(p));
    const info = @typeInfo(T).@"struct";
    inline for (info.field_names, info.field_types, info.field_attrs) |name, FType, attrs| {
        if (!attrs.@"comptime") {
            if (attrs.defaultValue(FType)) |dv| @field(out, name) = dv;
        }
    }
    return out;
}
pub fn destroy(p: ?*anyopaque) void {
    c.free(p);
}
pub fn dupeZ(s: [*:0]const u8) ?[*:0]u8 {
    const n = boundedLen(s, max_cstr_scan) orelse return null;
    if (n >= max_alloc) return null;
    const p = allocBytes(n + 1) orelse return null;
    _ = c.memcpy(p, s, n + 1);
    return @ptrCast(p);
}
pub fn dupeZN(s: [*]const u8, n: usize) ?[*:0]u8 {
    if (n >= max_alloc) return null;
    const p = allocBytes(n + 1) orelse return null;
    _ = c.memcpy(p, s, n);
    p[n] = 0;
    return @ptrCast(p);
}
pub fn sliceZ(s: ?[*:0]const u8) []const u8 {
    const p = s orelse return "";
    const n = boundedLen(p, max_cstr_scan) orelse {
        _ = atomicAddUsize(&invalid_slice_total, 1);
        return "";
    };
    return p[0..n];
}
pub fn eqZ(a: ?[*:0]const u8, b: [*:0]const u8) bool {
    const p = a orelse return false;
    const an = boundedLen(p, max_cstr_scan) orelse return false;
    const bn = boundedLen(b, max_cstr_scan) orelse return false;
    if (an != bn) return false;
    return an == 0 or c.memcmp(p, b, an) == 0;
}
pub fn eqCiZ(a: ?[*:0]const u8, b: [*:0]const u8) bool {
    const p = a orelse return false;
    const an = boundedLen(p, max_cstr_scan) orelse return false;
    const bn = boundedLen(b, max_cstr_scan) orelse return false;
    if (an != bn) return false;
    return eqCiSlice(p[0..an], b[0..bn]);
}
pub fn lowerAscii(ch: u8) u8 {
    if (ch >= 'A' and ch <= 'Z') return ch + 32;
    return ch;
}
pub fn eqCiSlice(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    var i: usize = 0;
    while (i + 8 <= a.len) : (i += 8) {
        var x: u64 = 0;
        var y: u64 = 0;
        _ = c.memcpy(&x, a.ptr + i, 8);
        _ = c.memcpy(&y, b.ptr + i, 8);
        if (x != y) {
            for (0..8) |j| {
                if (lowerAscii(a[i + j]) != lowerAscii(b[i + j])) return false;
            }
        }
    }
    while (i < a.len) : (i += 1) {
        if (lowerAscii(a[i]) != lowerAscii(b[i])) return false;
    }
    return true;
}
pub fn sliceZChecked(s: ?[*:0]const u8) ?[]const u8 {
    return sliceZOrNull(s);
}
pub fn sliceZOrNull(s: ?[*:0]const u8) ?[]const u8 {
    const p = s orelse return null;
    const n = boundedLen(p, max_cstr_scan) orelse return null;
    return p[0..n];
}
pub fn sliceZCap(s: ?[*:0]const u8, cap: usize) ?[]const u8 {
    const p = s orelse return null;
    const n = boundedLen(p, cap) orelse return null;
    return p[0..n];
}
pub fn dupeZCap(s: [*:0]const u8, cap: usize) ?[*:0]u8 {
    const n = boundedLen(s, cap) orelse return null;
    if (n >= max_alloc) return null;
    const p = allocBytes(n + 1) orelse return null;
    _ = c.memcpy(p, s, n + 1);
    return @ptrCast(p);
}
pub fn svValid(v: StrView) bool {
    if (v.len > max_alloc) return false;
    if (v.len != 0 and v.data == null) return false;
    return true;
}
fn hashMix(h_in: u64, v: u64) u64 {
    var h = h_in ^ v;
    h *%= 0x9e3779b97f4a7c15;
    h ^= h >> 29;
    return h;
}
pub fn hashBytes(seed: u64, data: []const u8) u64 {
    var h: u64 = 0x243f6a8885a308d3 ^ seed ^ @as(u64, @intCast(data.len)) *% 0x9e3779b97f4a7c15;
    var i: usize = 0;
    while (i + 32 <= data.len) : (i += 32) {
        var a: u64 = 0;
        var b: u64 = 0;
        var d: u64 = 0;
        var e: u64 = 0;
        _ = c.memcpy(&a, data.ptr + i, 8);
        _ = c.memcpy(&b, data.ptr + i + 8, 8);
        _ = c.memcpy(&d, data.ptr + i + 16, 8);
        _ = c.memcpy(&e, data.ptr + i + 24, 8);
        h = hashMix(h, a);
        h = hashMix(h, b +% 0x9e3779b97f4a7c15);
        h = hashMix(h, d ^ 0xc2b2ae3d27d4eb4f);
        h = hashMix(h, e +% 0x165667b19e3779f9);
    }
    while (i + 8 <= data.len) : (i += 8) {
        var v: u64 = 0;
        _ = c.memcpy(&v, data.ptr + i, 8);
        h = hashMix(h, v);
    }
    if (i < data.len) {
        var v: u64 = 0;
        var shift: u6 = 0;
        while (i < data.len) : (i += 1) {
            v |= @as(u64, data[i]) << shift;
            shift += 8;
        }
        h = hashMix(h, v ^ 0x9e3779b97f4a7c15);
    }
    h ^= h >> 33;
    h *%= 0xff51afd7ed558ccd;
    h ^= h >> 33;
    h *%= 0xc4ceb9fe1a85ec53;
    h ^= h >> 33;
    return h;
}
pub fn satMul(a: usize, b: usize) usize {
    const r = @mulWithOverflow(a, b);
    return if (r[1] != 0) ~@as(usize, 0) else r[0];
}
pub fn checkedAdd(a: usize, b: usize) ?usize {
    const r = @addWithOverflow(a, b);
    return if (r[1] != 0) null else r[0];
}
pub fn secureZero(p: [*]u8, n: usize) void {
    var i: usize = 0;
    const misalign = @intFromPtr(p) & 7;
    if (misalign != 0) {
        const head = @min(n, 8 - misalign);
        while (i < head) : (i += 1) {
            const vp: *volatile u8 = @ptrCast(p + i);
            vp.* = 0;
        }
    }
    while (i + 8 <= n) : (i += 8) {
        const vp: *volatile u64 = @ptrCast(@alignCast(p + i));
        vp.* = 0;
    }
    while (i < n) : (i += 1) {
        const vp: *volatile u8 = @ptrCast(p + i);
        vp.* = 0;
    }
    asm volatile ("" ::: .{ .memory = true });
}
pub fn ctEqual(a: [*]const u8, b: [*]const u8, n: usize) bool {
    if (n > max_alloc) return false;
    var diff: u64 = 0;
    var i: usize = 0;
    while (i + 8 <= n) : (i += 8) {
        var x: u64 = 0;
        var y: u64 = 0;
        _ = c.memcpy(&x, a + i, 8);
        _ = c.memcpy(&y, b + i, 8);
        diff |= x ^ y;
    }
    while (i < n) : (i += 1) diff |= a[i] ^ b[i];
    asm volatile ("" ::: .{ .memory = true });
    return diff == 0;
}
pub fn ctIsZeroU64(v: u64) bool {
    const x = v | (0 -% v);
    return (x >> 63) == 0;
}
pub fn ctSelectU64(cond: bool, a: u64, b: u64) u64 {
    const mask: u64 = 0 -% @as(u64, if (cond) 1 else 0);
    return (a & mask) | (b & ~mask);
}
pub fn ctEqualU64(a: u64, b: u64) bool {
    return ctIsZeroU64(a ^ b);
}
pub fn varintLen(v_in: u64) usize {
    var v = v_in;
    var n: usize = 1;
    while (v >= 0x80) : (v >>= 7) n += 1;
    return n;
}
pub fn varintEncode(out: [*]u8, cap: usize, v_in: u64) ?usize {
    const need = varintLen(v_in);
    if (cap < need) return null;
    var v = v_in;
    var i: usize = 0;
    while (true) {
        const byte: u8 = @truncate(v & 0x7f);
        v >>= 7;
        if (v == 0) {
            out[i] = byte;
            return i + 1;
        }
        out[i] = byte | 0x80;
        i += 1;
    }
}
pub fn varintDecode(data: [*]const u8, len: usize, out: *u64) ?usize {
    var v: u64 = 0;
    var shift: u7 = 0;
    var i: usize = 0;
    while (i < len and i < 10) : (i += 1) {
        const byte = data[i];
        if (shift == 63 and byte > 1) return null;
        v |= @as(u64, byte & 0x7f) << @intCast(shift);
        if (byte & 0x80 == 0) {
            if (i > 0 and byte == 0) return null;
            out.* = v;
            return i + 1;
        }
        shift += 7;
    }
    return null;
}
pub fn setErr(err: ?[*]u8, cap: usize, msg: [*:0]const u8) void {
    const e = err orelse return;
    if (cap == 0) return;
    _ = c.snprintf(e, cap, "%s", msg);
}

pub const os_tag = builtin.os.tag;
pub const arch = builtin.cpu.arch;
pub const is_windows: bool = builtin.os.tag == .windows;
pub const is_macos: bool = builtin.os.tag == .macos;
pub const is_linux: bool = builtin.os.tag == .linux;
pub const is_wasi: bool = builtin.os.tag == .wasi;
pub const is_uefi: bool = builtin.os.tag == .uefi;
pub const is_posix: bool = !is_windows and !is_wasi and !is_uefi;
pub const little_endian: bool = builtin.cpu.arch.endian() == .little;

pub fn readLe16(p: [*]const u8) u16 {
    return @as(u16, p[0]) | (@as(u16, p[1]) << 8);
}
pub fn readLe32(p: [*]const u8) u32 {
    return @as(u32, readLe16(p)) | (@as(u32, readLe16(p + 2)) << 16);
}
pub fn readLe64(p: [*]const u8) u64 {
    return @as(u64, readLe32(p)) | (@as(u64, readLe32(p + 4)) << 32);
}
pub fn writeLe16(p: [*]u8, v: u16) void {
    p[0] = @truncate(v);
    p[1] = @truncate(v >> 8);
}
pub fn writeLe32(p: [*]u8, v: u32) void {
    writeLe16(p, @truncate(v));
    writeLe16(p + 2, @truncate(v >> 16));
}
pub fn writeLe64(p: [*]u8, v: u64) void {
    writeLe32(p, @truncate(v));
    writeLe32(p + 4, @truncate(v >> 32));
}
pub fn readBe16(p: [*]const u8) u16 {
    return (@as(u16, p[0]) << 8) | p[1];
}
pub fn readBe32(p: [*]const u8) u32 {
    return (@as(u32, readBe16(p)) << 16) | readBe16(p + 2);
}
pub fn readBe64(p: [*]const u8) u64 {
    return (@as(u64, readBe32(p)) << 32) | readBe32(p + 4);
}
pub fn writeBe16(p: [*]u8, v: u16) void {
    p[0] = @truncate(v >> 8);
    p[1] = @truncate(v);
}
pub fn writeBe32(p: [*]u8, v: u32) void {
    writeBe16(p, @truncate(v >> 16));
    writeBe16(p + 2, @truncate(v));
}
pub fn writeBe64(p: [*]u8, v: u64) void {
    writeBe32(p, @truncate(v >> 32));
    writeBe32(p + 4, @truncate(v));
}

pub fn reallocBytes(ptr: ?*anyopaque, n: usize) ?[*]u8 {
    if (n > max_alloc) return null;
    const p = c.realloc(ptr, if (n == 0) 1 else n) orelse return null;
    return @ptrCast(p);
}
pub fn callocBytes(n: usize, size: usize) ?[*]u8 {
    const total = checkedMul(n, size) orelse return null;
    if (total > max_alloc) return null;
    const p = c.calloc(if (n == 0) 1 else n, if (size == 0) 1 else size) orelse return null;
    return @ptrCast(p);
}
extern "c" fn posix_memalign(out: *?*anyopaque, alignment: usize, size: usize) c_int;
extern "c" fn _aligned_malloc(size: usize, alignment: usize) ?*anyopaque;
extern "c" fn _aligned_free(ptr: ?*anyopaque) void;
const aligned_via_posix = switch (builtin.os.tag) {
    .windows, .uefi, .wasi => false,
    else => true,
};
const plain_malloc_align: usize = switch (builtin.os.tag) {
    .uefi, .wasi => 8,
    else => 16,
};
pub fn allocAligned(n: usize, alignment: usize) ?[*]u8 {
    if (alignment == 0 or alignment > 1024 * 1024 or (alignment & (alignment - 1)) != 0) return null;
    if (alignment <= plain_malloc_align) return allocBytes(n);
    if (n > max_alloc) return null;
    if (comptime aligned_via_posix) {
        var out: ?*anyopaque = null;
        if (posix_memalign(&out, alignment, if (n == 0) 1 else n) != 0) return null;
        const raw = out orelse return null;
        return @ptrCast(raw);
    }
    if (comptime builtin.os.tag == .windows) {
        const raw = _aligned_malloc(if (n == 0) 1 else n, alignment) orelse return null;
        return @ptrCast(raw);
    }
    const total = satAdd(satAdd(n, alignment), @sizeOf(usize));
    if (total > max_alloc) return null;
    const raw = allocBytes(total) orelse return null;
    const base = @intFromPtr(raw) + @sizeOf(usize);
    const aligned = (base + alignment - 1) & ~(alignment - 1);
    const header: *usize = @ptrFromInt(aligned - @sizeOf(usize));
    header.* = aligned - @intFromPtr(raw);
    return @ptrFromInt(aligned);
}
pub fn freeAligned(p: ?[*]u8, alignment: usize) void {
    const ptr = p orelse return;
    if (alignment == 0 or (alignment & (alignment - 1)) != 0) return;
    if (comptime aligned_via_posix) {
        c.free(ptr);
        return;
    }
    if (alignment <= plain_malloc_align) {
        c.free(ptr);
        return;
    }
    if (comptime builtin.os.tag == .windows) {
        _aligned_free(ptr);
        return;
    }
    const header: *const usize = @ptrFromInt(@intFromPtr(ptr) - @sizeOf(usize));
    const offset = header.*;
    if (offset < @sizeOf(usize) or offset > 1024 * 1024 + @sizeOf(usize)) return;
    c.free(@as([*]u8, @ptrFromInt(@intFromPtr(ptr) - offset)));
}
pub fn createAligned(comptime T: type) ?*T {
    const p = allocAligned(@sizeOf(T), @alignOf(T)) orelse return null;
    _ = c.memset(p, 0, @sizeOf(T));
    const out: *T = @ptrCast(@alignCast(p));
    const info = @typeInfo(T).@"struct";
    inline for (info.field_names, info.field_types, info.field_attrs) |name, FType, attrs| {
        if (!attrs.@"comptime") {
            if (attrs.defaultValue(FType)) |dv| @field(out, name) = dv;
        }
    }
    return out;
}
pub fn destroyAligned(comptime T: type, p: ?*T) void {
    const ptr = p orelse return;
    freeAligned(@ptrCast(ptr), @alignOf(T));
}
pub fn destroyTyped(comptime T: type, p: ?*T) void {
    destroyAligned(T, p);
}

extern "c" fn sched_yield() c_int;
extern "kernel32" fn SwitchToThread() callconv(.winapi) i32;
pub fn yieldThread() void {
    if (comptime builtin.os.tag == .windows) {
        _ = SwitchToThread();
    } else if (comptime builtin.os.tag != .uefi and builtin.os.tag != .wasi) {
        _ = sched_yield();
    }
}
var spin_token_counter: usize = 0;
threadlocal var spin_owner_token: i32 = 0;
pub const SpinLock = struct {
    state: i32 = 0,
    fn ownerToken() i32 {
        if (spin_owner_token != 0) return spin_owner_token;
        const n = atomicAddUsize(&spin_token_counter, 1);
        const tok: i32 = @intCast((n % 0x7fffffff) + 1);
        spin_owner_token = tok;
        return tok;
    }
    pub fn lock(self: *SpinLock) void {
        const tok = ownerToken();
        if (@atomicLoad(i32, &self.state, .acquire) == tok) @panic("SpinLock recursive lock");
        var spins: usize = 0;
        while (true) {
            if (@cmpxchgWeak(i32, &self.state, 0, tok, .acquire, .monotonic) == null) return;
            spins += 1;
            if (spins >= 64) {
                yieldThread();
                spins = 0;
            }
        }
    }
    pub fn tryLock(self: *SpinLock) bool {
        return @cmpxchgStrong(i32, &self.state, 0, ownerToken(), .acquire, .monotonic) == null;
    }
    pub fn isLocked(self: *SpinLock) bool {
        return @atomicLoad(i32, &self.state, .acquire) != 0;
    }
    pub fn isLockedByCurrent(self: *SpinLock) bool {
        return @atomicLoad(i32, &self.state, .acquire) == ownerToken();
    }
    pub fn tryUnlock(self: *SpinLock) bool {
        return @cmpxchgStrong(i32, &self.state, ownerToken(), 0, .release, .monotonic) == null;
    }
    pub fn tryLockFor(self: *SpinLock, timeout_ns: i64) bool {
        if (self.tryLock()) return true;
        if (timeout_ns <= 0) return false;
        const start = nowNs();
        if (start == 0) {
            var spins: usize = 0;
            while (spins < 100000) : (spins += 1) {
                if (self.tryLock()) return true;
                if (spins % 64 == 63) yieldThread();
            }
            return false;
        }
        var spins: usize = 0;
        while (true) {
            const now = nowNs();
            if (now == 0 or now < start) {
                var fallback: usize = 0;
                while (fallback < 100000) : (fallback += 1) {
                    if (self.tryLock()) return true;
                    if (fallback % 64 == 63) yieldThread();
                }
                return false;
            }
            if (@as(i128, now) - @as(i128, start) >= @as(i128, timeout_ns)) break;
            if (self.tryLock()) return true;
            spins += 1;
            if (spins >= 64) {
                yieldThread();
                spins = 0;
            }
        }
        return self.tryLock();
    }
    pub fn lockBounded(self: *SpinLock, timeout_ns: i64) bool {
        return self.tryLockFor(timeout_ns);
    }
    pub fn unlock(self: *SpinLock) void {
        _ = self.tryUnlock();
    }
};
extern "c" fn pthread_self() usize;
extern "kernel32" fn GetCurrentThreadId() callconv(.winapi) u32;
pub fn threadId() usize {
    if (comptime builtin.os.tag == .windows) return GetCurrentThreadId();
    if (comptime builtin.os.tag == .wasi or builtin.os.tag == .uefi) return 1;
    const id = pthread_self();
    return if (id == 0) 1 else id;
}
pub fn atomicLoadUsize(p: *const usize) usize {
    return @atomicLoad(usize, p, .acquire);
}
pub fn atomicStoreUsize(p: *usize, v: usize) void {
    @atomicStore(usize, p, v, .release);
}
pub fn atomicAddUsize(p: *usize, v: usize) usize {
    return @atomicRmw(usize, p, .Add, v, .acq_rel);
}
pub fn atomicSubUsize(p: *usize, v: usize) usize {
    return @atomicRmw(usize, p, .Sub, v, .acq_rel);
}

const clock_realtime_id: c_int = 0;
const clock_monotonic_id: c_int = switch (builtin.os.tag) {
    .macos, .ios, .tvos, .watchos, .visionos => 6,
    .freebsd, .dragonfly, .illumos => 4,
    .openbsd, .netbsd => 3,
    else => 1,
};
extern "c" fn clock_time_get(id: u32, precision: u64, result: *u64) c_int;
extern "kernel32" fn QueryPerformanceCounter(out: *i64) callconv(.winapi) i32;
extern "kernel32" fn QueryPerformanceFrequency(out: *i64) callconv(.winapi) i32;
extern "kernel32" fn GetSystemTimeAsFileTime(out: *u64) callconv(.winapi) void;
fn clampI128(v: i128) i64 {
    if (v > 9223372036854775807) return 9223372036854775807;
    if (v < -9223372036854775808) return -9223372036854775808;
    return @intCast(v);
}
fn clockNs(clk: c_int) i64 {
    if (comptime builtin.os.tag == .windows) {
        if (clk == clock_monotonic_id) {
            var counter: i64 = 0;
            var freq: i64 = 0;
            if (QueryPerformanceCounter(&counter) == 0 or QueryPerformanceFrequency(&freq) == 0 or freq <= 0) return 0;
            const secs = @divFloor(counter, freq);
            const rem = counter - secs * freq;
            return clampI128(@as(i128, secs) * 1000000000 + @divFloor(@as(i128, rem) * 1000000000, @as(i128, freq)));
        }
        var file_time: u64 = 0;
        GetSystemTimeAsFileTime(&file_time);
        const unix_100ns: i128 = @as(i128, file_time) - 116444736000000000;
        return clampI128(unix_100ns * 100);
    }
    if (comptime builtin.os.tag == .wasi) {
        var ns: u64 = 0;
        const id: u32 = if (clk == clock_monotonic_id) 1 else 0;
        if (clock_time_get(id, 0, &ns) != 0) return 0;
        return @intCast(@min(ns, @as(u64, 9223372036854775807)));
    }
    if (comptime builtin.os.tag == .uefi) return 0;
    var ts = c.Timespec{ .sec = 0, .nsec = 0 };
    if (c.clock_gettime(clk, &ts) != 0) return 0;
    return clampI128(@as(i128, ts.sec) * 1000000000 + ts.nsec);
}
pub fn nowNs() i64 {
    return clockNs(clock_monotonic_id);
}
pub fn nowUs() i64 {
    return @divFloor(nowNs(), 1000);
}
pub fn nowMs() i64 {
    return @divFloor(nowNs(), 1000000);
}
pub fn realtimeNs() i64 {
    return clockNs(clock_realtime_id);
}
pub fn realtimeUs() i64 {
    return @divFloor(realtimeNs(), 1000);
}
pub fn realtimeMs() i64 {
    return @divFloor(realtimeNs(), 1000000);
}
pub fn realtimeSec() i64 {
    return @divFloor(realtimeNs(), 1000000000);
}
